"""Six short same-session windows. No player data, desktop automation or host changes."""
import argparse,ctypes,hashlib,json,os,pathlib,re,statistics,subprocess,threading,time
from collections import defaultdict
ROOT=pathlib.Path(__file__).resolve().parents[1]
BASE=ROOT/'build/performance/rc2-matched-20261213'
SDK=pathlib.Path(os.environ['LOCALAPPDATA'])/'Android/Sdk'
ADB=SDK/'platform-tools/adb.exe'
SERIAL='emulator-5570'
PKG='com.ilkerakbal.punchfactory'
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def command(args,check=True,timeout=45):
 p=subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout)
 s=p.stdout.decode('utf-8',errors='replace')
 if check and p.returncode:raise RuntimeError(f'{args}: {s[-1500:]}')
 return s
def adb(*args,**kwargs):return command([ADB,'-s',SERIAL,*args],**kwargs)
def shell(*args,**kwargs):return adb('shell',*args,**kwargs)
def write(path,value):path.write_text(json.dumps(value,indent=2),encoding='utf-8')
def powershell(code):return command(['powershell','-NoProfile','-Command',code])

class Memory(ctypes.Structure):
 _fields_=[('length',ctypes.c_ulong),('load',ctypes.c_ulong)]+[(x,ctypes.c_ulonglong) for x in ['total_phys','avail_phys','total_page','avail_page','total_virtual','avail_virtual','avail_extended']]
class Util(ctypes.Structure):_fields_=[('gpu',ctypes.c_uint),('memory',ctypes.c_uint)]
class HostMonitor:
 def __init__(self):
  self.rows=[];self.stop_event=threading.Event();self.previous=None;self.nvml=None
  self.gpu_info={'available':False}
  try:
   n=ctypes.WinDLL('nvml.dll');assert n.nvmlInit_v2()==0
   h=ctypes.c_void_p();assert n.nvmlDeviceGetHandleByIndex_v2(0,ctypes.byref(h))==0
   name=ctypes.create_string_buffer(256);driver=ctypes.create_string_buffer(256)
   n.nvmlDeviceGetName(h,name,256);n.nvmlSystemGetDriverVersion(driver,256)
   self.nvml=n;self.handle=h;self.gpu_info={'available':True,'name':name.value.decode(),'driver':driver.value.decode()}
  except Exception as error:self.gpu_info['reason']=str(error)
 def start(self):self.thread=threading.Thread(target=self.run,daemon=True);self.thread.start()
 def run(self):
  while not self.stop_event.is_set():
   begin=time.monotonic();row={'host_monotonic_s':begin,'unix_s':time.time()}
   idle=ctypes.c_ulonglong();kernel=ctypes.c_ulonglong();user=ctypes.c_ulonglong()
   ok=ctypes.windll.kernel32.GetSystemTimes(ctypes.byref(idle),ctypes.byref(kernel),ctypes.byref(user))
   if ok:
    total=kernel.value+user.value
    if self.previous:
     dt=total-self.previous[0];di=idle.value-self.previous[1]
     row['cpu_percent_all_logical_processors']=100*(dt-di)/dt if dt else None
    self.previous=(total,idle.value)
   m=Memory();m.length=ctypes.sizeof(m)
   if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m)):
    row.update(available_physical_mib=m.avail_phys/1048576,total_physical_mib=m.total_phys/1048576,memory_load_percent=m.load)
   if self.nvml:
    u=Util();p=ctypes.c_uint();clock=ctypes.c_uint()
    if self.nvml.nvmlDeviceGetUtilizationRates(self.handle,ctypes.byref(u))==0:row.update(gpu_percent=u.gpu,gpu_memory_util_percent=u.memory)
    if self.nvml.nvmlDeviceGetPerformanceState(self.handle,ctypes.byref(p))==0:row['gpu_pstate']=p.value
    if self.nvml.nvmlDeviceGetClockInfo(self.handle,0,ctypes.byref(clock))==0:row['gpu_graphics_clock_mhz']=clock.value
   row['monitor_query_ms']=(time.monotonic()-begin)*1000
   self.rows.append(row);self.stop_event.wait(max(0,1-(time.monotonic()-begin)))
 def stop(self):self.stop_event.set();self.thread.join()

def distribution(values):
 values=sorted(values)
 return {'min':min(values),'median':statistics.median(values),'max':max(values)} if values else None
def guest_snapshot(path):
 snapshot={}
 for name,args in [('memory',['cat','/proc/meminfo']),('pressure',['cat','/proc/pressure/memory']),('cpu_pressure',['cat','/proc/pressure/cpu']),('uptime',['cat','/proc/uptime']),('app_memory',['dumpsys','meminfo',PKG])]:
  snapshot[name]=shell(*args,check=False)
 write(path,snapshot)

def collect_environment(out,monitor):
 assert 'PunchFactory_Phase1' in adb('emu','avd','name')
 assert shell('getprop','sys.boot_completed').strip()=='1'
 assert shell('getprop','ro.build.version.sdk').strip()=='34'
 env={'serial':SERIAL,'avd':'PunchFactory_Phase1','no_window':True,'no_audio_output':True,'host_settings_changed':False,'gpu_monitor':monitor.gpu_info,'start_host_unix_s':time.time(),
      'avd_config':(ROOT/'.local/avd/PunchFactory_Phase1.avd/config.ini').read_text(),
      'system_image_package':(SDK/'system-images/android-34/google_apis/x86_64/source.properties').read_text(),
      'emulator_version':command([SDK/'emulator/emulator.exe','-version']),
      'vm_acceleration_check':command([SDK/'emulator/emulator.exe','-accel-check']),
      'boot_id':shell('cat','/proc/sys/kernel/random/boot_id').strip()}
 env['properties']={p:shell('getprop',p).strip() for p in ['ro.build.version.release','ro.build.version.sdk','ro.build.version.security_patch','ro.build.fingerprint','ro.product.cpu.abi','ro.hardware.egl','ro.opengles.version']}
 env['host_cpu']=powershell('Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors,VirtualizationFirmwareEnabled | ConvertTo-Json -Compress')
 env['emulator_processes']=powershell("Get-CimInstance Win32_Process | Where-Object { $_.Name -match '^(emulator|qemu-system)' } | Select-Object ProcessId,Name,CommandLine | ConvertTo-Json -Compress")
 env['guest_cpu']=shell('cat','/proc/cpuinfo')
 env['display_size']=shell('wm','size');env['density']=shell('wm','density')
 env['display_settings']={k:shell('settings','get','system',k).strip() for k in ['peak_refresh_rate','min_refresh_rate']}
 env['display_dump']='display.log';(out/'display.log').write_text(shell('dumpsys','display'),encoding='utf-8')
 env['surfaceflinger_dump']='surfaceflinger.log';(out/'surfaceflinger.log').write_text(shell('dumpsys','SurfaceFlinger'),encoding='utf-8')
 for suffix in ['stdout','stderr']:
  src=ROOT/f'build/logs/emulator-PunchFactory_Phase1.{suffix}.log'
  if src.exists():(out/f'emulator-boot-{suffix}.log').write_bytes(src.read_bytes())
 env['control_source_audit']={
  'production_autoloads':[], 'measurement_autoloads':['Benchmark'],
  'main_scene':'res://scenes/main.tscn; main.gd continues _process and grid drawing',
  'sound':'FactorySound: six SFX AudioStreamPlayers plus looping music. sound=true; haptics=false. Emulator -no-audio mutes output only.',
  'native':'FactoryMobileServices.start -> PunchFactoryMobile: BillingClient connection, UMP consent update, conditional MobileAds initialization. Native SDK remains active in static controls; no rewarded ad requested.',
  'sdk_versions':{'billing':'9.2.1','ads':'25.5.0','ump':'4.0.0'},
  'not_measured':'No bare Godot/SDK-free emulator baseline; control cannot alone separate emulator/driver from shared application/SDK cost.',
  'difference_from_old_probe':'Same new probe in both versions, no factory prewarm, no input during warmup. Historical probe comparisons remain descriptive only.'}
 write(out/'environment.json',env)
 return env

def run_case(out,index,version,kind,monitor,installed):
 label=f'{index:02d}-{version}-{kind}';folder=out/label;folder.mkdir(exist_ok=False)
 apk=ROOT/f'build/android/PunchFactory-perf-matched-{version}-20261213b.apk'
 manifest=json.loads(apk.with_suffix('.json').read_text());assert sha(apk)==manifest['apk_sha256']
 install_log=[]
 adb('shell','am','force-stop',PKG)
 if installed!=version:
  # The device identity was checked above. Only this task AVD's disposable app is removed.
  install_log.append(adb('uninstall',PKG,check=False))
  install_log.append(adb('install',apk,timeout=180))
  installed=version
 else:
  install_log.append(shell('pm','clear',PKG))
  assert 'Success' in install_log[-1]
 (folder/'install.log').write_text('\n'.join(install_log),encoding='utf-8')
 adb('logcat','-c')
 launch_time=time.monotonic()
 shell('am','start','-W','-n',PKG+'/com.godot.game.GodotAppLauncher')
 pid=''
 for _ in range(20):
  pid=shell('pidof',PKG,check=False).strip()
  if pid.isdigit():break
  time.sleep(.5)
 assert pid.isdigit(),'App process did not appear after launch'
 deadline=time.monotonic()+60;ready=None
 while time.monotonic()<deadline:
  log=adb('logcat','-d',f'--pid={pid}')
  if any(s in log for s in ['SCRIPT ERROR','Parse Error']):raise RuntimeError(log[-3000:])
  matches=re.findall(r'PFM_READY:([^\r\n]+)',log)
  if matches:ready=json.loads(matches[-1]);break
  time.sleep(1)
 assert ready is not None,'Probe menu did not initialize'
 guest_snapshot(folder/'guest-before.json')
 # Same minimum startup interval for every fresh process. No build runs during tests.
 time.sleep(max(0,15-(time.monotonic()-launch_time)))
 x,y=ready['buttons'][kind];tap_begin=time.monotonic()
 shell('input','tap',str(round(x)),str(round(y)))
 start_detected=None;start_data=None
 deadline=time.monotonic()+100
 while time.monotonic()<deadline:
  log=adb('logcat','-d',f'--pid={pid}')
  matches=re.findall(r'PFM_START:([^\r\n]+)',log)
  if matches and start_detected is None:
   start_detected=time.monotonic();start_data=json.loads(matches[-1]);print(label,'10s warmup + 30s sample',flush=True)
  if any(s in log for s in ['SCRIPT ERROR','Parse Error']):raise RuntimeError(log[-3000:])
  if 'PFM_DONE' in log:break
  if shell('pidof',PKG,check=False).strip()!=pid:raise RuntimeError('Process exited before complete evidence')
  time.sleep(2)
 else:raise RuntimeError('Probe measurement timeout')
 (folder/'logcat.log').write_text(log,encoding='utf-8')
 assert start_data and start_data['kind']==kind
 guest_snapshot(folder/'guest-after.json')
 (folder/'system.log').write_text(adb('logcat','-d'),encoding='utf-8')
 parts=defaultdict(dict);data={}
 for name,offset,fragment in re.findall(r'PFM_PART:(\w+):(\d+):([^\r\n]+)',log):parts[name][int(offset)]=fragment
 for name,length in re.findall(r'PFM_END:(\w+):(\d+)',log):
  pieces=parts[name];text=''.join(pieces[k] for k in sorted(pieces))
  assert sorted(pieces)==list(range(0,int(length),600)) and len(text)==int(length),'Missing transport chunk'
  data[name]=json.loads(text)
 assert set(data)=={'metrics','inputs','events','frame_starts_us','intervals_ms'}
 m=data['metrics'];v=data['intervals_ms'];assert m['valid'] and not m['trace_truncated'] and not m['engine_debug_build'],m
 assert len(v)==len(data['frame_starts_us'])==m['frames']
 assert abs(len(v)*1000/sum(v)-m['average_fps'])<.00001
 assert 29.9<=m['sampling_seconds']<=30.2 and m['warmup_seconds']==10
 assert m['pixels']==[1080,2400] and m['density_dpi']==360
 costs=defaultdict(list)
 for begin,end,name in data['events']:
  if begin>=10000000:costs[name].append((end-begin)/1000)
 data['span_summary']={name:{'calls':len(values),'median_wall_ms':statistics.median(values),'max_wall_ms':max(values)} for name,values in costs.items()}
 data['long_frame_correlations']=[{'frame_start_us':begin,'interval_ms':ms,'overlapping_spans':[{'event':name,'span_wall_ms':(b-a)/1000} for a,b,name in data['events'] if a<begin+ms*1000 and b>=begin]} for begin,ms in zip(data['frame_starts_us'],v) if ms>33.3]
 # Guest Unix clock and host clock may differ. Bound sample using tap and first observed start.
 # Conservative interior is definitely inside [10,40] even with <=2s log polling latency.
 lower=start_detected+10;upper=tap_begin+40
 host=[row for row in monitor.rows if lower<=row['host_monotonic_s']<=upper]
 assert len(host)>=24
 data['host_samples']=host
 data['host_sample_alignment']={'tap_begin_host_monotonic_s':tap_begin,'start_first_observed_host_monotonic_s':start_detected,'probe_start':start_data,'selection':'Conservative interior [first observed start + 10s, tap sent + 40s]; avoids assuming guest/host wall clocks agree. All monitor rows separately retained.'}
 data['host_summary']={key:distribution([row[key] for row in host if key in row and row[key] is not None]) for key in ['cpu_percent_all_logical_processors','available_physical_mib','gpu_percent','gpu_pstate','gpu_graphics_clock_mhz','monitor_query_ms']}
 data['artifact_identity']=manifest
 data['launch']={'pid':pid,'fresh_task_app_data':True,'real_player_save_accessed':False,'schema':ready['schema'],'tap':[round(x),round(y)],'render_log':[s for s in log.splitlines() if 'OpenGL API' in s]}
 write(folder/'result.json',data)
 print(label,round(m['average_fps'],3),'FPS; p95',round(m['p95_ms'],3),'ms; valid inputs',len(data['inputs']),flush=True)
 adb('shell','am','force-stop',PKG)
 return installed,data

def main():
 parser=argparse.ArgumentParser();parser.add_argument('--round',type=int,choices=[1,2],default=1);args=parser.parse_args()
 assert 'PunchFactory_Phase1' in adb('emu','avd','name')
 assert shell('getprop','sys.boot_completed').strip()=='1','AVD must finish boot before a round is created'
 out=BASE/f'round-{args.round}';out.mkdir(exist_ok=False)
 shell('wm','size','1080x2400');shell('wm','density','360');adb('logcat','-G','16M')
 monitor=HostMonitor();monitor.start();rows=[];installed=None
 try:
  environment=collect_environment(out,monitor)
  sequence=[('rc1','control'),('rc2','control'),('rc1','common'),('rc2','common'),('rc2','helpers'),('rc2','control')]
  for index,(version,kind) in enumerate(sequence,1):
   installed,data=run_case(out,index,version,kind,monitor,installed);rows.append(data)
  assert shell('cat','/proc/sys/kernel/random/boot_id').strip()==environment['boot_id']
  a,b=rows[2],rows[3]
  for key in ['state','state_key','level_signature','solution','settings']:assert a['metrics']['initial'][key]==b['metrics']['initial'][key],key
  matched_keys=['slot','scheduled_us','action','move','accepted','state_before','state_after','history_before']
  assert [{k:r.get(k) for k in matched_keys} for r in a['inputs']]==[{k:r.get(k) for k in matched_keys} for r in b['inputs']]
  assert all(r['accepted'] for r in a['inputs']+b['inputs'])
  assert a['artifact_identity']['probe_sha256']==b['artifact_identity']['probe_sha256']
  result={'status':'PASS','round':args.round,'same_avd_boot':environment['boot_id'],'matched_common_inputs':24,'matched_common_cuts':21,'matched_common_restarts':3,'common_helpers':0,'cases':[{'version':r['metrics']['version'],'scenario':r['metrics']['scenario'],'fps':r['metrics']['average_fps'],'p95_ms':r['metrics']['p95_ms'],'host':r['host_summary']} for r in rows],
   'common_rc2_minus_rc1':{'fps':b['metrics']['average_fps']-a['metrics']['average_fps'],'p95_ms':b['metrics']['p95_ms']-a['metrics']['p95_ms']},'note':'All valid windows retained; wall spans overlap and are not CPU-time totals. Single pair alone does not establish repeatability or causal attribution.'}
  write(out/'summary.json',result)
 except Exception as error:
  write(out/'INCOMPLETE.json',{'error':str(error),'completed_windows':len(rows),'status':'INCOMPLETE','all_prior_results_retained':True})
  (out/'failure-system.log').write_text(adb('logcat','-d',check=False),encoding='utf-8')
  raise
 finally:
  monitor.stop();write(out/'host-timeseries.json',monitor.rows)
if __name__=='__main__':main()
