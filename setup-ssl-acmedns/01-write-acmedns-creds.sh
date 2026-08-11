#!/usr/bin/env bash
set -euo pipefail

: "${DOMAIN:?DOMAIN is required}"
: "${ACMEDNS_USERNAME:?ACMEDNS_USERNAME is required}"
: "${ACMEDNS_PASSWORD:?ACMEDNS_PASSWORD is required}"
: "${ACMEDNS_FULLDOMAIN:?ACMEDNS_FULLDOMAIN is required}"
: "${ACMEDNS_SUBDOMAIN:?ACMEDNS_SUBDOMAIN is required}"
: "${CERT_DIR:?CERT_DIR is required}"

echo "🔐 Setting up ACME-DNS credentials for $DOMAIN"

if ! command -v jq >/dev/null 2>&1; then
  echo "📦 Installing jq"
  sudo apt-get update -qq && sudo apt-get install -y -qq jq
fi

ACMEDNS_CONFIG_DIR="$CERT_DIR/acmedns"
sudo mkdir -p "$ACMEDNS_CONFIG_DIR"

ACMEDNS_REGISTRATION="$ACMEDNS_CONFIG_DIR/acmedns.json"
ACMEDNS_CREDENTIALS="$ACMEDNS_CONFIG_DIR/credentials.ini"

# Back up before touching it: this file may hold registrations for OTHER
# domains whose certificates renew from it. Losing them breaks their renewal
# silently, up to 90 days later.
if sudo test -f "$ACMEDNS_REGISTRATION"; then
  sudo cp "$ACMEDNS_REGISTRATION" "$ACMEDNS_REGISTRATION.bak"
  echo "🧷 Backup created: $ACMEDNS_REGISTRATION.bak"
fi

# MERGE this domain's entry into whatever is already there, rather than
# replacing the document. A missing or unreadable file yields '{}', which
# makes the first-ever domain produce exactly the same result as before.
existing="$(sudo cat "$ACMEDNS_REGISTRATION" 2>/dev/null || echo '{}')"
[ -n "$existing" ] || existing='{}'

new_entry="$(jq -n \
  --arg u "$ACMEDNS_USERNAME" --arg p "$ACMEDNS_PASSWORD" \
  --arg f "$ACMEDNS_FULLDOMAIN" --arg s "$ACMEDNS_SUBDOMAIN" \
  '{username:$u, password:$p, fulldomain:$f, subdomain:$s, allowfrom:[]}')"

tmp_json="$(mktemp)"
printf '%s' "$existing" \
  | jq --arg d "$DOMAIN" --argjson e "$new_entry" '.[$d] = $e' > "$tmp_json"

sudo install -m 0600 "$tmp_json" "$ACMEDNS_REGISTRATION"
rm -f "$tmp_json"

tmp_ini="$(mktemp)"
cat > "$tmp_ini" <<INI
dns_acmedns_api_url = https://auth.acme-dns.io
dns_acmedns_registration_file = $ACMEDNS_REGISTRATION
INI

sudo install -m 0600 "$tmp_ini" "$ACMEDNS_CREDENTIALS"
rm -f "$tmp_ini"

echo "✅ ACME-DNS credentials configured for: $(jq -r 'keys | join(", ")' <(sudo cat "$ACMEDNS_REGISTRATION"))"
echo "   Registration: $ACMEDNS_REGISTRATION"
echo "   Credentials: $ACMEDNS_CREDENTIALS"
