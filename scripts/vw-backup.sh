#!/usr/bin/env bash
# Encrypted Vaultwarden backup. Installed by bootstrap.sh as $INSTALL_DIR/vw-backup.sh
# and run daily by vw-backup.timer.
# The archive is encrypted to a PUBLIC GPG key before it leaves this script; the private
# key never lives on the server. Destinations (one or both, set in .env):
#   BACKUP_DIR            a mounted folder: USB stick, second disk, NAS share
#   BACKUP_RCLONE_REMOTE  any rclone remote: cloud drive, S3, SFTP, WebDAV...
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
set -a; . "$HERE/.env"; set +a
die() { echo "ERROR: $*" >&2; exit 1; }

KEY="${BACKUP_GPG_KEY:?BACKUP_GPG_KEY missing in .env}"
LOCAL="${BACKUP_DIR:-}"
REMOTE="${BACKUP_RCLONE_REMOTE:-}"
KEEP="${BACKUP_KEEP:-14}"
REMOTE_KEEP_DAYS="${BACKUP_REMOTE_KEEP_DAYS:-30}"
STAMP="$(date +%Y%m%d_%H%M%S)"
NAME="vw-backup-$STAMP.tar.gz.gpg"

[ -n "$LOCAL" ] || [ -n "$REMOTE" ] || die "no destination: set BACKUP_DIR and/or BACKUP_RCLONE_REMOTE in .env"

STAGE=""
cleanup() {
  rm -f "$HERE"/vw-data/db_*.sqlite3
  if [ -n "$STAGE" ]; then rm -rf "$STAGE"; fi
}
trap cleanup EXIT

if [ -n "$LOCAL" ]; then
  # Refuse to write onto the server's own disk when the USB/NAS is not mounted.
  if [ "${BACKUP_ALLOW_UNMOUNTED:-no}" != yes ]; then
    mountpoint -q "$LOCAL" || die "$LOCAL is not mounted (USB unplugged / NAS unreachable?)"
  fi
  [ -d "$LOCAL" ] && [ -w "$LOCAL" ] || die "$LOCAL is not a writable directory"
  OUTDIR="$LOCAL"
else
  STAGE="$(mktemp -d)"
  OUTDIR="$STAGE"
fi

cd "$HERE"
# Consistent database snapshot made by Vaultwarden itself (never copy the live db)
rm -f vw-data/db_*.sqlite3
docker exec vaultwarden /vaultwarden backup >/dev/null
DB="$(ls -t vw-data/db_*.sqlite3 | head -1)"

FILES=("$DB" vw-data/rsa_key.pem Caddyfile caddy-data docker-compose.yml .env)
for p in vw-data/config.json vw-data/attachments vw-data/sends; do
  if [ -e "$p" ]; then FILES+=("$p"); fi
done

OUT="$OUTDIR/$NAME"
tar -czf - --transform 's#^vw-data/db_[0-9_]*\.sqlite3$#vw-data/db.sqlite3#' "${FILES[@]}" \
  | gpg --batch --yes --trust-model always -r "$KEY" -o "$OUT.part" -e
mv "$OUT.part" "$OUT"
echo "created: $NAME ($(du -h "$OUT" | cut -f1))"

if [ -n "$LOCAL" ]; then
  ls -1t "$LOCAL"/vw-backup-*.tar.gz.gpg | tail -n +"$((KEEP + 1))" | xargs -r rm -f --
  sync
  echo "OK local: $OUT (keeping newest $KEEP)"
fi

if [ -n "$REMOTE" ]; then
  rclone copy "$OUT" "$REMOTE" --retries 3
  rclone delete "$REMOTE" --min-age "${REMOTE_KEEP_DAYS}d" --include 'vw-backup-*.tar.gz.gpg'
  echo "OK remote: $REMOTE/$NAME (keeping $REMOTE_KEEP_DAYS days)"
fi
