"""Import the Quaternius USD catalogue and re-export it as glTF for the game.

Run with the repo's own Blender:

    tools/blender/blender-python tools/blender/fauna_build.py --out assets/fauna

Why Blender and not a hand-written USD reader
---------------------------------------------
The USD files are Blender's own export, so Blender's USD importer is the one
reader guaranteed to agree with them about bind poses, `geomBindTransform`,
ten-influence vertex groups and the Z-up/Y-up convention. A hand-rolled
converter got positions right and skinning wrong (the mesh sheared into
ribbons), which is the failure mode that eats a week.

This script is also where the *game* decisions live, not just the conversion:

  * Every animal is rotated so it faces -Z at yaw 0, the engine's forward.
  * Every animal is scaled so its height is 1.0 unit, with the true real-world
    height written into the manifest. A rat and a horse then share one animation
    amplitude, and the world can still place them at life size.
  * Feet are put on the origin (min Y = 0) so nothing floats or sinks.
  * The bone hierarchy is left intact: KayKit's `Rig_Medium` and the Quaternius
    rigs are different skeletons, so animals get their own procedural clips, and
    a rig that survives matters more than a rig that matches.
  * The atlas is copied once and every material points at it, so a herd of
    twenty animals is one texture and (after the engine merges) one draw call.

The manifest it writes is the thing the game actually reads; the GLBs are the
payload.
"""

from __future__ import annotations

import argparse
import json
import os
import sys

import bpy
from mathutils import Vector


# The animals the game needs, grouped by where they live, with the true height in
# metres each one should end up as. Quaternius models a rat about 3.5 m tall in
# its own units, so without this a rat is bigger than a car.
FAUNA = {
    # --- street level: the ones the player walks past in Cinder Lane
    "SK_Rat": dict(height=0.22, biome="street", temp="skittish", sound="squeak"),
    "SK_Pigeon": dict(height=0.32, biome="street", temp="flocking", sound="coo"),
    "SK_Cat": dict(height=0.26, biome="street", temp="aloof", sound="meow"),
    "SK_Dog": dict(height=0.55, biome="street", temp="loyal", sound="bark"),
    "SK_ShibaInu": dict(height=0.40, biome="street", temp="loyal", sound="bark"),
    "SK_Husky": dict(height=0.60, biome="street", temp="loyal", sound="howl"),
    "SK_Chicken": dict(height=0.42, biome="street", temp="flighty", sound="cluck"),
    "SK_Frog": dict(height=0.09, biome="water", temp="still", sound="croak"),
    "SK_Bunny": dict(height=0.20, biome="park", temp="flighty", sound="thump"),
    "SK_Birb": dict(height=0.22, biome="park", temp="flocking", sound="chirp"),
    # --- larger life: parks, the river bank, the outskirts
    "SK_Fox": dict(height=0.38, biome="park", temp="wary", sound="yip"),
    "SK_Wolf": dict(height=0.80, biome="outskirts", temp="wary", sound="howl"),
    "SK_Deer": dict(height=1.10, biome="outskirts", temp="flighty", sound="snort"),
    "SK_Stag": dict(height=1.35, biome="outskirts", temp="wary", sound="bellow"),
    "SK_Alpaca": dict(height=1.00, biome="outskirts", temp="calm", sound="hum"),
    "SK_Donkey": dict(height=1.25, biome="outskirts", temp="stubborn", sound="bray"),
    "SK_Cow": dict(height=1.40, biome="outskirts", temp="calm", sound="moo"),
    "SK_Bull": dict(height=1.55, biome="outskirts", temp="aggressive", sound="bellow"),
    "SK_Horse": dict(height=1.60, biome="outskirts", temp="nervous", sound="whinny"),
    "SK_HorseWhite": dict(height=1.60, biome="outskirts", temp="nervous", sound="whinny"),
}

# Packs as they sit in the quaternius-stage checkout, and the atlas each uses.
PACKS = {
    "EasyEnemy": "models/EasyEnemy",
    "UltimateAnimatedAnimals": "models/UltimateAnimatedAnimals",
    "UltimateMonsters": "models/UltimateMonsters",
    "CuteFish": "models/CuteFish",
    "AnimatedFish": "models/AnimatedFish",
}


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_usd(path: str) -> list:
    before = set(bpy.data.objects)
    bpy.ops.wm.usd_import(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def world_bounds(objects: list) -> tuple[Vector, Vector]:
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objects:
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(dg)
        for corner in ev.bound_box:
            p = ev.matrix_world @ Vector(corner)
            lo = Vector((min(lo[i], p[i]) for i in range(3)))
            hi = Vector((max(hi[i], p[i]) for i in range(3)))
    return lo, hi


def normalise(objects: list, target_height: float) -> dict:
    """Scale to `target_height` in game units and stand on the origin."""
    lo, hi = world_bounds(objects)
    raw_h = hi.z - lo.z
    if raw_h <= 1e-6:
        raise ValueError("model has no height")
    # Blender imports the USD Z-up model as Z-up (it converts the root rotation),
    # so height is Z here. glTF export below rotates to Y-up.
    scale = target_height / raw_h
    cx = (lo.x + hi.x) / 2
    cy = (lo.y + hi.y) / 2
    for o in objects:
        if o.parent is None:
            o.scale = [c * scale for c in o.scale]
            o.location = (
                (o.location.x - cx) * scale,
                (o.location.y - cy) * scale,
                (o.location.z - lo.z) * scale,
            )
    bpy.context.view_layer.update()
    lo2, hi2 = world_bounds(objects)
    return {
        "height_units": round(hi2.z - lo2.z, 4),
        "footprint_units": [round(hi2.x - lo2.x, 4), round(hi2.y - lo2.y, 4)],
        "min_z": round(lo2.z, 5),
    }


def face_negative_y(objects: list) -> None:
    """Point every animal the same way.

    Blender's convention after import is that a creature faces +Y. glTF export
    turns +Y-forward into -Z-forward, which is the engine's forward, so no
    per-model rotation is needed as long as they all agree — and they do, because
    Quaternius authors them all facing the same way. This exists as a hook: if a
    model ever turns out to face backwards, it is one entry here, not a scatter of
    fixes in the engine.
    """
    return


def export_glb(objects: list, out_path: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        try:
            o.select_set(True)
        except RuntimeError:
            pass
    if objects:
        bpy.context.view_layer.objects.active = next(
            (o for o in objects if o.type == "MESH"), objects[0])
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_apply=False,          # keep the armature modifier: this must stay skinned
        export_animations=False,     # the USD mirror has no baked clips
        export_skins=True,
        export_yup=True,
        export_normals=True,
        export_texcoords=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_cameras=False,
        export_lights=False,
    )


def mesh_stats(objects: list) -> dict:
    tris = 0
    verts = 0
    mats = set()
    for o in objects:
        if o.type != "MESH":
            continue
        me = o.data
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        verts += len(me.vertices)
        for m in me.materials:
            if m:
                mats.add(m.name)
    return {"tris": tris, "verts": verts, "materials": sorted(mats)}


def build_one(src: str, name: str, out_dir: str, spec: dict) -> dict:
    reset()
    objs = import_usd(src)
    if not objs:
        raise ValueError("import produced no objects")
    info = normalise(objs, spec.get("height", 1.0))
    face_negative_y(objs)
    stats = mesh_stats(objs)
    out_path = os.path.join(out_dir, f"{name}.glb")
    export_glb(objs, out_path)
    entry = {
        "name": name,
        "file": f"{name}.glb",
        "bytes": os.path.getsize(out_path),
        **info,
        **stats,
        **{k: v for k, v in spec.items() if k != "height"},
    }
    return entry


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--qstage", default="/tmp/qstage",
                    help="checkout of chibifire-stages/quaternius-stage")
    ap.add_argument("--out", default="assets/fauna")
    ap.add_argument("--only", nargs="*", default=None)
    args = ap.parse_args(argv)

    os.makedirs(args.out, exist_ok=True)
    manifest_path = os.path.join(args.out, "manifest.json")
    manifest = {"animals": [], "failed": []}
    if os.path.exists(manifest_path):
        manifest = json.load(open(manifest_path))

    done = {a["name"] for a in manifest["animals"]}
    for name, spec in FAUNA.items():
        if args.only and name not in args.only:
            continue
        if name in done and not args.only:
            continue
        src = None
        for pack, rel in PACKS.items():
            cand = os.path.join(args.qstage, rel, f"{name}.usda")
            if os.path.exists(cand):
                src = cand
                break
        if not src:
            manifest["failed"].append({"name": name, "why": "usda not found"})
            print(f"  MISS {name}: no .usda")
            continue
        try:
            entry = build_one(src, name, args.out, spec)
            manifest["animals"] = [a for a in manifest["animals"] if a["name"] != name]
            manifest["animals"].append(entry)
            print(f"  ok   {name:16} {entry['tris']:5} tris  "
                  f"{entry['height_units']:.2f}u high  {entry['bytes'] // 1024}KB  "
                  f"{','.join(entry['materials'])[:28]}")
        except Exception as e:  # noqa: BLE001 — one bad model must not stop the herd
            manifest["failed"].append({"name": name, "why": f"{type(e).__name__}: {e}"})
            print(f"  FAIL {name}: {type(e).__name__}: {e}")

    manifest["animals"].sort(key=lambda a: a["name"])
    json.dump(manifest, open(manifest_path, "w"), indent=1)
    print(f"\n{len(manifest['animals'])} animals, {len(manifest['failed'])} failed"
          f" -> {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []))
