# Backup and restore

## How it works
- `vw-backup.sh` (installed as `INSTALL_DIR/vw-backup.sh`) runs daily at ~03:30 from
  `vw-backup.timer` (systemd).
- It asks Vaultwarden for a consistent database snapshot (`/vaultwarden backup`), packs it with
  `rsa_key.pem`, attachments/sends (if any), `caddy-data` (the local CA, so restored servers
  keep the same certificate), `Caddyfile`, `docker-compose.yml` and `.env`, and **encrypts the
  archive to your public GPG key** before it is stored anywhere.
- Result: `vw-backup-YYYYMMDD_HHMMSS.tar.gz.gpg`, sent to one or both destinations:

| Destination | `.env` | Examples |
|---|---|---|
| A mounted folder | `BACKUP_DIR` (+ `BACKUP_UUID` for USB/disk) | USB stick, external or second disk, NAS share (SMB/NFS) |
| An rclone remote | `BACKUP_RCLONE_REMOTE` | Google Drive, OneDrive, Dropbox, pCloud, Backblaze B2, S3, Wasabi, SFTP, WebDAV/Nextcloud |

- Retention: newest `BACKUP_KEEP` (14) archives in the folder, `BACKUP_REMOTE_KEEP_DAYS` (30)
  days on the remote.
- Only someone with the **private** key and its passphrase can read a backup. Those never live
  on the server, so a backup in the cloud is as safe as one in your drawer.
- Recommended: **two destinations, one of them outside your home** (e.g. USB + cloud).

**Windows users:** run the 🖥️ commands below in **Git Bash** (installed together with Git;
it includes `gpg`, `scp` and `ssh`), not in PowerShell.

## 1. Create the backup key (🖥️ computer A, not the server)
```bash
gpg --quick-generate-key "Vaultwarden backup" default default never
gpg --fingerprint "Vaultwarden backup"
gpg --armor --export "Vaultwarden backup" > vw-backup-pub.asc
scp vw-backup-pub.asc root@SERVER_IP:/root/
```
The 40-character fingerprint (without spaces) goes into `.env` as `BACKUP_GPG_KEY`.

**Store the private key safely**, outside the server and outside this vault:
```bash
gpg --armor --export-secret-keys "Vaultwarden backup" > /path/to/separate-usb/vw-backup-secret.asc
```
Keep its passphrase on paper. If the vault is gone, a passphrase stored *in* the vault is
gone with it. Delete other copies of `vw-backup-secret.asc` (e.g. in your home folder).

## 2. Prepare the destination(s) (🗄️ server)

### USB stick or external disk
Plug it into the server, then `lsblk -f`. If it already has a filesystem you want to keep
(FAT32/exFAT/ext4), copy its `UUID`. To format it **(erases it; check the device name twice)**:
`mkfs.ext4 -L VWBACKUP /dev/sdX1`, then `lsblk -f` again. ext4 is recommended; exFAT if you
want to read it on Windows/macOS.

`.env`: `BACKUP_DIR=/mnt/backup`, `BACKUP_UUID=<uuid>`. `setup-backup.sh` adds it to `fstab`
(with `nofail`: boot never hangs on a missing stick) and mounts it.

### NAS / network share
Create a dedicated share or folder and a user that can write only there.

SMB (Windows share, Synology, QNAP, TrueNAS, Samba):
```bash
apt install -y cifs-utils
install -m 600 /dev/null /root/.smbcredentials
nano /root/.smbcredentials      # type: username=...  and  password=...  (two lines)
mkdir -p /mnt/backup
echo '//NAS_IP/SHARE /mnt/backup cifs credentials=/root/.smbcredentials,uid=0,gid=0,file_mode=0600,dir_mode=0700,nofail,_netdev,x-systemd.automount 0 0' >> /etc/fstab
systemctl daemon-reload && mount /mnt/backup && df -h /mnt/backup
```
NFS: `apt install -y nfs-common`, fstab line
`NAS_IP:/export/path /mnt/backup nfs defaults,nofail,_netdev,x-systemd.automount 0 0`.

`.env`: `BACKUP_DIR=/mnt/backup`, leave `BACKUP_UUID` empty.

### Cloud, S3, SFTP (rclone)
```bash
apt install -y rclone
rclone config
```
In `rclone config`: `n` (new remote) → name (e.g. `gdrive`) → pick the provider → follow the
questions. For providers that log in through a browser (Google Drive, OneDrive, Dropbox...)
answer **n** to "Use web browser to automatically authenticate?": rclone shows a command like
`rclone authorize "drive" "..."`. Run it on 🖥️ computer A (install rclone there:
<https://rclone.org/install/>), log in in the browser, and paste the token it prints **into
the server's rclone prompt**. The token gives access to your cloud account: don't paste it
anywhere else.

Tip for Google Drive: choose scope `drive.file` (rclone only sees files it created).

`.env`: `BACKUP_RCLONE_REMOTE=gdrive:vaultwarden-backups` (remote name + folder).
Check: `rclone lsd gdrive:`.

## 3. Install the backup job (🗄️ server)
```bash
cd /root/vaultwarden-home
./scripts/setup-backup.sh /root/vw-backup-pub.asc
```
It refuses to continue if the file contains a private key or a private key is in root's
keyring, refuses to write into an unmounted folder (it would fill the server's own disk),
checks the rclone remote, installs the timer and runs the first backup.

✅ Expected: `OK local: ...` and/or `OK remote: ...`, then the timer with its next run.

Later checks: `systemctl list-timers vw-backup.timer` and `journalctl -u vw-backup -n 20`.
To change destinations later: edit `.env`, run `setup-backup.sh` again.

## 4. Test the restore (🖥️ the computer with the private key)
Get the newest archive: from USB/NAS `scp root@SERVER_IP:/mnt/backup/vw-backup-XXXX.tar.gz.gpg .`,
from the cloud download it in the provider's web UI or with `rclone copy`. Then:
```bash
T="$(mktemp -d)" && cd "$T"
gpg -d ~/vw-backup-XXXX.tar.gz.gpg | tar -xzf -
find . -maxdepth 2 | head -20
python3 -I -c "import sqlite3;c=sqlite3.connect('file:vw-data/db.sqlite3?mode=ro',uri=True);print(c.execute('pragma integrity_check').fetchone());print('users:',c.execute('select count(*) from users').fetchone()[0]);print('items:',c.execute('select count(*) from ciphers where deleted_at is null').fetchone()[0])"
cd ~ && rm -rf "$T"
```
Expected: `('ok',)`, your number of accounts and items. The extracted files are **not
encrypted** (database, CA private key), so the last line deletes them. Run it.

If you imported the private key into your everyday keyring only for this test, you may remove
it again: `gpg --delete-secret-keys "Vaultwarden backup"`.

## 5. Off-site copy
If all your destinations are in the same building as the server (USB, home NAS), copy the
newest archive somewhere else once a month (another location or a cloud drive: it is
encrypted). Or add an rclone destination and let it happen daily.

## 6. Restore onto a new or reinstalled server
1. Follow `docs/INSTALL.md` up to step 3 (OS, repo, `.env` with the **same `SERVER_IP`**).
   Don't run `bootstrap.sh` yet.
2. 🖥️ Stream the decrypted archive straight into the server without writing plaintext locally:
   ```bash
   ssh root@SERVER_IP 'install -d -m 700 /opt/vaultwarden && test -z "$(ls -A /opt/vaultwarden)"' \
     && gpg -d vw-backup-XXXX.tar.gz.gpg | ssh root@SERVER_IP 'tar -xzf - -C /opt/vaultwarden'
   ```
   (Use your `INSTALL_DIR`. The `test -z` stops if the directory is not empty.)
3. 🗄️ `./scripts/bootstrap.sh`: it keeps the restored `vw-data` and `caddy-data`.
4. Log in and check the item count. Clients keep trusting the certificate because the CA was
   restored.
5. Set up backups again (`setup-backup.sh`).
