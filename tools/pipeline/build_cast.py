#!/usr/bin/env python3
"""Build the named cast — real MakeHuman humanoids, distinct people, not Marcus five times.

WHY THIS EXISTS
The title sequence stood five instances of `marcus_hero.glb` behind the wordmark and called it the cast.
That is not the cast: V1.1 and V10 §01 fix Theo, Nina Okafor ("Switch"), Lila Voss, Mags and Ruiz as specific
people with distinct descriptions, and the title requirement is that the *actual cast* is staged behind the
title. `MARCUS = "res://assets/models/marcus_hero.glb"` repeated five times satisfied neither the letter nor
the spirit, and it was invisible in a screenshot because the figures are deliberately silhouetted.

Every character here comes from the same CC0 MakeHuman/MPFB source system as Marcus
(`build_marcus_makehuman.py`), with a distinct macro build, skin, hair and wardrobe. Nothing is sculpted by
hand and nothing is a primitive proxy.

Cast definitions are data, tied to the canon text, so a future character addition does not mean editing the
build logic. Each entry records WHY its body is what it is, because an undocumented build is how a cast
silently becomes a set of interchangeable grey bodies again.

Usage:
    bash tools/pipeline/build_cast.sh                 # build every missing character
    bash tools/pipeline/build_cast.sh --force         # rebuild all
    bash tools/pipeline/build_cast.sh THEO NINA       # build specific ids

Tools run through tools/pipeline/blender525.sh so the pinned Blender 5.2.5 LTS is used, not whichever
interpreter happens to be first on PATH.
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BUILDER = os.path.join(ROOT, "tools", "pipeline", "build_marcus_makehuman.py")
OUTDIR = os.path.join(ROOT, "game", "assets", "models")

# ---------------------------------------------------------------------------------------------------
# The cast.
#
# age/height/muscle/weight are MPFB macros in 0..1. `height` is the macro, NOT metres.
#
# The first pass set heights from the macro's nominal label and produced a 1.41 m adult woman - a
# child-sized Nina - because the macro is not linear and gender shifts it. The curve was measured on the
# actual exported meshes instead:
#
# Measured on the exported meshes AFTER the ordering defect was fixed (see build_marcus_makehuman.py:
# the combined ethnicity target must be loaded before the individual macros, not after, or height is
# silently ignored):
#
#     male   macro 0.40 -> 1.601 m   0.55 -> 1.694 m   0.58 -> 1.720 m   0.62 -> 1.780 m
#     female macro 0.55 -> 1.460 m   0.70 -> 1.660 m   0.74 -> 1.710 m
#
# Each macro below is chosen from that curve to land on a real adult height, and the result is MEASURED
# after build and asserted against `expect_m`. Marcus measures 1.825 m; the cast is placed relative to
# him deliberately, so the title reads as a group of adults rather than a row of identical figures.
#
# Canon grounding for each entry is in `canon`; it is the sentence the build is answerable to.
# ---------------------------------------------------------------------------------------------------
CAST = {
    "THEO": {
        "name": "Theo",
        "canon": "Marcus's younger brother. Kidnapped after discovering the Blue Ledger... "
                 "Distinct appearance, voice, memory callbacks, captivity behaviours.",
        # Younger and slighter than Marcus (0.40/0.62/0.40): lighter frame, higher voice-carrying
        # presence, and reads as a different person in silhouette.
        "gender": 1.0, "ethnicity": "african", "age": 0.27,
        "expect_m": (1.6, 1.75), "height": 0.58,
        "muscle": 0.42, "weight": 0.33,
        "hair": "short01", "clothes": "male_casualsuit02,shoes03", "eyes": "brownlight",
        # Shares his skin albedo with Marcus by default (one young African male skin exists), so the tone is
        # tinted warmer and lighter to read as a younger brother rather than the same man in a different
        # shirt. Distinct eyes too: every character shipped with identical brown irises.
        "skin_tint": "1.06,1.07,0.99",
        "role": "protagonist's younger brother, captivity and Interlude I6",
    },
    "NINA": {
        "name": "Nina Okafor \u201cSwitch\u201d",
        "canon": "Marcus's Open Line contact and switching specialist. She betrays Marcus in Mission 38.",
        # Female body, compact and light: she is a phone-routing specialist who works indoors and is
        # described as quick rather than strong.
        "gender": 0.0, "ethnicity": "african", "age": 0.31,
        "expect_m": (1.62, 1.78), "height": 0.74,
        "muscle": 0.30, "weight": 0.31,
        "hair": "ponytail01", "clothes": "female_casualsuit01,shoes03", "eyes": "deepblue",
        # Shares her albedo with Mags by default; cooler and slightly deeper so the two women are not the
        # same person at two ages.
        "skin_tint": "0.94,0.96,1.02",
        "role": "Open Line switcher, Interlude I3, Mission 38 betrayal",
    },
    "LILA": {
        "name": "Lila Voss",
        "canon": "Investigative journalist and evidence organiser. She helps establish provenance and "
                 "protect witnesses.",
        # Older than the rest of the young core cast and taller: she is the one who has done this
        # before, and the silhouette should not read as "another young operative".
        "gender": 0.0, "ethnicity": "caucasian", "age": 0.52,
        "expect_m": (1.66, 1.82), "height": 0.59,
        "muscle": 0.33, "weight": 0.40,
        "hair": "bob01", "clothes": "female_elegantsuit01,shoes03", "eyes": "green",
        "skin_tint": "1.02,0.99,0.98",
        "role": "evidence chain, redaction, Interlude I4, Mission 45 witness route",
    },
    "MAGS": {
        # Canon says "her workshop" - Mags is a woman. The original title cast was five Marcuses, so
        # nothing had been built to contradict that; this is the first Mags to exist.
        "name": "Mags",
        "canon": "Workshop owner and Marcus's practical safe contact in Ashfield. Her workshop is a real "
                 "place and a persistent district asset.",
        # Heavier and older: a mechanic who owns a workshop, not a field agent.
        "gender": 0.0, "ethnicity": "african", "age": 0.57,
        "expect_m": (1.55, 1.72), "height": 0.51,
        "muscle": 0.48, "weight": 0.55,
        "hair": "bob02", "clothes": "female_casualsuit02,shoes03", "eyes": "bluegreen",
        # Older and weathered: warmer and deeper than Nina's cool tone from the same base albedo.
        "skin_tint": "1.08,1.00,0.94",
        "role": "Ashfield workshop, property consequence, optional support",
    },
    "RUIZ": {
        "name": "Ruiz",
        "canon": "Driver and boat operator who understands Harbor Row's routes and service infrastructure.",
        # Stocky and squarely built; the build is the one thing that carries across a silhouette when he
        # is standing beside Marcus at the same nominal height.
        "gender": 1.0, "ethnicity": "caucasian", "age": 0.46,
        "expect_m": (1.76, 1.92), "height": 0.52,
        "muscle": 0.55, "weight": 0.58,
        "hair": "short02", "clothes": "male_casualsuit05,shoes03", "eyes": "grey",
        "skin_tint": "0.97,0.99,1.03",
        "role": "boat and vehicle support, Interlude I2, route knowledge",
    },
}


MEASURE = r"""
import bpy, sys
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1])
# Only the character's own meshes. The glTF importer adds an "Icosphere" placeholder for any node it
# cannot map, and including it made a 1.41 m woman measure 2.39 m - the measurement was wrong, not the
# asset, and a wrong measurement is how a child-sized adult gets signed off.
zs = [(o.matrix_world @ v.co).z
      for o in bpy.context.scene.objects
      if o.type == 'MESH' and o.name.startswith('Human')
      for v in o.data.vertices]
print('CASTOR_HEIGHT %.4f' % (max(zs) - min(zs)))
"""


def measure_height(path: str) -> float | None:
    """Import the shipped GLB and measure head-to-sole in metres."""
    proc = subprocess.run(
        ["bash", os.path.join(ROOT, "tools", "pipeline", "blender525.sh"), "--run", "-c", MEASURE, path],
        cwd=ROOT, capture_output=True, text=True)
    for line in (proc.stdout + proc.stderr).splitlines():
        if line.startswith("CASTOR_HEIGHT"):
            return float(line.split()[1])
    return None


def output_name(char_id: str) -> str:
    return "%s_hero.glb" % char_id.lower()


def build(char_id: str, force: bool = False) -> tuple[bool, str]:
    spec = CAST[char_id]
    out = os.path.join(OUTDIR, output_name(char_id))
    if os.path.isfile(out) and not force:
        return True, "exists (use --force to rebuild)"

    args = [
        "bash", os.path.join(ROOT, "tools", "pipeline", "blender525.sh"), "--run", BUILDER, "--",
        "--out", out,
        "--gender", str(spec["gender"]),
        "--ethnicity", spec["ethnicity"],
        "--age", str(spec["age"]),
        "--height", str(spec["height"]),
        "--muscle", str(spec["muscle"]),
        "--weight", str(spec["weight"]),
        "--hair", spec["hair"],
        "--clothes", spec["clothes"],
        "--eyes", spec["eyes"],
        *(["--skin-tint", spec["skin_tint"]] if spec.get("skin_tint") else []),
        "--tag", char_id,
    ]
    proc = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
    log = proc.stdout + proc.stderr
    if proc.returncode != 0 or not os.path.isfile(out):
        tail = "\n".join(log.strip().splitlines()[-6:])
        return False, "build failed\n%s" % tail
    result = [l for l in log.splitlines() if "BUILD RESULT" in l]

    # Measured, not assumed. The height macro is not linear and gender shifts it, so a macro that looks
    # reasonable can still produce a child-sized adult. This is the check that catches it.
    m = measure_height(out)
    lo, hi = spec["expect_m"]
    if m is None:
        return False, "built but height could not be measured"
    if not (lo <= m <= hi):
        return False, "height %.3f m is outside the canon-consistent band %.2f-%.2f m" % (m, lo, hi)
    return True, "%s height=%.3f m" % (result[-1] if result else "built", m)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("ids", nargs="*", help="character ids; default is every missing one")
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    wanted = [i.upper() for i in args.ids] if args.ids else list(CAST)
    unknown = [i for i in wanted if i not in CAST]
    if unknown:
        print("CASTOR FAIL unknown ids: %s (known: %s)" % (", ".join(unknown), ", ".join(CAST)))
        return 1

    os.makedirs(OUTDIR, exist_ok=True)
    failed = 0
    for char_id in wanted:
        ok, detail = build(char_id, args.force)
        status = "ok  " if ok else "FAIL"
        print("CASTOR %s %-5s %s" % (status, char_id, detail))
        if not ok:
            failed += 1
    if failed:
        print("CASTOR RESULT FAIL %d/%d" % (failed, len(wanted)))
        return 1
    print("CASTOR RESULT PASS %d/%d" % (len(wanted), len(wanted)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
