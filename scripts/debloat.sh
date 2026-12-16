#!/bin/sh
# Disables (or with --undo, enables again) the apps listed in scripts/debloat/<brand>.txt on the TV adb is
# connected to. Apps in the group "keep" are always enabled. On Xiaomi it first sets up Simple Home (group "setup").
# Usage:
# scripts/debloat.sh <brand> [--undo] [--skip group,group] [--serial host:port]
set -e
brand="$1"
list="$(dirname "$0")/debloat/$1.txt"
[ -n "$1" ] && [ -f "$list" ] || { echo "usage: $0 <$(ls "$(dirname "$0")/debloat" | sed 's/\.txt$//' | paste -sd '|' -)> [--undo] [--skip group,group] [--serial host:port]" >&2; exit 1; }
shift
undo=0 skip="" serial=""
while [ $# -gt 0 ]; do
    case "$1" in
        --undo) undo=1 ;;
        --skip) skip=",$2,"; shift ;;
        --serial) serial="-s $2"; shift ;;
        *) echo "unknown option: $1" >&2; exit 1 ;;
    esac
    shift
done
step() {
    what="$1"; shift
    out=$(adb $serial shell "$@" </dev/null 2>&1 | tail -1)
    printf '%-20s %-45s %s\n' setup "$what" "${out:-done}"
}
# The Xiaomi build of Simple Home is only the home with these: see docs/debloat.md.
if [ "$brand" = xiaomi ] && [ $undo = 0 ] && case "$skip" in *,setup,*) false ;; *) true ;; esac; then
    p=com.ts.launcher c=com.ts.launcher/com.simplehometv
    if adb $serial shell pm path $p </dev/null >/dev/null 2>&1; then
        step "secure settings permission" pm grant $p android.permission.WRITE_SECURE_SETTINGS
        step "usage access" appops set $p GET_USAGE_STATS allow
        step "notification listener" cmd notification allow_listener $c.RevivalListener
        step "home button service" settings put secure enabled_accessibility_services $c.HomeButton
        step "accessibility on" settings put secure accessibility_enabled 1
        step "screensaver" settings put secure screensaver_components $c.Screensaver
    else
        printf '%-20s %-45s %s\n' setup $p "skipped: install simple-home-tv-xiaomi first"
    fi
    ime=org.liskovsoft.androidtv.rukeyboard/com.liskovsoft.leankeyboard.ime.LeanbackImeService
    if adb $serial shell pm path org.liskovsoft.androidtv.rukeyboard </dev/null >/dev/null 2>&1; then
        step "LeanKey keyboard on" ime enable $ime
        step "LeanKey keyboard default" ime set $ime
    else
        printf '%-20s %-45s %s\n' setup "LeanKey keyboard" "skipped: not installed"
    fi
fi
group=""
grep -Ev '^[[:space:]]*(#|$)' "$list" | tr -d '\r' | while read -r line; do
    case "$line" in
        \[*\]) group=$(echo "$line" | tr -d '[]'); continue ;;
    esac
    case "$skip" in *",$group,"*) continue ;; esac
    if [ "$line" = com.mitv.tvhome ] && [ $undo = 0 ] && ! adb $serial shell pm path com.ts.launcher </dev/null >/dev/null 2>&1; then
        printf '%-20s %-45s %s\n' "$group" "$line" "skipped: install simple-home-tv-xiaomi first"
        continue
    fi
    if [ "$group" = keyboard ] && [ $undo = 0 ] && adb $serial shell settings get secure default_input_method </dev/null | grep -q "^$line/"; then
        printf '%-20s %-45s %s\n' "$group" "$line" "skipped: set another keyboard first"
        continue
    fi
    if [ $undo = 1 ] || [ "$group" = keep ]; then
        out=$(adb $serial shell pm enable --user 0 "$line" </dev/null 2>&1 | tail -1)
    else
        out=$(adb $serial shell pm disable-user --user 0 "$line" </dev/null 2>&1 | tail -1)
    fi
    printf '%-20s %-45s %s\n' "$group" "$line" "$out"
done
adb $serial shell sync
