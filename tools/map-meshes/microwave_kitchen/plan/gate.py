"""One pass/fail gate for the Microwave Kitchen layout. Every hard rule, its threshold and its result, computed here from layout.py.
A layout is accepted only when every line passes. Usage: python3 gate.py [folder with another layout.py]. Writes out/gate.json."""
import sys, os, json, hashlib, math, itertools
if len(sys.argv)>1: sys.path.insert(0,os.path.abspath(sys.argv[1]))
import numpy as np
np.set_printoptions(legacy='1.25')
import layout; from geo import *; import flow, lanes, sight, palette
HERE=os.path.dirname(os.path.abspath(layout.__file__)); F=full(); G=grounded(); L=[c for c in G if c['kind']=='Low']; ROWS=[]; INFO={}
CAV=getattr(layout,'CAV',None) or (MW['x0'],MW['x1'],MW['cav0'],MW['cav1'])          # open floor inside the microwave: x0, x1, z0, z1
MOUTHS=getattr(layout,'MOUTHS',None) or (('west',(MW['x0'],MW['cav0']),(MW['x0'],MW['cav1']),(-1,0)),('east',(MW['x1'],MW['cav0']),(MW['x1'],MW['cav1']),(1,0)))
def rule(name,limit,ok,got): ROWS.append((name,limit,got,bool(ok))); print('PASS' if ok else 'FAIL','|',name,'|',limit,'|',got,flush=True)
f1=lambda v:f'{v:.1f}'
PAD={s[0]:s for s in SPAWNS}
# 1 pads
def p5(s): return [(s[1]+a,s[2]+b) for a,b in ((0,0),(-3,-3),(3,-3),(3,3),(-3,3))]
op=0
for a,b in itertools.combinations(SPAWNS,2):
    for e in (EYE,EYE_LOW):
        for p in p5(a):
            for q in p5(b): op+=not any(c['sy']>e and seg_hit(c,*p,*q) for c in F)
rule('15 spawn pairs blocked at eye 4.7 and 8.2','0 of 750 lines open',op==0,f'{op} open')
ds=sorted((math.hypot(a[1]-b[1],a[2]-b[2]),f'{a[0]}-{b[0]}') for a,b in itertools.combinations(SPAWNS,2)); rule('closest pads','55 or more',ds[0][0]>=55,f'{ds[0][0]:.1f} ({ds[0][1]})')
mk=sight.mutual(G,[s[:3] for s in SPAWNS]); mb=sight.mutual(sight.BY,sight.BP); INFO['mutual']=mk; INFO['mutual_backyard']=mb
for t in ('0.75','1.0','1.5'): a,b=mk['closest_sighting'][t],mb['closest_sighting'][t]; rule(f'closest first sight, both running, {t} s',f'{b[0]} or more (Backyard)',a[0]>=b[0],f'{a[0]} ({a[1]})')
# 2 lanes
la=lanes.exact(F,top=4000,apart=.5); INFO['lanes']=[(round(d,1),[round(v,1) for v in a],[round(v,1) for v in b]) for d,a,b in lanes.exact(F)]
def segd(p,a,b):
    a,b,p=map(np.array,(a,b,p)); t=np.clip(np.dot(p-a,b-a)/np.dot(b-a,b-a),0,1); return float(np.linalg.norm(a+t*(b-a)-p))
rule('longest open lane, exact','120 or less',not la or la[0][0]<=120,f1(la[0][0]) if la else 'none over 100')
np_=min(((segd(s[1:3],a,b),s[0],d) for d,a,b in la for s in SPAWNS),default=(99,0,0)); rule('lanes over 100, the longest line of each: nearest pad centre','4 or more',np_[0]>=4,f'{np_[0]:.1f} (pad {np_[1]}, lane {np_[2]:.1f}); {len(INFO["lanes"])} separate lanes')
def through(x,z):
    a=np.radians(np.arange(0,180,.05)); out=np.zeros(len(a))
    for s_ in (1,-1):
        dx,dz=s_*np.cos(a),s_*np.sin(a); t=np.full(len(a),200.)
        with np.errstate(divide='ignore',invalid='ignore'):
            for d,p,e in ((dx,x,X1-1.5),(dz,z,Z1-1.5)): t=np.fmin(t,np.maximum((e-p)/d,(-e-p)/d))
            for c in F:
                ox,oz=loc(c,x,z); w=math.radians(c['yaw']); lx=dx*math.cos(w)+dz*math.sin(w); lz=-dx*math.sin(w)+dz*math.cos(w)
                if c['shape']=='cyl': B=ox*lx+oz*lz; D=B*B-(ox*ox+oz*oz-c['sx']**2/4); lo=np.where(D>0,-B-np.sqrt(np.maximum(D,0)),-1); hit=lo>0
                else:
                    p1,p2=(-c['sx']/2-ox)/lx,(c['sx']/2-ox)/lx; q1,q2=(-c['sz']/2-oz)/lz,(c['sz']/2-oz)/lz; lo=np.maximum(np.minimum(p1,p2),np.minimum(q1,q2)); hit=(np.minimum(np.maximum(p1,p2),np.maximum(q1,q2))>=lo)&(lo>0)
                t=np.where(hit,np.minimum(t,lo),t)
        out+=t
    return float(out.max())
pl=[(s[0],round(through(*s[1:3]),1)) for s in SPAWNS]; INFO['pad_lines']=pl; rule('longest open line over a pad centre','110 or less (109.0 in the approved plan)',max(v for _,v in pl)<=110,', '.join(f'{i} {v}' for i,v in pl))
# 3 gaps and floor
P=[(c['name'],c['group'],poly(c,64)) for c in G]; g=[(poly_dist(p,q),n,m) for (n,a,p),(m,b,q) in itertools.combinations(P,2) if a!=b]
for n,_,p in P: g+=[(d,n,w) for w,d in(('west wall',p[:,0].min()-X0),('east wall',X1-p[:,0].max()),('north wall',p[:,1].min()-Z0),('south edge',Z1-p[:,1].max())) if d>.05]
g=min(g); rule('narrowest gap','4 or more',g[0]>=4,f'{g[0]:.2f} ({g[1]}, {g[2]})')
out=[c['name'] for c in G if (poly(c,64)[:,0].min()<X0-.06 or poly(c,64)[:,0].max()>X1+.06 or poly(c,64)[:,1].min()<Z0-.06 or poly(c,64)[:,1].max()>Z1+.06)]; rule('every piece inside the counter','none sticks out',not out,out or 'all inside')
from scipy import ndimage
fr=flow.free(G,1.2)&(np.abs(flow.gx)<=63.8)&(np.abs(flow.gz)<=48.8); lab,n=ndimage.label(fr.reshape(flow.GX.shape),np.ones((3,3))); sz=ndimage.sum(np.ones_like(lab),lab,range(1,n+1)); rule('walkable space','one region',n==1,f'{n} region(s), {100*fr.mean():.1f}% of the floor')
# 4 tops
st=min((poly_dist(poly(a,48),poly(c,48)),a['name'],c['name']) for a in L for c in F if a['sy']+BASE_JUMP>=c['sy']); rule('plain jump onto a Full top','8.2 or more from every low top that would allow it',st[0]>=8.2,f'{st[0]:.1f} ({st[1]} to {st[2]})')
gx,gz=grid(2.0); tp=[]
for c in F:
    if c['sy']>=31 or c['name'] in BLOCKED: continue
    hx,hz=c['sx']/2-.5,c['sz']/2-.5; a=math.radians(c['yaw'])
    for u in np.linspace(-hx,hx,max(3,int(hx)+1)):
        for v in np.linspace(-hz,hz,max(3,int(hz)+1)):
            if c['shape']=='cyl' and math.hypot(u,v)>c['sx']/2-.5: continue
            p=(c['cx']+u*math.cos(a)-v*math.sin(a),c['sy']+4.7,c['cz']+u*math.sin(a)+v*math.cos(a)); o=np.ones(len(gx),bool)
            for q in COVER: o&=~hit3(q,p,gx,np.full(len(gx),4.0),gz)
            tp.append((100*o.mean(),c['name']))
INFO['tops']={n:round(max(v for v,m in tp if m==n),1) for n in {m for _,m in tp}}; rule('best top anyone can stand on, share of the floor it sees','40% or less',max(tp)[0]<=40,f'{max(tp)[0]:.1f}% ({max(tp)[1]})')
# 5 toaster
hx,hz=TO['tray']; tw=TO['trayw']/2; vy=math.sqrt(2*GRAVITY*TO['rise']); T=2*vy/GRAVITY; worst=(99,'',0); roof=99; spots=getattr(layout,'LANDINGS',None) or [TO['target']]
for tx,tz in spots:
    for ox in np.arange(-tw,tw+.1,.5):
        for oz in np.arange(-tw,tw+.1,.5):
            t=np.linspace(0,1,241); x=hx+ox+(tx-hx-ox)*t; z=hz+oz+(tz-hz-oz)*t; y=vy*T*t-.5*GRAVITY*(T*t)**2
            for c in COVER:
                d=dist_pts(c,x,z)
                if c['kind']=='Roof':
                    m=d<=2; roof=min(roof,float((c['y0']-y[m]-5).min())) if m.any() else roof; continue
                m=y<c['y0']+c['sy']
                if c['name']!='Toaster' and m.any(): worst=min(worst,(float(d[m].min())-2,c['name'],(tx,tz)))
INFO['arc']=dict(range=round(math.dist(TO['tray'],TO['target']),1),spots=len(spots),up=round(vy,1),time=round(T,2)); rule('toaster arc, every tray spot to every landing spot, body 4 wide',"clear by 1 or more, roof by 1 or more",worst[0]>=1 and roof>=1,f'side {worst[0]:.1f} ({worst[1]}), roof {roof:.1f}')
ld=min((math.dist(q,s[1:3]),s[0]) for q in spots for s in SPAWNS); rule('toaster landing to the nearest pad','25 or more',ld[0]>=25,f'{ld[0]:.1f} (pad {ld[1]})')
rule('toaster rise','18 or less (MaxJumpRise)',TO['rise']<=MAX_JUMP_RISE,TO['rise'])
Z=FR['blast']; box=lambda s,x0,x1,z0,z1: math.hypot(max(x0-s[1],0,s[1]-x1),max(z0-s[2],0,s[2]-z1))
tr={'plate edge':min((math.hypot(PLATE['cx']-s[1],PLATE['cz']-s[2])-PLATE['r'],s[0]) for s in SPAWNS),'tray edge':min((box(s,hx-tw,hx+tw,hz-tw,hz+tw),s[0]) for s in SPAWNS),'cold zone':min((box(s,*Z),s[0]) for s in SPAWNS)}
INFO['triggers']={k:(round(v,1),p) for k,(v,p) in tr.items()}; rule('pad to the edge of the nearest trigger','20 or more',min(tr.values())[0]>=20,', '.join(f'{k} {v:.1f} (pad {p})' for k,(v,p) in tr.items()))
# 6 storm centres
def circ(x,z): return min(math.hypot(max(CAV[0]-x,0,x-CAV[1]),max(CAV[2]-z,0,z-CAV[3])),99)
cc=min((circ(x,z),n) for n,x,z,p in STORMS); rule('10-stud end circle to the cavity','10 or more',cc[0]>=10,f'{cc[0]:.1f} ({cc[1][12:]})')
reg=flow.region(F,8.0); base=reg(*STORMS[0][1:3])
for n,x,z,p in STORMS:
    e=flow.centre_entry(G,x,z,pads=SPAWNS); INFO['entry_'+n]=e; rule(f'{n[12:]}: ways in, minimum cut to 55 studs','28 or more (Backyard lowest)',e['cut']>=28,f"{e['cut']:.1f}: "+', '.join(f'{s} {w}' for s,w in e['openings']))
    rule(f'{n[12:]}: entries from two clear sides','two openings of 8 or more, middles 90 degrees or more apart',e['apart']>=90,f"{e['apart']} degrees apart"); rule(f'{n[12:]}: pads that start inside that cut','none',not e['inside'],'none' if not e['inside'] else 'pad '+', '.join(map(str,e['inside'])))
lost=[f'pad {s[0]}' for s in SPAWNS if reg(*s[1:3])!=base or base is None]+[n[12:] for n,x,z,p in STORMS if reg(x,z)!=base]
rule('no pad shares a pocket with a centre','all six pads and all centres in one space with every way under 8 closed',not lost,'one space' if not lost else 'cut off: '+', '.join(lost))
lw={n[12:]:min((float(dist_pts(c,x,z)),c['name']) for c in L) for n,x,z,p in STORMS}; pm=[n[12:] for n,x,z,p in STORMS if p][0]; INFO['low']={k:(round(v,1),m) for k,(v,m) in lw.items()}; rule('low cover inside the Primary end circle','within 10',lw[pm][0]<10,f'{lw[pm][1]} at {lw[pm][0]:.1f}')
def endfree(H,x,z):
    a=np.linspace(-10,10,81); X,Z_=np.meshgrid(x+a,z+a); m=np.hypot(X-x,Z_-z)<=10; k=m&(abs(X)<64)&(abs(Z_)<49)
    for c in H: k&=dist_pts(c,X,Z_)>=1
    return round(100*float(k.sum()/m.sum()))
ef={n[12:]:endfree(G,x,z) for n,x,z,p in STORMS}; eb=min(endfree(sight.BY,x,z) for n,x,z in sight.BY_CENTRES); INFO['endfree']=ef; rule('free floor inside each 10-stud end circle',f'{eb}% or more (Backyard lowest)',min(ef.values())>=eb,', '.join(f'{k} {v}%' for k,v in ef.items()))
INFO['late']={n[12:]:sight.late(G,x,z) for n,x,z,p in STORMS}; INFO['late_backyard']={n:sight.late(sight.BY,x,z) for n,x,z in sight.BY_CENTRES}
lo={k:min(v[k] for v in INFO['late_backyard'].values()) for k in('15','20','25','30')}; lw_=min((v[k]-lo[k],n,k) for n,v in INFO['late'].items() for k in lo)
rule('hidden share of the closing circle at radius 15, 20, 25 and 30, every centre','not under the lowest in Backyard: '+', '.join(f'{lo[k]}%' for k in lo),lw_[0]>=0,'; '.join(n+' '+', '.join(f'{v[k]}%' for k in lo) for n,v in INFO['late'].items()))
# 6b review round 3: margins that a player with a body, and a build that is a little off, still meet
BODY=1.2; back=[flow.mincut(flow.free(sight.BY,BODY),np.hypot(flow.gx-x,flow.gz-z)<=8,np.hypot(flow.gx-x,flow.gz-z)>=55)[0] for n,x,z in sight.BY_CENTRES]
cb={n[12:]:flow.mincut(flow.free(G,BODY),np.hypot(flow.gx-x,flow.gz-z)<=8,np.hypot(flow.gx-x,flow.gz-z)>=55)[0] for n,x,z,p in STORMS}; INFO['ways_body']=cb; INFO['ways_body_backyard']=back
rule('ways in for a body 2.4 wide, every centre',f'{min(back):.0f} or more (Backyard lowest)',min(cb.values())>=min(back),', '.join(f'{k} {v:.1f}' for k,v in cb.items()))
MWB=[c for c in COVER if c['group']=='Microwave' and c['kind']=='Full']; ov={n[12:]:10-min(float(dist_pts(c,x,z)) for c in MWB) for n,x,z,p in STORMS}; INFO['body_overlap']={k:round(v,1) for k,v in ov.items()}
rule("10-stud end circle over the microwave's body",'2.5 or less (the approved plan)',max(ov.values())<=2.5,', '.join(f'{k} '+(f'{v:.1f} in' if v>0 else f'{-v:.1f} clear') for k,v in ov.items()))
def openness(items,spots=None):
    x,z=grid(2.0,items=items); fl=[c for c in items if c['kind']=='Full']; T=np.stack([x,z],1); A=T if spots is None else spots
    return np.concatenate([sight.seen(fl,A[i:i+300],T).mean(1)*100 for i in range(0,len(A),300)])
ot=float(np.median(openness(F))); ob=float(np.median(openness([c for c in sight.BY if c['kind']=='Full']))); cg=np.array([(x,z) for x in np.arange(CAV[0]+1.5,CAV[1]-1,2) for z in np.arange(CAV[2]+2,CAV[3]-1,2)]); om=float(openness(F,cg).mean()); INFO['openness']=dict(typical=round(ot,1),backyard=round(ob,1),microwave=round(om,1))
rule('openness of a typical spot: share of the floor that sees it','26% or less (approved)',ot<=26,f'{ot:.1f}% (Backyard {ob:.1f}%)'); rule('openness of a spot in the microwave, average','37% or less (approved)',om<=37,f'{om:.1f}%')
def shifted(rng,hard):
    out=[]; d={}
    for c in COVER:
        if c['group'] not in d: d[c['group']]=(rng.choice([-1,1],3) if hard else rng.uniform(-1,1,3))*(.3,.3,1.)
        u=d[c['group']]; w=dict(c,cx=c['cx']+u[0],cz=c['cz']+u[1])
        if c['group']!='Microwave': w['yaw']=c['yaw']+u[2]*(c['shape']!='cyl')
        out.append(w)
    return out
rng=np.random.default_rng(100); sg=(99,);sl=0;so=0; TR=int(os.environ.get('TRIALS',60)); touch={frozenset((n,m)) for (n,a,p),(m,b,q) in itertools.combinations(P,2) if a==b}
for k in range(TR):
    W=shifted(rng,k%2==1); WF=[c for c in W if c['kind']=='Full']; WP=[(c['name'],poly(c,48)) for c in W if c['kind']!='Roof']
    for (n,p),(m,q) in itertools.combinations(WP,2):
        if frozenset((n,m)) in touch or np.hypot(*(p.mean(0)-q.mean(0)))>32: continue
        sg=min(sg,(poly_dist(p,q),n,m))
    l=lanes.exact(WF,top=1); sl=max(sl,l[0][0] if l else 0)
    A=np.array([p5(s) for s in SPAWNS]); 
    for i,j in itertools.combinations(range(6),2): so+=int(sight.seen(WF,A[i],A[j]).sum())
INFO['shift']=dict(trials=TR,gap=round(sg[0],2),lane=round(sl,1),open=so)
rule(f'{TR} builds with every piece off by up to 0.3 studs and 1 degree: narrowest gap','4 or more',sg[0]>=4,f'{sg[0]:.2f} ({sg[1]}, {sg[2]})'); rule('the same builds: longest lane','120 or less',sl<=120,f1(sl)); rule('the same builds: spawn pairs','0 lines open',so==0,f'{so} open')
# 7 mouths
for n,a,b,o in MOUTHS:
    a,b=np.array(a),np.array(b); w=float(np.linalg.norm(b-a)); u=(b-a)/w; s=np.arange(.05,w,.1); bad=None; sh={}
    for k in np.arange(.5,25.1,.5):
        q=a+u*s[:,None]+np.array(o)*k; ok=(q[:,0]>X0)&(q[:,0]<X1)&(q[:,1]>Z0)&(q[:,1]<Z1)
        for c in G: ok&=dist_pts(c,q[:,0],q[:,1])>0
        run=sorted((len(r)*.1 for r in ''.join('x' if v else ' ' for v in ok).split()),reverse=True)+[0,0]; sh[k]=run
        if k<=12 and not (run[0]>=12 or run[1]>=8): bad=bad or (k,run[:2])
    # open sight straight out of the mouth, full cover only
    f=flow.free(G); d=(flow.gx-a[0])*o[0]+(flow.gz-a[1])*o[1]; r=(flow.gx-a[0])*u[0]+(flow.gz-a[1])*u[1]; f&=d>0; e=np.maximum(np.maximum(-r,r-w),0); cut,_=flow.mincut(f,(d<=.6)&(e==0),np.hypot(d,e)>=14)
    low=min((min(sh[k][0],99),k) for k in sh if k<=12); far=[bool(sum(min(v,99) for v in sh[k][:4])) for k in sh]
    clr=[math.nan]; pts=a+u*s[:,None]; oo=np.ones(len(s),bool)
    for c in F: oo&=~seg_hit(c,pts[:,0]+o[0]*.05,pts[:,1]+o[1]*.05,pts[:,0]+o[0]*12,pts[:,1]+o[1]*12)
    INFO['mouth_'+n]=dict(widest_at_worst=round(low[0],1),at=float(low[1]),cut=cut,open12=round(100*oo.mean()))
    rule(f'{n} mouth: clear width at every step to 12 studs out','12 in one, or two of 8',bad is None,f'narrowest step {low[0]:.1f} at {low[1]:.0f}, {100*oo.mean():.0f}% of the mouth looks out 12 or more' if bad is None else f'{bad[1][0]:.1f} and {bad[1][1]:.1f} at {bad[0]} out'); rule(f'{n} mouth: ways out, minimum cut to 14 studs','12 or more',cut>=12,f1(cut))
# 8 first frames, with the 60-stud walls
WALLH=60.; fq=[]
def look(i,x,z,fc,W=640,H=360):
    idx,b=raster(x,z,fc,W=W,H=H); fy=math.tan(math.radians(35)); fx=fy*W/H; U,V=np.meshgrid(((np.arange(W)+.5)/W*2-1)*fx,(1-(np.arange(H)+.5)/H*2)*fy); a=math.radians(fc); dx=math.sin(a)+U*math.cos(a); dz=-math.cos(a)+U*math.sin(a); wall=np.zeros(idx.shape,bool); b=b.copy()
    with np.errstate(divide='ignore',invalid='ignore'):
        for ax,c,h in(('z',Z0,X1),('x',X1,Z1),('x',X0,Z1)):
            t=(c-z)/dz if ax=='z' else (c-x)/dx; q=x+dx*t if ax=='z' else z+dz*t; y=EYE+V*t; m=(t>0)&(t<b)&(y>0)&(y<WALLH)&(abs(q)<=h)
            if c==X0: m&=~((q>ALCOVE['z0'])&(q<ALCOVE['z1'])&(y<FR['inh']))
            b[m]=t[m]; wall[m]=True
        # rays that enter the lit cavity through an open mouth with nothing in front of them
        cav=np.zeros(idx.shape,bool); plate=np.zeros(idx.shape,bool)
        for n,p,q,o in MOUTHS:
            t=(p[0]-x)/dx if o[0] else (p[1]-z)/dz; w=z+dz*t if o[0] else x+dx*t; lo,hi=sorted((p[1],q[1]) if o[0] else (p[0],q[0])); y=EYE+V*t; inward=(dx*o[0]+dz*o[1])<0; cav|=(t>0)&inward&(w>lo)&(w<hi)&(y>0)&(y<MW['roof0'])&(b>t+.2)
        plate=(idx==-1)&~wall&(np.hypot(x+dx*b-PLATE['cx'],z+dz*b-PLATE['cz'])<PLATE['r'])
    fu=np.isin(idx,[k for k,c in enumerate(COVER) if c['kind'] in('Full','Roof')])&~wall; mid=np.abs((np.arange(W)+.5)/W*2-1)<=.75; p=lambda m:round(float(m.mean()*100),1); mw=np.isin(idx,[k for k,c in enumerate(COVER) if c['group']=='Microwave'])&~wall
    return dict(pad=i,near=round(float(b[fu].min()),1) if fu.any() else 99.,full30=p(fu&(b<=30)),walls30=p((fu|wall)&(b<=30)),microwave=p(mw),cavity=p(cav&mid[None,:]),cav_wide=round(100*float(cav.any(0).mean())),plate=p(plate),floor=p((idx==-1)&~wall))
for s in SPAWNS: fq.append(look(*s))
INFO['frames']=fq; w=min((q['near'],q['pad']) for q in fq); rule('nearest Full cover in a first frame','12 or more (from #99)',w[0]>=12,f'{w[0]} (pad {w[1]})'); w=max((q['full30'],q['pad']) for q in fq); rule('Full cover within 30 studs in a first frame','25% or less (from #99)',w[0]<=25,f'worst {w[0]}% (pad {w[1]})'); w=max((q['walls30'],q['pad']) for q in fq); rule('surfaces within 30 studs in a first frame, walls included','35% or less',w[0]<=35,f'worst {w[0]}% (pad {w[1]})')
HERO=6.0;   # set by eye on the renders: at 6.4% the mouth is plain to see, at 5.2% a tin hides it
h=[q for q in fq if q['cavity']>=HERO]; rule('first frames looking into the lit cavity through an open mouth',f'3 or more of 6: {HERO:.0f}% of the picture or more, counted in its middle three quarters',len(h)>=3,f'{len(h)}: '+', '.join(f"pad {q['pad']} {q['cavity']}%" for q in fq))
# 9 bots, from the freshest checks.py run on this very file
try:
    R=json.load(open(os.path.join(HERE,'out/results.json'))); same=R.get('layout_sha')==hashlib.sha1(open(layout.__file__,'rb').read()).hexdigest() or HERE.endswith('base1'); b=R['bots']; rule('bot graph','no dead ends, one component, links 30 or less',same and b['dead_ends']==0 and b['components']==1 and b['longest']<=30,(f"{b['nodes']} nodes, {b['links']} links, {b['dead_ends']} dead ends, longest {b['longest']}") if same else 'results.json is from another layout: run checks.py')
except FileNotFoundError: rule('bot graph','no dead ends',False,'run checks.py')
if 'b' in globals(): w=b['worst_route']; rule('longest bot route over the walked way, pad to storm centre','1.5 or less',same and w[0]<=1.5,f'{w[0]} (pad {w[1]} to {w[2]})')
# 10 palette
allc=[(n,h) for n,r in palette.RAMPS.items() for h in r]; d=min((palette.dist(h,v),n,h,k) for n,h in allc+list(palette.GLOW.items()) for k,v in palette.RESERVED.items()); rule('palette to Curse, HUD and Danger','70 or more',d[0]>=70,f'{d[0]:.0f} ({d[1]} {d[2]} to {d[3]})')
ras=[h for n,h in allc if n.startswith('Raspberry')]; d=min((palette.dist(h,k),n,k,h) for n,k in allc if not n.startswith('Raspberry') for h in ras); rule('Raspberry tones to every other prop tone','70 or more',d[0]>=70,f'{d[0]:.0f} ({d[3]} to {d[1]} {d[2]})')
bad=[r for r in ROWS if not r[3]]; print(f'\n{len(ROWS)-len(bad)} of {len(ROWS)} pass'); print('INFO',json.dumps({k:v for k,v in INFO.items() if k not in('mutual_backyard',)},indent=None,default=str)[:6000])
os.makedirs(os.path.join(HERE,'out'),exist_ok=True); json.dump(dict(rows=[list(map(str,r[:3]))+[r[3]] for r in ROWS],info=INFO,sha=hashlib.sha1(open(layout.__file__,'rb').read()).hexdigest()),open(os.path.join(HERE,'out/gate.json'),'w'),indent=1,default=str)
sys.exit(bool(bad))
