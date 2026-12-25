"""All plan checks for I-100, from layout.py. Writes out/results.json, and bots.json (the graph the build uses)."""
import json, itertools, heapq, math, numpy as np
np.set_printoptions(legacy='1.25')
from geo import *
import hashlib
R={'layout_sha':hashlib.sha1(open('layout.py','rb').read()).hexdigest()}
F=full(); L=[c for c in COVER if c['kind']=='Low']; G=grounded()
# fridge alcove walls, only matter for rays from inside it
SHELL=[dict(cx=-66,cz=(Z0+ALCOVE['z0'])/2,sx=2,sz=ALCOVE['z0']-Z0,yaw=0,shape='box',kind='Shell',name='WallW_N'),
       dict(cx=-66,cz=(Z1+ALCOVE['z1'])/2,sx=2,sz=Z1-ALCOVE['z1'],yaw=0,shape='box',kind='Shell',name='WallW_S')]
SHELL[0]['cx']=SHELL[1]['cx']=-66.0
R['counts']=dict(full=len(F),low=len(L),full_pieces=len({c['name'] for c in F}),heights_full=sorted({c['sy'] for c in F}),heights_low=sorted({c['sy'] for c in L}))
assert all(c['sy']>=9 for c in F) and all(c['sy']<=3.5 for c in L)
# 1 pairs
def pads5(s): return [(s[1]+a,s[2]+b) for a,b in ((0,0),(-3,-3),(3,-3),(3,3),(-3,3))]
pairs=[]
for a,b in itertools.combinations(SPAWNS,2):
    res={}
    for ea in (EYE,EYE_LOW):
        for eb in (EYE,EYE_LOW):
            op=0; bl={}
            for p in pads5(a):
                for q in pads5(b):
                    hs=[c['name'] for c in F if min(c['sy'],99)>max(ea,eb) and seg_hit(c,*p,*q)]
                    op+=not hs
                    for h in hs: bl[h]=bl.get(h,0)+1
            res[f'{ea}-{eb}']=op
    pairs.append(dict(pair=f'{a[0]}-{b[0]}',dist=round(math.hypot(a[1]-b[1],a[2]-b[2]),1),open=res,by=[k for k,v in sorted(bl.items(),key=lambda t:-t[1])][:3]))
R['pairs']=pairs; R['pairs_open_total']=sum(sum(p['open'].values()) for p in pairs)
R['pad_spacing']=sorted((p['dist'],p['pair']) for p in pairs)[:3]
# 2 gaps
P=[(c['name'],c['group'],poly(c,64)) for c in G]; gaps=[]
for (n1,g1,p1),(n2,g2,p2) in itertools.combinations(P,2):
    d=poly_dist(p1,p2)
    if g1!=g2: gaps.append((round(d,2),n1,n2))
    elif 0.05<d<4 : gaps.append((round(d,2),n1,n2+' (same prop)'))
for n,g,p in P:
    for w,d in (('west wall',p[:,0].min()-X0),('east wall',X1-p[:,0].max()),('north wall',p[:,1].min()-Z0),('south edge',Z1-p[:,1].max())):
        if d>0.05: gaps.append((round(d,2),n,w))
gaps.sort(); R['gaps_lowest']=gaps[:12]; R['gap_min']=gaps[0][0]
# 3 sightlines 2-stud grid, both eye heights (all Full over 8.2 so the footprint test is the same; low cover removed as blocker)
gx,gz=grid(2.0,items=F); N=len(gx); I,J=np.triu_indices(N,1); d=np.hypot(gx[I]-gx[J],gz[I]-gz[J])
o=np.ones(len(I),bool)
for c in sorted(F,key=lambda c:-max(c['sx'],c['sz'])):
    k=np.where(o)[0]; o[k[seg_hit(c,gx[I[k]],gz[I[k]],gx[J[k]],gz[J[k]])]]=False
dd=d[o]; R['sight']=dict(points=N,pairs=len(I),open_pairs=int(o.sum()),longest=round(dd.max(),1),**{f'ge{t}':int((dd>=t).sum()) for t in (80,90,100,105,110,115)},median=round(float(np.median(dd)),1))
k=np.where(o)[0]; k=k[np.argsort(-d[k])]; lanes=[]
for q in k[:6000]:
    a=(gx[I[q]],gz[I[q]]);b=(gx[J[q]],gz[J[q]])
    if all(math.hypot(a[0]-s[0][0],a[1]-s[0][1])+math.hypot(b[0]-s[1][0],b[1]-s[1][1])>24 for s in lanes): lanes.append((a,b,round(float(d[q]),1)))
    if len(lanes)>=6: break
R['lanes']=lanes
# visibility share of every floor point (how many other floor points see it)
vis=np.zeros(N); np.add.at(vis,I[o],1); np.add.at(vis,J[o],1); vis=vis/N*100
R['exposure_map']=dict(median=round(float(np.median(vis)),1),p10=round(float(np.percentile(vis,10)),1),p90=round(float(np.percentile(vis,90)),1))
def expo(px,pz,items):
    r=np.ones(N,bool)
    for c in items: r&=~seg_hit(c,gx,gz,np.full(N,px),np.full(N,pz))
    return r
def region_expo(pts):
    e=[expo(x,z,F+SHELL).mean()*100 for x,z in pts]; return dict(n=len(pts),min=round(min(e),1),mean=round(float(np.mean(e)),1),max=round(max(e),1))
cav=[(x,z) for x in np.arange(CAV[0]+1.5,CAV[1]-1,2) for z in np.arange(CAV[2]+2,CAV[3]-1,2)]
alc=[(x,z) for x in np.arange(ALCOVE['x0']+1.5,ALCOVE['x1'],2) for z in np.arange(ALCOVE['z0']+1.5,ALCOVE['z1']-1,2)]
R['exposure_microwave']=region_expo(cav); R['exposure_fridge']=region_expo(alc)
pe=[]
for s in SPAWNS:
    m=np.zeros(N,bool)
    for p in pads5(s): m|=expo(*p,F)
    pe.append(dict(pad=s[0],share=round(m.mean()*100,1),farthest=round(float(np.hypot(gx[m]-s[1],gz[m]-s[2]).max()),1)))
R['pad_exposure']=pe
# which pads can the fridge room and the plate see
def pads_seen(pts): 
    out={}
    for s in SPAWNS:
        ds=[math.hypot(x-s[1],z-s[2]) for x,z in pts if any(not any(seg_hit(c,x,z,*p) for c in F+SHELL) for p in pads5(s))]
        if ds: out[s[0]]=round(min(ds),1)
    return out
R['fridge_sees_pads']=pads_seen(alc); R['microwave_sees_pads']=pads_seen(cav)
# 4 walkable region on a 0.5 grid, cover grown by 1.2 (agent radius)
step=0.5; xs=np.arange(X0+1.2,X1-1.2+1e-6,step); zs=np.arange(Z0+1.2,Z1-1.2+1e-6,step); GX,GZ=np.meshgrid(xs,zs)
free=np.ones(GX.shape,bool)
for c in G: free&=dist_pts(c,GX,GZ)>=1.2
from scipy import ndimage
lab,n=ndimage.label(free); sizes=ndimage.sum(free,lab,range(1,n+1))
R['walkable']=dict(cells=int(free.sum()),regions=int(n),largest_share=round(float(max(sizes)/free.sum()*100),2),share_of_floor=round(float(free.mean()*100),1))
fb=free.copy(); hx,hz=TO['tray']; tw=TO['trayw']/2
interact=[dict(cx=PLATE['cx'],cz=PLATE['cz'],sx=2*PLATE['r'],sz=2*PLATE['r'],yaw=0,shape='cyl',name='plate'),
          dict(cx=hx,cz=hz,sx=2*tw,sz=2*tw,yaw=0,shape='box',name='tray'),dict(cx=TO['target'][0],cz=TO['target'][1],sx=6,sz=6,yaw=0,shape='cyl',name='landing')]
for c in interact: fb&=dist_pts(c,GX,GZ)>=1.2
lab2,n2=ndimage.label(fb); s2=ndimage.sum(fb,lab2,range(1,n2+1)); R['walkable_bots']=dict(regions=int(n2),largest_share=round(float(max(s2)/fb.sum()*100),2))
def dij(mask,sx,sz):
    H,W=mask.shape; D=np.full(mask.shape,np.inf); i=int(round((sz-zs[0])/step)); j=int(round((sx-xs[0])/step))
    D[i,j]=0; q=[(0.0,i,j)]; nb=[(a,b,math.hypot(a,b)*step) for a in(-2,-1,0,1,2) for b in(-2,-1,0,1,2) if math.gcd(a,b)==1]
    while q:
        dd,i,j=heapq.heappop(q)
        if dd>D[i,j]: continue
        for a,b,w in nb:
            y,x=i+a,j+b
            if 0<=y<H and 0<=x<W and mask[y,x] and mask[i+(a>0)-(a<0) if abs(a)>1 or abs(b)>1 else y, j+(b>0)-(b<0) if abs(a)>1 or abs(b)>1 else x] and dd+w<D[y,x]:
                D[y,x]=dd+w; heapq.heappush(q,(dd+w,y,x))
    return D
walk={}; walkb={}
for n_,x,z,p in STORMS:
    D=dij(free,x,z); Db=dij(fb,x,z)
    at=lambda M,s:round(float(M[int(round((s[2]-zs[0])/step)),int(round((s[1]-xs[0])/step))]),1)
    walk[n_]=[at(D,s) for s in SPAWNS]; walkb[n_]=[at(Db,s) for s in SPAWNS]
R['walk']=walk; R['walk_bots']=walkb
# 5 storm centres
st=[]
for n_,x,z,p in STORMS:
    a=np.linspace(0,2*math.pi,72,endpoint=False); ok=tot=0
    for r in np.arange(.5,10,1):
        px,pz=x+r*np.cos(a),z+r*np.sin(a); m=(px>X0)&(px<X1)&(pz>Z0)&(pz<Z1)
        for c in G: m&=dist_pts(c,px,pz)>0
        ok+=m.sum()*r; tot+=72*r
    views={}
    for lab_,f in (('N',0),('E',90),('S',180),('W',270)):
        idx,b=raster(x,z,f); sh={c['name']:float((idx==k).mean()*100) for k,c in enumerate(COVER)}
        views[lab_]=dict(full=round(sum(sh[c['name']] for c in F)),top=[(k,round(v)) for k,v in sorted(sh.items(),key=lambda t:-t[1])[:3] if v>=1.5],floor=round(float((idx==-1).mean()*100)))
    dn=min((round(float(dist_pts(c,x,z)),1),c['name']) for c in F)
    corners=[(X0,Z0),(X0,Z1),(X1,Z0),(X1,Z1),(ALCOVE['x0'],ALCOVE['z0']),(ALCOVE['x0'],ALCOVE['z1'])]
    st.append(dict(name=n_,pos=(x,z),primary=p,nearest_full=dn,farthest_corner=round(max(math.hypot(x-a_,z-b_) for a_,b_ in corners),1),end_walkable=round(100*ok/tot),
      nearest_pad=round(min(math.hypot(x-s[1],z-s[2]) for s in SPAWNS),1),to_tray=round(float(dist_pts(interact[1],x,z)),1),to_alcove=round(x-ALCOVE['x1'],1),to_plate=round(math.hypot(x-PLATE['cx'],z-PLATE['cz'])-PLATE['r'],1),views=views))
R['storms']=st
# 6 frames
fr=[]; MWN={c['name'] for c in COVER if c['group']=='Microwave'}
for i,x,z,f in SPAWNS:
    idx,b=raster(x,z,f,W=640,H=360); n=idx.size; sh={}; near=al=0; nd=1e9; nn=''
    for k,c in enumerate(COVER):
        m=idx==k
        if not m.any(): continue
        sh[c['name']]=float(m.sum()/n*100)
        if c['kind']=='Full':
            if b[m].min()<nd: nd,nn=float(b[m].min()),c['name']
            near+=float((m&(b<=30)).sum()/n*100); al+=float(m.sum()/n*100)
    ang=(math.degrees(math.atan2(PLATE['cx']-x,-(PLATE['cz']-z)))-f+180)%360-180
    # plate seen from the pad
    pa=np.linspace(0,2*math.pi,60,endpoint=False); vis_pl=np.mean([not any(seg_hit(c,x,z,PLATE['cx']+r_*math.cos(t),PLATE['cz']+r_*math.sin(t)) for c in F) for t in pa for r_ in (4,8,12)])
    fr.append(dict(pad=i,pos=(x,z),facing=f,nearest_full=(round(nd,1),nn),within30=round(near,1),all_full=round(al,1),microwave=round(sum(v for k_,v in sh.items() if k_ in MWN),1),hero_off_centre=round(ang),plate_visible=round(float(vis_pl*100)),floor=round(float((idx==-1).mean()*100)),beyond=round(float((idx==-2).mean()*100)),top=[(k_,round(v,1)) for k_,v in sorted(sh.items(),key=lambda t:-t[1])[:5]]))
R['frames']=fr
R['pad_clear']=[dict(pad=s[0],edge=round(min(s[1]-X0,X1-s[1],s[2]-Z0,Z1-s[2]),1),nearest=min((round(float(dist_pts(c,s[1],s[2]))-3,1),c['name']) for c in G)) for s in SPAWNS]
# 7 tops
per=[]
for a in L:
    for c in F:
        g=poly_dist(poly(a,48),poly(c,48))
        if a['sy']+BASE_JUMP>=c['sy'] and g<=6: per.append((a['name'],c['name'],round(g,1),round(a['sy']+BASE_JUMP-c['sy'],1)))
stand=max(c['sy'] for c in F if c['sy']<=MAX_JUMP_RISE)
tall=min(c['sy'] for c in F if c['sy']>MAX_JUMP_RISE+1)
R['tops']=dict(plain_jump=per,highest_standable=stand,card_reach=stand+MAX_JUMP_RISE,lowest_tall=tall,need_boundary=stand+MAX_JUMP_RISE+2,barrier=BARRIER_TOP)
# 8 toaster flight
D=math.hypot(TO['target'][0]-hx,TO['target'][1]-hz); vy=math.sqrt(2*GRAVITY*TO['rise']); T=2*vy/GRAVITY
cl=[]
for t in np.linspace(0,1,81):
    x=hx+(TO['target'][0]-hx)*t; z=hz+(TO['target'][1]-hz)*t; y=vy*T*t-.5*GRAVITY*(T*t)**2
    for c in COVER:
        if y<c['y0']+c['sy'] and y+5>c['y0']: cl.append((round(float(dist_pts(c,x,z)),1),c['name']))
R['toaster']=dict(range=round(D,1),rise=TO['rise'],vy=round(vy,1),time=round(T,2),vh=round(D/T,1),flight_clearance=min(cl),landing_clear=min((round(float(dist_pts(c,*TO['target'])),1),c['name']) for c in G),
    target_to_pads=round(min(math.hypot(TO['target'][0]-s[1],TO['target'][1]-s[2]) for s in SPAWNS),1),tray_to_pads=round(min(math.hypot(hx-s[1],hz-s[2]) for s in SPAWNS),1),tray_clear=min((round(float(min(dist_pts(c,hx+a,hz+b) for a in(-tw,0,tw) for b in(-tw,0,tw))),1),c['name']) for c in G if c['name']!='Toaster'))
R['plate']=dict(rim_speed=round(2*math.pi*PLATE['r']*PLATE['rpm']/60,1),deg_s=PLATE['rpm']*6,pads=round(min(math.hypot(PLATE['cx']-s[1],PLATE['cz']-s[2])-PLATE['r'] for s in SPAWNS),1),share_cavity=round(math.pi*PLATE['r']**2/(31*34)*100))
R['fridge']=dict(pads=round(min(math.hypot(ALCOVE['x1']-s[1],FR['z']-s[2]) for s in SPAWNS),1),floor=(ALCOVE['z1']-ALCOVE['z0'])*(ALCOVE['x1']-ALCOVE['x0']),walk_out=round(9/WALK,2))
# 9 bots: nodes on a 2-stud lattice, greedy cover, links with a clear 1.2 corridor off every piece
items=G+interact
cx,cz=[a.ravel() for a in np.meshgrid(np.arange(X0+3,X1-2.4,2),np.arange(Z0+2.5,Z1-2.4,1))]; ok=np.ones(len(cx),bool)
for c in items: ok&=dist_pts(c,cx,cz)>=1.7
cx,cz=cx[ok],cz[ok]
STRIP=[(PLATE['cx']+o,PLATE['cz']+z) for o in(-14.0,14.0) for z in(-13.0,0.0,13.0)]   # the two strips beside the plate, inside the microwave
for x_,z_ in STRIP: cx,cz=np.append(cx,x_),np.append(cz,z_)
M=len(cx); clr=np.min([dist_pts(c,cx,cz) for c in items],0)
def clearseg(i,js,grow=1.2):
    r=np.ones(len(js),bool)
    for c in items: r&=~seg_hit(c,np.full(len(js),cx[i]),np.full(len(js),cz[i]),cx[js],cz[js],grow)
    return r
DD=np.hypot(cx[:,None]-cx,cz[:,None]-cz); A=np.zeros((M,M),bool)
for i in range(M): A[i]=clearseg(i,np.arange(M))
A&=A.T; near=A&(DD<=16)
SLOT=[(0.5*(m[1][0]+m[2][0]),m[1][1]+m[3][1]*4.0) for m in MOUTHS]   # one node in front of each mouth
extra=SLOT+[(s[1],s[2]) for s in SPAWNS]+[(s[1],s[2]) for s in STORMS]
def nearest(x,z): return int(np.argmin(np.hypot(cx-x,cz-z)))
must=[nearest(x,z) for x,z in extra]+list(range(M-6,M))
def connect(sel,cov):
    while not cov.all() or any(m not in sel for m in must):
        reach=(A[:,sel]&(DD[:,sel]<=26)).any(1); reach[sel]=False
        gain=near[:,~cov].sum(1)+0.35*np.minimum(clr,6)+np.array([40.0*(k in must) for k in range(M)]); gain=np.where(reach,gain,-1)
        b=int(np.argmax(gain)); 
        if gain[b]<0: break
        sel.append(b); cov|=near[b]; cov[b]=True
    return sel
sel=[must[0]]; cov=near[must[0]].copy(); cov[must[0]]=True; sel=connect(sel,cov)
# relay nodes at bends of the free path when a route is long
def graph(sel):
    S=np.array(sel); LK=A[np.ix_(S,S)]&(DD[np.ix_(S,S)]<=28); np.fill_diagonal(LK,False); return S,LK
from scipy.sparse.csgraph import dijkstra
def routes(S,LK):
    DS=DD[np.ix_(S,S)]; sp=dijkstra(np.where(LK,DS,0)); out=[]
    for si,s in enumerate(SPAWNS):
        for t in STORMS:
            a=int(np.argmin(np.hypot(cx[S]-s[1],cz[S]-s[2]))); b=int(np.argmin(np.hypot(cx[S]-t[1],cz[S]-t[2])))
            g=sp[a,b]+math.hypot(cx[S[a]]-s[1],cz[S[a]]-s[2])+math.hypot(cx[S[b]]-t[1],cz[S[b]]-t[2]); out.append((round(g/walkb[t[0]][si],2),si,t[0],S[a]))
    return out
# relays: the shortest way over every clear lattice link, with a cost per hop so few nodes are used; nodes already kept are cheaper
FULL=np.where(A&(DD<=26)&(DD>0),DD,0)
for _ in range(40):
    S,LK=graph(sel); long_=[r for r in sorted(routes(S,LK),reverse=True) if r[0]>1.15]; n0=len(sel)
    for w in long_:
        t=[t for t in STORMS if t[0]==w[2]][0]; kept=np.zeros(M,bool); kept[sel]=True
        cost=np.where(FULL>0,FULL+np.where(kept,0.5,3.0)[None,:],0); end=int(S[np.argmin(np.hypot(cx[S]-t[1],cz[S]-t[2]))])
        _d,pre=dijkstra(cost,indices=int(w[3]),return_predecessors=True); k=end
        while k!=w[3] and k>=0:
            if k not in sel: sel.append(k)
            k=int(pre[k])
        if len(sel)>n0: break
    if len(sel)==n0: break
# thin out: drop a node if the rest still cover the floor, stay joined, keep two links each and no route gets long
from scipy.sparse.csgraph import connected_components as _cc
def fine(sel):
    S,LK=graph(sel); c=near[:,S].any(1); c[S]=True
    return c.all() and LK.sum(1).min()>=2 and _cc(LK)[0]==1 and max(routes(S,LK))[0]<=1.17
if fine(sel):
    while True:
        S=np.array(sel); D_=DD[np.ix_(S,S)]+np.eye(len(S))*1e6
        for q in np.argsort(D_.min(1),kind='stable'):
            if S[q] in must: continue
            t=[x for x in sel if x!=S[q]]
            if fine(t): sel=t; break
        else: break
# a node that sees only one other node gets a helper that sees it and two more
for _ in range(6):
    S,LK=graph(sel); weak=[i for i in range(len(S)) if LK[i].sum()<2]
    if not weak: break
    i=S[weak[0]]; oth=np.array([x for x in S if x!=i]); g_=np.where(A[i]&(DD[i]<=24)&(DD[i]>=7),(A[:,oth]&(DD[:,oth]<=26)).sum(1),-1); g_[S]=-1; sel.append(int(np.argmax(g_)))
S,LK=graph(sel); DS=DD[np.ix_(S,S)]
# drop links that a two-step path nearly matches, then close every dead end: a node needs two links, as on Backyard
for i,j in sorted(itertools.combinations(range(len(S)),2),key=lambda t:-DS[t]):
    if LK[i,j] and any(LK[i,k_] and LK[k_,j] and DS[i,k_]+DS[k_,j]<=1.03*DS[i,j] for k_ in range(len(S)) if k_ not in(i,j)): LK[i,j]=LK[j,i]=False
VS=A[np.ix_(S,S)]&(DS<=28); np.fill_diagonal(VS,False)
for i in range(len(S)):
    while LK[i].sum()<2:
        c_=[j for j in np.where(VS[i])[0] if not LK[i,j]]
        if not c_: break
        j=min(c_,key=lambda j:DS[i,j]+20*any(LK[i,k_] and LK[k_,j] and DS[i,k_]+DS[k_,j]<=1.02*DS[i,j] for k_ in range(len(S)))); LK[i,j]=LK[j,i]=True
from scipy.sparse.csgraph import dijkstra, connected_components
W=np.where(LK,DS,0); nc,_=connected_components(W); sp=dijkstra(W)
rat=[]
for si,s in enumerate(SPAWNS):
    for sj,t in enumerate(STORMS):
        a=int(np.argmin(np.hypot(cx[S]-s[1],cz[S]-s[2]))); b=int(np.argmin(np.hypot(cx[S]-t[1],cz[S]-t[2])))
        g=sp[a,b]+math.hypot(cx[S[a]]-s[1],cz[S[a]]-s[2])+math.hypot(cx[S[b]]-t[1],cz[S[b]]-t[2]); rat.append((round(g/walkb[t[0]][si],2),s[0],t[0]))
lk=[(i,j) for i,j in itertools.combinations(range(len(S)),2) if LK[i,j]]
mind={c['name']:round(min(float(min(dist_pts(c,cx[S[i]]+(cx[S[j]]-cx[S[i]])*t,cz[S[i]]+(cz[S[j]]-cz[S[i]])*t) for t in np.linspace(0,1,30))) for i,j in lk),1) for c in interact}
deg=LK.sum(1); slot=[(i,j) for i,j in lk if any((cz[S[i]]-m[1][1])*(cz[S[j]]-m[1][1])<0 and m[1][0]<cx[S[i]]+(cx[S[j]]-cx[S[i]])*(m[1][1]-cz[S[i]])/(cz[S[j]]-cz[S[i]])<m[2][0] for m in MOUTHS)]
zb=FR['blast']; cold=sum(any(zb[0]<cx[S[i]]+(cx[S[j]]-cx[S[i]])*t<zb[1] and zb[2]<cz[S[i]]+(cz[S[j]]-cz[S[i]])*t<zb[3] for t in np.linspace(0,1,40)) for i,j in lk)
R['bots']=dict(dead_ends=int((deg<2).sum()),min_links=int(deg.min()),mouth_links=len(slot),cold_links=cold,nodes=len(S),links=len(lk),components=int(nc),longest=round(float(max(DS[i,j] for i,j in lk)),1),worst_route=max(rat),clear_of=mind,routes=sorted(rat,reverse=True)[:4])
R['bot_nodes']=[(float(cx[i]),float(cz[i])) for i in S]; R['bot_links']=lk
json.dump(dict(layout_sha=R['layout_sha'],nodes=R['bot_nodes'],links=[(int(i),int(j)) for i,j in lk]),open('bots.json','w'),separators=(',',':'))
# 10 light: share of the lit floor in each first frame that is in shadow
sd=sun_dir(); el=math.degrees(math.asin(sd[1])); R['sun']=dict(dir=[round(v,2) for v in sd],elevation=round(el,1),azimuth=round(math.degrees(math.atan2(sd[0],-sd[2]))%360),shadow_per_stud=round(1/math.tan(math.radians(el)),2))
def shaded(px,pz,y=0.05):
    m=np.zeros(px.shape,bool); 
    for c in COVER:
        ox,oz=loc(c,px,pz); a=math.radians(c['yaw']); lx=sd[0]*math.cos(a)+sd[2]*math.sin(a); lz=-sd[0]*math.sin(a)+sd[2]*math.cos(a)
        lo=np.full(px.shape,max((c['y0']-y)/sd[1],0.0)); hi=np.full(px.shape,(c['y0']+c['sy']-y)/sd[1])
        if c['shape']=='cyl':
            r=c['sx']/2; A_=lx*lx+lz*lz; B=2*(ox*lx+oz*lz); C=ox**2+oz**2-r*r; q=B*B-4*A_*C; sq=np.sqrt(np.maximum(q,0)); lo=np.where(q>0,np.maximum(lo,(-B-sq)/(2*A_)),1e9); hi=np.minimum(hi,(-B+sq)/(2*A_))
        else:
            for o_,d_,h in ((ox,lx,c['sx']/2),(oz,lz,c['sz']/2)):
                ta,tb=(-h-o_)/d_,(h-o_)/d_; lo=np.maximum(lo,np.minimum(ta,tb)); hi=np.minimum(hi,np.maximum(ta,tb))
        m|=hi>lo
    return m
R['shadow_floor_all']=round(float(shaded(gx,gz).mean()*100),1); sf=[]
for i,x,z,f in SPAWNS:
    idx,b=raster(x,z,f); H_,W_=idx.shape; fy=math.tan(math.radians(35)); fx=fy*ASPECT; U,V=np.meshgrid(((np.arange(W_)+.5)/W_*2-1)*fx,(1-(np.arange(H_)+.5)/H_*2)*fy); fr_=math.radians(f)
    m=idx==-1; px=x+(math.sin(fr_)+U*math.cos(fr_))*b; pz=z+(-math.cos(fr_)+U*math.sin(fr_))*b; sh_=shaded(px[m],pz[m]); sf.append((i,round(float(sh_.mean()*100))))
R['shadow_in_frames']=sf
json.dump(R,open('out/results.json','w'),indent=1,default=lambda o:o.item() if hasattr(o,'item') else str(o))
for k_,v in R.items():
    if k_ in('bot_nodes','bot_links'): continue
    if isinstance(v,list): print(k_); [print('   ',q) for q in v]
    else: print(k_,v)
