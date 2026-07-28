#!/usr/bin/env bash
# Report whether SSL.com TLS RSA Root CA 2022 is currently trusted in the
# macOS keychain trust chain. Read-only. Safe to run anywhere.
set -euo pipefail

CN="SSL.com TLS RSA Root CA 2022"

echo "=== macOS keychain check: '$CN' ==="

for kc in /Library/Keychains/System.keychain \
          /System/Library/Keychains/SystemRootCertificates.keychain \
          "$HOME/Library/Keychains/login.keychain-db"; do
  echo
  echo "--- $kc ---"
  if [ ! -f "$kc" ] && [ ! -e "$kc" ]; then
    echo "(not present on this system)"
    continue
  fi
  if security find-certificate -a -c "$CN" "$kc" 2>/dev/null | grep -q "keychain:"; then
    echo "PRESENT"
    security find-certificate -a -c "$CN" -Z "$kc" 2>/dev/null \
      | grep -E "^(SHA-1 hash|keychain):" | head -4
  else
    echo "absent"
  fi
done

echo
echo "=== trust settings for anything matching '$CN' ==="
security find-certificate -a -c "$CN" -p 2>/dev/null | head -1 \
  || echo "no matching cert in any default keychain"
