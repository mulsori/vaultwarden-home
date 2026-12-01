# Self-hosted Vaultwarden, set up by Claude

Turn a spare machine into your own password server:
[Vaultwarden](https://github.com/dani-garcia/vaultwarden) with HTTPS, LAN only,
optional full-disk encryption (unlockable over SSH, so the box can live without a monitor),
and daily encrypted backups wherever you want them.

You don't need to be a sysadmin. [Claude Code](https://claude.com/claude-code) runs on your
computer, asks you what you want, and guides you through the rest step by step.

**Works on:** thin clients (e.g. HP t620), mini PCs, old laptops/desktops, virtual machines,
Raspberry Pi (64-bit), or any machine already running Debian/Ubuntu.

**Backups to:** a USB stick or disk, a NAS, a cloud drive (Google Drive, OneDrive, Dropbox...),
S3/B2, or another machine over SFTP. Pick one or more; they are always encrypted first.

## What you need

- **Computer A**: your normal computer (Windows, macOS or Linux).
- **The server**: the machine that will hold the vault, connected to the same router
  (preferably by cable). For a fresh install: a monitor, a keyboard and a USB stick.

## Quick start

**On computer A**

1. Install [Claude Code](https://claude.com/claude-code), [Python 3](https://www.python.org/downloads/)
   and [Git](https://git-scm.com/downloads).
2. Open a terminal and run:
   ```bash
   git clone https://github.com/mulsori/vaultwarden-home.git
   cd vaultwarden-home
   claude
   ```
3. Type: **Set up my Vaultwarden server.**

Claude asks a few multiple-choice questions (hardware, disk encryption, where to keep backups...)
and then does what it can from computer A. You will do these things yourself:

**At the server** (Claude tells you when)

1. Boot it from the installer USB stick and choose **Advanced options → Automated install**.
2. Type the address Claude shows you on computer A (like `http://192.168.1.20:8000/preseed.cfg`).
   The installer downloads its answers from computer A and does the rest by itself.
3. Type a root password and a disk encryption password when asked, and confirm erasing the disk.
4. After it restarts, type the disk password.

From then on you stay at **computer A**: Docker, Vaultwarden, HTTPS, your account, backups
and your phones are all set up from there.

Prefer doing it without Claude? Follow [`docs/INSTALL.md`](docs/INSTALL.md).

## License and disclaimer

[MIT](LICENSE) © mulsori.

Provided **as is, without warranty of any kind**. You are responsible for your server, your
data and your backups. Test your restore before you rely on it.

This is an independent community project, not affiliated with or endorsed by the Vaultwarden
project or Bitwarden, Inc. "Bitwarden" is a trademark of Bitwarden, Inc.; other names belong
to their respective owners. Vaultwarden, Debian, Docker, Caddy and rclone are downloaded from
their official sources and are covered by their own licenses.
