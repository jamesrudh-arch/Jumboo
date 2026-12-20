#!/usr/bin/env bash
# Locate or download the exact official Godot 4.7.2 stable Linux x86_64 editor.
# The release asset digest is read from GitHub's official release API and verified before extraction.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXPECTED_RELEASE='4.7.2.stable.official'
EXPECTED_SOURCE='4.7.2.stable.custom_build'
ASSET='Godot_v4.7.2-stable_linux.x86_64.zip'
INSTALL_DIR="$ROOT/.tools/godot-4.7.2"
DEFAULT_BIN="$INSTALL_DIR/Godot_v4.7.2-stable_linux.x86_64"

verify_version() {
  local candidate="$1" output
  if [[ ! -x "$candidate" ]]; then
    echo "Godot executable is not executable: $candidate" >&2
    return 1
  fi
  output="$("$candidate" --version 2>&1)" || {
    echo "Could not query Godot version at $candidate: $output" >&2
    return 1
  }
  if [[ "$output" != "$EXPECTED_RELEASE" ]]; then
    if [[ "$output" == "$EXPECTED_SOURCE" && "${GODOT_ALLOW_CUSTOM_BUILD:-0}" == "1" ]]; then
      echo "WARNING: accepting non-official source build by explicit GODOT_ALLOW_CUSTOM_BUILD=1" >&2
    else
      echo "Expected the official Godot 4.7.2 stable binary ('$EXPECTED_RELEASE'); got '$output' from $candidate. For diagnostic-only source builds, explicitly set GODOT_ALLOW_CUSTOM_BUILD=1." >&2
      return 1
    fi
  fi
  printf '%s\n' "$candidate"
}

if [[ -n "${GODOT_BIN:-}" ]]; then
  if [[ "$GODOT_BIN" == */* ]]; then
    candidate="$GODOT_BIN"
  else
    candidate="$(command -v "$GODOT_BIN" || true)"
  fi
  [[ -n "$candidate" ]] || { echo "GODOT_BIN not found: $GODOT_BIN" >&2; exit 1; }
  verify_version "$candidate"
  exit 0
fi

if [[ -x "$DEFAULT_BIN" ]]; then
  verify_version "$DEFAULT_BIN"
  exit 0
fi

command -v python3 >/dev/null || { echo 'python3 is required to verify GitHub release metadata.' >&2; exit 1; }
command -v curl >/dev/null || { echo 'curl is required to download Godot.' >&2; exit 1; }
command -v unzip >/dev/null || { echo 'unzip is required to extract Godot.' >&2; exit 1; }
command -v sha256sum >/dev/null || { echo 'sha256sum is required to verify Godot.' >&2; exit 1; }

mkdir -p "$INSTALL_DIR"
tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/godot-4.7.2.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT
api='https://api.github.com/repos/godotengine/godot/releases/tags/4.7.2-stable'
meta="$tmp_dir/release.json"
curl --fail --silent --show-error --location "$api" -o "$meta"
readarray -t release_values < <(python3 - "$meta" "$ASSET" <<'PY'
import json, sys
release = json.load(open(sys.argv[1], encoding="utf-8"))
if release.get("tag_name") != "4.7.2-stable" or release.get("draft"):
    raise SystemExit("GitHub did not return the official Godot 4.7.2 stable release")
asset = next((a for a in release.get("assets", []) if a.get("name") == sys.argv[2]), None)
if not asset:
    raise SystemExit("The official release does not contain the requested Linux x86_64 editor")
digest = asset.get("digest", "")
if not digest.startswith("sha256:") or len(digest) != len("sha256:") + 64:
    raise SystemExit("The official release API did not provide a SHA-256 digest")
print(asset["browser_download_url"])
print(digest.split(":", 1)[1])
PY
)
download_url="${release_values[0]}"
expected_sha="${release_values[1]}"
archive="$tmp_dir/$ASSET"
curl --fail --silent --show-error --location "$download_url" -o "$archive"
actual_sha="$(sha256sum "$archive" | awk '{print $1}')"
if [[ "$actual_sha" != "$expected_sha" ]]; then
  echo "Godot archive SHA-256 mismatch: expected $expected_sha, got $actual_sha" >&2
  exit 1
fi
unzip -q "$archive" -d "$INSTALL_DIR"
chmod +x "$DEFAULT_BIN"
verify_version "$DEFAULT_BIN"
