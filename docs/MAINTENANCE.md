# Maintenance

## Health check (anytime)
🗄️
```bash
cd /opt/vaultwarden            # your INSTALL_DIR
docker ps --format '{{.Names}}: {{.Status}}'
curl --cacert vaultwarden-root.crt -sI https://$(grep ^SERVER_IP= .env | cut -d= -f2)/ | head -1
systemctl list-timers vw-backup.timer --no-pager
journalctl -u vw-backup -n 4 --no-pager -o cat
```
Expected: both containers `Up` (vaultwarden `healthy`), `HTTP/2 200`, a next timer run, and
an `OK local`/`OK remote` line from the last day.

## Debian updates
A kernel update needs a reboot, and with disk encryption the reboot needs the passphrase:
either at the server, or over SSH if you set up `docs/REMOTE-UNLOCK.md`.
```bash
apt update && apt upgrade
[ -f /var/run/reboot-required ] && echo "reboot needed"
```
Security updates for Vaultwarden itself come through the image (below), not apt.

## Updating Vaultwarden / Caddy
1. Read the release notes: <https://github.com/dani-garcia/vaultwarden/releases>.
2. Make a fresh backup: `systemctl start vw-backup.service && journalctl -u vw-backup -n 2 -o cat`.
3. In the repo `.env`, set `VW_VERSION` (and/or `CADDY_VERSION`) to the new version.
4. `./scripts/bootstrap.sh` (pulls the new image and recreates the containers; data is kept).
5. Log in and check your items.

Never downgrade Vaultwarden on an existing database.

## Monthly
- Copy the newest backup off the server (`docs/BACKUP-RESTORE.md` §5).
- Every few months: run the restore test (§4).

## Certificates
Caddy's local root CA is valid for about 10 years; the server certificate renews itself.
`openssl x509 -in vaultwarden-root.crt -noout -enddate` shows the root's expiry.

## Power loss
After a power cut the server stops at the LUKS prompt until someone types the passphrase.
Clients keep working offline with their cached vault, but cannot sync. With remote unlock
(`docs/REMOTE-UNLOCK.md`): `ssh -p 2222 root@SERVER_IP`, then the passphrase.

After a kernel update `update-initramfs` runs automatically and keeps dropbear, its keys and
the network settings. Check once in a while that unlocking still works (after a planned reboot).
