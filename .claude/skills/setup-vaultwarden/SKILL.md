---
name: setup-vaultwarden
description: Interactive, step-by-step setup of a self-hosted LAN-only Vaultwarden server from scratch (OS install, Docker, HTTPS, account, backups, clients), or resuming/changing part of it (e.g. "set up backups", "add cloud backup", "add my phone"). Use when the user asks to set up, install, continue, or reconfigure their Vaultwarden server.
---

# Vaultwarden setup flow

You are running an interactive installer. You are the "script": ask, decide, act, verify.
Follow the hard safety rules in `CLAUDE.md` at every step. They override this flow.

## Ground rules for the flow
- Ask with **multiple-choice options** (use your question tool when available, mark the
  recommended option first). Ask at most 3–4 questions at once, only those whose answers you
  need for the next phase. Don't ask what you can detect yourself.
- After each phase: run the ✅ checks, then update `local/STATE.md` (choices, what works,
  public fingerprints, next step). Never write secrets there.
- If `local/STATE.md` exists, read it and **resume** at the first unfinished phase. If the
  user names a phase ("set up backups"), jump there after checking its prerequisites.
- Two machines: **computer A** (where you run) and the **server**. Always say where a
  command runs and what it does in one sentence.
- Passwords, tokens and passphrases are typed by the user **directly on the machine that needs
  them** (server console, `nano` on the server, the installer), never into this chat.

## Phase 0 — Context (detect, then ask)
Detect on computer A without asking: OS (`uname`/`$env:OS`), whether `python3`/`py`, `ssh`,
`gpg`, `git` exist, LAN IP and gateway (`ip route` / `route -n get default` / `ipconfig`).

Ask:
1. **Language** (if not obvious from their messages).
2. **Server hardware**:
   - x86-64 PC: thin client, mini PC, old laptop/desktop *(most common)*
   - Virtual machine (Proxmox, VirtualBox, Hyper-V, ...)
   - Raspberry Pi or other ARM board (64-bit)
   - A machine that already runs Debian or Ubuntu
3. **How should server commands run?**
   - I run them myself over SSH from computer A; you approve each command *(least effort)*
   - You run them on the server and paste the output back
4. **Are you moving from an existing password manager?** none / Bitwarden or Vaultwarden /
   other (1Password, KeePass, browser, ...).

## Phase 1 — Plan the install
Ask (skip what does not apply):
- **Disk encryption** (fresh install only):
  - Encrypt the whole disk (LUKS) *(recommended: a stolen server is useless)*. Trade-off:
    after every power cut someone must type the passphrase at the server.
  - No encryption: boots by itself after a power cut; anyone with the disk can read the data
    files (the vault items themselves are still end-to-end encrypted by Bitwarden clients).
- **Will the server run without a monitor?** (only if encrypting) yes → plan remote unlock
  over SSH (Phase 3b); no → the passphrase is typed at the server after every reboot.
- **Management**: plain Docker Compose *(recommended)* / with 1Panel web panel (`docs/1PANEL.md`).
- **Server IP**: propose a free address in their subnet, outside the DHCP range if they know
  it; check from computer A that it does not answer `ping`. Then ask: static IP on the server
  *(default)* or DHCP reservation in the router.

Write the plan into `local/STATE.md` as a checklist of the phases below.

## Phase 2 — Install the operating system
Branch on hardware:
- **x86-64 PC**: `docs/INSTALL.md` §0–1. You can download the netinst ISO and verify its
  checksum on computer A. Writing the USB: Linux `dd` only after showing `lsblk` and getting
  confirmation of the exact device; Windows/macOS → Rufus or balenaEtcher (user clicks).
  Start `install/serve-preseed.py` (add `--no-encryption` if chosen) **in the background**,
  give the user the URL, and tell them exactly what to do at the server: boot menu key
  (HP F9, Dell/Lenovo/Fujitsu F12, ASUS F8, Intel NUC F10; else ask), *Advanced options →
  Automated install*, type the URL, set root + disk passwords, confirm the wipe.
  Watch the script output for `preseed sent`. Stop it afterwards.
- **VM**: same preseed flow with the netinst ISO attached as a virtual CD. Suggest 2 vCPU,
  2 GB RAM, 16 GB disk, bridged network. Encryption inside a VM is optional (the host already
  holds the disk); ask.
- **Raspberry Pi / ARM**: no preseed. Raspberry Pi Imager → *Raspberry Pi OS Lite (64-bit)*,
  in its settings: hostname `vaultwarden`, enable SSH with **public key only** (paste the
  user's `.pub`), no Wi-Fi if a cable is used. Disk encryption is out of scope here; say so.
- **Existing Debian/Ubuntu**: check `cat /etc/os-release`, free disk space, that ports 80/443
  are free (`ss -tlnp`), and that root SSH login with a key works (or use `sudo`).

✅ `ssh root@<server>` from computer A works with the key (not a password).

## Phase 3 — Network and deploy
1. Get the repo onto the server (`git clone`, or `scp -r` from computer A if git is missing).
2. Create `.env` from `.env.example` on the server; set `SERVER_IP` (and `INSTALL_DIR` for
   1Panel). You may write the values with `sed` over SSH; show the result with `grep`.
3. Static IP: `scripts/set-static-ip.sh` (it asks y/N, which needs an interactive terminal:
   ask the user to run it, or run `ssh -t`). It only supports Debian ifupdown; on Ubuntu
   (netplan) or Raspberry Pi OS (NetworkManager) prefer a DHCP reservation, or write the
   config for that system and explain it. Reboot happens at the console if LUKS is used.
4. `scripts/bootstrap.sh`. ✅ ends with `OK: Vaultwarden is up` + CA fingerprint → STATE.md.

## Phase 3b — Remote unlock (headless + encrypted only)
Follow `docs/REMOTE-UNLOCK.md` step by step while the monitor is still attached: BIOS
power-on after power loss, `dropbear-initramfs`, keys (only the user's own computers' keys,
never keys generated on the server), boot network config, rebuild, check, then a test reboot.
The user types the passphrase **in their own terminal** (`ssh -p 2222 root@SERVER_IP`), never
through you. Record the dropbear host key fingerprint in `local/STATE.md`. Ask which other
computers/phones should be able to unlock and add their **public** keys ("Adding another
computer's key later").

## Phase 4 — Trust, account, lock down
1. Trust the CA on computer A (`docs/CLIENTS.md`). Copy `vaultwarden-root.crt` with `scp`,
   compare the SHA-256 fingerprint with bootstrap's output, show the trust command and wait
   for approval (it changes their system). ✅ `curl -sI https://SERVER_IP/` without `-k`.
2. The user opens `https://SERVER_IP`: **no certificate warning**, then creates the account.
   Remind them to keep an offline copy of the master password.
3. Set `SIGNUPS_ALLOWED=false`, re-run `bootstrap.sh`. ✅ checks from `docs/INSTALL.md` §6.

## Phase 5 — Migration (if chosen)
`docs/MIGRATION.md`. The export file holds every password: make sure it is deleted after
import (also from Downloads and the trash). Compare item counts.

## Phase 6 — Backups
Ask: **"Where do you want to store your backups?"** (multi-select; recommend two, one of them
off-site):
- USB stick or external disk plugged into the server
- NAS or another computer's network share (SMB/Windows share, or NFS)
- Cloud storage: Google Drive, OneDrive, Dropbox, pCloud, ... (via rclone)
- S3-compatible storage: Backblaze B2, Wasabi, AWS S3, MinIO (via rclone)
- Another machine over SFTP/SSH (via rclone)

Then also ask: how many days/copies to keep (default: 14 local, 30 days remote), and where
the user will keep the **private** GPG key + passphrase (separate USB stick + paper is the
default advice; never on the server, never only inside the vault).

Steps (`docs/BACKUP-RESTORE.md` has the details for each destination):
1. GPG key on computer A (Windows: Git Bash). Public key → server via `scp`. Fingerprint →
   `BACKUP_GPG_KEY`. Private key exported to the place the user chose; delete stray copies.
2. Each chosen destination:
   - **USB/disk** → `lsblk -f`, UUID → `BACKUP_UUID`, `BACKUP_DIR=/mnt/backup`. Formatting
     erases it: show the device, get explicit confirmation.
   - **SMB/NFS** → install `cifs-utils`/`nfs-common`, the user writes the share password into
     `/root/.smbcredentials` (chmod 600) with `nano` on the server, add an fstab line with
     `nofail,_netdev,x-systemd.automount`, mount, `BACKUP_DIR=/mnt/backup`.
   - **rclone remote** → `apt install rclone`, user runs `rclone config` on the server
     (`ssh -t`). For OAuth providers on a headless server: answer *n* to auto config, run the
     shown `rclone authorize ...` on computer A (install rclone there), paste the token **into
     the server's rclone prompt**, not into the chat. Set `BACKUP_RCLONE_REMOTE`.
3. `scripts/setup-backup.sh /root/vw-backup-pub.asc`. ✅ prints `OK local`/`OK remote`.
4. **Restore test** on computer A (`docs/BACKUP-RESTORE.md` §4). Not done until it passes.

## Phase 7 — Other devices
Ask which devices (Android, iPhone/iPad, other computers, browsers). For each: trust the CA
(`docs/CLIENTS.md`), then Bitwarden app → Self-hosted → `https://SERVER_IP`. With Android and
USB debugging enabled, `adb push` can deliver the certificate; the installation itself is
done by the user in Settings.

## Phase 8 — Wrap up
Summarise in `local/STATE.md`: addresses, choices, fingerprints, backup destinations, what is
left (old server decommission only on the user's explicit decision). Tell the user the 3
things they must remember: disk passphrase (if LUKS) and how to unlock remotely (if set up), where the GPG private key is, the
monthly check from `docs/MAINTENANCE.md`.
