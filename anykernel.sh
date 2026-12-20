### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers
## Device config for Xiaomi Mi 9T Pro / Redmi K20 Pro (raphael) NetHunter kernel
##
## What this zip does when flashed in recovery:
##   1. Reads the phone's current boot partition (dump_boot)
##   2. Swaps ONLY the kernel (our Image). The ramdisk, dtb and dtbo stay as they are.
##   3. Keeps Magisk: AnyKernel3 detects a Magisk-patched boot and re-patches it
##   4. Writes the new boot image back (write_boot)

### AnyKernel setup
# global properties
properties() { '
kernel.string=NetHunter kernel for raphael (LineageOS 24.0) by dotslashtag
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=raphael
device.name2=raphaelin
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties
# do.devicecheck=1  -> refuse to flash on anything that isn't raphael/raphaelin
# do.modules=0      -> no modules in this zip. The signed .ko files ship in the separate
#                      Magisk modules zip, because Lineage Recovery can't write to /data
#                      (where Magisk modules live)
# do.cleanup=1      -> delete the temporary working files after flashing


### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*;
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin;
} # end attributes

# boot shell variables
# raphael is NOT an A/B device: one "boot" partition, no _a/_b slots.
# (LineageOS fstab: /dev/block/bootdevice/by-name/boot)
BLOCK=/dev/block/bootdevice/by-name/boot;
IS_SLOT_DEVICE=0;
# Detect the ramdisk compression by itself (LineageOS uses lz4).
RAMDISK_COMPRESSION=auto;
# Set the vbmeta "verification disabled" flag only if needed (bootloader is unlocked).
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# boot install
# No ramdisk edits for NetHunter, so the stock example init.rc/fstab patching
# from the AnyKernel3 template has been removed.
dump_boot;

write_boot;
## end boot install
