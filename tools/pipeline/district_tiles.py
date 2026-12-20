"""Export district blocks with tiling per-material textures instead of a single-face atlas.

Why this replaces `art_bake.bake_block` for district geometry
------------------------------------------------------------
`bake_block` Smart-UV-projects the *whole joined block* into one 1024 atlas and bakes each material into its
own image of that same layout. Measured on the shipped Ashfield block, that produced atlases that are:

    92%  pure black background
     7%  blown-white islands (mean texel 0.97 where the authored concrete is 0.31)
   0.9%  actual surface detail

The block therefore rendered as white boxes with a black void around them, while every automated assertion
passed (albedo texture present, 1024 px, UVs present, metallic < 0.95). The atlas is the defect, not the test
value: an unshaded render of the same block is still white, and swapping the albedo to flat red recolours the
slice, so the GPU reads the material we hand it.

What this module does instead
-----------------------------
The standard pipeline (see `material_tiles.py`, already used for the intro set and the character): author one
SMALL TILING texture per material, then use cube-projected UVs whose scale is world-proportional. Texel
density is constant everywhere, no island packing, no empty atlas background, and the tile is authored at the
material's real albedo rather than a scrambled bake of overlapping islands.

Emission is preserved for light-emitting surfaces (lamp glass, signage) because the tile bake cannot carry it.
"""
from __future__ import annotations

import os

import bpy

import material_tiles


# Which tiling recipe every district material family uses. Keys are matched against the material name with the
# district prefix stripped (ash_concrete -> concrete), so one table covers all six districts.
FAMILY_RECIPES = {
    "concrete": "concrete",
    "render": "concrete",
    "brick_a": "brick",
    "brick_b": "brick",
    "brick_c": "brick",
    "brick": "brick",
    "asphalt": "concrete",
    "road": "concrete",
    "pave": "concrete",
    "kerb": "concrete",
    "metal": "metal",
    "rust": "metal",
    "wood": "wood",
    "tarp": "fabric",
    "leaf": "fabric",
    "glass": "glass",
    "paint": "concrete",
    "lit": "concrete",
    "iwall": "concrete",
    "ifloor": "wood",
    "ceil": "concrete",
    "signage": "metal",
    "neon": "metal",
}


def family_of(mat_name: str) -> str:
    """Map `ash_concrete` / `cro_iwall` / `fou_brick_c` to a tiling recipe name."""
    base = mat_name.split("_", 1)[1] if "_" in mat_name else mat_name
    if base in FAMILY_RECIPES:
        return FAMILY_RECIPES[base]
    # Longest-prefix fallback so e.g. `brick_d` still lands on brick.
    for key in sorted(FAMILY_RECIPES, key=len, reverse=True):
        if base.startswith(key):
            return FAMILY_RECIPES[key]
    return "concrete"


def material_albedo(mat):
    """The authored family colour, read out of the material's own node network.

    `art_surfaces.make_surface` never assigns Base Color.default_value - it drives the socket from a colour
    ramp. Reading the socket therefore returns Blender's factory grey (0.8), which is why the first tiling
    pass produced four near-white tiles. The authored tone has to come from the ramp's bright stop.
    """
    nt = mat.node_tree
    for node in nt.nodes:
        if node.type == "VALTORGB" and len(node.outputs) and node.outputs[0].is_linked:
            for link in node.outputs[0].links:
                if link.to_socket.name == "Base Color":
                    return tuple(node.color_ramp.elements[1].color)[:3]
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is not None:
        return tuple(bsdf.inputs["Base Color"].default_value)[:3]
    return (0.5, 0.5, 0.5)


def tile_block(obj, out_dir: str, prefix: str, size: int = 1024, cube_size: float = 0.6,
               recipes: dict | None = None):
    """Tile-and-assign every material on `obj`, then report what each surface got.

    Returns a list of dicts (one per material) so the caller can log measured tile statistics instead of
    assuming the bake worked.
    """
    os.makedirs(out_dir, exist_ok=True)
    registry = recipes or material_tiles.TILE_RECIPES

    # Record emissive surfaces before tiling rewrites the node network; the exporter needs the factors.
    emissive = {}
    for slot in obj.material_slots:
        m = slot.material
        if m is None or not m.use_nodes:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        try:
            strength = float(bsdf.inputs["Emission Strength"].default_value)
            col = tuple(bsdf.inputs["Emission Color"].default_value)[:3]
        except Exception:
            continue
        if strength > 0.01:
            emissive[m.name] = (col, strength)

    recipe_names = {s.material.name: family_of(s.material.name)
                    for s in obj.material_slots if s.material}
    made = material_tiles.tile_and_assign(obj, registry, out_dir, prefix, size=size,
                                          recipe_names=recipe_names, cube_size=cube_size,
                                          albedo_of=material_albedo)

    # Re-apply emission after the rewrite: `tile_and_assign` only touches Base Color, but the Principled node
    # it links into is the same one, so read it back by name rather than assuming.
    for slot in obj.material_slots:
        m = slot.material
        if m is None or m.name not in emissive:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        col, strength = emissive[m.name]
        bsdf.inputs["Emission Color"].default_value = (col[0], col[1], col[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = min(4.0, strength)

    report = []
    for slot in obj.material_slots:
        m = slot.material
        if m is None:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        tex = None
        if bsdf is not None:
            for link in m.node_tree.links:
                if link.to_socket == bsdf.inputs["Base Color"]:
                    node = link.from_node
                    if node.type == "TEX_IMAGE":
                        tex = node
        report.append({
            "material": m.name,
            "recipe": recipe_names.get(m.name, "concrete"),
            "image": tex.image.name if tex and tex.image else None,
            "tiled": bool(tex and tex.extension == "REPEAT"),
            "emissive": m.name in emissive,
        })
    print(f"TILESET {prefix} materials={len(report)} distinct_images={made} "
          f"tiled={sum(1 for r in report if r['tiled'])}")
    return report
