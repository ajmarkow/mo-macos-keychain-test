# macOS keychain trust test for mini-oxygen

## Result — resolved

**mini-oxygen's workerd on macOS does not read the macOS keychain.** The keychain workaround does not work.

The `SSL.com TLS RSA Root CA 2022` root is already present and trusted in `/System/Library/Keychains/SystemRootCertificates.keychain` (Apple's built-in root store) on a stock, up-to-date Mac. `curl` on the same Mac reaches `https://admin.rechargeapps.com/` and receives `HTTP 301`. The mini-oxygen worker on the same Mac, at the same moment, receives `internal error; reference = <wdErrId>` — the same failure that merchants report.

Because the cert is already trusted at the deepest OS level and workerd still fails, there is no keychain change that can fix this. workerd's TLS layer (BoringSSL, statically linked) does not consult the macOS keychain via Security Framework. `SSL_CTX_set_default_verify_paths()` on macOS resolves to a file path that does not contain SSL.com 2022 for the workerd binary that miniflare ships.

The correct fix is one of:

1. Reissue the `admin.rechargeapps.com` certificate from a CA that workerd trusts by default (for example, Google Trust Services, which is already used for `api.rechargeapps.com` and `static.rechargecdn.com`).
2. Run local development inside a Debian-based container that adds the SSL.com 2022 root to the OS bundle. See [`ajmarkow/mini-oxygen-ssl-repro`](https://github.com/ajmarkow/mini-oxygen-ssl-repro) for the proof-of-concept.
3. Add a `trustedCertificates` passthrough to `@shopify/mini-oxygen`. This is a small upstream change.

## Evidence

Test host: macOS. Same shell session. Same URL.

| Client | Trust source | Result |
| --- | --- | --- |
| `curl https://admin.rechargeapps.com/` | Secure Transport reads the macOS keychain | `HTTP/2 301` |
| `node start-mo.mjs` (mini-oxygen worker `fetch`) | workerd, BoringSSL, `SSL_CTX_set_default_verify_paths()` | `internal error; reference = 0b0ke7o8r4dfch2vvu7ri6st` |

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

The SHA-1 matches the `SSL.com TLS RSA Root CA 2022` root that SSL.com publishes.

## Why this test is still worth keeping

The test remains useful. If a merchant asks whether a keychain change fixes the problem, this repository has the answer, the commands to reproduce the answer, and the evidence. Anyone can rerun the steps in the *How to run the test* section below to confirm the conclusion on a different machine.

The `install-cert.sh` and `uninstall-cert.sh` scripts remain functional. They add and remove the root from `/Library/Keychains/System.keychain` (admin store). The scripts do not change the outcome because workerd does not read this keychain either.

## Companion repository

- [`ajmarkow/mini-oxygen-ssl-repro`](https://github.com/ajmarkow/mini-oxygen-ssl-repro) — proves that mini-oxygen's workerd DOES honor the OS trust store when the OS is a Debian container. Two Dockerfiles: one with the SSL.com 2022 root added, one without. The "with" state succeeds, the "without" state fails with the same error pattern.

## Files

| File | Purpose |
| --- | --- |
| `start-mo.mjs` | Boots mini-oxygen, calls the worker, prints the result, exits |
| `package.json` | Pins `@shopify/mini-oxygen` |
| `ssl-com-root.pem` | The `SSL.com TLS RSA Root CA 2022` root, in PEM format |
| `check-keychain.sh` | Reports whether the root is trusted in the system keychain today. Read-only. |
| `install-cert.sh` | Adds the root to the system keychain as a trusted root. Requires sudo. |
| `uninstall-cert.sh` | Removes the trust setting. Requires sudo. |

## How to run the test

You need Node.js and npm on your Mac.

```sh
npm install
```

### Step 1 — Baseline

```sh
./check-keychain.sh          # inspect current trust state
node start-mo.mjs            # expect internal error
```

On a stock Mac the root is already trusted in the system root store. The mini-oxygen fetch still fails. This is the whole point.

### Step 2 — Optional: also add the root to the admin keychain

```sh
./install-cert.sh            # asks for sudo
./check-keychain.sh          # confirm the root is now in the admin store too
node start-mo.mjs            # expect the same internal error
```

The additional trust setting does not change the outcome.

### Step 3 — Clean up

```sh
./uninstall-cert.sh          # asks for sudo, removes the admin-store copy
```

## Notes

- This test is for local development only. Production Cloudflare Workers already accepts the SSL.com roots.
- The SSL.com PEM file is a public root certificate. The file is available from the SSL.com repository at <https://www.ssl.com/repository/>. This repository does not contain any secret material.
- The `NODE_EXTRA_CA_CERTS` environment variable does not help either. workerd is a separate process from Node. workerd does not read this variable.
