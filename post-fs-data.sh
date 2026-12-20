#!/system/bin/sh
# =============================================================================
# post-fs-data.sh: part of the "NetHunter raphael kernel modules" Magisk module
#
# Magisk runs this early at every boot, BEFORE it mounts the module's files.
# The .ko files in this module are signed for ONE kernel build. On any other
# kernel (stock LineageOS after an update, or after a rollback) they would be
# rejected. Worse, they'd hide LineageOS's own working modules. So:
#   our kernel     -> remove skip_mount -> Magisk overlays /vendor/lib/modules
#   another kernel -> create skip_mount -> Magisk leaves /vendor untouched
# =============================================================================

# Folder of this module, e.g. /data/adb/modules/nethunter_raphael_modules
MODDIR=${0%/*}

# Kernel these modules were built and signed for (written at build time)
WANT="$(cat "$MODDIR/kernel.release")"

# Kernel actually running right now
HAVE="$(uname -r)"

if [ "$WANT" = "$HAVE" ]; then
    rm -f "$MODDIR/skip_mount"
else
    touch "$MODDIR/skip_mount"
fi
