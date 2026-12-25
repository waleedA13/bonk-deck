"""Checks added after review round 1. Merges into out/results.json. Run after checks.py and extra.py.
closest pair and earliest mutual sight (with Backyard's), frames with the kitchen walls, toaster arc over the whole tray with a
player-sized body, hidden share of the last circles, every lane over 100 and its nearest pad, 10-stud tops over their whole surface."""
import json, re, heapq, itertools, numpy as np
np.set_printoptions(legacy='1.25')
from geo import *
R=json.load(open('out/results.json')); F=full(); G=grounded(); WALLH=60.0
import sight; from sight import seen,mutual,late,BY,BP,BY_CENTRES
R['mutual']=mutual(G,[s[:3] for s in SPAWNS])
R['mutual_backyard']=mutual(BY,BP)
# --- 2 last circles: how much of the circle an attacker near its edge cannot see
R['late']={n:late(G,x,z) for n,x,z,p in STORMS}; R['late_backyard']={n:late(BY,x,z) for n,x,z in BY_CENTRES}
# low cover you can crouch behind... is cover for the body only: list what stands in or at each last circle
R['late_low']={n:[(c['name'],round(float(dist_pts(c,x,z)),1)) for c in G if c['kind']=='Low' and dist_pts(c,x,z)<=15] for n,x,z,p in STORMS}
a=[(x+r*math.cos(t),z+r*math.sin(t)) for n,x,z,p in STORMS for r in np.arange(.5,10,1) for t in np.linspace(0,2*math.pi,72,endpoint=False)]
cav=lambda x,z,g=0:(CAV[0]-g<x<CAV[1]+g) and (CAV[2]-g<z<CAV[3]+g)
R['circle_in_cavity']={n:round(100*np.mean([cav(x+10*math.sqrt(u)*math.cos(t),z+10*math.sqrt(u)*math.sin(t)) for u in np.linspace(.01,1,40) for t in np.linspace(0,2*math.pi,72,endpoint=False)])) for n,x,z,p in STORMS}
Zb=FR['blast']; R['blast']=dict(zone=Zb,floor=round((min(Zb[1],X1)-X0)*(Zb[3]-Zb[2])),pads=round(min(math.hypot(max(Zb[0]-s[1],0,s[1]-Zb[1]),max(Zb[2]-s[2],0,s[2]-Zb[3])) for s in SPAWNS),1),
    circle={n:round(100*np.mean([Zb[0]<x+10*math.sqrt(u)*math.cos(t)<Zb[1] and Zb[2]<z+10*math.sqrt(u)*math.sin(t)<Zb[3] for u in np.linspace(.01,1,40) for t in np.linspace(0,2*math.pi,72,endpoint=False)])) for n,x,z,p in STORMS},
    walk_out=round(math.hypot(Zb[1]-Zb[0],0)/WALK,2))
# --- 3 frames with the 60-stud kitchen walls (north, east, west with the fridge opening) -----------------------------------
fr={}
for i,x,z,f in SPAWNS:
    idx,b=raster(x,z,f,W=640,H=360); H,W=idx.shape; fy=math.tan(math.radians(35)); fx=fy*W/H; U,V=np.meshgrid(((np.arange(W)+.5)/W*2-1)*fx,(1-(np.arange(H)+.5)/H*2)*fy); a=math.radians(f); dx=math.sin(a)+U*math.cos(a); dz=-math.cos(a)+U*math.sin(a); wall=np.zeros(idx.shape,bool); b=b.copy()
    with np.errstate(divide='ignore',invalid='ignore'):
        for ax,c,h in(('z',Z0,X1),('x',X1,Z1),('x',X0,Z1)):
            t=(c-z)/dz if ax=='z' else (c-x)/dx; o=x+dx*t if ax=='z' else z+dz*t; y=EYE+V*t; m=(t>0)&(t<b)&(y>0)&(y<WALLH)&(abs(o)<=h)
            if c==X0: m&=~((o>ALCOVE['z0'])&(o<ALCOVE['z1'])&(y<FR['inh']))
            b[m]=t[m]; wall[m]=True
    fu=np.isin(idx,[k for k,c in enumerate(COVER) if c['kind']=='Full'])&~wall
    fr[str(i)]=dict(full30=round(float((fu&(b<=30)).mean()*100),1),with_walls30=round(float(((fu|wall)&(b<=30)).mean()*100),1),walls_all=round(float(wall.mean()*100),1),cavity=round(float((np.isin(idx,[-1])&(x+dx*b>CAV[0])&(x+dx*b<CAV[1])&(z+dz*b>CAV[2])&(z+dz*b<CAV[3])).mean()*100),1))
R['frames_walls']=fr
# --- 4 toaster: every spot of the tray, aimed from the player's own position at one Target, body 4 wide and 5 tall -----------
hx,hz=TO['tray']; tw=TO['trayw']/2; H_=TO['rise']; vy=math.sqrt(2*GRAVITY*H_); T=2*vy/GRAVITY; body=2.0; res=[]
for ox in np.arange(-tw,tw+.1,.5):
    for oz in np.arange(-tw,tw+.1,.5):
        t=np.linspace(0,1,241); x=hx+ox+(TO['target'][0]-hx-ox)*t; z=hz+oz+(TO['target'][1]-hz-oz)*t; y=vy*T*t-.5*GRAVITY*(T*t)**2; side=99.; sn=''; roof=99.
        for c in COVER:
            d=dist_pts(c,x,z)
            if c['kind']=='Roof': m=d<=body; roof=min(roof,float((c['y0']-(y[m]+5)).min())) if m.any() else roof; continue
            m=(y<c['y0']+c['sy'])&(y+5>c['y0'])
            if c['name']=='Toaster': continue      # you leave it behind
            if m.any() and d[m].min()<side: side,sn=float(d[m].min()),c['name']
        res.append((side-body,sn,roof,math.hypot(TO['target'][0]-hx-ox,TO['target'][1]-hz-oz)/T))
R['toaster_all']=dict(cells=len(res),side=round(min(r[0] for r in res),1),side_name=min(res)[1],roof=round(min(r[2] for r in res),1),vh=[round(min(r[3] for r in res),1),round(max(r[3] for r in res),1)],body=body*2)
R['toaster']['target_to_pads_list']=sorted((round(math.hypot(TO['target'][0]-s[1],TO['target'][1]-s[2]),1),s[0]) for s in SPAWNS); R['toaster']['target_to_circles']={n:round(math.hypot(TO['target'][0]-x,TO['target'][1]-z),1) for n,x,z,p in STORMS}; R['toaster']['tray_to_circles']={n:round(math.hypot(max(abs(x-hx)-tw,0),max(abs(z-hz)-tw,0)),1) for n,x,z,p in STORMS}
# --- 5 every lane over 100 studs, exact (lanes.py), and the pad it passes -----------------------------------------------------
import lanes
def segd(p,a,b):
    a,b,p=map(np.array,(a,b,p)); t=np.clip(np.dot(p-a,b-a)/np.dot(b-a,b-a),0,1); return float(np.linalg.norm(a+t*(b-a)-p))
R['lanes_exact']=[dict(len=round(d,1),a=a,b=b,pad=min((round(segd(s[1:3],a,b),1),s[0]) for s in SPAWNS),micro=any(cav(a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t) for t in np.linspace(0,1,200))) for d,a,b in lanes.exact(F)]
R['backyard_exact']=round(lanes.exact([c for c in BY if c['kind']=='Full'])[0][0],1)
# --- 6 every 10-stud top, from standing spots 1 stud apart over the whole top --------------------------------------------------
gx,gz=grid(2.0); tops={}
base={}
for c in F:
    if c['sy']!=10: continue
    n=[]; best=0; mean=[]; far=0; pads={}
    hx_,hz_=c['sx']/2-.5,c['sz']/2-.5
    for u in np.linspace(-hx_,hx_,int(2*hx_)+1):
        for v in np.linspace(-hz_,hz_,int(2*hz_)+1):
            if c['shape']=='cyl' and math.hypot(u,v)>c['sx']/2-.5: continue
            a=math.radians(c['yaw']); n.append((c['cx']+u*math.cos(a)-v*math.sin(a),c['cz']+u*math.sin(a)+v*math.cos(a)))
    for k,(x,z) in enumerate(n):
        p=(x,14.7,z)
        for s in SPAWNS:
            if not any(hit3(q,p,np.array([s[1]]),np.array([4.0]),np.array([s[2]]))[0] for q in COVER): e=pads.setdefault(str(s[0]),[0,999.]); e[0]+=1; e[1]=min(e[1],round(math.hypot(x-s[1],z-s[2]),1))
        if k%3: continue
        o=np.ones(len(gx),bool)
        for q in COVER: o&=~hit3(q,p,gx,np.full(len(gx),4.0),gz)
        sh=o.mean()*100; mean.append(sh); best=max(best,sh); far=max(far,float(np.hypot(gx-x,gz-z)[o].max()))
    tops[c['name']]=dict(spots=len(n),best=round(best,1),mean=round(float(np.mean(mean)),1),farthest=round(far,1),pads=pads)
R['tops_all']=tops
from geo import poly_dist
R['step_ups']=sorted((round(poly_dist(poly(a,48),poly(c,48)),1),a['name'],c['name'],a['sy']) for a in G if a['kind']=='Low' and a['sy']+BASE_JUMP>=10 for c in F if c['sy']==10)[:4]
print('step_ups',R['step_ups'])
json.dump(R,open('out/results.json','w'),indent=1,default=lambda o:o.item() if hasattr(o,'item') else str(o))
for k in('mutual','mutual_backyard','late','late_backyard','late_low','circle_in_cavity','blast','frames_walls','toaster_all','lanes_exact','backyard_exact','tops_all'):
    v=R[k]; print(k); [print('  ',q if isinstance(v,list) else (q,v[q])) for q in v] if isinstance(v,(list,dict)) else print('  ',v)
