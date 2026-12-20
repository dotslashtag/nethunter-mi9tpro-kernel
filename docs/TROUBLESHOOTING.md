# Troubleshooting

## The injection panic

**Symptom:** the kernel builds, boots, and loads the signed modules fine. Monitor mode and
scanning (receive) work. But the moment you **transmit** — `aireplay-ng` injection, or even
`iw ... set type monitor` on some drivers — the phone **hard-reboots**. No crash log survives
(the stock device tree doesn't wire up pstore, and a hard reset flushes nothing over SSH).

**How it was diagnosed** — by elimination, because the hardware gave no trace:

1. The same adapters, with the **same driver code** (the aircrack-ng DKMS packages), inject
   perfectly on an **x86 Kali VM**. So the trigger is something about **this phone's kernel**.
2. Two *different* driver codebases (`88XXau` and `8188eu`) both panic, on similar operations.
   That points to a shared cause, not a bug in one driver.
3. Receive survives, transmit reboots → the trigger is in the drivers' **transmit path**.
4. A **low-power** adapter (TL-WN722N) also reboots → rules out a power/current brownout.

**The fix:** turn off `CONFIG_CFI_CLANG`, `CONFIG_SHADOW_CALL_STACK` and `CONFIG_VMAP_STACK`.
They were turned off in that order, and injection only worked once `VMAP_STACK` was off too.
`LTO_CLANG` stays on.

**What was tested:**

| CFI | SCS | VMAP_STACK | Injection |
|---|---|---|---|
| off | off | off | ✅ Works |
| off | off | on | ❌ Reboots |
| on | on | off | ❌ Reboots |
| off | **on** | off | **Not tested** |
| **on** | off | off | **Not tested** |

So `VMAP_STACK` must be off, and at least one of CFI and SCS must be off too. It isn't proven
that **both** must be. If the fourth row works, SCS can go back on and the phone gets that
protection back. If you try it, please open an issue.

**What isn't proven: why `VMAP_STACK` matters.** There is no crash log, so these are theories:

- *The driver uses stack memory for USB transfers.* This is the usual explanation for Realtek
  drivers: with `VMAP_STACK` on, stack memory can't be used for DMA. But this kernel's USB code
  (`usb_hcd_map_urb_for_dma` in `drivers/usb/core/hcd.c`) rejects stack buffers with a warning
  and an error whether or not `VMAP_STACK` is on, and both drivers use a preallocated buffer for
  control transfers by default. If this is the cause, it's in a path not found yet.
- *The driver overflows the kernel stack.* `VMAP_STACK` adds guard pages that crash the phone at
  once on an overflow. With it off, an overflow silently corrupts memory instead. If this is the
  cause, the setting **hides the bug rather than fixing it**, so unexplained crashes are possible.

A crash log would settle it, for example from a serial console or a device tree with pstore.

**Security note:** these are exploit-mitigation / robustness features, and turning them off makes
the kernel easier to attack. Keep a NetHunter phone as a dedicated, untrusted lab device.

**The debugging lesson:** verify running state at *every* step, not just at the end. Several
"still broken" results during this were actually **stale files** — an old kernel image or a
mismatched modules zip flashed by accident — not real failures. The fix was discipline:
`sha256sum` every file end-to-end, then compare `uname -v` with `BUILD-INFO.txt` to confirm which
kernel is actually running (builds from the same commit share the same `uname -r`).

---

## Build issues

| Problem | Fix |
|---|---|
| `NOT APPLIED: CONFIG_...` after `config` | A dependency is off. `make O=out menuconfig`, search (`/`) the option, read "Depends on", add the missing symbol to `nethunter.config`. |
| `STILL ON: CONFIG_...` after `config` | Another option switched it back on. Find it with `make O=out menuconfig`: search (`/`) the option and read "Selected by". |
| Error in a file you didn't touch | Confirm branch `lineage-24.0` and clang 18 (`clang --version`). Fix the **first** `error:`, not the last. |
| `Killed` during the final link | Build host out of RAM — give it more or add swap. |
| `No space left on device` mid-build | Full LTO build needs ~20 GB free. See the LVM note in [BUILD.md](BUILD.md#build-host). |
| `unknown warning option '-Wno-stringop-overread'` (rtl8812au) | Already handled — the script passes `KCFLAGS=-Wno-unknown-warning-option`. |
| `Must be LITTLE/BIG Endian` (rtl8188eus) | Already handled — the script builds it with `CONFIG_PLATFORM_ARM64_RPI=y`. |
| `dtbs` fails with `*-pinctrl.dtsi syntax error` | Don't build `dtbs` (the script doesn't). Overlay DTs for other sm8150 phones fail outside the full LineageOS build; the phone's own dtb is kept anyway. |

## Flash / runtime issues

| Problem | Fix |
|---|---|
| Still on the old kernel after flashing | Compare `uname -v` with `BUILD-INFO.txt`, not `uname -r` (same across builds). Almost always a **stale image** — re-verify SHA256 end-to-end and reflash. |
| `insmod: Required key not available` / `Key was rejected` | Modules are from a **different build** than the running kernel (compare `uname -v` with `BUILD-INFO.txt`). Install the modules zip from the **same build** and reflash the kernel. |
| `insmod: Operation not permitted` (EPERM) | Usually `su` didn't elevate (check `id` shows `context=u:r:magisk:s0`); run from AndroidSu / grant root in Magisk. Or `cat /proc/sys/kernel/modules_disabled` is `1` → reboot and load early. |
| `insmod: No such file or directory` | You're in the **Kali chroot**, where `/vendor` isn't visible. Use the Android root shell (AndroidSu). |
| Phone's own WiFi died | You ran `airmon-ng check kill` — it kills Android's WiFi. Toggle WiFi off/on or reboot. Don't use it. |
| `lsusb: unable to initialize usb spec` | Harmless chroot noise. Read IDs from `/sys/class/net/wlanX/device/../idVendor` (Realtek = `0bda`, TP-Link = `2357`). |
| Driver loads but no monitor mode | `iw list` → "Supported interface modes". Set it manually: `ip link set wlanX down; iw dev wlanX set type monitor; ip link set wlanX up`. |
| Adapter not detected at all | `dmesg` right after plugging in. If nothing, it's OTG power or the cable — try a powered OTG hub (the AWUS036H especially draws a lot). |
| Bootloop after flashing the kernel | Wrong LineageOS version for the branch, or a bad/stale image. Restore `boot-backup.img`, re-verify, rebuild. |
