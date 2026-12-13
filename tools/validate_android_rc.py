"""Native RC evidence. ADB is restricted to the task-owned emulator-5570; no desktop input."""
import argparse,copy,hashlib,json,re,time,subprocess
from pathlib import Path
from validate_android_phase6 import Phase6Check
from validate_android import ROOT,PKG,LEVELS
class RCCheck(Phase6Check):
 def __init__(self,*args,**kwargs):
  self.sound_enabled=kwargs.pop('sound',False)
  super().__init__(*args,**kwargs)
  self.tag+='-'+hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest()[:8]
  self.shots=ROOT/'build/screenshots/1.0.0-rc2'/self.tag;self.shots.mkdir(parents=True,exist_ok=True)
  self.strings.update(json.loads((ROOT/'data/store_translations.json').read_text(encoding='utf-8')))
  self.strings.update(json.loads((ROOT/'data/rc2_translations.json').read_text(encoding='utf-8')))
 def seed_named(self,name):self.seed(ROOT/'build/test-fixtures/phase7'/f'{name}.json')
 def report(self):
  try:alive=bool(self.shell('pidof',PKG).strip())
  except subprocess.CalledProcessError:alive=False
  self.results.append({'check':'Native process remains alive at end of flow','pass':alive})
  logs={}
  for pid in self.pids:
   raw=self.adb('logcat','-d',f'--pid={pid}');path=ROOT/'build/logs'/f'rc-native-{self.tag}-{pid}.log';path.write_text(raw,encoding='utf-8')
   logs[pid]={'path':str(path.relative_to(ROOT)),'errors':[s for s in raw.splitlines() if re.search(r'SCRIPT ERROR|Parse Error|Invalid call|godot.*ERROR:',s)],'sdk_events':[s.split('PF_MOBILE:',1)[1] for s in raw.splitlines() if 'PF_MOBILE:' in s]}
  data={'serial':self.serial,'apk_sha256':hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest(),'version':'1.0.0-rc2','tag':self.tag,'checks':self.results,'evidence':self.evidence,'logs':logs,'screenshots':[{'png':str((self.shots/(x['name']+'.png')).relative_to(ROOT)),'layout':str((self.shots/(x['name']+'-layout.json')).relative_to(ROOT))} for x in self.layouts],
   'premium_fixture':'Injected into isolated AVD profile for rendering, NOT a real store purchase','physical_device':False,'listening':False,'sound_setting':self.read()['settings']['sound'],
   'source_manifest':json.loads((ROOT/'build/android/PunchFactory-debug.source.json').read_text(encoding='utf-8'))}
  (ROOT/'build/test-results'/f'android-rc-{self.report_suffix or "ui"}-{self.tag}.json').write_text(json.dumps(data,indent=2,ensure_ascii=False),encoding='utf-8')
  assert alive,'Native process exited during validation'
  assert not any(x['errors'] for x in logs.values()),'Native script errors'
 def run_ui(self):
  self.configure();self.seed_named('earned');self.audit('home')
  self.button('shop',wait=1);self.audit('shop-unavailable')
  for look in ['stained_glass_gallery','retro_dispatch','pastel_workshop']:
   self.button(look);self.capture('preview-'+look)
  self.button('restore_purchases',wait=1);self.capture('restore-status')
  self.button('back');self.seed_named('premium');self.button('shop');self.audit('shop-owned')
  for room,look in [('assembly','pastel_workshop'),('showroom','stained_glass_gallery'),('shipping','retro_dispatch')]:
   self.button(look)
   before=self.read();self.button('premium_remove');self.check('Free premium removal '+room,self.read()['economy']==before['economy'] and self.read()['commerce']['premium_equipped'][room]=='')
   self.button('premium_apply');self.check('Free premium equip '+room,self.read()['commerce']['premium_equipped'][room]==look)
  self.button('back');self.button('factory')
  for room in ['assembly','showroom','shipping']:
   self.button('f_tab_'+room);self.audit('premium-'+room)
  self.button('continue',wait=.7);self.audit('puzzle116',True)
  before=self.read();level=LEVELS[115];move=level['solution'][len(before['active']['history'])]
  self.move(level,move,{},drag=True);self.check('RC actual drag persists cut',len(self.read()['active']['history'])==len(before['active']['history'])+1)
  time.sleep(1.0);self.button('undo');self.check('RC undo preserves paid/earned cosmetics',self.read()['active']==before['active'] and self.read()['commerce']==before['commerce'] and self.read()['economy']==before['economy'])
  self.shell('input','keyevent','4');time.sleep(.7);self.check('One Android back keeps pause cover',self.layout()['screen']=='pause');self.button('home');self.seed_named('daily-complete');self.button('modes');self.button('mode_daily');self.button('daily_result');self.audit('daily-result')
  self.report()
 def upgrade(self):
  self.configure();oldapk=ROOT/'build/archive/0.6.0/PunchFactory-debug.apk'
  if not oldapk.exists():oldapk=next((ROOT/'build/archive/0.6.0').rglob('*debug.apk'))
  self.stop();self.adb('install','-r','-d',oldapk)
  self.seed_file(ROOT/'tests/fixtures/v0.6.0/profiles/upgrade-active116.json');before=self.read()
  self.stop();self.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk');self.launch();after=self.read()
  expected=copy.deepcopy(before['economy']);expected['rewarded_daily_bonus_ids']=[]
  self.check('Actual0.6 APK upgrade keeps complete economy and wallet',after['economy']==expected)
  for k in ['completed','active','active_signature','settings','modes']:self.check('Actual0.6 upgrade retains '+k,after[k]==before[k])
  self.check('Actual0.6 upgrade gives no paid rights',not after['commerce']['receipts'] and not after['commerce']['ad_rewards'])
  self.evidence['upgrade']={'before':before,'after':after,'old_apk_sha256':hashlib.sha256(oldapk.read_bytes()).hexdigest(),'method':'Archived0.6 APK launched with actual0.6 fixture, install -r current APK, no clear/uninstall'}
  self.capture('upgrade-home');self.report()
 def ad_attempt(self):
  self.configure();self.seed_named('daily-complete');self.button('modes');self.button('mode_daily');self.button('daily_result')
  before=self.read();time.sleep(3)
  self.reveal_button('ad_load');self.audit('daily-ad-accessible')
  self.button('ad_load',wait=2)
  deadline=time.monotonic()+35;ready=False
  while time.monotonic()<deadline:
   captions=[c.get('caption') for c in self.layout()['controls'] if c.get('enabled')]
   if self.tr('ad_watch') in captions:ready=True;break
   time.sleep(1)
  self.evidence['real_sdk_ad']={'loaded':ready,'before_wallet':before['economy']['wallet']}
  if ready:
   self.button('ad_watch',wait=2);self.capture('official-test-ad')
   # The SDK's own UI supplies dismissal. Do not infer reward from elapsed time.
   deadline=time.monotonic()+60
   while time.monotonic()<deadline:
    now=self.read()
    if now['economy']['wallet']==before['economy']['wallet']+50:break
    time.sleep(1)
   self.evidence['real_sdk_ad']['earned']=self.read()['economy']['wallet']==before['economy']['wallet']+50
   self.shell('input','keyevent','4');time.sleep(2)
   self.capture('after-official-ad')
  else:self.capture('official-ad-unavailable')
  self.evidence['real_sdk_ad']['after']=self.read();self.report()
 def real_rush(self):
  self.configure();self.seed_named('earned');self.button('modes');self.button('mode_rush')
  # Existing old paused run may be present. Finish it before a fresh normal-clock run.
  run=self.read()['modes']['rush']
  if run and run['status'] in ['PAUSED','ACTIVE']:
   self.button('mode_finish');self.button('mode_new',wait=.7)
  else:self.button('mode_new' if run else 'mode_start',wait=.7)
  start=time.monotonic();base=self.read();run=base['modes']['rush'];rot={}
  for move in run['level']['solution']:self.move(run['level'],move,rot)
  self.capture('real90-active')
  deadline=start+105
  while time.monotonic()<deadline:
   run=self.read()['modes']['rush']
   if run['status']=='FINISHED':break
   time.sleep(.5)
  elapsed=time.monotonic()-start
  self.check('Real90 monotonic Rush expires once',88<=elapsed<=105 and run['status']=='FINISHED' and run['remaining_ms']==0 and run['score']==100)
  self.check('Real90 Rush preserves economy/commerce',self.read()['economy']==base['economy'] and self.read()['commerce']==base['commerce'])
  self.evidence['real90']={'elapsed_seconds':elapsed,'run':run,'clock':'normal monotonic active clock, not accelerated'}
  self.capture('real90-result');self.report()
 def store_capture(self):
  self.configure();self.seed_named('earned');self.capture('store-home')
  self.button('continue',wait=.8);self.audit('store-pins-layers',True)
  before=self.read();level=LEVELS[before['active']['level_id']-1]
  self.move(level,level['solution'][len(before['active']['history'])],{},drag=True)
  self.audit('store-cut-assembly',True)
  self.button('pause');self.button('home');self.button('product_collection');self.audit('store-collection');self.button('back')
  self.button('factory');self.audit('store-factory');self.button('f_tab_showroom');self.audit('store-gallery');self.button('back')
  self.button('modes');self.audit('store-modes');self.button('mode_daily');self.audit('store-daily');self.button('back')
  self.button('mode_endless');self.capture('store-endless');self.button('back');self.button('mode_rush');self.capture('store-rush')
  self.seed_named('premium');self.button('shop');self.audit('store-supporter')
  for look in ['stained_glass_gallery','retro_dispatch']:
   self.button(look);self.capture('store-'+look)
  self.report();self.stop()
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--mode',choices=['ui','upgrade','ad','rush','store'],default='ui');p.add_argument('--width',type=int,default=1080);p.add_argument('--height',type=int,default=1920);p.add_argument('--dpi',type=int,default=360);p.add_argument('--language',default='en');p.add_argument('--profile',default='A');p.add_argument('--sound',action='store_true');a=p.parse_args()
 c=RCCheck(a.width,a.height,a.dpi,a.language,a.profile,sound=a.sound)
 c.report_suffix=a.mode
 {'ui':c.run_ui,'upgrade':c.upgrade,'ad':c.ad_attempt,'rush':c.real_rush,'store':c.store_capture}[a.mode]()
