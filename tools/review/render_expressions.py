"""Render a character's facial expressions by driving its real blendshapes.

Facial rigs are usually described rather than shown. This imports the character, lists the shape
keys the file actually contains, then sets named expressions and photographs the face for each —
so the gallery shows the mouth and brows actually deformed, not a still face labelled "angry".

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_expressions.py --in FILE.vrm --out DIR --name STEM
"""

import argparse
import json
import math
import os

import bpy
import addon_utils
from mathutils import Vector

# expressions built from the ARKit/PerfectSync names this asset ships
EXPRESSIONS = {
    "neutral": {},
    "joy": {"Fcl_ALL_Joy": 1.0},
    "angry": {"Fcl_ALL_Angry": 1.0},
    "sorrow": {"Fcl_ALL_Sorrow": 1.0},
    "surprised": {"Fcl_ALL_Surprised": 1.0},
    "fun": {"Fcl_ALL_Fun": 1.0},
    # visemes: the shapes lip-sync drives
    "viseme_A": {"Fcl_MTH_A": 1.0},
    "viseme_E": {"Fcl_MTH_E": 1.0},
    "viseme_O": {"Fcl_MTH_O": 1.0},
    "blink": {"Fcl_EYE_Close": 1.0},
}


def face_object():
    best = None
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or not o.data.shape_keys:
            continue
        n = len(o.data.shape_keys.key_blocks)
        if best is None or n > len(best.data.shape_keys.key_blocks):
            best = o
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=520)
    ap.add_argument("--samples", type=int, default=22)
    ap.add_argument("--views", default="expression")
    args = ap.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.src))

    # VRoid/VRM files use KHR_materials_unlit (MToon), which Blender imports as emission+transparent
    # mixes. Emission ignores lights, so the face would render as flat cardboard. Rebuild each
    # material as a lit Principled BSDF that keeps the original base-colour texture.
    converted = 0
    # remember each texture node's image before clearing, then rebuild a fresh image node
    for mat in list(bpy.data.materials):
        if not mat.use_nodes:
            continue
        nt = mat.node_tree
        tex_img = None
        uv_name = None
        for n in nt.nodes:
            if n.bl_idname == "ShaderNodeUVMap" and n.uv_map:
                uv_name = n.uv_map
            if n.bl_idname == "ShaderNodeTexImage" and n.image and tex_img is None:
                tex_img = n.image
        colour = (1, 1, 1, 1)
        emit = next((n for n in nt.nodes if n.bl_idname == "ShaderNodeEmission"), None)
        if emit is not None:
            try:
                colour = tuple(emit.inputs["Color"].default_value)
            except Exception:
                pass
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = 0.55
        if tex_img is not None:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = tex_img
            if uv_name:
                uvn = nt.nodes.new("ShaderNodeUVMap")
                uvn.uv_map = uv_name
                nt.links.new(uvn.outputs["UV"], tx.inputs["Vector"])
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
            nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
        else:
            bsdf.inputs["Base Color"].default_value = colour
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        if mat.blend_method != "OPAQUE":
            mat.blend_method = "BLEND"
        converted += 1

    # the file faces -Y in Blender's convention after import; turn it to face the camera
    for o in bpy.context.scene.objects:
        if o.parent is None and o.type in ("MESH", "ARMATURE"):
            o.rotation_mode = "XYZ"
            o.rotation_euler = (o.rotation_euler.x, o.rotation_euler.y,
                                o.rotation_euler.z + math.radians(180))

    face = face_object()
    if face is None:
        raise SystemExit("render_expressions: no mesh with shape keys in %s" % args.src)
    keys = [k.name for k in face.data.shape_keys.key_blocks]

    arm = next((o for o in bpy.context.scene.objects if o.type == "ARMATURE"), None)
    head_bone = None
    if arm:
        for cand in ("J_Bip_C_Head", "Head", "head"):
            if cand in arm.data.bones:
                head_bone = cand
                break

    # frame the head from the head bone's world position when there is one
    if arm and head_bone:
        pb = arm.pose.bones[head_bone]
        center = arm.matrix_world @ pb.head
        center = center + Vector((0, 0, 0.06))
        head_size = 0.30
    else:
        lo = Vector((1e9,) * 3)
        hi = Vector((-1e9,) * 3)
        for c in face.bound_box:
            w = face.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
        center = (lo + hi) * 0.5
        head_size = (hi - lo).z * 0.28

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.15

    world = bpy.data.worlds.new("face_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.055, 0.065, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.1

    for nm, dv, power in [("key", Vector((0.8, -1.0, 0.8)), 42.0),
                          ("fill", Vector((-1.1, -0.7, 0.2)), 16.0),
                          ("rim", Vector((0.1, 1.0, 0.9)), 30.0)]:
        data = bpy.data.lights.new(nm, type="AREA")
        data.energy = power
        data.size = 0.6
        o = bpy.data.objects.new(nm, data)
        o.location = center + dv.normalized() * 0.9
        o.rotation_euler = (center - o.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)

    lens = 70.0
    half = math.atan(18.0 / lens)
    cd = bpy.data.cameras.new("cam")
    cd.lens = lens
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    dist = (head_size * 0.5) / math.tan(half) / 0.75
    az, el = math.radians(9), math.radians(3)
    cam.location = center + Vector((math.cos(el) * math.sin(az),
                                    -math.cos(el) * math.cos(az),
                                    math.sin(el))) * dist
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(args.outdir, exist_ok=True)
    kb = face.data.shape_keys.key_blocks
    done = []
    for expr, weights in EXPRESSIONS.items():
        # reset every key, then apply this expression
        for k in kb:
            k.value = 0.0
        applied = {}
        for name, w in weights.items():
            if name in kb:
                kb[name].value = w
                applied[name] = w
        bpy.context.view_layer.update()
        path = os.path.join(args.outdir, "%s_%s.png" % (args.name, expr))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        done.append({"expression": expr, "applied": applied,
                     "file": os.path.basename(path)})

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.src),
        "bytes": os.path.getsize(args.src),
        "shape_key_count": len(keys),
        "shape_keys": keys,
        "armature_bones": len(arm.data.bones) if arm else 0,
        "head_bone": head_bone,
        "expressions_rendered": done,
        "note": ("Each frame sets the named blendshape keys on the imported file and re-renders. "
                 "The viseme rows are the shapes a lip-sync system drives. This proves the "
                 "blendshapes exist and deform the mesh; it does not prove Godot plays them."),
    }
    with open(os.path.join(args.outdir, "%s_expressions.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("EXPRESSIONS %s keys=%d rendered=%d" % (args.name, len(keys), len(done)))


main()
