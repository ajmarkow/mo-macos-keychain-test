#!/usr/bin/env bash
# Remove SSL.com TLS RSA Root CA 2022 trust setting from the system keychain.
# Requires sudo. Only removes what install-cert.sh added.
set -euo pipefail

PEM="${1:-$(dirname "$0")/ssl-com-root.pem}"

if [ ! -f "$PEM" ]; then
  echo "cert not found at: $PEM" >&2
  exit 1
fi

echo "Removing trust for $PEM from /Library/Keychains/System.keychain"
sudo security remove-trusted-cert -d "$PEM" || true
sudo security delete-certificate -c "SSL.com TLS RSA Root CA 2022" \
  /Library/Keychains/System.keychain || true

echo
echo "Done. Verify with:"
echo "  ./check-keychain.sh"
