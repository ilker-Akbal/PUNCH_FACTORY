"""Same-process cache memory and real, unaccelerated Rush on the current APK."""
import re,time
from validate_android_phase6 import Phase6Check
from validate_android import ROOT,PKG
c=Phase6Check();c.tag='extra';c.shots=ROOT/'build/screenshots/0.6.0/extra';c.shots.mkdir(parents=True,exist_ok=True)
c.configure();c.seed_named('performance')
pid=c.shell('pidof',PKG).strip();memory=[]
for cycle in range(12):
 c.button('factory');c.button('f_tab_showroom');c.button('f_tab_shipping');c.button('back')
 c.button('levels');c.button('levels_last');c.button('back')
 raw=c.shell('dumpsys','meminfo',PKG);match=re.search(r'TOTAL PSS:\s*([\d,]+)',raw)
 if not match:match=re.search(r'^\s*TOTAL\s+(\d+)',raw,re.M)
 memory.append({'cycle':cycle,'pid':c.shell('pidof',PKG).strip(),'pss_kib':int(match.group(1).replace(',','')) if match else None,'raw':raw})
 print('MEMORY_CYCLE',cycle,memory[-1]['pss_kib'],flush=True)
c.check('Twelve factory/200-selector cycles retain one process',all(x['pid']==pid and x['pss_kib'] for x in memory))
c.evidence['same_process_pss']=memory
c.button('modes');c.button('mode_rush');c.button('mode_continue',wait=.8);c.button('hint',wait=1)
c.button('pause',wait=.8);paused=c.read()['modes']['rush'];c.capture('rush-pause-cover')
time.sleep(1);c.stop();c.launch()
c.check('Native PAUSED reopen preserves exact run, remainder and assistance',c.read()['modes']['rush']==paused and paused['assisted'] and paused['remaining_ms']>0)
c.button('modes');c.button('mode_rush');c.button('mode_continue',wait=.8);c.button('pause',wait=.8)
c.button('mode_finish',wait=.8)
start=time.monotonic();c.button('mode_retry',wait=.8)
initial=c.read()['modes']['rush'];wallet=c.read()['economy']['wallet'];trace=[];completed=False
c.check('Real Rush starts a new ACTIVE run',initial['status']=='ACTIVE' and initial['run_id']!=paused['run_id'])
while time.monotonic()-start<120:
 run=c.read()['modes']['rush'];elapsed=time.monotonic()-start
 if run['status']=='FINISHED':break
 if not completed and elapsed<20:
  level=run['level'];rot={}
  for move in level['solution']:
   old=c.read()['modes']['rush'];c.move(level,move,rot,wait=1.3);new=c.read()['modes']['rush']
   c.check('Real Rush cut accepted',new['score']>old['score'] or len(new['active']['history'])==len(old['active']['history'])+1)
  completed=True;c.capture('rush-real-production')
 if int(elapsed//15)>len(trace):
  trace.append({'wall_seconds':elapsed,'remaining_saved_ms':run['remaining_ms'],'score':run['score']});print('REAL_RUSH',round(elapsed,1),run['score'],flush=True)
 time.sleep(.35)
else:raise AssertionError('Real Rush did not expire')
duration=time.monotonic()-start;final=c.read()['modes']['rush'];time.sleep(1)
c.check('Actual unaccelerated90-second run finishes with zero remainder',final['status']=='FINISHED' and final['remaining_ms']==0 and 88<=duration<=98)
c.check('Rush score is separate from Coins',final['score']>=100 and c.read()['economy']['wallet']==wallet)
c.capture('rush-real-result');c.evidence['real_rush']={'wall_seconds':duration,'initial':initial,'final':final,'observations':trace,'clock_injected':False,'active_pause_used':False}
c.button('mode_retry',wait=.8);active=c.read()['modes']['rush'];c.stop();c.launch();interrupted=c.read()['modes']['rush']
c.check('Unclean ACTIVE exit cannot resume stale remaining time',active['status']=='ACTIVE' and interrupted['status']=='INTERRUPTED' and interrupted['score']==active['score'])
c.evidence['active_interruption']={'before':active,'after':interrupted}
c.report();c.stop()
