"""Run on the existing project emulator, only against our isolated pilot installation."""
import subprocess, json, sys, time, hashlib, os
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import android_env
exe=str(android_env.shared_sdk()/'platform-tools/adb.exe')
def adb(*a,raw=False,check=True,stdin=None):
 p=subprocess.run([exe,'-s','emulator-5570',*map(str,a)],capture_output=True,input=stdin,timeout=80)
 if check and p.returncode:raise RuntimeError(str(a[:2])+' failed '+str(p.returncode))
 return p.stdout if raw else p.stdout.decode('utf8').strip()
def sh(*a,**kw):return adb('shell',*a,**kw)
def app(*a,**kw):return sh('run-as',pkg,*a,**kw)
def layout():return json.loads(app('cat','files/ui-layout.json'))
def photo(p):
 data=adb('exec-out','screencap','-p',raw=True)
 assert data[:4]==b'\x89PNG'
 Path(p).write_bytes(data)

def configure_target(circuits=False):
 global pkg, BASE, APK, SHA, ROOT, DIR, FILE, claimed
 pkg='com.ilkerakbal.punchfactory.'+('pistler' if circuits else 'trackpilot')
 BASE=Path('build/b5-pistler' if circuits else 'build/b5')
 APK=BASE/'packages/android'/('PunchFactory-Pistler.apk' if circuits else 'PunchFactory-Pilot.apk')
 SHA=hashlib.sha256(APK.read_bytes()).hexdigest()
 ROOT=BASE/'android'/SHA[:10]
 ROOT.mkdir(parents=True,exist_ok=True)
 DIR='files/'+('pistler-v2' if circuits else 'track-pilot-v1')
 FILE=DIR+'/profile.json'
 claimed=False
if __name__=='__main__' or not sys.argv[0].endswith('validate_circuits_android.py'):
 configure_target()
def claim_fresh_installation():
 global claimed
 if claimed:return
 adb('wait-for-device')
 if adb('emu','avd','name').splitlines()[0].strip()!='PunchFactory_Phase1':
  raise RuntimeError('Wrong task emulator')
 path=sh('pm','path',pkg).removeprefix('package:')
 if not path.endswith('/base.apk') or pkg not in path or sh('sha256sum',path).split()[0]!=SHA:
  raise RuntimeError('Run only against the verified local pilot APK')
 if sh(f"run-as {pkg} sh -c 'test ! -e {DIR} && echo empty'",check=False)!='empty':
  raise RuntimeError('Refusing to overwrite an existing pilot')
 claimed=True
strings={}
for file in Path('data').glob('*translations.json'):
 strings.update(json.loads(file.read_text('utf8')))
labels=[]
lang='tr'
def msg(k,*a):
 t=strings[k][lang]
 return t%a if a else t
def check(value,description):
 if not value: raise AssertionError(description)
 labels.append(description)
def status(s):
 end=time.monotonic()+13
 while True:
  try:
   u=layout()
   if u['screen']==s:return u
  except (ValueError,RuntimeError): pass
  if time.monotonic()>end:raise RuntimeError("screen "+s)
  time.sleep(.2)
def save():
 e=json.loads(app('cat',FILE))
 assert hashlib.sha256(e['payload'].encode()).hexdigest()==e['sha256']
 return json.loads(e['payload'])
def tap(x,y,w=.32):
 sh("input","tap",round(x),round(y))
 if w:time.sleep(w)
def hit(text,wait=.45,screen=None):
 ui=status(screen) if screen else layout()
 choices=[b for b in ui['controls'] if b.get('caption')==text and b['enabled']]
 if len(choices)!=1:raise AssertionError((text,ui['screen'],[b['caption'] for b in ui['controls'] if 'caption' in b]))
 x,y,w,h=choices[0]['rect']
 tap(x+w/2,y+h/2,wait)
def key(k,*a,w=.45,screen=None):hit(msg(k,*a),w,screen)
def fixture(name,language='tr',large=False,reduced=False,low=False):
 global lang
 claim_fresh_installation()
 lang=language
 sh('am','force-stop',pkg)
 path=BASE/'fixtures'/(name+'.json')
 p=json.loads(json.loads(path.read_text('utf8'))['payload'])
 p['settings'].update(language=lang,text_size="large" if large else "normal",high_contrast=large,reduced_motion=reduced,effects='low' if low else 'standard',haptics=False)
 body=json.dumps(p,ensure_ascii=False,separators=(',',':'))
 data=json.dumps(dict(payload=body,sha256=hashlib.sha256(body.encode()).hexdigest()),ensure_ascii=False).encode()
 app('mkdir','-p',DIR)
 for f in (FILE,FILE+'.bak'):
  sh('-T',f"run-as {pkg} sh -c 'cat > {f}'",stdin=data)
 assert save()==p
 start()
 return p
def start():
 previous=app('stat','-c','%Y','files/ui-layout.json',check=False)
 sh('am','start','-W','-n',pkg+'/com.godot.game.GodotAppLauncher')
 time.sleep(1.45)
 end=time.monotonic()+15
 while time.monotonic()<end:
  pid=sh('pidof',pkg,check=False)
  if pid:
   out=adb('logcat','-d','--pid='+pid,'-s','godot')
   try:
    if ('OpenGL API' in out and app('stat','-c','%Y','files/ui-layout.json',check=False)!=previous
        and layout()['screen']=='home'):break
   except (RuntimeError,ValueError):
    # The first cold launch can log its renderer before layout is written.
    pass
  time.sleep(.5)
 else:raise RuntimeError('Godot launch failed')
 time.sleep(.56)
 check('SCRIPT ERROR' not in out and 'ERROR:' not in out and '4.7.2' in out,'cold launch')
def inspect(name,screen,delay=.32):
 time.sleep(delay)
 u=status(screen)
 (folder/(name+'.json')).write_text(json.dumps(u,ensure_ascii=False,indent=2),encoding='utf8')
 photo(folder/(name+'.png'))
 print(name,screen,flush=True)
 check(u['settings']['language']==lang,name+' language')
 problems=[]
 btns=[v for v in u['controls'] if 'caption' in v]
 for v in u['controls']:
  if not v.get('caption_fits',True) or not v.get('text_fits',True):
   problems.append(v.get('caption',v.get('text',''))+' height')
 for i,v in enumerate(btns):
  x,y,w,h=v['rect']
  if min(x,y)<-1 or x+w>u['pixels'][0]+1 or (y+h>u['pixels'][1]+1 and screen!='settings'):problems.append(v['caption']+' outside')
  if min(v['dp'])<47.8:problems.append(v['caption']+' small')
  for w2 in btns[:i]:
   a,b,c,d=w2['rect']
   if min(x+w,a+c)>max(x,a)+1 and min(y+h,b+d)>max(y,b)+1:problems.append(v['caption']+' overlap')
 if problems:print(name,problems,flush=True)
 report['layout'][name]=problems
 return u
def setup(name):
 global folder,report
 folder=ROOT/(name+'-'+str(time.time_ns()))
 folder.mkdir()
 print(folder,flush=True)
 labels.clear()
 report=dict(sha=SHA,layout={},checks=labels)
def finish():
 (folder/'checks.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
 print('checks',len(labels),'images',len(report['layout']),flush=True)
 if any(report['layout'].values()):raise AssertionError(report['layout'])
def pilot(language='tr',large=False,reduced=False,low=False):
 setup(language+('XL' if large else '')+('Still' if reduced else '')+('Low' if low else ''))
 try:
  fixture('p3',language,large,reduced,low)
  inspect('home','home')
  key('factory')
  inspect('before','factory')
  key('pilot_build',300)
  inspect('confirm','factory')
  key('pilot_cancel')
  check(save()['economy']['wallet']==300,'cancel')
  key('pilot_build',300)
  key('pilot_confirm',300,w=.12)
  if not reduced:
   time.sleep(.4)
   photo(folder/'start.png')
   time.sleep(1.41)
   photo(folder/'lap.png')
   time.sleep(2.4)
   photo(folder/'curve.png')
   time.sleep(4.65)
  v=inspect('after','factory')
  result=save()
  check(result['economy']['wallet']==0 and result['economy']['track']['receipt']['cost']==300,'charged once')
  if not reduced:
   x,y,w,h=[c['rect'] for c in v['controls'] if c.get('caption')==msg('back')][0]
   tap(x+336*w/137,y+(153+482-10)*h/109,.76)
   photo(folder/'replay.png')
   time.sleep(4.81)
   check(save()==result,'replay free')
  key('back')
  inspect('home-built','home')
  key('play_order',4)
  inspect('free','game')
  hit(msg('hint')+'\n'+msg('pilot_free'),.86)
  inspect('delivered','game')
  p=save()
  check(p['assists']['wallet']==8 and len(p['assists']['operations'])==1,'hint granted')
  sh('am','force-stop',pkg)
  start()
  key('play_order',4)
  inspect('reopened','game',.7)
  check(save()==p,'paid hint restored')
 finally:finish()

def center(r):
 x,y,w,h=r
 return round(x+w/2),round(y+h/2)
def ctrl(u,key):
 return next(c for c in u['controls'] if c.get('caption')==msg(key))
def tile(u,x,y):
 a,b,w,h=u['board']
 return round(a+(x+.5)*w/6),round(b+(y+.5)*h/6)
def motion_clip(name,seconds=5):
 # Record just the pilot surface on the task AVD, streamed directly to the host.
 stream=(folder/(name+'.h264')).open('wb')
 proc=subprocess.Popen([exe,'-s','emulator-5570','exec-out','screenrecord','--output-format=h264',
    '--size','720x1280','--bit-rate','5200000','--time-limit',str(seconds),'-'],stdout=stream,stderr=subprocess.PIPE)
 time.sleep(1.12)
 return proc,stream
def close_clip(proc,stream):
 proc.communicate(timeout=28)
 stream.close()
 check(proc.returncode==0 and Path(stream.name).stat().st_size>8000,'screenrecord')
def gameplay(id,large=False,reduced=False,low=False,language='tr'):
 fixture('game'+str(id),language,large,reduced,low)
 key('play_order',id,w=.57)
 return status('game')
def turns():
 setup('turns')
 try:
  for id,idx in [(13,2),(16,0),(18,2),(19,0)]:
   u=gameplay(id)
   tap(*center(u['cards'][idx]['rect']))
   u=inspect('square'+str(id),'game')
   check(u['cards'][idx]['selected'] and not ctrl(u,'rotate')['enabled'],'symmetric '+str(id))
   tap(*center(ctrl(u,'rotate')['rect']))
   check(layout()['cards'][idx]['rotation']==0,'disabled')
  u=gameplay(116,True)
  inspect('colors','game')
  key('rotate')
  u=inspect('turned','game')
  check(ctrl(u,'rotate')['enabled'] and u['cards'][0]['rotation']==1,'asymmetric')
  key('pause')
  inspect('pause','pause')
  key('resume')
  inspect('resumed','game')
  report['timing']=timing()
 finally:finish()
def timing():
 rows=[]
 out=adb('logcat','-d','--pid='+sh('pidof',pkg),'-s','godot')
 for l in out.splitlines():
  if 'PF_TURN_US ' in l:
   t=json.loads(l.split('PF_TURN_US ')[1])
   rows.append(dict(press=t[0],release=t[1],changed=t[2],draw_entered=t[3]))
 return rows
def crane(name='normal',large=False,reduced=False,low=False):
 setup(name)
 try:
  u=gameplay(36,large,reduced,low)
  key('rotate',w=.28)
  u=inspect('before-cut','game')
  check(u['cards'][0]['rotation']==1,'crane orientation')
  x,y=tile(u,2,1)
  rx,ry=center(ctrl(u,'rotate')['rect'])
  proc,stream=motion_clip('cut')
  sh('input tap %d %d; input tap %d %d'%(x,y,rx,ry))
  # Wait for the actual unlocked view. Until then layout.json can still
  # describe the previous selection, even when a newer frame is rendering.
  deadline=time.monotonic()+8
  while time.monotonic()<deadline:
   ready=status('game')
   if ctrl(ready,'undo_cost')['enabled']:break
   time.sleep(.15)
  else: raise AssertionError('lock did not release')
  u=inspect('assembled','game')
  close_clip(proc,stream)
  check(save()['active']['produced']==['boom_left'],'actual slot')
  check(u['cards'][0]['rotation']==0,'prepare next die')
  report['timing']=timing()
  print(report['timing'])
 finally:finish()

levels=json.loads(Path('data/levels.json').read_text('utf8'))
def apply_cut(move,style='tap'):
 state=save()['active']
 before=len(state['history'])
 u=status('game')
 idx=next(i for i,c in enumerate(u['cards']) if c['recipe']==move['recipe'])
 c=u['cards'][idx]
 point=center(c['rect'])
 if not c['selected'] and style!='drag':tap(*point,w=.25)
 if c['rotation']!=move['rotation']:
  for i in range(4):
   if layout()['cards'][idx]['rotation']==move['rotation']:break
   key('rotate',w=.25)
 x,y=tile(u,move['x'],move['y'])
 if style=='jitter':
  x+=round(u['board'][2]/12)-2
  sh(f'input motionevent DOWN {x} {y}; input motionevent MOVE {x+1} {y+1}; input motionevent UP {x+5} {y+1}')
 elif style=='drag':
  end=round(u['board'][1]+u['board'][3]-10)
  sh('input','touchscreen','swipe',*point,x,end,380)
 elif style=='mouse':sh('input','mouse','tap',x,y)
 else:tap(x,y,w=0)
 # A posted input is not a committed cut. Never send a follow-up until
 # persistence has advanced and the actual 650 ms lock has elapsed.
 deadline=time.monotonic()+10
 while time.monotonic()<deadline:
  current=save()['active']
  if not current:
   status('result')
   break
  if len(current['history'])==before+1:
   time.sleep(.72)
   if any(c.get('enabled') and c.get('caption','').startswith(msg('undo')) for c in layout()['controls']):break
  time.sleep(.12)
 else: raise AssertionError(('missing cut',state['level_id'],before,move['recipe']))
 check(not current or len(current['history'])==before+1,'one committed '+move['recipe'])
def journey():
 setup('journey')
 try:
  fixture('p0')
  key('factory')
  inspect('first','factory')
  key('back')
  key('new_game')
  for id in [1,2]:
   if id>1:key('next',screen='result')
   u=inspect('level%d'%id,'game')
   if id==1:
    a,b=center(u['cards'][0]['rect'])
    sh('input','swipe',a,b,5,12,320)
    check(not save()['active']['history'],'release outside')
   for j,m in enumerate(levels[id-1]['solution']):
    style={(1,0):'jitter',(2,0):'drag',(3,0):'mouse'}.get((id,j),'tap')
    apply_cut(m,style)
   inspect('result%d'%id,'result')
   check(save()['completed']==list(range(1,id+1)) and save()['economy']['wallet']==id*100,'first clear '+str(id))
   if id==2:
    key('factory')
    inspect('short','factory')
    key('continue')
    # Continue from the factory starts level 3 directly.
    for m in levels[2]['solution']:apply_cut(m,'mouse' if m==levels[2]['solution'][0] else 'tap')
    inspect('result3','result')
    check(save()['completed']==[1,2,3] and save()['economy']['wallet']==300,'3 free first clears')
    break
  key('factory')
  inspect('funded','factory')
 finally:finish()
def rewards():
 setup('rewards')
 try:
  fixture('built7','tr',True)
  key('play_order',8)
  for m in levels[7]['solution']:apply_cut(m)
  inspect('reward8','result')
  key('next')
  apply_cut(levels[8]['solution'][0])
  inspect('free-undo','game')
  before=save()
  hit(msg('undo')+'\n'+msg('pilot_free'))
  inspect('spent-undo','game')
  check(not save()['active']['history'] and save()['assists']['wallet']==before['assists']['wallet'],'undo free')
  fixture('loss')
  key('play_order',35)
  inspect('loss','loss')
  key('restart_free')
  inspect('restarted','game')
  check(not save()['active']['history'],'restart')
  fixture('last')
  key('play_order',300)
  apply_cut(levels[-1]['solution'][-1])
  inspect('result300','result')
  check(save()['unlocked']==300 and len(save()['completed'])==300,'completed')
  key('factory')
  inspect('late','factory')
 finally:finish()
def old():
 setup('old')
 try:
  fixture('trial')
  key('play_order',35)
  inspect('legacy-tryout','game')
  key('pilot_legacy_trial')
  key('drop_trial')
  fixture('legacy_lost')
  key('play_order',35)
  inspect('legacy-rescue','loss',1)
  fixture('legacy')
  key('factory')
  inspect('previous','factory')
  key('cust')
  inspect('customize','customize')
  key('supporter')
  inspect('supporter','customize')
  backs=[c for c in layout()['controls'] if c.get('caption')==msg('back')]
  check(len(backs)==2,'page and panel returns')
  tap(*center(max(backs,key=lambda c:c['rect'][1])['rect']))
  inspect('looks','customize')
  key('pilot_skins')
  inspect('skins','customize')
 finally:finish()

def list_and_price():
 setup('grid')
 fixture('p116')
 key('levels')
 def capture(name):
  time.sleep(.7)
  ui=status('levels')
  photo(folder/(name+'.png'))
  (folder/(name+'.json')).write_text(json.dumps(ui,ensure_ascii=False),encoding='utf8')
  return [v['caption'] for v in ui['controls'] if v.get('caption','')[:1].isdigit()]
 first=capture('before')
 sh('input','swipe',468,1374,468,774,490)
 last=capture('after')
 check(first and last and first!=last,'list moved without selection')
 finish()
 setup('needs')
 fixture('p1','tr',True)
 key('factory')
 u=inspect('missing-car','factory')
 check(not next(b['enabled'] for b in u['controls'] if b.get('caption')==msg('pilot_build',300)),'build blocked without car')
 finish()

if __name__=='__main__':
 # Only on a newly installed test APK on the existing AVD. Never reset it here.
 claim_fresh_installation()
 for name,still,low in [('normal',False,False),('low',False,True),('reduced',True,False)]:
  crane(name,reduced=still,low=low)
 old()
 pilot()
 pilot('tr',True,False,True)
 pilot('en',True,True,True)
 turns()
 journey()
 rewards()
 list_and_price()
