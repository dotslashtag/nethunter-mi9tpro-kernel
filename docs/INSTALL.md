# Installing on the phone

This flashes **only the kernel** (plus its signed modules). Your LineageOS install, Magisk,
and Kali chroot are untouched.

> **Prerequisites:** unlocked bootloader, **LineageOS 24 + Magisk + Kali NetHunter** already
> working, and `adb`/`fastboot` on your PC. If you're starting from stock MIUI, do that
> first (LineageOS wiki for `raphael` + flash Magisk + install the NetHunter Magisk module),
> then come back here.

## Two verification gates (don't skip — they save hours)

Builds from the same kernel commit share the same `uname -r`, so you **cannot** tell them apart
by that. Two checks keep you honest:

1. **SHA256 end-to-end** — the file you flash is the file you built.
2. **`uname -v` and `/proc/config.gz`** — the kernel actually *running* is the one you meant.
   `uname -v` includes the build time, so it differs for every build.

Skipping these is how you end up flashing a stale image and chasing ghosts.

## 1. Copy the build to your PC and verify

```powershell
# From the out/ folder on the build host (scp/WinSCP/Samba — your choice)
Get-FileHash .\*.zip,.\Image,.\BUILD-INFO.txt -Algorithm SHA256     # must match out/SHA256SUMS
```

## 2. Back up your current boot partition (your undo button)

```powershell
adb shell "su -c 'dd if=/dev/block/bootdevice/by-name/boot of=/sdcard/Download/boot-backup.img'"
adb pull /sdcard/Download/boot-backup.img
# restore anytime with:  fastboot flash boot boot-backup.img
```

Check the pulled file isn't empty and keep a copy on your PC. If the phone won't boot, the copy
on the phone can't help you.

## 3. Install the modules zip in Magisk — don't reboot yet

```powershell
adb push .\NetHunter-raphael-modules-*.zip /sdcard/Download/
adb shell "sha256sum /sdcard/Download/NetHunter-raphael-modules-*.zip"   # match SHA256SUMS
```
Magisk → **Modules → Install from storage** → pick it. Same module id, so it replaces any
previous one. **Don't reboot** — flash the kernel first so both go live together (they share
a signing key).

## 4. Flash the kernel

**Option A — recovery (AnyKernel3 zip).** On the phone, Lineage Recovery → **Apply update →
Apply from ADB** (this puts it in sideload mode; `adb devices` should show `sideload`), then:

```powershell
adb -d sideload NetHunter-raphael-<kernelrelease>-<date>.zip
# "Signature verification failed" → Yes → Reboot system now
```

That warning is expected, because your zip isn't signed by LineageOS. It also means recovery can't
check the file for you, so only choose **Yes** if the SHA256 matched in step 1.

**Option B — fastboot (repack with magiskboot).** Push `Image`, then on the phone (root shell):

```bash
cd /data/local/tmp && rm -rf nhtest && mkdir nhtest && cd nhtest
cp /sdcard/Download/boot-backup.img .
/data/adb/magisk/magiskboot unpack boot-backup.img
cp /sdcard/Download/Image kernel
/data/adb/magisk/magiskboot repack boot-backup.img boot-nh-test.img
cp boot-nh-test.img /sdcard/Download/ ; /data/adb/magisk/magiskboot cleanup
```
```powershell
adb pull /sdcard/Download/boot-nh-test.img
adb reboot bootloader
fastboot boot boot-nh-test.img         # test from RAM first (reboot reverts); or:
fastboot flash boot boot-nh-test.img   # permanent
```

## 5. Verify the running kernel

```powershell
adb shell uname -v
# must match the "uname -v" line in BUILD-INFO.txt
adb shell "su -c 'zcat /proc/config.gz'" | Select-String "CFI_CLANG|SHADOW_CALL_STACK|VMAP_STACK"
# must show "is not set" for CONFIG_CFI_CLANG, CONFIG_SHADOW_CALL_STACK and CONFIG_VMAP_STACK
# (the ARCH_SUPPORTS_ / HAVE_ARCH_ lines say "=y": that's normal)
adb shell "su -c 'lsmod | grep rmnet; dmesg | grep -i rejected'"
# rmnet present (or lazy-loaded) and NO "key was rejected" = modules match the kernel
```

## 6. Load a WiFi driver and test

Drivers live in `/vendor/lib/modules`, which only the **Android root shell** sees (not the
Kali chroot). Load from NetHunter Terminal → **AndroidSu**, or `adb shell su`:

```bash
insmod /vendor/lib/modules/88XXau.ko     # Archer T2U Plus (2.4+5 GHz)
#   or:  insmod /vendor/lib/modules/8188eu.ko   # TL-WN722N v2
#   AWUS036H needs nothing — RTL8187 is in-kernel
```

Then in Kali (the interface is visible there too):

```bash
iw dev                                   # find the adapter interface, e.g. wlan2
ip link set wlan2 down
iw dev wlan2 set type monitor
ip link set wlan2 up
aireplay-ng -9 wlan2                      # expect: Injection is working!
```

> **Never run `airmon-ng check kill`** on NetHunter — it kills Android's WiFi (and your
> SSH/adb-over-WiFi). Set monitor mode manually as above.

## Working remotely (adapter occupies the USB port)

With a USB WiFi adapter plugged in, adb-over-USB is gone. Set up **adb over WiFi** while
still on USB, then unplug:

```powershell
adb tcpip 5555
adb connect <phone-wlan0-ip>:5555
# ... later, when done:
adb usb                                   # close it so adb isn't open on your LAN
```

Only do this on a network you trust. While it's on, the phone accepts adb connections over WiFi.

## After a LineageOS update

An OS update replaces `boot.img` with the stock kernel; the modules zip self-disables on a
non-matching kernel, so the phone stays safe. To get NetHunter back: rebuild against the
updated `lineage-24.0` (see [BUILD.md](BUILD.md#building-from-newer-sources)), then reinstall the modules zip and reflash the kernel zip.
