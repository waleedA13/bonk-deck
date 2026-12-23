"""Numbers behind the owner questions. Adds R['options'] to out/results.json."""
import json, numpy as np
from geo import *
R=json.load(open('out/results.json')); F=full(); S={s[0]:s for s in SPAWNS}
def p5(s): return [(s[1]+a,s[2]+b) for a,b in ((0,0),(-3,-3),(3,-3),(3,3),(-3,3))]
def openrays(a,b,skip): return sum(not any(seg_hit(c,*p,*q) for c in F if c['name'] not in skip) for p in p5(S[a]) for q in p5(S[b]))
o={}; o['pairs_without_fridge_door']={f'{a}-{b}':openrays(a,b,{'Fridge_Door'}) for a in S for b in S if a<b and openrays(a,b,{'Fridge_Door'})}
o['pairs_without_mw_door']={f'{a}-{b}':openrays(a,b,{'Microwave_Door'}) for a in S for b in S if a<b and openrays(a,b,{'Microwave_Door'})}
v={}
for l,f in(('N',0),('E',90),('S',180),('W',270)):
    idx,b=raster(PLATE['cx'],PLATE['cz'],f); v[l]=dict(full=round(sum(float((idx==k).mean()) for k,c in enumerate(COVER) if c['kind']=='Full')*100),micro=round(sum(float((idx==k).mean()) for k,c in enumerate(COVER) if c['name'].startswith('Microwave'))*100))
o['plate_storm']=dict(views=v,farthest=round(max(math.hypot(x,z-PLATE['cz']) for x in(X0,X1) for z in(Z0,Z1)),1),nearest_full=round(min(float(dist_pts(c,PLATE['cx'],PLATE['cz'])) for c in F),1))
R['options']=o; json.dump(R,open('out/results.json','w'),indent=1); print(json.dumps(o,indent=1))
