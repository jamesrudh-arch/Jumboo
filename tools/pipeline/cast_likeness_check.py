#!/usr/bin/env python3
"""Assert every character in the cast is visually a different person.

WHY THIS EXISTS
A character is not finished because a GLB exists. The directive is explicit that five MakeHuman models are not
five characters, and the failure mode is quiet: MPFB ships ONE albedo per ethnicity+sex+age band, so building
two young African male characters without intervention produces byte-identical skin. Measured on the shipped
cast before this check existed:

    marcus + theo  both carried young_darkskinned_male_diffuse.png  sha256 e3f0dbb634...
    nina  + mags  both carried young_darkskinned_female_diffuse.png sha256 96aa4a96...
    all six       carried the SAME iris texture

That is two brothers who are the same man, and a cast that shares one pair of eyes.

WHAT IS CHECKED, AND WHAT IS DELIBERATELY NOT
Identity-bearing materials - skin, hair, eyes - must differ between every pair of characters.
Anatomically interchangeable parts (tongue, teeth, shoes) are shared by design: two adults can own the same
brand of boot. Flagging those would train people to ignore the check.

A skin tone can be distinct either by a different texture or by a different baseColorFactor multiplier, which
is how glTF expresses a tint. Both count, because both change the rendered person.

Usage:
    python3 tools/pipeline/cast_likeness_check.py            # report
    python3 tools/pipeline/cast_likeness_check.py --check    # exit non-zero on a collision
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MODELS = os.path.join(ROOT, "game", "assets", "models")

CAST = ["marcus", "theo", "nina", "lila", "mags", "ruiz"]

# Materials that carry identity. A collision here means two characters are the same person.
IDENTITY = {
    "M_skin": "skin",
    "M_iris": "eyes",
}
# Hair materials are named after the asset (M_afro01, M_short01, M_bob01...), so match by prefix.
HAIR_PREFIX = "M_"
ANATOMY = {"M_tongue01", "Human.teeth_base", "M_shoes03", "M_eyelashes01", "M_eyebrow001"}


def read_glb(path: str):
    with open(path, "rb") as fh:
        head = fh.read(12)
        if head[:4] != b"glTF":
            raise SystemExit(f"not a GLB: {path}")
        jlen, _ = struct.unpack("<II", fh.read(8))
        doc = json.loads(fh.read(jlen))
        blen, _ = struct.unpack("<II", fh.read(8))
        return doc, fh.read(blen)


def material_fingerprint(doc: dict, bin_chunk: bytes, mat: dict) -> str:
    """A fingerprint that is the same iff the material renders the same.

    Two things determine that: the base-colour texture bytes, and the baseColorFactor multiplier. Both are
    included, so a character distinguished only by a tint is correctly seen as distinct.
    """
    pbr = mat.get("pbrMetallicRoughness", {})
    parts = [repr(mat.get("name"))]
    tex = pbr.get("baseColorTexture")
    if tex is not None:
        try:
            img = doc["images"][doc["textures"][tex["index"]]["source"]]
            if "bufferView" in img:
                bv = doc["bufferViews"][img["bufferView"]]
                off = bv.get("byteOffset", 0)
                parts.append(hashlib.sha256(bin_chunk[off:off + bv["byteLength"]]).hexdigest())
            else:
                parts.append(str(img.get("uri")))
        except (KeyError, IndexError):
            parts.append("tex-unresolved")
    else:
        parts.append("no-texture")
    parts.append(repr(pbr.get("baseColorFactor")))
    return hashlib.sha256("|".join(parts).encode()).hexdigest()[:12]


def classify(mat_name: str) -> str | None:
    if mat_name in ANATOMY:
        return None
    if mat_name in IDENTITY:
        return IDENTITY[mat_name]
    low = mat_name.lower()
    for h in ("afro", "short", "bob", "ponytail", "hair"):
        if h in low:
            return "hair"
    return None


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    table: dict[str, dict[str, str]] = {}
    missing = []
    for cid in CAST:
        path = os.path.join(MODELS, f"{cid}_hero.glb")
        if not os.path.isfile(path):
            missing.append(cid)
            continue
        doc, bin_chunk = read_glb(path)
        row = {}
        for mat in doc.get("materials", []):
            kind = classify(mat.get("name", ""))
            if kind:
                row[kind] = material_fingerprint(doc, bin_chunk, mat)
        table[cid] = row

    if missing:
        print(f"LIKENESS FAIL: no GLB for {missing}")
        return 1

    kinds = ["skin", "hair", "eyes"]
    print(f"{'character':<10} " + " ".join(f"{k:>14}" for k in kinds))
    for cid in CAST:
        print(f"{cid:<10} " + " ".join(f"{table[cid].get(k, '-'):>14}" for k in kinds))

    collisions = []
    for k in kinds:
        seen: dict[str, list[str]] = {}
        for cid in CAST:
            fp = table[cid].get(k)
            if fp:
                seen.setdefault(fp, []).append(cid)
        for fp, who in seen.items():
            if len(who) > 1:
                collisions.append((k, who, fp))

    if collisions:
        print()
        for k, who, fp in collisions:
            print(f"LIKENESS FAIL {k}: {', '.join(who)} share {fp} - they are the same person in that respect")
        return 1 if args.check else 0

    print(f"LIKENESS PASS {len(CAST)} characters, {len(kinds)} identity materials each, all distinct")
    return 0


if __name__ == "__main__":
    sys.exit(main())
