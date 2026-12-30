#!/usr/bin/env python3
"""Create the original M02 collection van and Ashfield market/garage dressing in Blender 5.2.5.

All meshes, lettering and base-colour maps are authored by this script. The editable .blend is retained;
the GLB is the actual Godot mission asset, not a disconnected demo.
"""
from __future__ import annotations

import argparse
import array
import math
import random
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[2]


def arguments() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--out", default=str(ROOT / "game/assets/models/m02_collection_route.glb"))
    p.add_argument("--blend-source", default=str(ROOT / "game/assets/source_blend/m02_collection_route.blend"))
    p.add_argument("--preview", default=str(ROOT / "production/runs/run18/evidence/m02_collection_route_blender.png"))
    return p.parse_args(argv)


def mat(name: str, color: tuple[float, float, float, float], rough=0.65, metal=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


def grain_material(name: str, base: tuple[float, float, float], seed: int):
    size = 256
    rng = random.Random(seed)
    pixels = array.array("f")
    for y in range(size):
        v = y / (size - 1)
        for x in range(size):
            u = x / (size - 1)
            n = rng.random() - .5
            streak = math.sin(u * 112 + math.sin(v * 8) * 2) * .018 + n * .018
            pixels.extend((max(0, base[0] + streak), max(0, base[1] + streak), max(0, base[2] + streak), 1.0))
    image = bpy.data.images.new(name + " authored base colour", width=size, height=size, alpha=False)
    image.pixels.foreach_set(pixels)
    image.filepath_raw = str(ROOT / "game/assets/models" / (name.lower().replace(" ", "_") + "_basecolor.png"))
    image.file_format = "PNG"
    image.save()
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*base, 1)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.name = "Original generated base colour"
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = .74
    return m


def finish(obj, material, bevel=0.0):
    if material:
        obj.data.materials.append(material)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel and obj.type == "MESH":
        mod = obj.modifiers.new("Soft manufactured edges", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    return obj


def cube(name, loc, dims, material, bevel=.02, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = dims
    finish(o, material, bevel)
    if parent:
        o.parent = parent
    return o


def cyl(name, loc, radius, depth, material, axis="Y", verts=32, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    o = bpy.context.object
    o.name = name
    if axis == "X": o.rotation_euler[1] = math.pi / 2
    elif axis == "Z": o.rotation_euler[0] = math.pi / 2
    finish(o, material, .008)
    if parent: o.parent = parent
    return o


def text_mesh(body, name, loc, size, material, parent, rotation=(math.pi / 2, 0, 0)):
    cu = bpy.data.curves.new(name + " lettering", "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = .0008
    obj = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rotation
    obj.data.materials.append(material)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    obj.parent = parent
    return obj


def join_material_batches(objects, name, parent):
    meshes = [o for o in objects if o and o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes: o.select_set(True)
    active = meshes[0]
    bpy.context.view_layer.objects.active = active
    bpy.ops.object.join()
    active.name = name
    active.parent = parent
    return active


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body_mat = grain_material("Ashfield collection van enamel", (.16, .22, .19), 733)
    canopy = grain_material("Ashfield market canvas", (.47, .28, .12), 947)
    wood = grain_material("Market stall weathered hardwood", (.20, .105, .05), 417)
    rubber = mat("Road tyre rubber", (.025, .029, .027, 1), .9)
    glass = mat("Smoky cab glass", (.035, .085, .092, 1), .19, .18)
    metal = mat("Oxidised working steel", (.20, .22, .20, 1), .48, .7)
    ivory = mat("Aged route lettering", (.84, .72, .49, 1), .7)
    amber = mat("Route lamps amber", (.95, .39, .045, 1), .32, .1)
    crate_mat = mat("Crate faded green", (.18, .235, .15, 1), .85)
    cloth_dark = mat("Deep awning shade", (.13, .12, .095, 1), .88)

    # The delivery van is a parentable, independently moving, purpose-built vehicle asset.
    van = bpy.data.objects.new("CollectionVan", None)
    bpy.context.collection.objects.link(van)
    van.empty_display_type = "PLAIN_AXES"
    van.empty_display_size = .35
    van["asset_role"] = "M02 moving collection vehicle"
    van["door_hinge_axis"] = "local Y"
    parts = []
    # Load-bearing chassis, cab, long cargo shell and raised roof pressing.
    parts.append(cube("Van ladder chassis", (0, .62, 0), (1.74, .22, 4.12), metal, .05, van))
    parts.append(cube("Van cargo shell", (0, 1.47, -.50), (1.78, 1.53, 2.55), body_mat, .12, van))
    parts.append(cube("Van cab bonnet", (0, 1.06, 1.49), (1.73, .47, .91), body_mat, .09, van))
    parts.append(cube("Van cab roof", (0, 1.91, 1.00), (1.70, .16, 1.12), body_mat, .06, van))
    # Real window apertures are dark glazing framed inside the cab shape; split A-pillars provide depth.
    parts.append(cube("Windshield laminated glass", (0, 1.59, 1.506), (1.42, .56, .035), glass, .025, van))
    for side in (-1, 1):
        parts.append(cube("Cab side glazing", (side*.864, 1.61, 1.04), (.026, .50, .76), glass, .025, van))
        parts.append(cube("Front door panel", (side*.89, 1.02, .96), (.055, .69, .75), body_mat, .025, van))
        parts.append(cube("Door handle", (side*.925, 1.25, .84), (.025, .035, .17), metal, .008, van))
        parts.append(cube("Wing mirror arm", (side*.95, 1.62, 1.54), (.24, .035, .045), metal, .012, van))
        parts.append(cube("Wing mirror housing", (side*1.06, 1.65, 1.58), (.075, .18, .24), metal, .04, van))
        # Front/rear tyres with raised sidewalls and inset metal hubs.
        for z in (1.30, -1.53):
            cyl("Van all-weather tyre", (side*.89, .56, z), .39, .24, rubber, "X", 40, van)
            cyl("Pressed steel wheel rim", (side*1.02, .56, z), .235, .018, metal, "X", 32, van)
            cyl("Wheel hub cap", (side*1.033, .56, z), .095, .025, ivory, "X", 24, van)
        parts.append(cube("Side protection rub rail", (side*.91, .83, -.30), (.07, .13, 2.35), metal, .018, van))
        # Cargo side panel ribs read as stamped commercial bodywork rather than a toy cube.
        for z in (-1.45, -1.05, -.65, -.25, .15, .55):
            parts.append(cube("Cargo shell stamped rib", (side*.902, 1.47, z), (.035, 1.28, .045), metal, .012, van))
    # Front fascia and back step.
    parts.append(cube("Front bumper", (0, .70, 1.99), (1.88, .22, .18), metal, .045, van))
    parts.append(cube("Rear step bumper", (0, .54, -1.93), (1.92, .18, .19), metal, .04, van))
    for x in (-.64, .64):
        parts.append(cube("Headlamp lens", (x, 1.02, 1.97), (.27, .17, .035), ivory, .035, van))
        parts.append(cube("Amber turn signal", (x*1.22, .99, 1.973), (.08, .14, .03), amber, .02, van))
        parts.append(cube("Rear lamp cluster", (x, 1.13, -1.795), (.16, .37, .065), amber, .035, van))
    # Cargo door is a separate hinged child, animated open in M02's quiet intercept branch.
    hinge = bpy.data.objects.new("CargoDoorHinge", None)
    bpy.context.collection.objects.link(hinge)
    hinge.parent = van
    hinge.location = (0, 2.20, -1.80)
    hinge["animation_contract"] = "Godot rotates this parent on local Y"
    door_parts = []
    door_parts.append(cube("Two-panel rear cargo door", (0, -.76, 0), (1.72, 1.48, .08), body_mat, .06, hinge))
    for x in (-.52, -.18, .18, .52):
        door_parts.append(cube("Rear door pressed rib", (x, -.76, -.05), (.045, 1.20, .025), metal, .01, hinge))
    for x in (-.76, .76):
        door_parts.append(cube("Rear door hinge plate", (x, -.76, -.075), (.10, .22, .035), metal, .014, hinge))
    join_material_batches(door_parts, "CargoDoorMesh", hinge)
    text_mesh("ASHFIELD COLLECTION", "Route mark on left side", (-.75, 1.67, -.23), .145, ivory, van)
    text_mesh("ROUTE 07", "Route number on left side", (-.48, 1.40, -.23), .12, ivory, van)
    text_mesh("7", "Roof route number", (-.10, 2.02, -.55), .34, ivory, van, rotation=(0, 0, 0))
    join_material_batches(parts, "CollectionVanBodywork", van)

    # Reusable market stall: hand-built counter, braced posts, awning valance, shaded interior and stock crates.
    market = bpy.data.objects.new("AshfieldMarketStall", None)
    bpy.context.collection.objects.link(market)
    market.empty_display_type = "PLAIN_AXES"
    market["asset_role"] = "M02 searchable market stop and route landmark"
    mp = []
    mp += [cube("Stall counter timber carcass", (0, .88, 0), (2.35, .80, .77), wood, .055, market),
           cube("Stall counter worn worktop", (0, 1.31, 0), (2.48, .09, .87), metal, .025, market),
           cube("Awning canopy", (0, 2.20, -.14), (2.75, .12, 1.55), canopy, .06, market),
           cube("Awning dark underside", (0, 2.115, -.14), (2.53, .025, 1.34), cloth_dark, .02, market),
           cube("Market nameboard", (0, 1.83, .40), (1.72, .34, .07), wood, .025, market)]
    for x in (-1.21, 1.21):
        mp += [cube("Awning support upright", (x, 1.65, -.32), (.075, 1.20, .075), metal, .018, market),
               cube("Awning corner brace", (x*.82, 1.86, -.26), (.62, .055, .055), wood, .018, market)]
    for x in (-.88, -.45, 0, .45, .88):
        mp.append(cube("Awning scalloped valance", (x, 2.03, .61), (.36, .24, .075), canopy, .055, market))
    for i in range(3):
        for j in range(2):
            x = -.75 + i*.75
            z = -.17 + j*.40
            mp.append(cube("Stacked produce crate", (x, 1.48, z), (.54, .28, .34), crate_mat, .025, market))
            for rib in (-.19, 0, .19):
                mp.append(cube("Crate slat detail", (x+rib, 1.48, z+.177), (.025, .20, .018), wood, .004, market))
    text_mesh("MARKET 14", "Market stall sign", (-.56, 1.80, .445), .20, ivory, market)
    join_material_batches(mp, "AshfieldMarketStallMesh", market)

    # Garage frontage kit: shutter guides, steel lintel and stained concrete jambs, for M02's final intercept.
    garage = bpy.data.objects.new("CollectionGarageKit", None)
    bpy.context.collection.objects.link(garage)
    gp = []
    concrete = mat("Stained Ashfield concrete", (.29, .285, .25, 1), .93)
    shutter = mat("Corrugated roller shutter steel", (.15, .17, .155, 1), .66, .55)
    gp += [cube("Garage lintel", (0, 3.15, 0), (5.8, .38, .46), concrete, .05, garage),
           cube("Garage left jamb", (-2.72, 1.50, 0), (.34, 3.0, .45), concrete, .035, garage),
           cube("Garage right jamb", (2.72, 1.50, 0), (.34, 3.0, .45), concrete, .035, garage),
           cube("Collection garage shutter", (0, 1.48, -.08), (5.05, 2.78, .095), shutter, .025, garage),
           cube("Roller drum fascia", (0, 2.99, -.15), (5.15, .20, .22), metal, .04, garage),
           cube("Garage warning stripe", (0, .20, -.14), (4.98, .12, .018), amber, .018, garage)]
    for y in [0.38 + i*.22 for i in range(12)]:
        gp.append(cube("Roller shutter horizontal slat", (0, y, -.141), (4.98, .025, .018), metal, .006, garage))
    for x in (-2.50, 2.50):
        gp.append(cube("Garage wall lamp housing", (x, 2.56, -.33), (.20, .29, .20), metal, .03, garage))
        gp.append(cube("Garage sodium lamp lens", (x, 2.50, -.45), (.11, .09, .025), amber, .018, garage))
    text_mesh("ROUTE 07  /  COLLECTIONS", "Garage route board lettering", (-2.22, 2.66, -.33), .215, ivory, garage)
    join_material_batches(gp, "CollectionGarageFacadeMesh", garage)

    # Move collection group to scene origin; other assets remain origin-centred and are placed by mission script.
    # Save source with editability and all generated images packed.
    for image in bpy.data.images:
        if image.source == "GENERATED":
            image.pack()
    return van, market, garage


def render_preview(out: Path):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1400
    scene.render.resolution_y = 860
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(out)
    scene.render.film_transparent = False
    if scene.world is None: scene.world = bpy.data.worlds.new("M02 preview world")
    scene.world.color = (.022, .028, .037)
    scene.world.use_nodes = True
    world_bg = scene.world.node_tree.nodes.get("Background")
    world_bg.inputs["Color"].default_value = (.095, .115, .13, 1.0)
    world_bg.inputs["Strength"].default_value = .42
    light_data = bpy.data.lights.new("Warm market practical", "AREA")
    light_data.energy = 4200
    light_data.shape = "DISK"
    light_data.size = 6
    light = bpy.data.objects.new("Warm market practical", light_data)
    scene.collection.objects.link(light)
    light.location = (2.8, -1.5, 9.5)
    light.rotation_euler = (math.radians(18), 0, math.radians(23))
    fill_data = bpy.data.lights.new("Cool open-street fill", "AREA")
    fill_data.energy = 2600
    fill_data.shape = "DISK"
    fill_data.size = 8
    fill = bpy.data.objects.new("Cool open-street fill", fill_data)
    scene.collection.objects.link(fill)
    fill.location = (-9.0, 3.0, 5.0)
    fill.rotation_euler = (math.radians(28), 0, math.radians(-44))
    floor_mat = bpy.data.materials.new("Preview stained asphalt")
    floor_mat.diffuse_color = (.065, .072, .069, 1)
    floor_mat.use_nodes = True
    floor_mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (.065, .072, .069, 1)
    floor_mat.node_tree.nodes.get("Principled BSDF").inputs["Roughness"].default_value = .92
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, -.10))
    floor = bpy.context.object
    floor.name = "Preview-only stained asphalt ground"
    floor.dimensions = (21, 16, 1)
    finish(floor, None)
    floor.data.materials.append(floor_mat)
    camera_data = bpy.data.cameras.new("Collection route asset preview camera")
    camera = bpy.data.objects.new("Collection route asset preview camera", camera_data)
    scene.collection.objects.link(camera)
    camera.location = (11.0, -15.0, 10.0)
    camera.rotation_euler = ((Vector((0, -0.4, 1.35)) - camera.location).to_track_quat("-Z", "Y")).to_euler()
    camera_data.lens = 42
    scene.camera = camera
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    # Hide the mission-only garage far from the preview focus; show the van and stall together.
    bpy.ops.render.render(write_still=True)


def main() -> int:
    if tuple(bpy.app.version)[:3] != (5, 2, 5):
        raise RuntimeError("Expected Blender 5.2.5 LTS, got %s" % bpy.app.version_string)
    args = arguments()
    out = Path(args.out).resolve()
    source = Path(args.blend_source).resolve()
    preview = Path(args.preview).resolve()
    for path in (out, source, preview): path.parent.mkdir(parents=True, exist_ok=True)
    van, market, garage = build()
    # Blender is Z-up; the authored blockout dimensions were laid out Y-up, so rotate the asset groups
    # into proper Blender world orientation before preview, source save and GLB export.
    for group in (van, market, garage):
        group.rotation_euler[0] = math.pi / 2
    # Authoring source preserves the whole editable scene and generated images; remove preview rigs from it.
    bpy.ops.wm.save_as_mainfile(filepath=str(source), compress=True)
    # For a composed asset-preview render, place the independent environment kits beside the van in plan view.
    market.location = (4.0, 0, 0)
    garage.location = (-5.0, 0, 0)
    garage.rotation_euler[2] = math.pi
    render_preview(preview)
    # Export clean, origin-centred reusable roots; preview-only staging offsets/yaw must not leak into gameplay.
    market.location = (0, 0, 0)
    garage.location = (0, 0, 0)
    garage.rotation_euler[2] = 0
    # Export independent scene nodes: the van hierarchy animates in Godot, market props can be instanced per stop.
    bpy.ops.object.select_all(action="DESELECT")
    for group in [van, market, garage]:
        group.select_set(True)
        for child in group.children_recursive:
            child.select_set(True)
    bpy.context.view_layer.objects.active = van
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_image_format="AUTO",
                              export_materials="EXPORT", export_cameras=False, export_lights=False)
    print("M02ASSET Blender=%s van_parts=%d market_mesh=%s garage_mesh=%s GLB=%s bytes=%d" % (
        bpy.app.version_string, len(van.children_recursive), market.children[0].name, garage.children[0].name, out, out.stat().st_size))
    print("M02ASSET editable_source=%s bytes=%d preview=%s" % (source, source.stat().st_size, preview))
    print("M02ASSET result=PASS authored vehicle and environment kit exported")
    return 0


if __name__ == "__main__":
    from mathutils import Vector
    raise SystemExit(main())
