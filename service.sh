#!/system/bin/sh
# shellcheck shell=sh
# After boot: re-scan with pm available (resolves leftovers), refresh the file for the
# NEXT boot, and log anything Samsung PackageManager still rejected.
MODDIR=${0%/*}
. "$MODDIR/lib.sh"
n=0
while [ "$(getprop sys.boot_completed)" != 1 ] && [ "$n" -lt 180 ]; do
    sleep 5
    n=$((n + 1))
done
sleep 20
ssa_run service >/dev/null 2>&1
ssa_diag >/dev/null 2>&1
