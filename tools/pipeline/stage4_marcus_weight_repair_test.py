#!/usr/bin/env python3
"""Controlled v8 source test: transfer spatially impossible arm-chain weights to the nearest same-side bone.
This is a test only; it does not alter v8, production or the candidate builder."""
import bpy, json, os, sys
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
source=argv[0] if argv else '/tmp/marcus_corrective_v8.blend'
out=argv[1] if len(argv)>1 else '/tmp/marcus_v8_armweight_test.blend'
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(source))
arm=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE')
meshes=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.name in {'Human_export','Human.male_casualsuit04'}]

def segment_distance(point,bone_name):
    bone=arm.data.bones[bone_name]
    head=arm.matrix_world @ bone.head_local; tail=arm.matrix_world @ bone.tail_local
    axis=tail-head
    t=max(0.0,min(1.0,(point-head).dot(axis)/max(axis.length_squared,1e-12)))
    return (point-(head+t*axis)).length

reports=[]
for obj in meshes:
    by_name={g.name:g for g in obj.vertex_groups}
    index_name={g.index:g.name for g in obj.vertex_groups}
    changes=[]
    for v in obj.data.vertices:
        p=obj.matrix_world @ v.co
        weights={index_name[g.group]:g.weight for g in v.groups}
        plan=[]
        for side in ('Left','Right'):
            chain=[f'mixamorig:{side}{joint}' for joint in ('Shoulder','Arm','ForeArm','Hand')]
            if sum(weights.get(n,0.0) for n in chain)<0.20:
                continue
            distances={n:segment_distance(p,n) for n in chain}
            for name in chain:
                weight=weights.get(name,0.0)
                if weight<0.10:
                    continue
                alternatives=[(d,n) for n,d in distances.items() if n!=name]
                nearest_d,nearest_name=min(alternatives)
                # Prune only when the source segment is >10 cm away, the nearest same-side limb
                # segment is <8 cm away, and the distance advantage exceeds 8 cm.
                if distances[name]>0.10 and nearest_d<0.08 and distances[name]-nearest_d>0.08:
                    plan.append((name,nearest_name,weight,distances[name],nearest_d))
        for src_name,dest_name,amount,src_dist,dest_dist in plan:
            src=by_name[src_name];dest=by_name[dest_name]
            current=sum(g.weight for g in v.groups if index_name[g.group]==dest_name)
            src.remove([v.index]);dest.add([v.index],current+amount,'REPLACE')
            changes.append({'vertex':v.index,'position':[round(x,6) for x in p],
                'source_group':src_name,'transferred_weight':round(amount,7),'source_segment_distance':round(src_dist,6),
                'destination_group':dest_name,'destination_segment_distance':round(dest_dist,6)})
    sums=[sum(g.weight for g in v.groups) for v in obj.data.vertices]
    reports.append({'mesh':obj.name,'changed_influences':len(changes),'unique_vertices':len({x['vertex'] for x in changes}),
        'post_min_weight_sum':min(sums,default=0),'post_max_weight_sum':max(sums,default=0),
        'normalized':all(abs(x-1.0)<1e-5 for x in sums if x>0),'changes':changes})
with open(out+'.repair.json','w') as f:json.dump({'source':os.path.abspath(source),'output':os.path.abspath(out),'method':'rest bone segment distance pruning; d_source > 0.10m, nearest same-side limb segment < 0.08m, distance advantage > 0.08m','meshes':reports},f,indent=2)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ARMWEIGHT_TEST',json.dumps([{k:r[k] for k in ('mesh','changed_influences','unique_vertices','post_min_weight_sum','post_max_weight_sum','normalized')} for r in reports]))
print('ARMWEIGHT_REPORT',out+'.repair.json')
