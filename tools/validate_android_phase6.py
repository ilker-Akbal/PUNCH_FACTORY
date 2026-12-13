"""Native acceptance on emulator-5570 only, with isolated checksummed fixtures."""
import argparse,copy,hashlib,json,re,time
from pathlib import Path
from validate_android_phase5 import Phase5Check
from validate_android import ROOT,PKG,LEVELS

class Phase6Check(Phase5Check):
 def __init__(self,*args,**kwargs):
  super().__init__(*args,**kwargs)
  self.shots=ROOT/'build/screenshots/0.6.0'/self.tag;self.shots.mkdir(parents=True,exist_ok=True)
  self.strings.update(json.loads((ROOT/'data/phase6_translations.json').read_text(encoding='utf-8')))
 def button(self,key,literal=False,wait=.3):
  if key=='undo' and not literal:
   # Debug geometry is emitted at logical cut commit, while the650ms lock is
   # still active. Its enabled flag can lag; use geometry and verify saved undo.
   item=next(c for c in self.layout()['controls'] if c.get('caption')==self.tr(key))
   previous=len(self.read()['active'].get('history',[]))
   self.tap_px(*self.center(item['rect']),wait=max(.8,wait))
   deadline=time.monotonic()+5
   while len(self.read()['active'].get('history',[]))==previous and time.monotonic()<deadline:time.sleep(.2)
   return
  caption=key if literal else self.tr(key)
  left,top,width,height=self.content_bounds()
  for attempt in range(14):
   choices=[c for c in self.layout()['controls'] if c.get('caption')==caption and c['enabled']]
   if not choices:
    time.sleep(.25);continue
   r=choices[0]['rect']
   if r[1]>=top and r[1]+r[3]<=top+height:
    self.tap_px(*self.center(r),wait=wait);return
   self.scroll_to(r)
  raise AssertionError(f'{self.tag}: cannot expose {caption!r}')
 def content_bounds(self):
  # Target positions always come from Godot. Visibility additionally honors
  # main.gd's centered720x1280 surface and600dp maximum, not the whole display.
  scale=min(self.width/720,self.height/1280,600*(self.dpi/160)/720)
  w,h=720*scale,1280*scale
  return ((self.width-w)/2,(self.height-h)/2,w,h)
 def audit(self,name,game=False):
  layout=self.layout();buttons=[c for c in layout['controls'] if 'caption' in c]
  self.check(name+' primary targets >=48dp after density transform',all(min(c['dp'])>=47.8 for c in buttons))
  self.check(name+' button captions fit actual Label minimum with line spacing',all(c['caption_fits'] for c in buttons))
  bad=[]
  for label in [c for c in layout['controls'] if c.get('kind')=='label' and not c['text_fits']]:
   # Font.get_multiline_string_size ignores the caption's -8 line_spacing.
   # For a label inside its matching button, use Godot Label.get_minimum_size
   # (caption_fits), which includes it. Keep the unmodified raw layout evidence.
   r=label['rect']
   parent=next((b for b in buttons if b['caption']==label['text'] and b['caption_fits'] and r[0]>=b['rect'][0]-1 and r[0]+r[2]<=b['rect'][0]+b['rect'][2]+1 and abs(r[1]-b['rect'][1])<1 and r[3]<=b['rect'][3]+1),None)
   if parent is None:bad.append(label['text'])
  self.check(name+' labels fit their actual spacing',not bad)
  if game:
   rects=[c['rect'] for c in buttons]+[layout['board']]+[c['rect'] for c in layout['cards']]
   self.check(name+' board and critical controls fit together',all(r[0]>=0 and r[1]>=0 and r[0]+r[2]<=self.width+1 and r[1]+r[3]<=self.height+1 for r in rects))
   self.check(name+' each board cell >=48dp',layout['board'][2]/6/(self.dpi/160)>=47.8)
  self.capture(name)
 def scroll_to(self,rect):
  left,top,width,height=self.content_bounds();x=left+width*.91;y=rect[1]+rect[3]/2
  if y>top+height*.87:start,end=.78,.32
  else:start,end=.25,.75
  self.shell('input','swipe',round(x),round(top+height*start),round(x),round(top+height*end),350);time.sleep(.3)
 def report(self):
  logs={}
  for pid in self.pids:
   log=self.adb('logcat','-d',f'--pid={pid}')
   path=ROOT/'build/logs'/f'phase6-{self.tag}-{pid}.log';path.write_text(log,encoding='utf-8')
   errors=[s for s in log.splitlines() if re.search(r'SCRIPT ERROR|Parse Error|Invalid call|godot.*ERROR:',s)]
   logs[pid]={'path':str(path.relative_to(ROOT)),'errors':errors}
  report={'apk_sha256':hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest(),'tag':self.tag,'pixels':[self.width,self.height],'dpi':self.dpi,'serial':self.serial,'checks':self.results,'evidence':self.evidence,'logs':logs,'screenshots':[{'png':str((self.shots/(x['name']+'.png')).relative_to(ROOT)),'layout':str((self.shots/(x['name']+'-layout.json')).relative_to(ROOT))} for x in self.layouts],'physical_device':False,'listening':False,'geometry_method':'Targets from native Godot screen transforms; visibility limited to centered project720x1280/max600dp surface. Button caption fit uses actual Label minimum including -8 line spacing; raw Font multiline metrics retained separately.'}
  tag='upgrade' if 'upgrade' in self.evidence else self.tag
  (ROOT/'build/test-results'/f'android-phase6-{tag}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
  assert not any(v['errors'] for v in logs.values()),logs
 def seed_named(self,name):self.seed(ROOT/'build/test-fixtures/phase6'/f'{name}.json')
 def level_button(self,id):
  self.button('levels_last' if id>150 else 'levels_first')
  layout=self.layout();item=next(c for c in layout['controls'] if c.get('level_id')==id)
  self.tap_px(*self.center(item['rect']),wait=.7)
  self.check(f'Native selector target{id}',self.read()['active']['level_id']==id and self.layout()['screen']=='game')
 def selector_drag(self):
  self.button('levels_last')
  before=self.read();old=self.layout()
  old_y=next(c['rect'][1] for c in old['controls'] if c.get('level_id')==200)
  left,top,width,height=self.content_bounds()
  self.shell('input','swipe',round(left+width*.25),round(top+height*.50),round(left+width*.25),round(top+height*.78),500)
  time.sleep(.5);new=self.layout()
  new_y=next(c['rect'][1] for c in new['controls'] if c.get('level_id')==200)
  self.check('Native200-list drag scrolls and cancels tile activation',new['screen']=='levels' and new_y>old_y+30 and self.read()==before)
 def solve(self,id,start=0):
  rot={};level=LEVELS[id-1]
  for index,move in enumerate(level['solution'][start:],start):
   self.move(level,move,rot,wait=1.3)
   deadline=time.monotonic()+5
   while self.read()['active'] and len(self.read()['active']['history'])<=index and time.monotonic()<deadline:time.sleep(.2)
   self.check(f'Native{id} cut{index+1} accepted',not self.read()['active'] or len(self.read()['active']['history'])==index+1)
  deadline=time.monotonic()+8
  while self.layout()['screen']!='result' and time.monotonic()<deadline:time.sleep(.3)
  self.check(f'Native complete{id}',self.layout()['screen']=='result' and not self.read()['active'])
 def scroll_top(self):
  left,top,width,height=self.content_bounds()
  for _ in range(7):self.shell('input','swipe',round(left+width*.92),round(top+height*.30),round(left+width*.92),round(top+height*.83),180)
  time.sleep(.25)
 def reveal_button(self,key):
  left,top,width,height=self.content_bounds()
  for _ in range(12):
   item=next(c for c in self.layout()['controls'] if c.get('caption')==self.tr(key))
   r=item['rect']
   if r[1]>=top and r[1]+r[3]<=top+height:return
   self.scroll_to(r)
  raise AssertionError('Cannot expose '+key)
 def appearances(self,buy=False):
  self.button('factory')
  looks=[('assembly','copper_workshop'),('showroom','modern_gallery'),('shipping','night_dispatch')]
  for room,look in looks:
   self.button('f_tab_'+room)
   before=self.read();self.audit(room+'-default')
   if buy:
    self.button(self.tr('f_buy')%1500,literal=True,wait=.5)
    after=self.read()
    self.check('Native one-time appearance purchase '+look,after['economy']['wallet']==before['economy']['wallet']-1500 and look in after['economy']['room_looks_owned'])
   else:self.button('look_'+look)
   self.button('room_look_default')
   default=self.read();self.check('Native default appearance is free '+look,default['economy']['room_looks_equipped'][room]=='')
   self.button('look_'+look)
   after=self.read()
   self.check('Native owned appearance selection is free '+look,after['economy']['wallet']==default['economy']['wallet'] and after['economy']['room_looks_equipped'][room]==look)
   for field in ['owned','equipped','exhibits','collection']:self.check('Room look preserves '+field+' '+room,after['economy'][field]==before['economy'][field])
   self.reveal_button('room_look_default');self.capture(room+'-appearance-controls');self.scroll_top();self.capture(room+'-appearance-view')
  self.button('continue',wait=.7)
  self.check('Factory returns to current campaign',self.layout()['screen']=='game')
  self.button('pause');self.button('home');self.button('modes');self.audit('mode-hub-after-looks')
  campaign=self.read()['active'];before=self.read()['economy']
  self.button('mode_endless');self.button('mode_continue',wait=.9)
  self.check('Factory-to-mode keeps campaign and economy',self.read()['active']==campaign and self.read()['economy']==before)
  self.button('pause');self.button('home');self.stop();self.launch()
  self.check('Reopen preserves all purchased room selections',all(self.read()['economy']['room_looks_equipped'][r]==l for r,l in looks))
 def run(self,full=False,layout_only=False):
  self.configure()
  if full:
   self.seed_named('ready150');self.button('continue',wait=.8)
   self.check('150-complete profile starts151',self.read()['active']['level_id']==151 and self.read()['economy']['wallet']==1500)
   before=self.read();self.audit('151-initial',True)
   self.button('hint',wait=1.3);self.capture('151-current-hint')
   self.button('restart',wait=.7)
   self.check('Native151 restart returns exact initial',self.read()['active']==before['active'])
   self.move(LEVELS[150],LEVELS[150]['solution'][0],{},wait=1.3);self.button('undo')
   self.check('Native151 undo restores exact state and wallet',self.read()['active']==before['active'] and self.read()['economy']==before['economy'])
   self.solve(151);self.check('151 first clear grants100',self.read()['economy']['wallet']==1600)
   for id in [161,171,181,191]:
    self.seed_named('order'+str(id));self.button('continue',wait=.7);self.audit(str(id)+'-initial',True);self.solve(id)
   self.seed_named('ready199');self.button('continue',wait=.7);self.solve(199)
   self.button('next',wait=.7);self.check('Native199-to200',self.read()['active']['level_id']==200)
   self.audit('200-master',True);self.solve(200);self.audit('200-result')
   profile=self.read();self.check('All200 result, no201 target',len(profile['completed'])==200 and profile['unlocked']==200 and not any(c.get('caption')==self.tr('next') for c in self.layout()['controls']))
   self.button('replay',wait=.7);self.check('200 replay accessible',self.read()['active']['level_id']==200)
   self.button('pause');self.button('home');self.button('levels');self.audit('selector-last');self.level_button(200)
   self.seed_named('looks-ready');self.appearances(buy=True)
  else:
   self.seed_named('performance');self.button('levels');self.audit('selector-last-large');self.selector_drag();self.level_button(200)
   if not layout_only:
    before=self.read();self.audit('200-master-large',True)
    self.move(LEVELS[199],LEVELS[199]['solution'][0],{},wait=1.0)
    self.stop();self.launch();self.button('continue',wait=.7)
    self.check('200 cut/history survives process reopen',len(self.read()['active']['history'])==1)
    self.button('undo');self.check('200 undo after reopen',self.read()['active']==before['active'])
    self.solve(200);self.audit('200-result-large');self.button('modes');self.check('200 result modes accessible',self.layout()['screen']=='modes');self.button('back')
   else:self.button('pause');self.button('home')
   self.appearances()
  self.report();self.stop()

def upgrade():
 c=Phase6Check(language='tr',profile='B');c.configure();c.evidence['upgrade']=[]
 oldapk=ROOT/'build/archive/0.5.0/PunchFactory-debug.apk';newapk=ROOT/'build/android/PunchFactory-debug.apk'
 for name in ['all-modes150','completed150']:
  c.stop();c.adb('install','-r','-d',oldapk);c.seed_file(ROOT/'tests/fixtures/v0.5.0/profiles'/f'{name}.json')
  c.language=c.read()['settings']['language']
  if name=='completed150':
   c.button('continue',wait=.8);c.solve(150,len(c.read()['active']['history']))
  before=c.read();c.stop();c.adb('install','-r',newapk);c.launch()
  c.button('settings');c.setting('music_volume');after=c.read()
  for field in ['completed','active','active_signature','modes']:c.check('0.5 APK upgrade retains '+field+' '+name,after[field]==before[field])
  expected=copy.deepcopy(before['economy']);expected.update(room_looks_owned=[],room_looks_equipped={'assembly':'','showroom':'','shipping':''})
  c.check('0.5 APK upgrade exact economy plus empty look fields '+name,after['economy']==expected and after['unlocked']==151 and after['economy']['wallet']==1500)
  settings=copy.deepcopy(after['settings']);settings['music_volume']=before['settings']['music_volume']
  c.check('0.5 preferences preserved '+name,settings==before['settings'])
  c.button('back');c.button('continue',wait=.8)
  c.check('Upgrade resumes correct attempt '+name,c.read()['active']['level_id']==(151 if name=='completed150' else before['active']['level_id']))
  c.capture('upgrade-'+name);c.evidence['upgrade'].append({'fixture':name,'old_apk_sha256':hashlib.sha256(oldapk.read_bytes()).hexdigest(),'before':before,'after':after,'method':'Actual archived0.5 launch; adb install -r; no uninstall/data clear; music setting triggers durable migration'})
 c.report();c.stop()

if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--upgrade',action='store_true');p.add_argument('--full',action='store_true');p.add_argument('--layout-only',action='store_true');p.add_argument('--width',type=int,default=1080);p.add_argument('--height',type=int,default=1920);p.add_argument('--dpi',type=int,default=360);p.add_argument('--language',default='en');p.add_argument('--profile',default='A');a=p.parse_args()
 if a.upgrade:upgrade()
 else:Phase6Check(a.width,a.height,a.dpi,a.language,a.profile).run(a.full,a.layout_only)
