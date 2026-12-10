"""Build the M01 'Empty Room' intro set as a closed, surfaced, shootable interior in Blender.

The existing m01_room.glb is a prop shell: four walls, no ceiling, no door, flat vertex-free materials, 302
triangles. It is fine as a gameplay prop but it cannot carry a cinematic, because a camera that moves at all
sees over the walls into the void.

This builds the room the opening actually needs - sealed, with a ceiling, door, window, and the staging the
scene calls for - and bakes its surface detail into an embedded atlas so it does not render as flat grey.

Layout (metres, +X east, +Y north, +Z up), matching the gameplay shell so collision stays coherent:
  floor 6.0 x 6.0, ceiling at 3.0, door on the west wall, window on the east wall.
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
from mathutils import Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from surface_bake import RECIPES as ARCH_RECIPES  # noqa: E402
from material_tiles import tile_and_assign  # noqa: E402

MAT_KIND = {
    "ir_plaster": "concrete",
    "ir_concrete": "concrete",
    "ir_brick": "brick",
    "ir_metal": "metal",
    "ir_wood": "wood",
    "ir_fabric": "fabric",
    "ir_paint": "concrete",
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgba, rough=0.82, metal=0.0, emit=None, emit_strength=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    # Blender 5 requires an explicit alpha component on Base Color.
    b.inputs["Base Color"].default_value = (*rgba[:3], 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit[:3], 1.0)
        b.inputs["Emission Strength"].default_value = emit_strength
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


def cyl(name, radius, depth, loc, material, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.data.materials.append(material)
    return ob


def join(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    return ob


def build_room():
    """A sealed room. Ceiling and a real doorway are what make camera movement possible."""
    reset()
    plaster = mat("ir_plaster", (0.30, 0.285, 0.265), 0.88)
    concrete = mat("ir_concrete", (0.22, 0.215, 0.205), 0.94)
    brick = mat("ir_brick", (0.26, 0.155, 0.105), 0.90)
    wood = mat("ir_wood", (0.245, 0.150, 0.088), 0.78)
    metal = mat("ir_metal", (0.42, 0.43, 0.445), 0.42, 0.82)
    fabric = mat("ir_fabric", (0.30, 0.27, 0.235), 0.98)
    paint = mat("ir_paint", (0.325, 0.300, 0.250), 0.86)

    P = []
    # --- shell -------------------------------------------------------------
    P.append(box("floor", (6.0, 6.0, 0.20), (0, 0, -0.10), concrete))
    P.append(box("ceiling", (6.0, 6.0, 0.20), (0, 0, 3.10), concrete))
    # north wall, brick to give the room one warm surface
    P.append(box("wall_n", (6.0, 0.18, 3.0), (0, 3.0, 1.5), brick))
    P.append(box("wall_s", (6.0, 0.18, 3.0), (0, -3.0, 1.5), plaster))

    # west wall with a DOORWAY opening (1.0 wide x 2.1 high) - the way Marcus comes in
    P.append(box("wall_w_a", (0.18, 2.45, 3.0), (-3.0, -1.775, 1.5), plaster))
    P.append(box("wall_w_b", (0.18, 2.55, 3.0), (-3.0, 1.725, 1.5), plaster))
    P.append(box("wall_w_head", (0.18, 1.0, 0.90), (-3.0, 0.05, 2.55), plaster))
    # door leaf, swung inward and hanging open - nobody closed it
    P.append(box("door_leaf", (0.06, 1.0, 2.1), (-2.55, -0.42, 1.05), paint,
                 rot=(0, 0, math.radians(28))))
    P.append(cyl("door_knob", 0.045, 0.09, (-2.35, -0.10, 1.02), metal, rot=(0, math.radians(90), 0)))
    # frame
    P.append(box("door_frame_l", (0.10, 0.09, 2.16), (-3.0, -0.50, 1.08), wood))
    P.append(box("door_frame_r", (0.10, 0.09, 2.16), (-3.0, 0.60, 1.08), wood))
    P.append(box("door_frame_h", (0.10, 1.15, 0.09), (-3.0, 0.05, 2.14), wood))

    # east wall with the WINDOW the intruder forced
    P.append(box("wall_e_a", (0.18, 2.5, 3.0), (3.0, -1.75, 1.5), plaster))
    P.append(box("wall_e_b", (0.18, 2.5, 3.0), (3.0, 1.75, 1.5), plaster))
    P.append(box("wall_e_sill", (0.18, 1.0, 0.75), (3.0, 0.0, 0.375), plaster))
    P.append(box("wall_e_head", (0.18, 1.0, 0.70), (3.0, 0.0, 2.65), plaster))
    P.append(box("win_sill_board", (0.34, 1.30, 0.06), (2.94, 0.0, 0.78), wood))
    P.append(box("win_frame_v1", (0.09, 0.08, 1.55), (2.97, -0.52, 1.525), wood))
    P.append(box("win_frame_v2", (0.09, 0.08, 1.55), (2.97, 0.52, 1.525), wood))
    P.append(box("win_frame_h1", (0.09, 1.12, 0.08), (2.97, 0.0, 2.28), wood))
    P.append(box("win_frame_h2", (0.09, 1.12, 0.08), (2.97, 0.0, 0.79), wood))
    P.append(box("win_mullion", (0.07, 0.06, 1.50), (2.97, 0.0, 1.525), wood))
    # the latch, forced - bent and hanging
    P.append(box("latch_plate", (0.03, 0.14, 0.05), (2.86, 0.36, 1.30), metal))
    P.append(box("latch_bent", (0.025, 0.20, 0.028), (2.845, 0.46, 1.24), metal,
                 rot=(math.radians(22), 0, math.radians(14))))
    # the pane, cracked: two shards displaced out of plane
    P.append(box("pane_a", (0.012, 0.50, 1.40), (2.99, -0.26, 1.525), mat(
        "ir_glass", (0.28, 0.36, 0.42, 1.0), 0.08)))
    P.append(box("pane_b", (0.012, 0.48, 1.40), (2.99, 0.28, 1.525), bpy.data.materials["ir_glass"]))

    # --- the room stripped -------------------------------------------------
    P.append(box("bed_frame", (1.35, 2.05, 0.30), (-1.85, 1.35, 0.15), wood))
    P.append(box("bed_slat_a", (1.25, 0.10, 0.06), (-1.85, 0.55, 0.33), wood))
    P.append(box("bed_slat_b", (1.25, 0.10, 0.06), (-1.85, 1.35, 0.33), wood))
    P.append(box("bed_slat_c", (1.25, 0.10, 0.06), (-1.85, 2.15, 0.33), wood))
    # mattress dragged half off, no linen - "the room stripped"
    P.append(box("mattress", (1.20, 1.55, 0.14), (-1.72, 1.15, 0.40), fabric,
                 rot=(0, 0, math.radians(6))))

    P.append(box("dresser", (1.30, 0.52, 0.98), (0.45, 2.70, 0.49), wood))
    P.append(box("dresser_top", (1.38, 0.58, 0.05), (0.45, 2.70, 1.00), wood))
    # drawers pulled out, one on the floor
    P.append(box("drawer_a", (1.18, 0.44, 0.20), (0.45, 2.34, 0.78), wood))
    P.append(box("drawer_b", (1.18, 0.40, 0.18), (0.45, 2.40, 0.44), wood))
    P.append(box("drawer_c", (1.18, 0.42, 0.19), (0.20, 1.70, 0.095), wood,
                 rot=(0, 0, math.radians(-24))))
    for i, b in enumerate(["knob_a", "knob_b", "knob_c"]):
        P.append(cyl(b, 0.032, 0.05, (0.45, 2.57 - i * 0.34, 0.78 - i * 0.34), metal,
                     rot=(math.radians(90), 0, 0)))

    # a table shoved against the south wall, chair down
    P.append(box("table_top", (1.10, 0.70, 0.05), (1.55, -2.55, 0.72), wood))
    for i, (dx, dy) in enumerate([(-0.48, -0.28), (0.48, -0.28), (-0.48, 0.28), (0.48, 0.28)]):
        P.append(box(f"table_leg_{i}", (0.06, 0.06, 0.70), (1.55 + dx, -2.55 + dy, 0.35), wood))
    P.append(box("chair_seat", (0.42, 0.42, 0.05), (0.55, -1.85, 0.22), wood,
                 rot=(math.radians(88), 0, math.radians(-18))))
    P.append(box("chair_back", (0.42, 0.05, 0.44), (0.30, -1.72, 0.24), wood,
                 rot=(math.radians(12), 0, math.radians(-18))))

    # the phone, still charging - Marcus's call comes to this
    P.append(box("phone_body", (0.078, 0.155, 0.010), (0.62, 2.62, 1.042), metal))
    P.append(box("phone_screen", (0.070, 0.142, 0.003), (0.62, 2.62, 1.049),
                 mat("ir_screen", (0.02, 0.03, 0.04, 1.0), 0.12, 0.0,
                     emit=(0.30, 0.55, 0.75), emit_strength=2.4)))
    P.append(box("charger_cable", (0.014, 1.05, 0.010), (0.62, 3.55, 1.035), fabric))
    P.append(box("cable_coil", (0.16, 0.16, 0.03), (0.44, 2.86, 1.045), fabric))

    # clothing strewn - and the drawer contents emptied out
    for i, (x, y, r, w, d) in enumerate([
        (-1.05, -1.15, 14, 0.44, 0.32), (0.35, -1.65, -26, 0.38, 0.30),
        (1.15, -0.55, 8, 0.50, 0.34), (-0.35, -0.35, 41, 0.36, 0.26),
        (-1.95, -0.05, -12, 0.30, 0.22),
    ]):
        P.append(box(f"cloth_{i}", (w, d, 0.032), (x, y, 0.026), fabric,
                     rot=(0, 0, math.radians(r))))
    # the delivery receipt: the mission's lead object, on the floor by the door
    P.append(box("receipt", (0.148, 0.208, 0.003), (-1.62, -0.62, 0.012),
                 mat("ir_paper", (0.80, 0.78, 0.70), 0.85), rot=(0, 0, math.radians(17))))

    # --- lighting fixtures the scene will drive ---------------------------
    P.append(cyl("bulb_fitting", 0.09, 0.10, (0.0, 0.0, 2.96), metal))
    P.append(cyl("bulb", 0.055, 0.13, (0.0, 0.0, 2.87),
                 mat("ir_bulb", (0.95, 0.88, 0.72), 0.20, 0.0, emit=(1.0, 0.86, 0.62), emit_strength=9.0)))
    P.append(box("conduit", (0.035, 0.035, 2.9), (-2.88, 2.7, 1.45), metal))
    P.append(box("socket_box", (0.10, 0.07, 0.14), (2.86, -2.2, 0.34), metal))

    ob = join(P, "M01_Room_Intro")
    return ob


def build_yard():
    """The alley outside the window: dirt, wall, gate, footprints - the shot Marcus looks out at."""
    reset()
    dirt = mat("ir_dirt", (0.185, 0.160, 0.130), 1.0)
    brick = mat("ir_brick", (0.26, 0.155, 0.105), 0.90)
    metal = mat("ir_metal", (0.42, 0.43, 0.445), 0.42, 0.82)
    concrete = mat("ir_concrete", (0.22, 0.215, 0.205), 0.94)

    P = []
    P.append(box("yard_ground", (14.0, 14.0, 0.20), (0, 0, -0.10), dirt))
    # opposite wall of the alley, 4 m out from the window
    P.append(box("alley_wall", (14.0, 0.30, 5.0), (0, 4.4, 2.5), brick))
    P.append(box("alley_wall2", (0.30, 14.0, 5.0), (6.5, 0, 2.5), brick))
    # the gate
    P.append(box("gate_post_a", (0.16, 0.16, 2.4), (-2.4, 3.9, 1.2), metal))
    P.append(box("gate_post_b", (0.16, 0.16, 2.4), (2.4, 3.9, 1.2), metal))
    for i in range(9):
        P.append(box(f"gate_bar_{i}", (0.05, 0.05, 2.2), (-2.1 + i * 0.525, 3.9, 1.15), metal))
    P.append(box("gate_rail_top", (4.9, 0.06, 0.08), (0, 3.9, 2.18), metal))
    P.append(box("gate_rail_bot", (4.9, 0.06, 0.08), (0, 3.9, 0.28), metal))
    # drain, puddle, kerb
    P.append(box("kerb", (14.0, 0.24, 0.16), (0, 2.1, 0.08), concrete))
    P.append(cyl("drain", 0.28, 0.05, (1.9, 2.9, 0.02), metal, verts=12))
    P.append(box("puddle", (1.8, 1.1, 0.01), (-2.2, 2.6, 0.005),
                 mat("ir_water", (0.09, 0.10, 0.11), 0.05, 0.2), rot=(0, 0, math.radians(9))))
    # footprints leading from the gate to under the window
    for i, (x, y, r) in enumerate([
        (0.55, 2.95, 8), (0.20, 2.55, -6), (-0.15, 2.15, 10),
        (-0.45, 1.75, -4), (-0.70, 1.40, 12),
    ]):
        P.append(box(f"print_{i}", (0.11, 0.27, 0.006), (x, y, 0.004), concrete,
                     rot=(0, 0, math.radians(r))))
    # scattered debris so the yard is not an empty plane
    for i, (x, y, s, r) in enumerate([(2.9, 1.4, 0.22, 22), (-3.4, 0.6, 0.16, -14),
                                     (1.2, 3.2, 0.14, 40), (-1.9, 1.1, 0.18, 8)]):
        P.append(box(f"debris_{i}", (s, s * 0.7, 0.03), (x, y, 0.02), concrete,
                     rot=(0, 0, math.radians(r))))
    # a bin and a stacked crate against the far wall
    P.append(cyl("bin", 0.30, 0.88, (3.6, 3.5, 0.44), metal, verts=14))
    P.append(box("crate_a", (0.62, 0.62, 0.42), (-3.9, 3.4, 0.21), concrete))
    P.append(box("crate_b", (0.55, 0.55, 0.38), (-3.8, 3.35, 0.61), concrete,
                 rot=(0, 0, math.radians(18))))

    ob = join(P, "M01_Yard_Intro")
    return ob


def export(ob, path, bake_dir, stem, size=2048):
    n = tile_and_assign(ob, ARCH_RECIPES, bake_dir, stem, size=512,
                        recipe_names=MAT_KIND, cube_size=0.62)
    print("INTRO tiles=%d" % n)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_image_format="AUTO")
    ob.data.calc_loop_triangles()
    print("INTRO %-16s verts=%5d tris=%5d bytes=%8d -> %s"
          % (stem, len(ob.data.vertices), len(ob.data.loop_triangles),
             os.path.getsize(path) if os.path.exists(path) else 0, path))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--bake-dir", default="/tmp/intro_bakes")
    args = ap.parse_args()

    room = build_room()
    export(room, os.path.join(args.out, "m01_room_intro.glb"), args.bake_dir, "room")

    yard = build_yard()
    export(yard, os.path.join(args.out, "m01_yard_intro.glb"), args.bake_dir, "yard")
    print("INTRO RESULT OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
