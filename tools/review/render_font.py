"""Render a font specimen from the actual TTF, and report its real metrics.

Blender loads the font file and lays out a specimen: sample paragraph, digits, punctuation and a
glyph count taken from the font table. No specimen text is drawn from a foundry marketing image.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_font.py --in FILE.ttf --out DIR --name STEM
"""

import argparse
import json
import os

import bpy


def font_facts(path):
    """Read the font's own tables: family name, glyph count, units per em."""
    import struct
    with open(path, "rb") as f:
        data = f.read()
    facts = {"bytes": len(data)}
    try:
        num_tables = struct.unpack(">H", data[4:6])[0]
        tables = {}
        for i in range(num_tables):
            rec = data[12 + i * 16:28 + i * 16]
            tag = rec[:4].decode("latin-1")
            off, length = struct.unpack(">II", rec[8:16])
            tables[tag] = (off, length)
        if "head" in tables:
            off = tables["head"][0]
            facts["units_per_em"] = struct.unpack(">H", data[off + 18:off + 20])[0]
        if "maxp" in tables:
            off = tables["maxp"][0]
            facts["glyphs"] = struct.unpack(">H", data[off + 4:off + 6])[0]
        if "name" in tables:
            off, length = tables["name"]
            count, str_off = struct.unpack(">HH", data[off + 2:off + 6])
            best = {}
            for i in range(count):
                rec = data[off + 6 + i * 12: off + 18 + i * 12]
                pid, eid, lid, nid, ln, o = struct.unpack(">HHHHHH", rec)
                if nid in (1, 2) and pid == 3 and lid == 0x409 and nid not in best:
                    s = data[off + str_off + o: off + str_off + o + ln]
                    best[nid] = s.decode("utf-16-be", "ignore")
            if 1 in best:
                facts["family"] = best[1]
            if 2 in best:
                facts["subfamily"] = best[2]
    except Exception as exc:
        facts["parse_error"] = str(exc)
    return facts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=560)
    ap.add_argument("--samples", type=int, default=8)
    args = ap.parse_args()

    facts = font_facts(args.src)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("font_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.055, 0.06, 0.07, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0

    font = bpy.data.fonts.load(os.path.abspath(args.src))
    mat = bpy.data.materials.new("ink")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (0.92, 0.94, 0.97, 1)
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])

    lines = [
        ("Jumboo", 0.20),
        ("Aa Bb Cc Dd Ee Ff Gg", 0.085),
        ("0123456789  !?.,:;'\"()[]{}", 0.075),
        ("The quick brown fox jumps over", 0.062),
        ("the lazy dog. 0123456789", 0.062),
    ]
    y = 0.30
    for text, size in lines:
        bpy.ops.object.text_add(location=(-0.40, y, 0))
        t = bpy.context.active_object
        t.data.body = text
        t.data.font = font
        t.data.size = size
        t.data.align_x = "LEFT"
        t.data.materials.append(mat)
        y -= size * 1.55

    bpy.ops.object.text_add(location=(-0.40, y - 0.02, 0))
    meta = bpy.context.active_object
    meta.data.body = "%s  ·  %s glyphs" % (
        (facts.get("family") or args.name) + (" " + facts["subfamily"] if facts.get("subfamily") else ""),
        facts.get("glyphs", "?"))
    meta.data.font = font
    meta.data.size = 0.045
    meta.data.materials.append(mat)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 0.95
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    cam.location = (0, 0, 5)
    sc.camera = cam

    os.makedirs(args.outdir, exist_ok=True)
    path = os.path.join(args.outdir, "%s.png" % args.name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

    sidecar = dict(facts)
    sidecar.update({"asset": args.name, "source_file": os.path.abspath(args.src),
                    "note": "Specimen typeset with the source font file itself."})
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("FONT %s family=%s glyphs=%s" % (args.name, facts.get("family"), facts.get("glyphs")))


main()
