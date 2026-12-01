# Remote disk unlock over SSH (headless server)

With full-disk encryption (LUKS) the server stops at boot and waits for the passphrase. If it
runs without a monitor (behind the sofa, in a cupboard), you can type the passphrase over SSH
instead. A tiny SSH server, **dropbear**, runs inside the initramfs (the small system that
starts before the disk is unlocked), accepts only your SSH keys, and asks for the passphrase.

```
power on ─► initramfs + dropbear on port 2222 ─► you: ssh -p 2222 root@SERVER_IP
          ─► passphrase ─► disk unlocked ─► normal boot ─► Vaultwarden is up
```

**Trade-off:** the initramfs lives unencrypted in `/boot`. Someone with physical access could
replace it to capture your passphrase the next time you unlock (an "evil maid" attack). For a
home server this is usually acceptable; your vault items stay end-to-end encrypted anyway.

## Before you start
- The server boots with LUKS and has a **static IP** (`docs/INSTALL.md` §3).
- Your SSH key login as root works: `ssh root@SERVER_IP hostname`.
- A monitor and keyboard are still attached for the first test.
- Each computer you want to unlock from has its own SSH key (see the end of this page).

## 1. Power on automatically after a power cut (BIOS, one-time, at the server)
Otherwise the server stays off after an outage and nothing can be unlocked. Reboot, open the
BIOS setup (HP: **F10**, many others: Del/F2) and set the power-loss option to **On / Power On**.
On HP thin clients: *Advanced → Power-On Options → After Power Loss = On*.

✅ Later test: unplug the running server for 10 s, plug it back in. It must start by itself.

## 2. Install dropbear for the initramfs (🗄️ server)
```bash
apt update && apt install -y dropbear-initramfs
```
A warning about missing `authorized_keys` is expected at this point.

## 3. Configure dropbear (🗄️ server)
Port 2222 (so your SSH client keeps separate host keys for the boot stage), key-only login, no
forwarding, idle timeout 5 min, and the login goes **straight to the unlock prompt**:
```bash
sed -i 's/^#\?DROPBEAR_OPTIONS=.*/DROPBEAR_OPTIONS="-I 300 -j -k -p 2222 -s -c cryptroot-unlock"/' /etc/dropbear/initramfs/dropbear.conf
grep ^DROPBEAR_OPTIONS /etc/dropbear/initramfs/dropbear.conf
```

Allow the same SSH public keys that may log in as root. Review them first and keep only keys
of **your own computers** (skip keys created on the server itself, e.g. `root@<hostname>`):
```bash
awk '{print NR": "$1, substr($2,1,16)"...", $3}' /root/.ssh/authorized_keys
```
Then copy the ones you want (example: all lines except those ending in `@$(hostname)`):
```bash
grep -v "@$(hostname)\$" /root/.ssh/authorized_keys > /etc/dropbear/initramfs/authorized_keys
chmod 600 /etc/dropbear/initramfs/authorized_keys
awk '{print $1, substr($2,1,16)"...", $3}' /etc/dropbear/initramfs/authorized_keys
```

## 4. Network during boot (🗄️ server)
The initramfs needs its own network settings. This reads them from the running system and
writes them to a separate file (the main config stays untouched):
```bash
IFACE=$(ip -4 route show default | awk '{print $5; exit}')
GW=$(ip -4 route show default | awk '{print $3; exit}')
CIDR=$(ip -4 -o addr show dev "$IFACE" scope global | awk '{print $4; exit}')
P=${CIDR#*/}; M=$(( 0xffffffff ^ ((1 << (32 - P)) - 1) ))
MASK="$(( (M>>24)&255 )).$(( (M>>16)&255 )).$(( (M>>8)&255 )).$(( M&255 ))"
echo "IP=${CIDR%/*}::${GW}:${MASK}:$(hostname):${IFACE}:off" | tee /etc/initramfs-tools/conf.d/dropbear-ip
```
Check the printed line: `IP=<server ip>::<gateway>:<netmask>:<hostname>:<interface>:off`.
(Using a DHCP reservation instead of a static IP? Write `IP=:::::<interface>:dhcp` instead.)

## 5. Rebuild the initramfs and check it (🗄️ server)
```bash
update-initramfs -u -k all
lsinitramfs /boot/initrd.img-$(uname -r) | grep -E 'sbin/dropbear$|authorized_keys|cryptroot-unlock|conf.d/dropbear-ip'
DRV=$(basename "$(readlink /sys/class/net/$(ip -4 route show default | awk '{print $5; exit}')/device/driver)")
lsinitramfs /boot/initrd.img-$(uname -r) | grep -m1 "/$DRV.ko" || echo "WARNING: network driver $DRV is missing from the initramfs"
```
✅ Expected: `usr/sbin/dropbear`, an `authorized_keys`, `cryptroot-unlock`, `conf/conf.d/dropbear-ip`,
and the network driver (`.ko`). Note the dropbear host key fingerprint, you will compare it
on the first connection:
```bash
ssh-keygen -lf /etc/dropbear/initramfs/dropbear_ed25519_host_key.pub
```

## 6. Test (monitor still attached)
1. 🗄️ `systemctl reboot`. Wait for the passphrase prompt on the screen. **Don't type it there.**
2. 🖥️ From your computer (in your own terminal):
   ```bash
   ssh -p 2222 root@SERVER_IP
   ```
   On the first connection compare the fingerprint with step 5, answer `yes`, then type the
   disk passphrase. Expected: `... set up successfully`, then the connection closes.
3. 🖥️ After about a minute: `ssh root@SERVER_IP 'hostname; docker ps'`: both containers `Up`.

If step 2 fails, type the passphrase at the keyboard and see `docs/TROUBLESHOOTING.md`.
When it works, do the power-loss test from step 1. Then the monitor can go.

## Unlocking later
After any reboot or power cut, from any computer whose key you added:
```bash
ssh -p 2222 root@SERVER_IP
```
Works the same from Windows (PowerShell), macOS and Linux. The phone works too, with an SSH app
that supports key login (e.g. Termux on Android); add the phone's public key like any other.

## Adding another computer's key later
1. On the new computer, create a key if it has none (Windows: PowerShell, others: terminal):
   ```bash
   ssh-keygen -t ed25519 -C "name-of-this-computer"
   ```
   Press Enter for the default location; set a passphrase for the key if you like.
2. Show the **public** key and copy the single line starting with `ssh-ed25519`:
   - Windows: `Get-Content $env:USERPROFILE\.ssh\id_ed25519.pub`
   - macOS/Linux: `cat ~/.ssh/id_ed25519.pub`

   Never copy the file without `.pub`: that is the private key.
3. 🗄️ On the server, add it to both places and rebuild:
   ```bash
   K='ssh-ed25519 AAAA...paste... name-of-this-computer'
   for f in /root/.ssh/authorized_keys /etc/dropbear/initramfs/authorized_keys; do
     grep -qxF "$K" "$f" || echo "$K" >> "$f"
   done
   update-initramfs -u -k all
   ```
To remove a computer (lost laptop), delete its line from both files and run
`update-initramfs -u -k all` again.
