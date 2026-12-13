"""Sequential task-AVD validation. Never run concurrently with exports or benchmarks."""
import argparse,json,subprocess,time
from pathlib import Path
from validate_android import ROOT,ADB
p=argparse.ArgumentParser();p.add_argument('--group',choices=['upgrade','ui','store','services','all'],default='all');p.add_argument('--one',default='');a=p.parse_args()
tasks=[]
if a.group in ['upgrade','all']:tasks.append(('upgrade',['--mode','upgrade']))
if a.group in ['ui','all']:
 for name,w,h,dpi,lang,profile in [('en-phone',1080,1920,360,'en','A'),('tr-phone',1080,1920,360,'tr','A'),('tr-large',1080,2400,360,'tr','B'),('en-small',720,1280,240,'en','B'),('tr-tablet',1536,2048,320,'tr','B')]:
  tasks.append((name,['--width',str(w),'--height',str(h),'--dpi',str(dpi),'--language',lang,'--profile',profile]))
if a.group in ['store','all']:
 for lang in ['en','tr']:
  for w,h,dpi in [(1080,1920,360),(1536,2048,320)]:tasks.append((f'store-{lang}-{w}',['--mode','store','--language',lang,'--width',str(w),'--height',str(h),'--dpi',str(dpi)]))
if a.group in ['services','all']:
 for mode in ['rush','ad']:tasks.append((mode,['--mode',mode]))
if a.group=='all':tasks.sort(key=lambda task: 0 if task[0]=='ad' else 1)
if a.one:tasks=[x for x in tasks if x[0]==a.one]
assert tasks
for attempt in range(180):
 r=subprocess.run([str(ADB),'-s','emulator-5570','shell','getprop','sys.boot_completed'],capture_output=True)
 if r.stdout.strip()==b'1':break
 time.sleep(1)
else:raise SystemExit('Task AVD boot not complete')
subprocess.run([str(ADB),'-s','emulator-5570','install','-r',str(ROOT/'build/android/PunchFactory-debug.apk')],check=True)
for name,args in tasks:
 log=ROOT/'build/logs'/f'rc2-native-{name}-{int(time.time())}.log'
 print('START',name,flush=True)
 with log.open('w',encoding='utf-8') as stream:r=subprocess.run(['python','-u',str(ROOT/'tools/validate_android_rc2.py'),*args],stdout=stream,stderr=subprocess.STDOUT,timeout=900)
 print(name,'PASS' if r.returncode==0 else 'FAIL',str(log.relative_to(ROOT)),flush=True)
 if r.returncode:
  print(log.read_text(encoding='utf-8')[-5000:],flush=True);raise SystemExit(r.returncode)
