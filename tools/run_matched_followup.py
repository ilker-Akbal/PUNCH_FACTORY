"""The sole optional extra round: unchanged archived controls and reverse-order common pair."""
import json,re,time
from collections import defaultdict
from run_matched_perf import (ROOT,BASE,PKG,HostMonitor,adb,shell,sha,write,
 distribution,guest_snapshot,collect_environment,run_case)

def archived_control(out,index,version,monitor):
 tag='rc1-final-audio' if version=='rc1' else 'rc2-final-scroll'
 folder=out/f'{index:02d}-{version}-archived-control';folder.mkdir(exist_ok=False)
 apk=ROOT/f'build/android/PunchFactory-perf-rc-{tag}.apk'
 manifest=json.loads(apk.with_suffix('.json').read_text());assert sha(apk)==manifest['apk_sha256']
 shell('am','force-stop',PKG)
 removed=adb('uninstall',PKG,check=False);installed=adb('install',apk,timeout=180)
 (folder/'install.log').write_text(removed+'\n'+installed,encoding='utf-8')
 # This archived probe auto-starts. Global memory before launch is queried without an app PSS request.
 write(folder/'guest-before.json',{'memory':shell('cat','/proc/meminfo'),'uptime':shell('cat','/proc/uptime')})
 adb('logcat','-c');launch=time.monotonic()
 shell('am','start','-W','-n',PKG+'/com.godot.game.GodotAppLauncher')
 pid=''
 for _ in range(20):
  pid=shell('pidof',PKG,check=False).strip()
  if pid.isdigit():break
  time.sleep(.5)
 assert pid.isdigit()
 deadline=time.monotonic()+105;observed=None;previous_poll=launch;start_bounds=None
 while time.monotonic()<deadline:
  log=adb('logcat','-d',f'--pid={pid}');poll=time.monotonic()
  if 'PF7_START:control-before' in log and observed is None:
   observed=poll;start_bounds=(previous_poll,poll)
   print(folder.name,'unchanged archived APK; 10s warmup + 30s sample',flush=True)
  if any(s in log for s in ['SCRIPT ERROR','Parse Error']):raise RuntimeError(log[-3000:])
  if 'PF7_END:0:intervals_ms:' in log:break
  assert shell('pidof',PKG,check=False).strip()==pid
  previous_poll=poll;time.sleep(2)
 else:raise RuntimeError('Archived control timeout')
 # Stop before the archived full matrix can be run. At most a next-case setup may already have begun.
 shell('am','force-stop',PKG)
 guest_snapshot(folder/'guest-after-stop.json')
 (folder/'logcat.log').write_text(log,encoding='utf-8')
 (folder/'system.log').write_text(adb('logcat','-d'),encoding='utf-8')
 parts=defaultdict(dict);data={}
 for name,offset,fragment in re.findall(r'PF7_PART:0:(\w+):(\d+):([^\r\n]+)',log):parts[name][int(offset)]=fragment
 for name,length in re.findall(r'PF7_END:0:(\w+):(\d+)',log):
  pieces=parts[name];encoded=''.join(pieces[k] for k in sorted(pieces))
  assert sorted(pieces)==list(range(0,int(length),600)) and len(encoded)==int(length)
  data[name]=json.loads(encoded)
 assert set(data)=={'metrics','inputs','events','frame_starts_us','intervals_ms'}
 m=data['metrics'];v=data['intervals_ms']
 assert m['scenario']=='control-before' and not m['engine_debug_build'] and not m['trace_truncated']
 assert m['version']=='1.0.0-'+version and m['pixels']==[1080,2400]
 assert len(v)==m['frames'] and 29.9<=sum(v)/1000<=30.2
 assert abs(len(v)*1000/sum(v)-m['average_fps'])<.00001
 assert not data['inputs']
 lower=start_bounds[1]+10;upper=start_bounds[0]+40
 host=[r for r in monitor.rows if lower<=r['host_monotonic_s']<=upper]
 assert len(host)>=23
 data['host_samples']=host
 data['host_sample_alignment']={'start_bounds_monotonic_s':start_bounds,'selection':'Conservative sample interior using consecutive log polls around PF7_START; guest/host clock equality is not assumed.'}
 data['host_summary']={k:distribution([r[k] for r in host if k in r and r[k] is not None]) for k in ['cpu_percent_all_logical_processors','available_physical_mib','gpu_percent','gpu_graphics_clock_mhz','gpu_pstate']}
 data['artifact_identity']=manifest
 data['scope']='Exactly the original archived APK/probe/profile, with original factory prewarm; only first static control collected. Release RC1 receives schema5 fixture; RC2 migrates its original schema5 fixture normally. Task app uninstalled on each version change.'
 data['unmeasured_next_case_started_before_stop']='PF7_START:puzzle' in log
 data['render_log']=[s for s in log.splitlines() if 'OpenGL API' in s]
 write(folder/'result.json',data)
 print(folder.name,round(m['average_fps'],3),'FPS; p95',round(m['p95_ms'],3),'ms',flush=True)
 return data

def main():
 first=json.loads((BASE/'round-1/summary.json').read_text());assert first['status']=='PASS'
 out=BASE/'round-2';out.mkdir(exist_ok=False)
 monitor=HostMonitor();monitor.start();rows=[]
 try:
  env=collect_environment(out,monitor)
  assert env['boot_id']==first['same_avd_boot']
  for index,version in [(1,'rc1'),(2,'rc2')]:rows.append(archived_control(out,index,version,monitor))
  installed=None
  for index,version,kind in [(3,'rc2','common'),(4,'rc1','common'),(5,'rc2','control')]:
   installed,data=run_case(out,index,version,kind,monitor,installed);rows.append(data)
  assert shell('cat','/proc/sys/kernel/random/boot_id').strip()==first['same_avd_boot']
  b,a=rows[2:4]
  keys=['slot','scheduled_us','action','move','accepted','state_before','state_after','history_before']
  assert [{k:r.get(k) for k in keys} for r in a['inputs']]==[{k:r.get(k) for k in keys} for r in b['inputs']]
  for key in ['state','state_key','level_signature','solution','settings']:assert a['metrics']['initial'][key]==b['metrics']['initial'][key]
  write(out/'summary.json',{'status':'PASS','round':2,'sole_extra_round':True,'reason':'New controls recovered to 60 FPS but use a different probe from historical data. Original archived controls test whether recovery survives the original probe/prewarm; reversed common pair checks repeatability and order sensitivity. No full matrix rerun.',
   'same_avd_boot':env['boot_id'],'cases':[{'version':r['metrics']['version'],'scenario':r['metrics']['scenario'],'fps':r['metrics']['average_fps'],'p95_ms':r['metrics']['p95_ms']} for r in rows],
   'common_rc2_minus_rc1':{'fps':b['metrics']['average_fps']-a['metrics']['average_fps'],'p95_ms':b['metrics']['p95_ms']-a['metrics']['p95_ms']},'common_inputs_match':True})
 except Exception as error:
  write(out/'INCOMPLETE.json',{'error':str(error),'completed_windows':len(rows),'all_prior_results_retained':True})
  (out/'failure-system.log').write_text(adb('logcat','-d',check=False),encoding='utf-8')
  raise
 finally:
  monitor.stop();write(out/'host-timeseries.json',monitor.rows)
if __name__=='__main__':main()
