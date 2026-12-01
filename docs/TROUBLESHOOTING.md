# Troubleshooting and known pitfalls

## Install

**Installer cannot fetch the preseed file.** Your computer's firewall blocks port 8000
(`sudo ufw allow 8000/tcp`), the two machines are on different networks, or the URL has a typo.
Test from another device: `curl http://<computer-ip>:8000/preseed.cfg`.

**Network card not detected / no network in the installer.** The netinst image includes
non-free firmware. Use a cable (Wi-Fi is not configured by the preseed).

**Installer asks many questions.** It did not load the preseed. Use *Advanced options →
Automated install*, or add `auto url=...` to the kernel line.

## bootstrap.sh

**`this machine does not have SERVER_IP`.** The static IP is not active yet (step 3 of
`INSTALL.md`). Docker cannot bind ports to an address the host does not have.

**`docker pull` fails with a DNS error (queries to `::1` / `127.0.0.1`).** `/etc/resolv.conf`
points to a resolver that does not exist. Set real servers (`nameserver 1.1.1.1`) and check it
survives a reboot. `set-static-ip.sh` writes it from `SERVER_DNS`.

**`curl: (35) ... tlsv1 alert internal error` on `https://IP`.** Caddy picked no certificate.
Clients send no SNI for an IP address, and inside Docker Caddy sees its container address. The
`default_sni {$SERVER_IP}` global option in `config/Caddyfile` fixes this; make sure it is there
and `SERVER_IP` reaches the container (`docker exec caddy env | grep SERVER_IP`), then `docker restart caddy`.

**`HTTP/2 502` from Caddy.** Caddy cannot reach `vaultwarden:80`. Both services must be on the
same Docker network (`vaultnet`). Check `docker inspect` of both containers.

**`curl -k` works but `--cacert` fails.** You are testing against a different CA than the one
you copied (e.g. `caddy-data` was recreated). Copy `root.crt` again and re-check fingerprints.

## Remote unlock (dropbear)

**`ssh -p 2222` times out.** The initramfs has no network. Check at the console (the boot
messages show `IP-Config:` lines): wrong interface name or IP in
`/etc/initramfs-tools/conf.d/dropbear-ip`, or the network driver is missing from the initramfs
(step 5 of `docs/REMOTE-UNLOCK.md`). Fix, `update-initramfs -u -k all`, reboot.

**`Permission denied (publickey)`.** Your key is not in `/etc/dropbear/initramfs/authorized_keys`,
or you changed that file without running `update-initramfs -u -k all` afterwards.

**`WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED` on port 2222.** Expected only if you
reinstalled the server or regenerated the dropbear keys. Verify the new fingerprint at the
console (`ssh-keygen -lf /etc/dropbear/initramfs/dropbear_ed25519_host_key.pub`), then
`ssh-keygen -R "[SERVER_IP]:2222"`. If you changed nothing, do not connect: someone may have
tampered with the server.

**The server is off after a power cut.** Set "After Power Loss = On" in the BIOS.

## Clients

**Browser still shows `ERR_CERT_AUTHORITY_INVALID` after installing the CA.** Browsers read
the store at start-up: quit **completely** (including background processes) and start again.
Chromium on Linux may need the NSS store (`docs/CLIENTS.md`). Firefox has its own store.

**Two CAs with the same name.** Every Caddy CA is named `Caddy Local Authority - <year> ECC
Root`. Compare SHA-256 fingerprints (`openssl x509 -in FILE -noout -fingerprint -sha256`) and
use distinct file names in the trust anchors directory (same name = overwrite).

**Android: Chrome trusts the server, the Bitwarden app does not.** Some app builds ignore
user-installed CAs. Check the app version, reinstall the CA, and report your findings (with
the app version) in an issue so this section can be made precise.

## Backups

**1Panel cron: `exec: "sudo": executable file not found in $PATH`.** 1Panel runs jobs via
`sudo`: `apt install -y sudo` (run `apt update` first if apt returns 404). Or use the systemd
timer instead.

**`... is not mounted (USB unplugged / NAS unreachable?)`.** The script refuses to write
into an empty mount folder on the server's own disk. USB: `lsblk -f`, compare with
`BACKUP_UUID`, `mount /mnt/backup`. NAS: check the NAS is on, `mount /mnt/backup`, look at
`journalctl -b | grep -i cifs`.

**rclone: `didn't find section in config file` or token errors.** The remote name in
`BACKUP_RCLONE_REMOTE` (before `:`) must match `rclone listremotes`. Expired OAuth token:
`rclone config reconnect <remote>:` (on a headless server, use `rclone authorize` on
computer A again). The backup service runs with `HOME=/root`, so configure rclone as root.

**Never copy the live SQLite database** (`db.sqlite3` with `-wal`/`-shm`). Use
`docker exec vaultwarden /vaultwarden backup`, which the backup script does.

## Migration

**Import fails or the account does not match.** The export was "Account restricted"; export
again as "Password protected". Trash items and attachments are not exported (expected
difference in counts).

## General

**SSH as root with a password does not work.** Intended (Debian default). Use your SSH key.
To move a public file without SSH, `cat` it on the server and paste the text on the client.
