"""Ashfield — district 01 of Cinder City.

Ashfield is the bottom of the city: five-storey walk-up tenements packed tight either side of a
narrow commercial street, laundry across the gaps, sodium lamps that only half work. It is where
Marcus starts and where Knuckles Dunne runs the local protection racket out of a boxing gym.

Design intent, in the terms the brief demands — this district must not look like any other:

  architecture   attached brick tenements, 4-6 storeys, no setback, ground-floor retail, external
                 fire escapes on the street elevation, low-pitched tar roofs with water tanks
  street life    fire escapes, rubbish, parked wrecks, hand-painted signage, awnings
  economy        cheque casher, laundromat, pawn shop, corner grocery, gym, repair shop
  soundscape     dripping, distant traffic, raised voices, no music of its own
  lighting       sodium orange pools, deep shadow between them, practically no sky glow
  security       almost none — one CCTV dome on the cheque casher, nothing else
  transport      on foot and by bike; delivery vans double-parked
  behaviour      people sit on stoops, watch, and mind each other's business

Built with Cycles in mind: emissive bulbs on real point lights, wet asphalt, grimy brick.
"""

import math
import random

import bpy
import bmesh
from mathutils import Euler

from cinder_kit import (
    clear_scene, new_collection, box, cylinder, plane, join, brick_material,
    solid_material, wet_ground_material, glass_material, facade_with_openings,
    fire_escape, shopfront, street_lamp, ac_unit, hydrant, bollard, dumpster,
    trash_bag, utility_pole_and_wires, curb_and_sidewalk, puddle, apply_modifiers,
)


STREET_WIDTH = 9.0          # kerb to kerb; narrow enough that the tenements feel like they lean in
SIDEWALK_WIDTH = 3.1
BLOCK_LENGTH = 88.0
BUILDING_LINE_X = STREET_WIDTH * 0.5 + SIDEWALK_WIDTH   # 7.6 m from centre line


def build(palette_seed=1):
    clear_scene()
    rng = random.Random(palette_seed)

    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"

    # ------------------------------------------------------------------ collections
    c_arch = new_collection("ASH_Architecture")
    c_detail = new_collection("ASH_Details")
    c_street = new_collection("ASH_Street")
    c_props = new_collection("ASH_Props")
    c_lights = new_collection("ASH_Lighting")
    c_atmo = new_collection("ASH_Atmosphere")

    # ------------------------------------------------------------------ materials
    M = {}
    M["brick_a"] = brick_material("ASH_Brick_Red", (0.28, 0.26, 0.24),
                                  (0.30, 0.115, 0.085), (0.235, 0.095, 0.075),
                                  scale=0.55, dirt=0.42)
    M["brick_b"] = brick_material("ASH_Brick_Brown", (0.30, 0.28, 0.26),
                                  (0.255, 0.155, 0.105), (0.205, 0.125, 0.092),
                                  scale=0.60, dirt=0.40)
    M["brick_c"] = brick_material("ASH_Brick_Soot", (0.24, 0.23, 0.22),
                                  (0.175, 0.145, 0.125), (0.135, 0.115, 0.10),
                                  scale=0.50, dirt=0.55)
    M["stone"] = solid_material("ASH_Stone_Sill", (0.40, 0.385, 0.355), roughness=0.85)
    M["render_peel"] = solid_material("ASH_Render_Peeling", (0.36, 0.345, 0.32), roughness=0.92)
    M["roof"] = solid_material("ASH_Roof_Tar", (0.055, 0.055, 0.058), roughness=0.55)
    M["steel"] = solid_material("ASH_Steel_Painted", (0.085, 0.082, 0.08), roughness=0.52,
                                metallic=0.65)
    M["iron"] = solid_material("ASH_Cast_Iron", (0.10, 0.10, 0.10), roughness=0.42, metallic=0.85)
    M["frame"] = solid_material("ASH_Window_Frame", (0.32, 0.30, 0.27), roughness=0.62)
    M["frame_dark"] = solid_material("ASH_Window_Frame_Dark", (0.05, 0.05, 0.052), roughness=0.5)
    M["glass_lit"] = glass_material("ASH_Glass_Lit", lit=True,
                                    lit_color=(1.0, 0.70, 0.36), lit_strength=4.5)
    M["glass_lit_cool"] = glass_material("ASH_Glass_Lit_Cool", lit=True,
                                         lit_color=(0.62, 0.78, 1.0), lit_strength=3.0)
    M["glass_dark"] = glass_material("ASH_Glass_Dark", tint=(0.022, 0.028, 0.036))
    M["blind"] = solid_material("ASH_Blind", (0.30, 0.27, 0.22), roughness=0.90)
    M["asphalt"] = wet_ground_material("ASH_Asphalt_Wet", puddle_bias=0.44)
    M["sidewalk"] = solid_material("ASH_Sidewalk", (0.165, 0.16, 0.15), roughness=0.80)
    M["curb"] = solid_material("ASH_Kerb", (0.30, 0.29, 0.275), roughness=0.78)
    M["puddle"] = solid_material("ASH_Puddle", (0.018, 0.020, 0.024), roughness=0.02,
                                 metallic=0.0, specular=1.0)
    M["sign_red"] = solid_material("ASH_Sign_Red", (0.38, 0.045, 0.038), roughness=0.55,
                                   emission=(0.55, 0.05, 0.04), emission_strength=1.6)
    M["sign_amber"] = solid_material("ASH_Sign_Amber", (0.62, 0.36, 0.06), roughness=0.5,
                                     emission=(1.0, 0.58, 0.14), emission_strength=2.4)
    M["sign_green"] = solid_material("ASH_Sign_Green", (0.05, 0.22, 0.10), roughness=0.55,
                                     emission=(0.10, 0.70, 0.28), emission_strength=2.0)
    M["sign_blue"] = solid_material("ASH_Sign_Blue", (0.05, 0.10, 0.28), roughness=0.55,
                                    emission=(0.10, 0.30, 1.0), emission_strength=1.8)
    M["shutter"] = solid_material("ASH_Shutter", (0.115, 0.115, 0.115), roughness=0.62,
                                  metallic=0.55)
    M["trash"] = solid_material("ASH_Trash_Bag", (0.028, 0.030, 0.032), roughness=0.32)
    M["dumpster"] = solid_material("ASH_Dumpster", (0.045, 0.10, 0.055), roughness=0.66,
                                   metallic=0.35)
    M["pole_wood"] = solid_material("ASH_Pole_Wood", (0.115, 0.085, 0.062), roughness=0.88)
    M["wire"] = solid_material("ASH_Wire", (0.02, 0.02, 0.022), roughness=0.45, metallic=0.7)
    M["bulb"] = solid_material("ASH_Bulb_Sodium", (1.0, 0.62, 0.24), roughness=0.2,
                               emission=(1.0, 0.60, 0.22), emission_strength=26.0)
    M["lamp_head"] = solid_material("ASH_Lamp_Head", (0.045, 0.048, 0.05), roughness=0.4,
                                    metallic=0.8)
    M["water_tank"] = solid_material("ASH_Water_Tank", (0.075, 0.055, 0.045), roughness=0.75,
                                      metallic=0.4)
    M["laundry_white"] = solid_material("ASH_Laundry_White", (0.62, 0.61, 0.58), roughness=0.92)
    M["laundry_red"] = solid_material("ASH_Laundry_Red", (0.34, 0.06, 0.05), roughness=0.92)
    M["laundry_blue"] = solid_material("ASH_Laundry_Blue", (0.06, 0.09, 0.22), roughness=0.92)
    M["awning"] = solid_material("ASH_Awning", (0.14, 0.10, 0.07), roughness=0.88)

    # ================================================================== street ground
    ground = plane("ASH_Street_Plane", 260, 260, (0, 0, 0), mat=M["asphalt"], coll=c_street)
    ground.name = "ASH_Ground"

    # road markings: worn, and deliberately not a neat painted line
    markings = []
    for i in range(-6, 7):
        if rng.random() < 0.55:
            markings.append(box(f"m_line_{i}", (0.12, 1.6, 0.006),
                                (0, i * 7.0, 0.004), mat=M["stone"], coll=c_street, bevel=0.0))
    if markings:
        join(markings, "ASH_RoadMarkings")

    # kerbs + sidewalks both sides
    curb_and_sidewalk("ASH_Sidewalk_W", c_street, M["sidewalk"], M["curb"],
                      -(BUILDING_LINE_X - SIDEWALK_WIDTH * 0.5), -BLOCK_LENGTH * 0.5,
                      BLOCK_LENGTH * 0.5, width=SIDEWALK_WIDTH)
    curb_and_sidewalk("ASH_Sidewalk_E", c_street, M["sidewalk"], M["curb"],
                      (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.5), -BLOCK_LENGTH * 0.5,
                      BLOCK_LENGTH * 0.5, width=SIDEWALK_WIDTH)

    # puddles: pooled against the kerbs and in the road crown
    for i in range(22):
        side = rng.choice((-1, 1))
        px = side * rng.uniform(1.0, STREET_WIDTH * 0.5 - 0.3)
        py = rng.uniform(-BLOCK_LENGTH * 0.5, BLOCK_LENGTH * 0.5)
        puddle(f"ASH_puddle_{i}", c_street, M["puddle"], px, py,
               rng.uniform(0.5, 2.1), rng.uniform(0.4, 1.9), seed=i)

    # ================================================================== the tenement terrace
    # A run of attached buildings with differing heights and brick, because a uniform terrace looks
    # like a texture tiling error rather than a street.
    lit_mats = [M["glass_lit"], M["glass_lit"], M["glass_lit_cool"]]
    bricks = [M["brick_a"], M["brick_b"], M["brick_c"]]

    terrace_plan = []
    for side in (-1, 1):
        y = -BLOCK_LENGTH * 0.5
        idx = 0
        while y < BLOCK_LENGTH * 0.5 - 4:
            w = rng.uniform(9.0, 15.5)
            if y + w > BLOCK_LENGTH * 0.5:
                w = BLOCK_LENGTH * 0.5 - y
            floors = rng.choice([4, 4, 5, 5, 6])
            height = floors * 3.05 + 3.2
            terrace_plan.append((side, y + w * 0.5, w, height, floors, idx))
            y += w
            idx += 1

    all_escapes = []
    for (side, cy, w, height, floors, idx) in terrace_plan:
        x = side * (BUILDING_LINE_X + 5.0)   # building mass sits behind the facade plane
        brick = bricks[idx % 3]
        seed = idx * 17 + (1 if side > 0 else 0)
        rot = 0.0 if side < 0 else math.pi     # facade faces the street from either side

        # --- main mass: real volume, not a slab
        depth = 16.0
        mass = box(f"ASH_mass_{side}_{idx}", (w, depth, height),
                   (x + (0 if side < 0 else 0), cy, height * 0.5),
                   mat=brick, coll=c_arch, bevel=0.0)
        # place the mass so its street-facing face is at the building line
        street_face = side * BUILDING_LINE_X
        mass.location = (street_face + side * depth * 0.5, cy, height * 0.5)
        mass.rotation_euler = (0, 0, 0)

        # --- street elevation with genuine openings
        wall, windows = facade_with_openings(
            f"ASH_facade_{side}_{idx}", c_arch, brick,
            width=w, height=height, thickness=0.30,
            bay_width=2.55, floor_height=3.05, sill_h=0.95, win_h=1.55, win_w=1.05,
            ground_floor_h=3.2, seed=seed, lit_ratio=rng.uniform(0.32, 0.5),
            glass_lit_mat=rng.choice(lit_mats), glass_dark_mat=M["glass_dark"],
            frame_mat=M["frame"] if rng.random() < 0.5 else M["frame_dark"],
            sill_mat=M["stone"], inner_mat=M["blind"],
            origin=(street_face - side * 0.15, cy, 0.0),
        )
        # rotate the facade 180 degrees for the east side so it faces the street
        if side > 0:
            for o in (wall, windows):
                if o:
                    o.rotation_euler = (0, 0, math.pi)
                    # rotation about Z at origin would move it; re-centre explicitly
        c_detail.objects.link(wall) if wall and wall.name not in c_detail.objects else None
        if windows and windows.name not in c_detail.objects:
            c_detail.objects.link(windows)

        # --- parapet and roof
        join([
            box(f"ASH_parapet_{side}_{idx}", (w + 0.2, 0.4, 0.55),
                (street_face + side * 0.2, cy, height + 0.27), mat=brick, coll=c_arch, bevel=0.0),
            box(f"ASH_coping_{side}_{idx}", (w + 0.26, 0.46, 0.08),
                (street_face + side * 0.2, cy, height + 0.58), mat=M["stone"], coll=c_arch, bevel=0.0),
        ], f"ASH_parapet_{side}_{idx}")

        box(f"ASH_roof_{side}_{idx}", (w - 0.3, depth - 0.3, 0.12),
            (street_face + side * depth * 0.5, cy, height + 0.06),
            mat=M["roof"], coll=c_arch, bevel=0.0)

        # --- rooftop water tank on some buildings
        if rng.random() < 0.45:
            tx = street_face + side * rng.uniform(2.5, 5.0)
            ty = cy + rng.uniform(-w * 0.3, w * 0.3)
            legs = []
            for lx in (-0.55, 0.55):
                for ly in (-0.55, 0.55):
                    legs.append(box(f"ASH_tankleg_{side}_{idx}_{lx}_{ly}", (0.08, 0.08, 1.5),
                                    (tx + lx, ty + ly, height + 0.75), mat=M["steel"],
                                    coll=c_arch, bevel=0.0))
            legs.append(cylinder(f"ASH_tank_{side}_{idx}", 0.72, 1.5, (tx, ty, height + 2.2),
                                 mat=M["water_tank"], coll=c_arch, verts=18))
            join(legs, f"ASH_tankgrp_{side}_{idx}")

        # --- fire escape every second building, on the street elevation
        if idx % 2 == 0:
            all_escapes.append(
                fire_escape(f"ASH_esc_{side}_{idx}", c_detail, M["steel"],
                            x=street_face - side * 1.5, y=cy + rng.uniform(-1.5, 1.5),
                            z_base=3.35, floors=floors - 1, floor_height=3.05,
                            width=3.6, depth=1.25, seed=seed)
            )

        # --- ground floor businesses
        biz = [
            ("ASH_ChequeCasher", M["sign_green"], M["glass_lit"]),
            ("ASH_Laundromat", M["sign_blue"], M["glass_lit_cool"]),
            ("ASH_Pawnshop", M["sign_amber"], M["glass_lit"]),
            ("ASH_Grocery", M["sign_red"], M["glass_lit"]),
            ("ASH_Gym", M["sign_red"], M["glass_lit"]),
            ("ASH_RepairShop", M["sign_amber"], M["glass_dark"]),
            ("ASH_Bar", M["sign_green"], M["glass_lit"]),
        ]
        bname, smat, gmat = biz[(idx + (0 if side < 0 else 3)) % len(biz)]
        parts = shopfront(f"{bname}_{side}_{idx}", c_detail, M["frame_dark"], gmat, smat,
                          M["shutter"], x=street_face - side * 0.02, y=cy, z=0.14,
                          width=min(w - 1.2, 5.4), seed=seed + 5)
        if parts:
            join(parts, f"{bname}_{side}_{idx}")
        # awning over some of them
        if rng.random() < 0.4:
            box(f"ASH_awning_{side}_{idx}", (min(w - 1.0, 5.6), 1.5, 0.06),
                (street_face - side * 0.75, cy, 3.35), rot=(math.radians(6 if side < 0 else -6), 0, 0),
                mat=M["awning"], coll=c_detail, bevel=0.01)

        # --- AC units in some windows
        n_ac = rng.randint(0, 3)
        for a in range(n_ac):
            fz = 3.2 + rng.randint(1, max(1, floors - 1)) * 3.05 + 0.75
            ac_unit(f"ASH_ac_{side}_{idx}_{a}", c_detail, M["stone"], M["frame_dark"],
                    street_face - side * 0.45, cy + rng.uniform(-w * 0.35, w * 0.35), fz)

    # ================================================================== laundry lines
    # Strung across the alley gaps and along the facade, between the tenements.
    laundry_mats = [M["laundry_white"], M["laundry_red"], M["laundry_blue"]]
    for i in range(26):
        side = rng.choice((-1, 1))
        fx = side * BUILDING_LINE_X
        y0 = rng.uniform(-BLOCK_LENGTH * 0.45, BLOCK_LENGTH * 0.45)
        span = rng.uniform(5.0, 12.0)
        z = rng.uniform(6.0, 13.0)
        # the line itself
        pts = [(fx - side * 0.05, y0, z), (fx - side * 1.4, y0 + span * 0.5, z - 0.35),
               (fx - side * 0.05, y0 + span, z)]
        me = bpy.data.meshes.new(f"ASH_line_{i}")
        me.from_pydata(pts, [(0, 1), (1, 2)], [])
        me.materials.append(M["wire"])
        ob = bpy.data.objects.new(f"ASH_line_{i}", me)
        sk = ob.modifiers.new("skin", "SKIN")
        for sv in ob.data.skin_vertices[0].data:
            sv.radius = (0.008, 0.008)
        c_detail.objects.link(ob)
        # garments pegged along it
        for g in range(rng.randint(2, 6)):
            t = rng.uniform(0.12, 0.88)
            gx = fx - side * (1.4 * math.sin(math.pi * t))
            gy = y0 + span * t
            gz = z - 0.35 * math.sin(math.pi * t)
            gw = rng.uniform(0.35, 0.62)
            gh = rng.uniform(0.45, 0.95)
            box(f"ASH_laundry_{i}_{g}", (gw, 0.015, gh),
                (gx, gy, gz - gh * 0.5), rot=(0, 0, rng.uniform(-0.12, 0.12)),
                mat=rng.choice(laundry_mats), coll=c_detail, bevel=0.0)

    # ================================================================== street furniture
    lamp_objs = []
    for i in range(9):
        side = -1 if i % 2 == 0 else 1
        y = -BLOCK_LENGTH * 0.5 + (i + 0.5) * (BLOCK_LENGTH / 9.0)
        x = side * (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.62)
        lamp, light = street_lamp(f"ASH_lamp_{i}", c_props, M["iron"], M["lamp_head"],
                                  M["bulb"], x, y, height=6.4, arm=1.55 * (1 if side < 0 else -1))
        lamp_objs.append(lamp)
        # move the light to the correct side of the post
        light.location = (x - side * 0.0, y + (1.55 if side > 0 else -1.55), 6.56)
        # a working lamp burns brighter; some are failing
        if rng.random() < 0.22:
            light.data.energy = 55.0
            light.data.color = (1.0, 0.45, 0.18)

    for i in range(7):
        side = rng.choice((-1, 1))
        x = side * (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.35)
        y = rng.uniform(-BLOCK_LENGTH * 0.45, BLOCK_LENGTH * 0.45)
        hydrant(f"ASH_hydrant_{i}", c_props, M["sign_red"], x, y, 0.14)

    for i in range(16):
        side = rng.choice((-1, 1))
        x = side * (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.2)
        y = rng.uniform(-BLOCK_LENGTH * 0.45, BLOCK_LENGTH * 0.45)
        bollard(f"ASH_bollard_{i}", c_props, M["iron"], x, y, 0.14)

    for i in range(4):
        side = rng.choice((-1, 1))
        x = side * (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.75)
        y = rng.uniform(-BLOCK_LENGTH * 0.4, BLOCK_LENGTH * 0.4)
        dumpster(f"ASH_dumpster_{i}", c_props, M["dumpster"], M["steel"], x, y, 0.14,
                 rot_z=rng.uniform(0, math.pi))

    for i in range(40):
        side = rng.choice((-1, 1))
        x = side * (BUILDING_LINE_X - rng.uniform(0.4, SIDEWALK_WIDTH * 0.9))
        y = rng.uniform(-BLOCK_LENGTH * 0.48, BLOCK_LENGTH * 0.48)
        trash_bag(f"ASH_trash_{i}", c_props, M["trash"], x, y, 0.14,
                  scale=rng.uniform(0.55, 1.05), seed=i)

    # ================================================================== overhead wires
    pole_ys = [-BLOCK_LENGTH * 0.42, -BLOCK_LENGTH * 0.14, BLOCK_LENGTH * 0.14, BLOCK_LENGTH * 0.42]
    for i, py in enumerate(pole_ys):
        side = -1
        px = side * (BUILDING_LINE_X - SIDEWALK_WIDTH * 0.3)
        ends = []
        if i + 1 < len(pole_ys):
            ends.append((px, pole_ys[i + 1], 11.4))
        if i > 0:
            ends.append((px, pole_ys[i - 1], 11.4))
        # a cross-street drop to the opposite building line
        ends.append((BUILDING_LINE_X - 0.4, py + rng.uniform(-2, 2), 9.2))
        utility_pole_and_wires(f"ASH_pole_{i}", c_props, M["pole_wood"], M["wire"],
                               px, py, 11.9, ends)

    # ================================================================== lighting rig
    # Night, sodium. A very low ambient fill stands in for the sky bounce off overcast, and a cool
    # rim from the far end of the street separates the roofline from the sky.
    world = bpy.data.worlds.new("ASH_World")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.014, 0.017, 0.026, 1.0)
    bg.inputs["Strength"].default_value = 1.0

    key_data = bpy.data.lights.new("ASH_KeyMoon", type="AREA")
    key_data.energy = 90.0
    key_data.size = 30.0
    key_data.color = (0.55, 0.66, 1.0)
    key = bpy.data.objects.new("ASH_KeyMoon", key_data)
    key.location = (-14, -6, 34)
    key.rotation_euler = (math.radians(22), math.radians(-16), math.radians(28))
    c_lights.objects.link(key)

    return {
        "collections": {"arch": c_arch, "detail": c_detail, "street": c_street,
                        "props": c_props, "lights": c_lights, "atmo": c_atmo},
        "materials": M,
        "street_width": STREET_WIDTH,
        "block_length": BLOCK_LENGTH,
        "terrace": terrace_plan,
        "escapes": [e for e in all_escapes if e],
    }


def add_camera_hero(name="ASH_Cam_Hero", loc=(1.2, -26.0, 2.15), look_at=(0.0, -6.0, 4.2),
                    lens=30.0):
    """Eye-level camera down the middle of the street: the angle a person walking home would see."""
    from mathutils import Vector
    cam_data = bpy.data.cameras.new(name)
    cam_data.lens = lens
    cam_data.sensor_width = 36.0
    cam_data.dof.use_dof = True
    cam_data.dof.aperture_fstop = 4.0
    cam = bpy.data.objects.new(name, cam_data)
    cam.location = loc
    direction = Vector(look_at) - Vector(loc)
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam
