# Install guide: from a blank machine to a working vault

Two machines are involved. Each step says where it happens:
- 🖥️ **Computer A**: your normal computer (Windows, macOS or Linux). Commands are typed here.
- 🗄️ **Server**: the machine that will hold the vault. You sit at it only for the install and to type the disk
  password after a restart. Everything else reaches it from computer A over SSH.

Run one block, check the expected result, then continue.

**Which hardware?** This guide installs Debian 13 on any **x86-64** machine (thin client,
mini PC, old laptop/desktop) or a **virtual machine** (attach the ISO as a virtual CD; 2 vCPU,
2 GB RAM, 16 GB disk, bridged network). Other cases:
- **Already runs Debian or Ubuntu:** skip to §2 (check that ports 80/443 are free: `ss -tlnp`).
- **Raspberry Pi / ARM (64-bit):** flash *Raspberry Pi OS Lite (64-bit)* with Raspberry Pi
  Imager (set hostname, enable SSH with your public key only), then continue at §2.
  Full-disk encryption is not covered for the Pi.

## 0. Prepare

1. Pick the server's IP: a free address in your LAN, ideally **outside** the router's DHCP
   range (e.g. `192.168.1.50`). Write it down; it becomes `SERVER_IP`.
2. 🖥️ Download the Debian 13 **netinst** amd64 ISO from <https://www.debian.org/CD/netinst/>
   and check its SHA-256 against `SHA256SUMS` from the same page.
3. 🖥️ Write it to USB stick #1 (this erases the stick):
   - **Windows:** [Rufus](https://rufus.ie): select the stick and the ISO, Start. If asked,
     choose "Write in DD image mode".
   - **macOS / Windows / Linux:** [balenaEtcher](https://etcher.balena.io).
   - **Linux terminal:** `sudo dd if=debian-13.*-amd64-netinst.iso of=/dev/sdX bs=4M status=progress oflag=sync`.
     **Check `/dev/sdX` with `lsblk` first. `dd` overwrites whatever you point it at.**
4. 🗄️ Connect the server to the router **by cable**, plus a monitor and keyboard.

**Boot menu key** at power-on: HP F9, Dell/Lenovo/Fujitsu F12, ASUS F8, Acer F12, Intel NUC
F10. If the stick is not listed, allow USB boot in the BIOS setup. The install erases the
server's whole disk.

**Disk encryption** is on by default: a stolen server is useless, but after every power cut
someone must type the passphrase. For a server without a monitor you can type it over SSH
instead (`docs/REMOTE-UNLOCK.md`, after §3). To install without encryption, add
`--no-encryption` to the command in §1.

## 1. Install Debian (unattended)

🖥️ On computer A, in the repo folder, start the preseed server:
```bash
python3 install/serve-preseed.py        # Windows: py install\serve-preseed.py
```
It finds your SSH key (or creates one: press Enter at the questions), adds the public key to
the answers for the installer, and prints an address like
`http://192.168.1.20:8000/preseed.cfg`. **Leave it running.**
If a firewall window appears (Windows), allow access on **private** networks. On Linux with
`ufw`: `sudo ufw allow 8000/tcp` (remove it afterwards: `sudo ufw delete allow 8000/tcp`).

🗄️ At the server: plug in USB stick #1, power on, press the boot menu key, choose the USB stick.
In the Debian menu choose **Advanced options → Automated install**. The installer sets up
the network and asks for the *location of initial preconfiguration file*: type the address
from computer A and press Enter. Computer A prints `preseed sent to ...`.

You will be asked only for:
- the **root password** (long, unique; store it in a safe place outside this vault too),
- the **disk encryption passphrase** (LUKS). Write it on paper. Without it the server and
  everything on it is gone. It must be typed at the console after every reboot,
- the target disk, only if there is more than one,
- **"Write the changes to disks?"**: the last chance to abort before erasing.

The installer then wipes the encrypted area, installs, and reboots. Remove the USB stick.

✅ Check: 🗄️ at the server, type the disk passphrase (if encrypted), log in as `root`, run `ip -4 addr`
and note the address next to `inet` (not `127.0.0.1`). 🖥️ Stop the preseed server with Ctrl+C.

From now on you work at computer A. The SSH client is built into Windows 10/11, macOS and Linux.

## 2. Get this repo onto the server

🖥️ `ssh root@<dhcp-address>` (key login; root password login over SSH is disabled on purpose).

🗄️
```bash
git clone https://github.com/mulsori/vaultwarden-home.git /root/vaultwarden-home
cd /root/vaultwarden-home
cp .env.example .env && chmod 600 .env
nano .env
```
Set `SERVER_IP`. For 1Panel also set `INSTALL_DIR` (see `docs/1PANEL.md`). Save with Ctrl+O, Enter, Ctrl+X.

## 3. Static IP

Choose one:
- **DHCP reservation (easiest, no risk):** in your router, reserve `SERVER_IP` for the
  server's MAC address (`ip link` shows it as `link/ether`). Reboot the server.
- **Static config on the server:**
  🗄️ `./scripts/set-static-ip.sh` shows the detected interface, gateway and DNS, asks for
  confirmation, writes `/etc/network/interfaces` (with a backup), and asks you to reboot.
  Reboot **at the console** (`systemctl reboot`) and type the LUKS passphrase.

✅ Check: 🖥️ `ssh root@SERVER_IP` works. 🗄️ `ping -c2 deb.debian.org` works.

**Headless server with disk encryption?** Set up remote unlock now, while the monitor is still
attached: `docs/REMOTE-UNLOCK.md`.

## 4. Deploy Vaultwarden

🗄️
```bash
cd /root/vaultwarden-home
./scripts/bootstrap.sh
```
It installs Docker from Docker's official apt repository, copies the config to `INSTALL_DIR`,
starts the containers, and checks HTTPS **with certificate verification**.

✅ Expected ending: `OK: Vaultwarden is up at https://SERVER_IP` and a SHA-256 fingerprint.
Write the fingerprint into `local/STATE.md`. On errors see `docs/TROUBLESHOOTING.md`.

## 5. Trust the server's certificate

Follow `docs/CLIENTS.md` for your computer first. Compare the fingerprint with the one from
step 4. Then open `https://SERVER_IP` in the browser: **no certificate warning** must appear.
If you see one, do not continue and do not click through it.

## 6. Create your account and close sign-ups

1. In the browser: **Create account**. Choose a strong master password and store an
   emergency copy offline (paper in a safe place). Nobody can recover it for you.
2. 🗄️ Close sign-ups and apply:
   ```bash
   cd /root/vaultwarden-home
   sed -i 's/^SIGNUPS_ALLOWED=.*/SIGNUPS_ALLOWED=false/' .env
   ./scripts/bootstrap.sh
   ```
3. ✅ Check:
   ```bash
   docker inspect vaultwarden --format '{{range .Config.Env}}{{println .}}{{end}}' | grep SIGNUPS
   ss -tlnp | grep -E ':(80|443|8080)\b'
   ```
   Expected: `SIGNUPS_ALLOWED=false`. Ports 80/443 listen only on `SERVER_IP`, nothing on 8080.

## 7. Move your data in (optional)

From another Bitwarden/Vaultwarden or another password manager: `docs/MIGRATION.md`.

## 8. Backups

Choose one or more destinations: USB stick/disk, NAS share, cloud drive, S3/B2 or SFTP.
`docs/BACKUP-RESTORE.md`: create a GPG key on computer A, put only the public key on the
server, prepare the destination(s), run `scripts/setup-backup.sh`, then **test a restore**. A backup is not done until a
restore test has passed.

## 9. Other devices

Phones, other computers, browser extensions: `docs/CLIENTS.md`. In every Bitwarden app choose
**Self-hosted** and enter `https://SERVER_IP`.

## 10. Afterwards

`docs/MAINTENANCE.md`: updates, monthly off-site backup copy, health checks.
