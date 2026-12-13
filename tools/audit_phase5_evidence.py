"""Read-only audit of recorded geometry, pixels, semantic colors and immutable content."""
from pathlib import Path
import hashlib,json
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
checks=[]
def check(name,value):
 checks.append({'check':name,'pass':bool(value)})
 if not value:print('FAIL',name)
palette=['ff8964','6dd1df','c4e780','b7a2ed','ffd29b','9eeaf1','dced9d','d7c6ff']
colors={tuple(bytes.fromhex(x)) for x in palette}
current_apk=hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest()
strings=json.loads((ROOT/'data/translations.json').read_text(encoding='utf-8'))
reports=[p for p in (ROOT/'build/test-results').glob('android-phase5-*.json') if p.stem not in ['android-phase5-extra','android-phase5-upgrade']]
check('All ten final native configurations are present',len(reports)==10)
reports.append(ROOT/'build/test-results/android-phase5-extra.json')
upgrade=json.loads((ROOT/'build/test-results/android-phase5-upgrade.json').read_text(encoding='utf-8'))
check('Final APK actual0.4 upgrade preserves state',upgrade['apk_sha256']==current_apk and all(c['pass'] for c in upgrade['checks']))
extra=json.loads(reports[-1].read_text(encoding='utf-8'))
rush=extra['evidence']['real_rush'];memory=extra['evidence']['same_process_pss']
check('Final APK unaccelerated Rush completes with score and zero remainder',not rush['clock_injected'] and not rush['active_pause_used'] and rush['final']['score']>=100 and rush['final']['remaining_ms']==0 and 88<=rush['wall_seconds']<=98)
check('Twelve memory cycles retain one process with measured Android PSS',len(memory)==12 and len({m['pid'] for m in memory})==1 and all(m['pss_kib']>0 for m in memory))
video=ROOT/'build/screenshots/0.5.0/after/extra/cut-phases.mp4'
video_meta=json.loads(video.with_name('cut-video-metadata.json').read_text(encoding='utf-8'))
check('Decoded cut evidence refers to the final APK and actual recording',video_meta['apk_sha256']==current_apk and video_meta['video_sha256']==hashlib.sha256(video.read_bytes()).hexdigest())
for report_path in reports:
 report=json.loads(report_path.read_text(encoding='utf-8'))
 directory=ROOT/'build/screenshots/0.5.0/after'/report['tag']
 check(report['tag']+' uses final APK',report['apk_sha256']==current_apk and all(c['pass'] for c in report['checks']))
 check(report['tag']+' has no Godot runtime errors',not any(log['errors'] for log in report['logs'].values()))
 for shot in report['screenshots']:
  path=ROOT/shot['layout']
  layout=json.loads(path.read_text(encoding='utf-8'));buttons=[c for c in layout['controls'] if 'caption' in c]
  if layout['screen']=='mode_pause':
   covered={strings[key][layout['settings']['language']] for key in ['pause','hint','rotate','undo','restart']}
   buttons=[c for c in buttons if c['caption'] not in covered]
  overlap=[]
  for i,a in enumerate(buttons):
   ax,ay,aw,ah=a['rect']
   for b in buttons[i+1:]:
    bx,by,bw,bh=b['rect']
    if min(ax+aw,bx+bw)-max(ax,bx)>1 and min(ay+ah,by+bh)-max(ay,by)>1:overlap.append((a['caption'],b['caption']))
  check(directory.name+'/'+path.stem+' no overlapping button targets',not overlap)
 for path in [ROOT/s['png'] for s in report['screenshots'] if s['name'].startswith('rush-pause')]:
  im=Image.open(path).convert('RGB');counts=im.getcolors(im.width*im.height)
  check(directory.name+'/'+path.stem+' no material colors visible through pause cover',not any(rgb in colors and count>4 for count,rgb in counts))
for relative in ['data/levels.json','data/mode_templates.json','data/factory_catalog.json','scripts/core/rules.gd','scripts/core/order_generator.gd','scripts/core/mode_rules.gd','scripts/core/economy.gd']:
 check(relative+' byte-identical to frozen0.4 source',(ROOT/relative).read_bytes()==(ROOT/'tests/fixtures/v0.4.0/source'/relative).read_bytes())
(ROOT/'build/test-results/phase5-evidence-audit.json').write_text(json.dumps({'checks':checks,'failures':[c for c in checks if not c['pass']]},indent=2))
assert all(c['pass'] for c in checks)
print('EVIDENCE AUDIT PASS',len(checks))
