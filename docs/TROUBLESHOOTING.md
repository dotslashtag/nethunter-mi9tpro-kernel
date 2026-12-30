# Troubleshooting

## The injection panic (the main story)

**Symptom:** the kernel builds, boots, and loads the signed modules fine. Monitor mode and
scanning (receive) work. But the moment you **transmit** — `aireplay-ng` injection, or even
`iw ... set type monitor` on some drivers — the phone **hard-reboots**. No crash log survives
(the stock device tree doesn't wire up pstore, and a hard reset flushes nothing over SSH).

**How it was diagnosed** — by elimination, because the hardware gave no trace:

1. The same adapters, with the **same driver code** (the aircrack-ng DKMS packages), inject
   perfectly on an **x86 Kali VM**. So the fault is **arch/kernel-side, not the drivers**.
2. Two *different* driver codebases (`88XXau` and `8188eu`) both panic, at DMA-touching ops.
   A common kernel cause, not a per-driver bug.
3. Receive survives, transmit reboots → the drivers' **DMA path** is implicated.
4. A **low-power** adapter (TL-WN722N) also reboots → rules out a power/current brownout.

**Root cause:** `CONFIG_VMAP_STACK=y`. With a virtually-mapped kernel stack, a buffer on the
stack isn't physically contiguous — so any USB/DMA transfer that uses a stack buffer corrupts
memory and reboots the phone. The Realtek drivers do exactly that. It's harmless on x86 and
fatal on ARM64.

**Two more had to go, found in order:**

- `CONFIG_CFI_CLANG` — Control Flow Integrity rejects the drivers' cfg80211 indirect calls;
  with it on, *any* driver op reboots instantly.
- `CONFIG_SHADOW_CALL_STACK` — x18 shadow return stack the drivers don't honour.

**Verified by experiment:** a build with only `VMAP_STACK` off but CFI + SCS back **on** still
reboots on injection. So on this kernel, **all three must be disabled**. `LTO_CLANG` stays on.

**Security note:** these are exploit-mitigation / robustness features. Disabling them is the
accepted cost of out-of-tree Realtek drivers on ARM. Keep a NetHunter phone as a dedicated,
untrusted lab device.

**The debugging lesson:** verify running state at *every* step, not just at the end. Several
"still broken" results during this were actually **stale files** — an old kernel image or a
mismatched modules zip flashed by accident — not real failures. The fix was discipline:
`sha256sum` every file end-to-end, and `zcat /proc/config.gz | grep ...` to confirm which
kernel is actually running (since every build shares the same `uname -r`).

---

## Build issues

| Problem | Fix |
|---|---|
| `NOT APPLIED: CONFIG_...` after `config` | A dependency is off. `make O=out menuconfig`, search (`/`) the option, read "Depends on", add the missing symbol to `nethunter.config`. |
| Error in a file you didn't touch | Confirm branch `lineage-24.0` and clang 18 (`clang --version`). Fix the **first** `error:`, not the last. |
| `Killed` during the final link | Build host out of RAM — give it more or add swap. |
| `No space left on device` mid-build | Full LTO build needs ~20 GB free. See the LVM note in [BUILD.md](BUILD.md#build-host). |
| `unknown warning option '-Wno-stringop-overread'` (rtl8812au) | Already handled — the script passes `KCFLAGS=-Wno-unknown-warning-option`. |
| `Must be LITTLE/BIG Endian` (rtl8188eus) | Already handled — the script builds it with `CONFIG_PLATFORM_ARM64_RPI=y`. |
| `dtbs` fails with `*-pinctrl.dtsi syntax error` | Don't build `dtbs` (the script doesn't). Overlay DTs for other sm8150 phones fail outside the full LineageOS build; the phone's own dtb is kept anyway. |

## Flash / runtime issues

| Problem | Fix |
|---|---|
| Still on the old kernel after flashing | Verify with `/proc/config.gz`, not `uname -r` (same across builds). Almost always a **stale image** — re-verify SHA256 end-to-end and reflash. |
| `insmod: Required key not available` / `Key was rejected` | Modules are from a **different build** than the running kernel. Install the modules zip from the **same build** and reflash the kernel. |
| `insmod: Operation not permitted` (EPERM) | Usually `su` didn't elevate (check `id` shows `context=u:r:magisk:s0`); run from AndroidSu / grant root in Magisk. Or `cat /proc/sys/kernel/modules_disabled` is `1` → reboot and load early. |
| `insmod: No such file or directory` | You're in the **Kali chroot**, where `/vendor` isn't visible. Use the Android root shell (AndroidSu). |
| Phone's own WiFi died | You ran `airmon-ng check kill` — it kills Android's WiFi. Toggle WiFi off/on or reboot. Don't use it. |
| `lsusb: unable to initialize usb spec` | Harmless chroot noise. Read IDs from `/sys/class/net/wlanX/device/../idVendor` (Realtek = `0bda`, TP-Link = `2357`). |
| Driver loads but no monitor mode | `iw list` → "Supported interface modes". Set it manually: `ip link set wlanX down; iw dev wlanX set type monitor; ip link set wlanX up`. |
| Adapter not detected at all | `dmesg` right after plugging in. If nothing, it's OTG power or the cable — try a powered OTG hub (the AWUS036H especially draws a lot). |
| Bootloop after flashing the kernel | Wrong LineageOS version for the branch, or a bad/stale image. Restore `boot-backup.img`, re-verify, rebuild. |
