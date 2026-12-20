# Building the NetHunter kernel

Builds the LineageOS `raphael` kernel with the NetHunter options, compiles and signs the
out-of-tree Realtek drivers, and packages two flashable zips. Tested on **Ubuntu 24.04 /
clang 18.1.3** against LineageOS branch `lineage-24.0` (kernel 4.14.357).

## Build host

| | |
|---|---|
| OS | Ubuntu 24.04 LTS (ships clang 18 / lld 18, what this was tested with) |
| CPU | 4–8 cores (full LTO build ~40 min on 2 cores; faster with more) |
| RAM | 8 GB minimum; 12–16 GB comfortable (the final LTO link is the peak) |
| Disk | **20 GB+ free** (source ~3 GB + build output; a stack of builds adds up) |
| Net | github.com and gitlab.com (sources are cloned at build time) |

> **Ubuntu Server LVM gotcha:** the guided installer often leaves half the disk
> unallocated in the volume group. If `df -h /` is smaller than the disk you gave the VM:
> `sudo lvextend -l +100%FREE /dev/ubuntu-vg/ubuntu-lv && sudo resize2fs /dev/ubuntu-vg/ubuntu-lv`

## Steps

```bash
# One-time: compilers + tools (clang, lld, llvm, bc, bison, flex, libssl-dev, kmod, zip)
./build-nh-kernel.sh deps

# Download the kernel (lineage-24.0), both aircrack-ng drivers, and AnyKernel3,
# each at the exact commit pinned at the top of the script
./build-nh-kernel.sh fetch

# Merge config: stock LineageOS raphael chain + nethunter.config (last, so it wins)
./build-nh-kernel.sh config
# The script stops if any option, on or off, did not apply. To see the three disables:
grep -E 'CFI_CLANG|SHADOW_CALL_STACK|VMAP_STACK' kernel/out/.config
#   all three must read "# CONFIG_... is not set"; CONFIG_LTO_CLANG stays =y

# The long step (~40 min on 2 cores). Run under tmux so an SSH drop can't kill it.
./build-nh-kernel.sh kernel

# Build + strip + sign the in-tree modules and the two Realtek drivers
./build-nh-kernel.sh drivers
#   expect every module to print "signed"

# Package the kernel zip and the Magisk modules zip
./build-nh-kernel.sh package
```

Or everything in one go: `./build-nh-kernel.sh all`.

### Building from newer sources

The pinned commits run as kernel or root on your phone, so review upstream changes before moving
to them. Then edit the `*_REF` values at the top of the script, or override one for a single run:

```bash
KERNEL_REF=lineage-24.0 ./build-nh-kernel.sh fetch     # newest commit on that branch
```

The script warns when a source isn't pinned, and `out/BUILD-INFO.txt` records what you built.

## What the config does

`nethunter.config` is merged after the stock LineageOS config chain, so it overrides. It:

- **Disables** `CFI_CLANG`, `SHADOW_CALL_STACK`, `VMAP_STACK` — off in the only build where
  the Realtek drivers inject (see [TROUBLESHOOTING.md](TROUBLESHOOTING.md#the-injection-panic)). LTO stays on.
- **Enables** `mac80211` + `CFG80211_WEXT` (USB WiFi stack), `RTL8187` (AWUS036H),
  USB Bluetooth (`BT_HCIBTUSB` + firmware), extra USB gadget functions, and CDC-ACM host.

The two Realtek drivers are built as external modules against the kernel, with per-driver
fixes already wired into `build-nh-kernel.sh`:

- **rtl8812au** (`88XXau.ko`) uses a GCC-only warning flag clang rejects → built with
  `KCFLAGS=-Wno-unknown-warning-option`.
- **rtl8188eus** (`8188eu.ko`) has no Android arm64 profile → built with its generic arm64
  profile (`CONFIG_PLATFORM_ARM64_RPI=y`).

## Module signing — read this

The kernel enforces module signatures (`CONFIG_MODULE_SIG_FORCE=y`). `./build-nh-kernel.sh
drivers` signs every module with the key the build generated at `kernel/out/certs/signing_key.pem`.

- That file is a **private key**. Never commit it (`.gitignore` covers `kernel/`).
- A clean rebuild (`rm -rf kernel/out`) makes a **new key**, so the kernel and the modules
  from the **same build** must be flashed together. Mixing builds → modules rejected
  ("Required key not available").
- This is why the repo is source-only: you hold your own key.

## Output

In `out/`:

- `NetHunter-raphael-<kernelrelease>-<date>.zip` — AnyKernel3 kernel installer (flash in recovery)
- `NetHunter-raphael-modules-<kernelrelease>-<date>.zip` — Magisk module (install in Magisk)
- `Image` — the raw kernel (for a fastboot test-boot, optional)
- `BUILD-INFO.txt` — the exact source commits, and what `uname -r` / `uname -v` will show
- `SHA256SUMS` — hashes of all of these; verify end-to-end when you copy them around

Next: [INSTALL.md](INSTALL.md).
