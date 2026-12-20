#!/usr/bin/env bash
# =============================================================================
# build-nh-kernel.sh: build a Kali NetHunter kernel for the Mi 9T Pro (raphael)
#
# Base   : LineageOS kernel android_kernel_xiaomi_sm8150, branch lineage-24.0
# Host   : Ubuntu 24.04 VM (clang 18 / lld 18 from the Ubuntu archive)
# Output (in out/):
#   NetHunter-raphael-<release>-<date>.zip          kernel (AnyKernel3) -> flash in recovery
#   NetHunter-raphael-modules-<release>-<date>.zip  signed .ko files (Magisk module)
#                                                   -> install in the Magisk app
#   Image                                           loose kernel, for the fastboot test-boot
#   BUILD-INFO.txt                                  exact source commits + kernel version string
#   SHA256SUMS                                      checksums of the above
#
# Usage  : ./build-nh-kernel.sh [step]
#   deps      install build packages (needs sudo, run once)
#   fetch     download kernel, drivers and AnyKernel3 at the pinned commits
#   config    generate .config = stock LineageOS configs + nethunter.config
#   kernel    compile Image + in-tree modules (the long step)
#   drivers   compile the Realtek drivers, then strip + sign every module
#   package   build the kernel zip and the Magisk modules zip
#   all       fetch, config, kernel, drivers, package (default)
#
# Folder layout (everything lives next to this script):
#   nethunter-mi9tpro-kernel/
#   ├── build-nh-kernel.sh      <- this script
#   ├── nethunter.config        <- kernel options for NetHunter
#   ├── anykernel.sh            <- AnyKernel3 device config for raphael
#   ├── module-files/           <- Magisk module scripts (post-fs-data.sh, installer)
#   ├── kernel/                 <- LineageOS kernel source (cloned by "fetch")
#   │   └── out/                <- build output (O=out keeps the source clean)
#   ├── drivers/rtl8812au/      <- aircrack-ng driver (RTL8812AU/8821AU/8814AU)
#   ├── drivers/rtl8188eus/     <- aircrack-ng driver (RTL8188EUS)
#   ├── AnyKernel3/             <- osm0sis/AnyKernel3
#   └── out/                    <- everything you copy to the PC
# =============================================================================

# Stop on the first error, on unset variables, and on failures inside pipes.
set -euo pipefail

# --- Settings you may want to change -----------------------------------------
WORK="$(cd "$(dirname "$0")" && pwd)"   # folder this script lives in
JOBS="$(nproc)"                         # parallel compile jobs = number of vCPUs
AUTHOR="dotslashtag"                    # shown in the Magisk app
KERNEL_REPO="https://github.com/LineageOS/android_kernel_xiaomi_sm8150"
RTL8812AU_REPO="https://github.com/aircrack-ng/rtl8812au"
RTL8188EUS_REPO="https://github.com/aircrack-ng/rtl8188eus"
AK3_REPO="https://github.com/osm0sis/AnyKernel3"

# Exact commits to build from. This code runs as kernel or root on the phone, so
# the script never silently picks up whatever is newest upstream.
# To move to newer code, review it, then change the pin here or override it once:
#   KERNEL_REF=lineage-24.0 ./build-nh-kernel.sh fetch
# KERNEL_REF must match the LineageOS version on the phone (branch lineage-24.0).
KERNEL_REF="${KERNEL_REF:-2f6fa004a57d671c7975fbbc8858aeba4ab78486}"
RTL8812AU_REF="${RTL8812AU_REF:-734485506a30d6237c2deaad666a19f8ca5379f2}"
RTL8188EUS_REF="${RTL8188EUS_REF:-af3bf004458f76b7aec33e9ba552cd382ed1f5c3}"
AK3_REF="${AK3_REF:-41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1}"

KSRC="$WORK/kernel"           # kernel source tree
KOUT="$KSRC/out"              # kernel build output (O=)
OUT="$WORK/out"               # final artifacts

# Kernel build variables, exported so every `make` below uses them:
#   ARCH=arm64   build for the phone's 64-bit ARM CPU
#   LLVM=1       use clang, ld.lld, llvm-ar, llvm-strip ... instead of GNU tools
#   LLVM_IAS=1   use clang's integrated assembler (LineageOS builds it this way)
export ARCH=arm64 LLVM=1 LLVM_IAS=1

# Stock LineageOS config chain for raphael (from device/xiaomi/sm8150-common
# and device/xiaomi/raphael BoardConfig), then our fragment last so it wins.
DEFCONFIGS="vendor/sm8150-perf_defconfig vendor/xiaomi/sm8150-common.config vendor/xiaomi/raphael.config vendor/xiaomi/nethunter.config"

# Small helper: print a coloured step header.
step() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }

# -----------------------------------------------------------------------------
do_deps() {
    step "Installing build dependencies"
    sudo apt-get update
    # clang/lld/llvm : compiler + linker + tools (LLVM=1)
    # bc bison flex  : kernel build helpers
    # libssl-dev     : module signing (scripts/sign-file) and certs
    # libelf-dev     : objtool/modpost
    # cpio python3   : misc kernel scripts
    # kmod           : depmod, run by modules_install
    # zip git        : packaging and source control
    sudo apt-get install -y git build-essential bc bison flex libssl-dev \
        libelf-dev cpio python3 kmod clang lld llvm zip unzip
    clang --version | head -1
}

# Download one commit (or branch/tag) of a repo and check it out.
#   $1 = URL, $2 = folder, $3 = commit, branch or tag
# --depth 1 = only that commit (~1 GB for the kernel instead of several GB)
fetch_ref() {
    local url="$1" dir="$2" ref="$3" got
    [[ -d "$dir/.git" ]] || git init -q "$dir"
    git -C "$dir" fetch --depth 1 "$url" "$ref"
    git -C "$dir" checkout -q --detach FETCH_HEAD
    got="$(git -C "$dir" rev-parse HEAD)"
    # A full commit hash must match exactly. Branches and tags can move: warn.
    if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
        [[ "$got" == "$ref" ]] || { echo "WRONG COMMIT in $dir: $got"; return 1; }
    else
        echo "WARNING: $(basename "$dir") is not pinned ($ref is now $got)"
    fi
    echo "$(basename "$dir"): $got"
}

do_fetch() {
    step "Fetching sources"
    fetch_ref "$KERNEL_REPO"     "$KSRC"                    "$KERNEL_REF"
    fetch_ref "$RTL8812AU_REPO"  "$WORK/drivers/rtl8812au"  "$RTL8812AU_REF"
    fetch_ref "$RTL8188EUS_REPO" "$WORK/drivers/rtl8188eus" "$RTL8188EUS_REF"
    fetch_ref "$AK3_REPO"        "$WORK/AnyKernel3"         "$AK3_REF"
}

do_config() {
    step "Generating kernel config"
    # Copy our fragment into the tree where make can find it by name.
    cp "$WORK/nethunter.config" "$KSRC/arch/arm64/configs/vendor/xiaomi/nethunter.config"
    # make <defconfig> <fragment>... merges them in order into out/.config
    make -C "$KSRC" O="$KOUT" $DEFCONFIGS
    # Fail loudly if Kconfig silently changed one of our options
    # (that happens when a dependency is missing or another option selects it).
    local missing=0 line
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^CONFIG_ ]]; then
            # Options we turn ON must be in .config exactly as written.
            if ! grep -qxF "$line" "$KOUT/.config"; then
                echo "NOT APPLIED: $line"; missing=1
            fi
        elif [[ "$line" =~ ^#\ (CONFIG_[A-Za-z0-9_]+)\ is\ not\ set$ ]]; then
            # Options we turn OFF (CFI, SCS, VMAP_STACK) must have no value.
            if grep -q "^${BASH_REMATCH[1]}=" "$KOUT/.config"; then
                echo "STILL ON: ${BASH_REMATCH[1]}"; missing=1
            fi
        fi
    done < "$WORK/nethunter.config"
    if [[ $missing -eq 0 ]]; then
        echo "All nethunter.config options applied (on and off)."
    else
        return 1
    fi
}

do_kernel() {
    step "Compiling kernel with $JOBS jobs (long step)"
    # Image = uncompressed kernel (what LineageOS puts in raphael's boot.img).
    # Don't add "dtbs": the tree's overlay DTs for other sm8150 phones fail
    # outside the full LineageOS build, and we keep the phone's dtb anyway.
    time make -C "$KSRC" O="$KOUT" -j"$JOBS" Image
    # In-tree loadable modules (rmnet_perf, rmnet_shs, gspca_main, ...).
    # This also writes out/Module.symvers, which the Realtek drivers need.
    make -C "$KSRC" O="$KOUT" -j"$JOBS" modules
    ls -lh "$KOUT/arch/arm64/boot/Image"
    # e.g. 4.14.357-openela-perf-nethunter-g2f6fa004a57d
    # (the -g<hash> part is the kernel's git commit, added automatically)
    cat "$KOUT/include/config/kernel.release"
}

# Build one out-of-tree driver against our kernel, then strip + sign it.
#   $1 = driver folder, then the driver's own make switches
build_driver() {
    local dir="$1"; shift
    step "Building $(basename "$dir")"
    make -C "$dir" clean >/dev/null 2>&1 || true
    # -C kernel O=out M=driver : build the driver as an external module
    #                            against our configured kernel build
    make -C "$KSRC" O="$KOUT" M="$dir" -j"$JOBS" "$@" modules
    # modules_install copies the .ko into out/stage, strips debug info
    # (INSTALL_MOD_STRIP=1: ~100 MB -> ~5 MB) and SIGNS it with
    # out/certs/signing_key.pem (because CONFIG_MODULE_SIG_ALL=y).
    make -C "$KSRC" O="$KOUT" M="$dir" "$@" \
        INSTALL_MOD_PATH="$OUT/stage" INSTALL_MOD_STRIP=1 modules_install
}

do_drivers() {
    rm -rf "$OUT/stage"
    # In-tree modules first: strip + sign into the same staging tree.
    step "Stripping + signing in-tree modules"
    make -C "$KSRC" O="$KOUT" INSTALL_MOD_PATH="$OUT/stage" INSTALL_MOD_STRIP=1 modules_install

    # Archer T2U Plus (RTL8821AU) -> 88XXau.ko
    #   CONFIG_88XXAU=m                          the driver's "build as module" switch
    #   CONFIG_PLATFORM_I386_PC=n                turn off its default PC profile...
    #   CONFIG_PLATFORM_ANDROID_ARM64=y          ...and use its Android arm64 profile
    #   KCFLAGS=-Wno-unknown-warning-option      its Makefile passes a GCC-only
    #                                            warning flag; stops clang failing on it
    build_driver "$WORK/drivers/rtl8812au" CONFIG_88XXAU=m \
        CONFIG_PLATFORM_I386_PC=n CONFIG_PLATFORM_ANDROID_ARM64=y \
        KCFLAGS=-Wno-unknown-warning-option

    # TL-WN722N v2 (RTL8188EUS) -> 8188eu.ko
    #   This driver has no Android arm64 profile. Its generic arm64 profile
    #   (named after the Raspberry Pi) sets what we need: little-endian + cfg80211.
    build_driver "$WORK/drivers/rtl8188eus" CONFIG_RTL8188EU=m \
        CONFIG_PLATFORM_I386_PC=n CONFIG_PLATFORM_ARM64_RPI=y

    # Collect every signed module in one flat folder.
    mkdir -p "$OUT/modules"
    rm -f "$OUT/modules/"*.ko
    find "$OUT/stage" -name '*.ko' -exec cp {} "$OUT/modules/" \;
    # Check each module ends with the kernel's signature marker.
    local ko
    for ko in "$OUT/modules/"*.ko; do
        if tail -c 28 "$ko" | grep -q '~Module signature appended~'; then
            echo "signed   $(basename "$ko")"
        else
            echo "UNSIGNED $(basename "$ko")"; return 1
        fi
    done
}

# Print the version string compiled into an Image: what `uname -v` shows on the
# phone, e.g. "#1 SMP PREEMPT Sat Dec 19 10:00:00 UTC 2026". It holds the build
# time, so it tells apart builds that share the same `uname -r`.
image_version() {
    LC_ALL=C grep -aoE -m1 'Linux version [0-9][[:print:]]+' "$1" \
        | sed -nE '1s/^.*(#[0-9]+ .*[^ ]) *$/\1/p'
}

do_package() {
    local rel ver date
    rel="$(cat "$KOUT/include/config/kernel.release")"
    ver="$(image_version "$KOUT/arch/arm64/boot/Image")" || true
    [[ -n "$ver" ]] || { echo "Can't read the version string from Image"; return 1; }
    date="$(date +%Y%m%d)"
    mkdir -p "$OUT"

    # ---- 1. Kernel zip (AnyKernel3) -> flash in recovery --------------------
    step "Packaging AnyKernel3 kernel zip"
    local ak="$OUT/ak3"
    rm -rf "$ak" && mkdir -p "$ak"
    # Start from a clean AnyKernel3 copy, without its example/git files.
    cp -r "$WORK/AnyKernel3/." "$ak/"
    rm -rf "$ak/.git" "$ak/.github" "$ak/README.md" "$ak/ramdisk" "$ak/patch" "$ak/modules"
    # Our raphael config replaces the example anykernel.sh.
    cp "$WORK/anykernel.sh" "$ak/anykernel.sh"
    # Only the kernel Image goes in. No dtb/dtbo = AnyKernel3 keeps the
    # phone's existing ones (we didn't change any device tree).
    cp "$KOUT/arch/arm64/boot/Image" "$ak/Image"
    # Loose copy of Image for the fastboot test-boot (docs/INSTALL.md, option B).
    cp "$KOUT/arch/arm64/boot/Image" "$OUT/Image"
    local kzip="NetHunter-raphael-$rel-$date.zip"
    rm -f "$OUT/$kzip"
    (cd "$ak" && zip -qr9 "$OUT/$kzip" .)

    # ---- 2. Modules zip (Magisk module) -> install in the Magisk app --------
    # Why: this kernel only accepts modules signed with ITS key. LineageOS's
    # own /vendor/lib/modules/*.ko (rmnet_perf, rmnet_shs, ...) are signed
    # with LineageOS's key and would be rejected. The Magisk module overlays
    # them with our signed copies and adds the two Realtek drivers.
    step "Packaging Magisk modules zip"
    local mm="$OUT/magisk-module"
    rm -rf "$mm"
    mkdir -p "$mm/system/vendor/lib/modules" "$mm/META-INF/com/google/android"
    cp "$OUT/modules/"*.ko "$mm/system/vendor/lib/modules/"
    # Scripts kept as separate, commented files in module-files/
    cp "$WORK/module-files/post-fs-data.sh" "$mm/post-fs-data.sh"
    cp "$WORK/module-files/update-binary"   "$mm/META-INF/com/google/android/update-binary"
    echo "#MAGISK" > "$mm/META-INF/com/google/android/updater-script"
    # The kernel these modules belong to. post-fs-data.sh compares these with
    # `uname -r` and `uname -v` on the phone.
    echo "$rel" > "$mm/kernel.release"
    echo "$ver" > "$mm/kernel.version"
    # module.prop = what the Magisk app shows
    {
        echo "id=nethunter_raphael_modules"
        echo "name=NetHunter raphael kernel modules"
        echo "version=$rel"
        echo "versionCode=$date"
        echo "author=$AUTHOR"
        echo "description=Signed modules for kernel $rel (Realtek 8188eu + 88XXau, LineageOS in-tree modules). Skips itself on any other kernel."
    } > "$mm/module.prop"
    local mzip="NetHunter-raphael-modules-$rel-$date.zip"
    rm -f "$OUT/$mzip"
    (cd "$mm" && zip -qr9 "$OUT/$mzip" .)

    # ---- 3. What this was built from ----------------------------------------
    {
        echo "uname -r    $rel"
        echo "uname -v    $ver"
        echo "kernel      $(git -C "$KSRC" rev-parse HEAD)"
        echo "rtl8812au   $(git -C "$WORK/drivers/rtl8812au" rev-parse HEAD)"
        echo "rtl8188eus  $(git -C "$WORK/drivers/rtl8188eus" rev-parse HEAD)"
        echo "AnyKernel3  $(git -C "$WORK/AnyKernel3" rev-parse HEAD)"
    } | tee "$OUT/BUILD-INFO.txt"

    # Checksums: compare after copying to Windows (Get-FileHash).
    (cd "$OUT" && sha256sum "$kzip" "$mzip" Image BUILD-INFO.txt | tee SHA256SUMS)
}

# --- Main --------------------------------------------------------------------
case "${1:-all}" in
    deps)    do_deps ;;
    fetch)   do_fetch ;;
    config)  do_config ;;
    kernel)  do_kernel ;;
    drivers) do_drivers ;;
    package) do_package ;;
    all)     do_fetch; do_config; do_kernel; do_drivers; do_package ;;
    *)       echo "Unknown step: $1"; exit 1 ;;
esac
