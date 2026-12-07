"""Assemble a room from acquired kit pieces and photograph it, as a clearly-labelled demo.

The brief asks for two things this tool exists to separate: an asset, and a demo built out of
assets. No downloadable nightclub / bar / shop / apartment / office / police station / hospital
room exists in any source this environment can reach - the kits ship loose pieces on a 1 m grid.
So each scene below is composed at run time from the named pieces, and every render and sidecar
says exactly which file each object came from. Nothing here is a finished asset, and nothing is
written back into `game/`.

A room is a list of  (piece, x, y, rot_z_degrees)  tuples;  pieces are looked up in PIECES, which
maps a short name to a staged .glb. Y is depth, Z is up, the floor is z=0, and the camera orbits
outside the room looking in.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/room_kit.py --out DIR --room nightclub --room office
"""

import argparse
import json
import math
import os

import bpy
from mathutils import Vector

REVIEW = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = os.path.join(REVIEW, "asset_review", "acquired", "kits")

PIECES = {
    # retro-urban exterior shells (Kenney, CC0)
    "wall": "kenney_retro_urban/wall-a.glb",
    "wall_win": "kenney_retro_urban/wall-a-window.glb",
    "wall_door": "kenney_retro_urban/wall-a-door.glb",
    "wall_flat": "kenney_retro_urban/wall-a-flat.glb",
    "wall_b": "kenney_retro_urban/wall-b.glb",
    "wall_b_win": "kenney_retro_urban/wall-b-window.glb",
    "wall_broken": "kenney_retro_urban/wall-broken-type-a.glb",
    "wall_low": "kenney_retro_urban/wall-c-flat.glb",
    "door": "kenney_retro_urban/door-type-a.glb",
    "awning": "kenney_retro_urban/detail-awning-small.glb",
    "light": "kenney_retro_urban/detail-light-single.glb",
    "cables": "kenney_retro_urban/detail-cables-type-a.glb",
    "bench_street": "kenney_retro_urban/detail-bench.glb",
    "dumpster": "kenney_retro_urban/detail-dumpster-closed.glb",
    "balcony": "kenney_retro_urban/balcony-type-a.glb",
    "roof": "kenney_retro_urban/roof-metal-type-a.glb",
    "window": "kenney_retro_urban/window-wide-type-a.glb",
    # furniture kit (Kenney, CC0)
    "floor": "kenney_furniture/floorFull.glb",
    "rug": "kenney_furniture/rugRectangle.glb",
    "sofa": "kenney_furniture/loungeSofa.glb",
    "armchair": "kenney_furniture/loungeChair.glb",
    "coffee": "kenney_furniture/tableCoffee.glb",
    "table_glass": "kenney_furniture/tableGlass.glb",
    "table_round": "kenney_furniture/tableRound.glb",
    "desk": "kenney_furniture/desk.glb",
    "chair": "kenney_furniture/chairDesk.glb",
    "screen": "kenney_furniture/computerScreen.glb",
    "laptop": "kenney_furniture/laptop.glb",
    "bookshelf": "kenney_furniture/bookcaseClosed.glb",
    "bed_double": "kenney_furniture/bedDouble.glb",
    "bed_single": "kenney_furniture/bedSingle.glb",
    "sink": "kenney_furniture/bathroomSink.glb",
    "toilet": "kenney_furniture/toilet.glb",
    "shower": "kenney_furniture/shower.glb",
    "cabinet": "kenney_furniture/bathroomCabinet.glb",
    "kitchen_bar": "kenney_furniture/kitchenBar.glb",
    "stool": "kenney_furniture/stoolBar.glb",
    "fridge": "kenney_furniture/kitchenFridge.glb",
    "stove": "kenney_furniture/kitchenStoveElectric.glb",
    "uppers": "kenney_furniture/kitchenCabinetUpper.glb",
    "tv": "kenney_furniture/televisionModern.glb",
    "speaker": "kenney_furniture/speaker.glb",
    "speaker_small": "kenney_furniture/speakerSmall.glb",
    "plant": "kenney_furniture/pottedPlant.glb",
    "lamp_floor": "kenney_furniture/lampRoundFloor.glb",
    "lamp_ceil": "kenney_furniture/lampSquareCeiling.glb",
    "side": "kenney_furniture/sideTable.glb",
    "coat": "kenney_furniture/coatRack.glb",
    "bin": "kenney_furniture/trashcan.glb",
    "bench": "kenney_furniture/bench.glb",
    "doorway": "kenney_furniture/doorway.glb",
    "wall_in": "kenney_furniture/wall.glb",
    "wall_in_win": "kenney_furniture/wallWindow.glb",
    "radio": "kenney_furniture/radio.glb",
    # factory kit (Kenney, CC0) - used as equipment, not as a factory
    "monitor": "kenney_furniture/computerScreen.glb",
    "bigscreen": "kenney_factory/screen-flat.glb",
    "machine": "kenney_factory/machine.glb",
    "scanner": "kenney_factory/scanner-high.glb",
}

# piece, x, y, rot_z
# piece, x, y, rot_z   -- rooms are 1 m grid, Z up, floor at z=0, furniture scale 1 unit = 1 m
ROOMS = {
    "nightclub": {
        "why": "Nightclub interior: bar counter with stools, twin speaker stacks flanking a DJ desk "
               "with screens, low tables and lounge seating, ceiling lights, plants.",
        "floor": (7, 6),
        "items": [
            ("kitchen_bar", -1.0, 2.0, 0), ("kitchen_bar", 0.0, 2.0, 0), ("kitchen_bar", 1.0, 2.0, 0),
            ("stool", -1.0, 1.3, 0), ("stool", 0.0, 1.3, 0), ("stool", 1.0, 1.3, 0),
            ("speaker", -2.4, 0.4, 30), ("speaker", 2.4, 0.4, -30),
            ("desk", 0.0, 2.4, 180), ("bigscreen", 0.0, 2.6, 180),
            ("speaker_small", -2.4, 2.4, 0), ("speaker_small", 2.4, 2.4, 0),
            ("table_round", -0.6, -0.6, 0), ("stool", -0.6, -1.3, 0), ("stool", 0.1, -0.2, 0),
            ("armchair", -2.2, -1.4, 40), ("armchair", 2.2, -1.4, -40),
            ("lamp_ceil", -1.0, 0.2, 0), ("lamp_ceil", 1.0, 0.2, 0),
            ("plant", 2.4, 1.6, 0), ("plant", -2.4, 1.6, 0), ("bin", 2.4, -0.4, 0),
        ],
        "cameras": [("wide", 66, 15), ("bar", 24, 9)],
    },
    "bar": {
        "why": "Bar interior: a five-piece counter run with stools, back-bar fridge and shelving, "
               "glass-topped tables, a bench, ceiling lights and a plant.",
        "floor": (5, 4),
        "items": [
            ("kitchen_bar", -1.5, 1.6, 0), ("kitchen_bar", -0.6, 1.6, 0), ("kitchen_bar", 0.3, 1.6, 0),
            ("kitchen_bar", 1.2, 1.6, 0),
            ("stool", -1.5, 0.9, 0), ("stool", -0.6, 0.9, 0), ("stool", 0.3, 0.9, 0), ("stool", 1.2, 0.9, 0),
            ("fridge", 2.0, 2.0, 180), ("uppers", -2.1, 2.1, 0),
            ("table_glass", -1.2, -0.9, 0), ("stool", -1.2, -1.5, 0), ("stool", -0.5, -0.8, 0),
            ("table_glass", 1.2, -0.9, 0), ("stool", 1.2, -1.5, 0), ("stool", 1.9, -0.8, 0),
            ("bench", 0.0, -1.8, 0), ("lamp_ceil", -0.8, 0.2, 0), ("lamp_ceil", 0.9, 0.2, 0),
            ("plant", 2.1, -1.6, 0), ("bin", -2.0, 1.2, 0),
        ],
        "cameras": [("wide", 52, 14), ("counter", 10, 8)],
    },
    "shop": {
        "why": "Small shop interior: shelving runs along the wall, a sales counter with till and "
               "monitor, a stockroom doorway, cabinet, bench, plant and ceiling light.",
        "floor": (4, 4),
        "items": [
            ("bookshelf", -1.7, 0.2, 90), ("bookshelf", -1.7, 1.0, 90), ("bookshelf", -1.7, -0.7, 90),
            ("bookshelf", -0.4, 1.7, 0), ("bookshelf", 0.5, 1.7, 0),
            ("desk", 1.2, 0.8, -90), ("monitor", 1.45, 0.8, -90), ("chair", 0.6, 0.8, 90),
            ("doorway", 1.5, 1.7, 0), ("cabinet", -1.1, 1.7, 0),
            ("bench", 0.2, -1.0, 0), ("plant", 1.4, -1.5, 0), ("bin", -1.5, -1.4, 0),
            ("lamp_ceil", 0.0, 0.3, 0), ("rug", 0.0, 0.0, 0),
        ],
        "cameras": [("wide", 44, 16), ("counter", -34, 10)],
    },
    "apartment": {
        "why": "Apartment interior: a bedroom corner (double bed, side table, cabinet), a living "
               "corner (sofa, coffee table, television, rug, floor lamp), a kitchen run "
               "(fridge, stove, upper cabinets, bar) and a bathroom corner (toilet, sink, shower, "
               "cabinet) behind a dividing wall.",
        "floor": (7, 6),
        "items": [
            ("bed_double", -2.3, 1.8, 0), ("side", -3.1, 1.8, 0), ("cabinet", -1.4, 2.3, 0),
            ("sofa", 0.6, 1.8, 0), ("coffee", 0.6, 0.9, 0), ("tv", 0.6, 0.2, 180),
            ("rug", 0.6, 1.1, 0), ("lamp_floor", 1.8, 2.0, 0),
            ("fridge", 2.9, 2.3, 180), ("stove", 2.0, 2.3, 180), ("uppers", 2.0, 2.6, 180),
            ("kitchen_bar", 1.2, 2.3, 180),
            ("toilet", -2.7, -1.9, 90), ("sink", -1.9, -2.2, 180), ("shower", -1.1, -1.9, 180),
            ("cabinet", -3.2, -1.2, 90),
            ("doorway", 3.2, -0.8, -90), ("plant", 1.6, -2.2, 0),
        ],
        "cameras": [("wide", 56, 20), ("living", -20, 12)],
    },
    "office": {
        "why": "Open-plan office: four desks with workstations, chairs and laptops, two shelving "
               "units forming a divider, a meeting table with two chairs, plant, bin, ceiling light.",
        "floor": (5, 4),
        "items": [
            ("desk", -1.4, 1.0, 0), ("chair", -1.4, 0.4, 0), ("screen", -1.4, 1.2, 180), ("laptop", -1.0, 1.0, 0),
            ("desk", 0.3, 1.0, 0), ("chair", 0.3, 0.4, 0), ("screen", 0.3, 1.2, 180), ("laptop", 0.7, 1.0, 0),
            ("desk", -1.4, -0.4, 0), ("chair", -1.4, -1.0, 0), ("screen", -1.4, -0.2, 180),
            ("desk", 0.3, -0.4, 0), ("chair", 0.3, -1.0, 0), ("screen", 0.3, -0.2, 180),
            ("bookshelf", 1.8, 0.9, -90), ("bookshelf", 1.8, 0.1, -90),
            ("table_round", 1.4, -1.5, 0), ("chair", 0.8, -1.5, 90), ("chair", 2.0, -1.5, -90),
            ("plant", -2.0, -1.6, 0), ("bin", 2.1, -1.9, 0), ("lamp_ceil", -0.4, 0.4, 0),
        ],
        "cameras": [("wide", 48, 18), ("desks", -16, 10)],
    },
    "police_station": {
        "why": "Police-station reception: a long duty counter with two workstations, public bench "
               "rank, noticeboard shelving, filing cabinet, secure doorway. Kit-built demo - no "
               "police-station asset exists in any reachable source.",
        "floor": (5, 4),
        "items": [
            ("kitchen_bar", -1.5, 1.1, 0), ("kitchen_bar", -0.6, 1.1, 0), ("kitchen_bar", 0.3, 1.1, 0),
            ("desk", 1.3, 1.1, 0), ("screen", 1.3, 1.4, 180), ("chair", 0.3, 0.5, 0),
            ("bench", -1.2, -1.0, 0), ("bench", 0.0, -1.0, 0),
            ("bookshelf", -2.0, 1.9, 0), ("bookshelf", -1.1, 1.9, 0), ("cabinet", 1.9, 1.9, 0),
            ("doorway", 2.1, 0.0, -90), ("bin", 2.0, -1.7, 0), ("plant", -2.0, -1.7, 0),
            ("lamp_ceil", -0.2, 0.2, 0),
        ],
        "cameras": [("wide", 54, 16), ("counter", 8, 8)],
    },
    "hospital": {
        "why": "Ward bay: three beds with side tables and monitors, a nurse station with screen and "
               "chair, a hand basin and supply cabinet, a waiting bench rank, doorway. Kit-built "
               "demo - no hospital asset exists in any reachable source.",
        "floor": (6, 4),
        "items": [
            ("bed_single", -2.0, 1.2, 0), ("side", -2.7, 1.2, 0),
            ("bed_single", -0.3, 1.2, 0), ("side", -1.0, 1.2, 0),
            ("bed_single", 1.4, 1.2, 0), ("side", 0.7, 1.2, 0),
            ("monitor", -2.0, 0.6, 180), ("monitor", -0.3, 0.6, 180), ("monitor", 1.4, 0.6, 180),
            ("desk", 2.5, 1.9, 0), ("screen", 2.5, 2.1, 180), ("chair", 2.5, 1.3, 0),
            ("sink", -2.5, -1.2, 180), ("cabinet", -1.7, -1.4, 180),
            ("bench", 0.9, -1.3, 0), ("bench", 2.0, -1.3, 0),
            ("doorway", 2.7, -0.3, -90), ("bin", 0.0, -2.0, 0), ("lamp_ceil", -0.3, 0.3, 0),
        ],
        "cameras": [("wide", 50, 18), ("beds", -14, 10)],
    },
    "african_urban_residential": {
        "why": "Street frontage for a West African urban residential block: painted blockwork walls "
               "with shuttered windows and doors, corrugated metal roofs, a first-floor balcony with "
               "an awning over the shopfront, overhead cables, a street bench, a dumpster, a broken "
               "wall section and window frames. Kit-built demo - every piece is the Kenney "
               "retro-urban CC0 kit, assembled here; it is not a pre-made building.",
        "floor": (6, 4),
        "walls": False,
        "items": [
            # ground floor, 2.8x so a 1 m kit cube becomes a 2.8 m storey
            ("wall_flat", -3.2, 1.2, 0, 2.8), ("wall_win", -1.6, 1.2, 0, 2.8),
            ("wall_door", 0.0, 1.2, 0, 2.8), ("wall", 1.6, 1.2, 0, 2.8),
            ("wall_win", 3.2, 1.2, 0, 2.8),
            # first floor sits directly on top (a 1 m cube at 2.8x is 2.8 m tall)
            ("wall_win", -3.2, 1.2, 0, 2.8, 2.8), ("wall_b_win", -1.6, 1.2, 0, 2.8, 2.8),
            ("wall", 0.0, 1.2, 0, 2.8, 2.8), ("wall_b", 1.6, 1.2, 0, 2.8, 2.8),
            ("wall_broken", 3.2, 1.2, 0, 2.8, 2.8),
            # roof band and shopfront details
            ("roof", -3.2, 1.2, 0, 2.8, 5.6), ("roof", -1.6, 1.2, 0, 2.8, 5.6),
            ("roof", 0.0, 1.2, 0, 2.8, 5.6), ("roof", 1.6, 1.2, 0, 2.8, 5.6),
            ("balcony", -1.6, 1.2, 0, 2.8, 2.8),
            ("awning", -0.2, 0.2, 0, 2.4), ("door", 0.0, 0.3, 0, 2.6),
            ("light", 1.7, 0.9, 0, 2.6), ("cables", -0.8, 0.9, 0, 2.3),
            ("window", 3.2, 0.9, 0, 2.6),
            ("bench_street", 1.4, -0.9, 0, 2.4), ("dumpster", 3.0, -0.4, 20, 2.2),
            ("bin", -3.4, -0.6, 0, 2.2),
        ],
        "radius_k": 1.9,
        "center_z": 2.6,
        "cameras": [("street", 4, 6), ("three_quarter", 40, 12)],
    },
}


def lookup(name):
    if name == "__wall__":
        return os.path.join(KIT, WALL)
    if name not in PIECES:
        raise SystemExit("room_kit: unknown piece %r" % name)
    return os.path.join(KIT, PIECES[name])


def reset(res, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = res
    sc.render.resolution_y = int(res * 0.62)
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.55
    world = bpy.data.worlds.new("room_world")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.10, 0.12, 0.16, 1)
    bg.inputs[1].default_value = 0.65
    return sc


def build_floor(w, d):
    mesh = bpy.data.meshes.new("floor")
    x, y = w / 2.0, d / 2.0
    mesh.from_pydata([(-x, -y, 0), (x, -y, 0), (x, y, 0), (-x, y, 0)], [], [(0, 1, 2, 3)])
    mesh.update()
    mat = bpy.data.materials.new("floor_mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.22, 0.21, 0.20, 1)
    bsdf.inputs["Roughness"].default_value = 0.8
    mesh.materials.append(mat)
    ob = bpy.data.objects.new("floor", mesh)
    bpy.context.scene.collection.objects.link(ob)


def place(piece, x, y, rot, scale=1.0, z=0.0):
    """Import one kit piece and put it at (x, y, z) with a Z rotation and optional uniform scale.

    The scale is recorded in the sidecar: a kit piece used at 2.8x is a kit piece used at 2.8x,
    and the card has to say so rather than implying the file is building-sized.
    """
    path = lookup(piece)
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.context.scene.objects if o not in before]
    for o in new:
        if o.parent is None:
            o.location = (x, y, z)
            o.rotation_mode = "XYZ"
            o.rotation_euler = (0.0, 0.0, math.radians(rot))
            o.scale = (scale, scale, scale)
    return [os.path.basename(path)]


def unpack(item):
    """Items may be (piece, x, y, rot) or (piece, x, y, rot, scale[(, z)])."""
    piece, x, y, rot = item[0], item[1], item[2], item[3]
    scale = item[4] if len(item) > 4 else 1.0
    z = item[5] if len(item) > 5 else 0.0
    return piece, x, y, rot, scale, z


WALL = "kenney_furniture/wall.glb"
WALL_H = 1.29  # metres, measured from the imported file


def wall_ring(w, d):
    """Three walls: back (far side from the camera) and the two sides. The near side stays open so
    the camera can see in; that is a photographic choice, and the sidecar says so."""
    half_w, half_d = w / 2.0, d / 2.0
    n_x = max(1, int(round(w)))
    n_y = max(1, int(round(d)))
    out = []
    for i in range(n_x):
        out.append(("__wall__", -half_w + 0.5 + i, half_d, 0))
    for j in range(n_y):
        out.append(("__wall__", -half_w, -half_d + 0.5 + j, 90))
        out.append(("__wall__", half_w, -half_d + 0.5 + j, 90))
    return out


def candle_lights(w, d, height=2.6):
    """A few soft area lights so an interior is not pitch black."""
    for (lx, ly, power) in ((-w * 0.28, d * 0.22, 210), (w * 0.28, d * 0.22, 210),
                            (0.0, -d * 0.18, 120), (0.0, d * 0.1, 90)):
        data = bpy.data.lights.new("room_light", type="AREA")
        data.energy = power
        data.size = 3.2
        ob = bpy.data.objects.new("room_light", data)
        ob.location = (lx, ly, height)
        bpy.context.scene.collection.objects.link(ob)


def camera_shot(center, radius, azimuth, elevation, path, lens=32.0):
    data = bpy.data.cameras.new("cam")
    data.lens = lens
    cam = bpy.data.objects.new("cam", data)
    bpy.context.scene.collection.objects.link(cam)
    az, el = math.radians(azimuth), math.radians(elevation)
    cam.location = center + Vector((math.cos(el) * math.sin(az),
                                    -math.cos(el) * math.cos(az),
                                    math.sin(el))) * radius
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def build_room(name, spec, outdir, res, samples):
    reset(res, samples)
    w, d = spec["floor"]
    build_floor(w, d)
    sources = set()
    for item in spec["items"]:
        piece, x, y, rot, scale, z = unpack(item)
        sources.update(place(piece, x, y, rot, scale, z))
    if spec.get("walls", True):
        for _, x, y, rot in wall_ring(w, d):
            sources.update(place("__wall__", x, y, rot))
    candle_lights(w, d)

    radius = max(w, d) * spec.get("radius_k", 0.60)
    cz = spec.get("center_z", 0.45)
    center = Vector((0.0, 0.5, cz))
    shots = []
    for label, az, el in spec["cameras"]:
        path = os.path.join(outdir, "%s_%s.png" % (name, label))
        camera_shot(center, radius, az, el, path, lens=26.0)
        shots.append(os.path.basename(path))
        print("SHOT %s %s" % (name, label))

    facts = {
        "room": name,
        "what_this_is": spec["why"],
        "provenance": "ASSEMBLED DEMO - composed at run time from the listed Kenney CC0 kit pieces. "
                      "Not a single downloadable asset, not a finished room, not imported into the game.",
        "floor_m": [w, d],
        "piece_count": len(spec["items"]),
        "walls": ("three sides enclosed with 1 m x %.2f m kit walls; the camera side is left open, "
                  "which is a photographic choice, not a modelling fact" % WALL_H)
                 if spec.get("walls", True) else "none",
        "source_files": sorted(sources),
        "placements": [dict(zip(("piece", "x", "y", "rot_z", "scale", "z"),
                                unpack(i))) for i in spec["items"]],
        "shots": shots,
        "render": {"engine": "CYCLES", "samples": samples, "resolution": [res, int(res * 0.62)]},
    }
    with open(os.path.join(outdir, "%s_room.json" % name), "w") as fh:
        json.dump(facts, fh, indent=2)
    print("ROOM %s pieces=%d shots=%d" % (name, len(spec["items"]), len(shots)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--room", action="append", default=[])
    ap.add_argument("--res", type=int, default=760)
    ap.add_argument("--samples", type=int, default=32)
    args = ap.parse_args()
    os.makedirs(args.outdir, exist_ok=True)
    names = args.room or list(ROOMS)
    for name in names:
        if name not in ROOMS:
            raise SystemExit("room_kit: unknown room %r (have %s)"
                             % (name, ", ".join(sorted(ROOMS))))
        build_room(name, ROOMS[name], args.outdir, args.res, args.samples)


main()
