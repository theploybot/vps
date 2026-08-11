#!/usr/bin/env bash
# Verifies 01-write-acmedns-creds.sh MERGES into an existing registration
# file instead of replacing it. Run locally; no VPS or sudo required.
set -euo pipefail

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

# Stand in for `sudo` so the script runs unprivileged in this test.
mkdir -p "$WORKDIR/bin"
printf '#!/usr/bin/env bash\nexec "$@"\n' > "$WORKDIR/bin/sudo"
chmod +x "$WORKDIR/bin/sudo"
export PATH="$WORKDIR/bin:$PATH"

CERT_DIR="$WORKDIR/letsencrypt"
mkdir -p "$CERT_DIR/acmedns"

# Pre-existing registration for another domain — this must survive.
cat > "$CERT_DIR/acmedns/acmedns.json" <<'JSON'
{"existing.example.com":{"username":"u1","password":"p1","fulldomain":"f1","subdomain":"s1","allowfrom":[]}}
JSON

DOMAIN=new.example.com \
ACMEDNS_USERNAME=u2 ACMEDNS_PASSWORD=p2 \
ACMEDNS_FULLDOMAIN=f2 ACMEDNS_SUBDOMAIN=s2 \
CERT_DIR="$CERT_DIR" \
  bash "$(dirname "$0")/01-write-acmedns-creds.sh" >/dev/null

keys="$(jq -r 'keys | sort | join(",")' "$CERT_DIR/acmedns/acmedns.json")"
if [ "$keys" != "existing.example.com,new.example.com" ]; then
  echo "FAIL: expected both domains, got: $keys"
  exit 1
fi

if [ "$(jq -r '."existing.example.com".username' "$CERT_DIR/acmedns/acmedns.json")" != "u1" ]; then
  echo "FAIL: existing domain's credentials were altered"
  exit 1
fi

if [ "$(jq -r '."new.example.com".subdomain' "$CERT_DIR/acmedns/acmedns.json")" != "s2" ]; then
  echo "FAIL: new domain's credentials were not written correctly"
  exit 1
fi

if [ ! -f "$CERT_DIR/acmedns/acmedns.json.bak" ]; then
  echo "FAIL: no .bak backup was created"
  exit 1
fi

echo "PASS: both domains present, existing untouched, backup created"
