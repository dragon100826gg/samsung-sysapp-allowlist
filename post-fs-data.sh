#!/system/bin/sh
# shellcheck shell=sh
# Runs BEFORE Magisk builds its magic-mount tree (see Magisk module.rs handle_modules:
# exec_module_scripts("post-fs-data") -> collect_modules -> apply_modules), so the file
# written here is mounted in this same boot.
MODDIR=${0%/*}
. "$MODDIR/lib.sh"
ssa_run boot >/dev/null 2>&1
