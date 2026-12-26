#!/bin/bash
# Plays the game step by step on the Mac and photographs it (ios/mactest.c, KAM_STDIN).
#   ios/play_mac.sh <dir> start             KAM_MOD, KAM_SIZE and KAM_DENSITY as in the README, KAM_LANG=ger plays in German
#   ios/play_mac.sh <dir> start scene       in front of an enemy tower with catapults, ballistas and a siege workshop
#   ios/play_mac.sh <dir> start "scene walls"   a town with walls and gates
#   ios/play_mac.sh <dir> "tap 640 370" "wait 1" "shot menu" ...      pictures: <dir>/shots/*.png (needs ImageMagick)
#   ios/play_mac.sh <dir> stop
set -uo pipefail
IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
APP="${KAM_DATA:-${KAM_TOOLCHAIN:-$IOS_DIR/../toolchain}/kamres/app}"
D="${1:?usage: play_mac.sh <dir> start|stop|<command>...}"; shift
stop() { [ -f "$D/pids" ] && kill $(cat "$D/pids") 2>/dev/null; rm -f "$D/pids"; }
case "${1:-}" in
  start)
    stop; mkdir -p "$D"; D="$(cd "$D" && pwd)"; rm -rf "$D"/{data,Campaigns,Maps,MapsMP,Music,Sounds,Tutorials,home,shots,in,out.log} "$D/Modding graphics"
    mkdir -p "$D/home/Documents" "$D/shots"
    for f in data Campaigns MapsMP Music Sounds Tutorials; do ln -s "$APP/$f" "$D/$f"; done
    cp -c -R "$APP/Maps" "$D/Maps" # Own copy: the map editor saves here
    [ -z "${KAM_MOD:-}" ] || cp -c -R "$KAM_MOD" "$D/Modding graphics"
    if [ -n "${KAM_LANG:-}" ]; then
      s="$D/home/Documents/My Games/Knights and Merchants Remake"; mkdir -p "$s"
      echo "<Root><Game><GameCommon Locale=\"$KAM_LANG\"/></Game></Root>" > "$s/KaM Remake Settings.xml"
    fi
    mkfifo "$D/in"; sleep 86400 > "$D/in" & h=$!
    (cd "$IOS_DIR/build/darwin" && HOME="$D/home" CFFIXED_USER_HOME="$D/home" KAM_STDIN=1 exec ./mactest "$D" "${2:-}" < "$D/in" > "$D/out.log" 2>&1) & g=$!
    echo "$h $g" > "$D/pids"; disown -a; exit 0;;
  stop) stop; exit 0;;
esac
for c in "$@"; do case "$c" in
  wait*) sleep "${c#wait }";;
  shot*) n="${c#shot }"; rm -f "$D/shots/$n".*; k=$(grep -c "SHOT .*/$n.ppm" "$D/out.log"); echo "shot $D/shots/$n.ppm" > "$D/in"
    for _ in $(seq 1 50); do [ "$(grep -c "SHOT .*/$n.ppm" "$D/out.log")" -gt "$k" ] && break; sleep 0.1; done
    magick "$D/shots/$n.ppm" "$D/shots/$n.png" && rm "$D/shots/$n.ppm" && echo "$D/shots/$n.png";;
  *) echo "$c" > "$D/in"; sleep 0.25;;
esac; done
