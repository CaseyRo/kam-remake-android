#!/bin/bash
# Runs the Mac self-test in parallel, each mode in its own process and data folder (FPC locks every file it opens).
#   ios/selftest_mac.sh <out dir> [mode]...    no mode: every campaign and the single maps (194 items, about 2 minutes)
#   KAM_MOD="mods/friendly/Modding graphics"   also loads that mod;  KAM_JOBS=4  processes at a time
# Exit code 0 only when every mode finished without a failure. Build first with ios/build_mactest.sh.
set -uo pipefail
IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
APP="${KAM_DATA:-${KAM_TOOLCHAIN:-$IOS_DIR/../toolchain}/kamres/app}"
OUT="${1:?usage: selftest_mac.sh <out dir> [mode]...}"; shift
[ $# -gt 0 ] || set -- "only:campaign aed" "only:campaign oer" "only:campaign ofl" "only:campaign sus" "only:campaign tbk" \
  "only:campaign tck" "only:campaign vas" "only:campaign tha" "only:campaign hfv" "only:campaign tpr" "only:campaign tsk" maps
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
export APP OUT IOS_DIR; export MOD="${KAM_MOD:+$(cd "$KAM_MOD" && pwd)}"
one() {
  d="$OUT/$(echo "$1" | tr -c 'a-zA-Z0-9\n' _)"; rm -rf "$d"; mkdir -p "$d/home/Documents"
  for f in data Campaigns Maps MapsMP Music Sounds Tutorials; do ln -s "$APP/$f" "$d/$f"; done
  [ -z "$MOD" ] || cp -c -R "$MOD" "$d/Modding graphics"
  (cd "$IOS_DIR/build/darwin" && HOME="$d/home" CFFIXED_USER_HOME="$d/home" ./mactest "$d" "$1" 100000 > "$d/out.log" 2>&1); r=$?
  res="$(grep -h 'KAMTEST DONE' "$d/Logs/selftest.txt" 2>/dev/null || echo 'NO RESULT')"
  echo "$1 | exit $r | $res"
  grep -h "KAMTEST FAIL" "$d/Logs/selftest.txt" 2>/dev/null
  grep -q "OpenAL could not" "$d/out.log" && echo "$1 | WARNING: ran without sound"
  [ $r = 0 ] && [[ "$res" == *"failed=0"* && "$res" != *"passed=0 "* ]] # passed=0: the mode matched nothing
}
export -f one
printf '%s\0' "$@" | xargs -0 -n1 -P "${KAM_JOBS:-4}" bash -c 'one "$0" || exit 1'
