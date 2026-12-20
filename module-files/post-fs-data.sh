#!/system/bin/sh
# =============================================================================
# post-fs-data.sh: part of the "NetHunter raphael kernel modules" Magisk module
#
# Magisk runs this early at every boot, BEFORE it mounts the module's files.
# The .ko files in this module are signed for ONE kernel build. On any other
# kernel (stock LineageOS after an update, a rollback, or a different build of
# this one) they would be rejected. Worse, they'd hide LineageOS's own modules.
#   our kernel     -> remove skip_mount -> Magisk overlays /vendor/lib/modules
#   another kernel -> create skip_mount -> Magisk leaves /vendor untouched
#
# Two checks, because two builds of the same source share the same `uname -r`:
#   uname -r   kernel release
#   uname -v   build number + build time, different for every build
# =============================================================================

# Folder of this module, e.g. /data/adb/modules/nethunter_raphael_modules
MODDIR=${0%/*}

# Kernel these modules were built and signed for (written at build time)
WANT_REL="$(cat "$MODDIR/kernel.release")"
WANT_VER="$(cat "$MODDIR/kernel.version")"

if [ -n "$WANT_REL" ] && [ -n "$WANT_VER" ] \
    && [ "$WANT_REL" = "$(uname -r)" ] && [ "$WANT_VER" = "$(uname -v)" ]; then
    rm -f "$MODDIR/skip_mount"
else
    touch "$MODDIR/skip_mount"
fi
