import argparse,hashlib,json,re,time,subprocess
from validate_android import AndroidCheck,ROOT,PKG
p=argparse.ArgumentParser();p.add_argument('--apk',required=True);p.add_argument('--tag',required=True);p.add_argument('--heights',default='1920,2400');p.add_argument('--control',action='store_true');args=p.parse_args()
c=AndroidCheck('emulator-5570',1920)
apk=ROOT/args.apk;c.stop();c.adb('install','-r','-d',apk)
out=ROOT/'build/performance'/args.tag;out.mkdir(parents=True,exist_ok=True)
environment={'apk_sha256':hashlib.sha256(apk.read_bytes()).hexdigest(),'apk':str(apk),'export_type':'release','device':c.shell('getprop','ro.product.model').strip(),'android':c.shell('getprop','ro.build.version.release').strip(),'abi':c.shell('getprop','ro.product.cpu.abi').strip(),'gpu_mode':'host','serial':c.serial,'no_audio':True,'gpu_timing':None,'presentation_timing':None}
environment['export_manifest']=json.loads(apk.with_suffix('.json').read_text(encoding='utf-8'))
environment['initial_profile_sha256']=hashlib.sha256((ROOT/'tests/fixtures/v0.4.0/reference.json').read_bytes()).hexdigest()
environment['avd_config']=(ROOT/'.local/avd/PunchFactory_Phase1.avd/config.ini').read_text(encoding='utf-8')
for height in map(int,args.heights.split(',')):
 c.stop();c.shell('wm','size',f'1080x{height}');c.shell('wm','density','360');c.launch();pid=c.shell('pidof',PKG).strip()
 deadline=time.monotonic()+240;last=''
 while time.monotonic()<deadline:
  log=c.adb('logcat','-d',f'--pid={pid}')
  starts=re.findall(r'PF_BENCH_START:([^\r\n]+)',log)
  if starts and starts[-1]!=last: last=starts[-1];print(args.tag,height,last,flush=True)
  if 'PF_BENCH_DONE' in log:break
  if 'SCRIPT ERROR' in log or 'Parse Error' in log or re.search(r'godot.*ERROR:',log): raise RuntimeError(log[-6000:])
  time.sleep(2)
 else: raise RuntimeError('Benchmark timeout')
 (out/f'{height}-logcat.log').write_text(log,encoding='utf-8')
 parts={}
 for case,offset,fragment in re.findall(r'PF_METRIC_PART:(\d+):(\d+):([^\r\n]+)',log):
  parts.setdefault(int(case),{})[int(offset)]=fragment
 metrics=[]
 for case,length in re.findall(r'PF_METRIC_END:(\d+):(\d+)',log):
  data=parts[int(case)];encoded=''.join(data[k] for k in sorted(data))
  if len(encoded)!=int(length):raise RuntimeError('Truncated metric JSON')
  metrics.append(json.loads(encoded))
 chunks=[json.loads(m) for m in re.findall(r'PF_SAMPLES:(\{[^\r\n]+\})',log)]
 if len(metrics)!=(1 if args.control else 3): raise RuntimeError('Unexpected scenario count: '+log[-5000:])
 for metric in metrics:
  scenario_chunks=sorted((r for r in chunks if r['scenario']==metric['scenario']),key=lambda r:r['offset'])
  intervals=[]
  for chunk in scenario_chunks:
   if chunk['offset']!=len(intervals):raise RuntimeError('Missing frame interval chunk')
   intervals.extend(chunk['ms'])
  if len(intervals)!=metric['frames']:raise RuntimeError('Missing frame intervals')
  if abs(len(intervals)*1000/sum(intervals)-metric['average_fps'])>0.00001:raise RuntimeError('FPS reconstruction mismatch')
  prefs=metric['actual_profile_settings']
  if prefs.get('high_contrast',False) or prefs.get('reduced_motion',False) or prefs.get('text_size','normal')!='normal':raise RuntimeError('Nonstandard initial profile')
 environment['render_log']=[line for line in log.splitlines() if any(x in line for x in ['OpenGL','Renderer','Vulkan','ANGLE','GLES'])]
 (out/f'{height}.json').write_text(json.dumps({'environment':environment,'metrics':metrics,'sample_chunks':chunks},indent=2),encoding='utf-8')
 c.height=height;c.shots=out;c.capture(f'{height}-render-proof')
 # Memory probes are deliberately outside all frame sampling windows.
 memory=[]
 for cycle in range(4):
  c.stop();c.launch();time.sleep(1)
  memory.append(c.shell('dumpsys','meminfo',PKG))
  # Restart sampling run is stopped before warmup finishes; separate process
  # startup PSS is context only, not a same-process leak conclusion.
  c.stop()
 (out/f'{height}-startup-pss.json').write_text(json.dumps(memory),encoding='utf-8')
 print('METRICS',height,[(r['scenario'],round(r['average_fps'],2),round(r['p95_ms'],2),round(r['p99_ms'],2)) for r in metrics],flush=True)
