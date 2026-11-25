# Trusting the server certificate on your devices

Caddy creates its own certificate authority (CA) on the server. Each device must trust that
CA once. Only the **public** certificate `vaultwarden-root.crt` is copied. Never copy
`root.key` from `caddy-data`.

## Get the certificate and verify it

🖥️ (key-based SSH to the server):
```bash
scp root@SERVER_IP:/opt/vaultwarden/vaultwarden-root.crt .
openssl x509 -in vaultwarden-root.crt -noout -subject -fingerprint -sha256
```
(Use your `INSTALL_DIR` if it differs.) The fingerprint **must match** the one printed by
`bootstrap.sh`. Without SSH: on the server run `cat .../vaultwarden-root.crt` and paste the
text, including the `BEGIN`/`END` lines, into a file on the client.

Every Caddy CA is called `Caddy Local Authority - <year> ECC Root`. Tell them apart by
fingerprint, and give the file a distinct name.

## Linux

| Distro | Commands |
|---|---|
| Arch / Manjaro / Omarchy | `sudo cp vaultwarden-root.crt /etc/ca-certificates/trust-source/anchors/` then `sudo update-ca-trust` |
| Debian / Ubuntu / Mint | `sudo cp vaultwarden-root.crt /usr/local/share/ca-certificates/` then `sudo update-ca-certificates` |
| Fedora / RHEL | `sudo cp vaultwarden-root.crt /etc/pki/ca-trust/source/anchors/` then `sudo update-ca-trust` |

Check: `curl -sI https://SERVER_IP/ | head -1` gives `HTTP/2 200` without `-k`.

Chromium-based browsers and Electron apps (incl. Bitwarden Desktop) on Linux may use the NSS
store instead. If they still complain after a **full** restart:
```bash
certutil -d sql:$HOME/.pki/nssdb -A -t "C,," -n "Vaultwarden local CA" -i vaultwarden-root.crt
```
(`certutil` is in `nss` / `libnss3-tools`.)

## macOS
```bash
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain vaultwarden-root.crt
```
Restart the browser.

## Windows 10/11
Admin PowerShell: `certutil -addstore -f Root vaultwarden-root.crt`
(or `certmgr.msc` → Trusted Root Certification Authorities → Import). Restart the browser.

## Firefox (any OS)
Firefox has its own store: Settings → Privacy & Security → Certificates → View Certificates →
Authorities → Import → tick "Trust this CA to identify websites". On Windows/macOS you can
instead set `security.enterprise_roots.enabled` to `true` in `about:config`.

## Android
1. Copy `vaultwarden-root.crt` to the phone (USB, or `adb push vaultwarden-root.crt /sdcard/Download/`).
2. Settings → search **"CA certificate"** (often Security → Encryption & credentials →
   Install a certificate → CA certificate). A screen lock is required. Android shows a
   warning: that is expected for any user-installed CA.
3. Test in Chrome: `https://SERVER_IP` must open without a warning.
4. Bitwarden app: on the login screen choose **Self-hosted**, server URL `https://SERVER_IP`.

If Chrome works but the Bitwarden app reports a certificate error, the app is not trusting
user CAs: note it in `local/STATE.md` and see `docs/TROUBLESHOOTING.md`.

## iOS / iPadOS
1. Send the `.crt` to the device (AirDrop, mail) and open it → "Profile downloaded".
2. Settings → General → VPN & Device Management → install the profile.
3. Settings → General → About → Certificate Trust Settings → enable full trust for it.
4. Bitwarden app → Self-hosted → `https://SERVER_IP`.

## Bitwarden apps and extensions
On the login screen pick the region/server selector → **Self-hosted** → Server URL
`https://SERVER_IP` → save → log in.

## When you change servers
A new Caddy CA (new server, lost `caddy-data`) must be installed again on every device. A
restored backup includes `caddy-data`, so clients keep trusting it. Remove CAs of servers
you have decommissioned.
