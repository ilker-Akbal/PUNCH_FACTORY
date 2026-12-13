from pathlib import Path
import json,hashlib
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
checks=[]
def check(name,passed,actual=None): checks.append({'check':name,'pass':bool(passed),'actual':actual})
for lang in ['tr','en']:
 d=json.loads((ROOT/f'store/metadata/{lang}.json').read_text(encoding='utf-8'))
 for key,limit in {'name':30,'subtitle':30,'short_description':80,'description':4000,'promotional_text':170,'release_notes':500}.items():check(lang+' '+key,len(d[key])<=limit,len(d[key]))
 check(lang+' keywords UTF8 bytes <=100',len(d['keywords'].encode('utf-8'))<=100,len(d['keywords'].encode('utf-8')))
 check(lang+' no unverified performance/ranking claims',all(x not in json.dumps(d).lower() for x in ['60 fps','#1','millions of players','best game']))
for name,size in [('play-icon-512.png',(512,512)),('apple-icon-1024.png',(1024,1024)),('feature-tr-1024x500.png',(1024,500)),('feature-en-1024x500.png',(1024,500))]:
 p=ROOT/'store/assets'/name;im=Image.open(p);check(name+' dimensions/no alpha',im.size==size and im.mode=='RGB',{'pixels':im.size,'mode':im.mode,'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
for p in (ROOT/'store/screenshots/android').rglob('*.png') if (ROOT/'store/screenshots/android').exists() else []:
 im=Image.open(p);w,h=im.size;check(str(p.relative_to(ROOT))+' Play dimensions',min(w,h)>=320 and max(w,h)<=3840 and max(w,h)<=2*min(w,h),(w,h))
data={'status':'PASS' if all(x['pass'] for x in checks) else 'FAIL','checks':checks,'rules_sources':['https://support.google.com/googleplay/android-developer/answer/9859152','https://support.google.com/googleplay/android-developer/answer/9866151','https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/','https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/','https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/'],'apple_screenshots':'BLOCKED: actual iOS build/device screenshots missing; Android captures are not relabeled'}
(ROOT/'build/test-results/store-assets.json').write_text(json.dumps(data,indent=2),encoding='utf-8')
print(data['status'],len(checks),'checks');print([x for x in checks if not x['pass']])
raise SystemExit(0 if data['status']=='PASS' else 1)
