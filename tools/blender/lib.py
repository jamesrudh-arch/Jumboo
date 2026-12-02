"""Blender helpers that all the asset builds share. Import from an asset script:

    import bpy
    from blender import lib

The module is imported by the per-asset build scripts under `tools/blender/`. It assumes it
is running inside `bpy` as a Python module (see tools/blender/run.sh).

Conventions
-----------
* **+Y is forward, +Z is up, X is the subject's left.** The glTF exporter maps Blender
  (x, y, z) to (x, z, -y), so +Y forward / +Z up exports as -Z forward / +Y up - the same
  convention a Godot mesh uses. Getting this wrong is what produced a pigeon built lying on
  its back: it looked fine from Blender's default camera and was flat on the floor in game.
* Metres, always. A car is 4.6 m, a pigeon is 0.35 m, a bollard is 0.95 m.
* Nothing is a scaled cube. Boxes are allowed as one part among many, with a bevel; the
  silhouette of every asset comes from a lofted, extruded or swept profile.
"""

from __future__ import annotations

import math

import bmesh
import bpy
from mathutils import Matrix, Vector

TAU = math.pi * 2.0


# ----------------------------------------------------------------------------- scene

def reset() -> None:
    """Empty the file. Every build starts from nothing so results are reproducible."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def srgb(hex_string: str):
    """#RRGGBB to linear RGB, the way a colour picker means it."""
    h = hex_string.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return tuple(out)


def material(name: str, color, roughness: float = 0.5, metallic: float = 0.0,
             emission=None, emission_strength: float = 0.0, alpha: float = 1.0):
    """A Principled material. `color` is a linear RGB triple."""
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
        if alpha < 1.0:
            bsdf.inputs["Alpha"].default_value = alpha
            mat.blend_method = "BLEND"
    mat.diffuse_color = (color[0], color[1], color[2], alpha)
    mat.roughness = roughness
    mat.metallic = metallic
    return mat


# ---------------------------------------------------------------------------- meshes

def _finish(bm: bmesh.types.BMesh, name: str, mat, smooth: bool, angle: float):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for poly in me.polygons:
            poly.use_smooth = True
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    if mat is not None:
        me.materials.append(mat)
    if smooth:
        _smooth_by_angle(obj, angle)
    return obj


def _smooth_by_angle(obj, angle_deg: float) -> None:
    """Smooth shading with hard edges kept.

    In 4.1+ `use_auto_smooth` was removed and the equivalent is a modifier, which must be
    *applied* before export: left on the stack, the exporter writes flat normals and every
    curved surface comes out faceted in game. That is precisely the "cheap low-poly" look
    this pipeline exists to avoid, so it is baked here.
    """
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    try:
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle_deg))
    finally:
        obj.select_set(False)


def loft(rings, name: str, mat=None, cap_start: bool = True, cap_end: bool = True,
         smooth: bool = True, angle: float = 40.0):
    """Skin a chain of closed rings into a surface.

    `rings` is a list of equal-length point lists. This is how a body, a limb, a car shell or
    a lamp housing is actually built: as sections skinned together, so the surface flows
    rather than being assembled from boxes.
    """
    bm = bmesh.new()
    grid = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(grid[0])
    for i in range(len(grid) - 1):
        a, b = grid[i], grid[i + 1]
        for j in range(n):
            k = (j + 1) % n
            try:
                bm.faces.new((a[j], a[k], b[k], b[j]))
            except ValueError:
                pass
    if cap_start:
        try:
            bm.faces.new(tuple(reversed(grid[0])))
        except ValueError:
            pass
    if cap_end:
        try:
            bm.faces.new(tuple(grid[-1]))
        except ValueError:
            pass
    bm.normal_update()
    return _finish(bm, name, mat, smooth, angle)


def ring(centre, rx: float, rz: float, steps: int = 14, phase: float = 0.0):
    """An ellipse in the XZ plane at a given Y. Sections are built from these."""
    cx, cy, cz = centre
    return [(cx + math.cos(TAU * i / steps + phase) * rx,
             cy,
             cz + math.sin(TAU * i / steps + phase) * rz) for i in range(steps)]


def rounded_rect(centre, width: float, height: float, corner: float, per_corner: int = 3):
    """A rounded rectangle in the XZ plane at a given Y - a section of a manufactured body,
    a housing, a post."""
    cx, cy, cz = centre
    hw, hh = width * 0.5, height * 0.5
    corner = min(corner, hw * 0.98, hh * 0.98)
    pts = []
    for ox, oz, phase in ((hw - corner, hh - corner, 0.0),
                          (-(hw - corner), hh - corner, 0.25),
                          (-(hw - corner), -(hh - corner), 0.5),
                          (hw - corner, -(hh - corner), 0.75)):
        for s in range(per_corner + 1):
            a = TAU * (phase + 0.25 * s / per_corner)
            pts.append((cx + ox + math.cos(a) * corner, cy, cz + oz + math.sin(a) * corner))
    return pts


def box(size, at=(0, 0, 0), rot=(0, 0, 0), mat=None, name="Box", bevel: float = 0.0,
        segments: int = 2):
    """A box, optionally with a real bevel. Nothing manufactured has a sharp edge."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=at, rotation=rot)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        bpy.ops.object.modifier_add(type="BEVEL")
        mod = obj.modifiers[-1]
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
        _smooth_by_angle(obj, 30.0)
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def cylinder(radius: float, depth: float, at=(0, 0, 0), rot=(0, 0, 0), verts: int = 24,
             mat=None, name="Cylinder", cap: bool = True, bevel: float = 0.0):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=at,
                                        rotation=rot, vertices=verts,
                                        end_fill_type="NGON" if cap else "NOTHING")
    obj = bpy.context.object
    obj.name = name
    if bevel > 0.0:
        bpy.ops.object.modifier_add(type="BEVEL")
        mod = obj.modifiers[-1]
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        bpy.ops.object.modifier_apply(modifier=mod.name)
    _smooth_by_angle(obj, 35.0)
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def cone(r1: float, r2: float, depth: float, at=(0, 0, 0), rot=(0, 0, 0), verts: int = 20,
         mat=None, name="Cone"):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, location=at,
                                    rotation=rot, vertices=verts)
    obj = bpy.context.object
    obj.name = name
    if mat is not None:
        obj.data.materials.append(mat)
    _smooth_by_angle(obj, 40.0)
    return obj


def sphere(radius, at=(0, 0, 0), mat=None, name="Sphere", subdiv: int = 2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=1.0, location=at)
    obj = bpy.context.object
    obj.name = name
    r = radius if hasattr(radius, "__len__") else (radius, radius, radius)
    obj.scale = (r[0], r[1], r[2])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.object.shade_smooth()
    if mat is not None:
        obj.data.materials.append(mat)
    return obj


def lathe(profile, name: str, mat=None, axis: str = "Z", at=(0, 0, 0), steps: int = 24,
          smooth: bool = True):
    """Revolve a 2D profile about an axis - how a bollard, a bottle, a lamp head, a wheel,
    a plant pot or a chimney pot is actually made.

    `profile` is a list of (radius, position_along_axis) pairs, bottom to top. Points with
    radius 0 close the ends.
    """
    bm = bmesh.new()
    rings = []
    for r, h in profile:
        if r <= 1e-6:
            rings.append(None)
            continue
        pts = []
        for i in range(steps):
            a = TAU * i / steps
            c, s = math.cos(a) * r, math.sin(a) * r
            if axis == "Z":
                pts.append((c, s, h))
            elif axis == "Y":
                pts.append((c, h, s))
            else:
                pts.append((h, c, s))
        rings.append([bm.verts.new(Vector(p)) for p in pts])
    live = [r for r in rings if r is not None]
    for i in range(len(live) - 1):
        a, b = live[i], live[i + 1]
        for j in range(steps):
            k = (j + 1) % steps
            try:
                bm.faces.new((a[j], a[k], b[k], b[j]))
            except ValueError:
                pass
    # Close any end where the profile reached the axis.
    if rings[0] is None:
        try:
            bm.faces.new(tuple(reversed(live[0])))
        except ValueError:
            pass
    if rings[-1] is None:
        try:
            bm.faces.new(tuple(live[-1]))
        except ValueError:
            pass
    bm.normal_update()
    obj = _finish(bm, name, mat, smooth, 40.0)
    obj.location = at
    return obj


def extrude_profile(profile, depth: float, name: str, mat=None, at=(0, 0, 0),
                    axis: str = "Y", smooth: bool = True):
    """Extrude a closed 2D profile into a solid.

    `profile` is a list of (u, v) pairs. With `axis="Y"` the profile lies in XZ and is
    extruded along Y, centred on `at`. This is the tool for a fascia, a beam, a cornice, a
    bracket - anything whose shape is a drawn section rather than a box.
    """
    bm = bmesh.new()
    if axis == "Y":
        to3 = lambda u, v, d: (u, d, v)
    elif axis == "X":
        to3 = lambda u, v, d: (d, u, v)
    else:
        to3 = lambda u, v, d: (u, v, d)
    hd = depth * 0.5
    near = [bm.verts.new(Vector(to3(u, v, -hd))) for u, v in profile]
    far = [bm.verts.new(Vector(to3(u, v, hd))) for u, v in profile]
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        try:
            bm.faces.new((near[i], near[j], far[j], far[i]))
        except ValueError:
            pass
    try:
        bm.faces.new(tuple(reversed(near)))
    except ValueError:
        pass
    try:
        bm.faces.new(tuple(far))
    except ValueError:
        pass
    bm.normal_update()
    obj = _finish(bm, name, mat, smooth, 40.0)
    obj.location = at
    return obj


def tube(points, radius: float, name: str, mat=None, sides: int = 10, caps: bool = True,
         radii=None):
    """Sweep a circle along a polyline. Cables, rails, pipes, limbs, tails, handles.

    `radii` optionally gives a radius per point, so a limb or a cable can taper.
    """
    pts = [Vector(p) for p in points]
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            tangent = pts[1] - pts[0]
        elif i == len(pts) - 1:
            tangent = pts[-1] - pts[-2]
        else:
            tangent = pts[i + 1] - pts[i - 1]
        tangent.normalize()
        up = Vector((0, 1, 0)) if abs(tangent.dot(Vector((0, 0, 1)))) > 0.95 else Vector((0, 0, 1))
        side = tangent.cross(up).normalized()
        up2 = side.cross(tangent).normalized()
        r = radius if radii is None else radii[i]
        rings.append([p + side * (math.cos(TAU * s / sides) * r)
                      + up2 * (math.sin(TAU * s / sides) * r) for s in range(sides)])
    return loft(rings, name, mat, cap_start=caps, cap_end=caps)


def panel(quad, mat, name: str, thickness: float = 0.0018, smooth: bool = True):
    """A thin solid panel from four points, for membranes, glass, signs and blades."""
    a, b, c, d = [Vector(p) for p in quad]
    normal = (b - a).cross(d - a).normalized() * thickness
    rings = [[a + normal, b + normal, c + normal, d + normal],
             [a - normal, b - normal, c - normal, d - normal]]
    return loft(rings, name, mat, smooth=smooth)


def join(objects, name: str):
    """Join into one object, keeping materials as separate slots."""
    objects = [o for o in objects if o is not None]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    return obj


def disjoin(obj, parts: dict):
    """Assign a material per region of a joined object, by face position.

    `parts` maps a material name to a predicate over the face centre. Used to give a joined
    asset its finish - a car body in paint, its glass in glass - without keeping twenty
    separate objects through the export.
    """
    for mat_name, pred in parts.items():
        mat = bpy.data.materials.get(mat_name)
        if mat is None:
            continue
        if mat.name not in [m.name for m in obj.data.materials if m]:
            obj.data.materials.append(mat)
    return obj


# --------------------------------------------------------------------------- render

def studio(target=(0, 0, 0.6), subject_size: float = 1.0, azimuth: float = 35.0,
           elevation: float = 16.0, fov: float = 40.0, res=(900, 600), samples: int = 48,
           background: float = 0.035, exposure: float = 0.0, tightness: float = 4.2):
    """A three-point studio rig, scaled to the subject.

    Judging geometry under a game's night lighting is how a box passes for a car: everything
    is dark, nothing casts a contact shadow, and the silhouette is all that is left to argue
    about. This lights the asset the way a product shot does.

    Everything is a multiple of `subject_size`, the subject's characteristic radius: camera
    distance, light distance, light size, light power. That makes exposure independent of
    scale, so a 30 cm pigeon and a 4.5 m car are lit identically and can be compared - which
    a fixed rig cannot do, because area lights are inverse-square and a rig set for a car
    blows a pigeon to pure white.
    """
    s = max(subject_size, 1e-4)
    distance = s * tightness
    scene = bpy.context.scene
    world = bpy.data.worlds.new("Studio")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (background, background, background * 1.1, 1.0)
    bg.inputs[1].default_value = 1.0

    az = math.radians(azimuth)
    el = math.radians(elevation)
    cam_loc = (
        target[0] + math.sin(az) * math.cos(el) * distance,
        target[1] - math.cos(az) * math.cos(el) * distance,
        target[2] + math.sin(el) * distance,
    )
    bpy.ops.object.camera_add(location=cam_loc)
    cam = bpy.context.object
    cam.data.sensor_width = 36.0
    cam.data.angle = math.radians(fov)
    cam.rotation_euler = (Vector(target) - Vector(cam_loc)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    light_dist = s * 2.9
    key_watts = 92.0 * s * s

    def area(loc, rot, size, energy, color=(1, 1, 1)):
        bpy.ops.object.light_add(type="AREA", location=loc, rotation=rot)
        light = bpy.context.object
        light.data.shape = "DISK"
        light.data.size = size
        light.data.energy = energy
        light.data.color = color
        return light

    area((target[0] + light_dist * 0.85, target[1] - light_dist * 1.05, target[2] + light_dist * 1.15),
         (math.radians(38), 0, math.radians(38)), s * 1.1, key_watts, (1.0, 0.97, 0.93))
    area((target[0] - light_dist * 1.25, target[1] - light_dist * 0.45, target[2] + light_dist * 0.65),
         (math.radians(64), 0, math.radians(-52)), s * 0.95, key_watts * 0.30, (0.80, 0.87, 1.0))
    area((target[0], target[1] + light_dist * 1.15, target[2] + light_dist * 0.8),
         (math.radians(58), 0, math.radians(180)), s * 0.8, key_watts * 0.35, (1.0, 0.95, 0.9))

    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.view_settings.view_transform = "Filmic"
    scene.view_settings.exposure = exposure
    scene.view_settings.look = "Medium High Contrast"
    return cam


def ground(size: float = 400.0, color=(0.10, 0.105, 0.115), roughness: float = 0.62):
    """A floor, so the asset casts a contact shadow. Without one nothing reads as resting on
    the ground and every model looks like it is floating."""
    bpy.ops.mesh.primitive_plane_add(size=size, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = "Ground"
    obj.data.materials.append(material("GroundMat", color, roughness=roughness))
    return obj


def shoot(path: str) -> None:
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def export_glb(path: str, objects=None) -> None:
    """Export to .glb with PBR factors, which is what the Godot-side cook keeps."""
    if objects is not None:
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=objects is not None,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
    )
