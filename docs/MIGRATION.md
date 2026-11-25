# Migrating from an existing Bitwarden / Vaultwarden

## Recommended: encrypted export / import
1. On the **new** server create your account (sign-ups still open, `docs/INSTALL.md` §6).
2. On the **old** server (web vault): Tools → Export vault → format **`.json (Encrypted)`** →
   type **Password protected** → choose a file password → export.
   Do not use "Account restricted": it cannot be imported into a different account.
3. On the **new** server: Tools → Import data → `Bitwarden (json)` → file → file password.
4. Compare item counts. Items in the trash are not exported; that is expected.
   Attachments are **not** included in exports; download and re-attach them manually.
5. Delete the exported file (and empty the OS trash).
6. Close sign-ups (`docs/INSTALL.md` §6).

Organisations, collections and Sends need extra steps (organisation export/import); the
basic export covers your personal vault.

## From other password managers
Bitwarden's importer supports many formats (1Password, KeePass, LastPass, browser CSV…):
Tools → Import data → pick the source format. Unencrypted CSV exports contain every
password in plain text: export, import, delete immediately, never store them.

## Alternative: copy the database (Vaultwarden → Vaultwarden)
Keeps everything (account, attachments, organisations) but requires care:
1. Old server: `docker exec vaultwarden /vaultwarden backup` creates a consistent
   `db_<timestamp>.sqlite3` in its data dir. **Never copy a running `db.sqlite3` + `-wal`/`-shm`.**
2. New server: Vaultwarden version **equal or newer**. Stop it: `docker compose stop vaultwarden`.
   Back up its (empty) `vw-data` first.
3. Copy the snapshot as `vw-data/db.sqlite3`, plus `rsa_key.pem`, `attachments/`, `sends/`,
   `config.json` (if present).
4. `docker compose start vaultwarden`, log in with your old credentials.
5. Delete the copies from any intermediate machine.

## Afterwards
Switch every client to the new server (`docs/CLIENTS.md`), verify for a while, and only then
decommission the old server. Remove its CA from your devices.
