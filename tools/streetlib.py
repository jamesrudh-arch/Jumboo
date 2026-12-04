"""
streetlib.py - authored architecture at true scale.

The test render in docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md proved the one thing that
matters: a facade is mostly glazing, and a box has none. This module builds the glazing.

Everything here is metric. A storey is 3.55 m. A bay is 1.75 m. A reveal is 45 mm, because
that is what a reveal actually is on real masonry. Nothing is eyeballed.
"""
import bpy, bmesh, math, os, glob, random
from mathutils import Vector, Matrix

PROJ = "/home/user/Jumboo"
TEX  = f"{PROJ}/assets/materials/curated"
HDRI = f"{PROJ}/assets/hdri"

# ---------------------------------------------------------------- materials
def tex_set(name):
    d = f"{TEX}/{name}"
    def p(kind):
        f = f"{d}/{name}_2K-JPG_{kind}.jpg"
        return f if os.path.exists(f) else None
    return p("Color"), p("NormalGL"), p("Roughness")

def mat_pbr(name, colour, normal=None, rough=None, scale=1.0, proj='Object',
            rough_range=(1.0,1.0), bump=None):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out  = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tc   = nt.nodes.new("ShaderNodeTexCoord")
    mp   = nt.nodes.new("ShaderNodeMapping")
    mp.inputs['Scale'].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs[proj], mp.inputs[0])
    def img(path, non_color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(path)
        if non_color: n.image.colorspace_settings.name = 'Non-Color'
        n.projection = 'BOX'
        n.projection_blend = 0.35
        nt.links.new(mp.outputs[0], n.inputs[0])
        return n
    if colour:
        c = img(colour, False)
        nt.links.new(c.outputs[0], bsdf.inputs['Base Color'])
    if normal:
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nrm = img(normal, True)
        nt.links.new(nrm.outputs[0], nm.inputs[0])
        nt.links.new(nm.outputs[0], bsdf.inputs['Normal'])
    if rough:
        r = img(rough, True)
        if rough_range != (1.0,1.0):
            mr = nt.nodes.new("ShaderNodeMapRange")
            mr.inputs['To Min'].default_value = rough_range[0]
            mr.inputs['To Max'].default_value = rough_range[1]
            nt.links.new(r.outputs[0], mr.inputs['Value'])
            nt.links.new(mr.outputs[0], bsdf.inputs['Roughness'])
        else:
            nt.links.new(r.outputs[0], bsdf.inputs['Roughness'])
    if bump:
        n = nt.nodes.new("ShaderNodeBump")
        n.inputs['Strength'].default_value = bump[1]
        nt.links.new(img(bump[0], True).outputs[0], n.inputs['Height'])
        nt.links.new(n.outputs[0], bsdf.inputs['Normal'])
    nt.links.new(bsdf.outputs[0], out.inputs['Surface'])
    return m

def mat_glass(name="Glass", tint=(0.72,0.80,0.84), frost=0.06):
    """Physical glazing. Real glass is not a flat transmissive plane - it has a coating,
    so it reflects the street back at you, which is most of what sells a night facade."""
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out  = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs['Base Color'].default_value = (*tint, 1)
    bsdf.inputs['Roughness'].default_value = frost
    bsdf.inputs['Metallic'].default_value = 0.0
    bsdf.inputs['IOR'].default_value = 1.52
    bsdf.inputs['Transmission Weight'].default_value = 0.92
    bsdf.inputs['Alpha'].default_value = 1.0
    nt.links.new(bsdf.outputs[0], out.inputs['Surface'])
    m.blend_method = 'HASHED'
    return m

def mat_lit(name, colour, strength):
    """A lit interior seen through glass: emission, not a bulb."""
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    e   = nt.nodes.new("ShaderNodeEmission")
    e.inputs['Color'].default_value = (*colour, 1)
    e.inputs['Strength'].default_value = strength
    nt.links.new(e.outputs[0], out.inputs['Surface'])
    return m

# ---------------------------------------------------------------- geometry helpers
def mesh_from(name, verts, faces, mat, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces); me.update()
    if smooth:
        for p in me.polygons: p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if mat: me.materials.append(mat)
    return ob

def box(name, x0,y0,z0, x1,y1,z1, mat):
    """Axis-aligned box. Winding is correct outward so Cycles shades it right."""
    v = [(x0,y0,z0),(x1,y0,z0),(x1,y1,z0),(x0,y1,z0),
         (x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]
    f = [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    return mesh_from(name, v, f, mat)

def join(objs, name):
    """Join a list into one object. Kept because a 400-object facade is unreadable."""
    if not objs: return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.view_layer.objects.active
    j.name = name
    return j
