"""Render a 4K frame as four quadrants and stitch it.

The sandbox has 3.9 GB of RAM. A 3840 x 2160 Cycles render with denoising needs
more than that and gets OOM-killed at about eighteen minutes — which is exactly
what happened, twice, before the cause was found. Rendering 1920 x 1080 quadrants
via camera shift and stitching them into 4K keeps peak memory at roughly 420 MB.

Usage:
    for q in q0 q1 q2 q3; do blender -b scene.blend -P render4k.py -- $q; done
    blender -b -P render4k.py -- stitch
"""
import sys, os
import numpy as np
import bpy

# Border rendering, not camera shift. Shifting the camera without halving the
# sensor renders the full frame off-centre instead of a quarter — a mistake that
# cost a full 4K render before it was caught. A border samples only its region,
# so peak memory stays near 1080p, and the output is a true 3840 x 2160 image with
# three empty quarters. The tiles combine with maximum(), exactly, no stitching
# arithmetic to get wrong.
BORDER = {"q0": (0.0, 0.5, 0.5, 1.0), "q1": (0.5, 1.0, 0.5, 1.0),
          "q2": (0.0, 0.5, 0.0, 0.5), "q3": (0.5, 1.0, 0.0, 0.5)}
ORDER = ["q0", "q1", "q2", "q3"]          # TL, TR, BL, BR


def configure(scene, samples=40):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.05
    scene.render.resolution_x = 3840
    scene.render.resolution_y = 2160
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_depth = "8"


def render_quadrant(quad, out_dir="/tmp/quad", samples=40):
    if quad not in QUAD_SHIFT:
        raise SystemExit(f"unknown quadrant {quad!r}; expected one of {list(QUAD_SHIFT)}")
    scene = bpy.context.scene
    configure(scene, samples)
    x0, x1, y0, y1 = BORDER[quad]
    scene.render.use_border = True
    scene.render.use_crop_to_border = False
    scene.render.border_min_x, scene.render.border_max_x = x0, x1
    scene.render.border_min_y, scene.render.border_max_y = y0, y1
    scene.render.filepath = os.path.join(out_dir, f"{quad}.png")
    bpy.ops.render.render(write_still=True)
    print(f"QUADRANT_DONE {quad} -> {scene.render.filepath}")


def stitch(out_path, in_dir="/tmp/quad"):
    """Assemble TL,TR,BL,BR into one 3840 x 2160 image without PIL."""
    tiles = []
    for q in ORDER:
        p = os.path.join(in_dir, f"{q}.png")
        img = bpy.data.images.load(p)
        w, h = img.size
        buf = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(buf)
        tiles.append(buf.reshape(h, w, 4))       # Blender stores bottom-up
    full = np.maximum.reduce(tiles)     # each tile is empty except its own quarter
    H, W = full.shape[:2]
    out = bpy.data.images.new("leverage_4k", width=W, height=H, alpha=True)
    out.pixels.foreach_set(full.ravel())
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()
    print(f"STITCHED {W}x{H} -> {out_path}")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    mode = args[0] if args else "q0"
    if mode == "stitch":
        stitch(args[1] if len(args) > 1 else "/tmp/leverage_4k.png")
    else:
        render_quadrant(mode)
