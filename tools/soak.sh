#!/usr/bin/env bash
# Plays the real game headless for a while with the soak bot (godot/tests/soak_bot.gd) and fails on any
# SOAK FAIL or Godot SCRIPT ERROR line.   GODOT=<godot binary> SOAK_MINUTES=10 SOAK_SEED=3 tools/soak.sh
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/../godot"
log="$(mktemp)"
SOAK_MINUTES="${SOAK_MINUTES:-5}" SOAK_SEED="${SOAK_SEED:-1}" "$GODOT" --headless --path . -s res://tests/soak_bot.gd >"$log" 2>&1
code=$?
grep -E '^SOAK' "$log"
if grep -qE 'SCRIPT ERROR|Parse Error' "$log"; then
	echo "Script errors:"; grep -A2 -E 'SCRIPT ERROR|Parse Error' "$log" | head -40; code=1
fi
rm -f "$log"
exit $code
