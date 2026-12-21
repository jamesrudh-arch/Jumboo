#!/usr/bin/env python3
"""Build isolated, reversible shoulder skin-weight patches (not a character candidate).

Automatic weights are computed on temporary duplicate meshes. The original mesh parent, transform,
modifier stack, materials and topology are preserved. A graph-distance patch preserves surface topology;
a spatial-distance patch also reaches nearby disconnected garment/body shells. Both blend original weights
to bone-heat weights with a smooth feather, testing the demonstrated shoulder influence mismatch.
"""
import argparse, heapq, json, math, os, sys
import bpy

SEEDS={"Human.male_casualsuit04":[1073,368],"Human_export":[2342]}

def parse():
 av=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
 p=argparse.ArgumentParser();p.add_argument('--asset',required=True);p.add_argument('--out-dir',required=True)
 p.add_argument('--configs',default='0.04:0.12,0.08:0.22',help='comma-separated inner:outer patch radii in metres')
 p.add_argument('--metric',choices=('graph','spatial','component'),default='graph',help='spatial reaches disconnected shells; component reweights whole named connected components')
 p.add_argument('--components',default='Human.male_casualsuit04:all;Human_export:1',help='semicolon-separated mesh:all or mesh:component_id selectors for component mode')
 return p.parse_args(av)

def group_weights(obj):
 names={g.index:g.name for g in obj.vertex_groups}
 return [{names[g.group]:float(g.weight) for g in v.groups if g.weight>1e-8} for v in obj.data.vertices]

def normalize(row):
 row=sorted(((n,w) for n,w in row.items() if w>1e-8),key=lambda p:p[1],reverse=True)[:4]
 s=sum(w for _,w in row)
 return {n:w/s for n,w in row} if s>1e-12 else {}

def automatic_weights(obj, arm):
 world=obj.matrix_world.copy(); dup=obj.copy();dup.data=obj.data.copy();dup.name='__TEMP_AUTO_'+obj.name
 bpy.context.scene.collection.objects.link(dup)
 dup.parent=None;dup.matrix_world=world
 for m in list(dup.modifiers):
  if m.type=='ARMATURE':dup.modifiers.remove(m)
 for g in list(dup.vertex_groups):dup.vertex_groups.remove(g)
 bpy.ops.object.select_all(action='DESELECT');arm.select_set(True);dup.select_set(True);bpy.context.view_layer.objects.active=arm
 try:bpy.ops.object.parent_set(type='ARMATURE_AUTO')
 except Exception as e:
  bpy.data.objects.remove(dup,do_unlink=True);raise RuntimeError(f'ARMATURE_AUTO failed for {obj.name}: {e}')
 rows=group_weights(dup)
 bpy.data.objects.remove(dup,do_unlink=True)
 if len(rows)!=len(obj.data.vertices) or any(not r for r in rows):raise RuntimeError(f'auto weights incomplete for {obj.name}')
 return rows

def geodesic_distances(obj, seed_faces):
 mesh=obj.data; adj=[[] for _ in mesh.vertices]
 for e in mesh.edges:
  a,b=e.vertices; d=(mesh.vertices[a].co-mesh.vertices[b].co).length
  adj[a].append((b,d));adj[b].append((a,d))
 dist=[float('inf')]*len(mesh.vertices);queue=[]
 for fid in seed_faces:
  for vi in mesh.polygons[fid].vertices:
   if dist[vi]>0:dist[vi]=0;heapq.heappush(queue,(0.,vi))
 while queue:
  cur,u=heapq.heappop(queue)
  if cur!=dist[u]:continue
  for v,w in adj[u]:
   nd=cur+w
   if nd<dist[v]:dist[v]=nd;heapq.heappush(queue,(nd,v))
 return dist

def spatial_distances(obj,seed_faces):
 seeds=[obj.matrix_world @ obj.data.vertices[v].co for fid in seed_faces for v in obj.data.polygons[fid].vertices]
 return [min((obj.matrix_world @ v.co - s).length for s in seeds) for v in obj.data.vertices]

def smooth_factor(d,inner,outer):
 if d<=inner:return 1.0
 if d>=outer:return 0.0
 t=(d-inner)/(outer-inner);return 1.-(6*t**5-15*t**4+10*t**3)

def component_patch_vertices(obj,selector):
 if selector=='none':return set(),{'none':True}
 if selector=='all':return set(range(len(obj.data.vertices))),{'all':True}
 targets={int(x) for x in selector.split(',')};mesh=obj.data;edgefaces={};adj=[set() for _ in mesh.polygons]
 for p in mesh.polygons:
  ids=list(p.vertices)
  for i,v in enumerate(ids):edgefaces.setdefault(tuple(sorted((v,ids[(i+1)%len(ids)]))),[]).append(p.index)
 for fs in edgefaces.values():
  for f in fs:adj[f].update(x for x in fs if x!=f)
 seen=set();components=[]
 for start in range(len(mesh.polygons)):
  if start in seen:continue
  todo=[start];seen.add(start);faces=[]
  while todo:
   f=todo.pop();faces.append(f)
   for n in adj[f]:
    if n not in seen:seen.add(n);todo.append(n)
  components.append((faces,{v for f in faces for v in mesh.polygons[f].vertices}))
 if not targets or min(targets)<0 or max(targets)>=len(components):raise RuntimeError(f'{obj.name}: component set {sorted(targets)} invalid, found {len(components)}')
 selected=[components[i] for i in sorted(targets)];faces=[f for fs,_ in selected for f in fs];verts=set(v for _,vs in selected for v in vs)
 return verts,{'components':sorted(targets),'faces':len(faces),'vertices':len(verts),'face_range':[min(faces),max(faces)]}

def apply_patch(obj, original, auto, distances, inner, outer):
 blended=[];active=[];changes=[];max_delta=0.;l1=0.
 for i,(old,heat,d) in enumerate(zip(original,auto,distances)):
  alpha=smooth_factor(d,inner,outer) if math.isfinite(d) else 0.
  raw={}
  for n in set(old)|set(heat):raw[n]=(1-alpha)*old.get(n,0.)+alpha*heat.get(n,0.)
  row=normalize(raw);blended.append(row)
  if alpha>0:active.append(i)
  delta=sum(abs(row.get(n,0.)-old.get(n,0.)) for n in set(row)|set(old));max_delta=max(max_delta,delta);l1+=delta
  if delta>0.05:changes.append((i,alpha,d,delta,row))
 # Replace group assignments without changing object parent/modifiers or mesh data.
 for g in list(obj.vertex_groups):obj.vertex_groups.remove(g)
 names=sorted({n for r in blended for n in r});groups={n:obj.vertex_groups.new(name=n) for n in names}
 for i,row in enumerate(blended):
  for name,w in row.items():groups[name].add([i],w,'REPLACE')
 sums=[sum(g.weight for g in v.groups) for v in obj.data.vertices]
 if max((abs(s-1.) for s in sums),default=0)>1e-5:raise RuntimeError('normalization failed')
 return {'active_patch_vertices':len(active),'changed_over_0_05_l1':len(changes),'mean_l1_delta':l1/len(blended),'max_l1_delta':max_delta,'normalized':True,'max_influences':max(len(v.groups) for v in obj.data.vertices),'top_changes':[{'vertex':i,'alpha':round(a,4),'geodesic_m':round(d,5),'l1':round(delta,5),'new':row} for i,a,d,delta,row in sorted(changes,key=lambda x:x[3],reverse=True)[:25]]}

def main():
 a=parse();configs=[];component_selectors={}
 for item in a.components.split(';'):
  if ':' in item:
   mesh_name,selector=item.split(':',1);component_selectors[mesh_name]=selector
 for item in a.configs.split(','):
  inner,outer=map(float,item.split(':'));assert 0<=inner<outer;configs.append((inner,outer))
 os.makedirs(a.out_dir,exist_ok=True)
 for inner,outer in configs:
  bpy.ops.wm.read_factory_settings(use_empty=True)
  if a.asset.lower().endswith('.blend'):bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
  else:bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
  scene=bpy.context.scene;arm=next(o for o in scene.objects if o.type=='ARMATURE');meshes={o.name:o for o in scene.objects if o.type=='MESH'}
  selector_tag='_'.join(n.split('.')[-1].replace('casualsuit04','shirt')+s.replace(',','') for n,s in sorted(component_selectors.items())) if a.metric=='component' else ''
  variant=f'{a.metric}_{selector_tag}_{inner:.3f}_{outer:.3f}' if selector_tag else f'{a.metric}_{inner:.3f}_{outer:.3f}'
  report={'source':os.path.abspath(a.asset),'variant':variant,'metric':a.metric,'radii_m':{'inner':inner,'outer':outer},'meshes':{}}
  for name,seed in SEEDS.items():
   obj=meshes[name];parent=obj.parent;world=obj.matrix_world.copy();mods=[(m.name,m.type,m.object.name if getattr(m,'object',None) else None,m.show_viewport,m.show_render) for m in obj.modifiers]
   original=group_weights(obj);heat=automatic_weights(obj,arm)
   if a.metric=='graph':dist=geodesic_distances(obj,seed);selection={'metric':'graph'}
   elif a.metric=='spatial':dist=spatial_distances(obj,seed);selection={'metric':'spatial'}
   else:
    if name not in component_selectors:raise RuntimeError(f'missing component selector for {name}')
    patch,selection=component_patch_vertices(obj,component_selectors[name]);dist=[0. if i in patch else float('inf') for i in range(len(original))]
    inner,outer=0.,1e-5
   row=apply_patch(obj,original,heat,dist,inner,outer);row['selection']=selection
   row.update({'seed_faces':seed,'parent_preserved':obj.parent==parent,'world_matrix_preserved':all(abs(obj.matrix_world[i][j]-world[i][j])<1e-7 for i in range(4) for j in range(4)),'modifier_stack_preserved':mods==[(m.name,m.type,m.object.name if getattr(m,'object',None) else None,m.show_viewport,m.show_render) for m in obj.modifiers]})
   report['meshes'][name]=row
  out=os.path.join(a.out_dir,f'marcus_shoulder_{variant}.blend');bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out));report['output']=os.path.abspath(out)
  rep=out+'.json';open(rep,'w').write(json.dumps(report,indent=2));print('SHOULDER PATCH',variant,'out',out,'report',rep,'summary',json.dumps({k:{x:v[x] for x in ('active_patch_vertices','changed_over_0_05_l1','mean_l1_delta','max_influences')} for k,v in report['meshes'].items()}))
if __name__=='__main__':main()
