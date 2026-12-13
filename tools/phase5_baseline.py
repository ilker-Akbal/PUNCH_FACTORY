import time,json,hashlib
from validate_android_phase4 import Phase4Check
from validate_android import ROOT,PKG
c=Phase4Check('emulator-5570',1920)
c.shots=ROOT/'build/screenshots/0.5.0/before';c.shots.mkdir(parents=True,exist_ok=True)
c.shell('wm','size','1080x1920');c.shell('wm','density','360')
c.stop();c.adb('install','-r','-d',ROOT/'build/archive/0.4.0/PunchFactory-debug.apk')
c.seed_file(ROOT/'tests/fixtures/v0.4.0/reference.json')
c.capture('home');c.begin();c.capture('pinned-layered')
c.ui('hint',2);c.capture('hint');c.ui('restart',1)
level=c.read()['active']['level_id'];levels=json.loads((ROOT/'data/levels.json').read_text(encoding='utf-8'));lv=levels[level-1]
rot={};c.move(lv,lv['solution'][0],rot,wait=.12);c.capture('press-fall');time.sleep(2);c.capture('assembly')
for m in lv['solution'][1:]:c.move(lv,m,rot,wait=2)
c.capture('result');c.tap(500,1172,.6);c.ui('home_factory');c.capture('factory-assembly')
c.tap(360,236);c.capture('factory-showroom');c.tap(576,236);c.capture('factory-shipping')
c.ui('back');c.tap(500,991);c.capture('collection');c.ui('back');c.modes_from_home();c.capture('modes')
c.enter_mode('rush');c.capture('rush');c.pause('rush');c.capture('rush-pause');c.tap(360,863)
c.ui('home_settings');c.capture('settings')
c.seed_file(ROOT/'tests/fixtures/v0.4.0/profiles/ready30-en.json');c.begin();c.capture('normal-multicolor')
(c.shots/'manifest.json').write_text(json.dumps({'version':'0.4.0','apk_sha256':hashlib.sha256((ROOT/'build/archive/0.4.0/PunchFactory-debug.apk').read_bytes()).hexdigest(),'pixels':[1080,1920],'density_dpi':360,'fixture':'tests/fixtures/v0.4.0/reference.json','screenshots':[p.name for p in c.shots.glob('*.png')]},indent=2),encoding='utf-8')
print('BASELINE SCREENSHOTS COMPLETE',flush=True)
