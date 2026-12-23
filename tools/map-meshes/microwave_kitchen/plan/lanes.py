"""Longest open eye-level lines, exact: a longest free line touches two cover corners, so test every line through two corners,
clipped 1.5 studs from the walls (a player's half width). Finds the thin slits a grid walks past."""
import math, itertools, numpy as np
from geo import *
def span(c,A,D,L):
    """entry and exit of footprint c along A + D t, t in 0..L"""
    ox,oz=loc(c,A[:,0],A[:,1]); a=math.radians(c['yaw']) if c['shape']!='cyl' else 0.; 
    if c['shape']=='cyl': ox,oz=A[:,0]-c['cx'],A[:,1]-c['cz']
    dx=D[:,0]*math.cos(a)+D[:,1]*math.sin(a); dz=-D[:,0]*math.sin(a)+D[:,1]*math.cos(a)
    if c['shape']=='cyl':
        b=ox*dx+oz*dz; q=b*b-(ox*ox+oz*oz-(c['sx']/2)**2); s=np.sqrt(np.maximum(q,0)); lo,hi=-b-s,-b+s; ok=q>0
    else:
        with np.errstate(divide='ignore',invalid='ignore'):
            lo=np.full(len(A),-1e9); hi=np.full(len(A),1e9)
            for o,d,h in((ox,dx,c['sx']/2),(oz,dz,c['sz']/2)):
                d=np.where(np.abs(d)<1e-9,1e-9,d); t1,t2=(-h-o)/d,(h-o)/d; lo=np.maximum(lo,np.minimum(t1,t2)); hi=np.minimum(hi,np.maximum(t1,t2))
        ok=hi>lo
    lo=np.maximum(lo,0); hi=np.minimum(hi,L); ok&=hi>lo+1e-6
    return np.where(ok,lo,1e9),np.where(ok,hi,1e9)
def exact(F,inset=1.5,top=12,floor=100.,eps=.02,apart=16):
    # every cover corner is a point (radius eps), every round piece its circle: the four lines that touch both of a pair
    V=[]
    for c in F: V+=[(c['cx'],c['cz'],c['sx']/2+eps)] if c['shape']=='cyl' else [(x,z,eps) for x,z in poly(c)]
    V=np.array(V); I,J=np.triu_indices(len(V),1); d=V[J,:2]-V[I,:2]; n=np.hypot(*d.T); k=n>1e-6; I,J,d,n=I[k],J[k],d[k]/n[k][:,None],n[k]; A=[];D=[]
    for s1 in(-1,1):
        for s2 in(-1,1):
            r1,r2=s1*V[I,2],s2*V[J,2]; q=(r1-r2)/n; m=np.abs(q)<1; q=q[m]; w=np.sqrt(1-q*q); e=d[m]; nn=np.stack([q*e[:,0]-w*e[:,1],q*e[:,1]+w*e[:,0]],1); A.append(V[I[m],:2]+r1[m][:,None]*nn); D.append(np.stack([nn[:,1],-nn[:,0]],1))
    A=np.concatenate(A); D=np.concatenate(D)
    x0,x1,z0,z1=X0+inset,X1-inset,Z0+inset,Z1-inset
    with np.errstate(divide='ignore',invalid='ignore'):
        tx=np.sort(np.stack([(x0-A[:,0])/D[:,0],(x1-A[:,0])/D[:,0]]),0); tz=np.sort(np.stack([(z0-A[:,1])/D[:,1],(z1-A[:,1])/D[:,1]]),0)
    lo=np.maximum(tx[0],tz[0]); hi=np.minimum(tx[1],tz[1]); k=hi-lo>floor; A,D,lo,hi=A[k],D[k],lo[k],hi[k]; S=A+D*lo[:,None]; L=hi-lo
    if not len(S): return []
    iv=[span(c,S,D,L) for c in F]; en=np.stack([i[0] for i in iv],1); ex=np.stack([i[1] for i in iv],1); o=np.argsort(en,1); en=np.take_along_axis(en,o,1); ex=np.take_along_axis(ex,o,1)
    cur=np.zeros(len(S)); best=np.zeros(len(S)); at=np.zeros(len(S))
    for q in range(en.shape[1]+1):
        e=np.minimum(en[:,q],L) if q<en.shape[1] else L; g=e-cur; m=g>best; best=np.where(m,g,best); at=np.where(m,cur,at)
        if q<en.shape[1]: cur=np.where(en[:,q]<1e8,np.maximum(cur,ex[:,q]),cur)
    out=[]
    for k in np.argsort(-best):
        if best[k]<=floor or len(out)>=top: break
        p=S[k]+D[k]*at[k]; q=S[k]+D[k]*(at[k]+best[k])
        if all(min(math.dist(p,r)+math.dist(q,s),math.dist(q,r)+math.dist(p,s))>apart for _,r,s in out): out.append((float(best[k]),tuple(map(float,p)),tuple(map(float,q))))
    return out
if __name__=='__main__':
    for l,p,q in exact(full()): print(round(l,1),np.round(p,1),np.round(q,1))
