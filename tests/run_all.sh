#!/bin/sh
# All test groups at the same time. Set GODOT if it is not in /Applications.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
out=$(mktemp -d); pids=""
for g in car weight sand world dunes; do
	"$GODOT" --headless --path . --script res://tests/run_tests.gd -- $g > "$out/$g" 2>&1 &
	pids="$pids $!"
done
for g in field roads surfaces highway tour tiles climb wet gullies summit1 summit2 summit3; do
	"$GODOT" --headless --path . --script res://tests/world_tests.gd -- $g > "$out/world_$g" 2>&1 &
	pids="$pids $!"
done
for g in steer diffs engine live fuzz bench; do
	"$GODOT" --headless --path . --script res://tests/setup_tests.gd -- $g > "$out/setup_$g" 2>&1 &
	pids="$pids $!"
done
"$GODOT" --headless --path . --script res://tests/driver_tests.gd > "$out/driver" 2>&1 &
pids="$pids $!"
for g in hills hold ground stones; do
	"$GODOT" --headless --path . --script res://tests/stability_tests.gd -- $g > "$out/stability_$g" 2>&1 &
	pids="$pids $!"
done
for g in blows drive engine levels wear motor springs; do
	"$GODOT" --headless --path . --script res://tests/damage_tests.gd -- $g > "$out/damage_$g" 2>&1 &
	pids="$pids $!"
done
"$GODOT" --headless --fixed-fps 60 --path . --script res://tests/game_check.gd > "$out/game" 2>&1 &
pids="$pids $!"
bad=0
for pid in $pids; do wait "$pid" || bad=1; done
cat "$out"/*
if grep -qE 'SCRIPT ERROR|^ERROR:' "$out"/*; then bad=1; fi
rm -r "$out"
[ $bad = 0 ] && echo "ALL OK" || echo "FAILED"
exit $bad
