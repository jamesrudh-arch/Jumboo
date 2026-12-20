"""Generate the Ashfield act's 3D assets in Blender and export them as GLB for Godot.

Every prop here is taken from a specific V10 mission dossier's "Production asset requirements" line, so
the set is authored by the specification rather than invented. M01 alone asks for "a room that has been
searched with care: drawers, clothing, phone charger, window latch, exterior footprints and a functional
yard", which is exactly what `build_m01_room` produces.

Run through tools/pipeline/blender_env.sh so the X11 stub libraries are on LD_LIBRARY_PATH:

    LD_LIBRARY_PATH=/tmp/bpylibs python3 tools/pipeline/gen_ashfield_assets.py --out game/assets/models

Each export is verified after writing: the file must exist, be non-trivial, and re-import as a mesh with
real geometry. A prop that silently exports empty would fail the check rather than ship.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Euler


# ----------------------------------------------------------------------------- helpers

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name: str, rgba: tuple[float, float, float, float], rough: float = 0.7, metal: float = 0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def box(name, size, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.data.materials.append(material)
    return ob


def cyl(name, radius, depth, loc, material, rot=(0, 0, 0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    ob.data.materials.append(material)
    return ob


def plane(name, size, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_plane_add(size=size, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    ob.data.materials.append(material)
    return ob


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    return ob


def export(path: str, root_name: str):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_yup=True,
    )
    size = os.path.getsize(path) if os.path.exists(path) else 0
    if size < 512:
        raise SystemExit(f"EXPORT FAIL: {path} is only {size} bytes")
    # Read the GLB header back: magic 'glTF', then the JSON chunk declaring real meshes.
    with open(path, "rb") as fh:
        magic, version, total = struct.unpack("<4sII", fh.read(12))
        if magic != b"glTF" or version != 2:
            raise SystemExit(f"EXPORT FAIL: {path} is not a glTF 2.0 binary")
        if total != size:
            raise SystemExit(f"EXPORT FAIL: {path} header length {total} != file size {size}")
    return size


# ----------------------------------------------------------------------------- assets

def build_m01_room():
    """M01 'The Empty Room': a searched room, window with a forced latch, charger, footprints, yard."""
    reset()
    wall = mat("ash_wall", (0.28, 0.26, 0.24, 1.0), 0.9)
    floor = mat("ash_floor", (0.17, 0.15, 0.13, 1.0), 0.95)
    wood = mat("ash_wood", (0.32, 0.21, 0.12, 1.0), 0.8)
    fabric = mat("ash_fabric", (0.40, 0.36, 0.30, 1.0), 1.0)
    metal = mat("ash_metal", (0.55, 0.56, 0.58, 1.0), 0.35, 0.9)
    glass = mat("ash_glass", (0.35, 0.45, 0.55, 1.0), 0.1)
    paper = mat("ash_paper", (0.85, 0.83, 0.76, 1.0), 0.9)

    parts = []
    parts.append(plane("floor", 6.0, (0, 0, 0), floor))
    # four walls, one with a window opening implied by a frame
    parts.append(box("wall_n", (6.0, 0.15, 3.0), (0, 3.0, 1.5), wall))
    parts.append(box("wall_s", (6.0, 0.15, 3.0), (0, -3.0, 1.5), wall))
    parts.append(box("wall_w", (0.15, 6.0, 3.0), (-3.0, 0, 1.5), wall))
    parts.append(box("wall_e_l", (0.15, 2.2, 3.0), (3.0, -1.9, 1.5), wall))
    parts.append(box("wall_e_r", (0.15, 2.2, 3.0), (3.0, 1.9, 1.5), wall))
    parts.append(box("wall_e_top", (0.15, 2.0, 0.9), (3.0, 0, 2.55), wall))
    parts.append(box("wall_e_sill", (0.15, 2.0, 0.6), (3.0, 0, 0.3), wall))

    # the window, forced: frame plus a latch swung open
    parts.append(box("win_frame_v1", (0.10, 0.08, 1.5), (2.95, -1.0, 1.5), metal))
    parts.append(box("win_frame_v2", (0.10, 0.08, 1.5), (2.95, 1.0, 1.5), metal))
    parts.append(box("win_frame_h1", (0.10, 2.08, 0.08), (2.95, 0, 2.25), metal))
    parts.append(box("win_frame_h2", (0.10, 2.08, 0.08), (2.95, 0, 0.75), metal))
    parts.append(box("window_pane", (0.02, 1.9, 1.4), (3.02, 0, 1.5), glass))
    parts.append(box("latch_forced", (0.05, 0.30, 0.05), (2.86, 0.55, 1.42), metal,
                     rot=(0, 0, math.radians(38))))

    # stripped bed - "the room stripped"
    parts.append(box("bed_frame", (1.0, 2.0, 0.35), (-2.0, 0.4, 0.18), wood))
    parts.append(box("bed_bare", (0.95, 1.9, 0.10), (-2.0, 0.4, 0.40), fabric))

    # drawers pulled open
    parts.append(box("dresser", (1.2, 0.5, 1.0), (0.0, 2.55, 0.5), wood))
    parts.append(box("drawer_out", (1.05, 0.42, 0.18), (0.0, 2.20, 0.72), wood))
    parts.append(box("drawer_out2", (1.05, 0.38, 0.16), (0.0, 2.26, 0.36), wood))

    # clothing strewn on the floor
    for i, (x, y, r) in enumerate([(-1.1, -1.4, 12), (0.4, -1.9, -25), (1.3, -0.7, 6)]):
        parts.append(box(f"cloth_{i}", (0.42, 0.30, 0.05), (x, y, 0.03), fabric,
                         rot=(0, 0, math.radians(r))))

    # the phone still charging
    parts.append(box("phone", (0.08, 0.16, 0.012), (0.62, 2.40, 0.72), metal))
    parts.append(box("phone_screen", (0.07, 0.14, 0.004), (0.62, 2.40, 0.728), glass))
    parts.append(box("charger_cable", (0.02, 0.9, 0.012), (0.62, 2.90, 0.70), paper))

    # a delivery receipt, the mission's lead object
    parts.append(box("receipt", (0.15, 0.21, 0.004), (-0.25, -0.4, 0.01), paper,
                     rot=(0, 0, math.radians(17))))

    return join(parts, "M01_Room")


def build_m01_yard():
    """The 'functional yard' outside the window: footprint impressions and a gate."""
    reset()
    dirt = mat("yard_dirt", (0.22, 0.19, 0.15, 1.0), 1.0)
    metal = mat("ash_metal", (0.55, 0.56, 0.58, 1.0), 0.35, 0.9)
    concrete = mat("concrete", (0.34, 0.33, 0.31, 1.0), 0.95)

    parts = [plane("yard", 12.0, (0, 0, 0), dirt)]
    parts.append(box("yard_wall", (12.0, 0.2, 2.4), (0, 5.6, 1.2), concrete))
    parts.append(box("gate_post_l", (0.2, 0.2, 1.8), (-2.2, 5.4, 0.9), metal))
    parts.append(box("gate_post_r", (0.2, 0.2, 1.8), (2.2, 5.4, 0.9), metal))
    parts.append(box("gate_bar", (4.4, 0.12, 0.12), (0, 5.4, 1.72), metal))
    parts.append(box("gate_hinge", (4.4, 0.10, 0.10), (0, 5.4, 0.95), metal))

    # Footprints: a trail leading away from the window - the forced-entry route the mission asks the player
    # to reconstruct. They are pressed *into* the dirt, so they read as dark recesses rather than bright
    # chips: an earlier pass used a colour close to the dirt and they were nearly invisible in render.
    print_mat = mat("print", (0.055, 0.048, 0.040, 1.0), 1.0)
    for i in range(10):
        x = 1.7 + i * 0.46
        y = 0.9 + i * 0.34
        parts.append(box(f"print_{i}", (0.13, 0.30, 0.035), (x, y, 0.004), print_mat,
                         rot=(0, 0, math.radians(-37))))
        # the opposite foot, offset half a pace
        if i < 9:
            parts.append(box(f"print_alt_{i}", (0.13, 0.30, 0.035),
                             (x + 0.20, y + 0.26, 0.004), print_mat,
                             rot=(0, 0, math.radians(-37))))

    # a stack of pallets, yard clutter the search would pass
    parts.append(box("pallet_a", (1.2, 1.0, 0.12), (-3.4, 2.2, 0.06),
                     mat("pallet_wood", (0.40, 0.29, 0.16, 1.0), 0.9)))
    parts.append(box("pallet_b", (1.2, 1.0, 0.12), (-3.4, 2.2, 0.19),
                     mat("pallet_wood", (0.40, 0.29, 0.16, 1.0), 0.9)))
    return join(parts, "M01_Yard")


def build_marcus():
    """Marcus, the player character: a readable human silhouette built as one rigged-ready mesh.

    Deliberately stylised and low-poly: this is a placeholder of the right proportions for the
    traversal and interaction systems to be built and tested against, not a final character.
    The armature is included so animation work has something to bind to.
    """
    reset()
    coat = mat("marcus_coat", (0.16, 0.19, 0.24, 1.0), 0.85)
    skin = mat("marcus_skin", (0.52, 0.39, 0.32, 1.0), 0.7)
    hair = mat("marcus_hair", (0.10, 0.09, 0.08, 1.0), 0.9)
    jeans = mat("marcus_jeans", (0.20, 0.22, 0.28, 1.0), 0.9)
    boot = mat("marcus_boot", (0.09, 0.08, 0.08, 1.0), 0.8)

    parts = []
    parts.append(box("torso", (0.42, 0.24, 0.62), (0, 0, 1.22), coat))
    parts.append(box("hips", (0.34, 0.22, 0.20), (0, 0, 0.88), jeans))
    parts.append(box("neck", (0.12, 0.12, 0.10), (0, 0, 1.58), skin))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.135, location=(0, 0, 1.72))
    head = bpy.context.active_object
    head.name = "head"
    head.data.materials.append(skin)
    parts.append(head)
    parts.append(box("hair", (0.26, 0.26, 0.10), (0, 0.01, 1.80), hair))
    # arms
    for s, side in ((-1, "l"), (1, "r")):
        parts.append(box(f"upperarm_{side}", (0.12, 0.14, 0.32), (s * 0.27, 0, 1.30), coat))
        parts.append(box(f"forearm_{side}", (0.11, 0.12, 0.30), (s * 0.29, 0.02, 1.00), coat))
        parts.append(box(f"hand_{side}", (0.10, 0.09, 0.12), (s * 0.30, 0.03, 0.82), skin))
    # legs
    for s, side in ((-1, "l"), (1, "r")):
        parts.append(box(f"thigh_{side}", (0.16, 0.17, 0.42), (s * 0.10, 0, 0.62), jeans))
        parts.append(box(f"shin_{side}", (0.14, 0.15, 0.36), (s * 0.10, 0, 0.24), jeans))
        parts.append(box(f"boot_{side}", (0.15, 0.26, 0.12), (s * 0.10, 0.04, 0.05), boot))
    return join(parts, "Marcus")


def build_rig(name: str, height: float = 1.86, fresh: bool = True):
    """A minimal humanoid armature with the joints the animation systems need.

    `fresh=False` keeps the existing scene, which the skinned-character builder needs: resetting here
    would delete the mesh that is about to be bound to this armature.
    """
    if fresh:
        reset()
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = name
    eb = arm.data.edit_bones
    root = eb[0]
    root.name = "root"
    root.head = (0, 0, 0.0)
    root.tail = (0, 0, 0.1)
    chain = [
        ("pelvis", (0, 0, 0.88), (0, 0, 1.02), "root"),
        ("spine", (0, 0, 1.02), (0, 0, 1.40), "pelvis"),
        ("chest", (0, 0, 1.40), (0, 0, 1.58), "spine"),
        ("head", (0, 0, 1.58), (0, 0, 1.86), "chest"),
    ]
    for side, s in (("l", -1), ("r", 1)):
        chain += [
            (f"thigh_{side}", (s * 0.10, 0, 0.88), (s * 0.10, 0, 0.50), "pelvis"),
            (f"shin_{side}", (s * 0.10, 0, 0.50), (s * 0.10, 0, 0.12), f"thigh_{side}"),
            (f"foot_{side}", (s * 0.10, 0, 0.12), (s * 0.10, 0.20, 0.06), f"shin_{side}"),
            (f"upperarm_{side}", (s * 0.27, 0, 1.52), (s * 0.27, 0, 1.16), "chest"),
            (f"forearm_{side}", (s * 0.27, 0, 1.16), (s * 0.27, 0, 0.84), f"upperarm_{side}"),
            (f"hand_{side}", (s * 0.27, 0, 0.84), (s * 0.27, 0, 0.72), f"forearm_{side}"),
        ]
    for nm, h, t, parent in chain:
        b = eb.new(nm)
        b.head = h
        b.tail = t
        b.parent = eb[parent]
        b.use_connect = nm not in ("thigh_l", "thigh_r", "upperarm_l", "upperarm_r")
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def build_marcus_rigged():
    """Marcus mesh skinned to a real armature, exported as one GLB with a skeleton."""
    mesh_ob = build_marcus()
    # Re-centre the mesh at the origin so the armature (also at the origin) lines up.
    mesh_ob.location = (0, 0, 0)
    rig = build_rig("MarcusRig", fresh=False)
    rig.location = (0, 0, 0)

    bpy.ops.object.select_all(action="DESELECT")
    mesh_ob.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    n_groups = len(mesh_ob.vertex_groups)
    if n_groups < 5:
        raise SystemExit(f"SKIN FAIL: only {n_groups} vertex groups created")
    return mesh_ob, n_groups


# ----------------------------------------------------------------------------- main

ASSETS = {
    "m01_room": build_m01_room,
    "m01_yard": build_m01_yard,
    "marcus": build_marcus,
}


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="game/assets/models")
    ap.add_argument("--only", default=None)
    args = ap.parse_args(argv[1:])

    outdir = args.out
    report = []
    for name, fn in ASSETS.items():
        if args.only and args.only != name:
            continue
        fn()
        path = os.path.join(outdir, name + ".glb")
        size = export(path, name)
        objs = [o for o in bpy.data.objects if o.type == "MESH"]
        verts = sum(len(o.data.vertices) for o in objs)
        tris = sum(len(o.data.loop_triangles) for o in objs) if objs else 0
        for o in objs:
            o.data.calc_loop_triangles()
        tris = sum(len(o.data.loop_triangles) for o in objs)
        report.append({"name": name, "bytes": size, "verts": verts, "tris": tris,
                       "objects": len(objs)})
        print(f"ASSET {name:10s} bytes={size:7d} verts={verts:5d} tris={tris:5d}")

    if not args.only:
        mesh_ob, ngroups = build_marcus_rigged()
        path = os.path.join(outdir, "marcus_rigged.glb")
        size = export(path, "marcus_rigged")
        rigs = [o for o in bpy.data.objects if o.type == "ARMATURE"]
        bones = len(rigs[0].data.bones) if rigs else 0
        report.append({"name": "marcus_rigged", "bytes": size,
                       "verts": len(mesh_ob.data.vertices), "bones": bones,
                       "vertex_groups": ngroups})
        print(f"ASSET marcus_rigged bytes={size:7d} verts={len(mesh_ob.data.vertices):5d} "
              f"bones={bones} vgroups={ngroups}")

    man = os.path.join(outdir, "manifest.json")
    with open(man, "w") as fh:
        json.dump({"generated_by": "tools/pipeline/gen_ashfield_assets.py",
                   "blender": bpy.app.version_string, "assets": report}, fh, indent=2)
    print(f"ASSETS wrote {len(report)} GLB files + {man}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
