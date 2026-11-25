#!/usr/bin/env bash
# Installs Docker (if missing) and deploys Vaultwarden + Caddy.
# Run on the server as root from the cloned repo:  ./scripts/bootstrap.sh
# Safe to re-run: existing data (vw-data, caddy-data) is never touched.
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
say()  { printf '\n==> %s\n' "$*"; }
die()  { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root"
. /etc/os-release
case "${ID:-}" in
  debian|ubuntu) ;;
  *) die "supported: Debian or Ubuntu (amd64/arm64). Found: ${PRETTY_NAME:-unknown}" ;;
esac
[ "${ID}" = debian ] && [ "${VERSION_ID:-}" = 13 ] || echo "NOTE: developed on Debian 13; ${PRETTY_NAME} should work but is less tested."

if [ ! -f "$REPO/.env" ]; then
  cp "$REPO/.env.example" "$REPO/.env"
  chmod 600 "$REPO/.env"
  die "created $REPO/.env from the example. Set SERVER_IP (and INSTALL_DIR if using 1Panel), then run this again."
fi
set -a; . "$REPO/.env"; set +a

[[ "${SERVER_IP:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "SERVER_IP in .env is not an IPv4 address"
: "${INSTALL_DIR:?INSTALL_DIR missing in .env}"

if ! ip -4 -o addr show | grep -q "inet ${SERVER_IP}/"; then
  die "this machine does not have ${SERVER_IP}. Current addresses:
$(ip -4 -o addr show scope global | awk '{print "  "$2" "$4}')
Set a static IP first (scripts/set-static-ip.sh or a DHCP reservation on your router)."
fi

# --- Docker -------------------------------------------------------------------
if command -v docker >/dev/null && docker compose version >/dev/null 2>&1; then
  say "Docker already installed: $(docker --version)"
else
  say "Installing Docker from the official Docker apt repository"
  apt-get update
  apt-get install -y ca-certificates curl
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/${ID}/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/${ID} ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
fi

# --- Deploy -------------------------------------------------------------------
say "Deploying to ${INSTALL_DIR}"
install -d -m 700 "$INSTALL_DIR"
STAMP="$(date +%Y%m%d_%H%M%S)"
for f in docker-compose.yml Caddyfile; do
  if [ -f "$INSTALL_DIR/$f" ] && ! cmp -s "$REPO/config/$f" "$INSTALL_DIR/$f"; then
    cp -a "$INSTALL_DIR/$f" "$INSTALL_DIR/$f.bak.$STAMP"
    echo "  previous $f saved as $f.bak.$STAMP"
  fi
  install -m 644 "$REPO/config/$f" "$INSTALL_DIR/$f"
done
install -m 600 "$REPO/.env" "$INSTALL_DIR/.env"
install -m 700 "$REPO/scripts/vw-backup.sh" "$INSTALL_DIR/vw-backup.sh"

cd "$INSTALL_DIR"
docker compose pull
docker compose up -d

# --- Verify -------------------------------------------------------------------
say "Waiting for Caddy's local CA"
CA_SRC="$INSTALL_DIR/caddy-data/caddy/pki/authorities/local/root.crt"
for _ in $(seq 1 30); do [ -f "$CA_SRC" ] && break; sleep 2; done
[ -f "$CA_SRC" ] || die "Caddy did not create its CA. Check: docker logs caddy"
CA="$INSTALL_DIR/vaultwarden-root.crt"
install -m 644 "$CA_SRC" "$CA"   # public certificate only; root.key stays where it is

say "Testing HTTPS with certificate verification (no -k)"
CODE=000
for _ in $(seq 1 30); do
  CODE="$(curl --cacert "$CA" -s -o /dev/null -w '%{http_code}' "https://${SERVER_IP}/" || true)"
  [ "$CODE" = 200 ] && break
  sleep 2
done
[ "$CODE" = 200 ] || die "https://${SERVER_IP}/ returned ${CODE}. See docs/TROUBLESHOOTING.md"

FP="$(openssl x509 -in "$CA" -noout -fingerprint -sha256 | cut -d= -f2)"
cat <<EOF

OK: Vaultwarden is up at https://${SERVER_IP}

CA certificate (public, safe to copy): ${CA}
SHA-256 fingerprint: ${FP}
Compare this fingerprint on every client before trusting the certificate.

Next steps (docs/INSTALL.md):
  1. Trust the CA on your devices (docs/CLIENTS.md). Print it with: cat ${CA}
  2. Create your account at https://${SERVER_IP}
  3. Set SIGNUPS_ALLOWED=false in ${REPO}/.env and run this script again
  4. Set up backups: scripts/setup-backup.sh
EOF
grep -q '^SIGNUPS_ALLOWED=true' "$REPO/.env" && echo "
WARNING: sign-ups are OPEN. Anyone on your LAN can create an account until you close them (step 3)."
exit 0
