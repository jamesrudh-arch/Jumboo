"""Render one tiling texture per material and assign it with world-proportional UVs.

Why not an atlas
----------------
Baking the whole set into one atlas failed twice, in two different ways, and both failures are visible in the
evidence frames:

  * Smart UV Project on a joined mesh of very different part sizes gave wildly uneven texel density - the 6 m
    walls ended up with a handful of huge islands and read as stretched stripes.
  * Cube projection gave uniform density but every face maps into overlapping UV space, so the bake wrote
    face against face and the walls came out as scattered square patches with seams.

The standard pipeline is simpler and better: author each surface as a SMALL TILING TEXTURE, then use UVs whose
scale is proportional to world size so texel density is constant everywhere. Cube-projected UVs already do
that - `cube_size` sets how many metres map to one UV unit - so all that is missing is a texture per material.

Each tile is rendered by placing a 1x1 plane with a 0..1 unwrap, driving it with the material's procedural
network, and baking that to an image. No dependence on the target mesh's UV layout at all, which is why this
works on a skinned character and a set piece alike.

Exported with WRAP_REPEAT so tiling continues seamlessly across large surfaces.
"""
from __future__ import annotations

import os

import bpy

# The surface recipes already exist for the intro set; reuse them rather than maintaining two definitions of
# what concrete looks like.
from surface_bake import brick, concrete, fabric, wood  # noqa: E402


def _probe_plane(kind: str, rgba, registry: dict, size: int = 512):
    """Bake one material's procedural colour onto a plane and return the image."""
    tmp = bpy.data.meshes.new("probe")
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=0.5)
    # create_grid does not generate a UV layer, and a bake with no UV layer aborts. Write the canonical
    # 0..1 quad unwrap by hand - that is exactly what a tiling probe needs.
    uv = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv].uv = (co.x + 0.5, co.y + 0.5)
    bm.to_mesh(tmp)
    bm.free()
    plane = bpy.data.objects.new("probe_plane", tmp)
    bpy.context.collection.objects.link(plane)

    m = bpy.data.materials.new("probe_mat")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.5, 0.5, 0.5, 1.0)

    fn = registry.get(kind)
    if fn is not None:
        node = fn(nt, list(rgba[:3]))
        nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])

    img = bpy.data.images.new("tile_" + kind, width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"
    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.image = img
    tex_node.select = True
    nt.nodes.active = tex_node

    tmp.materials.clear()
    tmp.materials.append(m)

    bpy.context.view_layer.objects.active = plane
    plane.select_set(True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 8
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 8
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=8)

    plane.select_set(False)
    bpy.data.objects.remove(plane, do_unlink=True)
    bpy.data.materials.remove(m, do_unlink=True)
    return img


def _noise_ramp(nt, base, scale, detail=6.0, var=0.30):
    """Base tone modulated by procedural noise, clipped at 0 so dark families do not go negative."""
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = scale
    tex.inputs["Detail"].default_value = detail
    tex.inputs["Roughness"].default_value = 0.6
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[1].position = 0.76
    lo = [max(0.0, c * (1.0 - var)) for c in base[:3]]
    hi = [min(1.0, c * (1.0 + var)) for c in base[:3]]
    ramp.color_ramp.elements[0].color = (*lo, 1.0)
    ramp.color_ramp.elements[1].color = (*hi, 1.0)
    nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
    return ramp


def tile_metal(nt, rgba):
    """Metal with rust bloom eating through the paint - two scales, one broken-up interface."""
    rust = _noise_ramp(nt, (0.28, 0.13, 0.06), scale=7.0, detail=7, var=0.55)
    clean = _noise_ramp(nt, rgba, scale=22.0, detail=5, var=0.20)
    mask = _noise_ramp(nt, (0.0, 0.0, 0.0), scale=3.5, detail=4, var=1.0)
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MIX"
    nt.links.new(clean.outputs["Color"], mix.inputs["Color1"])
    nt.links.new(rust.outputs["Color"], mix.inputs["Color2"])
    # Only the bright end of the mask pulls rust through, so the plate stays mostly its own colour.
    curve = nt.nodes.new("ShaderNodeValToRGB")
    curve.color_ramp.elements[0].position = 0.44
    curve.color_ramp.elements[1].position = 0.72
    nt.links.new(mask.outputs["Color"], curve.inputs["Fac"])
    nt.links.new(curve.outputs["Color"], mix.inputs["Fac"])
    return mix


def tile_glass(nt, rgba):
    """Smudged, streaked glazing: vertical stretch reads as run-off on a window pane."""
    ramp = _noise_ramp(nt, rgba, scale=9.0, detail=5, var=0.42)
    # Bias the noise vertically by feeding a scaled vector through the same texture coordinates.
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (2.5, 2.5, 0.18)
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    for node in nt.nodes:
        if node.type == "TEX_NOISE" and not node.inputs["Vector"].links:
            nt.links.new(mapping.outputs["Vector"], node.inputs["Vector"])
            break
    return ramp


TILE_RECIPES = {
    "concrete": concrete,
    "brick": brick,
    "metal": tile_metal,
    "wood": wood,
    "fabric": fabric,
    "glass": tile_glass,
}


def tile_and_assign(obj, registry: dict, out_dir: str, stem: str, size: int = 512,
                    recipe_names: dict | None = None, cube_size: float = 0.62,
                    albedo_of=None):
    """One tiling texture per material, world-proportional UVs, repeat wrap."""
    os.makedirs(out_dir, exist_ok=True)
    recipe_names = recipe_names or {}

    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    # Cube projection: UV scale proportional to world size, so every surface gets the same texel density.
    # 0.62 m per tile means a 2048 px tile resolves ~3.3 mm per texel - enough for aggregate and brick.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=cube_size, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    cache: dict[str, bpy.types.Image] = {}
    for slot in obj.material_slots:
        m = slot.material
        if m is None or not m.use_nodes:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        kind = recipe_names.get(m.name, "concrete")
        # Callers that author colour in a node network must supply the real albedo; the socket value is
        # Blender's factory grey and bakes every material to the same near-white tile.
        base = list(albedo_of(m))[:3] if albedo_of else list(bsdf.inputs["Base Color"].default_value)[:3]

        key = "%s_%s" % (kind, "_".join("%.2f" % c for c in base))
        img = cache.get(key)
        if img is None:
            img = _probe_plane(kind, base, registry, size=size)
            path = os.path.join(out_dir, "%s_tile_%s.png" % (stem, key.replace(".", "")))
            img.filepath_raw = path
            img.file_format = "PNG"
            img.save()
            cache[key] = img
            print("TILE %s %dpx -> %s" % (key, size, os.path.basename(path)))

        for link in list(m.node_tree.links):
            if link.to_socket == bsdf.inputs["Base Color"]:
                m.node_tree.links.remove(link)
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Smart"
        tex.extension = "REPEAT"
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return len(cache)
