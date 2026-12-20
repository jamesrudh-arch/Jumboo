#!/usr/bin/env bash
# Decoder for Ogg Vorbis previews.
#
# This sandbox has no audio stack: Blender is compiled without Audaspace, there is no ffmpeg, and
# Python has no Vorbis support. miniaudio bundles its own decoder, so the Ogg assets can still be
# measured and drawn from their real samples instead of being skipped.
#
#   source tools/review/setup_audio.sh      # after this, $AUDIO_PY can run render_audio.py
set -u
VENV="${AUDIO_VENV:-/tmp/audenv}"
if [[ ! -x "$VENV/bin/python" ]]; then
  python3 -m venv "$VENV" || { echo "setup_audio: cannot create venv" >&2; return 1 2>/dev/null || exit 1; }
fi
"$VENV/bin/pip" install --quiet miniaudio || { echo "setup_audio: install failed" >&2; return 1 2>/dev/null || exit 1; }
"$VENV/bin/pip" install --quiet numpy || true
export AUDIO_PY="$VENV/bin/python"
echo "setup_audio: ready, AUDIO_PY=$AUDIO_PY"
