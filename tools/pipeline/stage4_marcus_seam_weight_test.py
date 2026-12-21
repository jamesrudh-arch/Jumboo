#!/usr/bin/env python3
"""Isolated test: harmonize weights only across nearby torso/sleeve seam edge correspondences."""
import argparse,json,os,sys
import bpy
from mathutils import Vector

def parse():
 av=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
 p=argparse.ArgumentParser();p.add_argument('--asset',required=True);p.add_argument('--out',required=True);p.add_argument('--max-gap',type=float,default=.02);return p.parse_args(av)
def weight_map(obj):
 names={g.index:g.name for g in obj.vertex_groups}
 return [{names[g.group]:float(g.weight) for g in v.groups if g.weight>1e-8} for v in obj.data.vertices]
def normalize(d):
 d={n:w for n,w in d.items() if w>1e-8};s=sum(d.values());return {n:w/s for n,w in d.items()} if s>1e-12 else {}
def main():
 a=parse();bpy.ops.wm.read_factory_settings(use_empty=True)
 if a.asset.lower().endswith('.blend'):bpy.ops.wm.open_mainfile(filepath=os.path.abspath(a.asset))
 else:bpy.ops.import_scene.gltf(filepath=os.path.abspath(a.asset))
 obj=next(o for o in bpy.context.scene.objects if o.type=='MESH' and o.name=='Human.male_casualsuit04');mesh=obj.data
 # Identify boundary loops by shared edge count, same source labels as the topology audit.
 edge_faces={}
 for p in mesh.polygons:
  ids=list(p.vertices)
  for i,u in enumerate(ids):edge_faces.setdefault(tuple(sorted((u,ids[(i+1)%len(ids)]))),[]).append(p.index)
 boundary=[e for e,fs in edge_faces.items() if len(fs)==1];adj={}
 for u,v in boundary:adj.setdefault(u,set()).add(v);adj.setdefault(v,set()).add(u)
 unseen=set(adj);loops=[]
 while unseen:
  st=next(iter(unseen));todo=[st];vs={st};unseen.remove(st)
  while todo:
   u=todo.pop()
   for v in adj[u]:
    if v in unseen:unseen.remove(v);vs.add(v);todo.append(v)
  loops.append((vs,[e for e in boundary if e[0] in vs and e[1] in vs]))
 loops.sort(key=lambda x:len(x[1]),reverse=True)
 original=weight_map(obj);matches=[]
 cases=[(368,2,'positive-x'),(1073,3,'negative-x')]
 for seed,sleeve_group,side in cases:
  center=sum((obj.matrix_world@mesh.vertices[v].co for v in mesh.polygons[seed].vertices),Vector())/len(mesh.polygons[seed].vertices)
  def mid(e):return (obj.matrix_world@mesh.vertices[e[0]].co+obj.matrix_world@mesh.vertices[e[1]].co)*.5
  torso=[e for e in loops[1][1] if (mid(e)-center).length<=.14];sleeve=[e for e in loops[sleeve_group][1] if (mid(e)-center).length<=.14]
  used=set()
  for ta in torso:
   pa=[obj.matrix_world@mesh.vertices[v].co for v in ta];best=None
   for si,sb in enumerate(sleeve):
    if si in used:continue
    pb=[obj.matrix_world@mesh.vertices[v].co for v in sb]
    direct=[(pa[0]-pb[0]).length,(pa[1]-pb[1]).length];reverse=[(pa[0]-pb[1]).length,(pa[1]-pb[0]).length]
    ds=direct if sum(direct)<=sum(reverse) else reverse;order=[0,1] if ds is direct else [1,0]
    score=max(ds)
    if best is None or score<best[0]:best=(score,si,sb,order,ds)
   if best and best[0]<=a.max_gap:
    score,si,sb,order,ds=best;used.add(si)
    matches.append({'side':side,'torso_edge':list(ta),'sleeve_edge':list(sb),'pairs':[[ta[0],sb[order[0]]],[ta[1],sb[order[1]]]],'rest_gaps_m':[round(float(x),7) for x in ds]})
 # Union endpoint correspondences so multiply matched vertices receive a single common average.
 parent=list(range(len(mesh.vertices)))
 def find(x):
  while parent[x]!=x:parent[x]=parent[parent[x]];x=parent[x]
  return x
 def union(a,b):
  a=find(a);b=find(b)
  if a!=b:parent[b]=a
 for m in matches:
  for u,v in m['pairs']:union(u,v)
 clusters={}
 for m in matches:
  for u,v in m['pairs']:clusters.setdefault(find(u),set()).update((u,v))
 newweights=list(original);change_report=[]
 for vs in clusters.values():
  avg={};
  for v in vs:
   for name,w in original[v].items():avg[name]=avg.get(name,0)+w/len(vs)
  common=normalize(avg)
  for v in vs:
   delta=sum(abs(common.get(n,0)-original[v].get(n,0)) for n in set(common)|set(original[v]))
   newweights[v]=common
   if delta>1e-6:change_report.append({'vertex':v,'cluster':sorted(vs),'weight_l1_delta':round(delta,7),'old':original[v],'new':common})
 for g in list(obj.vertex_groups):obj.vertex_groups.remove(g)
 names=sorted({n for row in newweights for n in row});groups={n:obj.vertex_groups.new(name=n) for n in names}
 for i,row in enumerate(newweights):
  for name,w in row.items():groups[name].add([i],w,'REPLACE')
 sums=[sum(g.weight for g in v.groups) for v in mesh.vertices]
 if any(abs(s-1)>1e-5 for s in sums):raise RuntimeError('weight sums invalid')
 rep={'asset':os.path.abspath(a.asset),'output':os.path.abspath(a.out),'method':'common normalized average weights on nearby opposite torso/sleeve boundary endpoint pairs; mesh geometry unchanged','max_bind_edge_gap_m':a.max_gap,'corresponding_edges':len(matches),'paired_vertices':len(clusters),'changed_vertices':len(change_report),'all_vertices_weighted':all(v.groups for v in mesh.vertices),'max_influences':max(len(v.groups) for v in mesh.vertices),'matches':matches,'weight_changes':change_report}
 bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(a.out));open(a.out+'.json','w').write(json.dumps(rep,indent=2));print('SEAM WEIGHT TEST',json.dumps({k:rep[k] for k in ('output','corresponding_edges','paired_vertices','changed_vertices','all_vertices_weighted','max_influences')}))
if __name__=='__main__':main()
