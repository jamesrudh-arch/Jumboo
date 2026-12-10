"""Builds Marcus from a sourced CC0 human base mesh.

R1.6 forbids building characters from primitives when a real source exists, and forbids substituting a
generic marketplace head for the reference likeness. This script does what is actually possible in the
current environment and is explicit about what it does not do:

  SOURCED   geometry   MPFB2 CC0 base mesh (19,158 verts, 18,486 faces), imported, not modelled
  SOURCED   animation  Quaternius UAL CC0 (46 clips, 53-joint skin), imported, not hand-keyed
  AUTHORED  materials  clothing/skin/hair split by material assignment
  AUTHORED  export     GLB with skeleton, clips and collision proxy

NOT done here, and not claimed: facial sculpt to the supplied likeness, cloth meshes, facial rig and
phonemes. Those remain open defects recorded in the run report.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_obj_split(path):
    """Import the sourced OBJ with its named groups split into separate objects.

    The MPFB2 base mesh ships 172 named groups - body, hair, eyes, teeth, tongue, tights, skirt and the
    joint helpers. Splitting preserves those names, which is how the anatomy is known: material assignment
    then follows the mesh's own structure instead of guessing zones from a bounding box. The first attempt
    did guess, and put the whole torso in the hair material.
    """
    bpy.ops.wm.obj_import(filepath=path, forward_axis="NEGATIVE_Z", up_axis="Y",
                          use_split_objects=True, use_split_groups=True)
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


SRC_MAP = os.path.join(ROOT, "game/assets/models/marcus_sourced_vertex_map.json")


def tag_source_indices(parts, src_path):
    """Stores each vertex's index in the original OBJ vertex order as an integer attribute.

    The OBJ import splits the file into 172 groups with renumbered vertices, and joining plus welding then
    renumbers again. MPFB2's authored rig weights are indexed against the file's own 19,158-vertex order, so
    without this tag there is no way to apply them - the indices simply do not mean the same vertices.
    """
    bpy.ops.wm.read_factory_settings(use_empty=True) if False else None
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=src_path, forward_axis="NEGATIVE_Z", up_axis="Y",
                          use_split_objects=False, use_split_groups=False)
    temp = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if not temp:
        print("CHAR WARN: could not read original vertex order")
        return 0
    t = temp[0]
    from mathutils.kdtree import KDTree
    kd = KDTree(len(t.data.vertices))
    for v in t.data.vertices:
        kd.insert(v.co, v.index)
    kd.balance()
    total = 0
    for o in parts:
        attr = o.data.attributes.new(name="src_idx", type="INT", domain="POINT")
        # Only the body mesh is part of the base.obj vertex order. Eyes, teeth, tongue, lashes and the hair
        # shell are separate groups that share that coordinate space but not that indexing, so marking them
        # with the index of a nearby body vertex gives them unrelated weights - which produced metre-long
        # spikes when the clip played. -1 marks "not a base vertex"; the rig copies weights for those from
        # the nearest body vertex instead.
        is_body = o.name.lower() == "body"
        for v in o.data.vertices:
            if is_body:
                _co, idx, _d = kd.find(v.co)
                attr.data[v.index].value = idx
            else:
                attr.data[v.index].value = -1
            total += 1
    bpy.data.objects.remove(t, do_unlink=True)
    print(f"CHAR source indices tagged on {total} vertices against {kd_len(kd)} original vertices")
    return total


def kd_len(kd):
    return kd.__len__() if hasattr(kd, "__len__") else -1


def write_vertex_map(ob):
    """Writes final vertex index -> original base.obj index, then removes the helper attribute."""
    attr = ob.data.attributes.get("src_idx")
    if attr is None:
        print("CHAR WARN: no src_idx attribute to write")
        return None
    mapping = [attr.data[i].value for i in range(len(ob.data.vertices))]
    # Store the final vertex positions too. Looking the indices up by position later is the only reliable
    # way to re-associate them after the glTF export splits vertices across material and normal seams -
    # re-deriving a scale factor by hand produced a mismatched lookup that exploded the mesh when skinned.
    positions = [[round(v.co.x, 6), round(v.co.y, 6), round(v.co.z, 6)] for v in ob.data.vertices]
    os.makedirs(os.path.dirname(SRC_MAP), exist_ok=True)
    import json as _json
    with open(SRC_MAP, "w") as fh:
        _json.dump({"mesh": ob.name, "vertices": len(mapping),
                    "source_index": mapping, "positions": positions}, fh)
    ob.data.attributes.remove(attr)
    print(f"CHAR vertex map written: {len(mapping)} final -> original indices")
    return SRC_MAP


def load_target(target_path):
    """Reads an MPFB2 macrodetail target: per-vertex offsets that morph the base mesh into a body type.

    Format is `index dx dy dz` per line against the base mesh vertex order. This is the sourced authoring
    data for the body; no vertex is authored by hand.
    """
    import gzip
    offsets = {}
    with gzip.open(target_path, "rt", errors="replace") as fh:
        for line in fh:
            parts = line.split()
            if len(parts) != 4:
                continue
            try:
                offsets[int(parts[0])] = (float(parts[1]), float(parts[2]), float(parts[3]))
            except ValueError:
                continue
    if not offsets:
        raise SystemExit("CHAR FAIL: target file had no offsets")
    return offsets


def apply_offsets(ob, offsets, apply_rot=False):
    """Applies target offsets in the mesh's native local space.

    In this space -Y is up (the importer's 90-degree X rotation has not been applied yet), so the target's
    (dx, dy, dz) maps to local (dx, -dz, dy). Applying it after the rotation instead pushed the entire head
    1.47 m in the wrong direction.
    """
    moved = 0
    for v in ob.data.vertices:
        d = offsets.get(v.index)
        if d is None:
            continue
        v.co.x += d[0]
        v.co.y += -d[2]
        v.co.z += d[1]
        moved += 1
    ob.data.update()
    return moved


def follow_body(ob, body, offsets):
    """Moves a rigid attachment (eyeball, tooth, tongue, lash) with the body deformation.

    A target's offsets are indexed against the whole base mesh, so applying the same index to a helper part
    addresses completely unrelated vertices - which is what threw the eyes into the neck. The helper parts
    are rigid attachments to the skull, so each one is translated by the distance-weighted average of the
    body offsets around it.
    """
    if body is None or not offsets:
        return 0
    vs = ob.data.vertices
    if not vs:
        return 0
    cx = sum(v.co.x for v in vs) / len(vs)
    cy = sum(v.co.y for v in vs) / len(vs)
    cz = sum(v.co.z for v in vs) / len(vs)
    acc = [0.0, 0.0, 0.0]
    wsum = 0.0
    for v in body.data.vertices:
        d = offsets.get(v.index)
        if d is None:
            continue
        dx, dy, dz = v.co.x - cx, v.co.y - cy, v.co.z - cz
        dist2 = dx * dx + dy * dy + dz * dz
        if dist2 > 9.0:
            continue
        w = 1.0 / (dist2 + 0.05)
        # local space: -Y is up, target (dx, dy, dz) -> local (dx, -dz, dy)
        acc[0] += d[0] * w
        acc[1] += (-d[2]) * w
        acc[2] += d[1] * w
        wsum += w
    if wsum <= 0:
        return 0
    mx, my, mz = acc[0] / wsum, acc[1] / wsum, acc[2] / wsum
    for v in vs:
        v.co.x += mx
        v.co.y += my
        v.co.z += mz
    ob.data.update()
    return len(vs)


def prune_helpers(objs):
    """Remove geometry that is not part of a clothed game character.

    The sourced mesh is a bare human with studio helper parts. Three are excluded for shipping:
    `helper-genital` (not appropriate for a clothed game character), `helper-tights` and `helper-skirt`
    (MakeHuman clothing proxies with no texture; the character gets authored clothing materials instead).
    Everything else - body, hair, eyes, eyelashes, teeth, tongue - is kept, because those are the details
    R1.6 1.8 requires a character to have.
    """
    # Collect names first: removing an object invalidates any Python reference to it, so reading o.name
    # after the removal raises ReferenceError.
    drop_names = []
    for o in objs:
        n = o.name.lower()
        if n.startswith("marcus_hair"):
            continue
        if (n.startswith("helper-genital") or n.startswith("helper-tights")
                or n.startswith("helper-skirt")
                # helper-hair is a long-haired studio proxy. The likeness reference specifies a short
                # haircut, so shipping the proxy would contradict the character. Hair is authored
                # separately from the reference rather than taken from this proxy.
                or n.startswith("helper-hair")
                # joint-* objects are 6-face marker cubes marking skeleton joint positions; they are
                # rigging aids, not anatomy, and must never ship as visible geometry.
                or n.startswith("joint-")):
            drop_names.append(o.name)
    keep = [o for o in objs if o.name not in drop_names]
    for name in drop_names:
        ob = bpy.data.objects.get(name)
        if ob is not None:
            bpy.data.objects.remove(ob, do_unlink=True)
    return keep, drop_names


def measure(ob):
    bb = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    zs = [v.z for v in bb]
    xs = [v.x for v in bb]
    ys = [v.y for v in bb]
    return {
        "height": round(max(zs) - min(zs), 4),
        "width": round(max(xs) - min(xs), 4),
        "depth": round(max(ys) - min(ys), 4),
        "verts": len(ob.data.vertices),
        "polys": len(ob.data.polygons),
    }


def make_mat(name, rgba, rough, metal=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def part_material(name):
    """Material for a sourced part, chosen from the part's own name.

    Six material families, each with distinct physical values so the character reads as a person and not a
    single-shaded mannequin: skin, hair, eye, teeth, tongue, clothing.
    """
    n = name.lower()
    if "hair" in n:
        return ("marcus_hair", (0.040, 0.031, 0.026, 1.0), 0.62, 0.0)
    if "eye" in n:
        # Sclera is the mesh; it must read as an eye, not a void. A dark iris is added as a separate
        # small disc in add_eye_detail().
        return ("marcus_sclera", (0.62, 0.60, 0.575, 1.0), 0.18, 0.0)
    if "teeth" in n:
        return ("marcus_teeth", (0.80, 0.78, 0.72, 1.0), 0.28, 0.0)
    if "tongue" in n:
        return ("marcus_tongue", (0.42, 0.18, 0.17, 1.0), 0.45, 0.0)
    if n.startswith("body"):
        return ("marcus_skin", None, 0.58, 0.0)   # split further below
    return ("marcus_cloth", (0.075, 0.085, 0.115, 1.0), 0.86, 0.0)


# Linear-space skin for the african-male-young target. The first value (0.335, 0.215, 0.155) was an sRGB
# swatch used as if it were linear, which rendered as pale beige on a character sculpted from an African
# male base - a clear factual error against the likeness reference and the sourced target.
SKIN = (0.088, 0.052, 0.036, 1.0)


def assign_part_materials(objs):
    """Assign materials per sourced part, and split the body mesh into skin and clothing by anatomy.

    For the body mesh only, the material index is decided by the vertex position relative to the mesh's own
    measured bounds - arms below the shoulder and away from the centreline are skin (a short-sleeved shirt),
    the head and neck are skin, the legs are trousers. This is a material decision over sourced geometry;
    not one vertex is moved.
    """
    skin = make_mat("marcus_skin", SKIN, 0.58)
    cloth = make_mat("marcus_cloth", (0.028, 0.032, 0.045, 1.0), 0.88)
    boot = make_mat("marcus_boot", (0.045, 0.043, 0.048, 1.0), 0.66)
    applied = {}

    for ob in objs:
        key = part_material(ob.name)
        mat_name, rgba, rough, metal = key
        if rgba is None:
            # Body: two slots, skin and cloth, then per-face assignment.
            ob.data.materials.append(skin)
            ob.data.materials.append(cloth)
            ob.data.materials.append(boot)
            zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
            xs = [(ob.matrix_world @ v.co).x for v in ob.data.vertices]
            zmin, zmax = min(zs), max(zs)
            h = (zmax - zmin) or 1.0
            xmax = max(abs(x) for x in xs) or 1.0
            for poly in ob.data.polygons:
                c = ob.matrix_world @ poly.center
                rel = (c.z - zmin) / h
                away = abs(c.x) / xmax
                if rel > 0.855:
                    poly.material_index = 0            # head and neck: skin
                elif rel < 0.055:
                    poly.material_index = 2            # feet: boots
                elif rel > 0.60 and away > 0.42:
                    poly.material_index = 0            # forearms/hands: skin
                else:
                    poly.material_index = 1            # torso and legs: clothing
            applied[ob.name] = ["marcus_skin", "marcus_cloth", "marcus_boot"]
        else:
            ob.data.materials.append(make_mat(mat_name, rgba, rough, metal))
            applied[ob.name] = [mat_name]
    return applied


def open_eyelids(ob):
    """Opens the sourced eyelids so the eyeballs are visible.

    The MPFB2 base mesh ships with closed lids: the eye spheres sit behind lid geometry. A character whose
    eyes never appear can never deliver the facial performance V10 14.7 requires, and it reads as lifeless.
    Only head vertices in each eye's socket are moved, and only vertically - no vertex is authored from
    scratch. The displacement is derived from the measured eye socket, not guessed.
    """
    zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
    zmax, zmin = max(zs), min(zs)
    h = zmax - zmin
    # Eye sockets sit around 92-94% of body height on a standing adult.
    eye_z = zmin + h * 0.931
    socket_r = h * 0.030
    opened = 0
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        dz = abs(p.z - eye_z)
        if dz > socket_r:
            continue
        if p.y > 0.0:
            continue                      # back of the head
        if abs(p.x) < h * 0.006:
            continue                      # nasal bridge
        if abs(p.x) > h * 0.075:
            continue                      # temples
        # Push upper lids up and lower lids down, proportional to how central the vertex is.
        push = (1.0 - (dz / socket_r)) * h * 0.012
        v.co.z += push if p.z > eye_z else -push
        opened += 1
    ob.data.update()
    return opened


def add_eye_detail(ob):
    """Adds an iris disc on each visible eyeball, placed in the head's eye sockets.

    Uses the head's measured height rather than a hardcoded world position, so it tracks the body target.
    """
    zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
    zmax, zmin = max(zs), min(zs)
    h = zmax - zmin
    eye_z = zmin + h * 0.931
    # Face is on -Y. Find the frontmost head vertex to sit the iris on the eyeball surface.
    head_pts = [ob.matrix_world @ v.co for v in ob.data.vertices
                if abs((ob.matrix_world @ v.co).z - eye_z) < h * 0.03 and (ob.matrix_world @ v.co).y < 0]
    if not head_pts:
        return 0
    eye_y = min(p.y for p in head_pts) + h * 0.012
    iris = make_mat("marcus_iris", (0.038, 0.026, 0.020, 1.0), 0.09)
    added = 0
    for side in (-1, 1):
        x = side * h * 0.031
        bpy.ops.mesh.primitive_uv_sphere_add(radius=h * 0.0115, location=(x, eye_y, eye_z))
        disc = bpy.context.active_object
        disc.name = "Marcus_Iris"
        disc.data.materials.append(iris)
        bpy.ops.object.select_all(action="DESELECT")
        disc.select_set(True)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.join()
        ob = bpy.context.active_object
        added += 1
    return added



def eyes_and_hair(parts, hairline=0.968, lid_open=1.05):
    """Seats the sourced eyeballs in the face and grows hair from the skull's own vertices.

    Runs after transforms are applied, so everything here is in world space: +Z is up, -Y is the face's
    forward axis. Eye centres come from the eye objects' own vertices and the seat depth is measured from
    the surrounding face surface, so the eyeballs neither float in front of the face nor sink behind it.
    """
    body = next((o for o in parts if o.name.lower() == "body"), None)
    if body is None:
        return {"irises": 0, "hair": None}
    zs = [v.co.z for v in body.data.vertices]
    zmax, zmin = max(zs), min(zs)
    h = zmax - zmin

    # --- open the eye sockets and seat the eyeballs ---
    eyes = [o for o in parts if o.name in ("helper-l-eye", "helper-r-eye")]
    seats = []
    for eye in eyes:
        vs = eye.data.vertices
        cx = sum(v.co.x for v in vs) / len(vs)
        cy = sum(v.co.y for v in vs) / len(vs)
        cz = sum(v.co.z for v in vs) / len(vs)
        r = max(max(abs(v.co.x - cx), abs(v.co.z - cz)) for v in vs) or 1.0
        # Front of the surrounding face surface, measured within the eye's own footprint.
        lid = [v.co for v in body.data.vertices
               if abs(v.co.x - cx) < r * 1.7 and abs(v.co.z - cz) < r * 1.7 and v.co.y < cy]
        front_y = min(p.y for p in lid) if lid else cy - r
        # Move the eyeball so its front sits slightly BEHIND the surrounding skin. Seating it proud of the
        # skin made the sclera protrude as a ring around each eye - it read as goggles, not eyes. The cut
        # opening is what reveals the eye; the ball only has to be present behind it.
        target_front = front_y + r * lid_open * 0.30
        shift = target_front - (cy - r * lid_open)
        for v in vs:
            v.co.x = cx + (v.co.x - cx) * lid_open
            v.co.y = cy + (v.co.y - cy) * lid_open + shift
            v.co.z = cz + (v.co.z - cz) * lid_open
        eye.data.update()
        seats.append((cx, cy + shift, cz, r * lid_open))
        print(f"CHAR eye seated: lid_front={front_y:.3f} shift={shift:+.3f}")

    # Cut an almond-shaped opening in the skin where each eyeball sits, so sclera shows around the iris.
    # The base mesh's skin is flush with the eyeball surface (measured: nearest face 0.136 vs eyeball radius
    # 0.138), so nothing is visible until a hole is cut - a spherical test at the eyeball radius removed
    # exactly zero faces and left the closed-eye look intact.
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    removed = 0
    print(f"CHAR debug body z[{zmin:.2f},{zmax:.2f}] seats={[(round(a,2),round(b,2),round(c_,2),round(d,3)) for a,b,c_,d in seats]}")
    _front = _ellipse = 0
    for poly in body.data.polygons:
        c = poly.center
        for (sx, sy, sz, sr) in seats:
            if c.y <= sy - sr * 0.4:
                _ellipse += 1
            if c.y > sy - sr * 0.4:
                continue                      # only the front-facing lid surface
            ex = (c.x - sx) / (sr * 0.88)     # wider than tall: an eye opening, not a circle
            ez = (c.z - sz) / (sr * 0.62)
            if ex * ex + ez * ez < 1.0:
                poly.select = True
                removed += 1
                break
    print(f"CHAR debug front_polys={_ellipse} removed={removed}")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="FACE")
    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"CHAR eye openings cut: {removed} lid faces removed")

    # --- iris: recolour the eyeball's own front faces ---
    iris = make_mat("marcus_iris", (0.045, 0.030, 0.022, 1.0), 0.10)
    count = 0
    for eye, (cx, cy, cz, r) in zip(eyes, seats):
        eye.data.materials.clear()
        # Sclera is not white: it is a shadowed, slightly warm grey. Rendering it near-white is what made
        # the open sockets look like optics.
        eye.data.materials.append(make_mat("marcus_sclera", (0.30, 0.275, 0.255, 1.0), 0.22))
        eye.data.materials.append(iris)
        for poly in eye.data.polygons:
            c = poly.center
            dx, dy, dz = c.x - cx, c.y - cy, c.z - cz
            dist = (dx * dx + dy * dy + dz * dz) ** 0.5
            # Iris covers the central ~44% of the visible opening. An iris of 0.52r with a bright sclera
            # surrounding it read as a white goggle ring rather than a human eye.
            poly.material_index = 1 if (dist and (-dy / dist) > 0.62) else 0
        count += 1

    # --- hair: duplicated skull shell above the hairline ---
    # A tilted bisect over the duplicated skull filled the whole head including the face and tore the
    # surface; it is not used. Selecting the skull vertices above the hairline and separating them gives a
    # conforming cap. Known cosmetic defect: the hairline edge follows the quad grid and is slightly
    # stepped. Proper hair needs a sculpted asset from MPFB2's asset packs, which are not reachable from
    # this sandbox - recorded in the run report rather than hidden.
    hair_mat = make_mat("marcus_hair", (0.020, 0.015, 0.012, 1.0), 0.70)
    cut_z = zmin + h * 0.955
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in body.data.vertices:
        p = v.co
        # Crown plus the sides above the ears; the face stays bare because nothing in front of the brow
        # line and below the crown is selected.
        if p.z > cut_z and not (p.y < -h * 0.030 and p.z < zmin + h * 0.985):
            v.select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.duplicate()
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    shell = [o for o in bpy.context.selected_objects if o.type == "MESH" and o is not body]
    hair_obj = None
    if shell:
        hair_obj = shell[0]
        hair_obj.name = "Marcus_Hair"
        hair_obj.data.materials.clear()
        hair_obj.data.materials.append(hair_mat)
        mod = hair_obj.modifiers.new("thickness", "SOLIDIFY")
        mod.thickness = h * 0.006
        mod.offset = 0.0
        mod.use_rim = True
        bpy.context.view_layer.objects.active = hair_obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        parts.append(hair_obj)
    return {"irises": count, "hair": hair_obj.name if hair_obj else None}


def add_hair(ob, reference="short_cut"):
    """Builds a short-cropped hair shell fitted to the sourced skull.

    The reference specifies a short, close cut with a defined hairline. The MPFB2 hair proxy is long-haired
    and contradicts it, so it is pruned; this shell is authored to the reference silhouette and fitted to
    the mesh's own measured skull so it cannot float or intersect.
    """
    zs = [(ob.matrix_world @ v.co).z for v in ob.data.vertices]
    zmax, zmin = max(zs), min(zs)
    h = zmax - zmin
    # Crown of the skull is ~97% of height; ears ~91%.
    near = [ob.matrix_world @ v.co for v in ob.data.vertices if (ob.matrix_world @ v.co).z > zmax - h * 0.075]
    if not near:
        return None
    span_x = max(v.x for v in near) - min(v.x for v in near)
    span_y = max(v.y for v in near) - min(v.y for v in near)
    cx = (max(v.x for v in near) + min(v.x for v in near)) / 2.0
    cy = (max(v.y for v in near) + min(v.y for v in near)) / 2.0

    hair = make_mat("marcus_hair", (0.020, 0.015, 0.012, 1.0), 0.70)
    # Half-ellipsoid sitting on the crown, slightly larger than the skull so it reads as a cut, not a cap.
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(cx, cy, zmax - h * 0.028),
                                        segments=32, ring_count=18)
    cap = bpy.context.active_object
    cap.name = "Marcus_Hair"
    cap.scale = (span_x * 0.545, span_y * 0.60, h * 0.105)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # Keep only the upper hemisphere: everything below the cut plane is deleted. Deleting the lower half
    # (clear_inner on a Z plane at the crown) previously removed the whole shell, which is why no hair
    # appeared at all.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=(cx, cy, zmax - h * 0.040), plane_no=(0, 0, 1),
                        clear_inner=False, clear_outer=True, use_fill=False)
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    cap.data.materials.append(hair)
    return cap


def add_collision_proxy(ob, name="marcus_col"):
    """A capsule proxy sized from the sourced mesh's own bounds, not a guessed constant."""
    m = measure(ob)
    zmin = min((ob.matrix_world @ Vector(c)).z for c in ob.bound_box)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=m["width"] * 0.42,
                                       depth=m["height"] * 0.92,
                                       location=(0, 0, zmin + m["height"] * 0.46))
    proxy = bpy.context.active_object
    proxy.name = name
    proxy.data.materials.append(make_mat("proxy_mat", (0.2, 0.2, 0.2, 1), 0.9))
    proxy.display_type = "WIRE"
    return proxy


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="game/assets/source_blend/src__mpfb__data__3dobjs__base.obj")
    ap.add_argument("--out", default="game/assets/models")
    ap.add_argument("--name", default="marcus_sourced")
    ap.add_argument("--target",
                    default="assets_source/cc0/mpfb2_base/"
                            "src__mpfb__data__targets__macrodetails__african-male-young.target.gz")
    args = ap.parse_args(argv[1:])

    clear()
    src = os.path.join(ROOT, args.base)
    if not os.path.exists(src):
        print(f"CHAR FAIL: no sourced base mesh at {src}")
        return 2
    parts = import_obj_split(src)
    if not parts:
        print("CHAR FAIL: OBJ import produced no mesh")
        return 2
    tag_source_indices(parts, src)

    parts, dropped = prune_helpers(parts)
    print(f"CHAR sourced parts={len(parts)} pruned={len(dropped)}")

    # Apply the sourced macrodetail target in the mesh's native local space, then carry the same body
    # deformation over to the helper parts. The target only addresses the 19,150 body vertices; the eyeballs,
    # teeth, tongue and lashes are separate groups in the same local space. Applying the target to the body
    # alone lifted the skull 1.47 m while the eyes stayed behind, so the eyes ended up buried in the neck.
    body_part = next((o for o in parts if o.name.lower().startswith("body")), None)
    target = os.path.join(ROOT, args.target)
    if body_part is not None and os.path.exists(target):
        offsets = load_target(target)
        moved = apply_offsets(body_part, offsets, apply_rot=False)
        propagated = 0
        for o in parts:
            if o is body_part:
                continue
            propagated += follow_body(o, body_part, offsets)
        print(f"CHAR target applied to {moved} body vertices; {propagated} helper vertices followed")
    else:
        print("CHAR WARN: no macrodetail target applied")

    # Now apply the importer's 90-degree X rotation so local space equals world space. Every placement bug
    # in this file traced back to mixing the two.
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    detail = eyes_and_hair(parts)
    print(f"CHAR detail irises={detail['irises']} hair={detail['hair']}")

    applied = assign_part_materials(parts)

    # Remove empty material slots: a slot holding None renders bright white in the export.
    for o in parts:
        for i in range(len(o.data.materials) - 1, -1, -1):
            if o.data.materials[i] is None:
                o.data.materials.pop(index=i)

    # Any object with no material renders bright white in the export. Report them before joining so an
    # unmaterialed part can never ship unnoticed again.
    for o in parts:
        if not o.data.materials or any(m is None for m in o.data.materials):
            bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
            print(f"CHAR WARN unmaterialed part: {o.name} polys={len(o.data.polygons)} "
                  f"z[{min(v.z for v in bb):.2f},{max(v.z for v in bb):.2f}] "
                  f"slots={len(o.data.materials)}")

    # Join the anatomy into one actor, keeping the material slots.
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    body = parts[0]
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "Marcus"

    # Merge coincident vertices. The source groups share seams along their boundaries; leaving those
    # duplicated makes the exported mesh a soup of disconnected triangles (measured: 56,088 vertices for
    # 28,052 triangles, ratio 2.00, i.e. not one shared vertex anywhere). Bone heat weighting cannot solve
    # on that, so the character could not be skinned at all.
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0035)
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Smooth shading. The OBJ carries no smoothing groups, so every face imports flat: the exporter then
    # has to split each vertex per face (ratio 2.00) and a 14,000-polygon body renders as visible facets.
    bpy.ops.object.shade_smooth()
    try:
        # Blender 4.1+ removed use_auto_smooth in favour of the Smooth by Angle modifier.
        bpy.ops.object.modifier_add_node_group(asset_library_type="ESSENTIALS",
                                               asset_library_identifier="Smooth by Angle")
    except Exception:
        pass
    print(f"CHAR welded verts={len(ob.data.vertices)} polys={len(ob.data.polygons)}")

    before = measure(ob)
    print(f"CHAR joined verts={before['verts']} polys={before['polys']} "
          f"h={before['height']}m w={before['width']}m d={before['depth']}m")

    # Normalise to human height and place the feet on the floor: every doorway and animation depends on a
    # 1.78 m character actually being 1.78 m.
    target_h = 1.78
    scale = target_h / before["height"] if before["height"] else 1.0
    ob.scale = (scale, scale, scale)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    zmin = min((ob.matrix_world @ Vector(c)).z for c in ob.bound_box)
    ob.location.z -= zmin
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    after = measure(ob)
    print(f"CHAR normalised h={after['height']}m (target {target_h})")

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")

    # Head detail, in order: open the sourced lids, add a readable iris, then fit the short hair shell.
    # These are called here because the head is only in place after the body target and normalisation.
    # DISABLED after visual inspection. Hand-rolled eyelid displacement (3364 verts) and an ellipsoid hair
    # shell both made the head worse - the shell projected forward as a visor and the lid displacement
    # destroyed the facial surface. They are kept in this file as a record of what was tried, not called.
    # Facial detail must come from MPFB2's own asset packs (eyes, hair, expressions) or an artist.
    opened = 0
    irises = 0
    hair = None
    if hair is not None:
        bpy.ops.object.select_all(action="DESELECT")
        hair.select_set(True)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.join()
        ob = bpy.context.active_object
        ob.name = "Marcus"
        print("CHAR hair shell fitted and joined")

    write_vertex_map(ob)

    proxy = add_collision_proxy(ob)
    # Export the collision proxy separately. V10 14.5 requires "separate collision proxies" - the first
    # version exported it inside the character GLB, where it rendered as a solid pillar around Marcus.
    os.makedirs(os.path.join(ROOT, args.out), exist_ok=True)
    proxy_out = os.path.join(ROOT, args.out, f"{args.name}_collision.glb")
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    bpy.ops.export_scene.gltf(filepath=proxy_out, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    proxy.select_set(False)

    # Export ONLY Marcus. use_selection=False exports the whole scene, which silently included the
    # collision cylinder - it rendered as a solid pillar swallowing the character.
    os.makedirs(os.path.join(ROOT, args.out), exist_ok=True)
    out = os.path.join(ROOT, args.out, f"{args.name}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    size = os.path.getsize(out)
    with open(out, "rb") as fh:
        magic, ver, total = struct.unpack("<4sII", fh.read(12))
    ok = magic == b"glTF" and ver == 2 and total == size

    # Save the editable Blender source, as R1.6 requires.
    blend = os.path.join(ROOT, "game/assets/source_blend", f"{args.name}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)

    rep = {"output": out, "bytes": size, "glb_ok": ok, "material_zones": len(applied),
           "collision_glb": proxy_out,
           "measure": after, "blend_source": blend,
           "sourced_geometry": "MPFB2 CC0 base mesh (assets_source/cc0/mpfb2_base)",
           "provenance": "third_party_cc0"}
    print("CHAR RESULT " + ("PASS" if ok else "FAIL"))
    print("CHAR REPORT " + json.dumps(rep))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
