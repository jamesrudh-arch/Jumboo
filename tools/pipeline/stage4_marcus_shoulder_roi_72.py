#!/usr/bin/env python3
"""Measure shoulder-local face area, edge stretch, and flips over the complete phone action.

This is a diagnostic, not a visual acceptance test. Targets are preserved source face IDs used by the
Stage 4 forensics. Run with Blender 5.2.5:
  blender525.sh --run tools/pipeline/stage4_marcus_shoulder_roi_72.py --asset FILE --out JSON
"""
import argparse, json, os, sys
from collections import defaultdict
import bpy
from mathutils import Vector

CLIP = "ual2_Idle_TalkingPhone_Loop"
TARGETS = {"Human.male_casualsuit04": [368, 1073], "Human_export": [2342]}


def args_parse():
    av = sys.argv[1:]
    if av and av[0] == "--": av = av[1:]
    p = argparse.ArgumentParser()
    p.add_argument("--asset", required=True)
    p.add_argument("--out", required=True)
    return p.parse_args(av)


def area(poly, points):
    ids = list(poly.vertices)
    if len(ids) < 3: return 0.0
    total = 0.0
    for i in range(1, len(ids)-1):
        a,b,c = (points[ids[k]] for k in (0,i,i+1))
        total += (b-a).cross(c-a).length * .5
    return float(total)


def fan_normal(poly, points):
    ids = list(poly.vertices)
    if len(ids) < 3: return Vector()
    a,b,c = (points[ids[k]] for k in (0,1,2))
    n = (b-a).cross(c-a)
    return n.normalized() if n.length > 1e-12 else Vector()


def ring_faces(mesh, seed, rings=3):
    edge_faces = defaultdict(list)
    for p in mesh.polygons:
        ids=list(p.vertices)
        for i,u in enumerate(ids): edge_faces[tuple(sorted((u,ids[(i+1)%len(ids)])))].append(p.index)
    adj=[set() for _ in mesh.polygons]
    for fs in edge_faces.values():
        for f in fs:
            adj[f].update(x for x in fs if x != f)
    seen={seed}; front={seed}
    for _ in range(rings):
        front=set(x for f in front for x in adj[f])-seen
        seen |= front
    return sorted(seen), adj


def main():
    a=args_parse(); bpy.ops.wm.read_factory_settings(use_empty=True)
    if a.asset.lower().endswith('.blend'): bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
    else: bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
    scene=bpy.context.scene; arm=next(o for o in scene.objects if o.type=='ARMATURE')
    meshes={o.name:o for o in scene.objects if o.type=='MESH'}
    action=next((x for x in bpy.data.actions if CLIP in x.name),None)
    if action is None: raise RuntimeError('phone action missing')
    arm.animation_data_create()
    for tr in arm.animation_data.nla_tracks: tr.mute=True
    arm.animation_data.action=None
    for pb in arm.pose.bones:
        pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=(1,0,0,0); pb.location=(0,0,0); pb.scale=(1,1,1)
    scene.frame_set(0); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
    baseline={}; regions={}
    for name, seeds in TARGETS.items():
        if name not in meshes: continue
        ob=meshes[name]; ev=ob.evaluated_get(dg); me=ev.to_mesh(); pts=[ev.matrix_world@v.co for v in me.vertices]
        baseline[name]=pts; regions[name]={}
        for seed in seeds:
            faces,adj=ring_faces(ob.data,seed,3)
            target_edges=sorted({tuple(sorted((u,v))) for fi in faces for poly in [ob.data.polygons[fi]] for u,v in zip(poly.vertices, list(poly.vertices)[1:]+list(poly.vertices)[:1])})
            regions[name][seed]={"faces":faces,"edges":target_edges,"rest_area":{fi:area(ob.data.polygons[fi],pts) for fi in faces},"rest_normals":{fi:fan_normal(ob.data.polygons[fi],pts) for fi in faces},"seed_index":seed}
        ev.to_mesh_clear()
    report={"asset":os.path.abspath(a.asset),"blender":bpy.app.version_string,"clip":action.name,"range":list(action.frame_range),"targets":{}}
    for name, seeds in TARGETS.items():
        if name in regions:
            report['targets'][name]={str(seed):{"region_faces":len(regions[name][seed]['faces']),"region_edges":len(regions[name][seed]['edges']),"rest_seed_area_m2":regions[name][seed]['rest_area'][seed]} for seed in seeds}
    arm.animation_data.action=action
    if action.slots: arm.animation_data.action_slot=action.slots[0]
    for name, seeds in TARGETS.items():
        if name not in regions: continue
        report['targets'][name]
        for seed in seeds: report['targets'][name][str(seed)]['frames']=[]
    for frame in range(int(action.frame_range[0]),int(action.frame_range[1])+1):
        scene.frame_set(frame); bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
        for name,seeds in TARGETS.items():
            if name not in regions: continue
            ob=meshes[name]; ev=ob.evaluated_get(dg); me=ev.to_mesh(); pts=[ev.matrix_world@v.co for v in me.vertices]
            for seed in seeds:
                reg=regions[name][seed]; ratios=[]; stretches=[]; flips=0
                for fi in reg['faces']:
                    ar=area(ob.data.polygons[fi],pts); rest=reg['rest_area'][fi]
                    ratios.append(ar/rest if rest>1e-14 else 0)
                    n=fan_normal(ob.data.polygons[fi],pts)
                    if n.length and reg['rest_normals'][fi].length and n.dot(reg['rest_normals'][fi]) < 0: flips+=1
                for u,v in reg['edges']:
                    r=(pts[u]-pts[v]).length; d=(baseline[name][u]-baseline[name][v]).length
                    if d>1e-10: stretches.append(r/d)
                seed_ratio=area(ob.data.polygons[seed],pts)/max(reg['rest_area'][seed],1e-14)
                row={"frame":frame,"seed_area_ratio":round(seed_ratio,8),"region_area_ratio_min":round(min(ratios,default=0),8),"region_area_ratio_p05":round(sorted(ratios)[max(0,int((len(ratios)-1)*.05))],8) if ratios else None,
                     "region_area_ratio_max":round(max(ratios,default=0),8),"edge_stretch_min":round(min(stretches,default=0),8),"edge_stretch_max":round(max(stretches,default=0),8),"region_faces_flipped":flips}
                report['targets'][name][str(seed)]['frames'].append(row)
            ev.to_mesh_clear()
    for name in report['targets']:
        for seed_key, data in report['targets'][name].items():
            if not isinstance(data,dict) or 'frames' not in data: continue
            fs=data['frames']
            data['summary']={"seed_area_ratio_min":{"frame":min(fs,key=lambda x:x['seed_area_ratio'])['frame'],"value":min(x['seed_area_ratio'] for x in fs)},
              "seed_area_ratio_max":{"frame":max(fs,key=lambda x:x['seed_area_ratio'])['frame'],"value":max(x['seed_area_ratio'] for x in fs)},
              "region_edge_stretch_max":{"frame":max(fs,key=lambda x:x['edge_stretch_max'])['frame'],"value":max(x['edge_stretch_max'] for x in fs)},
              "max_region_faces_flipped":max(x['region_faces_flipped'] for x in fs)}
    out=os.path.abspath(a.out); os.makedirs(os.path.dirname(out),exist_ok=True)
    with open(out,'w') as f: json.dump(report,f,indent=2)
    print('SHOULDER ROI 72',out)
    for name,targets in report['targets'].items():
        for seed,data in targets.items():
            if isinstance(data,dict) and 'summary' in data: print(name,seed,data['summary'])

if __name__=='__main__': main()
