#!/usr/bin/env python3
"""Reproducible v8/vN forensic probe: geometry, weights, modifier isolation, and full-loop sampling.
Run with Blender 5.2.5: blender525.sh --run tools/pipeline/stage4_marcus_forensic.py -- --asset PATH --out DIR"""
import argparse, json, math, os, sys
import bpy
from mathutils import Vector

def arguments():
    argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    ap=argparse.ArgumentParser()
    ap.add_argument('--asset',required=True,help='v8 GLB or builder .blend')
    ap.add_argument('--out',required=True)
    ap.add_argument('--clip',default='ual2_Idle_TalkingPhone_Loop')
    ap.add_argument('--samples',type=int,default=72)
    ap.add_argument('--focus-frames',default='0,23,27,71',help='comma-separated action frames to retain per-frame worst-face lists')
    return ap.parse_args(argv)

def get_armature():
    return next((o for o in bpy.context.scene.objects if o.type=='ARMATURE'),None)

def import_asset(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if path.lower().endswith('.blend'):
        bpy.ops.wm.open_mainfile(filepath=os.path.abspath(path))
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))

def evaluated_mesh(obj,depsgraph):
    ev=obj.evaluated_get(depsgraph); me=ev.to_mesh()
    verts=[ev.matrix_world @ v.co for v in me.vertices]
    faces=[tuple(p.vertices) for p in me.polygons]
    ev.to_mesh_clear()
    return verts,faces

def area(a,b,c):return ((b-a).cross(c-a)).length*.5

def main():
    a=arguments(); os.makedirs(a.out,exist_ok=True); import_asset(a.asset)
    scene=bpy.context.scene; arm=get_armature()
    if arm is None: raise RuntimeError('No armature')
    if not arm.animation_data:arm.animation_data_create()
    for tr in arm.animation_data.nla_tracks:tr.mute=True
    clips=[x for x in bpy.data.actions if a.clip in x.name]
    if not clips:raise RuntimeError(f'No action matching {a.clip}; {[x.name for x in bpy.data.actions if "ual2_" in x.name][:20]}')
    act=clips[0]
    if act.slots: slot=act.slots[0]
    else: slot=None
    f0,f1=act.frame_range; frames=sorted(set(round(f0+(f1-f0)*i/(a.samples-1)) for i in range(a.samples)))
    # Reference the neutral bind/rest geometry, not the first animated frame, so collapse and edge strain
    # can be measured from the actual undeformed mesh throughout the complete loop.
    arm.animation_data.action=None
    for pb in arm.pose.bones:
        pb.rotation_mode='QUATERNION';pb.rotation_quaternion=(1,0,0,0);pb.location=(0,0,0);pb.scale=(1,1,1)
    scene.frame_set(0);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
    meshes=[o for o in scene.objects if o.type=='MESH' and o.name!='Icosphere']
    names={g.index:g.name for o in meshes for g in o.vertex_groups}
    reports=[]; ref={}
    for o in meshes:
        modinfo=[]
        for m in o.modifiers:
            modinfo.append({'name':m.name,'type':m.type,'show_viewport':m.show_viewport,'show_render':m.show_render,
                'object':m.object.name if m.type=='ARMATURE' and m.object else None})
        bnames={g.index:g.name for g in o.vertex_groups}; infcounts=[]; over4=0
        for v in o.data.vertices:
            inf=[(g.weight,bnames.get(g.group,'')) for g in v.groups if g.weight>1e-6]
            infcounts.append(len(inf))
            if len(inf)>4: over4+=1
        reports.append({'mesh':o.name,'vertices':len(o.data.vertices),'faces':len(o.data.polygons),'materials':[m.name if m else None for m in o.data.materials],
          'groups':[g.name for g in o.vertex_groups],'modifiers':modinfo,'object_matrix':[[round(x,7) for x in row] for row in o.matrix_world],
          'vertices_influenced_gt4':over4,'max_influences':max(infcounts,default=0)})
        ref[o.name]=evaluated_mesh(o,dg)
    focus_frames={int(x) for x in a.focus_frames.split(',') if x.strip()}
    per_mesh={o.name:{'samples':[],'edges':None,'worst_faces':{},'focus_frames':{}} for o in meshes}
    # Track mesh deformation, max vertex displacement and face area ratio across entire action.
    arm.animation_data.action=act
    if slot is not None: arm.animation_data.action_slot=slot
    for fi,frame in enumerate(frames):
        scene.frame_set(frame);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
        for o in meshes:
            v0,faces=ref[o.name]; verts,_=evaluated_mesh(o,dg)
            if len(verts)!=len(v0):continue
            disp=[(p-q).length for p,q in zip(verts,v0)]
            ratios=[];frame_face_events=[]
            group_names={g.index:g.name for g in o.vertex_groups}
            for face_index,face in enumerate(faces):
                if len(face)<3:continue
                x,y,z=face[:3]; base=area(v0[x],v0[y],v0[z]); cur=area(verts[x],verts[y],verts[z])
                if base>1e-10:
                    ratio=cur/base;ratios.append(ratio)
                    score=max(ratio,1.0/max(ratio,1e-12))
                    old=per_mesh[o.name]['worst_faces'].get(str(face_index))
                    if old is None or score>old['area_distortion_score']:
                        rest_center=(v0[x]+v0[y]+v0[z])/3;pose_center=(verts[x]+verts[y]+verts[z])/3
                        influences=[]
                        for vertex_id in (x,y,z):
                            weights=sorted(((g.weight,group_names.get(g.group,'')) for g in o.data.vertices[vertex_id].groups),reverse=True)
                            influences.append({'vertex':vertex_id,'top_influences':[[round(w,6),n] for w,n in weights[:4]]})
                        event={'face':face_index,'frame':int(frame),'vertices':[x,y,z],
                            'area_distortion_score':round(score,7),'area_ratio_pose_over_rest':round(ratio,7),
                            'rest_area_m2':round(base,10),'pose_area_m2':round(cur,10),
                            'rest_centroid_xyz_m':[round(q,6) for q in rest_center],
                            'pose_centroid_xyz_m':[round(q,6) for q in pose_center],'vertex_influences':influences}
                        per_mesh[o.name]['worst_faces'][str(face_index)]=event
                    if int(frame) in focus_frames:
                        rest_center=(v0[x]+v0[y]+v0[z])/3;pose_center=(verts[x]+verts[y]+verts[z])/3
                        influences=[]
                        for vertex_id in (x,y,z):
                            weights=sorted(((g.weight,group_names.get(g.group,'')) for g in o.data.vertices[vertex_id].groups),reverse=True)
                            influences.append({'vertex':vertex_id,'top_influences':[[round(w,6),n] for w,n in weights[:4]]})
                        frame_face_events.append({'face':face_index,'frame':int(frame),'vertices':[x,y,z],
                            'area_distortion_score':round(score,7),'area_ratio_pose_over_rest':round(ratio,7),
                            'rest_area_m2':round(base,10),'pose_area_m2':round(cur,10),
                            'rest_centroid_xyz_m':[round(q,6) for q in rest_center],
                            'pose_centroid_xyz_m':[round(q,6) for q in pose_center],'vertex_influences':influences})
            if int(frame) in focus_frames:
                per_mesh[o.name]['focus_frames'][str(int(frame))]=sorted(
                    frame_face_events,key=lambda row:row['area_distortion_score'],reverse=True)[:30]
            collapsed=sum(r<0.02 for r in ratios); inverted=0
            # Face winding flips are checked against the reference normal, not only absolute triangle area.
            for face in faces:
                if len(face)<3:continue
                x,y,z=face[:3]; n0=(v0[y]-v0[x]).cross(v0[z]-v0[x]); n1=(verts[y]-verts[x]).cross(verts[z]-verts[x])
                if n0.length>1e-9 and n1.length>1e-9 and n0.dot(n1)<0:inverted+=1
            per_mesh[o.name]['samples'].append({'frame':int(frame),'time_s':round((frame-f0)/scene.render.fps,5),
                'max_vertex_displacement_m':round(max(disp,default=0),6),'vertices_over_0_1m':sum(d>.1 for d in disp),
                'vertices_over_0_3m':sum(d>.3 for d in disp),'triangle_area_ratio_min':round(min(ratios,default=1),7),
                'triangles_area_under_2pct':collapsed,'faces_winding_flipped_vs_first_sample':inverted})
    # Focus weight records on garment vertices with >4 influences, plus strongest contributors in upper-arm/forearm regions.
    weightfocus=[]
    for o in meshes:
        if not o.vertex_groups:continue
        vg={g.index:g.name for g in o.vertex_groups}
        for v in o.data.vertices:
            p=o.matrix_world @ v.co
            inf=sorted([(g.weight,vg.get(g.group,'')) for g in v.groups if g.weight>1e-5],reverse=True)
            if len(inf)>4 or (1.0<p.z<1.5 and abs(p.x)>.2 and any(('Arm' in n or 'ForeArm' in n or 'Shoulder' in n) for w,n in inf)):
                weightfocus.append({'mesh':o.name,'vertex':v.index,'position':[round(x,6) for x in p],
                  'influence_count':len(inf),'sum':round(sum(w for w,n in inf),7),'influences':[[round(w,7),n] for w,n in inf]})
    for data in per_mesh.values():
        data['worst_faces']=sorted(data['worst_faces'].values(),key=lambda row:row['area_distortion_score'],reverse=True)[:40]
    result={'asset':os.path.abspath(a.asset),'blender_version':bpy.app.version_string,
       'reference_pose':'neutral pose transforms with animation action disabled','action':act.name,
       'frame_range':[f0,f1],'fps':scene.render.fps,'sample_frames':frames,
       'armature':arm.name,'bones':len(arm.data.bones),'focus_frames':sorted(focus_frames),'armature_matrix':[[round(x,7) for x in row] for row in arm.matrix_world],
       'mesh_reports':reports,'deformation_by_mesh':per_mesh,'weight_focus':weightfocus}
    out=os.path.join(a.out,'forensic.json')
    with open(out,'w') as f:json.dump(result,f,indent=2)
    print('FORENSIC RESULT',out,'frames=',len(frames),'meshes=',len(meshes))
    for r in reports: print('MESH',r['mesh'],'verts',r['vertices'],'faces',r['faces'],'>4weights',r['vertices_influenced_gt4'],'max',r['max_influences'],'mods',r['modifiers'])
    # First-frame collapse event per object, measured against neighbouring samples.
    for name,dat in per_mesh.items():
        ss=dat['samples']; mx=max(ss,key=lambda x:x['vertices_over_0_3m']) if ss else {}
        print('DEFORM',name,'max_disp',max((x['max_vertex_displacement_m'] for x in ss),default=0),'max_face_flip',max((x['faces_winding_flipped_vs_first_sample'] for x in ss),default=0),'max_collapsed',max((x['triangles_area_under_2pct'] for x in ss),default=0))
if __name__=='__main__':main()
