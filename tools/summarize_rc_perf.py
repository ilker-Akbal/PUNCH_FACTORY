"""Summarize elapsed frame/span evidence without turning correlation into CPU cost."""
from pathlib import Path
import json,statistics,argparse
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser();parser.add_argument('--tag',default='rc2-final-scroll');args=parser.parse_args()
current=ROOT/'build/performance'/args.tag
rows=[];old=[];cold=[]
for height in [1920,2400]:
 d=json.loads((current/f'{height}.json').read_text())
 for c in d['cases']:
  m=c['metrics'];accepted=sum(bool(x['accepted']) for x in c['inputs'])
  assert m['native_sdk_present'] and m['version']=='1.0.0-rc2'
  if m['kind']!='control':assert accepted>0
  rows.append({'pixels':[1080,height],'scenario':m['scenario'],'average_fps':m['average_fps'],'p95_ms':m['p95_ms'],'p99_ms':m['p99_ms'],'target_pass':m['average_fps']>=58 and m['p95_ms']<=20,'accepted_inputs':accepted,'sent_inputs':m['sent_inputs'],'accepted_cuts':m['accepted_cuts'],'sound':m['settings']['sound'],'effects':m['effects'],'premium_equipped':m['premium_equipped'],'earned_looks':m['room_looks'],'native_sdk_present':m['native_sdk_present'],'sdk_state':m.get('sdk_state',{}),'span_summary':c['span_summary']})
 cold.append({'pixels':[1080,height],**d['cold_trace'],'scope':'From measurement autoload enter_tree through main ready and first requested sound/room frames. Not OS process-start latency or a guaranteed cold filesystem cache. No CPU/GPU attribution.'})
 b=json.loads((ROOT/'build/performance/rc1-audio-fixed'/f'{height}.json').read_text())
 for c in b['cases']:
  m=c['metrics'];old.append({'pixels':[1080,height],'scenario':m['scenario'],'average_fps':m['average_fps'],'p95_ms':m['p95_ms'],'p99_ms':m['p99_ms'],'span_summary':c['span_summary']})
result={'version':'1.0.0-rc1','target':{'average_fps_min':58,'p95_ms_max':20},'target_complete':all(x['target_pass'] for x in rows),'environment':'API34 task AVD emulator-5570, host GPU, no-window/no-audio; actual app sound processing on/off is measured, no listening claim','method':'One bounded final run per resolution, ten cases in the same SDK-enabled release APK; 10s warmup +30s sample; raw controls retained','configuration':'Official test ad configuration; Billing public key/store registration absent; real native singleton present; no ad intentionally shown in sample windows','rc':rows,'phase6_reference':old,'cold':cold,'targeted_diagnosis':{'save_roles_before':['verify new profile.tmp bytes/document','validate previous primary before backup','verify copied bak.tmp before backup rename','re-read the just-verified and successfully renamed .bak after primary commit'],'change':'Skip only the fourth identical backup read on the healthy-primary path; keep temporary byte verification, old primary validation, backup tmp verification, atomic backup/primary rename order and missing/corrupt-primary recovery checks. Steady three reads are asserted by production SaveStore tests.','static_room':'Original vector/text commands render once into a 2x SubViewport texture; moving objects remain separate. A cached page draws its texture instead of reissuing its static vector scene.','limits':'Elapsed spans include scheduling/waits. Nested spans are not summed; control p95 is not subtracted. SDK/profile/sound changes mean historical comparison is descriptive, not an isolated causal CPU experiment.'},'source':'raw JSON contains APK, profile, probe, trace, source identities, frame intervals, accepted input streams and SDK presence.'}
result['version']='1.0.0-rc2'
result['method']='Same release APK, twelve scenarios per resolution,10s warmup +30s sample. Puzzle with and without hints, real priced loss undo/restart, sound on/off, factory effects and raw render controls.'
result['rc1_reference']=result.pop('phase6_reference')
result['targeted_diagnosis']={'change':'One bounded legal-cut scan only when logical active state changes; cached failure flag for UI refresh. Full path replay and atomic helper receipt commit run on deliverable hints. No per-frame solver or free test costs.','limits':'One run per resolution. Historical APK comparisons are descriptive, not isolated causal experiments. Elapsed spans overlap and include scheduling; no CPU/GPU attribution or p95 subtraction.'}
result['helper_comparison']=[]
for height in [1920,2400]:
 by={r['scenario']:r for r in rows if r['pixels'][1]==height}
 result['helper_comparison'].append({'pixels':[1080,height],'puzzle_with_hints':by['puzzle'],'puzzle_without_hints':by['puzzle-no-helpers'],'loss_undo_restart':by['loss-undo-restart']})
result['helper_price_and_scan_evidence']=[]
for height in [1920,2400]:
 d=json.loads((current/f'{height}.json').read_text())
 by={c['metrics']['scenario']:c for c in d['cases']}
 helper=by['loss-undo-restart']
 undos=[i for i in helper['inputs'] if i['action']=='loss_undo']
 restarts=[i for i in helper['inputs'] if i['action']=='free_restart']
 assert undos and all(i['accepted'] and i['was_loss'] and i['wallet_before']-i['wallet_after']==1 for i in undos)
 assert restarts and all(i['accepted'] and i['wallet_before']==i['wallet_after'] for i in restarts)
 result['helper_price_and_scan_evidence'].append({'pixels':[1080,height],'real_priced_loss_undos':len(undos),'free_restarts':len(restarts),'costs_modified_for_test':False,'sample_windows':{name:{'frames':by[name]['metrics']['frames'],'legal_scans':by[name]['span_summary']['helpers.legal_cut_check'],'helper_spans':{k:v for k,v in by[name]['span_summary'].items() if k.startswith('helpers.')}} for name in ['puzzle','puzzle-no-helpers','loss-undo-restart']},'count_scope':'Undo/restart input counts include warmup; span and frame summaries are the30s sample only.'})
reference=ROOT/'build/performance/rc2-current-env-rc1-control/control.json'
if reference.exists():
 d=json.loads(reference.read_text());m=d['case']['metrics']
 assert m['version']=='1.0.0-rc1' and m['scenario']=='control-before'
 result['current_environment_rc1_control']={'path':str(reference.relative_to(ROOT)),'apk_sha256':d['apk_sha256'],'pixels':d['pixels'],'average_fps':m['average_fps'],'p95_ms':m['p95_ms'],'scope':d['scope'],'interpretation':'Archived RC1 also has a low static-control frame rate in the current environment. The historical high frame rates are not directly comparable to this run; this does not prove zero RC2 overhead or satisfy the target.'}
(ROOT/'build/performance/comparison-1.0.0-rc2.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
for r in rows:print(r['pixels'][1],r['scenario'],round(r['average_fps'],2),round(r['p95_ms'],2),'PASS' if r['target_pass'] else 'OPEN')
