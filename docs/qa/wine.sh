# wine.sh <folder for this Windows> <Highloam.exe> <args...>   runs the shipped Windows program in Wine, no window. TMPDIR from
# outside makes Wine 9 die with "free(): invalid pointer", so it gets a clean environment. PART, LAST and OUT are passed on.
W=$(realpath -m "$1"); X=$(realpath "$2"); shift 2; mkdir -p "$W/home"
E="env -i PATH=/usr/bin:/bin HOME=$W/home WINEPREFIX=$W/wine WINEDEBUG=-all WINEDLLOVERRIDES=mscoree,mshtml="
[ -f "$W/wine/system.reg" ] || timeout 120 $E wineboot -i > /dev/null 2>&1
exec $E PART=$PART LAST=$LAST "OUT=$OUT" wine "$X" --headless --audio-driver Dummy --fixed-fps 60 "$@"
