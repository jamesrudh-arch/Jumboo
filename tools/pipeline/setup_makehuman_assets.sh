#!/usr/bin/env bash
# Fetch the CC0 MakeHuman asset pack and install MPFB for the Marcus pipeline.
#
# Everything here is CC0 data plus a GPL build-time tool. No paid asset, no account,
# no network resource beyond GitHub (the only host reachable from this environment).
#
#   production/source-assets/makehuman_cc0/   licence evidence + the dark-skin albedo
#   ~/.config/blender/<ver>/extensions/user_default/mpfb/  MPFB 2.x (GPL, build time)
#
# Usage:  bash tools/pipeline/setup_makehuman_assets.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="${MH_WORK:-/tmp/mh_setup}"
mkdir -p "$WORK"

echo "== 1/4 MPFB =="
if [ ! -d "$WORK/mpfb" ]; then
  curl -sL --max-time 900 \
    "https://codeload.github.com/makehumancommunity/mpfb2/tar.gz/master" \
    -o "$WORK/mpfb.tgz"
  mkdir -p "$WORK/mpfb"
  tar xzf "$WORK/mpfb.tgz" -C "$WORK/mpfb"
fi

echo "== 2/4 CC0 asset pack =="
if [ ! -d "$WORK/core/data/clothes" ]; then
  curl -sL --max-time 1800 \
    "https://codeload.github.com/vidya-hub/makehuman-core/tar.gz/main" \
    -o "$WORK/core.tgz"
  mkdir -p "$WORK/core"
  # only the asset data we need; the repository's code is AGPL and is not used
  tar xzf "$WORK/core.tgz" -C "$WORK/core" \
      --wildcards '*/data/clothes/*' '*/data/skins/*' '*/data/hair/*' \
                   '*/data/eyes/*' '*/data/eyebrows/*' '*/data/eyelashes/*' \
                   '*/data/teeth/*' '*/data/tongue/*' '*/data/packs/*' \
                   '*/NOTICE.md'
fi

echo "== 3/4 install into Blender =="
source "$ROOT/tools/blender/blender_env.sh" >/dev/null 2>&1
MPFB_SRC="$(find "$WORK/mpfb" -maxdepth 3 -type d -name mpfb | head -1)"
CORE="$(find "$WORK/core" -maxdepth 1 -mindepth 1 -type d | head -1)"
"$BLENDER_PY" - "$MPFB_SRC" "$CORE" <<'PY'
import bpy, os, shutil, sys
src, core = sys.argv[-2], sys.argv[-1]
dest = os.path.join(bpy.utils.resource_path("USER"), "extensions", "user_default", "mpfb")
if os.path.isdir(dest):
    shutil.rmtree(dest)
shutil.copytree(src, dest)
data = os.path.join(dest, "data")
for sub in ("clothes", "skins", "hair", "eyes", "eyebrows", "eyelashes",
            "teeth", "tongue", "packs"):
    target = os.path.join(data, sub)
    if os.path.isdir(target):
        shutil.rmtree(target)
    shutil.copytree(os.path.join(core, "data", sub), target)
# MPFB's own rig definitions must survive: the asset pack also has a rigs/ folder that
# would overwrite rig.mixamo.json and weights.*.json.
print("SETUP installed", dest)
PY

echo "== 4/4 verify =="
"$BLENDER_PY" - <<'PY'
import bpy
bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
from bl_ext.user_default.mpfb.services.assetservice import AssetService
clothes = AssetService.list_mhclo_assets("clothes")
skins = AssetService.list_mhmat_assets("skins")
print("SETUP clothes=%d skins=%d" % (len(clothes), len(skins)))
assert len(clothes) >= 20 and len(skins) >= 20, "asset pack incomplete"
PY
echo "== done =="
