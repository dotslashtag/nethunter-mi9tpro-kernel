# NetHunter kernel for the Xiaomi Mi 9T Pro / Redmi K20 Pro (`raphael`)
**Write-up:** https://dotslashtag.online/notes/nethunter-mi9tpro.html

A build kit for a **Kali NetHunter kernel** for the Xiaomi Mi 9T Pro / Redmi K20 Pro
(codename `raphael` / `raphaelin`, Snapdragon 855), based on the LineageOS kernel.
There is **no official NetHunter kernel** for this device — this fills that gap, with
the full story of the one non-obvious thing that makes WiFi injection work.

Built and tested against **LineageOS 24 (Android 17), kernel 4.14.357**. Status: **working** —
monitor mode, scanning, capture, **and packet injection** on external USB WiFi adapters,
plus USB HID, USB gadget, and USB Bluetooth.

> This is **source-only**: you build and **sign** the kernel yourself (see [Why source-only](#why-source-only)).
> No prebuilt images are shipped.

---

## The one thing that matters: three kernel options must be OFF

The out-of-tree Realtek USB WiFi drivers panic the phone (hard reboot) on this ARM64
kernel unless **three hardening features are disabled**. They're disabled in
[`nethunter.config`](nethunter.config), each with a comment explaining why:

| Option | Why it must be off |
|---|---|
| `CONFIG_CFI_CLANG` | Control Flow Integrity rejects the drivers' cfg80211 indirect calls → panic on any driver op. |
| `CONFIG_SHADOW_CALL_STACK` | x18 shadow return stack; the drivers don't honour it. |
| `CONFIG_VMAP_STACK` | **The key one.** The drivers DMA from the kernel stack; with a vmapped stack that corrupts memory → reboot on monitor-set / injection. Fine on x86, fatal on ARM64. |

`LTO_CLANG` stays **on**. This was found by elimination (the drivers inject fine on an
x86 Kali VM — same driver code — so the cause was arch/kernel-side, not the drivers).
Full story: [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md#the-injection-panic).

> **Security trade-off:** these are kernel exploit-mitigation / robustness features.
> Disabling them is the accepted cost of running out-of-tree Realtek drivers on ARM.
> Treat a NetHunter phone as a dedicated, untrusted lab device — not your daily driver
> with personal data. (It already runs an unlocked bootloader with no verified boot.)

---

## What you get

- **In-kernel:** `mac80211`, RTL8187 (Alfa AWUS036H), USB HID gadget (DuckHunter),
  extra USB gadget functions (ECM/EEM/NCM/ACM/serial), USB Bluetooth (`btusb`), CDC-ACM host.
- **Signed modules** (built + signed with your key, shipped as a Magisk module):
  - `88XXau.ko` — RTL8812AU/8821AU/8814AU (e.g. TP-Link Archer T2U Plus, 2.4+5 GHz)
  - `8188eu.ko` — RTL8188EUS (e.g. TP-Link TL-WN722N v2/v3)
- Two flashable outputs from one build: a **kernel zip** (AnyKernel3) and a
  **modules zip** (Magisk module that overlays `/vendor/lib/modules` and self-disables
  on any other kernel).

Confirmed working adapters: **Alfa AWUS036H** (RTL8187, in-kernel), **TP-Link TL-WN722N v2**
(8188eu), **TP-Link Archer T2U Plus** (88XXau, the only 5 GHz one).

---

## Prerequisites

- An **unlocked bootloader** and **LineageOS 24 + Magisk** already running on the phone
  (this kit replaces only the kernel). See [docs/INSTALL.md](docs/INSTALL.md) for the full
  phone setup.
- A **Linux build host** — tested on **Ubuntu 24.04**, which ships the clang 18 / lld 18
  this was built with. ~20 GB free disk, 8 GB+ RAM.

---

## Quick start

```bash
git clone https://github.com/dotslashtag/nethunter-mi9tpro-kernel
cd nethunter-mi9tpro-kernel
chmod +x build-nh-kernel.sh

./build-nh-kernel.sh deps      # one-time: clang, lld, llvm, build tools
./build-nh-kernel.sh all       # fetch sources → config → kernel → drivers → package
```

Output lands in `out/`:

- `NetHunter-raphael-<kernelrelease>-<date>.zip` — kernel (flash in recovery)
- `NetHunter-raphael-modules-<kernelrelease>-<date>.zip` — modules (install in Magisk)
- `SHA256SUMS` — verify every file end-to-end (see the install doc; this matters)

Then flash: install the **modules zip** in Magisk, sideload the **kernel zip** in Lineage
Recovery, reboot, and verify you're on the new kernel:

```bash
adb shell su -c "zcat /proc/config.gz | grep -E '# CONFIG_(CFI_CLANG|SHADOW_CALL_STACK|VMAP_STACK) is not set'"
# both must read: # CONFIG_... is not set
```

Full steps, with the verification gates that save you hours: [docs/INSTALL.md](docs/INSTALL.md).

---

## Repo layout

```
build-nh-kernel.sh      # the build pipeline (deps/fetch/config/kernel/drivers/package/all)
nethunter.config        # kernel config fragment — the three disables + NetHunter options
anykernel.sh            # AnyKernel3 device config for raphael (kernel zip)
module-files/           # Magisk module scripts (overlay + self-disable on other kernels)
docs/
  BUILD.md              # detailed build guide
  INSTALL.md            # flashing + the SHA256 / config.gz verification discipline
  REMOTE-ACCESS.md      # SSH, adb-over-WiFi, KeX desktop, and a tmux cheat sheet
  TROUBLESHOOTING.md    # the injection-panic diagnosis + common issues
.gitignore              # keeps cloned sources, build output, and your signing key out of git
```

Sources are cloned at build time (not vendored): the LineageOS `raphael` kernel and the
aircrack-ng Realtek drivers. Pinned repos/branches are in `build-nh-kernel.sh`.

---

## Why source-only

Each clean build generates its **own module-signing key** (`kernel/out/certs/signing_key.pem`).
The kernel only loads modules signed with that key. Shipping prebuilt images would mean
distributing a kernel keyed to one private key — so everyone builds and signs their own.
`.gitignore` keeps the key, cloned sources, and build output out of git. **Never commit
`kernel/out/certs/`.**

---

## Credits

- [LineageOS](https://github.com/LineageOS) — `android_kernel_xiaomi_sm8150` (kernel source)
- [aircrack-ng](https://github.com/aircrack-ng) — `rtl8812au` and `rtl8188eus` drivers
- [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3) — kernel zip installer
- [Kali NetHunter](https://www.kali.org/docs/nethunter/) project
- [topjohnwu/Magisk](https://github.com/topjohnwu/Magisk) — root + module system

## License

[GPL-2.0](LICENSE), matching the Linux kernel. The build scripts and configs in this repo
are GPL-2.0; cloned upstream sources carry their own licenses.

---

*Maintained by [dotslashtag](https://github.com/dotslashtag). Issues and PRs welcome —
especially test reports for other `raphael` adapters or LineageOS versions.*
