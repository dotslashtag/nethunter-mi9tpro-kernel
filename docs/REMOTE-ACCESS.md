# Remote access (SSH, adb-over-WiFi, KeX) + tmux

Working on the phone's touchscreen is painful. These give you the laptop keyboard instead.
Rule of thumb: **SSH + tmux** for command-line work (most of it), **KeX** only when you need a
GUI app.

---

## SSH into Kali (best for CLI)

In the Kali chroot (NetHunter Terminal, once):

```bash
passwd                 # set a root password for SSH
service ssh start      # start sshd in the chroot (or toggle sshd in NetHunter app → Kali Services)
ip -4 addr show wlan0  # note the phone's IP on your lab VLAN
```

From the laptop:

```bash
ssh root@<phone-ip>
```

If root login is refused, in `/etc/ssh/sshd_config` set `PermitRootLogin yes` and
`PasswordAuthentication yes`, then `service ssh restart`. Better: use SSH keys.

> Keep the phone on the **lab VLAN**. If your laptop is on another VLAN, allow TCP 22 from
> your laptop to the phone in the firewall.

---

## adb over WiFi (Android root shell when a USB adapter is plugged in)

A USB WiFi adapter takes the only USB-C port, so adb-over-USB is gone. Loading drivers needs
the **Android** root shell (`/vendor` isn't visible in the Kali chroot), so set up adb over
WiFi while still on USB, then unplug:

```powershell
adb tcpip 5555
adb connect <phone-ip>:5555
adb devices                 # shows <ip>:5555  device
# now unplug USB, plug the adapter; this still works:
adb shell su -c "insmod /vendor/lib/modules/88XXau.ko"
# when finished:
adb usb                     # close it so adb isn't open on the LAN
```

`adb tcpip` resets on reboot — redo it after a reboot.

---

## KeX — full Kali desktop (when you need a GUI)

KeX is NetHunter's built-in VNC desktop. The `-full` chroot already has it; don't install
RustDesk or set up VNC manually.

```bash
kex passwd             # set the KeX (VNC) password, once
kex &                  # start the desktop (display :1 → port 5901)
#   or use NetHunter app → KeX Manager → Start KeX
kex stop               # stop it when done
```

Connect from the laptop with a VNC viewer (TigerVNC / RealVNC) to `<phone-ip>:5901`.

**Encrypt it — tunnel VNC through SSH** (KeX/VNC is plaintext by default):

```powershell
ssh -L 5901:localhost:5901 root@<phone-ip>
# then point the VNC viewer at  localhost:5901
```

---

## tmux — keep sessions alive, split the screen

Why: a dropped SSH connection kills whatever's running — unless it's inside tmux. tmux also
lets one SSH session hold several shells. Everything is driven by a **prefix key**:
`Ctrl+b`, released, then a command key.

### Sessions (survive disconnects)

```bash
tmux                      # start a session
tmux new -s wifi          # start a named session ("wifi")
tmux ls                   # list sessions
tmux attach -t wifi       # re-attach after reconnecting
tmux kill-session -t wifi # close a session
```

| Keys | Action |
|---|---|
| `Ctrl+b` then `d` | **Detach** — leaves everything running in the background |
| `Ctrl+b` then `s` | List/switch sessions |
| `Ctrl+b` then `$` | Rename the current session |

Typical use: start a long capture, `Ctrl+b d` to detach, close the laptop, come back later
with `tmux attach` — the capture never stopped.

### Windows (tabs)

| Keys | Action |
|---|---|
| `Ctrl+b` then `c` | New window |
| `Ctrl+b` then `n` / `p` | Next / previous window |
| `Ctrl+b` then `0`–`9` | Jump to window by number |
| `Ctrl+b` then `,` | Rename window |
| `Ctrl+b` then `&` | Close window |

### Panes (split one screen)

| Keys | Action |
|---|---|
| `Ctrl+b` then `%` | Split **vertically** (left/right) |
| `Ctrl+b` then `"` | Split **horizontally** (top/bottom) |
| `Ctrl+b` then arrow | Move between panes |
| `Ctrl+b` then `z` | Zoom the current pane full-screen (toggle) |
| `Ctrl+b` then `x` | Close the current pane |

Great for WiFi work: one pane running `airodump-ng` (capture), another firing
`aireplay-ng` (deauth), side by side.

### Scrolling / copy mode

| Keys | Action |
|---|---|
| `Ctrl+b` then `[` | Enter scroll mode — PgUp/PgDn or arrows to scroll back |
| `q` | Leave scroll mode |

### A tiny config (optional)

`~/.tmux.conf` in the chroot, with mouse support and a bigger scroll buffer:

```tmux
# Mouse: click panes/windows, scroll with the wheel
set -g mouse on
# Keep more scrollback (default 2000 lines)
set -g history-limit 10000
# Start window/pane numbering at 1 (nicer with the number keys)
set -g base-index 1
setw -g pane-base-index 1
```

Reload after editing: `tmux source-file ~/.tmux.conf` (or restart tmux).

---

## Which to use

| Task | Use |
|---|---|
| aircrack / wifite / nmap / editing files | **SSH + tmux** |
| Loading a kernel module (`/vendor`) with an adapter plugged in | **adb over WiFi** (Android root shell) |
| Burp, a browser, Wireshark GUI | **KeX** (tunnelled over SSH) |
