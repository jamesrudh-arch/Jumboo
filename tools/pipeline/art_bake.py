"""Bake procedural surfaces into textures that actually survive export.

**Why this exists.** The first procedural material pass looked convincing in Cycles and produced nothing in
the game. Inspecting the exported GLB showed why:

    materials: 7
      neo_brick_b  base=[]  rough=None  tex=no
      neo_glass    base=[]  rough=None  tex=no
      ...

The glTF exporter cannot represent a Blender node network made of noise textures, mix nodes and geometry
pointiness. It does not approximate it - it **omits** the factors entirely, so every surface arrives in
Godot with the glTF defaults (white, fully rough). Six districts of white models.

There are only two honest ways to ship surface detail to a real-time renderer:

  1. Keep the network and never export it  -> flat default materials in game. Rejected.
  2. Bake the network to image textures and export UV-mapped images, which glTF carries natively.

This module does (2). It unwraps each block, bakes base colour and roughness to PNG, then rewires the
material to a plain Principled BSDF driven by those images - which is exactly what the exporter *can* write,
and what Godot's StandardMaterial3D consumes.

The baked images are the shipped artefact. The node network remains only as the authoring source.
"""
from __future__ import annotations

import os

import bpy


def unwrap(obj, angle=66.0, margin=0.004):
    """Smart-project the block so every face has a place in the atlas.

    District blocks are joined box geometry with no authored UVs, so a projection is the only option. Smart
    UV Project picks seams by face angle, which keeps flat panels contiguous and separates the corners,
    giving far fewer stretched islands than a naive cube projection on a 20 m facade.
    """
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=angle * 3.14159 / 180.0, island_margin=margin,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")


def _bake_one(obj, mat, kind, size, samples, tmp_dir):
    """Bakes one material's `kind` channel to an image and returns the image.

    Each material is baked separately by isolating its faces. Baking all materials into one atlas at once
    would need every material to share an image node, which rewires the network we are trying to preserve.
    """
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples

    img = bpy.data.images.new(name=f"bake_{mat.name}_{kind}", width=size, height=size, alpha=False)
    img.colorspace_settings.name = "sRGB" if kind == "DIFFUSE" else "Non-Color"

    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.location = (-1400, 600)
    tex.select = True
    nt.nodes.active = tex

    bake_type = "DIFFUSE" if kind == "DIFFUSE" else "ROUGHNESS"
    kwargs = {"type": bake_type, "use_selected_to_active": False, "margin": 6}
    if kind == "DIFFUSE":
        kwargs["pass_filter"] = {"COLOR"}
    bpy.ops.object.bake(**kwargs)
    nt.nodes.remove(tex)

    path = os.path.join(tmp_dir, f"{mat.name}_{kind}.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img, path


def bake_block(obj, out_dir, prefix, size=1024, samples=8, tmp_dir="/tmp/bake"):
    """Bakes every material on `obj` to base-colour and roughness maps, then rewires for export.

    Returns a list of report dicts, one per material, so the caller can log what was actually produced
    rather than assuming the bake worked.
    """
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(tmp_dir, exist_ok=True)
    unwrap(obj)

    report = []
    slots = [s for s in obj.material_slots if s.material]
    for slot in slots:
        mat = slot.material
        if mat.get("baked"):
            report.append({"material": mat.name, "skipped": True})
            continue
        if not mat.use_nodes:
            continue
        # Emissive surfaces (lamp glass, signage) keep their emission; baking them to a flat colour would
        # lose the thing that makes them read as light sources.
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        emit_strength = 0.0
        try:
            emit_strength = float(bsdf.inputs["Emission Strength"].default_value)
        except Exception:
            pass
        # Capture scalars before the node network is torn down: the BSDF is deleted below.
        try:
            metallic = float(bsdf.inputs["Metallic"].default_value)
        except Exception:
            metallic = 0.0

        col_img, col_path = _bake_one(obj, mat, "DIFFUSE", size, samples, tmp_dir)
        rough_img, rough_path = _bake_one(obj, mat, "ROUGHNESS", size, samples, tmp_dir)

        # Ship the images inside the GLB-compatible output directory.
        col_out = os.path.join(out_dir, f"{prefix}_{mat.name}_base.png")
        rough_out = os.path.join(out_dir, f"{prefix}_{mat.name}_rough.png")
        for src, dst in ((col_path, col_out), (rough_path, rough_out)):
            with open(src, "rb") as fi, open(dst, "wb") as fo:
                fo.write(fi.read())

        # Rewire to a plain textured material the exporter can describe.
        nt = mat.node_tree
        for n in list(nt.nodes):
            if n.type not in {"OUTPUT_MATERIAL"}:
                nt.nodes.remove(n)
        out = nt.nodes["Material Output"]
        new_bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        new_bsdf.location = (200, 0)
        nt.links.new(new_bsdf.outputs["BSDF"], out.inputs["Surface"])

        tcol = nt.nodes.new("ShaderNodeTexImage")
        tcol.image = col_img
        tcol.location = (-500, 200)
        nt.links.new(tcol.outputs["Color"], new_bsdf.inputs["Base Color"])

        trou = nt.nodes.new("ShaderNodeTexImage")
        trou.image = rough_img
        trou.location = (-500, -200)
        nt.links.new(trou.outputs["Color"], new_bsdf.inputs["Roughness"])

        new_bsdf.inputs["Metallic"].default_value = metallic
        if emit_strength > 0.0:
            _copy_emission(mat, new_bsdf, emit_strength)
        mat["baked"] = True
        report.append({"material": mat.name, "base": col_out, "rough": rough_out,
                       "size": size, "bytes": os.path.getsize(col_out)})
    return report


def _copy_emission(mat, bsdf, strength):
    bsdf.inputs["Emission Strength"].default_value = min(4.0, strength)
    bsdf.inputs["Emission Color"].default_value = (1.0, 0.95, 0.85, 1.0)
