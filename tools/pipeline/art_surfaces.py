"""Procedural surface library for LEVERAGE: CINDER CITY.

The first generation of districts failed visual review for one dominant reason: every surface was a flat
Principled BSDF with a single base colour. A street of flat-coloured boxes reads as flat-coloured boxes no
matter how the geometry is arranged, because nothing on the surface varies at any scale.

This module gives every surface family three things:

  * **Structure at three scales.** A fine noise for material grain (brick, aggregate, weave), a mid-scale
    noise for tonal blotching (damp patches, soot, wear), and a low-frequency noise for large-area drift so
    a wall is not one tone from end to end.
  * **Edge wear.** A geometry pointiness term lifts exposed corners and drops recesses, which is what makes
    masonry read as masonry and metal read as handled.
  * **A wetness floor.** These are night streets after rain. Roughness is not a constant: darker, wetter
    areas go glossy and bright dry areas stay matte, driven by the same noise that drives the colour so the
    two agree instead of fighting.

Everything is node-based and packed into the material by Blender's glTF exporter path only where glTF can
carry it; where it cannot, the material still carries a base colour, roughness and metallic that the
renderer uses directly. Anything that only survives in Blender is used for the offline art-direction
renders, never claimed as an in-engine effect.
"""
from __future__ import annotations

import bpy


# --------------------------------------------------------------------------- node helpers

def _n(nt, kind, x, y, **kw):
    """Create a node and set its inputs in one call, so material definitions stay readable."""
    node = nt.nodes.new(kind)
    node.location = (x, y)
    for k, v in kw.items():
        if k in node.inputs:
            node.inputs[k].default_value = v
    return node


def _link(nt, a, out, b, inp):
    nt.links.new(a.outputs[out], b.inputs[inp])


def make_surface(name, rgba, rough, metal=0.0,
                 noise_scale=28.0, noise_strength=0.35,
                 blotch_scale=3.2, blotch_strength=0.30,
                 wear=0.22, wet=0.0, emission=None, emission_strength=0.0,
                 anisotropy=0.0):
    """One surface family.

    `rgba` is the *lightest* tone of the family; the noise darkens downward from it, which is how real
    weathered surfaces behave. Parameters are per-family rather than per-district so a material's physical
    character (brick vs glass) is independent of the district's colour story.
    """
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for node in list(nt.nodes):
        if node.type not in {"OUTPUT_MATERIAL"}:
            nt.nodes.remove(node)
    out = nt.nodes["Material Output"]
    out.location = (900, 0)
    bsdf = _n(nt, "ShaderNodeBsdfPrincipled", 600, 0)
    _link(nt, bsdf, "BSDF", out, "Surface")

    tex_co = _n(nt, "ShaderNodeTexCoord", -1100, 0)

    # --- three scales of structure -------------------------------------------------
    fine = _n(nt, "ShaderNodeTexNoise", -880, 260)
    fine.inputs["Scale"].default_value = noise_scale
    fine.inputs["Detail"].default_value = 8.0
    fine.inputs["Roughness"].default_value = 0.62
    _link(nt, tex_co, "Object", fine, "Vector")

    blotch = _n(nt, "ShaderNodeTexNoise", -880, 40)
    blotch.inputs["Scale"].default_value = blotch_scale
    blotch.inputs["Detail"].default_value = 5.0
    blotch.inputs["Roughness"].default_value = 0.55
    _link(nt, tex_co, "Object", blotch, "Vector")

    coarse = _n(nt, "ShaderNodeTexNoise", -880, -180)
    coarse.inputs["Scale"].default_value = 0.45
    coarse.inputs["Detail"].default_value = 2.0
    _link(nt, tex_co, "Object", coarse, "Vector")

    # Combine the scales into one 0..1 mask: coarse drift, then blotching, then grain.
    mix_a = _n(nt, "ShaderNodeMix", -620, 120)
    mix_a.data_type = "FLOAT"
    mix_a.inputs[0].default_value = 0.55
    _link(nt, blotch, "Fac", mix_a, 2)
    _link(nt, coarse, "Fac", mix_a, 3)

    mix_b = _n(nt, "ShaderNodeMix", -440, 60)
    mix_b.data_type = "FLOAT"
    mix_b.inputs[0].default_value = 0.35
    _link(nt, mix_a, 0, mix_b, 2)
    _link(nt, fine, "Fac", mix_b, 3)

    # Edge wear from geometry pointiness: convex edges lift, cavities darken.
    geo = _n(nt, "ShaderNodeNewGeometry", -880, -420)
    ramp = _n(nt, "ShaderNodeValToRGB", -700, -420)
    ramp.color_ramp.elements[0].position = 0.42
    ramp.color_ramp.elements[1].position = 0.58
    _link(nt, geo, "Pointiness", ramp, "Fac")
    wear_mix = _n(nt, "ShaderNodeMix", -300, -240)
    wear_mix.data_type = "FLOAT"
    wear_mix.inputs[0].default_value = wear
    _link(nt, ramp, "Color", wear_mix, 2)
    _link(nt, mix_b, 0, wear_mix, 3)

    # --- base colour ---------------------------------------------------------------
    # Darken the family colour by the mask. A wall then runs from its nominal tone down into damp shadow
    # instead of being one flat value across the whole facade.
    dark = [max(0.0, rgba[0] * (1.0 - noise_strength - blotch_strength)),
            max(0.0, rgba[1] * (1.0 - noise_strength - blotch_strength)),
            max(0.0, rgba[2] * (1.0 - noise_strength - blotch_strength)), 1.0]
    ramp_col = _n(nt, "ShaderNodeValToRGB", -80, 200)
    ramp_col.color_ramp.elements[0].position = 0.18
    ramp_col.color_ramp.elements[0].color = (dark[0], dark[1], dark[2], 1.0)
    ramp_col.color_ramp.elements[1].position = 0.82
    ramp_col.color_ramp.elements[1].color = (rgba[0], rgba[1], rgba[2], 1.0)
    _link(nt, wear_mix, 0, ramp_col, "Fac")
    _link(nt, ramp_col, "Color", bsdf, "Base Color")

    # --- roughness -----------------------------------------------------------------
    # Wet patches are glossy: where the mask is low (damp, shaded, pooled) roughness drops hard.
    r_hi = _n(nt, "ShaderNodeMath", 120, -60)
    r_hi.operation = "MULTIPLY_ADD"
    r_hi.inputs[1].default_value = 0.55
    r_hi.inputs[2].default_value = max(0.04, rough - 0.55 * 0.5)
    rough_map = _n(nt, "ShaderNodeMapRange", 320, -60)
    rough_map.inputs["To Min"].default_value = max(0.03, rough - wet * 0.55)
    rough_map.inputs["To Max"].default_value = min(1.0, rough + 0.08)
    _link(nt, wear_mix, 0, rough_map, "Value")
    _link(nt, rough_map, "Result", bsdf, "Roughness")

    # --- normal detail -------------------------------------------------------------
    # A bump from the fine noise gives brick and aggregate a surface. This is Blender-side shading detail;
    # glTF carries it only where it is baked, so it is not claimed as shipped geometry.
    bump = _n(nt, "ShaderNodeBump", 320, -300)
    bump.inputs["Strength"].default_value = 0.30 if wear > 0.15 else 0.12
    bump.inputs["Distance"].default_value = 0.02
    _link(nt, fine, "Fac", bump, "Height")
    _link(nt, bump, "Normal", bsdf, "Normal")

    bsdf.inputs["Metallic"].default_value = metal
    if anisotropy > 0.0 and "Anisotropic" in bsdf.inputs:
        bsdf.inputs["Anisotropic"].default_value = anisotropy
    if emission is not None:
        # Hue-preserving, capped emission.
        #
        # The palettes author a saturated signage colour AND a strength of 3.2-12.0. Blender multiplies them:
        # Neon's (1.00, 0.26, 0.70) at strength 9 becomes 9.0 / 2.34 / 6.3. Every channel saturates, ACES maps
        # all three to white, and the district loses its colour even though the palette hue was correct. Neon
        # rendered as rows of pure-white bars (p99 = 253 on a frame whose mean was 61) with no hue at all.
        #
        # Emission is therefore split the way glTF intends: the FACTOR carries normalised hue (peak exactly 1.0)
        # and the STRENGTH carries brightness, capped at a value the grade can still resolve colour in. 2.2 keeps
        # signage clearly brighter than its surroundings without clipping the weaker channels to white, which is
        # what destroyed the hue at 4.0 and above.
        peak = max(emission[0], emission[1], emission[2], 1e-6)
        strength = min(MAX_EMISSION, max(0.0, float(emission_strength)))
        col = (emission[0] / peak, emission[1] / peak, emission[2] / peak)
        bsdf.inputs["Emission Color"].default_value = (col[0], col[1], col[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return m


# Brightest emission the ACES grade can resolve without clipping every channel to white.
MAX_EMISSION = 2.2


# --------------------------------------------------------------------------- family table

# Physical character per family: noise scales, wear, wetness, metallic override. Colour, roughness and
# emission come from the district; this table is what makes brick behave like brick in every district.
def _family_params(key):
    return {
        "brick_a": dict(noise_scale=42.0, noise_strength=0.30, blotch_scale=2.4, blotch_strength=0.34,
                        wear=0.26, wet=0.35),
        "brick_b": dict(noise_scale=42.0, noise_strength=0.30, blotch_scale=2.4, blotch_strength=0.34,
                        wear=0.26, wet=0.35),
        "brick_c": dict(noise_scale=42.0, noise_strength=0.30, blotch_scale=2.4, blotch_strength=0.34,
                        wear=0.26, wet=0.35),
        "concrete": dict(noise_scale=60.0, noise_strength=0.16, blotch_scale=1.6, blotch_strength=0.24,
                         wear=0.14, wet=0.45),
        "render": dict(noise_scale=75.0, noise_strength=0.14, blotch_scale=2.0, blotch_strength=0.20,
                       wear=0.12, wet=0.40),
        "metal": dict(noise_scale=90.0, noise_strength=0.18, blotch_scale=4.0, blotch_strength=0.26,
                      wear=0.20, wet=0.25, anisotropy=0.4),
        "rust": dict(noise_scale=55.0, noise_strength=0.42, blotch_scale=5.0, blotch_strength=0.38,
                     wear=0.30, wet=0.15),
        "glass": dict(noise_scale=12.0, noise_strength=0.05, blotch_scale=1.0, blotch_strength=0.06,
                      wear=0.05, wet=1.0),
        "wood": dict(noise_scale=70.0, noise_strength=0.34, blotch_scale=3.0, blotch_strength=0.28,
                     wear=0.18, wet=0.20),
        "road": dict(noise_scale=110.0, noise_strength=0.12, blotch_scale=1.2, blotch_strength=0.28,
                     wear=0.06, wet=0.85),
        "kerb": dict(noise_scale=65.0, noise_strength=0.22, blotch_scale=2.0, blotch_strength=0.20,
                     wear=0.24, wet=0.55),
        "pavement": dict(noise_scale=85.0, noise_strength=0.20, blotch_scale=2.6, blotch_strength=0.24,
                         wear=0.20, wet=0.60),
        "paint": dict(noise_scale=120.0, noise_strength=0.30, blotch_scale=6.0, blotch_strength=0.34,
                      wear=0.30, wet=0.10),
        "tarp": dict(noise_scale=130.0, noise_strength=0.28, blotch_scale=7.0, blotch_strength=0.26,
                     wear=0.10, wet=0.20),
        "interior_wall": dict(noise_scale=45.0, noise_strength=0.18, blotch_scale=2.0, blotch_strength=0.18,
                              wear=0.10, wet=0.10),
        "interior_floor": dict(noise_scale=45.0, noise_strength=0.18, blotch_scale=2.0,
                               blotch_strength=0.18, wear=0.10, wet=0.10),
        "ceiling": dict(noise_scale=45.0, noise_strength=0.18, blotch_scale=2.0, blotch_strength=0.18,
                        wear=0.10, wet=0.10),
        "lit": dict(noise_scale=8.0, noise_strength=0.04, blotch_scale=1.0, blotch_strength=0.04,
                    wear=0.0, wet=0.0),
    }.get(key, dict(noise_scale=40.0, noise_strength=0.20, blotch_scale=3.0, blotch_strength=0.22,
                    wear=0.15, wet=0.25))


def _default_metal(key, spec):
    if key == "metal":
        return spec.get("metal", 0.85)
    if key == "rust":
        return 0.15
    return spec.get("metal", 0.0)


def surface_for(key, spec):
    """Builds one surface family from a district colour spec.

    Split out of surface_table so callers that need materials lazily (the district generator calls its
    palette accessor inside each job, after clearing the file) can create exactly the surface asked for.
    """
    params = _family_params(key)
    emission = spec.get("emission")
    strength = spec.get("emission_strength", 3.0)
    return make_surface(spec["name"], spec["rgba"], spec["rough"], _default_metal(key, spec),
                        emission=emission, emission_strength=strength, **params)


def surface_table(district_colours):
    """Builds the full surface library for one district.

    `district_colours` holds the district's colour story keyed by family. The *physical* families below are
    the same in every district - brick is brick - but their colour, roughness and wetness come from the
    district, so Harbor Row's metal is salt-bleached while Foundry's is soot-black. That separation is what
    stops six districts from being six recolours of one material set.
    """
    return {key: surface_for(key, spec) for key, spec in district_colours.items()}
