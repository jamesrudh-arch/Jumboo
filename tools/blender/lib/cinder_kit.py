"""Geometry and material kit for Cinder City district construction.

Everything here builds real, editable geometry: openings are actual holes formed by assembling
piers and spandrels, not textures painted on a slab. That costs more polygons and more code than a
box with an image on it, and it is the difference between a building and a picture of one.

Units are metres. +Z is up. Facades face -Y unless a rotation is given.
"""

import math
import random

import bpy
import bmesh
from mathutils import Vector, Euler


# ---------------------------------------------------------------------------
# scene lifecycle
# ---------------------------------------------------------------------------

def clear_scene():
    """Wipe the file to genuinely empty. `read_factory_settings(use_empty=True)` alone leaves
    orphaned data behind, which quietly bloats every render and every saved .blend."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images,
                 bpy.data.node_groups, bpy.data.curves, bpy.data.lights):
        for item in list(coll):
            try:
                coll.remove(item)
            except (RuntimeError, ReferenceError):
                pass


def new_collection(name):
    coll = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(coll)
    return coll


def link(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------

def _principled(mat):
    return mat.node_tree.nodes["Principled BSDF"]


def solid_material(name, color, roughness=0.6, metallic=0.0, emission=None,
                   emission_strength=0.0, specular=0.5):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    b = _principled(mat)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = roughness
    b.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = specular
    if emission is not None:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = emission_strength
    mat.diffuse_color = (*color, 1.0)
    return mat


def brick_material(name, mortar_color, brick_a, brick_b, scale=0.55,
                   rough=0.92, dirt=0.35):
    """Brick with per-brick colour variation and grime pooling toward the bottom.

    Real tenement brick is never one flat colour: individual bricks fire differently, and decades
    of rain leave a grimy wash. Both are reproduced here procedurally so the result survives being
    looked at closely.
    """
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    b = _principled(mat)

    tex = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    brick = nodes.new("ShaderNodeTexBrick")
    brick.offset = 0.5
    brick.squash = 1.0
    brick.inputs["Scale"].default_value = 1.0
    brick.inputs["Mortar Size"].default_value = 0.018
    brick.inputs["Mortar Smooth"].default_value = 0.25
    brick.inputs["Brick Width"].default_value = 0.24
    brick.inputs["Row Height"].default_value = 0.075
    brick.inputs["Color1"].default_value = (*brick_a, 1.0)
    brick.inputs["Color2"].default_value = (*brick_b, 1.0)
    brick.inputs["Mortar"].default_value = (*mortar_color, 1.0)
    links.new(mapping.outputs["Vector"], brick.inputs["Vector"])

    # Vertical grime gradient: darker near the ground where splash-back and damp collect.
    grad = nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "LINEAR"
    grad_map = nodes.new("ShaderNodeMapping")
    grad_map.inputs["Rotation"].default_value = (0.0, 0.0, 0.0)
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(tex.outputs["Object"], sep.inputs["Vector"])
    ramp_h = nodes.new("ShaderNodeMapRange")
    ramp_h.inputs["From Min"].default_value = 0.0
    ramp_h.inputs["From Max"].default_value = 14.0
    ramp_h.inputs["To Min"].default_value = 1.0
    ramp_h.inputs["To Max"].default_value = 0.45
    links.new(sep.outputs["Z"], ramp_h.inputs["Value"])

    grime_noise = nodes.new("ShaderNodeTexNoise")
    grime_noise.inputs["Scale"].default_value = 3.5
    grime_noise.inputs["Detail"].default_value = 6.0
    links.new(mapping.outputs["Vector"], grime_noise.inputs["Vector"])

    mix_grime = nodes.new("ShaderNodeMix")
    mix_grime.data_type = "RGBA"
    mix_grime.blend_type = "MULTIPLY"
    mix_grime.inputs["Factor"].default_value = dirt
    links.new(brick.outputs["Color"], mix_grime.inputs[6])
    links.new(grime_noise.outputs["Fac"], mix_grime.inputs[7])

    mix_grad = nodes.new("ShaderNodeMix")
    mix_grad.data_type = "RGBA"
    mix_grad.blend_type = "MULTIPLY"
    mix_grad.inputs["Factor"].default_value = 0.55
    links.new(mix_grime.outputs[2], mix_grad.inputs[6])
    links.new(ramp_h.outputs["Result"], mix_grad.inputs[7])
    links.new(mix_grad.outputs[2], b.inputs["Base Color"])

    # Roughness breakup so highlights are not uniform across the wall.
    rough_noise = nodes.new("ShaderNodeTexNoise")
    rough_noise.inputs["Scale"].default_value = 12.0
    rough_map = nodes.new("ShaderNodeMapRange")
    rough_map.inputs["To Min"].default_value = rough - 0.12
    rough_map.inputs["To Max"].default_value = min(1.0, rough + 0.06)
    links.new(mapping.outputs["Vector"], rough_noise.inputs["Vector"])
    links.new(rough_noise.outputs["Fac"], rough_map.inputs["Value"])
    links.new(rough_map.outputs["Result"], b.inputs["Roughness"])

    # Brick relief: raise the bricks relative to mortar.
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.01
    links.new(brick.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], b.inputs["Normal"])

    mat.diffuse_color = (*brick_a, 1.0)
    return mat


def wet_ground_material(name, base_color=(0.055, 0.058, 0.065), puddle_bias=0.42):
    """Asphalt that reads as wet: roughness is driven by a large-scale mask, so patches of standing
    water become near-mirror while dry aggregate stays matte. Wet asphalt is one of the strongest
    cues that a night street is real, because the lamps smear instead of sitting on the surface."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes, links = nt.nodes, nt.links
    b = _principled(mat)

    tex = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.35, 0.35, 0.35)
    links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    wet = nodes.new("ShaderNodeTexNoise")
    wet.inputs["Scale"].default_value = 1.1
    wet.inputs["Detail"].default_value = 8.0
    wet.inputs["Roughness"].default_value = 0.62
    links.new(mapping.outputs["Vector"], wet.inputs["Vector"])

    wet_ramp = nodes.new("ShaderNodeMapRange")
    wet_ramp.inputs["From Min"].default_value = puddle_bias
    wet_ramp.inputs["From Max"].default_value = 0.68
    wet_ramp.inputs["To Min"].default_value = 0.0
    wet_ramp.inputs["To Max"].default_value = 1.0
    links.new(wet.outputs["Fac"], wet_ramp.inputs["Value"])

    rough = nodes.new("ShaderNodeMapRange")
    rough.inputs["To Min"].default_value = 0.62   # dry asphalt
    rough.inputs["To Max"].default_value = 0.035  # standing water
    links.new(wet_ramp.outputs["Result"], rough.inputs["Value"])
    links.new(rough.outputs["Result"], b.inputs["Roughness"])

    # Aggregate speckle so the dry areas are not a flat field.
    agg = nodes.new("ShaderNodeTexNoise")
    agg.inputs["Scale"].default_value = 90.0
    agg.inputs["Detail"].default_value = 2.0
    links.new(mapping.outputs["Vector"], agg.inputs["Vector"])

    agg_mix = nodes.new("ShaderNodeMix")
    agg_mix.data_type = "RGBA"
    agg_mix.blend_type = "OVERLAY"
    agg_mix.inputs["Factor"].default_value = 0.18
    agg_mix.inputs[6].default_value = (*base_color, 1.0)
    links.new(agg.outputs["Fac"], agg_mix.inputs[7])
    links.new(agg_mix.outputs[2], b.inputs["Base Color"])

    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.22
    bump.inputs["Distance"].default_value = 0.004
    links.new(agg.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], b.inputs["Normal"])

    mat.diffuse_color = (*base_color, 1.0)
    return mat


def glass_material(name, tint=(0.05, 0.07, 0.09), lit=False, lit_color=(1.0, 0.72, 0.38),
                   lit_strength=6.0):
    """Window glass. Lit panes emit; unlit panes are dark and reflective, which is what actually
    makes a street read as night-time rather than merely dark."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    b = _principled(mat)
    b.inputs["Base Color"].default_value = (*tint, 1.0)
    b.inputs["Roughness"].default_value = 0.08 if not lit else 0.22
    b.inputs["Metallic"].default_value = 0.0
    if "Transmission Weight" in b.inputs:
        b.inputs["Transmission Weight"].default_value = 0.0
    if lit:
        b.inputs["Emission Color"].default_value = (*lit_color, 1.0)
        b.inputs["Emission Strength"].default_value = lit_strength
    mat.diffuse_color = (*tint, 1.0)
    return mat


# ---------------------------------------------------------------------------
# primitives
# ---------------------------------------------------------------------------

def box(name, size, loc, rot=(0.0, 0.0, 0.0), mat=None, bevel=0.012, coll=None,
        segments=2):
    """A box with a small bevel. Bevels matter more than they seem: a perfectly sharp edge catches
    no highlight, and every real corner is slightly broken."""
    sx, sy, sz = size
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.rotation_euler = Euler(rot, "XYZ")
    if mat:
        me.materials.append(mat)
    if coll:
        coll.objects.link(obj)
    else:
        bpy.context.scene.collection.objects.link(obj)
    if bevel > 0:
        m = obj.modifiers.new("bevel", "BEVEL")
        m.width = bevel
        m.segments = segments
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(40)
    return obj


def cylinder(name, radius, depth, loc, rot=(0.0, 0.0, 0.0), mat=None, verts=24,
             coll=None, cap=True):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=verts,
                          radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.rotation_euler = Euler(rot, "XYZ")
    if mat:
        me.materials.append(mat)
    if coll:
        coll.objects.link(obj)
    else:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def plane(name, sx, sy, loc, rot=(0.0, 0.0, 0.0), mat=None, coll=None):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=1.0)
    for v in bm.verts:
        v.co.x *= sx
        v.co.y *= sy
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.rotation_euler = Euler(rot, "XYZ")
    if mat:
        me.materials.append(mat)
    if coll:
        coll.objects.link(obj)
    else:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def apply_modifiers(obj):
    bpy.context.view_layer.objects.active = obj
    for m in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except RuntimeError:
            obj.modifiers.remove(m)


def join(objects, name):
    """Join into a single mesh. Batching by material keeps draw and BVH setup costs sane once a
    district has thousands of parts."""
    objects = [o for o in objects if o and o.name in bpy.data.objects]
    if not objects:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    return joined


# ---------------------------------------------------------------------------
# architectural elements
# ---------------------------------------------------------------------------

def facade_with_openings(name, coll, mat, width, height, thickness,
                         bay_width, floor_height, sill_h, win_h, win_w,
                         ground_floor_h=3.2, depth=0.0, seed=0, lit_ratio=0.45,
                         glass_lit_mat=None, glass_dark_mat=None, frame_mat=None,
                         sill_mat=None, inner_mat=None, origin=(0, 0, 0)):
    """Build a facade as a lattice of solid piers and spandrels, leaving genuine openings.

    This is the core of the approach. Rather than a flat wall with windows drawn on, each bay is a
    hole in real geometry, the window sits recessed behind it, and the reveal between the two is
    what catches light and casts the shadow that reads as depth. A textured slab cannot do that and
    is exactly the 'flat facade' the brief rules out.

    Returns (wall_object, list_of_window_detail_objects).
    """
    rng = random.Random(seed)
    ox, oy, oz = origin
    n_bays = max(1, int(width // bay_width))
    actual_bay = width / n_bays
    n_floors = max(1, int((height - ground_floor_h) // floor_height))

    parts = []
    details = []

    # --- ground floor: solid wall, shopfronts are added by the caller on top
    parts.append(box(f"{name}_ground", (width, thickness, ground_floor_h),
                     (ox, oy, oz + ground_floor_h * 0.5), mat=mat, coll=coll, bevel=0.0))

    for f in range(n_floors):
        z0 = oz + ground_floor_h + f * floor_height
        # spandrel below the window band of this floor
        parts.append(box(f"{name}_spandrel_{f}", (width, thickness, sill_h),
                         (ox, oy, z0 + sill_h * 0.5), mat=mat, coll=coll, bevel=0.0))
        # header above the window band
        header_h = floor_height - sill_h - win_h
        if header_h > 0.001:
            parts.append(box(f"{name}_header_{f}", (width, thickness, header_h),
                             (ox, oy, z0 + sill_h + win_h + header_h * 0.5),
                             mat=mat, coll=coll, bevel=0.0))

        win_z = z0 + sill_h + win_h * 0.5
        for b in range(n_bays):
            cx = ox - width * 0.5 + actual_bay * (b + 0.5)
            # piers either side of this bay's opening
            pier_w = (actual_bay - win_w) * 0.5
            if pier_w > 0.002:
                for side in (-1, 1):
                    px = cx + side * (win_w * 0.5 + pier_w * 0.5)
                    parts.append(box(f"{name}_pier_{f}_{b}_{side}",
                                     (pier_w, thickness, win_h),
                                     (px, oy, win_z), mat=mat, coll=coll, bevel=0.0))

            lit = rng.random() < lit_ratio
            glass = glass_lit_mat if lit else glass_dark_mat
            # glass set back into the reveal
            details.append(box(f"{name}_glass_{f}_{b}",
                               (win_w * 0.96, 0.02, win_h * 0.96),
                               (cx, oy + thickness * 0.5 - 0.16, win_z),
                               mat=glass, coll=coll, bevel=0.0))
            # frame: a thin border proud of the glass
            fw = 0.055
            for side in (-1, 1):
                details.append(box(f"{name}_frameV_{f}_{b}_{side}",
                                   (fw, 0.05, win_h * 0.96),
                                   (cx + side * (win_w * 0.48), oy + thickness * 0.5 - 0.13, win_z),
                                   mat=frame_mat, coll=coll, bevel=0.004))
                details.append(box(f"{name}_frameH_{f}_{b}_{side}",
                                   (win_w * 0.96, 0.05, fw),
                                   (cx, oy + thickness * 0.5 - 0.13,
                                    win_z + side * (win_h * 0.48)),
                                   mat=frame_mat, coll=coll, bevel=0.004))
            # centre mullion and transom: sash windows, not blank panes
            details.append(box(f"{name}_mullion_{f}_{b}", (0.035, 0.045, win_h * 0.96),
                               (cx, oy + thickness * 0.5 - 0.135, win_z),
                               mat=frame_mat, coll=coll, bevel=0.0))
            details.append(box(f"{name}_transom_{f}_{b}", (win_w * 0.96, 0.045, 0.035),
                               (cx, oy + thickness * 0.5 - 0.135, win_z + win_h * 0.18),
                               mat=frame_mat, coll=coll, bevel=0.0))
            # stone sill, projecting, with a drip shadow under it
            details.append(box(f"{name}_sill_{f}_{b}", (win_w + 0.14, thickness * 0.42, 0.06),
                               (cx, oy + thickness * 0.5 - 0.06, z0 + sill_h - 0.03),
                               mat=sill_mat, coll=coll, bevel=0.008))
            # head lintel
            details.append(box(f"{name}_lintel_{f}_{b}", (win_w + 0.12, thickness * 0.30, 0.08),
                               (cx, oy + thickness * 0.5 - 0.10, z0 + sill_h + win_h + 0.04),
                               mat=sill_mat, coll=coll, bevel=0.006))

            # a few windows have blinds pulled part way down, breaking the grid's regularity
            if rng.random() < 0.28:
                drop = rng.uniform(0.25, 0.8)
                details.append(box(f"{name}_blind_{f}_{b}",
                                   (win_w * 0.94, 0.012, win_h * 0.9 * drop),
                                   (cx, oy + thickness * 0.5 - 0.155,
                                    z0 + sill_h + win_h * 0.95 - win_h * 0.45 * drop),
                                   mat=inner_mat, coll=coll, bevel=0.0))

    wall = join(parts, f"{name}_wall")
    detail = join(details, f"{name}_windows")
    return wall, detail


def fire_escape(name, coll, mat, x, y, z_base, floors, floor_height,
                width=4.0, depth=1.15, rail_h=1.0, seed=0):
    """A zig-zag tenement fire escape: landings, railings, stair flights and drop ladders.

    Ashfield runs on these. They are the district's most recognisable silhouette, and they are also
    genuinely functional geometry in-game — the vertical traversal route between street level and
    the rooftops.
    """
    parts = []
    rng = random.Random(seed)

    def railing(cx, cy, z, w, d, side_guard=True):
        posts = []
        # top rail and mid rail, as thin bars
        for h in (rail_h, rail_h * 0.55):
            posts.append(box(f"re_top_{h}", (w, 0.035, 0.035), (cx, cy - d * 0.5, z + h),
                             mat=mat, coll=coll, bevel=0.0))
            posts.append(box(f"re_top2_{h}", (0.035, d, 0.035), (cx - w * 0.5, cy, z + h),
                             mat=mat, coll=coll, bevel=0.0))
            posts.append(box(f"re_top3_{h}", (0.035, d, 0.035), (cx + w * 0.5, cy, z + h),
                             mat=mat, coll=coll, bevel=0.0))
        # balusters
        n = max(3, int(w / 0.28))
        for i in range(n + 1):
            bx = cx - w * 0.5 + w * i / n
            posts.append(box(f"re_bal_{i}", (0.022, 0.022, rail_h), (bx, cy - d * 0.5, z + rail_h * 0.5),
                             mat=mat, coll=coll, bevel=0.0))
        return posts

    for f in range(floors):
        z = z_base + f * floor_height
        cy = y - depth * 0.5
        # landing deck: a real walkable grate, built from slats so it reads as open steel
        n_slats = max(4, int(depth / 0.09))
        for i in range(n_slats):
            sy = cy + depth * 0.5 - depth * (i + 0.5) / n_slats
            parts.append(box(f"re_slat_{f}_{i}", (width, 0.045, 0.03), (x, sy, z - 0.02),
                             mat=mat, coll=coll, bevel=0.0))
        # outer edge beam and the two side beams
        parts.append(box(f"re_edge_{f}", (width, 0.06, 0.10), (x, cy - depth * 0.5, z - 0.06),
                         mat=mat, coll=coll, bevel=0.0))
        for sx in (-1, 1):
            parts.append(box(f"re_side_{f}_{sx}", (0.06, depth, 0.10),
                             (x + sx * width * 0.5, cy, z - 0.06), mat=mat, coll=coll, bevel=0.0))
        # guards on three sides
        parts += railing(x, cy, z, width, depth)
        # stair hangers
        for sx in (-1, 1):
            parts.append(box(f"re_hang_{f}_{sx}", (0.05, 0.05, floor_height * 0.95),
                             (x + sx * width * 0.46, cy - depth * 0.5 + 0.06,
                              z - floor_height * 0.475),
                             mat=mat, coll=coll, bevel=0.0))

        # stair flight down to the landing below, alternating direction each floor
        if f > 0:
            run = floor_height
            going = min(2.2, depth * 1.6)
            sx_dir = 1 if f % 2 else -1
            flight_x = x + sx_dir * width * 0.28
            steps = 9
            for s in range(steps):
                t = s / steps
                parts.append(box(f"re_step_{f}_{s}",
                                 (0.65, going / steps, 0.045),
                                 (flight_x, cy + depth * 0.5 - going * (t + 0.5 / steps),
                                  z - run * t - run / steps * 0.5),
                                 mat=mat, coll=coll, bevel=0.0))
            # stringers either side of the flight
            for sxn in (-1, 1):
                parts.append(box(f"re_stringer_{f}_{sxn}", (0.05, going, 0.05),
                                 (flight_x + sxn * 0.34, cy, z - run * 0.5),
                                 rot=(math.atan2(run, going), 0, 0), mat=mat, coll=coll, bevel=0.0))

    # drop ladder below the lowest landing
    ladder_x = x - width * 0.3
    for sx in (-1, 1):
        parts.append(box(f"re_ladder_rail_{sx}", (0.04, 0.04, 3.0),
                         (ladder_x + sx * 0.22, y - depth * 0.55, z_base - 1.5),
                         mat=mat, coll=coll, bevel=0.0))
    for i in range(9):
        parts.append(box(f"re_rung_{i}", (0.46, 0.035, 0.035),
                         (ladder_x, y - depth * 0.55, z_base - 2.7 + i * 0.33),
                         mat=mat, coll=coll, bevel=0.0))

    return join(parts, f"{name}_esc")


def shopfront(name, coll, frame_mat, glass_mat, sign_mat, shutter_mat,
              x, y, z, width, height=2.9, sign_text_bar=True, seed=0):
    """Ground-floor retail: a recessed glazed frontage, a fascia sign, a door, and a half-drawn
    security shutter. Businesses have to look like businesses that trade."""
    rng = random.Random(seed)
    parts = []
    d = 0.35
    # stall riser
    parts.append(box(f"{name}_riser", (width, 0.22, 0.55), (x, y + d * 0.5, z + 0.275),
                     mat=frame_mat, coll=coll, bevel=0.008))
    # glazing, recessed
    parts.append(box(f"{name}_glass", (width - 0.3, 0.03, height - 0.75),
                     (x, y + d * 0.2, z + 0.55 + (height - 0.75) * 0.5),
                     mat=glass_mat, coll=coll, bevel=0.0))
    # frames
    for sx in (-1, 1):
        parts.append(box(f"{name}_jamb_{sx}", (0.14, d, height), (x + sx * width * 0.5, y + d * 0.5,
                                                                 z + height * 0.5),
                         mat=frame_mat, coll=coll, bevel=0.006))
    for i in range(1, 4):
        parts.append(box(f"{name}_mullion_{i}", (0.07, 0.09, height - 0.55),
                         (x - width * 0.5 + width * i / 4.0, y + d * 0.42, z + 0.55 + (height - 0.55) * 0.5),
                         mat=frame_mat, coll=coll, bevel=0.004))
    # fascia sign band
    parts.append(box(f"{name}_fascia", (width + 0.12, 0.20, 0.62),
                     (x, y + 0.10, z + height + 0.31), mat=sign_mat, coll=coll, bevel=0.01))
    # half-lowered roller shutter: the shop is closed, and that is visible
    drop = rng.uniform(0.35, 0.62)
    n_slats = 14
    for i in range(int(n_slats * drop)):
        parts.append(box(f"{name}_shutter_{i}", (width - 0.24, 0.05, 0.055),
                         (x, y + 0.33, z + height - 0.06 - i * 0.075),
                         mat=shutter_mat, coll=coll, bevel=0.0))
    # door recess with a step
    parts.append(box(f"{name}_door", (0.92, 0.06, 2.15),
                     (x + width * 0.34, y + 0.24, z + 1.07), mat=frame_mat, coll=coll, bevel=0.008))
    parts.append(box(f"{name}_step", (1.1, 0.30, 0.12),
                     (x + width * 0.34, y + 0.55, z + 0.06), mat=frame_mat, coll=coll, bevel=0.01))
    return parts


def street_lamp(name, coll, pole_mat, head_mat, bulb_mat, x, y, height=6.4,
                arm=1.5, rot_z=0.0):
    """Sodium street lamp: tapered post, curved arm, cowled head, emissive bulb, plus genuine
    point light so it actually lights the street rather than pretending to."""
    parts = []
    parts.append(cylinder(f"{name}_base", 0.20, 0.5, (x, y, 0.25), mat=pole_mat, coll=coll, verts=16))
    parts.append(cylinder(f"{name}_post", 0.085, height, (x, y, height * 0.5 + 0.4),
                          mat=pole_mat, coll=coll, verts=14))
    # arm
    parts.append(box(f"{name}_arm", (0.085, arm, 0.085),
                     (x, y - arm * 0.5, height + 0.42), mat=pole_mat, coll=coll, bevel=0.01))
    parts.append(box(f"{name}_brace", (0.06, 0.9, 0.06),
                     (x, y - 0.42, height + 0.16), rot=(math.radians(38), 0, 0),
                     mat=pole_mat, coll=coll, bevel=0.0))
    # cowl head
    parts.append(box(f"{name}_head", (0.42, 0.72, 0.20),
                     (x, y - arm, height + 0.34), mat=head_mat, coll=coll, bevel=0.03))
    parts.append(box(f"{name}_bulb", (0.30, 0.56, 0.05),
                     (x, y - arm, height + 0.22), mat=bulb_mat, coll=coll, bevel=0.0))

    lamp_obj = join(parts, name)

    light_data = bpy.data.lights.new(f"{name}_light", type="POINT")
    light_data.energy = 240.0
    light_data.color = (1.0, 0.62, 0.26)
    light_data.shadow_soft_size = 0.35
    light_obj = bpy.data.objects.new(f"{name}_light", light_data)
    light_obj.location = (x, y - arm, height + 0.16)
    coll.objects.link(light_obj)
    return lamp_obj, light_obj


def ac_unit(name, coll, mat, grill_mat, x, y, z, rot_z=0.0):
    """Window air-conditioning unit, sagging slightly out of its frame."""
    parts = []
    parts.append(box(f"{name}_body", (0.78, 0.62, 0.52), (x, y, z), rot=(0, 0, rot_z),
                     mat=mat, coll=coll, bevel=0.02))
    for i in range(5):
        parts.append(box(f"{name}_grill_{i}", (0.66, 0.012, 0.03),
                         (x, y - 0.32, z - 0.16 + i * 0.08), rot=(0, 0, rot_z),
                         mat=grill_mat, coll=coll, bevel=0.0))
    return join(parts, name)


def hydrant(name, coll, mat, x, y, z=0.0):
    parts = []
    parts.append(cylinder(f"{name}_body", 0.11, 0.7, (x, y, z + 0.35), mat=mat, coll=coll, verts=16))
    parts.append(cylinder(f"{name}_cap", 0.13, 0.09, (x, y, z + 0.72), mat=mat, coll=coll, verts=16))
    parts.append(cylinder(f"{name}_bonnet", 0.075, 0.12, (x, y, z + 0.80), mat=mat, coll=coll, verts=12))
    for sx in (-1, 1):
        parts.append(cylinder(f"{name}_nozzle_{sx}", 0.055, 0.16,
                              (x + sx * 0.13, y, z + 0.48), rot=(0, math.radians(90), 0),
                              mat=mat, coll=coll, verts=10))
    return join(parts, name)


def bollard(name, coll, mat, x, y, z=0.0, height=0.92):
    parts = [cylinder(f"{name}_col", 0.075, height, (x, y, z + height * 0.5), mat=mat,
                      coll=coll, verts=14),
             cylinder(f"{name}_dome", 0.075, 0.06, (x, y, z + height), mat=mat, coll=coll, verts=14)]
    return join(parts, name)


def dumpster(name, coll, mat, lid_mat, x, y, z=0.0, rot_z=0.0):
    parts = []
    parts.append(box(f"{name}_body", (1.9, 1.15, 1.15), (x, y, z + 0.72), rot=(0, 0, rot_z),
                     mat=mat, coll=coll, bevel=0.02))
    parts.append(box(f"{name}_lid", (1.92, 1.18, 0.07), (x, y, z + 1.33), rot=(math.radians(-4), 0, rot_z),
                     mat=lid_mat, coll=coll, bevel=0.012))
    for i, (dx, dy) in enumerate(((-0.8, -0.45), (0.8, -0.45), (-0.8, 0.45), (0.8, 0.45))):
        parts.append(cylinder(f"{name}_wheel_{i}", 0.10, 0.08,
                              (x + dx, y + dy, z + 0.10), rot=(math.radians(90), 0, 0),
                              mat=lid_mat, coll=coll, verts=12))
    # grab bars
    for sx in (-1, 1):
        parts.append(box(f"{name}_bar_{sx}", (0.06, 1.0, 0.06),
                         (x + sx * 0.98, y, z + 0.75), rot=(0, 0, rot_z),
                         mat=lid_mat, coll=coll, bevel=0.0))
    return join(parts, name)


def trash_bag(name, coll, mat, x, y, z, scale=1.0, seed=0):
    """A lumpy bag of rubbish. Small thing, but streets without rubbish look like showrooms."""
    rng = random.Random(seed)
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.32 * scale)
    for v in bm.verts:
        n = rng.uniform(0.82, 1.18)
        v.co *= n
        if v.co.z < 0:
            v.co.z *= 0.35
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = (x, y, z + 0.16 * scale)
    obj.scale = (1.0, 1.0, 0.72)
    me.materials.append(mat)
    coll.objects.link(obj)
    sm = obj.modifiers.new("smooth", "SUBSURF")
    sm.levels = 1
    sm.render_levels = 1
    return obj


def utility_pole_and_wires(name, coll, pole_mat, wire_mat, x, y, height, endpoints):
    """Timber utility pole with catenary wires. Overhead wiring is defining Ashfield silhouette."""
    p = cylinder(f"{name}_pole", 0.13, height, (x, y, height * 0.5), mat=pole_mat,
                 coll=coll, verts=12)
    parts = [p]
    # crossarm and insulators
    parts.append(box(f"{name}_arm", (1.9, 0.09, 0.09), (x, y, height - 0.55),
                     mat=pole_mat, coll=coll, bevel=0.006))
    for i, dx in enumerate((-0.8, -0.27, 0.27, 0.8)):
        parts.append(cylinder(f"{name}_ins_{i}", 0.045, 0.11, (x + dx, y, height - 0.45),
                              mat=pole_mat, coll=coll, verts=8))
    # transformer can
    parts.append(cylinder(f"{name}_xfmr", 0.19, 0.62, (x - 0.42, y, height - 1.3),
                          mat=pole_mat, coll=coll, verts=14))
    pole = join(parts, f"{name}_pole")

    wires = []
    for i, (ex, ey, ez) in enumerate(endpoints):
        start = Vector((x, y, height - 0.45))
        end = Vector((ex, ey, ez))
        sag = 0.55 + (end - start).length * 0.012
        pts = []
        steps = 16
        for s in range(steps + 1):
            t = s / steps
            p = start.lerp(end, t)
            # parabolic sag, which is close enough to a catenary at these spans
            p.z -= math.sin(math.pi * t) * sag
            pts.append(p)
        me = bpy.data.meshes.new(f"{name}_wire_{i}")
        me.from_pydata(pts, [(j, j + 1) for j in range(len(pts) - 1)], [])
        me.materials.append(wire_mat)
        obj = bpy.data.objects.new(f"{name}_wire_{i}", me)
        sk = obj.modifiers.new("skin", "SKIN")
        obj.data.skin_vertices[0].data[0].radius = (0.018, 0.018)
        for sv in obj.data.skin_vertices[0].data:
            sv.radius = (0.018, 0.018)
        coll.objects.link(obj)
        wires.append(obj)
    return pole, wires


def curb_and_sidewalk(name, coll, sidewalk_mat, curb_mat, x_center, y_from, y_to,
                      width=3.2, height=0.14):
    parts = []
    length = abs(y_to - y_from)
    mid_y = (y_from + y_to) * 0.5
    parts.append(box(f"{name}_slab", (width, length, height), (x_center, mid_y, height * 0.5),
                     mat=sidewalk_mat, coll=coll, bevel=0.0))
    # kerb stones as separate segments, so the joints read
    n = max(1, int(length / 0.9))
    for i in range(n):
        sy = min(y_from, y_to) + (i + 0.5) * length / n
        parts.append(box(f"{name}_kerb_{i}", (0.22, length / n * 0.96, 0.19),
                         (x_center - width * 0.5 - 0.11, sy, 0.095),
                         mat=curb_mat, coll=coll, bevel=0.008))
    # tactile paving strip at the kerb edge
    return join(parts, name)


def puddle(name, coll, mat, x, y, rx, ry, z=0.006, seed=0):
    """A thin, irregular disc of standing water. Deliberately near-flat and slightly wavy."""
    rng = random.Random(seed)
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts = []
    n = 22
    centre = bm.verts.new((0, 0, 0))
    for i in range(n):
        a = 2 * math.pi * i / n
        r = rng.uniform(0.78, 1.12)
        verts.append(bm.verts.new((math.cos(a) * rx * r, math.sin(a) * ry * r, 0)))
    bm.verts.ensure_lookup_table()
    for i in range(n):
        bm.faces.new((centre, verts[i], verts[(i + 1) % n]))
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = (x, y, z)
    me.materials.append(mat)
    coll.objects.link(obj)
    return obj
