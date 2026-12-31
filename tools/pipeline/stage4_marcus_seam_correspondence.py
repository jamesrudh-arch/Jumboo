#!/usr/bin/env python3
"""Measure candidate torso-to-sleeve boundary edge correspondence at bind and phone poses."""
import argparse,json,os,sys
import bpy
from mathutils import Vector


def parse():
 av=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
 p=argparse.ArgumentParser();p.add_argument('--asset',required=True);p.add_argument('--out',required=True);p.add_argument('--radius',type=float,default=.14);p.add_argument('--max-gap',type=float,default=.08);return p.parse_args(av)
def q(v):return [round(float(x),7) for x in v]
def main():
 a=parse();bpy.ops.wm.read_factory_settings(use_empty=True)
 if a.asset.endswith('.blend'):bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
 else:bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
 scene=bpy.context.scene;arm=next(o for o in scene.objects if o.type=='ARMATURE');obj=next(o for o in scene.objects if o.type=='MESH' and o.name=='Human.male_casualsuit04')
 act=next((x for x in bpy.data.actions if 'ual2_Idle_TalkingPhone_Loop' in x.name),None)
 if act is None:raise RuntimeError('ual2_Idle_TalkingPhone_Loop is absent; this asset cannot be used for the phone-loop seam probe')
 arm.animation_data_create()
 if not act.slots:raise RuntimeError('phone action has no glTF action slot')
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 mesh=obj.data;edge_faces={};face_adj=[set() for _ in mesh.polygons]
 for p in mesh.polygons:
  ids=list(p.vertices)
  for i,u in enumerate(ids):edge_faces.setdefault(tuple(sorted((u,ids[(i+1)%len(ids)]))),[]).append(p.index)
 for fs in edge_faces.values():
  for f in fs:face_adj[f].update(x for x in fs if x!=f)
 seen=set();fcomp={};components=[]
 for start in range(len(mesh.polygons)):
  if start in seen:continue
  cid=len(components);todo=[start];seen.add(start);faces=[]
  while todo:
   f=todo.pop();faces.append(f);fcomp[f]=cid
   for n in face_adj[f]:
    if n not in seen:seen.add(n);todo.append(n)
  components.append(faces)
 # Find edge-connected boundary components in the same deterministic size-descending order as topology audit.
 boundary=[e for e,fs in edge_faces.items() if len(fs)==1];v_adj={}
 for u,v in boundary:v_adj.setdefault(u,set()).add(v);v_adj.setdefault(v,set()).add(u)
 unseen=set(v_adj);groups=[]
 while unseen:
  st=next(iter(unseen));todo=[st];vs={st};unseen.remove(st)
  while todo:
   u=todo.pop()
   for v in v_adj[u]:
    if v in unseen:unseen.remove(v);vs.add(v);todo.append(v)
  es=[e for e in boundary if e[0] in vs and e[1] in vs];groups.append((vs,es))
 groups.sort(key=lambda x:len(x[1]),reverse=True)
 # torso boundary loop 1; sleeve boundaries 2 (+x) and 3 (-x).
 arm.animation_data.action=None
 for pb in arm.pose.bones:pb.rotation_mode='QUATERNION';pb.rotation_quaternion=(1,0,0,0);pb.location=(0,0,0);pb.scale=(1,1,1)
 scene.frame_set(0);bpy.context.view_layer.update()
 cases=[(368,2,'positive-x'),(1073,3,'negative-x')];report={'asset':os.path.abspath(a.asset),'blender':bpy.app.version_string,'roi_radius_m':a.radius,'max_gap_m':a.max_gap,'cases':[]}
 def world_pt(v,pts=None):return pts[v] if pts is not None else obj.matrix_world@mesh.vertices[v].co
 for seed,sleeve_group,side in cases:
  seed_xyz=[world_pt(v) for v in mesh.polygons[seed].vertices];center=sum(seed_xyz,Vector())/len(seed_xyz)
  torso_edges=groups[1][1];sleeve_edges=groups[sleeve_group][1]
  def mid(e):return (world_pt(e[0])+world_pt(e[1]))*.5
  torso=[e for e in torso_edges if (mid(e)-center).length<=a.radius]
  sleeve=[e for e in sleeve_edges if (mid(e)-center).length<=a.radius]
  matched=[];used=set()
  for ta in torso:
   pa=[world_pt(v) for v in ta];best=None
   for si,sb in enumerate(sleeve):
    pb=[world_pt(v) for v in sb]
    direct=[(pa[0]-pb[0]).length,(pa[1]-pb[1]).length];reverse=[(pa[0]-pb[1]).length,(pa[1]-pb[0]).length]
    ds=direct if sum(direct)<=sum(reverse) else reverse;order=[0,1] if ds is direct else [1,0]
    score=max(ds)
    if si not in used and (best is None or score<best[0]):best=(score,si,sb,order,ds)
   if best and best[0]<=a.max_gap:
    _,si,sb,order,ds=best;used.add(si)
    matched.append({'torso_edge':list(ta),'sleeve_edge':list(sb),'endpoint_pairs':[[ta[0],sb[order[0]]],[ta[1],sb[order[1]]]],'bind_endpoint_gaps_m':[round(x,7) for x in ds],'max_gap_m':round(max(ds),7),'mean_gap_m':round(sum(ds)/2,7),
      'endpoint_rest_world':[[q(world_pt(ta[i])),q(world_pt(sb[order[i]]))] for i in range(2)],
      'endpoint_weights':[[sorted([[round(g.weight,6),obj.vertex_groups[g.group].name] for g in obj.data.vertices[v].groups],reverse=True) for v in (ta[i],sb[order[i]])] for i in range(2)]})
  report['cases'].append({'side':side,'seed_face':seed,'seed_center_world':q(center),'torso_boundary_edges_in_roi':len(torso),'sleeve_boundary_edges_in_roi':len(sleeve),'matched_edge_pairs':len(matched),'matches':matched})
 # Evaluate exact paired endpoint separation for bind and key frames, and record pose transforms.
 for f in report['cases']:
  for fr in ['bind',0,16,23,29,71]:
   if fr=='bind':arm.animation_data.action=None;scene.frame_set(0)
   else:arm.animation_data.action=act;arm.animation_data.action_slot=act.slots[0];scene.frame_set(fr)
   bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();ev=obj.evaluated_get(dg);em=ev.to_mesh();pts=[ev.matrix_world@v.co for v in em.vertices]
   for pair in f['matches']:
    pair.setdefault('pose_gaps_m',{})[str(fr)]=[round(float((pts[x[0]]-pts[x[1]]).length),7) for x in pair['endpoint_pairs']]
   ev.to_mesh_clear()
 for case in report['cases']:
  gaps=[p['max_gap_m'] for p in case['matches']]
  case['summary']={'matched_edges':len(gaps),'bind_gap_max':max(gaps,default=None),'bind_gap_p50':sorted(gaps)[len(gaps)//2] if gaps else None,
   'phone23_gap_p50':sorted(max(p['pose_gaps_m']['23']) for p in case['matches'])[len(gaps)//2] if gaps else None,
   'phone23_gap_max':max((max(p['pose_gaps_m']['23']) for p in case['matches']),default=None)}
 with open(a.out,'w') as out:json.dump(report,out,indent=2)
 print('SEAM CORRESPONDENCE',a.out)
 for c in report['cases']:print(c['side'],c['summary'],'ROI edges',c['torso_boundary_edges_in_roi'],c['sleeve_boundary_edges_in_roi'])
if __name__=='__main__':main()
