"""Renders a sourced asset for visual inspection.

Three distances and two lighting states, as R1.6 1.7 requires (close, gameplay, wide; day and night). This
is offline inspection of the actual exported artefact - not an in-engine pass, and it is never recorded as
one.
"""
from __future__ import annotations
import argparse, math, os, sys
import bpy
from mathutils import Vector

def setup(res=(900,900), samples=48, night=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.03,0.04,0.06,1) if night else (0.55,0.60,0.66,1)
    bg.inputs[1].default_value = 0.35 if night else 1.1
    # key
    bpy.ops.object.light_add(type="AREA", location=(2.4,-2.6,3.2))
    k = bpy.context.object; k.data.energy = 320 if night else 420
    k.data.size = 2.2; k.data.color = (1.0,0.72,0.42) if night else (1.0,0.97,0.92)
    d = Vector((0,0,1.0)) - k.location; k.rotation_euler = d.to_track_quat('-Z','Y').to_euler()
    # rim
    bpy.ops.object.light_add(type="AREA", location=(-2.2,2.0,2.4))
    r = bpy.context.object; r.data.energy = 180 if night else 220
    r.data.size = 2.0; r.data.color = (0.45,0.62,1.0)
    d = Vector((0,0,1.1)) - r.location; r.rotation_euler = d.to_track_quat('-Z','Y').to_euler()
    # floor
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0,0,0))
    fm = bpy.data.materials.new("floor"); fm.use_nodes=True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(0.13,0.13,0.14,1)
    fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=0.75
    bpy.context.object.data.materials.append(fm)
    sc.render.engine="CYCLES"; sc.cycles.device="CPU"; sc.cycles.samples=samples
    sc.cycles.use_denoising=True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform="AgX"
    sc.view_settings.look="AgX - Medium High Contrast"
    return sc

def shot(sc, path, az_deg, dist, height, target_z, lens):
    bpy.ops.object.camera_add(location=(0,0,0))
    cam = bpy.context.object
    cam.data.lens = lens
    a = math.radians(az_deg)
    cam.location = (math.sin(a)*dist, -math.cos(a)*dist, height)
    d = Vector((0,0,target_z)) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z','Y').to_euler()
    sc.camera = cam
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc.render.filepath = path
    sc.render.image_settings.file_format="PNG"
    bpy.ops.render.render(write_still=True)
    return os.path.getsize(path) if os.path.exists(path) else 0

def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--glb", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--tag", default="asset")
    ap.add_argument("--height", type=float, default=1.78)
    ap.add_argument("--shots", default="", help="comma-separated shot names to render (default: all)")
    ap.add_argument("--samples", type=int, default=48)
    args = ap.parse_args(argv[1:])
    results=[]
    for night in (False, True):
        state = "night" if night else "day"
        sc = setup(samples=args.samples, night=night)
        bpy.ops.import_scene.gltf(filepath=args.glb)
        # close = face/upper body, gameplay = full figure at player-camera distance, wide = figure in
        # context. The first pass framed at 1.62 m with an 85 mm lens from 1.15 m, which put the camera
        # inside the collar and produced a grey wall.
        only = [x.strip() for x in args.shots.split(",") if x.strip()]
        shots = [
            ("face",    14.0, 0.90, 1.690, 1.680, 58.0),
            ("close",   10.0, 1.05, 1.66, 1.60, 68.0),
            ("gameplay",20.0, 3.40, 1.45, 0.95, 50.0),
            ("wide",    40.0, 6.00, 1.90, 0.92, 35.0),
        ]
        for name, az, dist, h, tz, lens in shots:
            p = os.path.join(args.out, f"{args.tag}_{name}_{state}.png")
            b = shot(sc, p, az, dist, h, tz, lens)
            results.append((p,b))
            print(f"ASSETSHOT {os.path.basename(p)} bytes={b}")
    for p,b in results:
        if b < 3000: print(f"ASSETSHOT WARN {p} only {b} bytes")
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv))
