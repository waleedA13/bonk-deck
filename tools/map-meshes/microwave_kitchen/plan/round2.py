"""Checks added after review round 2, for the interactive pieces against the real storm clock. Merges into out/results.json."""
import json, math, numpy as np
from geo import *
import flow
R=json.load(open('out/results.json')); G=grounded()
CFG=dict(round=60,start=35,r0=140.,r1=10.); rad=lambda t:CFG['r0']-(CFG['r0']-CFG['r1'])*max(0,min(1,(t-CFG['start'])/(CFG['round']-CFG['start']))); when=lambda r:CFG['start']+(CFG['r0']-r)/(CFG['r0']-CFG['r1'])*(CFG['round']-CFG['start'])
# toaster: when does the landing spot, and the tray, fall outside the circle, per centre
hx,hz=TO['tray']; R['toaster_storm']={n[12:]:dict(target=round(math.dist((x,z),TO['target']),1),target_out=round(when(math.dist((x,z),TO['target'])),1),tray=round(math.dist((x,z),(hx,hz)),1),tray_out=round(when(math.dist((x,z),(hx,hz))),1)) for n,x,z,p in STORMS}
# cold zone: share of the walkable floor inside the circle at every blast, if the round ends at each centre
Z=FR['blast']; xs=np.arange(ALCOVE['x0']+.25,X1,.5); zs=np.arange(Z0+.25,Z1,.5); gx,gz=[a.ravel() for a in np.meshgrid(xs,zs)]; ok=(gx>X0)|((gz>ALCOVE['z0'])&(gz<ALCOVE['z1']))
for c in G: ok&=dist_pts(c,gx,gz)>0
gx,gz=gx[ok],gz[ok]; cold=(gx>Z[0])&(gx<Z[1])&(gz>Z[2])&(gz<Z[3]); BL=(15,29,43,57)
def share(x,z,r): k=np.hypot(gx-x,gz-z)<=r; return round(100*float((cold&k).sum()/max(k.sum(),1)))
R['blast_times']=dict(times=BL,radius=[round(rad(t),1) for t in BL],floor_share=round(100*float(cold.mean()),1),by_centre={n[12:]:[share(x,z,rad(t)) for t in BL] for n,x,z,p in STORMS},last_circle={n[12:]:share(x,z,10) for n,x,z,p in STORMS})
R['walkable_cells']=int(len(gx))
# five landing spots: the plate's middle and four round it, all clear of each other by a body width
L_=getattr(__import__('layout'),'LANDINGS',[TO['target']]); R['landings']=dict(spots=L_,ring=round(max(math.dist(p,TO['target']) for p in L_),1),apart=round(min([math.dist(p,q) for i,p in enumerate(L_) for q in L_[:i]] or [0]),1),ranges=[round(min(math.dist(p,(hx,hz)) for p in L_),1),round(max(math.dist(p,(hx,hz)) for p in L_),1)])
json.dump(R,open('out/results.json','w'),indent=1)
for k in('toaster_storm','blast_times','landings'): print(k,R[k])
