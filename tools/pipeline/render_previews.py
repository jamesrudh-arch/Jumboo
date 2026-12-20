import bpy
"""
Render a preview of every model in the asset library.

Each preview is a Cycles render of the actual file on disk — not a stock image, not an
artist's impression. That is the point: the review page has to show what was really acquired.

Three-auto framing: bounds are measured from the imported geometry, the camera is placed by
bounding-sphere radius, and lights are scaled to the subject so a 0.3 m mug and a 6 m warehouse
are both legible.

Run through the Blender environment:
    source tools/blender/blender_env.sh && blender_run tools/pipeline/render_previews.py -- --cat characters

Skips anything already rendered, so it is safe to re-run.
"""
import addon_utils
import bpy
import os
import sys
from mathutils import Vector

addon_utils.enable("cycles")

ROOT = "/home/user/Jumboo"
LIB = os.path.join(ROOT, "game", "assets", "library")
OUT = os.path.join(ROOT, "game", "assets", "previews")
os.makedirs(OUT, exist_ok=True)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
only_cat = argv[argv.index("--cat") + 1] if "--cat" in argv else None
RES = 300
SAMPLES = 10


def bounds(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    found = False
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                mn[i] = min(mn[i], w[i])
                mx[i] = max(mx[i], w[i])
            found = True
    return (mn, mx) if found else (Vector((0, 0, 0)), Vector((1, 1, 1)))


def render_one(path, out_png):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)

    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not objs:
        return False, "no mesh"

    mn, mx = bounds(objs)
    ctr = (mn + mx) / 2
    size = mx - mn
    radius = max(size.length / 2.0, 0.05)

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = SAMPLES
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = False
    sc.render.resolution_x = RES
    sc.render.resolution_y = int(RES * 0.78)
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "JPEG"
    sc.render.image_settings.quality = 82
    sc.render.film_transparent = False

    # camera on a 3/4 front-left axis, framed by radius
    cd = bpy.data.cameras.new("C")
    cam = bpy.data.objects.new("C", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    d = radius * 2.9
    cam.location = ctr + Vector((d * 0.62, -d * 0.86, d * 0.48))
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    cd.lens = 50

    # lights scaled to subject radius so tiny and huge assets both read
    scale = max(radius, 0.5)
    for loc, energy, sz in [
        ((1.2, -1.5, 1.8), 300.0, 2.2),
        ((-1.4, -0.6, 0.9), 130.0, 2.0),
        ((0.2, 1.8, 1.5), 170.0, 2.0),
    ]:
        ld = bpy.data.lights.new("L", "AREA")
        ld.energy = energy * (scale ** 2)
        ld.size = sz * scale
        lo = bpy.data.objects.new("L", ld)
        sc.collection.objects.link(lo)
        lo.location = ctr + Vector(loc) * scale * 1.6
        lo.rotation_euler = (ctr - lo.location).to_track_quat("-Z", "Y").to_euler()

    # neutral studio background + floor so scale reads
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.09, 0.10, 0.12, 1.0)
    bg.inputs[1].default_value = 0.7

    bpy.ops.mesh.primitive_plane_add(size=radius * 14, location=(ctr.x, ctr.y, mn.z - 0.001))
    plane = bpy.context.object
    m = bpy.data.materials.new("G")
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16, 0.16, 0.18, 1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    plane.data.materials.append(m)

    sc.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    return True, f"{size.x:.2f}x{size.y:.2f}x{size.z:.2f}"


cats = sorted([d for d in os.listdir(LIB)
               if os.path.isdir(os.path.join(LIB, d)) and not d.startswith("_")])
if only_cat:
    cats = [c for c in cats if c == only_cat]

done = skipped = failed = 0
for cat in cats:
    cdir = os.path.join(LIB, cat)
    files = sorted([f for f in os.listdir(cdir) if f.lower().endswith((".glb", ".gltf"))])
    print(f"== {cat}: {len(files)} files", flush=True)
    odir = os.path.join(OUT, cat)
    os.makedirs(odir, exist_ok=True)
    for f in files:
        stem = os.path.splitext(f)[0]
        png = os.path.join(odir, stem + ".jpg")
        if os.path.exists(png) and os.path.getsize(png) > 500:
            skipped += 1
            continue
        try:
            ok, info = render_one(os.path.join(cdir, f), png)
            if ok:
                done += 1
            else:
                failed += 1
                print(f"   SKIP {f}: {info}", flush=True)
        except Exception as e:
            failed += 1
            print(f"   FAIL {f}: {str(e)[:100]}", flush=True)
    print(f"   done={done} skipped={skipped} failed={failed}", flush=True)

print(f"RENDER COMPLETE rendered={done} skipped={skipped} failed={failed}")
