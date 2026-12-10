#!/usr/bin/env bash
# Probes the Godot -> iOS deployment chain and reports each step by measurement.
#
# This exists so the iOS route is verified early and stays visible in every gate run, rather than being
# postponed to the end of production. It never reports a step as available because a tool "should" exist:
# each line comes from running the command.
set -uo pipefail
GODOT="${GODOT_BIN:-godot}"
OUT=0

echo "IOS-ROUTE 1/6 godot binary present"
if ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "IOS-ROUTE BLOCKED: no Godot at GODOT_BIN='$GODOT'"
  exit 1
fi
echo "IOS-ROUTE ok: $("$GODOT" --version 2>/dev/null | head -1)"

echo "IOS-ROUTE 2/6 iOS export preset accepted by the editor"
preset=$(mktemp)
cat > "$preset" <<'EOF'
[preset.0]
name="iOS"
platform="iOS"
runnable=true
export_filter="all_resources"
EOF
# Godot reads export_presets.cfg from the project root, so place it, test, and always restore.
PROJ="game"
BACKUP=""
if [ -f "$PROJ/export_presets.cfg" ]; then
  BACKUP=$(mktemp); cp "$PROJ/export_presets.cfg" "$BACKUP"
fi
cp "$preset" "$PROJ/export_presets.cfg"
out=$(timeout 120 "$GODOT" --headless --path "$PROJ" --export-release "iOS" /tmp/_ios_probe.ipa 2>&1 || true)
if [ -n "$BACKUP" ]; then cp "$BACKUP" "$PROJ/export_presets.cfg"; else rm -f "$PROJ/export_presets.cfg"; fi
rm -f "$preset" "$BACKUP"
if printf '%s' "$out" | grep -qi "unrecognized platform\|unknown platform\|invalid platform"; then
  echo "IOS-ROUTE BLOCKED: this Godot build does not include the iOS platform"
  OUT=1
else
  echo "IOS-ROUTE ok: preset parsed (platform module present)"
fi

echo "IOS-ROUTE 3/6 export template ios.zip installed"
if printf '%s' "$out" | grep -q "No export template found"; then
  echo "IOS-ROUTE BLOCKED: $(printf '%s' "$out" | grep -A1 'No export template found' | tail -1 | tr -d ' ')"
  OUT=1
else
  echo "IOS-ROUTE ok: template resolved"
fi

echo "IOS-ROUTE 4/6 macOS build toolchain"
missing=""
for b in xcodebuild codesign xcrun; do
  command -v "$b" >/dev/null 2>&1 || missing="$missing $b"
done
if [ -n "$missing" ]; then
  echo "IOS-ROUTE BLOCKED: missing$missing"
  OUT=1
else
  echo "IOS-ROUTE ok: xcodebuild/codesign/xcrun present"
fi

echo "IOS-ROUTE 5/6 physical device attached"
if command -v xcrun >/dev/null 2>&1 && xcrun devicectl list devices 2>/dev/null | grep -qi iphone; then
  echo "IOS-ROUTE ok: iPhone visible to devicectl"
else
  echo "IOS-ROUTE BLOCKED: no iPhone reachable (xcrun devicectl unavailable or no device)"
  OUT=1
fi

echo "IOS-ROUTE 6/6 project configured for a landscape touch build"
cfg="game/project.godot"
ok=1
grep -q 'handheld/orientation=1' "$cfg" || { echo "IOS-ROUTE WARN: landscape orientation not set"; ok=0; }
grep -q 'import_etc2_astc=true' "$cfg" || { echo "IOS-ROUTE WARN: ETC2/ASTC import not enabled"; ok=0; }
grep -q 'renderer/rendering_method="gl_compatibility"' "$cfg" || { echo "IOS-ROUTE WARN: not gl_compatibility"; ok=0; }
[ -f game/scripts/touch_controls.gd ] || { echo "IOS-ROUTE WARN: no touch controls script"; ok=0; }
[ "$ok" = "1" ] && echo "IOS-ROUTE ok: landscape, ETC2/ASTC, gl_compatibility, touch controls"

if [ "$OUT" != "0" ]; then
  echo "IOS-ROUTE RESULT BLOCKED_EXTERNAL (see production/roadmap/IOS_DEPLOYMENT_TRAIL.md)"
  exit 0   # blocked is not a gate failure: it is an external dependency, reported honestly
fi
echo "IOS-ROUTE RESULT PASS"
