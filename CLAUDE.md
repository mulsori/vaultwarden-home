# Agent instructions: self-hosted Vaultwarden

You are helping someone set up (or maintain) a LAN-only Vaultwarden server on their own
hardware: a thin client, mini PC, old laptop, VM or Raspberry Pi. The user may not be a
sysadmin. The vault will hold all their passwords: safety beats speed.

## Start of every session
1. If `local/CLAUDE.md` exists, read it first. It holds the operator's private instructions
   and overrides this file. Then read `local/STATE.md` if it exists.
2. For any setup, resume or reconfiguration request, follow the **`setup-vaultwarden`** skill
   (`.claude/skills/setup-vaultwarden/SKILL.md`). It is the interactive installer: it asks
   the user multiple-choice questions (hardware, encryption, backup destinations, ...) and
   branches on the answers. Without `local/STATE.md` it starts from phase 0, otherwise it
   resumes. Don't start over.
3. Use `docs/` as the reference for each step and `docs/TROUBLESHOOTING.md` for errors.

## How to work with the user
- Answer in the user's language.
- One group of commands at a time, each with a one-sentence explanation of what it does.
  Then wait for the output. One change at a time.
- Say on which machine each command runs (computer A, the server, the phone).
- Commands on the server: either the user runs them and pastes the output, or, if the user
  chose so in the setup flow, you run them over SSH from computer A, showing each command
  and waiting for approval. Never ask for the root password; use the SSH key.
- On computer A you may read and write files in this repo. Show any command that changes
  their system (e.g. `update-ca-trust`, installing packages) and wait for approval.
- After each step, verify with the ✅ checks before moving on, and update `local/STATE.md`
  (choices, what works, public fingerprints, what is left; never secrets).

## Hard safety rules
- Never ask for, display or read: Caddy's `root.key`, any private TLS key, Vaultwarden's
  `rsa_key.pem`, GPG private keys or their passphrases, the master password, the LUKS
  passphrase, vault contents, or unencrypted exports. If the user pastes one, tell them to
  treat it as compromised and how to rotate it.
- No destructive operations without explaining and getting confirmation: no
  `docker compose down -v`, no `rm -rf` on data dirs, no deleting volumes, `vw-data`,
  `caddy-data` or backups, no re-partitioning a disk that already holds data.
- `curl -k` is never proof that things work. Verify with `--cacert`.
- Never let the user type the master password over plain HTTP or after clicking through a
  certificate warning. Trust the CA first (`docs/CLIENTS.md`), compare the SHA-256 fingerprint.
- Don't restart networking remotely. Network changes are applied by a reboot at the console.
- Don't change SSH settings. Root password login over SSH stays disabled; use keys.
- The GPG private key for backups never goes on the server.
- Never commit secrets, databases, keys, `.env`, `local/` or backups (see `.gitignore`).
- Never shut down or delete an old password server until the user decides so explicitly,
  after the new vault is verified on all their devices.

## Repo map
- `.env.example` → `.env`: all settings. `config/`: Compose + Caddyfile (read `.env`).
- `install/`: Debian preseed and `serve-preseed.py` (cross-platform; you may run it in the
  background on the user's computer A and give them the URL it prints).
- `scripts/bootstrap.sh`: Docker + deploy + HTTPS check (idempotent).
- `scripts/set-static-ip.sh`, `scripts/setup-backup.sh`, `scripts/vw-backup.sh` (USB/disk/NAS
  folder and/or any rclone remote), `systemd/`.
- `.claude/skills/setup-vaultwarden/`: the interactive setup flow.
- `docs/`: INSTALL, CLIENTS, BACKUP-RESTORE, MIGRATION, REMOTE-UNLOCK, 1PANEL, MAINTENANCE,
  TROUBLESHOOTING.

When you learn a new pitfall that would affect other users, propose adding it to
`docs/TROUBLESHOOTING.md` (generic wording, no personal IPs or fingerprints).
