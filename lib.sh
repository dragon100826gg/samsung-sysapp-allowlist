# shellcheck shell=sh
# samsung_sysapp_allowlist - shared logic (sourced by post-fs-data.sh and service.sh)
#
# Scans every enabled Magisk module for APKs under system/{app,priv-app} (and the
# product / system_ext / vendor variants), works out each APK's package name and
# writes ONE sysconfig file:
#   $MODDIR/system/etc/sysconfig/config-samsung-sysapp-allowlist.xml
# with <allowed-system-preload package="..."/> per package.
#
# Package-name sources, first hit wins:
#   meta     <appdir>/.systemized_meta  "package=" line (privapp_systemizer writes it)
#   cache    $CACHE, keyed by module/path + size + mtime (speeds up later boots)
#   manifest binary AndroidManifest.xml read with unzip -p + parse_manifest.awk
#   dirname  the app directory name, only if it looks like a package name
#   pm       (service stage only) "pm list packages -f" path match
# Plus the manual list $EXTRA (one package per line).
#
# Test hooks (never set on a real device): SSA_ADB_DIR, SSA_MODULES_DIR.

ADB=${SSA_ADB_DIR:-/data/adb}
MODULES=${SSA_MODULES_DIR:-$ADB/modules}
SELF=samsung_sysapp_allowlist
EXTRA=$ADB/samsung_allowlist_extra.txt
LOG=$ADB/samsung_sysapp_allowlist.log
CACHE=$ADB/samsung_sysapp_allowlist.cache
OUTNAME=config-samsung-sysapp-allowlist.xml
PKG_RE='^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$'
SSA_ROOTS="app priv-app product/app product/priv-app system_ext/app system_ext/priv-app vendor/app vendor/priv-app"
SSA_BUDGET=${SSA_BUDGET:-20}   # seconds of manifest parsing allowed in post-fs-data

ssa_log() { printf '%s\n' "$*" >>"$LOG"; }

ssa_is_pkg() { printf '%s\n' "$1" | grep -Eq "$PKG_RE"; }

ssa_manifest() {
    unzip -p "$1" AndroidManifest.xml </dev/null 2>/dev/null |
        dd bs=1024 count=2048 2>/dev/null |
        od -An -v -tu1 |
        awk -f "$MODDIR/parse_manifest.awk" 2>/dev/null
}

# pm list output is loaded lazily, service stage only
ssa_pm() {
    [ -n "$PMFILE" ] || return 0
    if [ ! -s "$PMFILE" ]; then
        pm list packages -f </dev/null >"$PMFILE" 2>/dev/null
    fi
    grep -F -- "/$2/$3=" "$PMFILE" 2>/dev/null | head -n 1 | sed 's/.*=//'
}

# ssa_one <moddir> <modname> <apk>
ssa_one() {
    o_m=$1
    o_name=$2
    o_apk=$3
    o_base=${o_apk##*/}
    case $o_base in split_*) return 0 ;; esac
    o_dir=${o_apk%/*}
    o_rel=${o_apk#"$o_m"/system/}
    # shellcheck disable=SC2046
    set -- $(ls -ln "$o_apk" 2>/dev/null)
    o_key="$o_name/$o_rel:${5:-?}:${6:-?}:${7:-?}:${8:-?}"
    o_pkg=
    o_src=

    if [ -f "$o_dir/.systemized_meta" ]; then
        o_p=$(sed -n 's/^package=//p' "$o_dir/.systemized_meta" | head -n 1 | tr -d '\r')
        if ssa_is_pkg "$o_p"; then o_pkg=$o_p; o_src="meta"; fi
    fi
    if [ -z "$o_pkg" ] && [ -f "$CACHE" ]; then
        o_line=$(grep -F -- "$o_key|" "$CACHE" 2>/dev/null | head -n 1)
        case $o_line in
            "$o_key|"*)
                o_p=${o_line#*"$o_key|"}
                if ssa_is_pkg "$o_p"; then o_pkg=$o_p; o_src="cache"; fi
                ;;
        esac
    fi
    if [ -z "$o_pkg" ] && [ $(($(date +%s) - T0)) -lt "$SSA_BUDGET" ]; then
        o_p=$(ssa_manifest "$o_apk")
        if ssa_is_pkg "$o_p"; then o_pkg=$o_p; o_src="manifest"; fi
    fi
    if [ -z "$o_pkg" ]; then
        o_p=${o_dir##*/}
        if ssa_is_pkg "$o_p"; then o_pkg=$o_p; o_src="dirname"; fi
    fi
    if [ -z "$o_pkg" ] && [ "$STAGE" = service ]; then
        o_p=$(ssa_pm "$o_apk" "${o_dir##*/}" "$o_base")
        if ssa_is_pkg "$o_p"; then o_pkg=$o_p; o_src="pm"; fi
    fi

    if [ -n "$o_pkg" ]; then
        printf '%s|%s|%s\n' "$o_pkg" "$o_src" "$o_name/$o_rel" >>"$T.res"
        [ "$o_src" = dirname ] || printf '%s|%s\n' "$o_key" "$o_pkg" >>"$T.cache"
    else
        printf '%s\n' "$o_name/$o_rel" >>"$T.unres"
    fi
}

ssa_scan_module() {
    s_m=$1
    s_name=${s_m##*/}
    for s_r in $SSA_ROOTS; do
        [ -d "$s_m/system/$s_r" ] || continue
        find "$s_m/system/$s_r" -type f -name '*.apk' 2>/dev/null >"$T.list"
        while IFS= read -r s_apk; do
            ssa_one "$s_m" "$s_name" "$s_apk"
        done <"$T.list"
    done
}

# ssa_run boot|service
ssa_run() {
    STAGE=$1
    [ "$STAGE" = service ] && SSA_BUDGET=300
    T0=$(date +%s)
    T=$ADB/.ssa_tmp.$$
    PMFILE=
    [ "$STAGE" = service ] && PMFILE=$T.pm
    OUT=$MODDIR/system/etc/sysconfig/$OUTNAME
    mkdir -p "$MODDIR/system/etc/sysconfig" 2>/dev/null
    : >"$T.res"
    : >"$T.cache"
    : >"$T.unres"
    : >"$T.skip"

    if [ "$STAGE" = boot ]; then : >"$LOG"; fi
    ssa_log "== $(date '+%F %T') stage=$STAGE =="

    for m in "$MODULES"/*/; do
        m=${m%/}
        [ -d "$m" ] || continue
        name=${m##*/}
        [ "$name" = "$SELF" ] && continue
        if [ -e "$m/remove" ]; then printf '%s (remove)\n' "$name" >>"$T.skip"; continue; fi
        if [ -e "$m/disable" ]; then printf '%s (disable)\n' "$name" >>"$T.skip"; continue; fi
        if [ -e "$m/skip_mount" ]; then printf '%s (skip_mount)\n' "$name" >>"$T.skip"; continue; fi
        [ -d "$m/system" ] || continue
        ssa_scan_module "$m"
    done

    # manual extras
    if [ -f "$EXTRA" ]; then
        while IFS= read -r x; do
            x=$(printf '%s' "$x" | tr -d '\r' | sed 's/#.*//; s/^[[:space:]]*//; s/[[:space:]]*$//')
            [ -n "$x" ] || continue
            if ssa_is_pkg "$x"; then
                printf '%s|extra|%s\n' "$x" "$EXTRA" >>"$T.res"
            else
                ssa_log "IGNORED invalid extra line: $x"
            fi
        done <"$EXTRA"
    fi

    # final package list
    cut -d'|' -f1 "$T.res" | sort -u >"$T.pkgs"
    OLD=
    [ -f "$OUT" ] && OLD=$(grep -o 'package="[^"]*"' "$OUT" | sed 's/package="//; s/"$//' | sort -u)
    NEW=$(cat "$T.pkgs")

    {
        echo '<?xml version="1.0" encoding="utf-8"?>'
        echo '<!-- generated by samsung_sysapp_allowlist; edit /data/adb/samsung_allowlist_extra.txt instead -->'
        echo '<config>'
        while IFS= read -r p; do
            [ -n "$p" ] && printf '    <allowed-system-preload package="%s" />\n' "$p"
        done <"$T.pkgs"
        echo '</config>'
    } >"$MODDIR/.gen.tmp" && mv -f "$MODDIR/.gen.tmp" "$OUT"
    chmod 0644 "$OUT" 2>/dev/null
    chown 0:0 "$OUT" 2>/dev/null
    chcon u:object_r:system_file:s0 "$OUT" 2>/dev/null

    # log
    ssa_log "packages allowed: $(grep -c . "$T.pkgs")  (file: $OUT)"
    sort "$T.res" | while IFS='|' read -r p s w; do ssa_log "  $p  [$s]  $w"; done
    if [ -s "$T.unres" ]; then
        while IFS= read -r u; do ssa_log "  UNRESOLVED (add its package to $EXTRA): $u"; done <"$T.unres"
    fi
    if [ -s "$T.skip" ]; then
        while IFS= read -r u; do ssa_log "  skipped module: $u"; done <"$T.skip"
    fi
    if [ "$STAGE" = service ]; then
        if [ "$OLD" = "$NEW" ]; then
            ssa_log "  list unchanged since boot-time scan"
        else
            ssa_log "  LIST CHANGED since last write -> applies after next reboot"
        fi
    fi

    # cache: only entries seen in this run
    if [ -s "$T.cache" ]; then
        sort -u "$T.cache" >"$CACHE.tmp" && mv -f "$CACHE.tmp" "$CACHE"
    else
        rm -f "$CACHE"
    fi
    rm -f "$T.res" "$T.cache" "$T.unres" "$T.skip" "$T.list" "$T.pkgs" "$T.pm"
}

# service stage: report packages that Samsung PackageManager still rejected this boot
ssa_diag() {
    [ -f "$MODDIR/system/etc/sysconfig/$OUTNAME" ] || return 0
    rej=$(logcat -d 2>/dev/null | grep -F 'not in allowed list' | sed 's/.*not in allowed list[ :]*//; s/[ ].*//' | sort -u | head -n 60)
    if [ -z "$rej" ]; then
        ssa_log "  logcat: no 'not in allowed list' lines found"
        return 0
    fi
    for p in $rej; do
        if grep -q "package=\"$p\"" "$MODDIR/system/etc/sysconfig/$OUTNAME"; then
            ssa_log "  WARN still rejected although listed (maybe listed too late: needs one more reboot): $p"
        else
            ssa_log "  info: rejected, not in our list: $p"
        fi
    done
}
