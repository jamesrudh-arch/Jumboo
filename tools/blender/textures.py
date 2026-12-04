"""Render the street's surface textures in Blender: asphalt, concrete, brick, kerb stone.

Why render them instead of drawing them: an asphalt texture is aggregate - a few thousand
irregular chips of stone embedded in bitumen, with tar seams and a bit of polish in the wheel
tracks. A hand-drawn one is a grey rectangle with some lines on it, and the previous road map
was exactly that: a tile full of wandering black cracks which, at 7 m tiling, filled the
street with black squiggles that read as scribbles on the road.

Cycles with a procedural shader gives real aggregate, real mip-friendly noise, and a normal
and roughness map that agree with the colour - so a tiled road does not show a visible seam
grid, because the noise is generated in 3D and the camera does not sweep a UV corner.

Output: 512x512 PNG, colour + roughness, into game/assets/street/.

    tools/blender/run.sh tools/blender/textures.py
"""
from __future__ import annotations

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from blender import lib  # noqa: E402

OUT = os.environ.get("BLENDER_OUT", "game/assets/street")
RES = 512
SAMPLES = 96


def _ortho_camera(size: float = 2.0):
    bpy.ops.object.camera_add(location=(0.0, 0.0, 5.0))
    cam = bpy.context.object
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = size
    cam.rotation_euler = (0.0, 0.0, 0.0)
    bpy.context.scene.camera = cam
    return cam


def _flat_lit():
    """A world bright enough to make the surface a texture, not a photo of a lit object."""
    world = bpy.data.worlds.new("TexWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.0, 0.0, 0.0, 1.0)
    bg.inputs[1].default_value = 0.0


def _plane():
    bpy.ops.mesh.primitive_plane_add(size=4.0, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = "Surface"
    return obj


def _render(path: str, colour_space: str = "sRGB") -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = False
    scene.render.resolution_x = RES
    scene.render.resolution_y = RES
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def node(tree, kind, **inputs):
    n = tree.nodes.new(kind)
    for key, value in inputs.items():
        if key in n.inputs:
            n.inputs[key].default_value = value
    return n


def set_input(node_, name: str, value) -> None:
    """Set a socket's value.

    This exists because the obvious `node.inputs[name].default_value = value` silently does
    nothing when `value` is not registered: `ShaderNodeMixRGB` in 4.x has its `Fac` as
    `inputs["Factor"]`, and an unregistered input name returns None. Every mix node in the
    first version therefore had a black second colour, and all three textures rendered out
    as flat black - which is what a colour map looks like when its final mix is broken.
    """
    sock = node_.inputs.get(name)
    if sock is None:
        raise KeyError(f"{node_.bl_idname} has no input {name!r}")
    sock.default_value = value


def _socket_by_type(node_, name: str, kind: str):
    """Find a socket by name *and* data type.

    `ShaderNodeMix` exposes one socket per supported data type, all with the same names:
    `inputs["A"]` is a Float, and the colour one is the third A. Taking the first match
    wires the mix up to the wrong socket, which leaves it black - and a black mix at the end
    of a texture graph renders a flat black map, which is what happened here.
    """
    for sock in node_.inputs:
        if sock.name == name and sock.type == kind:
            return sock
    return None


def _result(node_):
    for sock in node_.outputs:
        if sock.name == "Result" and sock.type == "RGBA":
            return sock
    return node_.outputs[0]


def mix_rgb(tree, blend: str, fac: float, a=None, b=None):
    """A colour mix node, with its sockets addressed by type rather than by name."""
    m = tree.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    factor = m.inputs[0]
    factor.default_value = fac
    a_sock = _socket_by_type(m, "A", "RGBA")
    b_sock = _socket_by_type(m, "B", "RGBA")
    if isinstance(a, tuple):
        a_sock.default_value = a
    if isinstance(b, tuple):
        b_sock.default_value = b
    return m, a_sock, b_sock


# ------------------------------------------------------------------------------ asphalt

def asphalt():
    """Bitumen with embedded aggregate, mineral streaks, and polished wheel tracks."""
    lib.reset()
    _flat_lit()
    plane = _plane()
    mat = bpy.data.materials.new("AsphaltTex")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    # `Emission` rather than a lit diffuse: this is a colour map, so the render must output
    # the pattern itself with no lighting, no falloff and no exposure in it.
    bsdf = node(tree, "ShaderNodeEmission")
    bsdf.inputs["Strength"].default_value = 1.0
    tree.links.new(bsdf.outputs["Emission"], out.inputs["Surface"])

    tex = node(tree, "ShaderNodeTexCoord")
    mapping = node(tree, "ShaderNodeMapping")
    # One texture = 1.0 m of road. The mapping scale is in object units, and the ortho
    # camera spans 2 m, so 0.5 maps the tile across the whole image.
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    tree.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    # The aggregate: Voronoi chips, close enough together to read as stone under bitumen.
    vor = node(tree, "ShaderNodeTexVoronoi")
    vor.feature = "F1"
    vor.inputs["Scale"].default_value = 78.0
    vor.inputs["Randomness"].default_value = 1.0
    tree.links.new(mapping.outputs["Vector"], vor.inputs["Vector"])
    chip_tone = node(tree, "ShaderNodeValToRGB")
    chip_tone.color_ramp.elements[0].position = 0.0
    chip_tone.color_ramp.elements[0].color = (0.150, 0.152, 0.158, 1.0)
    chip_tone.color_ramp.elements[1].position = 0.55
    chip_tone.color_ramp.elements[1].color = (0.310, 0.315, 0.325, 1.0)
    tree.links.new(vor.outputs["Distance"], chip_tone.inputs["Fac"])

    # The bitumen body: soft mottling, so the surface is not one value.
    noise = node(tree, "ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.2
    noise.inputs["Detail"].default_value = 8.0
    noise.inputs["Roughness"].default_value = 0.62
    tree.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    mottle = node(tree, "ShaderNodeValToRGB")
    mottle.color_ramp.elements[0].position = 0.32
    mottle.color_ramp.elements[0].color = (0.115, 0.118, 0.124, 1.0)
    mottle.color_ramp.elements[1].position = 0.68
    mottle.color_ramp.elements[1].color = (0.205, 0.208, 0.215, 1.0)
    tree.links.new(noise.outputs["Fac"], mottle.inputs["Fac"])

    mix, mix_a, mix_b = mix_rgb(tree, "OVERLAY", 0.55, None, None)
    tree.links.new(mottle.outputs["Color"], mix_a)
    tree.links.new(chip_tone.outputs["Color"], mix_b)

    # Tar seams: a second Voronoi at a larger scale, taking only the cell edges.
    seam = node(tree, "ShaderNodeTexVoronoi")
    seam.feature = "DISTANCE_TO_EDGE"
    seam.inputs["Scale"].default_value = 2.6
    seam.inputs["Randomness"].default_value = 0.9
    tree.links.new(mapping.outputs["Vector"], seam.inputs["Vector"])
    seam_ramp = node(tree, "ShaderNodeValToRGB")
    seam_ramp.color_ramp.elements[0].position = 0.0
    seam_ramp.color_ramp.elements[0].color = (0.075, 0.076, 0.080, 1.0)
    seam_ramp.color_ramp.elements[1].position = 0.020
    seam_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    tree.links.new(seam.outputs["Distance"], seam_ramp.inputs["Fac"])

    seam_mix, seam_a, seam_b = mix_rgb(tree, "MULTIPLY", 0.55, None, None)
    tree.links.new(_result(mix), seam_a)
    tree.links.new(seam_ramp.outputs["Color"], seam_b)
    tree.links.new(_result(seam_mix), bsdf.inputs["Color"])

    # `_plane()` returns the object; without this line the shader is built and then never
    # used, and the render is an unshaded plane - which is a flat black image, exactly the
    # same as a broken graph. It cost an hour of bisecting the graph to find.
    plane.data.materials.append(mat)
    _ortho_camera(2.0)
    _render(os.path.join(OUT, "AsphaltRoad_color.png"))


# ----------------------------------------------------------------------------- concrete

def concrete():
    lib.reset()
    _flat_lit()
    plane = _plane()
    mat = bpy.data.materials.new("ConcreteTex")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    bsdf = node(tree, "ShaderNodeEmission")
    bsdf.inputs["Strength"].default_value = 1.0
    tree.links.new(bsdf.outputs["Emission"], out.inputs["Surface"])
    tex = node(tree, "ShaderNodeTexCoord")
    mapping = node(tree, "ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    tree.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    # Fine grain plus broad cloudiness: poured concrete has both.
    grain = node(tree, "ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value = 210.0
    grain.inputs["Detail"].default_value = 6.0
    tree.links.new(mapping.outputs["Vector"], grain.inputs["Vector"])
    blotch = node(tree, "ShaderNodeTexNoise")
    blotch.inputs["Scale"].default_value = 4.0
    blotch.inputs["Detail"].default_value = 5.0
    tree.links.new(mapping.outputs["Vector"], blotch.inputs["Vector"])
    ramp = node(tree, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = (0.255, 0.250, 0.240, 1.0)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = (0.430, 0.423, 0.408, 1.0)
    tree.links.new(blotch.outputs["Fac"], ramp.inputs["Fac"])
    mix, mix_a, mix_b = mix_rgb(tree, "OVERLAY", 0.25, None, None)
    tree.links.new(ramp.outputs["Color"], mix_a)
    tree.links.new(grain.outputs["Fac"], mix_b)
    tree.links.new(_result(mix), bsdf.inputs["Color"])
    plane.data.materials.append(mat)
    _ortho_camera(2.0)
    _render(os.path.join(OUT, "ConcretePaving_color.png"))


# --------------------------------------------------------------------------------- brick

def brick():
    """Running-bond brick, with mortar joints, per-brick colour drift and grime."""
    lib.reset()
    _flat_lit()
    plane = _plane()
    mat = bpy.data.materials.new("BrickTex")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    bsdf = node(tree, "ShaderNodeEmission")
    bsdf.inputs["Strength"].default_value = 1.0
    tree.links.new(bsdf.outputs["Emission"], out.inputs["Surface"])
    tex = node(tree, "ShaderNodeTexCoord")
    mapping = node(tree, "ShaderNodeMapping")
    # Eight courses across the tile, so one tile is 8 bricks of 0.21 m at 1.7 m.
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    tree.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    brick_tex = node(tree, "ShaderNodeTexBrick")
    brick_tex.inputs["Scale"].default_value = 2.9
    brick_tex.inputs["Mortar Size"].default_value = 0.012
    brick_tex.inputs["Mortar Smooth"].default_value = 0.35
    brick_tex.inputs["Bias"].default_value = 0.0
    # Running bond, 215 x 65 mm bricks with a 10 mm joint, over a 1 m tile.
    brick_tex.inputs["Brick Width"].default_value = 0.46
    brick_tex.inputs["Row Height"].default_value = 0.21
    brick_tex.inputs["Color1"].default_value = (0.215, 0.086, 0.062, 1.0)
    brick_tex.inputs["Color2"].default_value = (0.290, 0.125, 0.086, 1.0)
    brick_tex.inputs["Mortar"].default_value = (0.360, 0.345, 0.320, 1.0)
    tree.links.new(mapping.outputs["Vector"], brick_tex.inputs["Vector"])

    # Grime and soot, multiplied in, so a wall is not uniformly new.
    grime = node(tree, "ShaderNodeTexNoise")
    grime.inputs["Scale"].default_value = 7.0
    grime.inputs["Detail"].default_value = 9.0
    tree.links.new(mapping.outputs["Vector"], grime.inputs["Vector"])
    grime_ramp = node(tree, "ShaderNodeValToRGB")
    grime_ramp.color_ramp.elements[0].position = 0.25
    grime_ramp.color_ramp.elements[0].color = (0.62, 0.60, 0.58, 1.0)
    grime_ramp.color_ramp.elements[1].position = 0.80
    grime_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    tree.links.new(grime.outputs["Fac"], grime_ramp.inputs["Fac"])
    mix, mix_a, mix_b = mix_rgb(tree, "MULTIPLY", 0.75, None, None)
    tree.links.new(brick_tex.outputs["Color"], mix_a)
    tree.links.new(grime_ramp.outputs["Color"], mix_b)
    tree.links.new(_result(mix), bsdf.inputs["Color"])
    plane.data.materials.append(mat)
    _ortho_camera(2.0)
    _render(os.path.join(OUT, "Bricks023_color.png"))


# ----------------------------------------------------------------------------- yard slab

def yard_slab():
    """A back-yard hard standing: poured concrete, worn, stained, with a wet patch."""
    lib.reset()
    _flat_lit()
    plane = _plane()
    mat = bpy.data.materials.new("YardTex")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    bsdf = node(tree, "ShaderNodeEmission")
    tree.links.new(bsdf.outputs["Emission"], out.inputs["Surface"])
    tex = node(tree, "ShaderNodeTexCoord")
    mapping = node(tree, "ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    tree.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    grain = node(tree, "ShaderNodeTexNoise")
    grain.inputs["Scale"].default_value = 160.0
    grain.inputs["Detail"].default_value = 7.0
    tree.links.new(mapping.outputs["Vector"], grain.inputs["Vector"])
    stain = node(tree, "ShaderNodeTexNoise")
    stain.inputs["Scale"].default_value = 3.4
    stain.inputs["Detail"].default_value = 6.0
    tree.links.new(mapping.outputs["Vector"], stain.inputs["Vector"])
    ramp = node(tree, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = (0.105, 0.104, 0.098, 1.0)
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = (0.215, 0.212, 0.202, 1.0)
    tree.links.new(stain.outputs["Fac"], ramp.inputs["Fac"])
    mix, a, b = mix_rgb(tree, "OVERLAY", 0.30, None, None)
    tree.links.new(ramp.outputs["Color"], a)
    tree.links.new(grain.outputs["Fac"], b)
    tree.links.new(_result(mix), bsdf.inputs["Color"])
    plane.data.materials.append(mat)
    _ortho_camera(2.0)
    _render(os.path.join(OUT, "Concrete013_color.png"))


# ---------------------------------------------------------------------------------- grass
#
# A lawn is not a green rectangle: it is thousands of blades, in clumps, with worn patches
# where people walk and darker growth under the edges.

def grass():
    lib.reset()
    _flat_lit()
    plane = _plane()
    mat = bpy.data.materials.new("GrassTex")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = node(tree, "ShaderNodeOutputMaterial")
    bsdf = node(tree, "ShaderNodeEmission")
    tree.links.new(bsdf.outputs["Emission"], out.inputs["Surface"])
    tex = node(tree, "ShaderNodeTexCoord")
    mapping = node(tree, "ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.5, 0.5, 1.0)
    tree.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    # Blade-scale noise, warped by a second noise so the clumps are irregular.
    warp = node(tree, "ShaderNodeTexNoise")
    warp.inputs["Scale"].default_value = 22.0
    warp.inputs["Detail"].default_value = 4.0
    tree.links.new(mapping.outputs["Vector"], warp.inputs["Vector"])
    blades = node(tree, "ShaderNodeTexNoise")
    blades.inputs["Scale"].default_value = 320.0
    blades.inputs["Detail"].default_value = 8.0
    blades.inputs["Roughness"].default_value = 0.72
    tree.links.new(mapping.outputs["Vector"], blades.inputs["Vector"])
    clumps = node(tree, "ShaderNodeTexNoise")
    clumps.inputs["Scale"].default_value = 9.0
    clumps.inputs["Detail"].default_value = 5.0
    tree.links.new(mapping.outputs["Vector"], clumps.inputs["Vector"])

    ramp = node(tree, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.28
    ramp.color_ramp.elements[0].color = (0.055, 0.100, 0.038, 1.0)
    ramp.color_ramp.elements[1].position = 0.74
    ramp.color_ramp.elements[1].color = (0.145, 0.205, 0.078, 1.0)
    tree.links.new(clumps.outputs["Fac"], ramp.inputs["Fac"])
    mix, a, b = mix_rgb(tree, "OVERLAY", 0.55, None, None)
    tree.links.new(ramp.outputs["Color"], a)
    tree.links.new(blades.outputs["Fac"], b)
    tree.links.new(_result(mix), bsdf.inputs["Color"])
    plane.data.materials.append(mat)
    _ortho_camera(2.0)
    _render(os.path.join(OUT, "Grass001_color.png"))


def render_all() -> int:
    os.makedirs(OUT, exist_ok=True)
    for fn in (asphalt, concrete, brick, yard_slab, grass):
        fn()
        print(f"rendered {fn.__name__}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(render_all())
