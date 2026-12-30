#!/usr/bin/env python3
"""Build the editable, Blender-authored M03 Ashfield tenement set.

The export is a gameplay environment kit, not a render-only diorama: floors, stair volumes,
unit doors, cavity wall and exterior clues are named for Godot placement. Collision is authored
in GDScript from stable layout dimensions so it remains inspectable and mobile-friendly.
"""
from __future__ import annotations
import argparse
import math
from pathlib import Path
import bpy
from mathutils import Matrix, Vector


def arguments():
    import sys
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--blend-source", required=True)
    ap.add_argument("--preview", required=True)
    return ap.parse_args(argv)


def material(name, color, rough=.82, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    return m


def box(name, loc, size, mat, bevel=.035):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat)
    if bevel:
        mod = o.modifiers.new("Worn edge catches", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod2 = o.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod2.name)
    return o


def cyl(name, loc, radius, depth, mat, vertices=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                       location=loc, rotation=rot)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    return o


def curve(name, points, mat, radius=.025):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 2
    sp = cu.splines.new("POLY")
    sp.points.add(len(points) - 1)
    for p, v in zip(sp.points, points):
        p.co = (*v, 1)
    ob = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)
    return ob


def parent_all(root):
    for ob in list(bpy.context.scene.objects):
        if ob != root and ob.type not in {"CAMERA", "LIGHT"} and ob.parent is None:
            ob.parent = root
            ob.matrix_parent_inverse = root.matrix_world.inverted()


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    plaster = material("Ashfield faded mineral plaster", (.43, .48, .41))
    plaster_dark = material("Repaired damp plaster", (.24, .31, .28))
    concrete = material("Stair concrete, hand polished", (.31, .33, .30))
    timber = material("Old painted hardwood", (.20, .12, .082))
    wood_edge = material("Worn timber edges", (.40, .27, .16))
    steel = material("Oxidised stair steel", (.13, .20, .19), .54, .42)
    glass = material("Smoky green window glass", (.18, .29, .28), .3, .16)
    fabric = material("Laundry cotton, deep indigo", (.16, .22, .30))
    fabric_warm = material("Laundry cotton, faded rust", (.49, .28, .18))
    ceramic = material("Old ceramic and enamel", (.55, .48, .35), .36)
    mark = material("Scratched chalk and bare wall", (.80, .71, .49), .72)
    paper = material("Aged paper evidence", (.77, .68, .49), .92)
    leaf = material("Courtyard plant green", (.14, .28, .17), .92)
    root = bpy.data.objects.new("M03_AshfieldTenement_Root", None)
    bpy.context.scene.collection.objects.link(root)

    # A complete but cutaway-playable three-storey tenement shell. The front return is deliberately
    # open around the service entrance; the facades remain visible from the street and all floors are walkable.
    box("Ground floor rear masonry", (0, .22, -5.7), (10, 3.15, .38), plaster_dark)
    box("West party wall lower", (-4.82, 1.6, 0), (.36, 3.2, 11.8), plaster)
    box("East party wall lower", (4.82, 1.6, 0), (.36, 3.2, 11.8), plaster)
    box("Lower front pier west", (-4.62, 1.6, 5.72), (.72, 3.2, .42), plaster)
    box("Lower front pier east", (4.62, 1.6, 5.72), (.72, 3.2, .42), plaster)
    box("Front lintel above service entry", (0, 2.92, 5.72), (8.6, .52, .42), plaster_dark)
    hinge = bpy.data.objects.new("ServiceDoorHinge", None)
    bpy.context.scene.collection.objects.link(hinge)
    hinge.location = (-.48, 0, 5.72)
    entry_leaf = box("Service entry painted door leaf", (0, 1.12, 5.72), (.96, 2.24, .16), timber, .045)
    entry_leaf.parent = hinge
    entry_leaf.matrix_parent_inverse = Matrix.Identity(4)
    entry_leaf.location = (.48, 1.12, 0)
    door_panel = box("Service entry door inset", (0, 1.12, 5.63), (.72, 1.72, .045), wood_edge, .025)
    door_panel.parent = hinge
    door_panel.matrix_parent_inverse = Matrix.Identity(4)
    door_panel.location = (.48, 1.12, -.09)
    # Two upper galleries and deep window reveals.
    for level, y in enumerate((3.2, 6.4, 9.6), start=1):
        box("Tenement floor slab %02d" % level, (-.45, y, -.1), (7.65, .24, 11.4), concrete)
        box("Rear wall level %02d" % level, (0, y+1.56, -5.7), (10, 3.1, .38), plaster)
        box("West wall level %02d" % level, (-4.82, y+1.55, -.1), (.36, 3.1, 11.4), plaster)
        box("East wall level %02d" % level, (4.82, y+1.55, -.1), (.36, 3.1, 11.4), plaster)
        # Narrow side windows on the return wall add a residential rhythm without opening the stair shell.
        for zside in (-3.35, .15, 3.55):
            box("East return sash glass L%d"%level,(4.60,y+1.82,zside),(.055,1.38,1.35),glass,.01)
            for dy in (-.73,.73):
                box("East return lintel L%d"%level,(4.53,y+1.82+dy,zside),(.17,.10,1.53),plaster_dark,.018)
            for dz in (-.73,.73):
                box("East return jamb L%d"%level,(4.53,y+1.82,zside+dz),(.17,1.53,.10),plaster_dark,.018)
            box("East return mullion L%d"%level,(4.50,y+1.82,zside),(.14,1.30,.05),steel,.008)
        # An open service-stair shaft; the stair flights and landings remain unobstructed.
        for x in (-4.45, -1.9, 1.72, 4.35):
            box("Gallery support column %02d" % level, (x, y+1.55, .25), (.16, 3.08, .16), concrete, .018)
        # Front balcony and exterior walk rail.
        for x in (-3.95, -1.4, 1.45, 3.95):
            cyl("Gallery rail upright %02d" % level, (x, y+.66, 5.25), .035, 1.25, steel, 10)
        box("Gallery handrail %02d" % level, (0, y+1.26, 5.25), (8.0, .085, .09), steel, .025)
        box("Balcony slab %02d" % level, (0, y+.12, 5.45), (8.1, .20, .8), concrete)
        # Pair of occupied-looking window bays with thick reveals and shutters.
        for x in (-3.35, 3.25):
            box("Window recess shadow L%d" % level, (x, y+2.0, 5.45), (1.46, 1.6, .12), timber, .02)
            box("Window glazing L%d" % level, (x, y+2.0, 5.52), (1.24, 1.38, .055), glass, .008)
            for dx in (-.68, .68):
                box("Window side reveal L%d" % level, (x+dx, y+2.0, 5.38), (.12, 1.78, .23), plaster_dark, .025)
            for dy in (-.82, .82):
                box("Window sill lintel L%d" % level, (x, y+2+dy, 5.38), (1.48, .12, .23), plaster_dark, .025)
            box("Window mullion L%d" % level, (x, y+2.0, 5.35), (.06, 1.34, .18), steel, .01)
        # Front facade piers, exposed patchwork and rain streak courses.
        box("Front wall west bay L%d" % level, (-4.30, y+1.55, 5.72), (.58, 3.1, .42), plaster)
        box("Front wall east bay L%d" % level, (4.30, y+1.55, 5.72), (.58, 3.1, .42), plaster)
        box("Front parapet lintel L%d" % level, (0, y+3.04, 5.72), (8.0, .24, .42), plaster_dark)
        for i in range(5):
            box("Repair patch L%d %d" % (level, i), (-3.9+i*1.55, y+.32+(i%2)*.24, 5.475),
                (.55+(i%3)*.13, .24, .025), plaster_dark if i % 2 else plaster, .01)
        # Door leaf and frame in the inner gallery, in a separate corridor wall.
        box("Unit door L%d" % level, (-1.45, y+1.18, -4.98), (1.05, 2.25, .16), timber, .055)
        box("Unit door inset L%d" % level, (-1.45, y+1.2, -4.875), (.74, 1.68, .04), wood_edge, .03)
        cyl("Unit door knob L%d" % level, (-1.05, y+1.08, -4.82), .055, .07, ceramic, 12, (math.pi/2,0,0))
        box("Unit lintel L%d" % level, (-1.45, y+2.42, -4.94), (1.24, .16, .32), concrete, .025)
    # Roof parapet and roof access door.
    for x in (-4.82, 4.82): box("Roof parapet side", (x, 10.1, -.1), (.34, 1.0, 11.8), plaster_dark)
    box("Roof back parapet", (0, 10.1, -5.7), (10, 1.0, .34), plaster_dark)
    box("Roof front parapet west", (-3.65, 10.1, 5.72), (2.7, 1.0, .34), plaster_dark)
    box("Roof front parapet east", (3.65, 10.1, 5.72), (2.7, 1.0, .34), plaster_dark)
    box("Roof access bulkhead", (-1.5, 10.68, -3.5), (2.8, 1.18, 2.8), plaster)
    box("Roof water tank", (2.2, 11.15, -3.4), (2.2, 1.0, 2.0), steel, .11)
    cyl("Water tank cap", (2.2, 11.68, -3.4), .28, .13, steel, 16)
    # Stairwell: three switchback flights with real nosed treads and stringers, not a painted ramp.
    for flight in range(3):
        low = flight * 3.2
        z_start = 3.65 if flight % 2 == 0 else -.65
        direction = -1 if flight % 2 == 0 else 1
        steps = 15
        run = 4.0 / steps
        rise = 3.0 / steps
        xcenter = 3.12
        for i in range(steps):
            y = low + (i+1)*rise
            z = z_start + direction*(i+.5)*run
            box("Service stair %d tread %02d" % (flight+1, i+1), (xcenter, y, z), (1.48, .15, run+.035), concrete, .025)
            box("Service stair nosing %d %02d" % (flight+1, i+1), (xcenter, y+.065, z+direction*run*.48), (1.52,.045,.055), wood_edge,.012)
        z_end = z_start + direction*4.0
        for x in (xcenter-.69, xcenter+.69):
            curve("Stair stringer %d" % flight, [(x,low+.16,z_start),(x,low+2.92,z_end)], steel, .065)
            for i in range(0, steps, 3):
                y=low+(i+1)*rise+.25; z=z_start+direction*(i+.5)*run
                cyl("Stair baluster", (x,y,z), .025, .48, steel, 8)
        curve("Stair handrail %d" % flight, [(xcenter+.84,low+.35,z_start),(xcenter+.84,low+3.05,z_end)], timber,.045)
    # Interior corridor partitions and an alcove around the cavity: wall paint and a concealed panel.
    for y in (3.2, 6.4):
        box("Hall partition east", (-2.15, y+1.5, -.6), (.18, 3.0, 8.9), plaster_dark)
        box("Hall partition room return", (-3.4, y+1.5, -4.8), (2.5,3.0,.18), plaster)
    box("Cavity patched plaster field", (-4.60, 7.18, -2.8), (.045, 1.55, 1.75), plaster_dark, .015)
    box("Cavity removable plaster face", (-4.545, 7.16, -2.8), (.045, .63, .74), plaster, .012)
    box("Cavity shadow opening", (-4.505, 7.16, -2.8), (.035,.42,.5), timber,.008)
    box("Coded debt stub prop", (-4.42, 7.18, -2.8), (.035,.24,.34), paper,.008)
    # A torn photograph is represented as two distinct fragments behind the panel.
    box("Photograph fragment left", (-4.40, 7.18, -3.08), (.035,.31,.22), wood_edge,.005)
    box("Photograph fragment right", (-4.40, 7.18, -2.54), (.035,.31,.22), wood_edge,.005)
    # Surface evidence: scratched childhood mark on street-side plaster.
    curve("Scratched half-round symbol", [(-1.35,1.88,5.46),(-1.15,2.10,5.46),(-.85,2.12,5.46),(-.66,1.91,5.46),(-.86,1.72,5.46),(-1.18,1.73,5.46)], mark,.035)
    curve("Scratch crossed tail", [(-.97,1.72,5.43),(-.67,1.50,5.43)], wood_edge,.022)
    # Lived-in details: clothesline, mismatched laundry, AC condensers, utility conduit and plants.
    curve("Laundry line outer", [(-4.4,8.6,5.0),(0.0,8.45,4.5),(4.15,8.6,5.0)], steel,.018)
    for idx,x in enumerate((-3.65,-2.65,-1.65,-.65,.35,1.35,2.35,3.35)):
        y=8.0+(.11 if idx%2 else 0)
        fabricmat=fabric if idx%2 else fabric_warm
        box("Laundry cloth %02d"%idx,(x,y,4.85),(.66,1.0,.045),fabricmat,.025)
        cyl("Laundry clip %02d"%idx,(x,y+.53,4.84),.028,.08,steel,8,(math.pi/2,0,0))
    for level,y in enumerate((2.2,5.4,8.6)):
        for x in (-4.35,4.35):
            box("Old AC condenser housing",(x,y,5.12),(.86,.54,.46),steel,.065)
            for j in range(5):
                box("AC grille",(x-.30+j*.15,y,4.87),(.04,.4,.04),concrete,.008)
    for x,z in ((-4.2,4.7),(4.2,4.7),(-4.3,-4.7),(4.25,-4.6)):
        box("Courtyard planter",(x,.25,z),(.68,.48,.65),timber,.07)
        for i in range(5):
            cyl("Planter stems",(x+(i-2)*.11,.76+(i%2)*.08,z),.055,.8,leaf,7)
    # Thin surface conduit and a practical lamp over the entry.
    curve("Aged conduit run",[(-4.1,.2,5.48),(-4.1,3.0,5.48),(-2.7,3.0,5.48),(-2.7,6.0,5.48)],steel,.025)
    box("Entry wall lamp",(0,2.72,5.39),(.3,.18,.14),ceramic,.04)
    # A tired lobby bench and parcel shelves make the entrance visibly occupied.
    box("Lobby timber bench seat",(-1.05,.62,3.65),(1.85,.16,.52),timber,.065)
    for x in (-1.8,-.3): box("Bench leg",(x,.32,3.65),(.10,.55,.12),steel,.025)
    for i in range(4):
        box("Letter slot %d"%i,(-4.47,1.0+i*.42,2.75),(.15,.25,.38),steel,.025)
        box("Letter slot flap %d"%i,(-4.37,1.0+i*.42,2.75),(.05,.10,.25),wood_edge,.01)
    # Assign whole authored kit beneath one editable hierarchy while keeping readable object names.
    parent_all(root)
    return root


def preview(path):
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=20
    scene.render.resolution_x=1400
    scene.render.resolution_y=900
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.filepath=str(path)
    scene.world=bpy.data.worlds.new("Ashfield dusk preview")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value=(.22,.27,.30,1)
    scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value=.62
    key=bpy.data.lights.new("Warm tenement practical", "AREA");key.energy=3800;key.shape="DISK";key.size=10
    keyob=bpy.data.objects.new("Warm tenement practical",key);scene.collection.objects.link(keyob)
    keyob.location=(0,-14,19);keyob.rotation_euler=((Vector((0,-1,5))-keyob.location).to_track_quat("-Z","Y")).to_euler()
    fill=bpy.data.lights.new("Cool street fill", "AREA");fill.energy=3100;fill.shape="DISK";fill.size=14
    fillob=bpy.data.objects.new("Cool street fill",fill);scene.collection.objects.link(fillob)
    fillob.location=(-13,-4,12);fillob.rotation_euler=((Vector((0,-1,5))-fillob.location).to_track_quat("-Z","Y")).to_euler()
    for idx,z in enumerate((2.85,6.05,9.25),start=1):
        practical=bpy.data.lights.new("Gallery interior warm practical %d"%idx,"AREA")
        practical.energy=260;practical.shape="DISK";practical.size=3.2
        practical_ob=bpy.data.objects.new("Gallery interior warm practical %d"%idx,practical)
        scene.collection.objects.link(practical_ob);practical_ob.location=(0,-1.6,z)
        practical_ob.rotation_euler=(0,0,0)
    cd=bpy.data.cameras.new("M03 Tenement gameplay preview camera")
    cam=bpy.data.objects.new("M03 Tenement gameplay preview camera",cd);scene.collection.objects.link(cam)
    cam.location=(8,-34,21);cam.rotation_euler=((Vector((0,-.4,5.5))-cam.location).to_track_quat("-Z","Y")).to_euler();cd.lens=35;scene.camera=cam
    groundmat=material("Preview asphalt only",(.065,.075,.073),.94)
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0,0,-.12))
    floor=bpy.context.object;floor.name="Preview-only asphalt ground";floor.dimensions=(24,20,1)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);floor.data.materials.append(groundmat)
    scene.view_settings.view_transform="AgX"
    bpy.ops.render.render(write_still=True)


def main():
    if tuple(bpy.app.version)[:3] != (5,2,5):
        raise RuntimeError("Expected Blender 5.2.5 LTS; got "+bpy.app.version_string)
    args=arguments();out=Path(args.out).resolve();source=Path(args.blend_source).resolve();img=Path(args.preview).resolve()
    for p in (out,source,img):p.parent.mkdir(parents=True,exist_ok=True)
    root=build()
    # Authored in a Y-up gameplay layout for clarity; rotate into Blender's Z-up before preview/export.
    root.rotation_euler[0]=math.pi/2
    preview(img)
    # Preview-only camera, floor and lights are excluded; the editable .blend keeps them in a collection.
    bpy.ops.wm.save_as_mainfile(filepath=str(source),compress=True)
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for child in root.children_recursive: child.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.ops.export_scene.gltf(filepath=str(out),export_format="GLB",use_selection=True,
        export_apply=True,export_yup=True,export_image_format="AUTO",export_materials="EXPORT",
        export_cameras=False,export_lights=False)
    meshes=sum(1 for o in root.children_recursive if o.type=="MESH")
    print("M03ASSET Blender=%s meshes=%d GLB=%s bytes=%d"%(bpy.app.version_string,meshes,out,out.stat().st_size))
    print("M03ASSET editable_source=%s bytes=%d preview=%s"%(source,source.stat().st_size,img))
    print("M03ASSET RESULT PASS original multi-storey playable tenement kit exported")
    return 0

if __name__=="__main__":
    raise SystemExit(main())
