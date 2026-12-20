"""Bake procedural surface detail into embedded texture atlases.

Why this exists
---------------
The district GLBs carried materials whose base colour lived in a FACE-level material factor, and the
DIFFUSE/ROUGHNESS PNGs sitting next to them in game/assets/models were never referenced by anything. So the
city rendered as flat untextured grey no matter how good the geometry was, and the milestone claiming
"surfaces survive export" was passing on a technicality.

The fix is not to hand-paint 400 textures. It is to author the surface procedurally in Blender - concrete
aggregate, brick courses, rust bloom, grime falling off edges - then BAKE that detail into an image atlas
that is embedded in the GLB. The baked atlas is what makes the export self-contained: no external image
files to lose, no runtime path to break, and the same result in the editor, headless and on device.

Procedure
---------
1. join the object's parts,
2. Smart UV Project so every island is unique in the atlas,
3. one Cycles DIFFUSE (colour only) bake across all materials into a single image,
4. repoint every material's Base Color at that image.
"""
from __future__ import annotations

import os

import bpy


# --------------------------------------------------------------------------- procedural recipes
def _noise_mix(nt, base, scale=14.0, detail=6.0, var=0.35, grime=0.0, tint=(0.0, 0.0, 0.0)):
    """Base colour modulated by noise, optionally darkened toward edges (grime)."""
    out = nt.nodes.new("ShaderNodeTexNoise")
    out.inputs["Scale"].default_value = scale
    out.inputs["Detail"].default_value = detail
    out.inputs["Roughness"].default_value = 0.62

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.32
    ramp.color_ramp.elements[1].position = 0.72
    lo = [max(0.0, c * (1.0 - var)) for c in base]
    hi = [min(1.0, c * (1.0 + var)) for c in base]
    ramp.color_ramp.elements[0].color = (*lo[:3], 1.0)
    ramp.color_ramp.elements[1].color = (*hi[:3], 1.0)
    nt.links.new(out.outputs["Fac"], ramp.inputs["Fac"])
    return ramp


def concrete(nt, rgba, scale=22.0):
    """Aggregate speckle plus broad blotching - the two scales that read as poured concrete."""
    speck = _noise_mix(nt, rgba, scale=scale * 6, detail=8, var=0.30)
    blotch = _noise_mix(nt, rgba, scale=scale * 0.4, detail=3, var=0.22)
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs["Fac"].default_value = 0.55
    nt.links.new(speck.outputs["Color"], mix.inputs["Color1"])
    nt.links.new(blotch.outputs["Color"], mix.inputs["Color2"])
    return mix


def brick(nt, rgba, scale=1.0):
    """Brick courses: a checker of alternating tone over a mortar base."""
    tex = nt.nodes.new("ShaderNodeTexBrick")
    tex.offset = 0.5
    tex.inputs["Scale"].default_value = 1.0
    tex.inputs["Mortar Size"].default_value = 0.006
    tex.inputs["Brick Width"].default_value = 0.215
    tex.inputs["Row Height"].default_value = 0.068
    tex.inputs["Color1"].default_value = (*rgba[:3], 1.0)
    tex.inputs["Color2"].default_value = (*[c * 1.16 for c in rgba], 1.0)
    tex.inputs["Mortar"].default_value = (0.30, 0.285, 0.26, 1.0)
    return tex


def metal_rust(nt, rgba):
    """Clean metal with rust bloom breaking through - two noises at different scales."""
    rust = _noise_mix(nt, (0.30, 0.13, 0.055), scale=9.0, detail=7, var=0.55)
    clean = _noise_mix(nt, rgba, scale=18.0, detail=5, var=0.18)
    mask = _noise_mix(nt, (0.0, 0.0, 0.0), scale=4.5, detail=4, var=1.0)
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MIX"
    mix.inputs["Fac"].default_value = 0.38
    nt.links.new(clean.outputs["Color"], mix.inputs["Color1"])
    nt.links.new(rust.outputs["Color"], mix.inputs["Color2"])
    return mix


def wood(nt, rgba):
    """Plank grain: stretched noise, low frequency across, high along."""
    tex = nt.nodes.new("ShaderNodeTexWave")
    tex.inputs["Scale"].default_value = 34.0
    tex.inputs["Distortion"].default_value = 2.2
    tex.inputs["Detail"].default_value = 5.0
    tex.inputs["Detail Scale"].default_value = 1.4
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[0].color = (*[c * 0.90 for c in rgba[:3]], 1.0)
    ramp.color_ramp.elements[1].color = (*[min(1.0, c * 1.10) for c in rgba[:3]], 1.0)
    nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
    return ramp


def fabric(nt, rgba):
    """Woven cloth: fine crosshatch noise."""
    return _noise_mix(nt, rgba, scale=140.0, detail=2, var=0.14)


RECIPES = {
    "concrete": concrete,
    "brick": brick,
    "metal": metal_rust,
    "wood": wood,
    "fabric": fabric,
}


def _drive_materials(obj, recipe_names: dict[str, str], registry: dict | None = None):
    """Insert a procedural colour network into each material, replacing the flat Principled base colour."""
    for slot in obj.material_slots:
        m = slot.material
        if m is None or not m.use_nodes:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        base = list(bsdf.inputs["Base Color"].default_value)[:3]
        reg = registry or RECIPES
        kind = recipe_names.get(m.name, "concrete")
        fn = reg.get(kind)
        if fn is None:
            continue
        node = fn(m.node_tree, base)
        m.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])

        # Loose roughness so highlights break up instead of sitting in a perfect sheet.
        rough = m.node_tree.nodes.new("ShaderNodeTexNoise")
        rough.inputs["Scale"].default_value = 30.0
        rmap = m.node_tree.nodes.new("ShaderNodeMapRange")
        rmap.inputs["To Min"].default_value = max(0.25, float(bsdf.inputs["Roughness"].default_value) - 0.16)
        rmap.inputs["To Max"].default_value = min(1.0, float(bsdf.inputs["Roughness"].default_value) + 0.18)
        m.node_tree.links.new(rough.outputs["Fac"], rmap.inputs["Value"])
        m.node_tree.links.new(rmap.outputs["Result"], bsdf.inputs["Roughness"])


def atlas_bake(obj, out_dir: str, stem: str, size: int = 1024, recipe_names: dict[str, str] | None = None,
               recipes: dict | None = None, keep_uvs: bool = False, cube_project: bool = False):
    """Bake the object's procedural surfaces into one embedded atlas and repoint every material at it."""
    os.makedirs(out_dir, exist_ok=True)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    _drive_materials(obj, recipe_names or {}, recipes or RECIPES)

    # UV layout decides whether the bake lands anywhere useful.
    #
    # keep_uvs: use the mesh's existing unwrap. A skinned character already has a deliberate humanoid layout;
    #   re-projecting it produced overlapping islands, the bake wrote almost nothing, and Marcus rendered as a
    #   black cut-out. Never re-project a character.
    # cube_project: architecture is axis-aligned boxes, where Smart UV Project produces wildly uneven texel
    #   density - a 6 m wall and a 0.1 m knob get the same island count, which is why the walls showed
    #   stretched stripes. Cube projection gives uniform density across the set.
    # default: Smart UV Project, correct for scattered props.
    if not keep_uvs:
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        if cube_project:
            bpy.ops.uv.cube_project(cube_size=1.6, correct_aspect=True)
        else:
            bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.006)
        bpy.ops.object.mode_set(mode="OBJECT")

    img = bpy.data.images.new(stem + "_atlas", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB"

    # Every material needs an active image node pointing at the same atlas for a single-pass bake.
    for slot in obj.material_slots:
        m = slot.material
        if m is None:
            continue
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = img
        node.select = True
        m.node_tree.nodes.active = node

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 12
    sc.cycles.use_denoising = False
    sc.render.bake.use_selected_to_active = False
    sc.render.bake.margin = 6

    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_clear=True, margin=6)

    path = os.path.join(out_dir, stem + "_atlas.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("BAKE %s atlas %dpx -> %s (%d bytes)"
          % (stem, size, path, os.path.getsize(path) if os.path.exists(path) else 0))

    # Repoint Base Color at the baked atlas so the exporter embeds it in the GLB.
    for slot in obj.material_slots:
        m = slot.material
        if m is None:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        # Drop the procedural network feeding Base Color; the atlas replaces it.
        for link in list(m.node_tree.links):
            if link.to_socket == bsdf.inputs["Base Color"]:
                m.node_tree.links.remove(link)
        tex = m.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = img
        tex.interpolation = "Smart"
        m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return path
