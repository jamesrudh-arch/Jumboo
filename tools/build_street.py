"""
build_street.py - the street, built properly.

Places authored facades along both kerbs of a 42 m street, with real glazing, lit
interiors, road surface and night sky. Writes /tmp/street.blend so shots can be rendered
without rebuilding.
"""
import bpy, math, sys, os, random
from mathutils import Vector, Euler
sys.path.insert(0, "/home/user/Jumboo/tools")
from streetlib import mat_pbr, mat_glass, mat_lit, tex_set, box, join, HDRI
from facade import facade, curtain_wall, STOREY, GROUND

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---------------------------------------------------------------- materials
a = tex_set("Asphalt003")
M_road = mat_pbr("Road", a[0], a[1], a[2], scale=1.0)

c1 = tex_set("Concrete012"); c2 = tex_set("Concrete021"); c3 = tex_set("Concrete013")
b1 = tex_set("Bricks023");   b2 = tex_set("Bricks026")
p1 = tex_set("PavingStones001")

# mapping scale is in object space; these are metric objects so scale = 1/tile_m
M_concrete = mat_pbr("Concrete", c1[0], c1[1], c1[2], scale=1/2.6)
M_concrete2 = mat_pbr("ConcreteStained", c2[0], c2[1], c2[2], scale=1/2.2)
M_concrete3 = mat_pbr("ConcreteSmooth", c3[0], c3[1], c3[2], scale=1/3.0)
M_brick = mat_pbr("Brick", b1[0], b1[1], b1[2], scale=1/2.0)
M_brick2 = mat_pbr("Brick2", b2[0], b2[1], b2[2], scale=1/2.4)
M_pave = mat_pbr("Paving", p1[0], p1[1], p1[2], scale=1/1.8)

M_glass = mat_glass()
M_mull = mat_pbr("Mullion", c3[0], c3[1], c3[2], scale=1/1.2)
M_metal = bpy.data.materials.new("DarkMetal"); M_metal.use_nodes = True
nt = M_metal.node_tree; b = nt.nodes["Principled BSDF"]
b.inputs['Base Color'].default_value = (0.035, 0.038, 0.042, 1)
b.inputs['Metallic'].default_value = 0.85
b.inputs['Roughness'].default_value = 0.38

# lit interiors: warm tungsten, cool fluorescent, television blue
M_lit_warm = mat_lit("LitWarm", (1.0, 0.62, 0.30), 5.2)
M_lit_cool = mat_lit("LitCool", (0.62, 0.78, 0.92), 3.4)
M_lit_tv   = mat_lit("LitTV",   (0.35, 0.55, 0.85), 2.1)
LITS = [M_lit_warm, M_lit_warm, M_lit_cool, M_lit_tv]

WALLS = [M_concrete, M_concrete2, M_concrete3, M_brick, M_brick2]

# ---------------------------------------------------------------- street
ROAD_HALF = 5.6
LEN = 46.0
PAVE_W = 3.0

box("Road", -ROAD_HALF, -6, -0.18, ROAD_HALF, LEN, 0.0, M_road)
box("PaveL", -ROAD_HALF-PAVE_W, -6, 0.0, -ROAD_HALF, LEN, 0.15, M_pave)
box("PaveR",  ROAD_HALF, -6, 0.0, ROAD_HALF+PAVE_W, LEN, 0.15, M_pave)
box("KerbL", -ROAD_HALF-0.14, -6, 0.0, -ROAD_HALF, LEN, 0.15, M_concrete3)
box("KerbR",  ROAD_HALF, -6, 0.0, ROAD_HALF+0.14, LEN, 0.15, M_concrete3)

# centre line, dashed
for i in range(0, 40, 5):
    box(f"Line{i}", -0.06, 1.0+i, 0.001, 0.06, 3.2+i, 0.003,
        mat_pbr("Paint", None, None, None))

FACE_L = -ROAD_HALF - PAVE_W
FACE_R =  ROAD_HALF + PAVE_W

rng = random.Random(11)
placed = {"L": [], "R": []}
z = -5.0
for side, xface, rot in (("L", FACE_L, 90), ("R", FACE_R, -90)):
    z = -5.0
    idx = 0
    while z < LEN:
        w = rng.uniform(9.0, 15.0)
        storeys = rng.randint(3, 5)
        wallm = rng.choice(WALLS)
        modern = rng.random() < 0.28
        if modern:
            objs = curtain_wall(w, storeys, M_metal, M_glass, LITS,
                                seed=rng.randint(0,9999), name=f"{side}cw{idx}")
            wobj, gobj, lobj, h = objs
        else:
            wobj, gobj, lobj, h = facade(w, storeys, wallm, M_glass, LITS,
                                         seed=rng.randint(0,9999), name=f"{side}f{idx}")
        # Local space: width along X centred on 0, front face at y=0, wall toward +Y.
        # Left side  needs local +X -> world +Y and local +Y -> world -X  => rotZ  +90
        # Right side needs local +X -> world -Y and local +Y -> world +X  => rotZ  -90
        # Either way the facade spans world Y over [z, z+w] once centred at z + w/2.
        grp = [o for o in (wobj, gobj, lobj) if o]
        for o in grp:
            o.rotation_euler = Euler((0, 0, math.radians(rot)), 'XYZ')
            o.location = (xface, z + w * 0.5, 0.0)
        placed[side].append((z, z+w, h))
        z += w
        idx += 1

# ---------------------------------------------------------------- world
wpath = f"{HDRI}/cobblestone_street_night_2k.hdr"
wd = bpy.data.worlds.new("Night"); sc.world = wd; wd.use_nodes = True
nt = wd.node_tree; nt.nodes.clear()
wo = nt.nodes.new("ShaderNodeOutputWorld")
bg = nt.nodes.new("ShaderNodeBackground")
env = nt.nodes.new("ShaderNodeTexEnvironment")
env.image = bpy.data.images.load(wpath)
bg.inputs['Strength'].default_value = 1.15
nt.links.new(env.outputs[0], bg.inputs['Color'])
nt.links.new(bg.outputs[0], wo.inputs['Surface'])

# ---------------------------------------------------------------- lamps
for i, lz in enumerate(range(4, 44, 11)):
    for sx in (-ROAD_HALF-0.9, ROAD_HALF+0.9):
        ld = bpy.data.lights.new(f"lamp{i}{sx:.0f}", 'AREA')
        ld.shape = 'RECTANGLE'; ld.size = 0.42; ld.size_y = 0.16
        ld.energy = 130.0; ld.color = (1.0, 0.70, 0.40)
        lo = bpy.data.objects.new(f"lamp{i}{sx:.0f}", ld)
        lo.location = (sx, lz, 5.6)
        lo.rotation_euler = Euler((math.radians(90), 0, 0))
        bpy.context.collection.objects.link(lo)
        # the fixture
        box(f"fix{i}{sx:.0f}", sx-0.24, lz-0.10, 5.62, sx+0.24, lz+0.10, 5.68, M_metal)

bpy.ops.wm.save_as_mainfile(filepath="/tmp/street.blend")
print("WROTE /tmp/street.blend", flush=True)
