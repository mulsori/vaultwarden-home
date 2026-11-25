#!/usr/bin/env bash
# Switches the main interface from DHCP to the static SERVER_IP from .env
# (Debian ifupdown, /etc/network/interfaces). Does NOT restart networking:
# you reboot at the console afterwards (LUKS passphrase is needed anyway).
#
# Alternative with zero risk: reserve the IP for this machine's MAC address
# in your router's DHCP settings and skip this script.
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root"
[ -f "$REPO/.env" ] || die "create .env first: cp .env.example .env"
set -a; . "$REPO/.env"; set +a
[[ "${SERVER_IP:-}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "SERVER_IP in .env is not an IPv4 address"
DNS="${SERVER_DNS:-1.1.1.1 1.0.0.1}"

IFACE="$(ip -4 route show default | awk '{print $5; exit}')"
GW="$(ip -4 route show default | awk '{print $3; exit}')"
PREFIX="$(ip -4 -o addr show dev "$IFACE" scope global | awk '{split($4,a,"/"); print a[2]; exit}')"
[ -n "$IFACE" ] && [ -n "$GW" ] && [ -n "$PREFIX" ] || die "could not detect interface/gateway"

F=/etc/network/interfaces
grep -qE "^iface ${IFACE} inet dhcp" "$F" || die "no 'iface ${IFACE} inet dhcp' line in $F (already static, or NetworkManager in use). Edit manually."

echo "Interface: $IFACE"
echo "Static IP: $SERVER_IP/$PREFIX"
echo "Gateway:   $GW"
echo "DNS:       $DNS"
if ping -c1 -W1 "$SERVER_IP" >/dev/null 2>&1 && ! ip -4 -o addr show | grep -q "inet ${SERVER_IP}/"; then
  die "$SERVER_IP already answers ping: another device uses it. Pick a different SERVER_IP."
fi
read -r -p "Write this configuration? [y/N] " a
[ "$a" = y ] || [ "$a" = Y ] || exit 1

STAMP="$(date +%Y%m%d_%H%M%S)"
cp -a "$F" "$F.bak.$STAMP"
sed -i "s|^iface ${IFACE} inet dhcp.*|iface ${IFACE} inet static\n    address ${SERVER_IP}/${PREFIX}\n    gateway ${GW}|" "$F"
# allow-hotplug can leave the link down at boot on some NICs; use auto
sed -i "s|^allow-hotplug ${IFACE}$|auto ${IFACE}|" "$F"

cp -a /etc/resolv.conf "/etc/resolv.conf.bak.$STAMP" 2>/dev/null || true
rm -f /etc/resolv.conf   # may be a symlink
for ns in $DNS; do echo "nameserver $ns"; done > /etc/resolv.conf

echo
echo "Written. Backups: $F.bak.$STAMP, /etc/resolv.conf.bak.$STAMP"
echo "Now reboot AT THE CONSOLE (you need to type the LUKS passphrase): systemctl reboot"
echo "After reboot, check: ip -4 addr show $IFACE && ping -c2 deb.debian.org"
