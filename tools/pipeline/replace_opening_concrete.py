#!/usr/bin/env python3
"""Process the M01 opening room with the acquired Poly Haven concrete material.

Run under the pinned Blender bpy runtime. INPUT must be the original room GLB, not a
previous output; the resulting editable blend and GLB are explicit arguments.
"""
import argparse
import os
import bpy

p = argparse.ArgumentParser()
p.add_argument('--input', required=True)
p.add_argument('--output', required=True)
p.add_argument('--blend', required=True)
p.add_argument('--textures', required=True)
a = p.parse_args()
if bpy.app.version_string != '5.2.5 LTS':
    raise RuntimeError('requires Blender 5.2.5 LTS: ' + bpy.app.version_string)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.input))
m = bpy.data.materials.get('ir_concrete')
if not m or not m.use_nodes:
    raise RuntimeError('original ir_concrete material missing')
bsdf = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
nodes, links = m.node_tree.nodes, m.node_tree.links
for link in list(bsdf.inputs['Base Color'].links):
    links.remove(link)
for n in list(nodes):
    if n.type == 'TEX_IMAGE' and not any(out.is_linked for out in n.outputs):
        nodes.remove(n)
for kind, slot in [('diff', 'Base Color'), ('rough', 'Roughness'), ('nor_gl', 'Normal')]:
    path = os.path.join(a.textures, 'concrete_floor_damaged_01_%s_1k.jpg' % kind)
    image = bpy.data.images.load(os.path.abspath(path), check_existing=True)
    if kind != 'diff':
        image.colorspace_settings.name = 'Non-Color'
    tex = nodes.new('ShaderNodeTexImage')
    tex.label = 'Poly Haven concrete ' + kind
    tex.image = image
    if kind == 'nor_gl':
        normal = nodes.new('ShaderNodeNormalMap')
        links.new(tex.outputs['Color'], normal.inputs['Color'])
        links.new(normal.outputs['Normal'], bsdf.inputs[slot])
    else:
        links.new(tex.outputs['Color'], bsdf.inputs[slot])
# Pack original and replacement textures so the .blend is self-contained.
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.blend))
bpy.ops.export_scene.gltf(filepath=os.path.abspath(a.output), export_format='GLB')
print('ROOM_MATERIAL RESULT PASS Blender', bpy.app.version_string, 'output', a.output)
