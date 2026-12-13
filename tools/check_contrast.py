"""Numerical sRGB contrast of semantic theme pairs, both presentation palettes."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parents[1]
def lum(h):
    rgb=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    linear=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in rgb]
    return sum(a*b for a,b in zip(linear,(.2126,.7152,.0722)))
def ratio(a,b):
    a,b=sorted((lum(a),lum(b)));return (b+.05)/(a+.05)
checks=[]
for mode,ink,muted,materials in [('normal','193644','4e6470',['ff8964','6dd1df','c4e780','b7a2ed']),('high','071923','071923',['ffd29b','9eeaf1','dced9d','d7c6ff'])]:
    pairs=[('text on paper',ink,'f6f0e3',4.5),('secondary text on paper',muted,'f6f0e3',4.5),
           ('text on panel',ink,'ffffff',4.5),('secondary text on panel',muted,'ffffff',4.5),
           ('primary caption','ffffff','ae3e22',4.5),('disabled caption',ink,'e0e5de',4.5),
           ('control boundary','607780' if mode=='normal' else '193644','f6f0e3',3),
           ('selected boundary','193644','ffffff',3),('error text','ad493a','f6f0e3',4.5),
           ('valid icon','193644','d4f5a2',3),('invalid icon','193644','ff9c99',3),
           ('hint inner outline','ffffff','294956',3),('pin metal','e1e9e6','294956',3)]
    for i,color in enumerate(materials): pairs.append((f'material {i+1} symbol/lower ledge/preview outer','193644',color,3))
    for name,a,b,target in pairs:
        value=ratio(a,b);checks.append(dict(mode=mode,meaning=name,foreground=a,background=b,ratio=round(value,3),minimum=target,passed=value>=target))
output=ROOT/'build/test-results/contrast.json';output.parent.mkdir(parents=True,exist_ok=True)
output.write_text(json.dumps(checks,indent=2))
for c in checks:
    if not c['passed']:print('FAIL',c)
assert all(c['passed'] for c in checks)
print('CONTRAST PASS',len(checks),'semantic pairs; minimum text',min(c['ratio'] for c in checks if c['minimum']==4.5))
