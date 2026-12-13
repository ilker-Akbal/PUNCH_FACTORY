"""Dedicated AVD acceptance. All taps derive from live engine-transformed geometry."""
import argparse,copy,hashlib,json,re,time,subprocess
from pathlib import Path
from validate_android import AndroidCheck,ROOT,PKG,LEVELS

class Phase5Check(AndroidCheck):
 def __init__(self,width=1080,height=1920,dpi=360,language='en',profile='A',serial='emulator-5570',avd='PunchFactory_Phase1'):
  super().__init__(serial,height,avd)
  self.width=width;self.dpi=dpi;self.language=language;self.profile=profile
  self.tag=f'{width}x{height}-{dpi}dpi-{language}-{profile}'
  self.shots=ROOT/'build/screenshots/0.5.0/after'/self.tag;self.shots.mkdir(parents=True,exist_ok=True)
  self.layouts=[];self.pids=set();self.evidence={}
  self.strings={}
  for name in ['translations','mode_translations','presentation_translations']:
   self.strings.update(json.loads((ROOT/f'data/{name}.json').read_text(encoding='utf-8')))
 def tr(self,key):return self.strings.get(key,{}).get(self.language,key)
 def launch(self):
  super().launch();self.pids.update(self.shell('pidof',PKG).split())
 def layout(self):
  return json.loads(self.shell('run-as',PKG,'cat','files/ui-layout.json'))
 def tap_px(self,x,y,wait=.22):
  self.shell('input','tap',round(x),round(y));time.sleep(wait)
 def center(self,r):return r[0]+r[2]/2,r[1]+r[3]/2
 def scroll_to(self,rect):
  y=rect[1]+rect[3]/2
  x=self.width*.91
  if y>self.height*.87:self.shell('input','swipe',round(x),round(self.height*.78),round(x),round(self.height*.32),350)
  elif y<self.height*.10:self.shell('input','swipe',round(x),round(self.height*.25),round(x),round(self.height*.75),350)
  time.sleep(.25)
 def button(self,key,literal=False,wait=.3):
  caption=key if literal else self.tr(key)
  for attempt in range(12):
   layout=self.layout()
   choices=[c for c in layout['controls'] if 'caption' in c and c['caption']==caption and c['enabled']]
   if not choices:
    # Page creation/layout export can finish after the input command returns.
    # Wait for the requested live control, while retaining a bounded failure.
    if attempt==11:raise AssertionError(f'{self.tag}: no button {caption!r} on {layout["screen"]}')
    time.sleep(.25);continue
   item=choices[0];r=item['rect']
   if r[1]>=0 and r[1]+r[3]<=self.height:
    self.tap_px(*self.center(r),wait=wait);return
   self.scroll_to(r)
  raise AssertionError('Could not scroll to '+caption)
 def setting(self,key):
  label=self.tr(key)
  for attempt in range(12):
   layout=self.layout();labels=[c for c in layout['controls'] if c.get('text')==label]
   if not labels:raise AssertionError('Missing setting '+key)
   r=labels[0]['rect'];cy=self.center(r)[1]
   buttons=[c for c in layout['controls'] if 'caption' in c and abs(self.center(c['rect'])[1]-cy)<r[3]/2 and c['rect'][0]>r[0]]
   if not buttons:raise AssertionError('Missing adjacent setting control '+key)
   b=buttons[0]['rect']
   if b[1]>=0 and b[1]+b[3]<=self.height:self.tap_px(*self.center(b));return
   self.scroll_to(b)
  raise AssertionError('Could not scroll to setting '+key)
 def capture(self,name):
  # Allow the Android surface to present the newly built page, not just its UI tree.
  time.sleep(1.2)
  layout=self.layout();self.layouts.append({'name':name,'layout':layout})
  (self.shots/(name+'-layout.json')).write_text(json.dumps(layout,ensure_ascii=False,indent=2),encoding='utf-8')
  for attempt in range(3):
   try:return super().capture(name)
   except subprocess.CalledProcessError as error:
    print('SCREENSHOT_RETRY',name,attempt+1,(error.stderr or b'').decode('utf-8',errors='replace'),flush=True)
    if attempt==2:raise
    time.sleep(.8)
 def report(self):
  logs={}
  for pid in self.pids:
   log=self.adb('logcat','-d',f'--pid={pid}')
   path=ROOT/'build/logs'/f'phase5-{self.tag}-{pid}.log';path.write_text(log,encoding='utf-8')
   errors=[line for line in log.splitlines() if re.search(r'SCRIPT ERROR|Parse Error|Invalid call|godot.*ERROR:',line)]
   logs[pid]={'path':str(path.relative_to(ROOT)),'errors':errors}
  report={'apk_sha256':hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest(),'pixels':[self.width,self.height],'density_dpi':self.dpi,'tag':self.tag,'checks':self.results,'evidence':self.evidence,'logs':logs,'screenshots':[{'name':x['name'],'png':str((self.shots/(x['name']+'.png')).relative_to(ROOT)),'layout':str((self.shots/(x['name']+'-layout.json')).relative_to(ROOT))} for x in self.layouts],'native_touch_geometry':'Godot viewport screen transform + global canvas transform; no fixed scale','physical_device':False,'listening':False}
  report_tag='upgrade' if 'upgrade' in self.evidence else self.tag
  (ROOT/'build/test-results'/('android-phase5-'+report_tag+'.json')).write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
  assert not any(v['errors'] for v in logs.values()),logs
 def seed(self,fixture=None):
  envelope=json.loads((fixture or ROOT/'tests/fixtures/v0.4.0/reference.json').read_text(encoding='utf-8'))
  p=json.loads(envelope['payload']);p['settings']['language']=self.language
  p['settings'].update({'sound':getattr(self,'sound_enabled',False),'haptics':False,'text_size':'large' if self.profile=='B' else 'normal','high_contrast':self.profile=='B','reduced_motion':self.profile=='B','effects':'low' if self.profile=='B' else 'standard'})
  body=json.dumps(p,separators=(',',':'),ensure_ascii=False);env={'payload':body,'sha256':hashlib.sha256(body.encode()).hexdigest()}
  local=ROOT/'build/test-fixtures/phase5'/f'{self.tag}.json';local.parent.mkdir(parents=True,exist_ok=True);local.write_text(json.dumps(env,ensure_ascii=False),encoding='utf-8')
  self.seed_file(local)
 def seed_file(self,path):
  self.stop();self.adb('push',path,'/data/local/tmp/pf-phase5.json')
  self.shell('run-as',PKG,'mkdir','-p','files')
  self.shell('run-as',PKG,'cp','/data/local/tmp/pf-phase5.json','files/progress.json')
  self.shell('run-as',PKG,'rm','-f','files/progress.json.bak','files/progress.json.tmp','files/ui-layout.json')
  self.shell('rm','/data/local/tmp/pf-phase5.json');self.launch()
 def configure(self):
  self.stop();self.shell('wm','size',f'{self.width}x{self.height}');self.shell('wm','density',str(self.dpi))
 def audit(self,name,game=False):
  layout=self.layout();buttons=[c for c in layout['controls'] if 'caption' in c]
  self.check(name+' primary targets >=48dp after density transform',all(min(c['dp'])>=47.8 for c in buttons))
  self.check(name+' button captions stay inside their targets',all(c['caption_fits'] for c in buttons))
  labels=[c for c in layout['controls'] if c.get('kind')=='label']
  bad=[c['text'] for c in labels if not c['text_fits']]
  self.check(name+' text does not clip',not bad)
  if game:
   rects=[c['rect'] for c in buttons]+[layout['board']]+[c['rect'] for c in layout['cards']]
   self.check(name+' board and critical controls fit together',all(r[0]>=0 and r[1]>=0 and r[0]+r[2]<=self.width+1 and r[1]+r[3]<=self.height+1 for r in rects))
   cell_dp=layout['board'][2]/6/(self.dpi/160)
   self.check(name+' each board cell >=48dp',cell_dp>=47.8)
  self.capture(name)
 def select_move(self,level,move,rotations):
  layout=self.layout();card=next(c for c in layout['cards'] if c['recipe']==move['recipe'])
  self.tap_px(*self.center(card['rect']),wait=.12)
  recipe=next(r for r in level['recipes'] if r['id']==move['recipe'])
  current=rotations.get(recipe['id'],0)
  while current!=move['rotation']:
   self.button('rotate',wait=.12);allowed=recipe['rotations'];current=allowed[(allowed.index(current)+1)%len(allowed)]
  rotations[recipe['id']]=current
  return card
 def move(self,level,move,rotations,drag=False,wait=.9):
  card=self.select_move(level,move,rotations);r=self.layout()['board'];step=r[2]/6
  x=r[0]+(move['x']+.5)*step;y=r[1]+(move['y']+.5)*step
  if drag:
   # Invert the production touch-lift taper using the actual logical cell scale.
   scale=step/96;bottom=r[1]+r[3];lift=92*scale
   y=min(y+lift,(y+1.6*bottom)/2.6)
   sx,sy=self.center(card['rect']);self.shell('input','swipe',round(sx),round(sy),round(x),round(y),450);time.sleep(wait)
  else:self.tap_px(x,y,wait=wait)
 def run(self):
  self.configure();self.seed();self.audit('home')
  self.button('continue',wait=.7);self.audit('pinned-layered',True)
  before=self.read();level=LEVELS[before['active']['level_id']-1];rot={}
  index=len(before['active']['history']);move=level['solution'][index]
  card=self.select_move(level,move,rot);r=card['rect'];start=self.center(r)
  self.shell('input','swipe',round(start[0]),round(start[1]),self.width-5,round(self.height*.55),400);time.sleep(.25)
  self.check('Outside drop cannot cut',self.read()==before)
  self.button('hint',wait=1.3);self.capture('hint')
  self.move(level,move,rot,drag=True)
  self.check('Native transformed drag commits exactly one cut',len(self.read()['active']['history'])==index+1)
  self.capture('assembly');self.button('undo')
  self.check('Undo restores puzzle and leaves economy unchanged',self.read()['active']==before['active'] and self.read()['economy']==before['economy'])
  self.move(level,move,rot);self.check('Card select then board tap commits once',len(self.read()['active']['history'])==index+1)
  self.button('pause');self.button('settings');self.audit('settings-large' if self.profile=='B' else 'settings')
  frozen=self.read();self.setting('music_volume');after=self.read();after['settings']=frozen['settings']
  self.check('Settings preserve full campaign/economy/mode snapshot',after==frozen)
  persisted=self.read()['settings'];self.button('back');self.button('home');self.stop();self.launch()
  self.check('Presentation and legacy mute survive native process reopen',self.read()['settings']==persisted and not persisted['sound'])
  self.button('factory');self.audit('factory-assembly');self.button('f_tab_showroom');self.audit('factory-showroom')
  self.button('f_tab_shipping');self.capture('factory-shipping');self.button('back')
  self.button('product_collection');self.audit('collection');self.button('back');self.button('modes');self.audit('modes')
  self.button('mode_rush');self.button('mode_continue',wait=.8);self.audit('rush',True)
  self.button('hint',wait=.5);self.button('pause');paused=self.read()['modes']['rush'];self.capture('rush-pause')
  self.check('Rush pause retains exact positive remainder with opaque logical cover',paused['status']=='PAUSED' and paused['remaining_ms']>0 and self.layout()['screen']=='mode_pause')
  self.button('settings');self.setting('sfx_volume');self.button('back');time.sleep(.8)
  self.check('Rush settings never consume paused time, regenerate order or clear assistance',self.read()['modes']['rush']==paused)
  self.capture('rush-pause-after-settings');self.report();self.stop()

def upgrade():
 c=Phase5Check();c.configure();c.stop();c.adb('install','-r','-d',ROOT/'build/archive/0.4.0/PunchFactory-debug.apk')
 c.seed_file(ROOT/'tests/fixtures/v0.4.0/reference.json');before=c.read();c.stop()
 c.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk');c.launch();after=c.read()
 # Defaults may be in memory until the first normal save. Trigger a reversible preference transaction.
 c.button('settings');c.setting('music_volume');after=c.read()
 a=copy.deepcopy(after);a['settings']=before['settings']
 c.check('Actual 0.4 APK to 0.5 update without clear preserves exact non-settings profile',a==before)
 c.check('Actual APK upgrade keeps old sound and haptics off',not after['settings']['sound'] and not after['settings']['haptics'])
 c.evidence['upgrade']={'old_apk_sha256':hashlib.sha256((ROOT/'build/archive/0.4.0/PunchFactory-debug.apk').read_bytes()).hexdigest(),'before':before,'after':after,'method':'adb install -r; no uninstall or data clear'}
 c.report();c.stop()

if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--upgrade',action='store_true');p.add_argument('--width',type=int,default=1080);p.add_argument('--height',type=int,default=1920);p.add_argument('--dpi',type=int,default=360);p.add_argument('--language',default='en');p.add_argument('--profile',default='A');args=p.parse_args()
 if args.upgrade:upgrade()
 else:Phase5Check(args.width,args.height,args.dpi,args.language,args.profile).run()
