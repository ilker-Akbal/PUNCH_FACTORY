"""Ordered native checks on the named task AVD; do not run Godot export concurrently."""
import android_env
from pathlib import Path
import os,subprocess,time,sys,json
ROOT=Path(__file__).resolve().parents[1]
adb=android_env.shared_sdk() / 'platform-tools/adb.exe'
for attempt in range(120):
 r=subprocess.run([str(adb),'-s','emulator-5570','shell','getprop','sys.boot_completed'],capture_output=True)
 if r.stdout.strip()==b'1':break
 time.sleep(1)
else:raise SystemExit('Task emulator-5570 did not reconnect after export')
tasks=[['upgrade'],['ad'],['rush'],['ui'],['ui','--height','2400','--language','tr','--profile','B'],['ui','--width','720','--height','1280','--dpi','240','--profile','B'],['ui','--width','1536','--height','2048','--dpi','320','--language','tr'],['ui','--width','1536','--height','2048','--dpi','320'],['store','--language','tr'],['store','--language','en'],['store','--width','1536','--height','2048','--dpi','320','--language','tr'],['store','--width','1536','--height','2048','--dpi','320','--language','en']]
if '--after-back' in sys.argv:tasks=[tasks[i] for i in [0,1,2,4,5,8,9,10,11]]
if '--sound' in sys.argv:
 for task in tasks:
  if task[0]!='upgrade':task.append('--sound')
tag=json.loads((ROOT/'build/android/PunchFactory-debug.source.json').read_text())['artifact_sha256'][:8]
for i,task in enumerate(tasks):
 print('BEGIN',i,' '.join(task),flush=True)
 log=ROOT/'build/logs'/f'rc-final-native-{tag}-{i:02}.log'
 with log.open('w',encoding='utf-8') as out:
  r=subprocess.run(['python',str(ROOT/'tools/validate_android_rc.py'),'--mode',*task],stdout=out,stderr=subprocess.STDOUT)
 if r.returncode:
  print(log.read_text(encoding='utf-8')[-5000:],flush=True)
  raise SystemExit(r.returncode)
 print('PASS',i,' '.join(task),flush=True)
