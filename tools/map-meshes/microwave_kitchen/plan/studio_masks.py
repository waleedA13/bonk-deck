"""Ways in, out and through on the real Model: reads the walkable grids that check_studio.luau returns with MASKS = true, compares
them with the plan cell by cell, and runs the same minimum cuts on them. Usage: python3 studio_masks.py <text file with the MASK lines>"""
import sys, re, math, numpy as np
import flow; from geo import *; from layout import *
G=grounded(); grid_={}
for m in re.finditer(r'MASK ([\d.]+) ([\d,]+)',open(sys.argv[1]).read()):
    b=[]; v=False
    for n in m[2].split(','): b+=[v]*int(n); v=not v
    assert len(b)==flow.N,(len(b),flow.N); grid_[float(m[1])]=~np.array(b)
from scipy import ndimage
for r,f in sorted(grid_.items()):
    p=flow.free(G,r); print(f'body {2*r}: {f.sum()} free cells in Studio, {p.sum()} on paper, {(f!=p).sum()} of {flow.N} differ')
    for n,x,z,_ in STORMS:
        d=np.hypot(flow.gx-x,flow.gz-z); print(f'  {n[12:]}: ways in {flow.mincut(f,d<=8,d>=55)[0]:.1f} (paper {flow.mincut(p,d<=8,d>=55)[0]:.1f})')
    for n,a,b,o in MOUTHS:
        d=(flow.gz-a[1])*o[1]; e=np.maximum(np.maximum(a[0]-flow.gx,flow.gx-b[0]),0); q=lambda f:flow.mincut(f&(d>0),(d<=.6)&(e==0),np.hypot(d,e)>=14)[0]; print(f'  {n} mouth: ways out {q(f):.1f} (paper {q(p):.1f})')
    w=f&(np.abs(flow.gx)<=63.8)&(np.abs(flow.gz)<=48.8); lab,k=ndimage.label(w.reshape(flow.GX.shape),np.ones((3,3))); print(f'  regions {k}, walkable {100*w.mean():.1f}%')
