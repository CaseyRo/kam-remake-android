#!/bin/bash
# Runs the Mac self-test in parallel, each mode in its own process and data folder (FPC locks every file it opens).
#   ios/selftest_mac.sh <out dir> [mode]...    no mode: every campaign and the single maps (194 items), the siege, the wall and the load tests, about 6 minutes
#   ios/selftest_mac.sh <out dir> long         the same 194 items with 6000 ticks each, about 5 minutes
#   KAM_MOD="mods/friendly/Modding graphics"   also loads that mod;  KAM_JOBS=4  processes at a time
# Items that are in android/pascal/selftest_base.txt must end as they did there: that is the game before the siege weapons.
# Exit code 0 only when every mode finished without a failure or such a change. Build first with ios/build_mactest.sh.
set -uo pipefail
IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
APP="${KAM_DATA:-${KAM_TOOLCHAIN:-$IOS_DIR/../toolchain}/kamres/app}"
BASE="$IOS_DIR/../android/pascal/selftest_base.txt"
OUT="${1:?usage: selftest_mac.sh <out dir> [mode]...}"; shift
ALL=("campaign aed" "campaign oer" "campaign ofl" "campaign sus" "campaign tbk" "campaign tck" "campaign vas" "campaign tha" \
  "campaign hfv" "campaign tpr" "campaign tsk" maps/ tutorials/)
[ $# -gt 0 ] || set -- "${ALL[@]/#/only:}" siege walls loads
[ "$*" != long ] || set -- "${ALL[@]/#/long:}"
mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
export APP OUT IOS_DIR; export MOD="${KAM_MOD:+$(cd "$KAM_MOD" && pwd)}"
one() {
  d="$OUT/$(echo "$1" | tr -c 'a-zA-Z0-9\n' _)"; rm -rf "$d"; mkdir -p "$d/home/Documents"
  for f in data Campaigns Maps MapsMP Music Sounds Tutorials; do ln -s "$APP/$f" "$d/$f"; done
  [ -z "$MOD" ] || cp -c -R "$MOD" "$d/Modding graphics"
  (cd "$IOS_DIR/build/darwin" && HOME="$d/home" CFFIXED_USER_HOME="$d/home" ./mactest "$d" "$1" 100000 > "$d/out.log" 2>&1); r=$?
  res="$(grep -h 'KAMTEST DONE' "$d/Logs/selftest.txt" 2>/dev/null || echo 'NO RESULT')"
  echo "$1 | exit $r | $res"
  grep -hE "KAMTEST (FAIL|OK .* (siege|walls|loads) )" "$d/Logs/selftest.txt" 2>/dev/null
  grep -q "OpenAL could not" "$d/out.log" && echo "$1 | WARNING: ran without sound"
  [ $r = 0 ] && [[ "$res" == *"failed=0"* && "$res" != *"passed=0 "* ]] # passed=0: the mode matched nothing
}
export -f one
printf '%s\0' "$@" | xargs -0 -n1 -P "${KAM_JOBS:-4}" bash -c 'one "$0" || exit 1'; r=$?

# One line per item: name|ticks|seed and state. A new selftest_base.txt is this file from a build of the branch to compare with
for m in "$@"; do cat "$OUT/$(echo "$m" | tr -c 'a-zA-Z0-9\n' _)/Logs/selftest.txt" 2>/dev/null; done |
  sed -nE '/ (siege|walls|loads) /d; s/^KAMTEST OK +[0-9]+\/[0-9]+ (.*) \(([0-9]+) ticks, [0-9]+ ms, (seed .*)\)$/\1|\2|\3/p' | sort -u > "$OUT/states.txt"
[ -f "$BASE" ] || exit $r
# Missions that have siege weapons now may play differently
awk -F'|' -v siege='^campaign (TPR mission 13|TSK mission (1[1-9]|20))$' '
  { sub(/\r$/, "") } # Git may check the file out with CRLF
  NR == FNR { base[$1 FS $2] = $3; next }
  ($1 FS $2) in base {
    n++
    if (base[$1 FS $2] == $3) next
    if ($1 ~ siege) { s++; next }
    d++; print "CHANGED " $1 " after " $2 " ticks: " base[$1 FS $2] " -> " $3 }
  END { if (n) printf "compared with the game before siege weapons: %d items, %d changed, %d changed in missions with siege weapons\n", n, d, s; exit (d > 0) }
  ' "$BASE" "$OUT/states.txt" && exit $r
