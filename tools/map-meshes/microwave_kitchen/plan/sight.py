"""Shared sight functions: open lines, running players, Backyard's layout, hidden share of a circle."""
import os, re, heapq, itertools, numpy as np
from geo import *
def seen(items,A,B):
    """A (n,2), B (m,2): n x m matrix, True where the eye-level line is open"""
    o=np.ones((len(A),len(B)),bool); a=np.repeat(A,len(B),0); b=np.tile(B,(len(A),1)); o=o.ravel()
    for c in items:
        k=np.where(o)[0]
        if not len(k): break
        o[k[seg_hit(c,a[k,0],a[k,1],b[k,0],b[k,1])]]=False
    return o.reshape(len(A),len(B))
# --- 1 spawn pairs when both run ---------------------------------------------------------------------------------------
def field(solid,x,z,st=1.0):
    xs=np.arange(X0+1.2,X1-1.19,st); zs=np.arange(Z0+1.2,Z1-1.19,st); X,Z=np.meshgrid(xs,zs); f=np.ones(X.shape,bool)
    for c in solid: f&=dist_pts(c,X,Z)>=1.2
    D=np.full(X.shape,np.inf); i=np.abs(zs-z).argmin(); j=np.abs(xs-x).argmin(); D[i,j]=0; q=[(0.0,i,j)]
    while q:
        d,i,j=heapq.heappop(q)
        if d>D[i,j] or d>64: continue
        for a in(-1,0,1):
            for b in(-1,0,1):
                y,w=i+a,j+b
                if (a or b) and 0<=y<X.shape[0] and 0<=w<X.shape[1] and f[y,w] and d+st*math.hypot(a,b)<D[y,w]: D[y,w]=d+st*math.hypot(a,b); heapq.heappush(q,(D[y,w],y,w))
    m=np.isfinite(D); return np.stack([X[m],Z[m]],1),D[m]
def mutual(solid,pads):
    fl=[c for c in solid if c['kind']=='Full']; W={p[0]:field(solid,p[1],p[2]) for p in pads}; first=[]; at={.75:99.,1.:99.,1.5:99.}; who={}
    for p,q in itertools.combinations(pads,2):
        (Pa,Da),(Pb,Db)=W[p[0]],W[q[0]]; done=False
        for t in np.arange(0,4,.125):
            r=16*t; A=Pa[(Da<=r)&(Da>=r-2.5)]; B=Pb[(Db<=r)&(Db>=r-2.5)]; s=seen(fl,A,B)
            if s.any(): first.append((round(float(t),2),round(math.hypot(p[1]-q[1],p[2]-q[2]),1),f'{p[0]}-{q[0]}')); break
        for t in at:
            r=16*t; A=Pa[Da<=r]; B=Pb[Db<=r]; d=np.hypot(A[:,None,0]-B[None,:,0],A[:,None,1]-B[None,:,1])
            if d.min()>=at[t]: continue
            s=seen(fl,A,B); 
            if s.any() and d[s].min()<at[t]: at[t]=float(d[s].min()); who[t]=f'{p[0]}-{q[0]}'
    ds=sorted((round(math.hypot(p[1]-q[1],p[2]-q[2]),1),f'{p[0]}-{q[0]}') for p,q in itertools.combinations(pads,2))
    return dict(closest=ds[:4],first=sorted(first)[:5],closest_sighting={str(k):(round(v,1),who.get(k)) for k,v in at.items()})
# Backyard's cover table comes from its design note in the team vault, cloned next to this repo (or set RMP_VAULT)
VAULT=os.environ.get('RMP_VAULT') or os.path.join(os.path.dirname(os.path.abspath(__file__)),*['..']*5,'rmp-vault')
txt=open(os.path.join(VAULT,'Design',"Bonk Deck Grandma's Backyard (I-99).md")).read(); BY=[]
for m in re.finditer(r'\| \d+ \| `(\w+)` \| [^|]+ \| \((-?[\d.]+), (-?[\d.]+)\) \| ([\d.]+) x ([\d.]+) x ([\d.]+) \| `(\w+)`',txt):
    n,cx,cz,sx,sy,sz,k=m.groups(); BY.append(dict(name=n,cx=float(cx),cz=float(cz),sx=float(sx),sy=float(sy),sz=float(sz),yaw=0.,shape='box',kind=k,y0=0.))
BP=[(1,-58,-42),(2,-58,42),(3,58,-42),(4,58,42),(5,-3,-46),(6,0,45)]
assert len(BY)==32
def late(solid,x,z):
    fl=[c for c in solid if c['kind']=='Full']; out={}
    I=lambda p:(abs(p[:,0])<64)&(abs(p[:,1])<49)
    for r in(10,15,20,25,30):
        a=np.linspace(0,2*math.pi,36,endpoint=False); at=np.stack([x+.9*r*np.cos(a),z+.9*r*np.sin(a)],1); gx,gz=np.meshgrid(np.arange(x-r,x+r+.1,.5),np.arange(z-r,z+r+.1,.5)); g=np.stack([gx.ravel(),gz.ravel()],1); g=g[np.hypot(g[:,0]-x,g[:,1]-z)<=r]
        for c in solid: g=g[dist_pts(c,g[:,0],g[:,1])>=1]; at=at[dist_pts(c,at[:,0],at[:,1])>=1]
        g=g[I(g)]; at=at[I(at)]; out[str(r)]=round(float((~seen(fl,at,g)).mean()*100))
    return out
BY_CENTRES=(('Main',2,-13),('NE',26,-14),('SW',-24,16))
