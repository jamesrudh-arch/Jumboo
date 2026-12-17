#!/usr/bin/env python3
"""Peak-normalise emissive materials inside an existing GLB, in place.

Why this exists
---------------
The district palettes author a saturated signage colour and, separately, an emission strength:

    Neon  "lit": rgba (0.95, 0.35, 0.72)   emission (1.00, 0.26, 0.70)   strength 9.0

Blender multiplies the two, so the exported material carried
`emissiveFactor [1, 0.26, 0.7]` with `KHR_materials_emissive_strength = 4`. That resolves to
4.00 / 1.04 / 2.80: every channel above 1.0. ACES tonemapping then maps all three to white. Neon
rendered as rows of pure-white bars with no hue (measured p99 = 253 on a frame whose mean was 61),
even though the hue in the palette was correct the whole time.

Peak-normalising keeps the authored HUE and the authored brightness relative to other surfaces,
while making the brightest channel equal the strength instead of `max(channel) * strength`. After
this the sign is magenta and still emissive.

Why patch the GLB rather than rebuild it
----------------------------------------
The districts were generated with Blender 5.2.5 LTS; this environment provisions bpy 4.2.0.
Re-running the generator to change one material field would re-export every mesh through a
different Blender and risk silently changing geometry, UVs and vertex counts - invalidating the
provenance manifest, the district surface gate and the block/vertex census that all currently pass.
Editing the material record is the smallest change that fixes the defect.

The generator itself (`art_surfaces.py`) is fixed too, so a future full regeneration is correct by
construction; this tool brings the already-shipped assets in line without regenerating them.

Usage:
    python3 tools/pipeline/normalise_emission.py --check  game/assets/models/*_buildings.glb
    python3 tools/pipeline/normalise_emission.py --apply  game/assets/models/*_buildings.glb
"""

from __future__ import annotations

import argparse
import json
import struct
import sys

GLB_MAGIC = 0x46546C67          # "glTF"
CHUNK_JSON = 0x4E4F534A         # "JSON"
CHUNK_BIN = 0x004E4942          # "BIN\0"
EMISSIVE_STRENGTH = "KHR_materials_emissive_strength"

# Brightest emission the ACES grade can resolve without clipping every channel to white. Must match
# art_surfaces.MAX_EMISSION. At 4.0 the weaker channels already saturate and the hue reads as white,
# which is exactly the Neon defect; 2.2 keeps colour legible while still reading as signage.
MAX_EMISSION = 2.2


def read_glb(path):
    """Return (document, [(chunk_type, payload), ...])."""
    with open(path, "rb") as fh:
        data = fh.read()
    magic, version, total = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC:
        raise ValueError("not a GLB: %s" % path)
    if version != 2:
        raise ValueError("unsupported GLB version %d in %s" % (version, path))
    if total != len(data):
        raise ValueError("GLB length header %d != actual %d in %s" % (total, len(data), path))
    off = 12
    chunks = []
    doc = None
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        payload = data[off + 8: off + 8 + clen]
        chunks.append((ctype, payload))
        if ctype == CHUNK_JSON:
            doc = json.loads(payload.decode("utf-8"))
        off += 8 + clen
    if doc is None:
        raise ValueError("no JSON chunk in %s" % path)
    return doc, chunks


def write_glb(path, doc, chunks):
    """Rewrite the GLB, replacing the JSON chunk and padding it to the 4-byte boundary."""
    raw = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    pad = (4 - len(raw) % 4) % 4
    raw += b" " * pad                       # JSON chunk pads with spaces
    out = [(CHUNK_JSON, raw)]
    for ctype, payload in chunks:
        if ctype == CHUNK_JSON:
            continue
        p = payload
        if ctype == CHUNK_BIN:
            bpad = (4 - len(p) % 4) % 4
            p = p + b"\x00" * bpad          # BIN chunk pads with zeroes
        out.append((ctype, p))
    total = 12 + sum(8 + len(p) for _t, p in out)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", GLB_MAGIC, 2, total))
        for ctype, payload in out:
            fh.write(struct.pack("<II", len(payload), ctype))
            fh.write(payload)


def normalise(doc):
    """Rewrite every emissive material to hue-normalised, strength-capped form."""
    changes = []
    for mat in doc.get("materials", []):
        ef = mat.get("emissiveFactor")
        if not ef or not any(v > 0 for v in ef):
            continue
        ext = mat.get("extensions", {})
        strength = 1.0
        if EMISSIVE_STRENGTH in ext:
            strength = float(ext[EMISSIVE_STRENGTH].get("emissiveStrength", 1.0))
        # glTF resolves emission as factor * strength, so this is what the tonemapper actually receives.
        resolved = [v * strength for v in ef]
        peak = max(ef)
        # Split the way glTF intends: factor carries normalised hue, strength carries brightness.
        new_factor = [v / peak for v in ef]
        new_strength = min(MAX_EMISSION, max(resolved))
        already = (max(resolved) <= MAX_EMISSION + 1e-6
                   and abs(peak - 1.0) <= 1e-6)
        if already:
            continue
        mat["emissiveFactor"] = [round(v, 6) for v in new_factor]
        if EMISSIVE_STRENGTH in ext:
            ext[EMISSIVE_STRENGTH]["emissiveStrength"] = round(new_strength, 4)
        else:
            ext[EMISSIVE_STRENGTH] = {"emissiveStrength": round(new_strength, 4)}
            mat["extensions"] = ext
            used = doc.setdefault("extensionsUsed", [])
            if EMISSIVE_STRENGTH not in used:
                used.append(EMISSIVE_STRENGTH)
        changes.append((mat.get("name", "?"),
                        [round(v, 3) for v in resolved],
                        [round(v, 3) for v in new_factor],
                        round(new_strength, 3)))
    return changes


def tidy_extension_declarations(doc):
    """Remove EMISSIVE_STRENGTH from extensionsUsed/extensionsRequired if no material uses it now."""
    used = any(EMISSIVE_STRENGTH in m.get("extensions", {}) for m in doc.get("materials", []))
    if used:
        return
    for key in ("extensionsUsed", "extensionsRequired"):
        lst = doc.get(key)
        if isinstance(lst, list) and EMISSIVE_STRENGTH in lst:
            lst.remove(EMISSIVE_STRENGTH)
            if not lst:
                doc.pop(key, None)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true", help="rewrite the files (default is --check)")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("files", nargs="+")
    args = ap.parse_args(argv[1:])

    total = 0
    touched = 0
    for path in args.files:
        try:
            doc, chunks = read_glb(path)
        except Exception as exc:                       # noqa: BLE001 - report and continue
            print("EMISS SKIP %s (%s)" % (path, exc))
            continue
        changes = normalise(doc)
        if not changes:
            continue
        touched += 1
        total += len(changes)
        for name, before, after, strength in changes:
            print("EMISS %-28s %-10s resolved %.2f/%.2f/%.2f -> hue %.2f/%.2f/%.2f x %.2f" % (
                path.rsplit("/", 1)[-1], name, *before, *after, strength))
        if args.apply:
            tidy_extension_declarations(doc)
            write_glb(path, doc, chunks)
    verb = "rewrote" if args.apply else "would rewrite"
    print("EMISS %s %d/%d files, %d materials" % (verb, touched, len(args.files), total))
    if not args.apply and touched:
        print("EMISS re-run with --apply to write changes")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
