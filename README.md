# macOS trust test for mini-oxygen

## Context

A Shopify Hydrogen app that installs the Recharge storefront SDK (`@rechargeapps/storefront-client`) fails to call `https://admin.rechargeapps.com/` in local dev. The worker sees:

```
internal error; reference = <id>
```

Two facts explain the failure:

1. mini-oxygen's workerd runtime replaces internal errors, TLS failures included, with `internal error; reference = <id>`. The real cause never reaches the worker.
2. The macOS certificate bundle at `/etc/ssl/cert.pem` often does not contain `SSL.com TLS RSA Root CA 2022`. That is the root that signs `admin.rechargeapps.com`. workerd on macOS reads only this file for trust roots by default.

Workarounds that circulate — set `NODE_EXTRA_CA_CERTS`, add the root to the macOS keychain, run dev in a container — do not all work. This repository tests each one and records the finding.

## Result — resolved

**The fix on macOS is `SSL_CERT_FILE`, not the keychain.**

The workerd runtime in mini-oxygen reads the file at `/etc/ssl/cert.pem` on macOS. This file is Apple's stock OpenBSD-derived certificate bundle. The file has GTS, DigiCert, ISRG, and older SSL.com roots, but not `SSL.com TLS RSA Root CA 2022`. Apple updates the macOS keychain more often than the file. The keychain and the file are not synced.

workerd never reads the macOS keychain on any platform. This is verified in `capnproto/capnproto`'s KJ TLS code ([`c++/src/kj/compat/tls.c++#L790-L798`](https://github.com/capnproto/capnproto/blob/a67f3796a1181a1eb628b17728d6f73a6fd7c357/c%2B%2B/src/kj/compat/tls.c%2B%2B#L790-L798), pinned @ `a67f379`), which has an explicit `#ifdef _WIN32` case for the Windows certificate store and no `#ifdef __APPLE__` counterpart. The workerd tree has [zero references to `SecTrust*` / `Security/Security.h`](https://github.com/search?q=repo%3Acloudflare%2Fworkerd+SecTrust+OR+%22Security%2FSecurity.h%22&type=code). So the standard "add to Keychain Access" workaround cannot work.

The `SSL_CERT_FILE` environment variable overrides the default path that BoringSSL reads. workerd honors this variable through miniflare and mini-oxygen. The variable gives the merchant a one-line fix.

## How to make a certificate file with the SSL.com 2022 root (macOS)

One-time setup:

```sh
mkdir -p certs

curl -sSL -o certs/ssl-com-root-ca-2022.pem \
  https://ssl.com/repo/certs/SSLcom-TLS-Root-2022-RSA.pem

cat /etc/ssl/cert.pem certs/ssl-com-root-ca-2022.pem \
  > certs/hydrogen-bundle.pem
```

Every dev run:

```sh
SSL_CERT_FILE=./certs/hydrogen-bundle.pem npm run dev
```

Or add `SSL_CERT_FILE=./certs/hydrogen-bundle.pem` to `.env.development` and run `npm run dev` as normal.

### Notes

- macOS local dev only. Production does not need this.
- Rebuild `certs/hydrogen-bundle.pem` if a macOS update rewrites `/etc/ssl/cert.pem`.
- `NODE_EXTRA_CA_CERTS` does not work under `@shopify/mini-oxygen`. It works under `wrangler dev` because wrangler forwards it. mini-oxygen does not.
- The macOS keychain is not read by workerd on any platform. Set `SSL_CERT_FILE` instead.

## Evidence

Test host: macOS. Same shell session. Same URL.

| Client | Trust source | Result |
| --- | --- | --- |
| `curl https://admin.rechargeapps.com/` | Secure Transport reads the macOS keychain | `HTTP/2 301` |
| `node start-mo.mjs` (no env var) | workerd reads `/etc/ssl/cert.pem` | `internal error; reference = <wdErrId>` |
| `SSL_CERT_FILE=<bundle> node start-mo.mjs` | workerd reads the bundle | `HTTP 301` |

`check-keychain.sh` output for the same host:

```
=== macOS keychain check: 'SSL.com TLS RSA Root CA 2022' ===

--- /Library/Keychains/System.keychain ---
absent

--- /System/Library/Keychains/SystemRootCertificates.keychain ---
PRESENT
SHA-1 hash: EC2C834072AF269510FF0EF203EE3170F6789DCA
keychain: "/System/Library/Keychains/SystemRootCertificates.keychain"

--- /Users/<user>/Library/Keychains/login.keychain-db ---
absent
```

The SHA-1 matches the `SSL.com TLS RSA Root CA 2022` root that SSL.com publishes. The macOS keychain has the root. `/etc/ssl/cert.pem` does not. workerd reads only the file.

## Other options

1. **Reissue `admin.rechargeapps.com` from a workerd-trusted CA** (for example, Google Trust Services, already used for `api.rechargeapps.com` and `static.rechargecdn.com`). Removes the problem for all merchants on all platforms. No merchant action.
2. **Ship a container image** with the SSL.com 2022 root pre-installed. See [`ajmarkow/mini-oxygen-ssl-repro`](https://github.com/ajmarkow/mini-oxygen-ssl-repro). Works, but adds Docker as a merchant dependency.
3. **Add a `trustedCertificates` passthrough to `@shopify/mini-oxygen`**. Small upstream change. Would match `wrangler dev` behavior.

## Files

| File | Purpose |
| --- | --- |
| `start-mo.mjs` | Boots mini-oxygen, calls the worker, prints the result, exits |
| `package.json` | Pins `@shopify/mini-oxygen` |
| `ssl-com-root.pem` | The `SSL.com TLS RSA Root CA 2022` root, in PEM format |
| `check-keychain.sh` | Reports whether the root is trusted in the system keychain today. Read-only. |
| `install-cert.sh` | Adds the root to the system keychain as a trusted root. Requires sudo. Kept for historical exploration. Does not fix the problem. |
| `uninstall-cert.sh` | Removes the trust setting. Requires sudo. |

## How to run the test

You need Node.js and npm on your Mac.

```sh
npm install
```

### Step 1 — Baseline

```sh
./check-keychain.sh          # SSL.com 2022 is already in the keychain on a stock Mac
node start-mo.mjs            # workerd still fails with internal error
```

### Step 2 — Apply the fix

```sh
cat /etc/ssl/cert.pem ssl-com-root.pem > /tmp/bundle-with-ssl-com.pem
SSL_CERT_FILE=/tmp/bundle-with-ssl-com.pem node start-mo.mjs
```

Expected output includes:

```
[test] status: 200
[test] body: { "ok": true, "status": 301, "statusText": "Moved Permanently" }
```

### Step 3 (optional) — Confirm the keychain path fails

The `install-cert.sh` and `uninstall-cert.sh` scripts add and remove the root from `/Library/Keychains/System.keychain` (admin store). They confirm the keychain path is a dead end.

```sh
./install-cert.sh            # asks for sudo
node start-mo.mjs            # still fails; workerd does not read the keychain
./uninstall-cert.sh          # asks for sudo, restores the prior state
```

## Notes

- The SSL.com PEM file is a public root certificate. The file is available from the SSL.com repository at <https://www.ssl.com/repository/>. This repository does not contain any secret material.
- The companion repository [`ajmarkow/mini-oxygen-ssl-repro`](https://github.com/ajmarkow/mini-oxygen-ssl-repro) proves the same fix works in a Debian container. Two Dockerfiles: one with the root added, one without.
