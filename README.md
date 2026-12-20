# Kali NetHunter kernel for the Xiaomi Mi 9T Pro / Redmi K20 Pro (`raphael`)

Build your own Kali NetHunter kernel for this phone, with working WiFi **monitor mode and
packet injection** on external USB adapters. I couldn't find an official NetHunter kernel
for `raphael`, so this repo has the build script, the kernel config and the full docs.

**Read the story first:** [Building a Kali NetHunter kernel for the Mi 9T Pro, and the kernel panic that nearly won](https://dotslashtag.online/notes/nethunter-mi9tpro.html)

<img src="docs/images/injection-working.jpg" width="480" alt="Mi 9T Pro running aireplay-ng in the NetHunter terminal. The output says: Injection is working!">

| | |
|---|---|
| **Phone** | Xiaomi Mi 9T Pro / Redmi K20 Pro (`raphael` / `raphaelin`, Snapdragon 855) |
| **Android** | LineageOS 24 (Android 17) |
| **Kernel** | 4.14.357, from the LineageOS source |
| **Status** | Working on my phone: monitor mode, scanning, capture and injection |
| **Who it's for** | People comfortable with `adb`, flashing, and the Linux command line |

> [!WARNING]
> - **Flashing a kernel can cause a bootloop or data loss.** Back up your data and your boot
>   partition first ([how](docs/INSTALL.md#2-back-up-your-current-boot-partition-your-undo-button)).
>   You do this at your own risk.
> - **This kernel is less secure than the stock one.** It turns off three protections
>   ([why](#the-one-thing-that-matters-three-kernel-options-are-off)). Use a dedicated lab
>   phone, not one with personal data.
> - **Only test networks you own or have written permission to test.** Capturing or injecting
>   traffic on other people's networks is illegal in many places.

## How it fits together

```mermaid
flowchart LR
    A["LineageOS kernel<br/>+ nethunter.config"] --> C["build-nh-kernel.sh<br/>on Ubuntu 24.04"]
    B["Realtek WiFi drivers<br/>from aircrack-ng"] --> C
    C --> D["Kernel zip"]
    C --> E["Modules zip<br/>(signed drivers)"]
    D -->|"Lineage Recovery"| F["Mi 9T Pro"]
    E -->|"Magisk app"| F
```

Both zips must come from the **same build**: the kernel only loads drivers signed with that
build's key.

## WiFi adapters

| Adapter | Chipset | Driver | Bands | Monitor mode | Injection |
|---|---|---|---|---|---|
| Alfa AWUS036H | RTL8187L | Built into the kernel | 2.4 GHz | ✅ Tested | ✅ Tested |
| TP-Link TL-WN722N **v2** | RTL8188EUS | `8188eu.ko` | 2.4 GHz | ✅ Tested | ✅ Tested |
| TP-Link Archer T2U Plus | RTL8821AU | `88XXau.ko` | 2.4 + 5 GHz | ✅ Tested | ✅ Tested |
| TP-Link TL-WN722N v3 | RTL8188EUS | `8188eu.ko` | 2.4 GHz | Not tested | Not tested |
| Other RTL8812AU / RTL8814AU adapters | | `88XXau.ko` | 2.4 + 5 GHz | Not tested | Not tested |

Tried another one? Please [send an adapter report](../../issues/new?template=adapter-report.yml).

The kernel also adds USB Bluetooth dongle support, USB serial devices, and extra USB gadget
modes. USB keyboard emulation (HID) is already in the LineageOS kernel.

## Quick start

You need:

- A phone with an **unlocked bootloader**, already running **LineageOS 24, Magisk and Kali
  NetHunter**. This repo only replaces the kernel.
- An **Ubuntu 24.04** machine or VM with 20 GB+ free disk and 8 GB+ RAM.

```bash
git clone https://github.com/dotslashtag/nethunter-mi9tpro-kernel
cd nethunter-mi9tpro-kernel

./build-nh-kernel.sh deps      # once: installs the compiler and build tools
./build-nh-kernel.sh all       # download, configure, compile, sign, package
```

You'll find these in `out/`:

| File | What it's for |
|---|---|
| `NetHunter-raphael-<release>-<date>.zip` | The kernel. Flash it in Lineage Recovery. |
| `NetHunter-raphael-modules-<release>-<date>.zip` | The signed drivers. Install it in the Magisk app. |
| `Image` | The raw kernel, for an optional test boot. |
| `BUILD-INFO.txt` | The exact source commits and kernel version of this build. |
| `SHA256SUMS` | Checksums, to prove you flash the files you built. |

**Next: follow [docs/INSTALL.md](docs/INSTALL.md).** It covers the backup, the install order
and how to check the result.

## Docs

| Guide | Read it when |
|---|---|
| [BUILD.md](docs/BUILD.md) | You want each build step explained, or want to change the config |
| [INSTALL.md](docs/INSTALL.md) | Your build is done and you're ready to flash |
| [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | Something failed, or you want the crash diagnosis |
| [REMOTE-ACCESS.md](docs/REMOTE-ACCESS.md) | You want to control the phone from a laptop |

## The one thing that matters: three kernel options are OFF

With the stock settings, the Realtek USB WiFi drivers hard-reboot the phone as soon as they
transmit. The working build turns off three protections in [`nethunter.config`](nethunter.config):

| Option | What it normally protects against | What I saw |
|---|---|---|
| `CONFIG_CFI_CLANG` | Attackers redirecting the kernel's function calls | Driver calls rebooted the phone |
| `CONFIG_SHADOW_CALL_STACK` | Attackers overwriting return addresses | Turned off second. **Not tested on its own**, so it may not be needed |
| `CONFIG_VMAP_STACK` | Kernel stack overflows going unnoticed | The last change, and the one that made injection work |

The fix is tested, but the exact cause isn't proven: the phone leaves no crash log. See
[what is known and what isn't](docs/TROUBLESHOOTING.md#the-injection-panic).

## Why there are no prebuilt downloads

Each clean build creates its own private key and signs the drivers with it. The kernel refuses
drivers signed with any other key. By building it yourself, you hold your own key and don't
have to trust mine. `.gitignore` keeps that key out of git. **Never share
`kernel/out/certs/signing_key.pem`.**

## Glossary

| Term | Meaning |
|---|---|
| **NetHunter** | Kali Linux's mobile security testing platform for Android |
| **Monitor mode** | Lets a WiFi adapter capture all nearby WiFi traffic, not just its own |
| **Packet injection** | Sending custom WiFi frames, used to test a network's security |
| **Chroot** | The Kali Linux system running inside a folder on Android |
| **Magisk** | Gives root access and loads add-ons without changing the system partition |
| **AnyKernel3** | The installer that swaps the kernel and leaves the rest of the boot image alone |
| **Kernel module (`.ko`)** | A driver loaded into the kernel while it runs |
| **CFI** | Control Flow Integrity: checks that kernel function calls go where they should |
| **SCS** | Shadow Call Stack: keeps a protected copy of return addresses |
| **VMAP_STACK** | Puts guard pages around kernel stacks, so overflows are caught at once |

## Repo layout

```
build-nh-kernel.sh      build script (deps, fetch, config, kernel, drivers, package, all)
nethunter.config        kernel options added on top of the LineageOS config
anykernel.sh            kernel zip settings for raphael
module-files/           scripts that go into the Magisk modules zip
docs/                   build, install, troubleshooting and remote access guides
```

The kernel, drivers and AnyKernel3 are downloaded at build time, each at an exact commit set
at the top of `build-nh-kernel.sh`.

## Contributing and security

Adapter reports, fixes and questions are welcome in the issues. Remove MAC addresses, network
names and IP addresses from logs and screenshots first. For security problems, see
[SECURITY.md](SECURITY.md).

## Credits

- [LineageOS](https://github.com/LineageOS): `android_kernel_xiaomi_sm8150` kernel source
- [aircrack-ng](https://github.com/aircrack-ng): `rtl8812au` and `rtl8188eus` drivers
- [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3): kernel zip installer
- [Kali NetHunter](https://www.kali.org/docs/nethunter/) project
- [topjohnwu/Magisk](https://github.com/topjohnwu/Magisk): root and module system

## License

[GPL-2.0](LICENSE), matching the Linux kernel. Downloaded upstream sources carry their own
licenses.
