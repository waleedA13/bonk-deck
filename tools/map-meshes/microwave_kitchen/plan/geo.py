import math, numpy as np, importlib, layout
from layout import *
def full(): return [c for c in COVER if c['kind']=='Full']
def grounded(): return [c for c in COVER if c['kind'] in ('Full','Low')]
def poly(c,n=24,grow=0.0):
    if c['shape']=='cyl':
        r=c['sx']/2+grow
        return np.array([(c['cx']+r*math.cos(2*math.pi*i/n), c['cz']+r*math.sin(2*math.pi*i/n)) for i in range(n)])
    a=math.radians(c['yaw']); hx,hz=c['sx']/2+grow,c['sz']/2+grow
    pts=[(-hx,-hz),(hx,-hz),(hx,hz),(-hx,hz)]
    return np.array([(c['cx']+x*math.cos(a)-z*math.sin(a), c['cz']+x*math.sin(a)+z*math.cos(a)) for x,z in pts])
def loc(c,px,pz):
    a=math.radians(c['yaw']); dx,dz=px-c['cx'],pz-c['cz']
    return dx*math.cos(a)+dz*math.sin(a), -dx*math.sin(a)+dz*math.cos(a)
def dist_pts(c,px,pz):
    lx,lz=loc(c,px,pz)
    if c['shape']=='cyl': return np.maximum(np.hypot(lx,lz)-c['sx']/2,0)
    return np.hypot(np.maximum(np.abs(lx)-c['sx']/2,0),np.maximum(np.abs(lz)-c['sz']/2,0))
def seg_hit(c,ax,az,bx,bz,grow=0.0):
    """does segment a-b cross footprint c (arrays ok)"""
    ax,az=loc(c,ax,az); bx,bz=loc(c,bx,bz); dx,dz=bx-ax,bz-az
    if c['shape']=='cyl':
        r=c['sx']/2+grow; L=dx*dx+dz*dz+1e-12; t=np.clip(-(ax*dx+az*dz)/L,0,1)
        return (ax+t*dx)**2+(az+t*dz)**2 < r*r
    hx,hz=c['sx']/2+grow,c['sz']/2+grow
    with np.errstate(divide='ignore',invalid='ignore'):
        ix=1/np.where(np.abs(dx)<1e-9,1e-9,dx); iz=1/np.where(np.abs(dz)<1e-9,1e-9,dz)
        t1,t2=(-hx-ax)*ix,(hx-ax)*ix; t3,t4=(-hz-az)*iz,(hz-az)*iz
        lo=np.maximum(np.minimum(t1,t2),np.minimum(t3,t4)); hi=np.minimum(np.maximum(t1,t2),np.maximum(t3,t4))
    return (hi>=lo)&(hi>0)&(lo<1)
def blocked(ax,az,bx,bz,items=None,grow=0.0):
    out=None
    for c in (full() if items is None else items):
        h=seg_hit(c,ax,az,bx,bz,grow); out=h if out is None else out|h
    return out
def seg_seg(p,q,r,s):
    def pt(a,b,c):
        d=b-a; t=np.clip(np.dot(c-a,d)/max(np.dot(d,d),1e-12),0,1); return np.linalg.norm(a+t*d-c)
    def ccw(a,b,c): return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
    if ccw(p,q,r)*ccw(p,q,s)<0 and ccw(r,s,p)*ccw(r,s,q)<0: return 0.0
    return min(pt(p,q,r),pt(p,q,s),pt(r,s,p),pt(r,s,q))
def poly_dist(a,b):
    for x,y in ((a,b),(b,a)):
        m=x.mean(0); s=[np.cross(y[(i+1)%len(y)]-y[i],m-y[i]) for i in range(len(y))]
        if all(v>0 for v in s) or all(v<0 for v in s): return 0.0
    return min(seg_seg(a[i],a[(i+1)%len(a)],b[j],b[(j+1)%len(b)]) for i in range(len(a)) for j in range(len(b)))
def grid(step=2.0,inset=1.5,clear=1.2,items=None):
    xs=np.arange(X0+inset,X1-inset+1e-6,step); zs=np.arange(Z0+inset,Z1-inset+1e-6,step)
    gx,gz=[a.ravel() for a in np.meshgrid(xs,zs)]
    ok=np.ones(len(gx),bool)
    for c in (grounded() if items is None else items): ok&=dist_pts(c,gx,gz)>=clear
    return gx[ok],gz[ok]
def raster(x,z,face,eye=EYE,W=320,H=180):
    """first person raster: returns index image into COVER (or -1 floor, -2 beyond the counter) and distance"""
    fy=math.tan(math.radians(FOV_V/2)); fx=fy*W/H
    u=(np.arange(W)+.5)/W*2-1; v=1-(np.arange(H)+.5)/H*2
    U,V=np.meshgrid(u*fx,v*fy); f=math.radians(face)
    fwd=np.array([math.sin(f),0,-math.cos(f)]); right=np.array([math.cos(f),0,math.sin(f)])
    dx=fwd[0]+U*right[0]; dz=fwd[2]+U*right[2]; dy=V
    best=np.full((H,W),1e9); idx=np.full((H,W),-2)
    with np.errstate(divide='ignore',invalid='ignore'):
        t=np.where(dy<0,-eye/dy,1e9)
    fxp,fzp=x+dx*t,z+dz*t; onf=(t<1e8)&(fxp>X0)&(fxp<X1)&(fzp>Z0)&(fzp<Z1)
    best=np.where(onf,t,best); idx=np.where(onf,-1,idx)
    for i,c in enumerate(COVER):
        ox,oz=loc(c,x,z); a=math.radians(c['yaw']); ldx=dx*math.cos(a)+dz*math.sin(a); ldz=-dx*math.sin(a)+dz*math.cos(a)
        y0,y1=c['y0'],c['y0']+c['sy']
        with np.errstate(divide='ignore',invalid='ignore'):
            ty1,ty2=(y0-eye)/dy,(y1-eye)/dy; lo=np.minimum(ty1,ty2); hi=np.maximum(ty1,ty2)
            if c['shape']=='cyl':
                r=c['sx']/2; A=ldx**2+ldz**2; B=2*(ox*ldx+oz*ldz); C=ox*ox+oz*oz-r*r; D=B*B-4*A*C
                sq=np.sqrt(np.maximum(D,0)); l2=np.where(D>0,(-B-sq)/(2*A),1e9); h2=np.where(D>0,(-B+sq)/(2*A),-1e9)
                lo=np.maximum(lo,l2); hi=np.minimum(hi,h2)
            else:
                for o,d,h in ((ox,ldx,c['sx']/2),(oz,ldz,c['sz']/2)):
                    ta,tb=(-h-o)/d,(h-o)/d; lo=np.maximum(lo,np.minimum(ta,tb)); hi=np.minimum(hi,np.maximum(ta,tb))
        hit=(hi>=lo)&(lo>0.01)&(lo<best); best=np.where(hit,lo,best); idx=np.where(hit,i,idx)
    return idx,best
def hit3(c,p,qx,qy,qz):
    ox,oz=loc(c,p[0],p[2]); a=math.radians(c['yaw']); dx,dy,dz=qx-p[0],qy-p[1],qz-p[2]
    lx=dx*math.cos(a)+dz*math.sin(a); lz=-dx*math.sin(a)+dz*math.cos(a)
    with np.errstate(divide='ignore',invalid='ignore'):
        t1,t2=(c['y0']-p[1])/dy,(c['y0']+c['sy']-p[1])/dy; lo,hi=np.minimum(t1,t2),np.maximum(t1,t2)
        if c['shape']=='cyl':
            r=c['sx']/2; A=lx**2+lz**2; B=2*(ox*lx+oz*lz); C=ox*ox+oz*oz-r*r; D=B*B-4*A*C; s=np.sqrt(np.maximum(D,0)); lo=np.maximum(lo,np.where(D>0,(-B-s)/(2*A),9)); hi=np.minimum(hi,np.where(D>0,(-B+s)/(2*A),-9))
        else:
            for o,d,h in((ox,lx,c['sx']/2),(oz,lz,c['sz']/2)): ta,tb=(-h-o)/d,(h-o)/d; lo=np.maximum(lo,np.minimum(ta,tb)); hi=np.minimum(hi,np.maximum(ta,tb))
    return (hi>=lo)&(hi>0.001)&(lo<0.999)
