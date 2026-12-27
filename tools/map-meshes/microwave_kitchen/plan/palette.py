"""Palette ramps (light, base, shade, deep) and their RGB distance to the reserved colours."""
RESERVED={'Curse':'#8BE33B','HUD yellow':'#FFDC5A','Danger':'#FF5532'}
RAMPS={
 'Walnut (worktop)':          ['#BE8F68','#966848','#774F36','#57392A'],
 'Teal tile (walls)':         ['#9AD0CC','#5FA8A6','#438584','#2D6263'],
 'Enamel (appliances)':       ['#FFFAF0','#F2E8D8','#D8CAB4','#B5A58D'],
 'Raspberry (floor lines)':   ['#F58CD0','#D8438C','#B02E78','#8A1F68'],
 'Steel (rails, trays, tins)':['#E3EAF2','#B8C4D6','#95A3B9','#6F7D95'],
 'Blueberry (plate, tea box)':['#B3BCF0','#7F8BDB','#606CBC','#474F94'],
 'Apricot (cereal box)':      ['#FFD0B0','#F0A78C','#D08C66','#A56C4C'],
 'Bread (loaf, toast, board)':['#EFD0A8','#D4A878','#B0855A','#865F3E'],
 'Popcorn (popcorn, sugar)':  ['#FFFDF6','#FFF4DC','#EBDCB8','#CDBB92'],
 'Cocoa (brownie, chips)':    ['#8A6248','#5E3F2E','#47301F','#332217'],
 'Frost (fridge room)':       ['#F2FBFF','#CFEBF8','#9CCDE4','#6CA3C2'],
 'Dark glass (door, cavity)': ['#6A7494','#4A5272','#343A56','#23273E'],
}
GLOW={'Microwave lamp (Neon, Butter)':'#FFE9A8','Toaster coil (Neon)':'#FF9F80','Fridge light (Neon)':'#CFF2FF','Room windows (Neon, pale)':'#FFF6E4'}
def rgb(h): return tuple(int(h[i:i+2],16) for i in (1,3,5))
def dist(a,b): return sum((x-y)**2 for x,y in zip(rgb(a),rgb(b)))**.5
def lum(h):
    f=lambda v:(v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4); r,g,b=[f(c/255) for c in rgb(h)]; return .2126*r+.7152*g+.0722*b
def cr(a,b):
    x,y=sorted((lum(a),lum(b)),reverse=True); return (x+.05)/(y+.05)
if __name__=='__main__':
    allc=[]
    for n,r in {**RAMPS,**{k:[v] for k,v in GLOW.items()}}.items():
        m=[]
        for h in r:
            d=min((dist(h,v),k) for k,v in RESERVED.items()); m.append(d); allc.append((d[0],n,h,d[1]))
        w=min(m); print(f'{n:30s} {r}  nearest {w[0]:.0f} to {w[1]}', '  <-- FAIL' if w[0]<70 else '')
    print('lowest five',[ (round(a),n,h,k) for a,n,h,k in sorted(allc)[:5]])
    for fl,F in(('walnut','#966848'),('cavity floor','#343A56'),('plate','#606CBC'),('gingham pale','#FFFAF0'),('gingham blue','#B3BCF0')):
        print('on',fl,{n:round(cr(h,F),2) for n,h in(('Curse',RESERVED['Curse']),('HUD',RESERVED['HUD yellow']),('Danger',RESERVED['Danger']),('Enamel','#F2E8D8'),('Bread','#D4A878'),('Raspberry light','#F58CD0'),('Raspberry base','#D8438C'),('Plate','#606CBC'))})
