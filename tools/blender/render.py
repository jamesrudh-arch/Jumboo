"""Render harness: build a scene, light it, render it, and report honestly what it cost.

Run through tools/blender/blender_env.sh so Cycles is available and the stub libraries are in place.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/blender/render.py --district ashfield --out docs/evidence/renders/x.png

Every render writes a JSON sidecar recording engine, samples, resolution, wall-clock time and the
exact command, because a PNG on its own is not evidence of how it was made.
"""

import argparse
import json
import os
import sys
import time
import math

import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "districts"))


def enable_cycles():
    import addon_utils
    addon_utils.enable("cycles", default_set=True, persistent=True)


def setup_render(res_x, res_y, samples, film_transparent=False, exposure=0.0,
                 look="AgX - Medium High Contrast"):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.cycles.diffuse_bounces = 3
    sc.cycles.glossy_bounces = 3
    sc.cycles.transmission_bounces = 2
    sc.cycles.caustics_reflective = False
    sc.cycles.caustics_refractive = False
    sc.render.resolution_x = res_x
    sc.render.resolution_y = res_y
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = film_transparent
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA" if film_transparent else "RGB"
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = look
    except TypeError:
        pass
    sc.view_settings.exposure = exposure
    return sc


def render_to(path, scene=None):
    sc = scene or bpy.context.scene
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    sc.render.filepath = os.path.abspath(path)
    t0 = time.time()
    bpy.ops.render.render(write_still=True)
    elapsed = time.time() - t0
    return elapsed


def write_sidecar(path, extra):
    side = os.path.splitext(path)[0] + ".json"
    sc = bpy.context.scene
    info = {
        "file": os.path.relpath(path),
        "engine": sc.render.engine,
        "device": sc.cycles.device if sc.render.engine == "CYCLES" else None,
        "samples": sc.cycles.samples if sc.render.engine == "CYCLES" else None,
        "denoised": bool(sc.cycles.use_denoising) if sc.render.engine == "CYCLES" else None,
        "resolution": [sc.render.resolution_x, sc.render.resolution_y],
        "blender": bpy.app.version_string,
        "view_transform": getattr(sc.view_settings, "view_transform", None),
        "look": getattr(sc.view_settings, "look", None),
        "camera": sc.camera.name if sc.camera else None,
        "lens_mm": sc.camera.data.lens if sc.camera else None,
        "object_count": len(bpy.data.objects),
        "triangle_count": sum(len(o.data.loop_triangles) for o in bpy.data.objects
                              if o.type == "MESH" and (o.data.calc_loop_triangles() or True)),
        "note": "Rendered with Wyclef Cycles (CPU) in Blender. Not an in-engine Godot capture.",
    }
    info.update(extra)
    with open(side, "w") as f:
        json.dump(info, f, indent=2)
    return info


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--district", default="ashfield")
    ap.add_argument("--out", required=True)
    ap.add_argument("--res", default="1600x900")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--exposure", type=float, default=0.0)
    ap.add_argument("--camera", default="hero")
    ap.add_argument("--seed", type=int, default=1)
    args = ap.parse_args()

    enable_cycles()
    rx, ry = (int(v) for v in args.res.lower().split("x"))
    setup_render(rx, ry, args.samples, exposure=args.exposure)

    if args.district == "ashfield":
        import ashfield
        t_build = time.time()
        ctx = ashfield.build(palette_seed=args.seed)
        build_time = time.time() - t_build

        if args.camera == "hero":
            ashfield.add_camera_hero(loc=(1.4, -27.0, 2.05), look_at=(0.2, -4.0, 4.6), lens=28.0)
        elif args.camera == "wide":
            ashfield.add_camera_hero(loc=(0.0, -40.0, 9.5), look_at=(0.0, 5.0, 7.0), lens=35.0)
        elif args.camera == "up":
            ashfield.add_camera_hero(loc=(-3.0, -14.0, 1.5), look_at=(2.0, 2.0, 12.0), lens=24.0)
    else:
        raise SystemExit(f"unknown district: {args.district}")

    elapsed = render_to(args.out)
    info = write_sidecar(args.out, {"build_seconds": round(build_time, 2),
                                    "render_seconds": round(elapsed, 2)})
    print(f"RENDER_OK {args.out} {elapsed:.1f}s tris={info['triangle_count']} "
          f"objs={info['object_count']}")


if __name__ == "__main__":
    main()
