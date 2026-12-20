#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_DIR="$(cd "$PROJECT_DIR/.." && pwd)"
LOG_PATH="${VALIDATION_LOG:-$REPO_DIR/docs/evidence/m01/runtime_validation.log}"
mkdir -p "$(dirname "$LOG_PATH")"
if [[ -n "${GODOT_BIN:-}" ]]; then
  "$REPO_DIR/tools/ensure_godot_4_7_2.sh" >/dev/null
  ENGINE="$GODOT_BIN"
elif (($#)); then
  GODOT_BIN="$1" "$REPO_DIR/tools/ensure_godot_4_7_2.sh" >/dev/null
  ENGINE="$1"
else
  ENGINE="$("$REPO_DIR/tools/ensure_godot_4_7_2.sh")"
fi

{
  printf 'Godot runtime validation: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'Engine: %s (%s)\n' "$ENGINE" "$("$ENGINE" --version)"
  printf 'Project: %s\n' "$PROJECT_DIR"
} > "$LOG_PATH"

run_logged() {
  "$@" 2>&1 | tee -a "$LOG_PATH"
}

run_logged "$ENGINE" --headless --editor --path "$PROJECT_DIR" --quit

run_check() {
  local script="$1"
  shift
  printf '\n=== %s ===\n' "$script" | tee -a "$LOG_PATH"
  local extra=()
  if (($#)); then
    extra+=(-- "$@")
  fi
  run_logged "$ENGINE" --headless --path "$PROJECT_DIR" --script "tests/$script" "${extra[@]}"
}

run_check campaign_runtime_smoke.gd
run_check campaign_persistence_process.gd write
run_check campaign_persistence_process.gd read
run_check player_interaction_smoke.gd
run_check mission_runtime_check.gd
run_check mission_data_check.gd
run_check asset_import_check.gd
run_check district_check.gd
run_check m01_playthrough_check.gd
run_check m01_choice_branch_check.gd
run_check m01_input_effects_check.gd
run_check iphone_landscape_layout_check.gd
run_check opening_call_smoke.gd
run_check opening_default_timing.gd
run_check opening_to_gameplay_check.gd
run_check call_caption_smoke.gd
run_check character_motor_smoke.gd
run_check identity_smoke.gd
run_check provisional_call_smoke.gd
run_check touch_stick_smoke.gd

printf '\nGODOT RUNTIME VALIDATION: PASS\n' | tee -a "$LOG_PATH"
