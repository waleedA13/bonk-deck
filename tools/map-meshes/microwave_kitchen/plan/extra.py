"""Extra checks: 1-stud grid for lanes over 105 studs, and views from the standable 10-stud tops. Adds to out/results.json."""
import json, numpy as np
from geo import *
R=json.load(open('out/results.json')); F=full()
gx,gz=grid(1.0); N=len(gx); best=0; cnt={k:0 for k in(105,110,115,120)}; at=None
for i in range(N):
    d=np.hypot(gx[i+1:]-gx[i],gz[i+1:]-gz[i]); k=np.where(d>105)[0]
    if not len(k): continue
    j=k+i+1; o=np.ones(len(j),bool)
    for c in F:
        q=np.where(o)[0]
        if not len(q): break
        o[q[seg_hit(c,np.full(len(q),gx[i]),np.full(len(q),gz[i]),gx[j[q]],gz[j[q]])]]=False
    if o.any():
        dd=d[k][o]
        for t in cnt: cnt[t]+=int((dd>=t).sum())
        if dd.max()>best: best=float(dd.max()); w=j[o][dd.argmax()]; at=((float(gx[i]),float(gz[i])),(float(gx[w]),float(gz[w])))
R['sight_1stud']=dict(points=N,longest=round(best,1),at=at,**{f'ge{k}':v for k,v in cnt.items()})
print('1-stud',R['sight_1stud'])
gx,gz=grid(2.0); out={}
for c in F:
    if c['sy']!=10: continue
    a=math.radians(c['yaw']); seen=[]; far=0
    for u in(-.4,0,.4):
        for v in(-.4,0,.4):
            x=c['cx']+u*c['sx']*math.cos(a)-v*c['sz']*math.sin(a); z=c['cz']+u*c['sx']*math.sin(a)+v*c['sz']*math.cos(a); p=(x,14.7,z); o=np.ones(len(gx),bool)
            for k in COVER: o&=~hit3(k,p,gx,np.full(len(gx),4.0),gz)
            seen.append(o.mean()*100); far=max(far,np.hypot(gx-x,gz-z)[o].max())
    out[c['name']]=dict(best=round(max(seen),1),farthest=round(float(far),1),pads=[i for i,px,pz,_ in SPAWNS if not any(hit3(k,(c['cx'],14.7,c['cz']),np.array([px]),np.array([4.0]),np.array([pz]))[0] for k in COVER)])
R['tops_view']=out; [print(k,v) for k,v in out.items()]
json.dump(R,open('out/results.json','w'),indent=1)
