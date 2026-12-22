#!/usr/bin/env bash
# The whole test suite in 3 parts at once (one part on a computer with fewer than 4 cores), each with its own home folder so their worlds and
# settings don't mix. About 3 minutes instead of 9. Usage: tools/run_tests.sh /path/to/godot
# Prints each failure and a last line "N passed, M failed"; exits 1 on a failure, a script error or an unfinished part.
set -euo pipefail
GODOT="$1"
case "$GODOT" in /*) ;; */*) GODOT="$PWD/$GODOT" ;; esac
cd "$(dirname "$0")/../godot"
cores="$(nproc 2>/dev/null || sysctl -n hw.ncpu)"
parts=3
if [ "$cores" -lt 4 ]; then parts=1; fi
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
for k in $(seq 0 $((parts - 1))); do
	mkdir -p "$dir/home$k"
	files="$(ls tests/test_*.gd | xargs -n1 basename | awk -v n="$parts" -v k="$k" 'NR % n == k' | paste -sd, -)"
	HOME="$dir/home$k" TEST_FILTER="$files" "$GODOT" --headless --path . -s res://tests/run_tests.gd >"$dir/log$k" 2>&1 &
done
wait
grep -hE "^FAIL " "$dir"/log* || true
if grep -qE "SCRIPT ERROR|Parse Error" "$dir"/log*; then
	grep -h -A1 -E "SCRIPT ERROR|Parse Error" "$dir"/log* | head -20
	echo "script errors"
	exit 1
fi
done_parts="$(cat "$dir"/log* | grep -cE "passed, [0-9]+ failed" || true)"
if [ "$done_parts" != "$parts" ]; then echo "only $done_parts of $parts parts finished"; exit 1; fi
sum="$(cat "$dir"/log* | grep -E "passed, [0-9]+ failed" | awk '{p += $1; f += $3} END {print p " passed, " f " failed"}')"
echo "$sum"
case "$sum" in *" 0 failed") ;; *) exit 1 ;; esac
