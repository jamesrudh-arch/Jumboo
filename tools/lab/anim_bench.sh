#!/usr/bin/env bash
# Animation benchmark: 1/8/16/24/32/48 animated characters, CPU-side only.
# The dummy renderer means no GPU, draw-call or FPS figure is produced here; see the note in the
# benchmark output. Override the engine with GODOT_BIN.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT_BIN="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
if [ ! -x "$GODOT_BIN" ]; then
  echo "ANIMBENCH SKIP no engine at $GODOT_BIN"
  exit 1
fi
OUT=$(timeout 900 "$GODOT_BIN" --headless --path "$(pwd)/game" --script ../game/tests/anim_bench_main.gd 2>&1)
echo "$OUT" | grep -E '^ANIMBENCH (start|DENSE|ROW|PERCHAR|CHECK|NOTE|RESULT)'
if echo "$OUT" | grep -qE 'SCRIPT ERROR|Parse Error'; then
  echo "$OUT" | grep -E 'SCRIPT ERROR|Parse Error' | head -6
  exit 1
fi
echo "$OUT" | grep -q '^ANIMBENCH RESULT OK' || exit 1
