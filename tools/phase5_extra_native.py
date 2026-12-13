"""Final APK: real 90-second Rush, same-process memory, completion/rotation evidence."""
import copy,json,re,time,subprocess
from validate_android_phase5 import Phase5Check
from validate_android import AndroidCheck,ROOT,PKG,LEVELS,ADB

c=Phase5Check();c.tag='extra';c.shots=ROOT/'build/screenshots/0.5.0/after/extra';c.shots.mkdir(parents=True,exist_ok=True)
c.configure()
c.profile='B';c.language='tr';c.seed();c.button('continue',wait=.8);c.button('restart',wait=.8)
c.audit('tutorial-large-tr',True)
c.profile='A';c.language='en';c.seed();c.button('continue',wait=.8);c.button('restart',wait=.8)
level=LEVELS[115];rot={}
c.capture('pinned-layered-initial')
c.select_move(level,level['solution'][0],rot)
r=c.layout()['board'];step=r[2]/6;m=level['solution'][0]
record=subprocess.Popen([str(ADB),'-s',c.serial,'shell','screenrecord','--time-limit','5','/sdcard/pf-phase5-cut.mp4'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
time.sleep(.6);c.tap_px(r[0]+(m['x']+.5)*step,r[1]+(m['y']+.5)*step,wait=.03)
AndroidCheck.capture(c,'cut-in-flight');time.sleep(.8);c.capture('assembly')
record.wait(timeout=15);c.adb('pull','/sdcard/pf-phase5-cut.mp4',c.shots/'cut-phases.mp4');c.shell('rm','/sdcard/pf-phase5-cut.mp4')
for m in level['solution'][1:]:c.move(level,m,rot)
c.audit('result');c.check('Completing previously rewarded116 adds no duplicate coins',c.read()['economy']['wallet']==1500)
c.button('home');c.button('levels');c.audit('level-select');c.button('back')
# A real rotated recipe uses current rendered card/button/board transforms.
c.seed(ROOT/'tests/fixtures/v0.4.0/profiles/ready30-en.json');c.button('continue',wait=.7);c.capture('normal-multicolor')
c.button('pause');c.button('home');c.button('levels')
# Select an actual unlocked rotated campaign order by its live level button.
c.button('page_previous',wait=.8);c.button('11  ✓',literal=True,wait=.7)
level=LEVELS[10];rot={};c.move(level,level['solution'][0],rot)
c.check('Native rotated die accepted exactly once',len(c.read()['active']['history'])==1)
c.capture('rotated-die');c.button('pause');c.button('home')
# Purchase/equip on the real final UI; scroll to expose the comparison and price.
c.button('factory')
buy_caption=c.tr('f_buy')%100
for attempt in range(12):
 item=next(x for x in c.layout()['controls'] if x.get('caption')==buy_caption)
 rect=item['rect']
 if rect[1]>=0 and rect[1]+rect[3]<=c.height:break
 c.scroll_to(rect)
c.capture('factory-upgrade-before')
before_drag=c.read();buy=next(x for x in c.layout()['controls'] if x.get('caption')==buy_caption)
sx,sy=c.center(buy['rect'])
c.shell('input','swipe',round(sx),round(sy),round(sx),round(sy+220),450);time.sleep(.7)
after_buy=next(x for x in c.layout()['controls'] if x.get('caption')==buy_caption)
c.check('Native drag starting on Buy scrolls without purchasing or changing profile',c.read()==before_drag and after_buy['rect'][1]>buy['rect'][1]+30)
c.capture('factory-scroll-cancel-purchase');c.button(buy_caption,literal=True)
c.check('Native first upgrade spends exactly100 and equips tier1',c.read()['economy']['wallet']==2900 and c.read()['economy']['owned']['press']==1 and c.read()['economy']['equipped']['press']==1)
c.capture('factory-upgrade-after');c.button('f_preview_next');c.button(c.tr('f_buy')%200,literal=True)
c.button(c.tr('f_tier_short')%1,literal=True);c.capture('factory-owned2-equipped1')
economy=c.read()['economy'];c.button('continue',wait=.8);c.button('undo')
c.check('Puzzle undo after factory purchase retains exact global economy',c.read()['economy']==economy and not c.read()['active']['history'])
c.button('pause');c.button('home')
# Restart from full frozen economic state for repeatable screen-loop memory.
c.seed();pid=c.shell('pidof',PKG).strip();memory=[]
for cycle in range(12):
 c.button('factory');c.button('f_tab_showroom');c.button('f_tab_shipping');c.button('back')
 c.button('product_collection');time.sleep(.5);c.button('back')
 time.sleep(.3)
 raw=c.shell('dumpsys','meminfo',PKG);match=re.search(r'TOTAL PSS:\s*([\d,]+)',raw)
 if not match:match=re.search(r'^\s*TOTAL\s+(\d+)',raw,re.M)
 memory.append({'cycle':cycle,'pid':c.shell('pidof',PKG).strip(),'pss_kib':int(match.group(1).replace(',','')) if match else None,'raw':raw})
 print('MEMORY_CYCLE',cycle,memory[-1]['pss_kib'],flush=True)
c.check('Memory transitions use one unchanged process',all(x['pid']==pid for x in memory))
c.evidence['same_process_pss']=memory
c.button('modes');c.button('mode_rush');c.button('mode_continue',wait=.7)
c.button('hint',wait=.5)
run=c.read()['modes']['rush'];m=run['level']['solution'][len(run['active']['history'])]
card=c.select_move(run['level'],m,{})
sx,sy=c.center(card['rect']);bx,by=c.center(c.layout()['board'])
c.shell('input','touchscreen','motionevent','DOWN',round(sx),round(sy))
c.shell('input','touchscreen','motionevent','MOVE',round(bx),round(by))
c.shell('input','keyevent','KEYCODE_HOME');time.sleep(.8)
paused=c.read()['modes']['rush'];time.sleep(1);c.launch()
c.check('Native background during hinted drag saves PAUSED and retains exact remainder on return',paused['status']=='PAUSED' and c.read()['modes']['rush']==paused and c.layout()['screen']=='mode_pause')
c.capture('background-drag-pause')
c.shell('input','touchscreen','motionevent','UP',5,5)
c.button('mode_finish',wait=.8);c.button('mode_retry',wait=.9)
start=time.monotonic();initial=c.read()['modes']['rush'];wallet=c.read()['economy']['wallet'];trace=[];completed=False
c.check('Retry has created a fresh ACTIVE Rush before its move sequence',initial['status']=='ACTIVE' and initial['run_id']!=paused['run_id'] and not initial['active']['history'])
while time.monotonic()-start<120:
 state=c.read();run=state['modes']['rush'];elapsed=time.monotonic()-start
 if run['status']=='FINISHED':break
 if not completed and elapsed<20:
  level=run['level'];rotation={}
  for m in level['solution'][len(run['active']['history']):]:
   old=c.read()['modes']['rush'];c.move(level,m,rotation,wait=1.1);new=c.read()['modes']['rush']
   c.check('Real Rush scripted cut advances history or completes the product',new['score']>old['score'] or len(new['active']['history'])==len(old['active']['history'])+1)
  completed=True;c.capture('real-rush-production')
 if 30<elapsed<35 and not run['assisted']:c.button('hint',wait=.5)
 if int(elapsed//15)>len(trace):
  trace.append({'wall_seconds':elapsed,'remaining_saved_ms':run['remaining_ms'],'score':run['score']});print('REAL_RUSH',round(elapsed,1),run['score'],flush=True)
 time.sleep(.35)
else:raise AssertionError('Real Rush did not expire')
duration=time.monotonic()-start;final=c.read()['modes']['rush'];time.sleep(1.5)
c.check('Real unaccelerated90-second Rush reaches FINISHED with zero remainder',final['status']=='FINISHED' and final['remaining_ms']==0 and 88<=duration<=98)
c.check('Real Rush credits completed product and never awards coins',final['score']>=100 and c.read()['economy']['wallet']==wallet)
c.capture('real-rush-result');c.evidence['real_rush']={'wall_seconds':duration,'initial':initial,'final':final,'observations':trace,'clock_injected':False,'active_pause_used':False}
c.report();c.stop()
