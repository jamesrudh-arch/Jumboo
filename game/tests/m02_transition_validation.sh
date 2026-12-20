#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_DIR="$(cd "$PROJECT_DIR/.." && pwd)"
LOG_PATH="${VALIDATION_LOG:-$REPO_DIR/docs/evidence/m02/m02_transition_runtime.log}"
mkdir -p "$(dirname "$LOG_PATH")"

if [[ -n "${GODOT_BIN:-}" ]]; then
  "$REPO_DIR/tools/ensure_godot_4_7_2.sh" >/dev/null
  ENGINE="$GODOT_BIN"
else
  ENGINE="$("$REPO_DIR/tools/ensure_godot_4_7_2.sh")"
fi

{
  printf 'M02 transition validation: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf 'Engine: %s (%s)\n' "$ENGINE" "$("$ENGINE" --version)"
  printf 'Project: %s\n' "$PROJECT_DIR"
} > "$LOG_PATH"

run_logged() {
  "$@" 2>&1 | tee -a "$LOG_PATH"
}

run_logged "$ENGINE" --headless --editor --path "$PROJECT_DIR" --quit
printf '\n=== m02_campaign_transition_check.gd ===\n' | tee -a "$LOG_PATH"
run_logged "$ENGINE" --headless --path "$PROJECT_DIR" --script tests/m02_campaign_transition_check.gd
printf '\nM02 TRANSITION VALIDATION: PASS\n' | tee -a "$LOG_PATH"
