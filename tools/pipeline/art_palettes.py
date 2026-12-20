"""District colour stories for LEVERAGE: CINDER CITY.

Each district is a different *place*, and the colour story is the first thing a player reads about it. These
are not recolours of one palette: each entry describes a different light source, a different building
material, and a different time of night. The physical surface families (brick, metal, glass, concrete) are
shared, but their tone, roughness, wetness and emission all come from here.

The rule used throughout: **light colour and building colour are chosen to contrast, not to match.** A
sodium-orange district under sodium-orange light reads as one brown smear; the same buildings under cold
blue moonlight with orange practicals reads as a street. That is the single biggest difference between the
first generation of these districts and this one.

Sources of the visual intent, stated so the art direction can be argued with:
  * Ashfield        - West African informal density: render-over-brick, burglar bars, corrugated roofs,
                      a single sodium lamp per corner, everything wet.
  * Harbor Row      - container terminals and timber wharves: salt-bleached steel, mercury-vapour blue.
  * Neon Mile       - commercial strip: dark glass, saturated magenta/cyan signage, clean reflective asphalt.
  * Hollows         - institutional housing blocks: stained pale concrete, dead windows, amber stairwells.
  * Foundry         - heavy industry: soot, molten spill light, iron oxide, steam.
  * Crown Square    - corporate core: cold white LED, mirrored glass, brutal clean geometry, no clutter.
"""
from __future__ import annotations


def rgba(r, g, b, a=1.0):
    return (r, g, b, a)


def story(name, colour, rough, metal=0.0):
    return {"name": name, "rgba": colour, "rough": rough, "metal": metal}


# --------------------------------------------------------------------------- districts

DISTRICTS = {
    # Ashfield: poor, wet, warm lamps against cold sky. Brick read warm so the cold moonlight separates.
    "ashfield": {
        "light_colour": (0.42, 0.55, 0.86),      # cold moonlight
        "light_energy": 0.30,
        "ambient": (0.16, 0.20, 0.30),
        "ambient_energy": 0.55,
        "fog": (0.055, 0.070, 0.105),
        "fog_density": 0.020,
        "practical": (1.00, 0.62, 0.26),          # sodium lamp
        "practical_energy": 26.0,
        "exposure": 1.05,
        "colours": {
            "road":     story("ash_road", rgba(0.070, 0.070, 0.075), 0.40),
            "kerb":     story("ash_kerb", rgba(0.36, 0.35, 0.32), 0.72),
            "pavement": story("ash_pave", rgba(0.30, 0.285, 0.26), 0.68),
            "brick_a":  story("ash_brick_a", rgba(0.42, 0.20, 0.13), 0.88),
            "brick_b":  story("ash_brick_b", rgba(0.33, 0.17, 0.115), 0.90),
            "brick_c":  story("ash_brick_c", rgba(0.50, 0.29, 0.19), 0.86),
            "render":   story("ash_render", rgba(0.52, 0.47, 0.40), 0.86),
            "concrete": story("ash_concrete", rgba(0.42, 0.40, 0.37), 0.88),
            "metal":    story("ash_metal", rgba(0.34, 0.36, 0.38), 0.48, 0.85),
            "rust":     story("ash_rust", rgba(0.36, 0.17, 0.10), 0.82, 0.10),
            "glass":    story("ash_glass", rgba(0.10, 0.13, 0.17), 0.10),
            "wood":     story("ash_wood", rgba(0.26, 0.18, 0.11), 0.84),
            "paint":    story("ash_paint", rgba(0.68, 0.66, 0.58), 0.72),
            "tarp":     story("ash_tarp", rgba(0.13, 0.17, 0.21), 0.90),
            "interior_wall": story("ash_iwall", rgba(0.38, 0.35, 0.31), 0.90),
            "interior_floor": story("ash_ifloor", rgba(0.21, 0.17, 0.13), 0.82),
            "ceiling":  story("ash_ceil", rgba(0.44, 0.42, 0.38), 0.92),
            "leaf":     story("ash_leaf", rgba(0.16, 0.24, 0.12), 0.86),
            "lit":      {"name": "ash_lit", "rgba": (1.0, 0.72, 0.38), "rough": 0.5,
                         "emission": (1.0, 0.62, 0.26), "emission_strength": 4.5},
        },
    },

    # Harbor Row: mercury-vapour blue over salt-white steel. Everything is cold except the water.
    "harbor": {
        "light_colour": (0.46, 0.62, 0.92),
        "light_energy": 0.34,
        "ambient": (0.14, 0.20, 0.28),
        "ambient_energy": 0.60,
        "fog": (0.060, 0.085, 0.110),
        "fog_density": 0.030,
        "practical": (0.62, 0.84, 1.00),          # mercury vapour
        "practical_energy": 22.0,
        "exposure": 0.98,
        "colours": {
            "road":     story("har_road", rgba(0.060, 0.068, 0.076), 0.34),
            "kerb":     story("har_kerb", rgba(0.46, 0.48, 0.48), 0.62),
            "pavement": story("har_pave", rgba(0.38, 0.40, 0.40), 0.58),
            "brick_a":  story("har_brick_a", rgba(0.34, 0.40, 0.44), 0.78),
            "brick_b":  story("har_brick_b", rgba(0.27, 0.32, 0.36), 0.80),
            "brick_c":  story("har_brick_c", rgba(0.42, 0.47, 0.50), 0.76),
            "render":   story("har_render", rgba(0.58, 0.61, 0.62), 0.66),
            "concrete": story("har_concrete", rgba(0.44, 0.47, 0.48), 0.80),
            "metal":    story("har_metal", rgba(0.56, 0.60, 0.63), 0.34, 0.92),
            "rust":     story("har_rust", rgba(0.44, 0.26, 0.15), 0.78, 0.10),
            "glass":    story("har_glass", rgba(0.10, 0.16, 0.22), 0.08),
            "wood":     story("har_wood", rgba(0.30, 0.24, 0.17), 0.80),
            "paint":    story("har_paint", rgba(0.74, 0.78, 0.80), 0.55),
            "tarp":     story("har_tarp", rgba(0.12, 0.18, 0.24), 0.86),
            "interior_wall": story("har_iwall", rgba(0.40, 0.43, 0.44), 0.88),
            "interior_floor": story("har_ifloor", rgba(0.24, 0.22, 0.19), 0.78),
            "ceiling":  story("har_ceil", rgba(0.50, 0.52, 0.52), 0.90),
            "leaf":     story("har_leaf", rgba(0.14, 0.19, 0.13), 0.88),
            "lit":      {"name": "har_lit", "rgba": (0.78, 0.92, 1.0), "rough": 0.5,
                         "emission": (0.62, 0.86, 1.0), "emission_strength": 5.5},
        },
    },

    # Neon Mile: the only district where the buildings themselves are the light. Saturated signage over
    # near-black glass, so the strip is read by colour rather than by form.
    "neon": {
        "light_colour": (0.52, 0.44, 0.78),
        "light_energy": 0.22,
        "ambient": (0.18, 0.12, 0.26),
        "ambient_energy": 0.50,
        "fog": (0.085, 0.045, 0.115),
        "fog_density": 0.034,
        "practical": (1.00, 0.30, 0.72),          # magenta signage wash
        "practical_energy": 30.0,
        "exposure": 1.10,
        "colours": {
            "road":     story("neo_road", rgba(0.055, 0.050, 0.070), 0.22),
            "kerb":     story("neo_kerb", rgba(0.44, 0.42, 0.50), 0.54),
            "pavement": story("neo_pave", rgba(0.34, 0.32, 0.40), 0.48),
            "brick_a":  story("neo_brick_a", rgba(0.22, 0.18, 0.30), 0.66),
            "brick_b":  story("neo_brick_b", rgba(0.16, 0.14, 0.24), 0.70),
            "brick_c":  story("neo_brick_c", rgba(0.30, 0.24, 0.40), 0.62),
            "render":   story("neo_render", rgba(0.30, 0.26, 0.38), 0.58),
            "concrete": story("neo_concrete", rgba(0.34, 0.31, 0.42), 0.62),
            "metal":    story("neo_metal", rgba(0.48, 0.46, 0.55), 0.26, 0.90),
            "rust":     story("neo_rust", rgba(0.40, 0.18, 0.26), 0.70, 0.10),
            "glass":    story("neo_glass", rgba(0.07, 0.05, 0.13), 0.05),
            "wood":     story("neo_wood", rgba(0.24, 0.18, 0.24), 0.72),
            "paint":    story("neo_paint", rgba(0.82, 0.80, 0.88), 0.45),
            "tarp":     story("neo_tarp", rgba(0.16, 0.10, 0.22), 0.80),
            "interior_wall": story("neo_iwall", rgba(0.32, 0.28, 0.38), 0.72),
            "interior_floor": story("neo_ifloor", rgba(0.20, 0.16, 0.24), 0.55),
            "ceiling":  story("neo_ceil", rgba(0.38, 0.34, 0.44), 0.70),
            "leaf":     story("neo_leaf", rgba(0.15, 0.22, 0.14), 0.84),
            "lit":      {"name": "neo_lit", "rgba": (1.0, 0.34, 0.78), "rough": 0.5,
                         "emission": (1.0, 0.26, 0.70), "emission_strength": 9.0},
        },
    },

    # Hollows: institutional housing. Pale stained concrete, no colour anywhere, amber stairwells.
    "hollows": {
        "light_colour": (0.58, 0.52, 0.40),
        "light_energy": 0.24,
        "ambient": (0.20, 0.18, 0.14),
        "ambient_energy": 0.48,
        "fog": (0.075, 0.070, 0.060),
        "fog_density": 0.022,
        "practical": (1.00, 0.66, 0.28),
        "practical_energy": 16.0,
        "exposure": 0.94,
        "colours": {
            "road":     story("hol_road", rgba(0.070, 0.066, 0.060), 0.46),
            "kerb":     story("hol_kerb", rgba(0.40, 0.38, 0.34), 0.78),
            "pavement": story("hol_pave", rgba(0.34, 0.32, 0.29), 0.76),
            "brick_a":  story("hol_brick_a", rgba(0.38, 0.36, 0.31), 0.86),
            "brick_b":  story("hol_brick_b", rgba(0.31, 0.30, 0.26), 0.88),
            "brick_c":  story("hol_brick_c", rgba(0.44, 0.42, 0.36), 0.84),
            "render":   story("hol_render", rgba(0.50, 0.48, 0.42), 0.82),
            "concrete": story("hol_concrete", rgba(0.46, 0.44, 0.39), 0.84),
            "metal":    story("hol_metal", rgba(0.30, 0.30, 0.29), 0.62, 0.70),
            "rust":     story("hol_rust", rgba(0.38, 0.22, 0.12), 0.86, 0.05),
            "glass":    story("hol_glass", rgba(0.09, 0.09, 0.08), 0.18),
            "wood":     story("hol_wood", rgba(0.28, 0.22, 0.15), 0.88),
            "paint":    story("hol_paint", rgba(0.60, 0.58, 0.50), 0.80),
            "tarp":     story("hol_tarp", rgba(0.16, 0.16, 0.14), 0.92),
            "interior_wall": story("hol_iwall", rgba(0.42, 0.40, 0.35), 0.88),
            "interior_floor": story("hol_ifloor", rgba(0.24, 0.21, 0.17), 0.80),
            "ceiling":  story("hol_ceil", rgba(0.46, 0.44, 0.38), 0.90),
            "leaf":     story("hol_leaf", rgba(0.12, 0.20, 0.11), 0.90),
            "lit":      {"name": "hol_lit", "rgba": (1.0, 0.74, 0.34), "rough": 0.5,
                         "emission": (1.0, 0.66, 0.28), "emission_strength": 3.2},
        },
    },

    # Foundry: soot-black iron, brick, and the only warm light source in the city that is not a lamp.
    "foundry": {
        "light_colour": (0.66, 0.46, 0.34),
        "light_energy": 0.20,
        "ambient": (0.22, 0.14, 0.10),
        "ambient_energy": 0.44,
        "fog": (0.090, 0.060, 0.045),
        "fog_density": 0.042,
        "practical": (1.00, 0.42, 0.12),          # molten spill
        "practical_energy": 34.0,
        "exposure": 0.96,
        "colours": {
            "road":     story("fou_road", rgba(0.062, 0.055, 0.048), 0.44),
            "kerb":     story("fou_kerb", rgba(0.32, 0.29, 0.25), 0.76),
            "pavement": story("fou_pave", rgba(0.27, 0.24, 0.21), 0.74),
            "brick_a":  story("fou_brick_a", rgba(0.34, 0.18, 0.12), 0.88),
            "brick_b":  story("fou_brick_b", rgba(0.26, 0.14, 0.10), 0.90),
            "brick_c":  story("fou_brick_c", rgba(0.41, 0.24, 0.15), 0.86),
            "render":   story("fou_render", rgba(0.35, 0.32, 0.28), 0.88),
            "concrete": story("fou_concrete", rgba(0.33, 0.30, 0.27), 0.90),
            "metal":    story("fou_metal", rgba(0.26, 0.25, 0.24), 0.52, 0.88),
            "rust":     story("fou_rust", rgba(0.44, 0.20, 0.09), 0.84, 0.10),
            "glass":    story("fou_glass", rgba(0.10, 0.09, 0.08), 0.14),
            "wood":     story("fou_wood", rgba(0.24, 0.18, 0.12), 0.86),
            "paint":    story("fou_paint", rgba(0.58, 0.54, 0.46), 0.78),
            "tarp":     story("fou_tarp", rgba(0.14, 0.12, 0.10), 0.90),
            "interior_wall": story("fou_iwall", rgba(0.30, 0.27, 0.24), 0.90),
            "interior_floor": story("fou_ifloor", rgba(0.20, 0.17, 0.14), 0.86),
            "ceiling":  story("fou_ceil", rgba(0.34, 0.31, 0.28), 0.92),
            "leaf":     story("fou_leaf", rgba(0.17, 0.21, 0.13), 0.88),
            "lit":      {"name": "fou_lit", "rgba": (1.0, 0.48, 0.16), "rough": 0.5,
                         "emission": (1.0, 0.42, 0.12), "emission_strength": 12.0},
        },
    },

    # Crown Square: cold white LED, mirror glass, and nothing on the street that is not maintained.
    "crown": {
        "light_colour": (0.72, 0.80, 0.94),
        "light_energy": 0.46,
        "ambient": (0.22, 0.26, 0.34),
        "ambient_energy": 0.52,
        "fog": (0.070, 0.080, 0.100),
        "fog_density": 0.012,
        "practical": (0.86, 0.94, 1.00),          # cold LED
        "practical_energy": 20.0,
        "exposure": 1.00,
        "colours": {
            "road":     story("cro_road", rgba(0.075, 0.078, 0.085), 0.28),
            "kerb":     story("cro_kerb", rgba(0.56, 0.58, 0.60), 0.50),
            "pavement": story("cro_pave", rgba(0.48, 0.50, 0.52), 0.44),
            "brick_a":  story("cro_brick_a", rgba(0.46, 0.50, 0.56), 0.54),
            "brick_b":  story("cro_brick_b", rgba(0.38, 0.42, 0.48), 0.58),
            "brick_c":  story("cro_brick_c", rgba(0.54, 0.58, 0.64), 0.50),
            "render":   story("cro_render", rgba(0.68, 0.71, 0.75), 0.46),
            "concrete": story("cro_concrete", rgba(0.58, 0.61, 0.64), 0.52),
            "metal":    story("cro_metal", rgba(0.72, 0.75, 0.79), 0.18, 0.95),
            "rust":     story("cro_rust", rgba(0.40, 0.32, 0.26), 0.60, 0.20),
            "glass":    story("cro_glass", rgba(0.06, 0.09, 0.13), 0.04),
            "wood":     story("cro_wood", rgba(0.30, 0.26, 0.22), 0.62),
            "paint":    story("cro_paint", rgba(0.90, 0.92, 0.94), 0.40),
            "tarp":     story("cro_tarp", rgba(0.18, 0.20, 0.24), 0.70),
            "interior_wall": story("cro_iwall", rgba(0.62, 0.64, 0.66), 0.60),
            "interior_floor": story("cro_ifloor", rgba(0.38, 0.38, 0.38), 0.42),
            "ceiling":  story("cro_ceil", rgba(0.70, 0.72, 0.74), 0.58),
            "leaf":     story("cro_leaf", rgba(0.18, 0.25, 0.15), 0.82),
            "lit":      {"name": "cro_lit", "rgba": (0.88, 0.96, 1.0), "rough": 0.5,
                         "emission": (0.86, 0.94, 1.0), "emission_strength": 6.0},
        },
    },
}


def get(district: str) -> dict:
    if district not in DISTRICTS:
        raise SystemExit(f"no colour story for district '{district}'")
    return DISTRICTS[district]


def names(district: str) -> dict:
    """Colour-story key -> material name, for the generator and for the registers."""
    return {k: v["name"] for k, v in get(district)["colours"].items()}
