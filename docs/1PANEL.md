# Optional: running it under 1Panel

[1Panel](https://1panel.pro) is a web panel for managing Docker, files and cron. It is
**optional**. The default setup (plain Docker Compose + systemd timer) has fewer moving parts.

Consider the trade-off: the panel is an extra web service with root-level power on the same
machine as your password vault. If you install it:
- use a long unique panel password and the "security entrance" path,
- keep it LAN-only (never port-forward it),
- keep it updated.

## Setup
1. Install 1Panel following the official instructions on <https://1panel.pro> (its installer
   is interactive: port, user, password). It installs Docker if missing; `bootstrap.sh` then
   detects and reuses it.
2. In the repo `.env`: `INSTALL_DIR=/opt/1panel/docker/compose/vaultwarden`
3. Run `./scripts/bootstrap.sh` as in `docs/INSTALL.md`.
4. In 1Panel → Containers → Compose the `vaultwarden` project should appear. If it does not,
   create it there pointing to the existing `docker-compose.yml` in `INSTALL_DIR`.

## Backups
Recommended: keep the systemd timer from `setup-backup.sh`, even with 1Panel.

If you prefer a 1Panel cron job instead (Cron Jobs → Shell, Owner `root`, Executor `bash`,
script `INSTALL_DIR/vw-backup.sh`): 1Panel runs it via `sudo`, so install it:
`apt install -y sudo`. Otherwise the job fails with `exec: "sudo": executable file not found`.
Don't enable both the timer and the cron job.

## Pitfalls
- 1Panel manages the compose file. Edits in the panel and edits from `bootstrap.sh` can
  overwrite each other. Pick one place to change config (recommended: repo `.env` + `bootstrap.sh`)
  and compare with `docker inspect` when in doubt.
- Do not rename the containers (`vaultwarden`, `caddy`); the scripts use these names.
- The file manager is under System → File (Terminals → Hosts is for SSH hosts).
