"""Ways in: smallest number of studs you must close to cut a place off (minimum cut, 0.5-stud grid, 8 neighbours, same method as the review)."""
import numpy as np, math
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import maximum_flow, breadth_first_order, connected_components
from scipy import ndimage
from geo import *
H=.5
xs=np.arange(X0+H/2,X1,H); zs=np.arange(Z0+H/2,Z1,H); GX,GZ=np.meshgrid(xs,zs,indexing='ij'); gx,gz=GX.ravel(),GZ.ravel(); N=len(gx); ID=np.arange(N).reshape(GX.shape)
_NB=[(ID[:-1],ID[1:]),(ID[:,:-1],ID[:,1:]),(ID[:-1,:-1],ID[1:,1:]),(ID[:-1,1:],ID[1:,:-1])]
def free(solid,body=0.0):
    ok=np.ones(N,bool)
    for c in solid: ok&=dist_pts(c,gx,gz)>body
    return ok
def mincut(f,src,snk):
    """f free cells, src/snk masks. Returns studs and the cut cells."""
    I=np.where(f)[0]; r=[I];c=[I+N];w=[np.ones(len(I),np.int32)]
    for a,b in _NB:
        a,b=a.ravel(),b.ravel(); k=f[a]&f[b]; a,b=a[k],b[k]; r+=[a+N,b+N]; c+=[b,a]; w+=[np.full(len(a),1000,np.int32)]*2
    s=np.where(f&src)[0]; t=np.where(f&snk)[0]; S,T=2*N,2*N+1
    if not len(s) or not len(t): return 0.,np.zeros((0,2))
    r+=[np.full(len(s),S),t+N]; c+=[s,np.full(len(t),T)]; w+=[np.full(len(s),1000,np.int32),np.full(len(t),1000,np.int32)]
    A=coo_matrix((np.concatenate(w),(np.concatenate(r),np.concatenate(c))),shape=(2*N+2,)*2).tocsr(); m=maximum_flow(A,S,T); R=A-m.flow; R.data[R.data<0]=0; R.eliminate_zeros()
    seen=np.zeros(2*N+2,bool); seen[breadth_first_order(R,S,return_predecessors=False)]=True; k=np.where(seen[:N]&~seen[N:2*N]&f)[0]
    return m.flow_value*H,np.stack([gx[k],gz[k]],1)
def groups(P,gap=1.6):
    """cut cells -> separate openings: (middle, width in studs)"""
    out=[]; left=list(range(len(P)))
    while left:
        st=[left.pop()]; g=[]
        while st:
            i=st.pop(); g.append(i); n=[j for j in left if np.hypot(*(P[i]-P[j]))<=gap]
            for j in n: left.remove(j)
            st+=n
        out.append((P[g].mean(0),len(g)*H))
    return sorted(out,key=lambda q:-q[1])
def side(dx,dz): return ('N','NE','E','SE','S','SW','W','NW')[int(((math.degrees(math.atan2(dx,-dz))+382.5)%360)//45)]
def centre_entry(solid,x,z,r0=8,far=55,pads=()):
    """ways in, the angle between the middles of the two widest-apart openings of 8 studs or more, and the pads that start inside the cut"""
    f=free(solid); d=np.hypot(gx-x,gz-z); v,P=mincut(f,d<=r0,d>=far); g=groups(P)
    be=[(math.degrees(math.atan2(m[0]-x,-(m[1]-z)))%360,w) for m,w in g]; big=[b for b,w in be if w>=8]
    apart=max([abs((a-b+180)%360-180) for a in big for b in big] or [0.])
    k=f.copy()
    for q in P: k[np.argmin(np.hypot(gx-q[0],gz-q[1]))]=False
    lab=ndimage.label(k.reshape(GX.shape),np.ones((3,3)))[0].ravel(); src=np.unique(lab[(d<=r0)&k]); inside=[p[0] for p in pads if lab[np.argmin(np.where(k,np.hypot(gx-p[1],gz-p[2]),1e9))] in src]
    return dict(cut=v,apart=round(apart),inside=inside,openings=[(side(m[0]-x,m[1]-z),round(w,1)) for m,w in g],bearings=[(round(b),round(w,1)) for b,w in be])
def region(solid,width=8.0):
    """close every way narrower than `width`; label what is left"""
    f=free(solid,width/2-.01); 
    for a in (gx-X0,X1-gx,gz-Z0,Z1-gz): f&=a>=width/2-.01
    r=[];c=[]
    for a,b in _NB: a,b=a.ravel(),b.ravel(); k=f[a]&f[b]; r.append(a[k]); c.append(b[k])
    r,c=np.concatenate(r),np.concatenate(c); _,l=connected_components(coo_matrix((np.ones(len(r)),(r,c)),shape=(N,N)),directed=False)
    def at(x,z,reach=9):
        d=np.where(f,np.hypot(gx-x,gz-z),1e9); i=d.argmin(); return int(l[i]) if d[i]<=reach else None
    return at
