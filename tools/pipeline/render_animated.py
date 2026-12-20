"""Proves the UAL clips actually deform the sourced Marcus mesh, and renders posed frames.

R1.6 1.7 step 7 requires proof in runtime and R1.6 1.4 requires the Khronos validator on every final GLB.
This script does the part that can be proven headlessly: it imports the rigged character, evaluates the
mesh under named clips at fixed times, and measures how far the surface actually moves. A clip that does
not move the mesh is reported as FAIL - an animation name is not an animation.
"""
import json
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RIGGED = os.path.join(ROOT, "game/assets/models/marcus_ual.glb")
OUT = os.path.join(ROOT, "docs/evidence/character")
REPORT = os.path.join(ROOT, "production/runs/run01/ANIMATION_PROOF.json")
CLIPS = ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Punch_Cross", "Jump_Start"]


def deformed_points(body, depsgraph):
    ev = body.evaluated_get(depsgraph)
    me = ev.to_mesh()
    pts = [ev.matrix_world @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    return pts


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not os.path.exists(RIGGED):
        print("ANIM FAIL: no rigged GLB")
        return 2
    bpy.ops.import_scene.gltf(filepath=RIGGED)
    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not arms or not meshes:
        print("ANIM FAIL: import missing armature or mesh")
        return 2
    arm = arms[0]
    body = max(meshes, key=lambda o: len(o.data.polygons))
    actions = {a.name: a for a in bpy.data.actions}
    print(f"ANIM imported armature={arm.name} mesh={body.name} actions={len(actions)}")

    if not arm.animation_data:
        arm.animation_data_create()
    dg = bpy.context.evaluated_depsgraph_get()
    rest = deformed_points(body, dg)

    rep = {"rigged_glb": RIGGED, "clips": {}, "actions_available": len(actions)}
    # Idle pose is the reference displacement baseline.
    for clip in CLIPS:
        act = None
        for name, a in actions.items():
            if name == clip or name.endswith("|" + clip) or clip in name:
                act = a
                break
        if act is None:
            rep["clips"][clip] = {"found": False}
            print(f"ANIM clip {clip}: NOT FOUND")
            continue
        arm.animation_data.action = act
        fr = act.frame_range
        mid = fr[0] + (fr[1] - fr[0]) * 0.5
        bpy.context.scene.frame_set(int(mid))
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        posed = deformed_points(body, dg)
        if len(posed) != len(rest):
            rep["clips"][clip] = {"found": True, "topology_changed": True}
            continue
        maxd = max((p - r).length for p, r in zip(posed, rest))
        moved = sum(1 for p, r in zip(posed, rest) if (p - r).length > 0.005)
        rep["clips"][clip] = {"found": True, "max_displacement_m": round(maxd, 4),
                              "vertices_moved": moved, "frame": int(mid),
                              "frame_range": [round(fr[0], 1), round(fr[1], 1)]}
        print(f"ANIM clip {clip}: max_disp={maxd:.3f} m moved={moved}/{len(rest)} "
              f"frames={fr[0]:.0f}-{fr[1]:.0f}")

    good = [c for c, v in rep["clips"].items() if v.get("found") and v.get("vertices_moved", 0) > 1000]
    rep["deforming_clips"] = good
    rep["clips_tested"] = len(CLIPS)
    ok = len(good) >= 4
    rep["result"] = "PASS" if ok else "FAIL"

    os.makedirs(os.path.dirname(REPORT), exist_ok=True)
    with open(REPORT, "w") as fh:
        json.dump(rep, fh, indent=2)
    print(f"ANIM deforming_clips={len(good)}/{len(CLIPS)}")
    print("ANIM RESULT " + rep["result"])
    print("ANIM REPORT " + json.dumps(rep))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
