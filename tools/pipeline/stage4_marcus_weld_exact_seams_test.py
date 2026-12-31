#!/usr/bin/env python3
"""Topology-only test: weld only exact coincident torso/sleeve boundary vertex pairs.

This does not bridge unmatched boundaries or alter coordinates/weights. It is a falsification test for
whether disconnected component topology at known coincident seam points causes the visible tear.
"""
import argparse,json,os,sys
from collections import defaultdict
import bpy,bmesh


def parse():
    av=sys.argv[1:]
    if av and av[0]=='--':av=av[1:]
    p=argparse.ArgumentParser();p.add_argument('--asset',required=True);p.add_argument('--out-blend',required=True);p.add_argument('--out-json',required=True)
    return p.parse_args(av)


def boundary_groups(mesh):
    ef=defaultdict(int)
    for f in mesh.polygons:
        ids=list(f.vertices)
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


def main():
    a=parse();bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
    ob=bpy.data.objects.get('Human.male_casualsuit04')
    if ob is None:raise RuntimeError('garment mesh missing')
    groups=boundary_groups(ob.data);torso=groups[1]['vertices'];pairs=[];used=set()
    for gi in (2,3):
        side=[]
        for sv in groups[gi]['vertices']:
            d,tv=min(((ob.data.vertices[sv].co-ob.data.vertices[t].co).length,t) for t in torso if t not in used)
            if d<=1e-5:
                used.add(tv);side.append((sv,tv,float(d)))
        pairs.append({'sleeve_group':gi,'pairs':side})
    targets={}
    for side in pairs:
        for source,target,d in side['pairs']:
            # Blend data is preserved by the target because these pairs' skin weights are identical.
            targets[source]=target
    before={'vertices':len(ob.data.vertices),'edges':len(ob.data.edges),'faces':len(ob.data.polygons),'boundary_groups':[{"vertices":len(g['vertices']),"edges":len(g['edges'])} for g in groups], 'pairs':sum(len(x['pairs']) for x in pairs)}
    bm=bmesh.new();bm.from_mesh(ob.data);bm.verts.ensure_lookup_table()
    targetmap={bm.verts[src]:bm.verts[dst] for src,dst in targets.items()}
    bmesh.ops.weld_verts(bm,targetmap=targetmap)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    bm.to_mesh(ob.data);bm.free();ob.data.update()
    after_groups=boundary_groups(ob.data)
    after={'vertices':len(ob.data.vertices),'edges':len(ob.data.edges),'faces':len(ob.data.polygons),'boundary_groups':[{"vertices":len(g['vertices']),"edges":len(g['edges'])} for g in after_groups]}
    os.makedirs(os.path.dirname(os.path.abspath(a.out_blend)),exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.out_blend))
    report={'source':os.path.abspath(a.asset),'output':os.path.abspath(a.out_blend),'operation':'weld exact-coordinate torso/sleeve boundary pairs only; no coordinate, weight, face, or bridge edits requested',
      'before':before,'after':after,'sides':[{'sleeve_group':x['sleeve_group'],'pair_count':len(x['pairs']),'pairs':[{'sleeve_vertex':u,'torso_vertex':v,'rest_distance_m':d} for u,v,d in x['pairs']]} for x in pairs]}
    with open(os.path.abspath(a.out_json),'w') as f:json.dump(report,f,indent=2)
    print('WELD EXACT SEAMS TEST',a.out_blend,'pairs',before['pairs'],'vertices',before['vertices'],'->',after['vertices'],'boundary groups',before['boundary_groups'],'->',after['boundary_groups'])

if __name__=='__main__':main()
