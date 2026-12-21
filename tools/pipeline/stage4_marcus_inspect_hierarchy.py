#!/usr/bin/env python3
"""Print exact Blender armature and skin-object ancestry for candidate joint-count diagnosis."""
import bpy, os, sys
path=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else '/tmp/marcus_corrective_v16.blend'
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
print('ALL_OBJECTS',[(o.name,o.type,o.parent.name if o.parent else None) for o in bpy.context.scene.objects])
for arm in [o for o in bpy.context.scene.objects if o.type=='ARMATURE']:
 print('ARM',arm.name,'bones',len(arm.data.bones),'roots',[b.name for b in arm.data.bones if b.parent is None])
 for obj in bpy.context.scene.objects:
  if obj.type=='MESH':
   mods=[m for m in obj.modifiers if m.type=='ARMATURE']
   if mods:
    print('SKIN',obj.name,'parent',obj.parent.name if obj.parent else None,'parent_type',obj.parent_type,'parent_bone',obj.parent_bone,'parent_inverse',[[round(float(v),6) for v in row] for row in obj.matrix_parent_inverse], 'matrix_local',[[round(float(v),6) for v in row] for row in obj.matrix_local], 'matrix_world',[[round(float(v),6) for v in row] for row in obj.matrix_world], 'modifier_target',[m.object.name if m.object else None for m in mods], 'groups',len(obj.vertex_groups))
