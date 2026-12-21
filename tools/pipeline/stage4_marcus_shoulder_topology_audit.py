#!/usr/bin/env python3
"""Topology, seam, and surface relationship audit for Marcus's shoulder meshes.

Diagnostic only; evaluates bind pose and chosen animation frames without editing the asset.
Run with Blender 5.2.5 via blender525.sh --run ... -- --asset FILE --out JSON.
"""
import argparse, json, math, os, sys
from collections import Counter, defaultdict, deque
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

SEEDS = {"Human.male_casualsuit04": [1073, 368], "Human_export": [2342]}

def args_parse():
    av = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--asset", required=True); p.add_argument("--out", required=True)
    p.add_argument("--clip", default="ual2_Idle_TalkingPhone_Loop")
    p.add_argument("--frames", default="0,23,71", help="comma-separated integer action frames")
    return p.parse_args(av)

def q(v, n=7): return [round(float(x), n) for x in v]
def area_tri(points, ids):
    a,b,c=(points[i] for i in ids[:3]); return float((b-a).cross(c-a).length*0.5)
def make_bvh(points, polygons):
    faces=[]
    for poly in polygons:
        if len(poly)>=3:
            for i in range(1,len(poly)-1): faces.append((poly[0],poly[i],poly[i+1]))
    return BVHTree.FromPolygons(points, faces, all_triangles=True)
def weights(obj, vid):
    names={g.index:g.name for g in obj.vertex_groups}
    return sorted([[round(float(g.weight),7),names.get(g.group,"<missing>")] for g in obj.data.vertices[vid].groups],reverse=True)
def topology(obj, seed_ids):
    me=obj.data; edge_faces=defaultdict(list); vertex_faces=[[] for _ in me.vertices]
    face_edges=[]
    for p in me.polygons:
        ids=list(p.vertices); row=[]
        for v in ids: vertex_faces[v].append(p.index)
        for i,v in enumerate(ids):
            e=tuple(sorted((v,ids[(i+1)%len(ids)]))); edge_faces[e].append(p.index); row.append(e)
        face_edges.append(row)
    # Face ring is edge adjacency, not just vertex proximity.
    adj=[set() for _ in me.polygons]
    for e,fs in edge_faces.items():
        for f in fs: adj[f].update(x for x in fs if x!=f)
    boundary=[e for e,fs in edge_faces.items() if len(fs)==1]
    badj=defaultdict(set)
    for u,v in boundary:badj[u].add(v);badj[v].add(u)
    boundary_groups=[]; unseen=set(badj)
    while unseen:
        start=next(iter(unseen));todo=[start];verts={start};unseen.remove(start)
        while todo:
            u=todo.pop()
            for v in badj[u]:
                if v in unseen:unseen.remove(v);verts.add(v);todo.append(v)
        edges=[e for e in boundary if e[0] in verts and e[1] in verts]
        coords=[me.vertices[v].co for v in verts]
        boundary_groups.append({"vertices":sorted(verts),"edges":edges,"edge_count":len(edges),
          "degree_counts":dict(Counter(len(badj[v]) for v in verts)),
          "length_m":round(sum((me.vertices[u].co-me.vertices[v].co).length for u,v in edges),6),
          "bbox_min":q(Vector((min(p.x for p in coords),min(p.y for p in coords),min(p.z for p in coords))),6),
          "bbox_max":q(Vector((max(p.x for p in coords),max(p.y for p in coords),max(p.z for p in coords))),6),
          "centroid":q(sum(coords,Vector())/len(coords),6)})
    boundary_groups.sort(key=lambda x:x['edge_count'],reverse=True)
    boundary_component_by_vertex={v:i for i,g in enumerate(boundary_groups) for v in g['vertices']}
    result={"mesh":obj.name,"vertices":len(me.vertices),"faces":len(me.polygons),
      "edge_incidence":{"boundary":sum(len(fs)==1 for fs in edge_faces.values()),"manifold":sum(len(fs)==2 for fs in edge_faces.values()),"nonmanifold":sum(len(fs)>2 for fs in edge_faces.values())},
      "boundary_edge_components":boundary_groups,
      "face_sizes":dict(Counter(len(p.vertices) for p in me.polygons)),"seed_regions":{}}
    for fid in seed_ids:
        if fid>=len(me.polygons): continue
        frontier={fid}; visited={fid}; rings={0:[fid]}
        for k in range(1,9):
            nxt=set(x for f in frontier for x in adj[f])-visited; visited|=nxt; frontier=nxt; rings[k]=sorted(frontier)
        p=me.polygons[fid]; ids=list(p.vertices)
        result["seed_regions"][str(fid)]={"vertices":ids,"seed_face_size":len(ids),"rings":{str(k):len(v) for k,v in rings.items()},
         "seed_edges":[{"vertices":list(e),"face_incidence":len(edge_faces[e]),"faces":edge_faces[e]} for e in face_edges[fid]],
         "seed_boundary_edges":sum(len(edge_faces[e])==1 for e in face_edges[fid]),
         "boundary_edge_geometry":[{"vertices":list(e),"local_xyz":[q(me.vertices[v].co,6) for v in e],"face_incidence":len(edge_faces[e]),"boundary_component":boundary_component_by_vertex.get(e[0])} for e in face_edges[fid] if len(edge_faces[e])==1],
         "seed_vertex_local_xyz":{str(v):q(me.vertices[v].co,6) for v in ids},
         "seed_nonmanifold_edges":sum(len(edge_faces[e])>2 for e in face_edges[fid]),
         "seed_edge_neighbors":sorted(adj[fid]),
         "seed_vertex_neighbors":sorted(set(x for v in ids for x in vertex_faces[v] if x!=fid)),
         "ring_faces_2":sorted(set([fid]+[x for f in rings.get(1,[]) for x in adj[f]]))}
    # Object-level connected components and face normal discontinuities.
    seen=set(); components=[];component_index={}
    for start in range(len(me.polygons)):
        if start in seen: continue
        cid=len(components);todo=[start]; seen.add(start); faces=[]
        while todo:
            f=todo.pop(); faces.append(f);component_index[f]=cid
            for n in adj[f]:
                if n not in seen: seen.add(n); todo.append(n)
        vids=sorted({v for f in faces for v in me.polygons[f].vertices});coords=[me.vertices[v].co for v in vids]
        components.append({"component":cid,"faces":len(faces),"face_ids_range":[min(faces),max(faces)],"vertex_count":len(vids),
          "bbox_min":q(Vector((min(p.x for p in coords),min(p.y for p in coords),min(p.z for p in coords))),6),
          "bbox_max":q(Vector((max(p.x for p in coords),max(p.y for p in coords),max(p.z for p in coords))),6),
          "centroid":q(sum(coords,Vector())/len(coords),6)})
    result["face_components"]=components
    for g in boundary_groups:
        adjacent_faces={f for e in g['edges'] for f in edge_faces[e]}
        g["adjacent_face_components"]=sorted({component_index[f] for f in adjacent_faces})
    seam_pairs=[]
    for i,ga in enumerate(boundary_groups):
        va=[me.vertices[v].co for v in ga['vertices']]
        for j,gb in enumerate(boundary_groups):
            if i==j or j<i:continue
            vb=[me.vertices[v].co for v in gb['vertices']]
            if not va or not vb:continue
            da=sorted(min((x-y).length for y in vb) for x in va);db=sorted(min((y-x).length for x in va) for y in vb)
            centroid_dist=(Vector(ga['centroid'])-Vector(gb['centroid'])).length
            if centroid_dist<0.4:
                seam_pairs.append({"components":[i,j],"adjacent_face_components":[ga['adjacent_face_components'],gb['adjacent_face_components']],"centroid_distance_m":round(centroid_dist,6),
                 "a_to_b_nearest_m":{"min":round(da[0],6),"p50":round(da[len(da)//2],6),"p95":round(da[int(.95*(len(da)-1))],6)},
                 "b_to_a_nearest_m":{"min":round(db[0],6),"p50":round(db[len(db)//2],6),"p95":round(db[int(.95*(len(db)-1))],6)}})
    result["boundary_pair_proximity"]=seam_pairs
    result["coincident_boundary_pairs"]=[]
    for ia,ib in ([(1,2),(1,3)] if obj.name=='Human.male_casualsuit04' else [(2,6)]):
        if max(ia,ib)>=len(boundary_groups):continue
        va=boundary_groups[ia]['vertices'];vb=boundary_groups[ib]['vertices'];used=set()
        for u in va:
            p=me.vertices[u].co;best=min(((p-me.vertices[v].co).length,v) for v in vb if v not in used)
            d,v=best
            if d<=1e-4:
                used.add(v);wa=weights(obj,u);wb=weights(obj,v)
                ma={n:w for w,n in wa};mb={n:w for w,n in wb};l1=sum(abs(ma.get(n,0)-mb.get(n,0)) for n in set(ma)|set(mb))
                result['coincident_boundary_pairs'].append({'boundary_components':[ia,ib],'vertices':[u,v],'rest_distance_m':round(d,8),'weight_l1_difference':round(l1,6),'weights':[wa,wb]})
    result["face_component_sizes_desc"]=sorted((c['faces'] for c in components),reverse=True)[:20]
    result["seed_regions_component"]={str(fid):component_index.get(fid) for fid in seed_ids if fid<len(me.polygons)}
    # Report vertices duplicated at effectively identical object-local coordinates.
    buckets=defaultdict(list)
    for v in me.vertices:
        key=tuple(round(float(c),7) for c in v.co); buckets[key].append(v.index)
    dup=[ids for ids in buckets.values() if len(ids)>1]
    result["coincident_vertex_groups"]={"groups":len(dup),"vertices_in_groups":sum(map(len,dup)),"examples":dup[:40]}
    # Edge length distribution and skinny-face ranking in each seed's 3-ring.
    edge_len=[]
    for e in me.edges: edge_len.append((me.vertices[e.vertices[0]].co-me.vertices[e.vertices[1]].co).length)
    vals=sorted(edge_len)
    def pct(p): return round(float(vals[min(len(vals)-1,int((len(vals)-1)*p))]),7) if vals else 0
    result["edge_length_m"]={"min":pct(0),"p05":pct(.05),"median":pct(.5),"p95":pct(.95),"max":pct(1)}
    for fid in seed_ids:
        if fid>=len(me.polygons): continue
        neighborhood=set([fid]);
        for _ in range(3): neighborhood |= set(x for f in list(neighborhood) for x in adj[f])
        scores=[]
        for f in neighborhood:
            p=me.polygons[f]; ids=list(p.vertices); ls=[(me.vertices[ids[i]].co-me.vertices[ids[(i+1)%len(ids)]].co).length for i in range(len(ids))]
            ar=max(float(p.area),1e-14); scores.append((max(ls)**2/ar,f,ls,ar))
        result["seed_regions"][str(fid)]["three_ring_worst_aspect_faces"]=[{"face":f,"max_edge_squared_over_area":round(s,5),"edge_lengths_m":q(ls),"area_m2":round(ar,10)} for s,f,ls,ar in sorted(scores,reverse=True)[:12]]
    return result,edge_faces,adj

def main():
    a=args_parse(); bpy.ops.wm.read_factory_settings(use_empty=True)
    if a.asset.lower().endswith('.blend'): bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
    else: bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
    scene=bpy.context.scene; arm=next(o for o in scene.objects if o.type=='ARMATURE')
    meshes={o.name:o for o in scene.objects if o.type=='MESH'}
    act=next((x for x in bpy.data.actions if a.clip in x.name),None)
    if act is None: raise RuntimeError('phone action missing: '+a.clip)
    arm.animation_data_create()
    for t in arm.animation_data.nla_tracks:t.mute=True
    arm.animation_data.action=None
    for pb in arm.pose.bones: pb.rotation_mode='QUATERNION';pb.rotation_quaternion=(1,0,0,0);pb.location=(0,0,0);pb.scale=(1,1,1)
    topo={m:topology(meshes[m],ids) for m,ids in SEEDS.items() if m in meshes for ids in [SEEDS[m]]}
    arm.animation_data.action=act
    if act.slots: arm.animation_data.action_slot=act.slots[0]
    frame_list=[int(x) for x in a.frames.split(',') if x.strip()]
    report={"asset":os.path.abspath(a.asset),"blender":bpy.app.version_string,"clip":act.name,"frame_range":list(act.frame_range),"topology":{k:v[0] for k,v in topo.items()},"poses":[]}
    for frame in [None]+frame_list:
        if frame is None:
            arm.animation_data.action=None;frame_label='bind';scene.frame_set(0)
        else:
            arm.animation_data.action=act
            if act.slots:arm.animation_data.action_slot=act.slots[0]
            frame_label=frame;scene.frame_set(frame)
        bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get()
        points={};polys={}
        for name in SEEDS:
            if name not in meshes:continue
            ob=meshes[name];ev=ob.evaluated_get(dg); me=ev.to_mesh();points[name]=[ev.matrix_world@v.co for v in me.vertices];polys[name]=[tuple(p.vertices) for p in me.polygons];ev.to_mesh_clear()
        row={"frame":frame,"meshes":{},"surface_relationship":{},"boundary_seams":[],"coincident_pair_deformation":[]}
        for m in SEEDS:
            if m not in points:continue
            for pair in topo[m][0].get('coincident_boundary_pairs',[]):
                u,v=pair['vertices'];d=float((points[m][u]-points[m][v]).length)
                row['coincident_pair_deformation'].append({'mesh':m,'boundary_components':pair['boundary_components'],'vertices':[u,v],
                    'rest_distance_m':pair['rest_distance_m'],'frame_distance_m':round(d,7),'weight_l1_difference':pair['weight_l1_difference']})
        seam_defs={"Human.male_casualsuit04":[(1,2),(1,3)],"Human_export":[(2,5),(2,6)]}
        for m,pairs in seam_defs.items():
            if m not in points:continue
            groups=topo[m][0]['boundary_edge_components']
            for ia,ib in pairs:
                if max(ia,ib)>=len(groups):continue
                va=groups[ia]['vertices'];vb=groups[ib]['vertices'];pa=points[m];pb=points[m]
                if m=='Human.male_casualsuit04':
                    focus_face=368 if (ia,ib)==(1,2) else 1073
                    seed_ids_focus=[focus_face]
                else:
                    seed_ids_focus=[2342]
                seed_pts=[meshes[m].matrix_world @ meshes[m].data.vertices[v].co for fid in seed_ids_focus for v in meshes[m].data.polygons[fid].vertices]
                radius=0.12
                va_local=[v for v in va if min((pa[v]-s).length for s in seed_pts)<=radius]
                vb_local=[v for v in vb if min((pb[v]-s).length for s in seed_pts)<=radius]
                def directed(src,dst,srcpts,dstpts):
                    vals=[];nearest=[]
                    for v in src:
                        d,w=min(((srcpts[v]-dstpts[u]).length,u) for u in dst)
                        vals.append(d);nearest.append((d,v,w))
                    return vals,sorted(nearest)[:12]
                da,near_a=directed(va_local,vb_local,pa,pb) if va_local and vb_local else ([],[])
                db,near_b=directed(vb_local,va_local,pb,pa) if va_local and vb_local else ([],[])
                def pct(vals,p):
                    ordered=sorted(vals)
                    return round(float(ordered[min(len(ordered)-1,int((len(ordered)-1)*p))]),7) if ordered else None
                row['boundary_seams'].append({'mesh':m,'boundary_components':[ia,ib],
                    'adjacent_face_components':[groups[ia]['adjacent_face_components'],groups[ib]['adjacent_face_components']],
                    'focus_radius_m':radius,'focus_boundary_vertex_counts':[len(va_local),len(vb_local)],
                    'a_to_b_m':{'min':pct(da,0),'p05':pct(da,.05),'p50':pct(da,.50),'p95':pct(da,.95),'max':pct(da,1)},
                    'b_to_a_m':{'min':pct(db,0),'p05':pct(db,.05),'p50':pct(db,.50),'p95':pct(db,.95),'max':pct(db,1)},
                    'closest_a_to_b':[{'distance_m':round(d,7),'a_vertex':u,'b_vertex':v,'a_world':q(pa[u]),'b_world':q(pb[v])} for d,u,v in near_a],
                    'closest_b_to_a':[{'distance_m':round(d,7),'b_vertex':v,'a_vertex':u,'b_world':q(pb[v]),'a_world':q(pa[u])} for d,v,u in near_b]})
        for name,ids in SEEDS.items():
            if name not in meshes:continue
            ob=meshes[name]; pts=points[name]; meshrow={"modifier_stack":[{"name":m.name,"type":m.type,"show_render":m.show_render,"object":getattr(m.object,'name',None)} for m in ob.modifiers],"faces":{}}
            for fid in ids:
                p=ob.data.polygons[fid];vids=list(p.vertices);xyz=[pts[i] for i in vids]
                edge=[float((xyz[i]-xyz[(i+1)%len(xyz)]).length) for i in range(len(xyz))]
                n0=p.normal.normalized(); tri=(xyz[1]-xyz[0]).cross(xyz[2]-xyz[0]); norm=tri.normalized() if tri.length>1e-12 else Vector()
                meshrow["faces"][str(fid)]={"vertex_ids":vids,"frame_world_xyz":[q(v) for v in xyz],"area_m2":round(float(p.area),10),"edge_lengths_m":q(edge),"normal_world_from_first_triangle":q(norm),"mesh_data_normal":q(n0),"weights":{str(v):weights(ob,v) for v in vids}}
            row["meshes"][name]=meshrow
        # Surface-to-surface nearest distances and triangle overlaps, evaluated in world coordinates.
        if set(points)==set(SEEDS):
            bvh={n:make_bvh(points[n],polys[n]) for n in points}
            pairs=[]
            for src,dst in (("Human_export","Human.male_casualsuit04"),("Human.male_casualsuit04","Human_export")):
                best=[]
                for i,p in enumerate(points[src]):
                    if i%20: continue
                    hit=bvh[dst].find_nearest(p)
                    if hit and hit[3] is not None:best.append((hit[3],i,hit[0]))
                pairs.append({"from":src,"to":dst,"sample_count":len(best),"min_m":round(min((x[0] for x in best),default=0),7),"p05_m":round(sorted(x[0] for x in best)[max(0,int(len(best)*.05))],7) if best else None,"closest_samples":[{"distance_m":round(d,7),"vertex":i,"source_world":q(points[src][i]),"target_world":q(hit)} for d,i,hit in sorted(best)[:15]]})
            overlaps=bvh["Human_export"].overlap(bvh["Human.male_casualsuit04"])
            row["surface_relationship"]={"sampled_directed_nearest":pairs,"intersecting_triangle_pairs":len(overlaps),"intersection_pairs_examples":[list(x) for x in overlaps[:40]]}
        report["poses"].append(row)
    out=os.path.abspath(a.out);os.makedirs(os.path.dirname(out),exist_ok=True)
    with open(out,'w') as f:json.dump(report,f,indent=2)
    print('SHOULDER TOPOLOGY AUDIT',out,'poses',len(report['poses']))
    for name,d in report['topology'].items():
        print('MESH',name,'verts',d['vertices'],'faces',d['faces'],'components',d['face_component_sizes_desc'][:5],'edges',d['edge_incidence'])
        for fid,x in d['seed_regions'].items(): print('SEED',name,fid,'ring sizes',x['rings'],'boundary',x['seed_boundary_edges'],'nonmanifold',x['seed_nonmanifold_edges'],'face vertices',x['vertices'])
    for p in report['poses']:
        print('POSE',p['frame'],'intersections',p.get('surface_relationship',{}).get('intersecting_triangle_pairs'))

if __name__=='__main__':main()
