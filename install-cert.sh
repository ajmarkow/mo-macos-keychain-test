#!/usr/bin/env bash
# Add SSL.com TLS RSA Root CA 2022 to the macOS system keychain as a trusted
# root. Requires sudo. Reversible with `uninstall-cert.sh`.
set -euo pipefail

PEM="${1:-$(dirname "$0")/ssl-com-root.pem}"

if [ ! -f "$PEM" ]; then
  echo "cert not found at: $PEM" >&2
  exit 1
fi

echo "Installing $PEM as a trusted root in /Library/Keychains/System.keychain"
echo "(you will be prompted for sudo)"
sudo security add-trusted-cert -d -r trustRoot \
  -k /Library/Keychains/System.keychain "$PEM"

echo
echo "Done. Verify with:"
echo "  ./check-keychain.sh"
