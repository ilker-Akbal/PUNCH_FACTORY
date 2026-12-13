"""Copy unmodified final-APK AVD captures; never relabel Android as iOS."""
from pathlib import Path
import json,hashlib,shutil
from PIL import Image,ImageOps,ImageDraw
ROOT=Path(__file__).resolve().parents[1]
freeze=json.loads((ROOT/'build/android/PunchFactory-debug.source.json').read_text())
apk_hash=freeze['artifact_sha256'];items=[]
names=['store-pins-layers','store-cut-assembly','store-collection','store-factory','store-gallery','store-modes','store-daily','store-supporter']
for language in ['tr','en']:
 for kind,w,h,dpi in [('phone',1080,1920,360),('tablet',1536,2048,320)]:
  tag=f'{w}x{h}-{dpi}dpi-{language}-A-{apk_hash[:8]}'
  source=ROOT/'build/screenshots/1.0.0-rc2'/tag
  report=ROOT/'build/test-results'/f'android-rc-rc2-store-{tag}.json'
  assert json.loads(report.read_text(encoding='utf-8'))['apk_sha256']==apk_hash
  dest=ROOT/'store/screenshots/android'/language/kind;dest.mkdir(parents=True,exist_ok=True)
  sheet=Image.new('RGB',(4*270,2*520),'#eee9df')
  draw=ImageDraw.Draw(sheet)
  for i,name in enumerate(names):
   original=source/(name+'.png');target=dest/f'{i+1:02}-{name[6:]}.png';shutil.copy2(original,target)
   image=Image.open(target);assert image.size==(w,h)
   preview=ImageOps.contain(image.convert('RGB'),(260,480))
   x=(i%4)*270+(270-preview.width)//2;y=(i//4)*520
   sheet.paste(preview,(x,y));draw.text(((i%4)*270+5,y+485),target.name,fill='#152f3b')
   items.append({'file':str(target.relative_to(ROOT)),'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'source_screen':name,'source_png':str(original.relative_to(ROOT)),'source_layout':str((source/(name+'-layout.json')).relative_to(ROOT)),'native_report':str(report.relative_to(ROOT)),'apk_sha256':apk_hash,'language':language,'device_class':kind,'pixels':[w,h],'dpi':dpi,'capture':'actual Android API34 task-owned AVD; unmodified screen pixels','profile':'isolated all-earned-content profile; supporter preview uses injected entitlement fixture, not a sandbox purchase'})
  sheet.save(ROOT/'build/screenshots/1.0.0-rc2'/f'store-review-{language}-{kind}.png')
 preview_dir=ROOT/'store/previews'/language;preview_dir.mkdir(parents=True,exist_ok=True)
 source=ROOT/'build/screenshots/1.0.0-rc2'/f'1080x1920-360dpi-{language}-A-{apk_hash[:8]}'
 for name in ['store-supporter','store-stained_glass_gallery','store-retro_dispatch']:
  original=source/(name+'.png');target=preview_dir/(name+'.png');shutil.copy2(original,target)
  items.append({'file':str(target.relative_to(ROOT)),'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'source_screen':name,'source_png':str(original.relative_to(ROOT)),'apk_sha256':apk_hash,'capture':'unmodified Android phone preview; injected entitlement fixture, not purchase evidence'})
for language in ['tr','en']:
 tag=f'1080x1920-360dpi-{language}-A-{apk_hash[:8]}'
 source=ROOT/'build/screenshots/1.0.0-rc2'/tag
 report=ROOT/'build/test-results'/f'android-rc-rc2-ui-{tag}.json'
 assert json.loads(report.read_text(encoding='utf-8'))['apk_sha256']==apk_hash
 dest=ROOT/'store/screenshots/android'/language/'phone'
 for i,name in enumerate(['helpers-game','loss','factory-guide','milestone-result'],9):
  original=source/(name+'.png');target=dest/f'{i:02}-{name}.png';shutil.copy2(original,target)
  items.append({'file':str(target.relative_to(ROOT)),'sha256':hashlib.sha256(target.read_bytes()).hexdigest(),'source_screen':name,'source_png':str(original.relative_to(ROOT)),'source_layout':str((source/(name+'-layout.json')).relative_to(ROOT)),'native_report':str(report.relative_to(ROOT)),'apk_sha256':apk_hash,'language':language,'device_class':'phone','pixels':[1080,1920],'dpi':360,'capture':'actual Android API34 task-owned AVD; unmodified screen pixels','publication_selection':'Additional revision capture; select at most the platform slot limit when publishing'})
manifest={'version':'1.0.0-rc2','platform':'Android','screenshots':items,'ios':'BLOCKED: no real iOS screenshots; no relabeling','icons_and_feature_graphics':{'source':'assets/icon.svg, tools/generate_store_icons.gd, tools/generate_store_graphics.py','original_project_art':True},'not_submitted':True}
(ROOT/'store/artifact-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print('Copied',len(items),'unmodified captures with final APK/source provenance. Review contact sheets are separate from deliverables.')
