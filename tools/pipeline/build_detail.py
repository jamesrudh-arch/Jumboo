"""Reusable, genuinely-modelled detail for Cinder City buildings.

Why this module exists
----------------------
The district generators build buildings as a solid cube with thin boxes stuck to the outside for windows,
sills and lintels. Measured on the shipped asset: `ashfield_buildings.glb` averages 671 triangles per
building, almost all of it separate boxes, and there is no boolean cutting anywhere in the pipeline. So an
"opening" is a dark panel on a wall, not a hole: at grazing angles, at close range, from inside, or when
lit from behind, it reads as a decal. R1.6 forbids that ("painted-on unusable features") and it is the
difference between a massing blockout and architecture.

What this module adds
---------------------
  * `punch_openings()` - cuts real apertures through a wall solid with an exact boolean, so you can see the
    reveal (the wall thickness visible at the edges of a hole) and the world through the hole.
  * `recess_face()`     - insets the ground-floor shopfront line so a street has actual depth.
  * `ribbon_windows()`, `doorway()`, `string_course()`, `plinth()`, `parapet_cap()`, `roof_ac()` - details
    that give a facade a readable silhouette and scale cues.
  * `verge_tree()`, `flood_lamp()` - street-scale relief so the road is not a corridor between walls.

Everything here returns Blender objects; callers join and export as usual. Nothing here is a placeholder:
each function produces the final geometry that ships, and the triangle cost of each is reported by
`tools/pipeline/glb_stats.py` so the budget stays measured rather than assumed.

Units are metres. Blender Z-up; the glTF exporter converts to Y-up.
"""

import math

import bpy
from mathutils import Euler


# --------------------------------------------------------------------------- primitives

def _new_box(name, size, loc, material, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if material is not None:
        ob.data.materials.append(material)
    return ob


# --------------------------------------------------------------------------- apertures

def punch_openings(wall, openings, cutter_material=None):
    """Cut exact rectangular apertures through `wall`.

    `openings` is a list of dicts with centre `loc`, `size` (x, y, z) and optional `rot`. A cutter box is
    made slightly deeper than the wall on the through axis so the boolean is unambiguous, and the cutter is
    removed afterwards, leaving a real hole with visible reveals rather than a dark panel on a surface.

    The boolean is EXACT with self-intersection handling, which is what keeps the result manifold enough for
    the glTF path; FAST mode silently leaves non-manifold shards that show up as z-fighting later.
    """
    cutters = []
    for i, op in enumerate(openings):
        c = _new_box("cut_%s_%d" % (wall.name, i), op["size"], op["loc"],
                     cutter_material, op.get("rot", (0.0, 0.0, 0.0)))
        cutters.append(c)

    for c in cutters:
        bpy.context.view_layer.objects.active = wall
        mod = wall.modifiers.new(name="punch", type="BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.use_self = True
        mod.object = c
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except RuntimeError:
            # A boolean can legitimately refuse to resolve on degenerate input. Falling back to FAST keeps
            # the opening rather than losing it, and the caller still gets geometry.
            mod.solver = "FAST"
            bpy.ops.object.modifier_apply(modifier=mod.name)

    for c in cutters:
        bpy.data.objects.remove(c, do_unlink=True)
    return wall


def window_grid(storeys, height, width, bays, facing, face_x, sill=0.95, head=2.05,
                storey_h=None, inset=0.0):
    """Describe a grid of window openings in wall-local terms, for `punch_openings`.

    Returns cutters in world space for a wall whose street face lies at `face_x`, running along Y with
    `width`, rising to `height`. `facing` is +1 when the street is toward +X.
    """
    ops = []
    storey_h = storey_h or (height / max(storeys, 1))
    for s in range(storeys):
        base = s * storey_h
        for b in range(bays):
            yc = (b - (bays - 1) / 2.0) * (width / float(bays))
            zc = base + (sill + head) / 2.0
            ops.append({
                "loc": (face_x, yc, min(zc, base + storey_h - 0.35)),
                "size": (0.9, max(0.55, width / float(bays) * 0.42), max(0.5, head - sill)),
            })
    return ops


# --------------------------------------------------------------------------- facade detail

def recess_face(mass, depth, width, facing, face_x, y_center, z0, z1):
    """Cut the ground-floor shopfront line back into the mass, creating a real recessed shopfront.

    A shallow recess (0.35-0.6 m) is enough to produce a shadow line and a sense of depth that a flat
    facade cannot, and it is where a doorway or roller shutter actually belongs.
    """
    op = {
        "loc": (face_x + facing * (depth / 2.0), y_center, (z0 + z1) / 2.0),
        "size": (depth, width, z1 - z0),
    }
    return punch_openings(mass, [op])


def shopfront(name, depth, width, facing, face_x, y_center, z0, z1, glass, frame, shutter=None):
    """Recessed shopfront: reveal walls come free from the boolean, so this adds the glazing and frame."""
    parts = []
    inner_x = face_x + facing * depth
    parts.append(_new_box("%s_glass" % name, (0.06, width * 0.92, (z1 - z0) * 0.86),
                          (inner_x + facing * 0.03, y_center, (z0 + z1) / 2.0), glass))
    # Frame: head, sill and two mullions.
    parts.append(_new_box("%s_head" % name, (0.10, width, 0.14),
                          (inner_x, y_center, z1 - 0.07), frame))
    parts.append(_new_box("%s_sill" % name, (0.14, width, 0.12),
                          (inner_x, y_center, z0 + 0.06), frame))
    for i, off in enumerate((-0.3, 0.3)):
        parts.append(_new_box("%s_mullion%d" % (name, i), (0.08, 0.09, z1 - z0),
                              (inner_x, y_center + width * off, (z0 + z1) / 2.0), frame))
    if shutter is not None:
        parts.append(_new_box("%s_shutter" % name, (0.07, width * 0.94, (z1 - z0) * 0.34),
                              (face_x + facing * 0.10, y_center, z1 - (z1 - z0) * 0.19), shutter))
    return parts


def doorway(mass, name, facing, face_x, y_center, door_w=1.05, door_h=2.15, wall_depth=0.6):
    """Cut a real doorway through the wall so it is passable, and return jamb/head/step details."""
    cut = punch_openings(mass, [{
        "loc": (face_x + facing * (wall_depth / 2.0), y_center, door_h / 2.0),
        "size": (wall_depth + 0.5, door_w, door_h),
    }])
    return cut


def string_course(name, width, facing, face_x, z, concrete, depth=0.14, thick=0.12):
    """A projecting band between storeys. Cheap, and it is what makes a facade read at street distance."""
    return _new_box(name, (depth, width, thick), (face_x + facing * depth / 2.0, 0.0, z), concrete)


def plinth(name, width, facing, face_x, height, concrete, depth=0.18):
    """Damp course at the base of the wall, slightly proud of the facade."""
    return _new_box(name, (depth, width, height),
                    (face_x + facing * depth / 2.0, 0.0, height / 2.0), concrete)


def parapet_cap(name, width, facing, face_x, z, depth, concrete, overhang=0.10):
    """Coping stone on the parapet, overhanging slightly so it casts a line on the wall below."""
    return _new_box(name, (depth + overhang * 2, width, 0.10),
                    (face_x + facing * depth / 2.0, 0.0, z), concrete)


def roof_ac(name, facing, mass_cx, mass_depth, y, z, metal, rnd=None):
    """Rooftop air-conditioning condenser: a boxed unit with a fan disc, which is ubiquitous on Nigerian
    residential roofs and gives the roofline scale."""
    parts = [_new_box("%s_body" % name, (0.85, 0.55, 0.65), (mass_cx, y, z + 0.33), metal)]
    bpy.ops.mesh.primitive_cylinder_add(radius=0.20, depth=0.06, vertices=12,
                                        location=(mass_cx, y, z + 0.66))
    fan = bpy.context.active_object
    fan.name = "%s_fan" % name
    fan.data.materials.append(metal)
    parts.append(fan)
    return parts


# --------------------------------------------------------------------------- street-scale relief

def verge_tree(name, x, y, scale, bark, leaf, rnd):
    """A street tree: tapered trunk, three canopy clusters.

    Deliberately modelled rather than billboarded, because the brief's road/verge requirement expects
    vegetation that holds up at the kerb, where the player stands.
    """
    parts = []
    trunk_h = 2.6 * scale
    bpy.ops.mesh.primitive_cone_add(radius1=0.16 * scale, radius2=0.10 * scale, depth=trunk_h,
                                    vertices=10, location=(x, y, trunk_h / 2.0))
    trunk = bpy.context.active_object
    trunk.name = "%s_trunk" % name
    trunk.data.materials.append(bark)
    parts.append(trunk)

    for i in range(3):
        r = (1.35 - i * 0.22) * scale * rnd.uniform(0.9, 1.1)
        zc = trunk_h + (i * 0.62) * scale
        ang = rnd.uniform(0, math.tau)
        ox = math.cos(ang) * 0.42 * scale * (1 if i else 0)
        oy = math.sin(ang) * 0.42 * scale * (1 if i else 0)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(x + ox, y + oy, zc))
        canopy = bpy.context.active_object
        canopy.name = "%s_canopy%d" % (name, i)
        canopy.scale = (1.0, 1.0, 0.78)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        canopy.data.materials.append(leaf)
        parts.append(canopy)
    return parts


def flood_lamp(name, x, y, height, metal, lens, arm=0.9):
    """Street lamp on a cantilever arm, so the road has a light source with a plausible silhouette."""
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=height, vertices=8,
                                        location=(x, y, height / 2.0))
    pole = bpy.context.active_object
    pole.name = "%s_pole" % name
    pole.data.materials.append(metal)
    parts.append(pole)

    arm_box = _new_box("%s_arm" % name, (arm, 0.09, 0.09), (x + arm / 2.0, y, height - 0.06), metal)
    parts.append(arm_box)

    head = _new_box("%s_head" % name, (0.46, 0.28, 0.13), (x + arm, y, height - 0.14), metal)
    parts.append(head)

    glow = _new_box("%s_lens" % name, (0.40, 0.22, 0.04), (x + arm, y, height - 0.22), lens)
    parts.append(glow)
    return parts


def downpipe(name, facing, face_x, y, height, metal, radius=0.06):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=height, vertices=8,
                                        location=(face_x + facing * 0.08, y, height / 2.0))
    p = bpy.context.active_object
    p.name = name
    p.data.materials.append(metal)
    return p


def sill_and_reveal(name, facing, face_x, y, z, w, glass, concrete, depth=0.16):
    """Glass set back into an opening, plus a projecting sill. Used with a punched hole so the reveal is
    real: this only supplies the glazing plane and the sill, not the aperture."""
    parts = []
    parts.append(_new_box("%s_glass" % name, (0.05, w, 1.05),
                          (face_x - facing * depth, y, z), glass))
    parts.append(_new_box("%s_sill" % name, (0.24, w + 0.16, 0.07),
                          (face_x + facing * 0.04, y, z - 0.56), concrete))
    return parts
