#!/usr/bin/env bash
# Arena sandbox runtime environment for the patched Godot 4.7 Vulkan headless build.
# Source this before invoking Godot:  . tools/runtime/godot_env.sh
#
# Requires (from tools/runtime/SETUP_GODOT_RENDER.md): the patched editor binary, a Vulkan ICD
# (SwiftShader extracted from the on-disk Chromium bundle) and X stubs.
export GODOT_BIN="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
export VK_ICD_FILENAMES=/tmp/swiftshader/vk_swiftshader_icd.json
export LD_LIBRARY_PATH=/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs:${LD_LIBRARY_PATH:-}

# godot_run <project_dir> <script.gd> [extra args]
godot_run() {
  local proj="$1"; shift
  local script="$1"; shift
  "$GODOT_BIN" --headless --rendering-driver vulkan --path "$proj" --script "$script" "$@"
}
