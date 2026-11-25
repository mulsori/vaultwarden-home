#!/usr/bin/env bash
# Sets up daily encrypted backups. Run on the server as root:
#   ./scripts/setup-backup.sh /root/vw-backup-pub.asc
#
# Configure in .env first (docs/BACKUP-RESTORE.md):
#   BACKUP_GPG_KEY        fingerprint of your PUBLIC key (private key stays off the server)
#   BACKUP_DIR            mounted folder (USB / disk / NAS), optional
#   BACKUP_UUID           USB stick or disk UUID: this script adds it to fstab, optional
#   BACKUP_RCLONE_REMOTE  rclone remote (configure first with: rclone config), optional
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }
say() { printf '\n==> %s\n' "$*"; }

[ "$(id -u)" -eq 0 ] || die "run as root"
set -a; . "$REPO/.env"; set +a
: "${INSTALL_DIR:?}"
[ -f "$INSTALL_DIR/docker-compose.yml" ] || die "run scripts/bootstrap.sh first"
command -v gpg >/dev/null || apt-get install -y gnupg
LOCAL="${BACKUP_DIR:-}"
REMOTE="${BACKUP_RCLONE_REMOTE:-}"
[ -n "$LOCAL" ] || [ -n "$REMOTE" ] || die "set BACKUP_DIR and/or BACKUP_RCLONE_REMOTE in .env"

# --- Public key -----------------------------------------------------------------
if [ -n "${1:-}" ]; then
  [ -f "$1" ] || die "no such file: $1"
  grep -q 'PRIVATE KEY' "$1" && die "$1 contains a PRIVATE key. Delete it from this server now and use the public key only."
  gpg --import "$1"
fi
[[ "${BACKUP_GPG_KEY:-}" =~ ^[0-9A-Fa-f]{40}$ ]] || die "BACKUP_GPG_KEY in .env must be the 40-character fingerprint"
gpg --list-keys "$BACKUP_GPG_KEY" >/dev/null 2>&1 || die "public key $BACKUP_GPG_KEY is not imported. Pass the .asc file as an argument."
if gpg --list-secret-keys "$BACKUP_GPG_KEY" >/dev/null 2>&1; then
  die "the PRIVATE key $BACKUP_GPG_KEY is on this server. That defeats the encryption. Remove it: gpg --delete-secret-keys $BACKUP_GPG_KEY"
fi

# --- Local destination: USB stick / disk by UUID ----------------------------------
if [ -n "${BACKUP_UUID:-}" ]; then
  [ -n "$LOCAL" ] || die "BACKUP_UUID is set: also set BACKUP_DIR (e.g. /mnt/backup)"
  DEV="$(blkid -U "$BACKUP_UUID" || true)"
  [ -n "$DEV" ] || die "no device with UUID $BACKUP_UUID. Is it plugged in? (lsblk -f)"
  FSTYPE="$(blkid -s TYPE -o value "$DEV")"
  case "$FSTYPE" in
    vfat|exfat) OPTS="defaults,nofail,x-systemd.device-timeout=5,umask=077" ;;
    ext4|ext3|ext2|btrfs|xfs) OPTS="defaults,nofail,x-systemd.device-timeout=5" ;;
    *) die "unsupported filesystem on $DEV: $FSTYPE" ;;
  esac
  say "Backup drive: $DEV ($FSTYPE) -> $LOCAL"
  if ! grep -q "UUID=$BACKUP_UUID" /etc/fstab; then
    cp -a /etc/fstab "/etc/fstab.bak.$(date +%Y%m%d_%H%M%S)"
    echo "UUID=$BACKUP_UUID $LOCAL $FSTYPE $OPTS 0 0" >> /etc/fstab
    echo "  added to /etc/fstab (nofail: boot does not hang if the drive is missing)"
  fi
  install -d "$LOCAL"
  systemctl daemon-reload
  mountpoint -q "$LOCAL" || mount "$LOCAL"
  case "$FSTYPE" in vfat|exfat) ;; *) chmod 700 "$LOCAL" ;; esac
fi

# --- Local destination: any other mounted folder (NAS share, second disk) --------
if [ -n "$LOCAL" ]; then
  install -d "$LOCAL"
  if [ "${BACKUP_ALLOW_UNMOUNTED:-no}" != yes ] && ! mountpoint -q "$LOCAL"; then
    die "$LOCAL is not a mount point. Mount the USB/disk/NAS share there first (fstab), or set BACKUP_ALLOW_UNMOUNTED=yes if it really is a folder on another local disk."
  fi
  [ -w "$LOCAL" ] || die "$LOCAL is not writable"
  say "Local destination OK: $LOCAL ($(df -h --output=avail "$LOCAL" | tail -1 | tr -d ' ') free)"
fi

# --- Remote destination: rclone ---------------------------------------------------
if [ -n "$REMOTE" ]; then
  command -v rclone >/dev/null || { apt-get update; apt-get install -y rclone; }
  rclone listremotes | grep -qx "${REMOTE%%:*}:" \
    || die "rclone remote '${REMOTE%%:*}' is not configured. Run: rclone config (docs/BACKUP-RESTORE.md)"
  rclone mkdir "$REMOTE"
  rclone lsf "$REMOTE" >/dev/null || die "cannot access $REMOTE"
  say "Remote destination OK: $REMOTE"
fi

# --- Script and timer -------------------------------------------------------------
install -m 600 "$REPO/.env" "$INSTALL_DIR/.env"
install -m 700 "$REPO/scripts/vw-backup.sh" "$INSTALL_DIR/vw-backup.sh"
MOUNTS=""
if [ -n "$LOCAL" ] && [ "${BACKUP_ALLOW_UNMOUNTED:-no}" != yes ]; then MOUNTS="RequiresMountsFor=$LOCAL"; fi
sed -e "s|@INSTALL_DIR@|$INSTALL_DIR|g" -e "s|@REQUIRES_MOUNTS@|$MOUNTS|g" \
  "$REPO/systemd/vw-backup.service" > /etc/systemd/system/vw-backup.service
install -m 644 "$REPO/systemd/vw-backup.timer" /etc/systemd/system/vw-backup.timer
systemctl daemon-reload
systemctl enable --now vw-backup.timer

say "Running the first backup now"
if systemctl start vw-backup.service; then
  journalctl -u vw-backup.service -n 4 --no-pager -o cat
  echo
  systemctl list-timers vw-backup.timer --no-pager
  echo
  echo "Next: test a restore on the computer that holds the private key (docs/BACKUP-RESTORE.md)."
else
  journalctl -u vw-backup.service -n 20 --no-pager -o cat
  die "first backup failed (see log above)"
fi
