#!/usr/bin/env python3
"""Render every integer frame of one Blender/GLB action for full-loop review (Blender 5.2.5)."""
import argparse, os, sys
import bpy
from mathutils import Vector
import render_pose as preview

ROOT=os.path.abspath(os.path.join(os.path.dirname(__file__),'../..'))

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--asset',required=True)
    ap.add_argument('--clip',required=True)
    ap.add_argument('--out',required=True)
    ap.add_argument('--resolution',type=int,default=512)
    ap.add_argument('--samples',type=int,default=4)
    ap.add_argument('--view',choices=('gameplay','close'),default='gameplay')
    args=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
    asset=os.path.abspath(os.path.join(ROOT,args.asset))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if asset.lower().endswith('.blend'):bpy.ops.wm.open_mainfile(filepath=asset)
    else:bpy.ops.import_scene.gltf(filepath=asset)
    scene=bpy.context.scene
    arm=next((o for o in scene.objects if o.type=='ARMATURE'),None)
    meshes=[o for o in scene.objects if o.type=='MESH' and o.name!='Icosphere']
    if arm is None or not meshes:raise RuntimeError('asset missing armature/meshes')
    action=next((a for a in bpy.data.actions if args.clip in a.name),None)
    if action is None:raise RuntimeError(f'clip not found: {args.clip}')
    arm.animation_data_create()
    for track in arm.animation_data.nla_tracks:track.mute=True
    arm.animation_data.action=None
    for pb in arm.pose.bones:
        pb.rotation_mode='QUATERNION';pb.rotation_quaternion=(1,0,0,0);pb.location=(0,0,0);pb.scale=(1,1,1)
    arm.animation_data.action=action
    if action.slots:arm.animation_data.action_slot=action.slots[0]
    f0,f1=action.frame_range;frames=list(range(int(f0),int(f1)+1))
    if not frames:raise RuntimeError('empty animation range')
    # Fit against the entire animation's evaluated mesh bounds, not one conveniently selected pose.
    mins=Vector((float('inf'),)*3);maxs=Vector((float('-inf'),)*3)
    for frame in frames:
        scene.frame_set(frame);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
        for obj in meshes:
            ev=obj.evaluated_get(dg);me=ev.to_mesh()
            for vert in me.vertices:
                p=ev.matrix_world@vert.co
                mins.x=min(mins.x,p.x);mins.y=min(mins.y,p.y);mins.z=min(mins.z,p.z)
                maxs.x=max(maxs.x,p.x);maxs.y=max(maxs.y,p.y);maxs.z=max(maxs.z,p.z)
            ev.to_mesh_clear()
    height=maxs.z-mins.z
    if height<0.8:raise RuntimeError(f'invalid character bounds: {height}')
    center=(mins+maxs)*0.5;cx,cy=center.x,center.y
    bpy.ops.mesh.primitive_plane_add(size=14,location=(cx,cy,mins.z-0.002))
    ground=bpy.context.object;mat=bpy.data.materials.new('sequence_ground');mat.diffuse_color=(.1,.105,.12,1);ground.data.materials.append(mat)
    scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=args.samples
    scene.render.resolution_x=args.resolution;scene.render.resolution_y=args.resolution
    scene.render.resolution_percentage=100;scene.render.film_transparent=False
    scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
    preview.add_lights(False);preview.setup_world(False)
    if args.view=='gameplay':dist=max(3.2,height*1.85);cam_z=height*.76;look_z=height*.52;lens=50
    else:dist=max(1.55,height*.88);cam_z=height*.91;look_z=height*.86;lens=65
    cdata=bpy.data.cameras.new('sequence_camera');cdata.lens=lens
    camera=bpy.data.objects.new('sequence_camera',cdata);scene.collection.objects.link(camera)
    camera.location=(cx+dist*.62,cy-dist*.78,mins.z+cam_z)
    direction=Vector((cx,cy,mins.z+look_z))-camera.location
    camera.rotation_euler=direction.to_track_quat('-Z','Y').to_euler();scene.camera=camera
    os.makedirs(os.path.join(ROOT,args.out),exist_ok=True)
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB'
    scene.render.filepath=os.path.join(ROOT,args.out,'frame_')
    print(f'SEQUENCE asset={asset} clip={action.name} frames={frames[0]}-{frames[-1]} fps={scene.render.fps} '
          f'duration={(frames[-1]-frames[0])/scene.render.fps:.4f}s camera={args.view} resolution={args.resolution} samples={args.samples}')
    for frame in frames:
        scene.frame_set(frame);bpy.context.view_layer.update()
        scene.render.filepath=os.path.join(ROOT,args.out,f'frame_{frame:03d}.png')
        bpy.ops.render.render(write_still=True)
        if frame%6==0 or frame==frames[-1]:print('SEQUENCE_FRAME',frame,'of',frames[-1])
    print('SEQUENCE_RESULT PASS frames=',len(frames))
    return 0

if __name__=='__main__':sys.exit(main())
