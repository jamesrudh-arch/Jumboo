import sys, os, math, random
sys.path.insert(0, "/tmp/bpyx"); sys.path.insert(0, "/tmp/numpy_extra")
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
random.seed(11)
A = "/home/user/Jumboo/assets"

# ---------- sky ----------
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
nt = w.node_tree; nt.nodes.clear()
env = nt.nodes.new("ShaderNodeTexEnvironment")
env.image = bpy.data.images.load(f"{A}/sky/overcast_industrial_courtyard_1k.hdr")
bg = nt.nodes.new("ShaderNodeBackground"); bg.inputs["Strength"].default_value = 0.85
out = nt.nodes.new("ShaderNodeOutputWorld")
nt.links.new(env.outputs["Color"], bg.inputs["Color"])
nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

def tex_mat(folder, name, rough=0.8, repeat=(1,1)):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    for key, suffix, cs in (("Base Color","Color",'sRGB'), ("Roughness","Roughness",'Non-Color')):
        fp = f"{folder}/{name}_{suffix}.jpg"
        if not os.path.exists(fp): continue
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(fp)
        n.image.colorspace_settings.name = cs
        mp = nt.nodes.new("ShaderNodeMapping"); tc = nt.nodes.new("ShaderNodeTexCoord")
        mp.inputs["Scale"].default_value = (repeat[0], repeat[1], 1)
        nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        if key == "Roughness":
            n.image.colorspace_settings.name = 'Non-Color'
            nt.links.new(n.outputs["Color"], b.inputs["Roughness"])
        else:
            nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
    fp = f"{folder}/{name}_NormalGL.jpg"
    if os.path.exists(fp):
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(fp)
        n.image.colorspace_settings.name = 'Non-Color'
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    return m

# ---------- ground: wet road running away from camera ----------
bpy.ops.mesh.primitive_plane_add(size=160)
g = bpy.context.object
road = tex_mat(f"{A}/materials/road-wet", "Road001_1K-JPG", rough=0.30, repeat=(6,26))
g.data.materials.append(road)

# ---------- kerbs and pavements: the street corridor ----------
pav = tex_mat(f"{A}/materials/paving-a", "PavingStones024_1K-JPG", rough=0.85, repeat=(2,20))
kerb = tex_mat(f"{A}/materials/concrete/Concrete001/1K-JPG", "Concrete001_1K-JPG", rough=0.8, repeat=(1,16))
for side in (-1, 1):
    bpy.ops.mesh.primitive_cube_add(size=1)
    p = bpy.context.object; p.scale = (2.4, 70, 0.16); p.location = (side*8.6, 8, 0.08)
    p.data.materials.append(pav)
    bpy.ops.mesh.primitive_cube_add(size=1)
    k = bpy.context.object; k.scale = (0.22, 70, 0.30); k.location = (side*7.2, 8, 0.15)
    k.data.materials.append(kerb)

# ---------- buildings: a corridor, set back, both sides, receding ----------
concrete = tex_mat(f"{A}/materials/concrete/Concrete001/1K-JPG", "Concrete001_1K-JPG", rough=0.85, repeat=(3,4))
brick    = tex_mat(f"{A}/materials/brick/Bricks001/1K-JPG", "Bricks001_1K-JPG", rough=0.85, repeat=(4,5))
facade   = tex_mat(f"{A}/materials/facade/Facade001/1K-JPG", "Facade001_1K-JPG", rough=0.7, repeat=(3,4))

LOTS = [
    (-26, 6,  14, 13, 12, concrete), (-30, 30, 16, 18, 14, brick),
    (-34, 56, 18, 22, 16, facade),   (-40, 84, 20, 26, 18, concrete),
    ( 26, 10, 13, 11, 12, brick),    ( 30, 34, 15, 16, 13, facade),
    ( 34, 60, 17, 20, 15, concrete), ( 40, 88, 19, 24, 17, brick),
]
for x, y, w_, h_, d_, mat in LOTS:
    bpy.ops.mesh.primitive_cube_add(size=1)
    b = bpy.context.object
    b.scale = (w_, d_, h_)          # X width, Y depth, Z height
    b.location = (x, y, h_/2)
    b.data.materials.append(mat)

# ---------- street furniture ----------
metal = tex_mat(f"{A}/materials/concrete/Concrete001/1K-JPG", "Concrete001_1K-JPG", rough=0.45, repeat=(1,1))
for side in (-1, 1):
    for k, yy in enumerate((0, 16, 32, 48)):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=6.2, location=(side*7.6, yy, 3.1))
        bpy.context.object.data.materials.append(metal)
        bpy.ops.mesh.primitive_cube_add(size=1)
        head = bpy.context.object
        head.scale = (0.34, 0.9, 0.16); head.location = (side*7.6, yy, 6.15)
        head.data.materials.append(metal)

# ---------- people ----------
CROWD = [(-2.6, 2.5), (-1.4, 5.0), (1.2, 3.2), (2.4, 6.4), (-3.2, 9.0),
         (-0.6, 12.0), (2.0, 10.5), (3.4, 14.0), (0.9, 17.5), (-2.0, 16.0)]
TINTS = [(0.30,0.34,0.44), (0.85,0.45,0.32), (0.22,0.22,0.26), (0.55,0.58,0.40),
         (0.92,0.90,0.86), (0.36,0.24,0.30), (0.24,0.42,0.46), (0.62,0.48,0.26),
         (0.44,0.30,0.24), (0.70,0.72,0.78)]

bpy.ops.import_scene.gltf(filepath=f"{A}/marcus.glb")
for ob in list(bpy.context.scene.objects):
    if ob.name.startswith("Icosphere"):
        bpy.data.objects.remove(ob, do_unlink=True)
char = bpy.data.objects["char1"]; arm = char.find_armature()
walk = bpy.data.actions.get("walk_Armature")

def tint(ob, t):
    """Multiply the base colour texture. Setting the BSDF value is ignored while a
    texture is linked — which is why six tints came out identical last time."""
    if ob.data.users > 1:
        ob.data = ob.data.copy()          # own the mesh, so materials can differ
    for slot in ob.material_slots:
        if not slot.material: continue
        m = slot.material.copy(); slot.material = m
        nt = m.node_tree; b = nt.nodes.get("Principled BSDF")
        if not b: continue
        src = b.inputs["Base Color"].links[0].from_socket if b.inputs["Base Color"].links else None
        mix = nt.nodes.new("ShaderNodeMixRGB"); mix.blend_type = 'MULTIPLY'
        mix.inputs["Fac"].default_value = 1.0
        if src:
            nt.links.new(src, mix.inputs["Color1"])
        else:
            mix.inputs["Color1"].default_value = b.inputs["Base Color"].default_value
        mix.inputs["Color2"].default_value = (t[0], t[1], t[2], 1)
        nt.links.new(mix.outputs["Color"], b.inputs["Base Color"])

for i, (x, y) in enumerate(CROWD):
    if i == 0:
        ob, a = char, arm
    else:
        bpy.ops.object.select_all(action='DESELECT')
        char.select_set(True); arm.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.duplicate(linked=False)
        sel = bpy.context.selected_objects
        ob = next(t for t in sel if t.type == 'MESH')
        a  = next(t for t in sel if t.type == 'ARMATURE')
    tint(ob, TINTS[i % len(TINTS)])
    a.location = (x, y, 0)
    a.rotation_euler = (0, 0, math.radians(random.uniform(-180, 180)))
    s = random.uniform(0.93, 1.06) * 0.01     # glb is in centimetres
    a.scale = (s, s, s)
    if walk:
        if not a.animation_data: a.animation_data_create()
        a.animation_data.action = walk
sc.frame_set(1)

# ---------- camera: eye height, down the street ----------
cd = bpy.data.cameras.new("c"); cd.lens = 30
cam = bpy.data.objects.new("c", cd); bpy.context.collection.objects.link(cam)
cam.location = (0.6, -6.5, 1.62)
cam.rotation_euler = (math.radians(88.0), 0, 0)
sc.camera = cam

# ---------- output ----------
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
sc.cycles.samples = 6 if os.environ.get("FAST") else int(os.environ.get("SPP", "40"))
sc.cycles.use_denoising = True
sc.cycles.use_adaptive_sampling = True
sc.cycles.adaptive_threshold = 0.05
quad = os.environ.get("QUAD", "")
sc.render.resolution_x, sc.render.resolution_y = 3840, 2160
if quad in ("q0","q1","q2","q3"):
    # Render one quarter of a full 4K frame using a border. Border rendering only
    # samples the region, so peak memory stays near a 1080p render, and the output
    # is a full-size 4K image with the other three quarters empty. No camera maths,
    # no stitching error: the quadrant is exactly where it belongs.
    B = {"q0": (0.0, 0.5, 0.5, 1.0), "q1": (0.5, 1.0, 0.5, 1.0),
         "q2": (0.0, 0.5, 0.0, 0.5), "q3": (0.5, 1.0, 0.0, 0.5)}[quad]
    sc.render.use_border = True
    sc.render.use_crop_to_border = False
    sc.render.border_min_x, sc.render.border_max_x = B[0], B[1]
    sc.render.border_min_y, sc.render.border_max_y = B[2], B[3]
    sc.render.filepath = f"/tmp/f_{quad}.png"
else:
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    sc.render.filepath = "/tmp/compcheck.png"
sc.render.image_settings.file_format = 'PNG'
bpy.ops.render.render(write_still=True)
print("RENDER_DONE", sc.render.filepath)
for o in bpy.context.scene.objects:
    if o.type == 'MESH' and 'char' in o.name:
        print("H", o.name, round(o.dimensions.z, 2))
