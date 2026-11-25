#!/usr/bin/env python3
"""Serve install/preseed.cfg to the Debian installer on the server.

Run on YOUR computer (Windows, macOS or Linux), on the same network as the server:

    python install/serve-preseed.py            (Windows: py install\\serve-preseed.py)

Options:
    --no-encryption   install WITHOUT full-disk encryption (boots unattended after a power
                      cut, but anyone who takes the disk can read the vault data files)
    PATH.pub          use this SSH public key instead of the default one

It adds your SSH public key to the preseed, so after installation you can log in to the
server as root with that key (password login over SSH stays disabled). Leave it running
until the installer has started, then press Ctrl+C.
"""
import http.server
import pathlib
import socket
import subprocess
import sys

PORT = 8000
HERE = pathlib.Path(__file__).resolve().parent
SSH_DIR = pathlib.Path.home() / ".ssh"


def find_public_key(arg):
    if arg:
        return pathlib.Path(arg)
    for name in ("id_ed25519.pub", "id_ecdsa.pub", "id_rsa.pub"):
        p = SSH_DIR / name
        if p.is_file():
            return p
    print("No SSH key found. Creating one (press Enter for no passphrase, or set one)...")
    SSH_DIR.mkdir(mode=0o700, exist_ok=True)
    try:
        subprocess.run(["ssh-keygen", "-t", "ed25519", "-f", str(SSH_DIR / "id_ed25519")], check=True)
    except (OSError, subprocess.CalledProcessError):
        sys.exit("ERROR: could not run ssh-keygen. Install OpenSSH Client "
                 "(Windows: Settings > System > Optional features) and try again.")
    return SSH_DIR / "id_ed25519.pub"


def load_key(path):
    if path.suffix != ".pub":
        sys.exit(f"ERROR: {path} is not a .pub file. Never use a private key here.")
    key = path.read_text(encoding="utf-8").strip().splitlines()[0]
    if not key.startswith(("ssh-", "ecdsa-")) or "'" in key or '"' in key:
        sys.exit(f"ERROR: {path} does not look like an SSH public key.")
    return key


def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.0.2.1", 9))  # no packet is sent; just picks the LAN interface
        return s.getsockname()[0]
    except OSError:
        return "<this-computer-ip>"
    finally:
        s.close()


def main():
    sys.stdout.reconfigure(line_buffering=True)
    args = sys.argv[1:]
    no_encryption = "--no-encryption" in args
    rest = [a for a in args if a != "--no-encryption"]
    key_path = find_public_key(rest[0] if rest else None)
    key = load_key(key_path)
    preseed = (HERE / "preseed.cfg").read_text(encoding="utf-8")
    if no_encryption:
        old = "d-i partman-auto/method string crypto"
        assert old in preseed, "preseed.cfg changed: cannot switch off encryption"
        preseed = preseed.replace(old, "d-i partman-auto/method string lvm")
    preseed += (
        "d-i preseed/late_command string in-target mkdir -p /root/.ssh; "
        f"in-target sh -c 'echo \"{key}\" >> /root/.ssh/authorized_keys'; "
        "in-target chmod 700 /root/.ssh; in-target chmod 600 /root/.ssh/authorized_keys\n"
    )
    body = preseed.encode("utf-8")

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.split("?")[0] != "/preseed.cfg":
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            print(f">>> preseed sent to {self.client_address[0]}. Installation is starting; you can press Ctrl+C.")

        def log_message(self, *args):
            pass

    url = f"http://{lan_ip()}:{PORT}/preseed.cfg"
    print(f"SSH key for root: {key_path}")
    print("Disk encryption: " + ("OFF (--no-encryption)" if no_encryption else "ON (LUKS; you will set a passphrase)"))
    print()
    print("On the server, in the Debian installer menu choose:")
    print("    Advanced options  ->  Automated install")
    print("and when asked for the preconfiguration file, type:")
    print()
    print(f"    {url}")
    print()
    print("If a firewall window pops up, allow access on PRIVATE networks.")
    print("Waiting for the installer... (Ctrl+C to stop)")
    try:
        http.server.ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")


if __name__ == "__main__":
    main()
