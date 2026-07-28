# macOS keychain trust test for mini-oxygen

This repository holds a test that answers one question:

> If a merchant adds `SSL.com TLS RSA Root CA 2022` to the macOS keychain as a trusted root, does mini-oxygen's workerd honor that trust when it calls `https://admin.rechargeapps.com/` from a worker?

The test runs mini-oxygen on the host Mac. There is no container. The test does not need Docker.

A companion repository, `mini-oxygen-ssl-repro`, proves that mini-oxygen honors the OS trust store inside a Debian container. This repository asks the same question about macOS.

## The two states

| State | Root in the system keychain? | Expected result |
| --- | --- | --- |
| Baseline | No | mini-oxygen fetch fails with `internal error; reference = <wdErrId>` |
| Keychain fix | Yes, added via `security add-trusted-cert` | Unknown. This is what the test measures. |

The result of the second state answers the question. If the fetch is successful, the merchant fix is simple: run `install-cert.sh` once. If the fetch still fails, workerd on macOS does not read the keychain. In that case, a container is the fix.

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

Run the test without the keychain change. Record the outcome.

```sh
./check-keychain.sh          # confirm the root is not trusted
node start-mo.mjs            # expect an internal error
```

### Step 2 — Install the root

```sh
./install-cert.sh            # asks for sudo
./check-keychain.sh          # confirm the root is now trusted
```

### Step 3 — Run the test again

```sh
node start-mo.mjs
```

- If the output shows `"status": <any HTTP code>`, the keychain trust works. workerd on macOS reads the keychain. The merchant fix is one script.
- If the output still shows `"errorMessage": "internal error; reference = ..."`, workerd on macOS does not read the keychain. The container approach in `mini-oxygen-ssl-repro` is the correct fix.

### Step 4 — Clean up

```sh
./uninstall-cert.sh          # asks for sudo, restores the prior state
```

## Notes

- This test is for local development only. Production Cloudflare Workers already accepts the SSL.com roots.
- The SSL.com PEM file is a public root certificate. The file is available from the SSL.com repository at <https://www.ssl.com/repository/>. This repository does not contain any secret material.
- The scripts touch the system keychain with sudo. The uninstall script reverses the change.
