"""Join every valid short window, identities, matched inputs and non-additive traces."""
import hashlib,json,pathlib,re,statistics
ROOT=pathlib.Path(__file__).resolve().parents[1]
BASE=ROOT/'build/performance/rc2-matched-20261213'
def read(p):return json.loads(p.read_text(encoding='utf-8'))
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def write(p,value):p.write_text(json.dumps(value,indent=2),encoding='utf-8')
def median_span(case,label):return case['span_summary'][label]['median_wall_ms']
def memory(path):
 if not path.exists():return None
 d=read(path);s=d.get('app_memory','')
 p=re.search(r'TOTAL PSS:\s+(\d+)',s);r=re.search(r'TOTAL RSS:\s+(\d+)',s)
 return {'pss_kib':int(p[1]) if p else None,'rss_kib':int(r[1]) if r else None,'sampling':'outside frame window; not a peak-memory claim'}

def main():
 records=[];all_cases={}
 for number in [1,2]:
  summary=read(BASE/f'round-{number}/summary.json');assert summary['status']=='PASS'
  for path in sorted((BASE/f'round-{number}').glob('*/result.json')):
   c=read(path);m=c['metrics'];label=f'round-{number}/{path.parent.name}';all_cases[label]=c
   row={'id':label,'raw':str(path.relative_to(ROOT)),'raw_sha256':sha(path),'version':m['version'],'scenario':m['scenario'],'archived_probe':'archived' in label,
    'fps':m['average_fps'],'median_ms':m['median_ms'],'p95_ms':m['p95_ms'],'p99_ms':m['p99_ms'],'warmup_s':10,'sample_s':m['sampling_seconds'],'accepted_inputs':len(c['inputs']),
    'apk_sha256':c['artifact_identity']['apk_sha256'],'probe_sha256':c['artifact_identity']['probe_sha256'],'profile_sha256':c['artifact_identity']['profile_sha256'],
    'host_summary':c['host_summary'],'memory_before':memory(path.parent/'guest-before.json'),'memory_after':memory(path.parent/'guest-after.json')}
   records.append(row)
 assert len(records)==11
 keys=['slot','scheduled_us','action','move','accepted','state_before','state_after','history_before']
 comparisons=[];common_reference=None
 for number,aname,bname in [(1,'03-rc1-common','04-rc2-common'),(2,'04-rc1-common','03-rc2-common')]:
  a=all_cases[f'round-{number}/{aname}'];b=all_cases[f'round-{number}/{bname}']
  inputs=[{k:r.get(k) for k in keys} for r in a['inputs']]
  assert inputs==[{k:r.get(k) for k in keys} for r in b['inputs']]
  assert all(x['accepted'] for x in inputs)
  if common_reference is not None:assert common_reference==inputs
  common_reference=inputs
  spans={label:{'rc1_median_wall_ms':median_span(a,label),'rc2_median_wall_ms':median_span(b,label),'rc2_minus_rc1_ms':median_span(b,label)-median_span(a,label)} for label in ['game.cut_request','profile.save','profile.sanitize','profile.serialize_write','profile.read_verify']}
  long_frames={}
  for name,case in [('rc1',a),('rc2',b)]:
   frames=case['long_frame_correlations']
   long_frames[name]={'over_33_3ms':len(frames),'overlap_profile_save':sum(any(x['event']=='profile.save' for x in f['overlapping_spans']) for f in frames)}
  comparisons.append({'round':number,'order':['rc1','rc2'] if number==1 else ['rc2','rc1'],'same_24_accepted_actions_and_states':True,'fps_delta_rc2_minus_rc1':b['metrics']['average_fps']-a['metrics']['average_fps'],'p95_delta_ms_rc2_minus_rc1':b['metrics']['p95_ms']-a['metrics']['p95_ms'],'spans':spans,'long_frame_correlations':long_frames})
 control_old=read(ROOT/'build/performance/rc2-current-env-rc1-control/control.json')
 rc1now=all_cases['round-2/01-rc1-archived-control']
 rc2now=all_cases['round-2/02-rc2-archived-control']
 rc2old=read(ROOT/'build/performance/rc2-final-scroll/2400.json')
 rc2controls=[c['metrics'] for c in rc2old['cases'] if c['metrics']['kind']=='control']
 assert control_old['apk_sha256']==rc1now['artifact_identity']['apk_sha256']
 assert rc2old['environment']['apk_sha256']==rc2now['artifact_identity']['apk_sha256']
 history={'rc1':{'same_apk_sha256':control_old['apk_sha256'],'historical_fps':control_old['case']['metrics']['average_fps'],'historical_p95_ms':control_old['case']['metrics']['p95_ms'],'now_fps':rc1now['metrics']['average_fps'],'now_p95_ms':rc1now['metrics']['p95_ms']},
  'rc2':{'same_apk_sha256':rc2now['artifact_identity']['apk_sha256'],'historical_controls':[{'fps':c['average_fps'],'p95_ms':c['p95_ms']} for c in rc2controls],'now_fps':rc2now['metrics']['average_fps'],'now_p95_ms':rc2now['metrics']['p95_ms']},
  'inference_limit':'Identical APK/probe control recovery constrains attribution of historical ~40 FPS to RC2 changes. Does not separate host/emulator/driver from common app/SDK startup state, nor quantify a causal percentage. Historical host load was not recorded.'}
 env=read(BASE/'round-1/environment.json');env2=read(BASE/'round-2/environment.json');assert env['boot_id']==env2['boot_id']
 host=[r for c in all_cases.values() for r in c['host_samples']]
 helper=all_cases['round-1/05-rc2-helpers'];assert helper['metrics']['initial']['wallet']==88 and helper['metrics']['final_wallet']==76
 assert len([r for r in helper['inputs'] if r['action']=='paid_hint' and r['accepted']])==4
 assert len([r for r in helper['inputs'] if r['action']=='paid_undo' and r['accepted']])==4
 protected=read(BASE/'protected-before.json');differences=[p for p,h in protected['files'].items() if sha(ROOT/p)!=h]
 differences += [p for p,h in protected['runtime'].items() if sha(ROOT/p)!=h]
 assert not differences,differences
 write(BASE/'protected-after.json',{'status':'PASS','files_checked':len(protected['files']),'runtime_files_checked':len(protected['runtime']),'changes':differences,'player_artifacts_rebuilt':False})
 result={'version':'1.0.0-rc2','client_date':'2026-12-13','scope':'Short API34 1080x2400 clarification; six initial windows and one five-window followup, all valid results retained. No 24-case rerun, app changes, new RC or player package rebuild.',
  'measurement':'10s idle warmup + 30s monotonic engine process intervals; internal production-UI input, not native touch latency or presentation/GPU timing.',
  'environment':{'serial':'emulator-5570','same_boot_id':env['boot_id'],'android':env['properties'],'system_image':'API34 Google APIs x86_64 revision7','configured_ram_mib':1536,'emulator_selected_ram_mib':2560,'guest_memtotal_kib':2534552,'vcpus':2,'vm_acceleration':'WHPX operational, evidenced by boot log and accel-check; CIM firmware flag alone is not the runtime accelerator state.','renderer':all_cases['round-1/01-rc1-control']['metrics']['renderer'],'vsync':'enabled (1), 60.000004 Hz display','engine_max_fps':0,'host_settings_changed':False,'controlled_restarts':0,'initial_cold_boots':1,'configuration_fix':None,
   'host_cpu_percent_range':[min(r['cpu_percent_all_logical_processors'] for r in host if r.get('cpu_percent_all_logical_processors') is not None),max(r['cpu_percent_all_logical_processors'] for r in host if r.get('cpu_percent_all_logical_processors') is not None)],
   'available_host_ram_mib_range':[min(r['available_physical_mib'] for r in host),max(r['available_physical_mib'] for r in host)],'gpu_percent_range':[min(r['gpu_percent'] for r in host if 'gpu_percent' in r),max(r['gpu_percent'] for r in host if 'gpu_percent' in r)],'details':['round-1/environment.json','round-2/environment.json'],'guest_psi':'Permission denied; not claimed measured. /proc/meminfo and app dumpsys PSS/RSS retained outside sample.'},
  'control_scope':env['control_source_audit'],'all_valid_windows':records,'matched_pair_traces':comparisons,'archived_control_recheck':history,
  'paid_helpers':{'cuts':4,'hints':4,'undos':4,'free_restarts':4,'initial_diamonds':88,'final_diamonds':76,'transaction_median_wall_ms':median_span(helper,'helpers.transaction'),'transaction_calls':8,'lock_ms_unchanged':650},
  'historical_helper_medians_ms':[16.182,34.668],'nested_span_warning':'Elapsed wall spans include scheduling/filesystem latency and nested work. Do not sum parent and child spans or call them exclusive CPU execution time.',
  'interpretation':{'environment':'Original archived RC1 and RC2 controls recover from about 41-44 to 58.7-59.1 FPS with identical APK/probe hashes. In the same current boot, matched gameplay falls to about 53 FPS in both versions and static-control p95 rises to about 28 ms. The earlier 40 FPS cannot be assigned entirely to RC2, but shared application/SDK state is not isolated from host/emulator/driver effects.',
   'application_extra_cost':'Uncertain: RC2 mean FPS is lower by 0.599 and 0.383 in the two pairs, while cut-request median differences reverse (+6.790 ms then -2.728 ms) and save medians converge in the repeat (52.988 vs 52.831 ms). Two sequential pairs under variable conditions do not prove absence or quantify a version-specific regression.',
   'target':'Not consistently met in this short test and not verified for the full application. No best-run-only selection.',
   'action':'No concrete application defect established; no game code, prices, save durability, action lock, Rush clock or visuals changed. No additional sampling planned.'},
  'target':{'fps_at_least':58,'p95_at_most_ms':20,'full_application_verified':False,'all_short_windows_meet_target':all(r['fps']>=58 and r['p95_ms']<=20 for r in records),'scope_limit':'Only one common campaign board, one priced-helper flow and controls; factory, other modes/resolutions and physical devices not revalidated.'},
  'memory_evidence':'memory-evidence.json','normal_packages_and_old_evidence_unchanged':'protected-after.json','setup_attempts_without_samples':['preflight-before-boot','preflight-launch-wait'],'unused_unmeasured_probe_builds':'preparation-history.json'}
 write(BASE/'comparison.json',result)
 print(json.dumps({'windows':[(x['id'],round(x['fps'],3),round(x['p95_ms'],3)) for x in records],'pairs':comparisons,'host':result['environment'],'target':result['target']},indent=2))
if __name__=='__main__':main()
