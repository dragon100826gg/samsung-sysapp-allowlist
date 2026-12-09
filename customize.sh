# shellcheck shell=sh disable=SC2154
# shellcheck disable=SC2034
SKIPUNZIP=0
set_perm_recursive "$MODPATH" 0 0 0755 0644
chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null
ui_print "- samsung_sysapp_allowlist: allowlist is generated at every boot."
ui_print "- Extra packages: /data/adb/samsung_allowlist_extra.txt (one per line)"
ui_print "- Log: /data/adb/samsung_sysapp_allowlist.log"
