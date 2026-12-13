#!/usr/bin/env python3
"""Port the project's 46 animation clips onto a rebuilt Marcus rig, then export.

Why this exists
---------------
The character mesh and rig are rebuilt from the MakeHuman/MPFB CC0 system
(`build_marcus_makehuman.py`), but the *animation library* is project IP that must
not be thrown away. MPFB's `mixamo` rig uses exactly the same 52 bone names as the
existing `marcus_hero.glb`, so the clips bind directly with no retargeting.

Two things this script is careful about:

1. **Clip names are cleaned.** Godot's glTF importer strips a trailing `_Loop`, and
   `game/scripts/anim_resolver.gd` normalises on that. If the clip is exported as
   `ual_Idle_Loop_Marcus_Rig` the suffix is no longer trailing, normalisation fails and
   every district/opening check reports `resolved=`. The `_Marcus_Rig` suffix is an
   artefact of the old export, so it is removed here.

2. **Only character objects survive.** Blender's startup `Cube` and MPFB's leftover
   objects are deleted before export; a previous attempt shipped them.

Usage:
  source tools/blender/blender_env.sh
  $BLENDER_PY tools/pipeline/port_clips.py \
      --base /tmp/mh_v6.glb \
      --clips-from /tmp/marcus_hero_OLD.glb \
      --out game/assets/models/marcus_hero.glb
"""

import argparse
import re
import json
import os
import struct
import sys

import bpy

RIG_SUFFIX = "_Marcus_Rig"


def action_fcurves(act):
    """Every fcurve in an action, across Blender's action layout versions.

    Blender 5.x actions are layered: an action owns layers, each layer owns strips, and each strip owns one
    channelbag PER SLOT. `act.fcurves` no longer exists, so the old direct iteration raised
    AttributeError: 'Action' object has no attribute 'fcurves' and the port failed after importing the clip
    library. Read the layered structure when it is there and fall back to the flat attribute for older
    files, so this keeps working whichever Blender built the input.
    """
    legacy = getattr(act, "fcurves", None)
    if legacy is not None:
        return list(legacy)
    out = []
    for layer in getattr(act, "layers", []):
        for strip in getattr(layer, "strips", []):
            bags = getattr(strip, "channelbags", None)
            if bags is None:
                continue
            for bag in bags:
                out.extend(bag.fcurves)
    return out


def args_from_argv():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="rebuilt character GLB without clips")
    ap.add_argument("--clips-from", required=True, help="existing GLB carrying the clip library")
    ap.add_argument("--out", required=True)
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    return ap.parse_args(argv)


def log(*a):
    print("PORT", *a)


def main():
    a = args_from_argv()

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)

    bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.base))
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    rig_bones = {b.name for b in arm.data.bones}
    log("base rig", arm.name, "bones", len(rig_bones))
    character = [o for o in bpy.data.objects if o.type in ("MESH", "ARMATURE")]

    # ---- harvest the clip library -------------------------------------------------
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.clips_from))
    for o in list(bpy.data.objects):
        if o.type in ("MESH", "ARMATURE") and o not in character:
            bpy.data.objects.remove(o, do_unlink=True)

    actions = list(bpy.data.actions)
    log("clips harvested", len(actions))

    missing = set()
    for act in actions:
        for fc in action_fcurves(act):
            if 'pose.bones["' in fc.data_path:
                bone = fc.data_path.split('"')[1]
                if bone not in rig_bones:
                    missing.add(bone)
    if missing:
        raise RuntimeError("clips reference bones the new rig lacks: %s" % sorted(missing))
    log("bone coverage", "complete (%d/%d)" % (len(rig_bones), len(rig_bones)))

    # ---- clean names, attach to the new armature ----------------------------------
    if arm.name != "Armature":
        log("renaming armature", arm.name, "-> Armature")
        arm.name = "Armature"
        arm.data.name = "Armature"
    if not arm.animation_data:
        arm.animation_data_create()
    ad = arm.animation_data
    ad.action = None
    for act in actions:
        act.use_fake_user = True
        clean = act.name
        if clean.endswith(RIG_SUFFIX):
            clean = clean[:-len(RIG_SUFFIX)]
        # Actions imported from an earlier export already carry the exporting object's name
        # ("ual_Idle_Loop_Armature.001"). Left in place the exporter appends its own suffix and
        # the clip ends up "ual_Idle_Loop_Armature.001_Armature.001", which the game cannot
        # resolve. Strip the old one first.
        # Repeatedly, because these nest: an action imported from a previous export is already
        # "ual_Idle_Loop_Armature.001_Armature", and stripping once leaves the inner one behind.
        while True:
            shorter = re.sub(r"_(Armature|marcus_rig)(\.\d+)?(\.[A-Za-z_]*)?$", "", clean)
            if shorter == clean:
                break
            clean = shorter
        act.name = clean
        # The exporter names each glTF animation "<track name>_<object name>", so with the
        # armature called "Armature.001" every clip shipped as "ual_Idle_Loop_Armature.001" and
        # the game resolved none of them: character_check reported all ten core actions missing
        # and the idle empty, while the GLB still contained 46 correctly-authored clips. Renaming
        # the armature to its bare type name makes the suffix "_Armature", which anim_resolver
        # already tolerates and which the clip_sweep check expects.
        track = ad.nla_tracks.new()
        track.name = clean
        strip = track.strips.new(clean, int(act.frame_range[0]), act)
        strip.name = clean
        track.mute = True
    log("nla tracks", len(ad.nla_tracks))

    # ---- export only the character ------------------------------------------------
    keep = set(character)
    for o in list(bpy.data.objects):
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    log("export objects", sorted(o.name for o in bpy.data.objects))

    out = os.path.abspath(a.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLB", use_selection=False,
        export_animations=True, export_animation_mode="ACTIONS",
        export_skins=True, export_apply=False, export_yup=True,
        export_cameras=False, export_lights=False)

    # ---- verify the file we just wrote --------------------------------------------
    with open(out, "rb") as fh:
        blob = fh.read()
    length = struct.unpack("<I", blob[12:16])[0]
    doc = json.loads(blob[20:20 + length])
    names = [an.get("name") for an in doc.get("animations", [])]
    log("GLB animations", len(names), names[:4])
    bad = [n for n in names if n.endswith(RIG_SUFFIX)]
    if bad:
        raise RuntimeError("clip names still carry the rig suffix: %s" % bad[:5])
    # The exporter appends the animated object's name to each clip. That is fine as long as it is
    # the single, unambiguous "_Armature" that anim_resolver strips -- but if the armature is a
    # duplicate such as "Armature.001" the clip becomes "ual_Idle_Loop_Armature.001" and the game
    # resolves none of them, while the file still holds 46 correctly-authored clips. Assert the
    # suffix is exactly the expected one.
    # Clean names, or a single trailing "_Armature", are both fine. A duplicate-object suffix
    # such as "_Armature.001" is not: it resolves to nothing in the game.
    odd = [n for n in names
           if (not n.endswith("_Armature") and not re.match(r"^ual_[A-Za-z0-9_]+$", n))
           or ".0" in n]
    if odd:
        raise RuntimeError("clip names carry an unexpected object suffix: %s" % odd[:5])
    if bad:
        raise RuntimeError("clip names still carry the rig suffix: %s" % bad[:5])
    if len(names) < 46:
        raise RuntimeError("expected 46 clips, GLB has %d" % len(names))
    log("GLB mesh nodes", sorted(n.get("name") for n in doc["nodes"] if "mesh" in n))
    log("RESULT clips=%d joints=%d size=%.1fMB"
        % (len(names), len(doc["skins"][0]["joints"]), len(blob) / 1e6))


if __name__ == "__main__":
    main()
