#!/usr/bin/env python3
"""Measure torso/sleeve boundary-edge proximity through every phone frame.

Distances are true closest distances between finite 3D line segments, filtered to an upper-arm ROI.
They are geometric proximity candidates, not proof that a given pair is the intended sewn seam.
"""
import argparse, json, os, sys
from collections import defaultdict
import bpy
from mathutils import Vector

CLIP="ual2_Idle_TalkingPhone_Loop"
CASES=[(368,2,"positive-x"),(1073,3,"negative-x")]


def args_parse():
    av=sys.argv[1:]
    if av and av[0]=='--':av=av[1:]
    p=argparse.ArgumentParser();p.add_argument('--asset',required=True);p.add_argument('--out',required=True);p.add_argument('--roi-radius',type=float,default=.14)
    return p.parse_args(av)


def boundary_groups(mesh):
    ef=defaultdict(int)
    for poly in mesh.polygons:
        ids=list(poly.vertices)
        for i,u in enumerate(ids):ef[tuple(sorted((u,ids[(i+1)%len(ids)])))]+=1
    adj=defaultdict(set)
    for (u,v),n in ef.items():
        if n==1:adj[u].add(v);adj[v].add(u)
    unseen=set(adj);groups=[]
    while unseen:
        q=[next(iter(unseen))];vs=set(q);unseen.difference_update(vs)
        while q:
            u=q.pop()
            for v in adj[u]:
                if v in unseen:unseen.remove(v);vs.add(v);q.append(v)
        edges=[e for e,n in ef.items() if n==1 and e[0] in vs and e[1] in vs]
        groups.append({'vertices':sorted(vs),'edges':edges})
    groups.sort(key=lambda g:len(g['edges']),reverse=True)
    return groups


def segment_distance(p1,q1,p2,q2):
    # Closest points on finite segments, from the clamped two-line least-squares solution.
    u=q1-p1;v=q2-p2;w=p1-p2
    a=u.dot(u);b=u.dot(v);c=v.dot(v);d=u.dot(w);e=v.dot(w);D=a*c-b*b
    sN=sD=D;tN=tD=D
    eps=1e-14
    if a<=eps and c<=eps:return float((p1-p2).length)
    if a<=eps:
        s=0.0;t=max(0.0,min(1.0,e/c))
    elif c<=eps:
        t=0.0;s=max(0.0,min(1.0,-d/a))
    else:
        if D<eps:sN=0.0;sD=1.0;tN=e;tD=c
        else:
            sN=b*e-c*d;tN=a*e-b*d
            if sN<0:sN=0;tN=e;tD=c
            elif sN>sD:sN=sD;tN=e+b;tD=c
        if tN<0:
            tN=0
            if -d<0:sN=0
            elif -d>a:sN=sD
            else:sN=-d;sD=a
        elif tN>tD:
            tN=tD
            if -d+b<0:sN=0
            elif -d+b>a:sN=sD
            else:sN=-d+b;sD=a
        s=0.0 if abs(sN)<eps else sN/sD
        t=0.0 if abs(tN)<eps else tN/tD
    return float((w+u*s-v*t).length)


def pct(values,p):
    x=sorted(values)
    return round(float(x[min(len(x)-1,int((len(x)-1)*p))]),8) if x else None


def main():
    a=args_parse();bpy.ops.wm.read_factory_settings(use_empty=True)
    if a.asset.lower().endswith('.blend'):bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
    else:bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
    scene=bpy.context.scene;arm=next(o for o in scene.objects if o.type=='ARMATURE');obj=bpy.data.objects.get('Human.male_casualsuit04')
    if obj is None:raise RuntimeError('garment mesh missing')
    action=next((x for x in bpy.data.actions if CLIP in x.name),None)
    if action is None:raise RuntimeError('phone action missing')
    groups=boundary_groups(obj.data)
    arm.animation_data_create()
    for tr in arm.animation_data.nla_tracks:tr.mute=True
    arm.animation_data.action=None
    for pb in arm.pose.bones:pb.rotation_mode='QUATERNION';pb.rotation_quaternion=(1,0,0,0);pb.location=(0,0,0);pb.scale=(1,1,1)
    scene.frame_set(0);bpy.context.view_layer.update()
    cases=[]
    for seed,sg,side in CASES:
        center=sum((obj.matrix_world@obj.data.vertices[v].co for v in obj.data.polygons[seed].vertices),Vector())/len(obj.data.polygons[seed].vertices)
        def in_roi(e):
            mid=(obj.matrix_world@obj.data.vertices[e[0]].co+obj.matrix_world@obj.data.vertices[e[1]].co)*.5
            return (mid-center).length<=a.roi_radius
        te=[e for e in groups[1]['edges'] if in_roi(e)];se=[e for e in groups[sg]['edges'] if in_roi(e)]
        cases.append({'side':side,'seed_face':seed,'seed_center_world':[round(float(x),8) for x in center],
                      'roi_radius_m':a.roi_radius,'torso_roi_edges':te,'sleeve_roi_edges':se,'frames':[]})
    arm.animation_data.action=action
    if action.slots:arm.animation_data.action_slot=action.slots[0]
    for frame in range(int(action.frame_range[0]),int(action.frame_range[1])+1):
        scene.frame_set(frame);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();ev=obj.evaluated_get(dg);me=ev.to_mesh();pts=[ev.matrix_world@v.co for v in me.vertices]
        for c in cases:
            ta=c['torso_roi_edges'];sa=c['sleeve_roi_edges']
            distances=[]
            for src,dst in ((sa,ta),(ta,sa)):
                vals=[]
                for e in src:
                    p,q=pts[e[0]],pts[e[1]]
                    vals.append(min(segment_distance(p,q,pts[x[0]],pts[x[1]]) for x in dst) if dst else float('inf'))
                distances.append(vals)
            c['frames'].append({'frame':frame,'sleeve_to_torso_m':{'min':pct(distances[0],0),'p50':pct(distances[0],.5),'p90':pct(distances[0],.9),'max':pct(distances[0],1)},
              'torso_to_sleeve_m':{'min':pct(distances[1],0),'p50':pct(distances[1],.5),'p90':pct(distances[1],.9),'max':pct(distances[1],1)}})
        ev.to_mesh_clear()
    report={'asset':os.path.abspath(a.asset),'blender':bpy.app.version_string,'clip':action.name,'frames':int(action.frame_range[1]-action.frame_range[0]+1),
            'interpretation':'Finite edge segment proximity within a spatial ROI; nearest edge pairs are not confirmed seam correspondence.','cases':cases}
    for c in cases:
        for field in ('sleeve_to_torso_m','torso_to_sleeve_m'):
            for stat in ('p50','p90','max'):
                vals=[x[field][stat] for x in c['frames'] if x[field][stat] is not None]
                c.setdefault('all_frame_ranges',{}).setdefault(field,{})[stat]={'min':min(vals,default=None),'max':max(vals,default=None)}
        c['worst_frame_sleeve_to_torso_p90']=max(c['frames'],key=lambda x:x['sleeve_to_torso_m']['p90'] or 0)['frame']
    out=os.path.abspath(a.out);os.makedirs(os.path.dirname(out),exist_ok=True)
    with open(out,'w') as f:json.dump(report,f,indent=2)
    print('SEAM EDGE PROXIMITY 72',out)
    for c in cases:print(c['side'],'ROI edges',len(c['torso_roi_edges']),len(c['sleeve_roi_edges']),'ranges',c['all_frame_ranges'],'worst frame',c['worst_frame_sleeve_to_torso_p90'])

if __name__=='__main__':main()
