"""Summarize recorded evidence without subtracting quantiles or choosing best runs."""
import argparse,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
PERF=ROOT/'build/performance'
p=argparse.ArgumentParser();p.add_argument('--final-tag',default='final-0.6.0-transport2');args=p.parse_args()
def read(relative):return json.loads((PERF/relative).read_text(encoding='utf-8'))
def by_name(data,name):return next(x for x in data['cases'] if x['metrics']['scenario']==name)
def sequence(case,accepted_only=False):
 return [{k:v for k,v in item.items() if k!='sent_us'} for item in case['inputs'] if not accepted_only or item['accepted']]
def summarize(data):
 rows=[]
 for case in data['cases']:
  row=case['metrics'].copy()
  row['input_counts_scope']='Entire40s case, including10s warmup; frame quantiles use30s sampling only'
  row['sample_accepted_cuts']=sum(x['sent_us']>=10000000 and x['accepted'] and x['action'] in ['tap_cut','drag_cut'] for x in case['inputs'])
  row['target_met']=row['average_fps']>=58 and row['p95_ms']<=20
  row['span_summary']=case['span_summary']
  row['long_frames_over50_with_transition']=sum(x['interval_ms']>50 and any(e['event']=='ui.show_factory' for e in x['overlapping_spans']) for x in case['long_frame_correlations'])
  rows.append(row)
 standard=by_name(data,'factory-standard');low=by_name(data,'factory-low')
 return {'apk_sha256':data['environment']['apk_sha256'],'probe_sha256':data['environment']['export_manifest']['probe_sha256'],'profile_sha256':data['environment']['export_manifest']['profile_sha256'],'same_apk_all_cases':data['same_apk_all_cases'],'standard_low_planned_and_accepted_sequences_equal':sequence(standard)==sequence(low),'rows':rows}
before=read('phase6-investigation-before/2400.json');after=read('phase6-investigation-after/2400.json')
finals={str(h):read(f'{args.final_tag}/{h}.json') for h in [1920,2400]}
assert len({d['environment']['apk_sha256'] for d in finals.values()})==1
for d in finals.values():
 assert all(c['metrics']['version']=='0.6.0' for c in d['cases'])
 assert sequence(by_name(d,'factory-standard'))==sequence(by_name(d,'factory-room-looks'))
report={'version':'0.6.0','targets':{'average_fps_minimum':58,'frame_interval_p95_ms_maximum':20},
 'prior_method_audit':'phase6-prior-method-audit.json',
 'targeted_before':summarize(before),'targeted_after':summarize(after),
 'final':{h:summarize(d) for h,d in finals.items()},
 'cross_resolution_accepted_workload_equal':{name:sequence(by_name(finals['1920'],name),True)==sequence(by_name(finals['2400'],name),True) for name in ['puzzle','rush']},
 'method':'10s warmup plus30s monotonic engine process-start intervals. Input schedule, actual send times, accepted sequence and bounded elapsed-call spans retained in raw files. CPU execution/GPU/presentation unmeasured. Nested spans overlap; no causal attribution or control-p95 subtraction.',
 'fix':'At most three factory pages reused for unchanged economy/completion/settings. Hidden decor processing stops; save durability, audio, renderer,650ms lock and Rush rules unchanged.',
 'remaining':'Render-call elapsed spans still overlap factory transitions and long frames. Host/emulator scheduling and render-source costs are not separated; control variation retained. No best-run selection or relaxed threshold.',
 'audio_scope':'Legacy muted test preference retained in every matched case. No audio-first-use cost claim from these windows; normal audio code remains present and its separate technical gate was run.',
 'raw_sources':['phase6-investigation-before/2400.json','phase6-investigation-after/2400.json',f'{args.final_tag}/1920.json',f'{args.final_tag}/2400.json'],
 'retained_incomplete_run':{'directory':'final-0.6.0','reason':'Android log transport lost parts of two2400 cases. No complete2400 result inferred. Both resolutions repeated with post-window pacing; original valid1920 data retained below.','completed_1920':summarize(read('final-0.6.0/1920.json'))}}
report['all_final_game_targets_met']=all(r['target_met'] for d in report['final'].values() for r in d['rows'] if r['kind']!='control')
(PERF/'comparison-0.6.0.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print('All final game targets met:',report['all_final_game_targets_met'])
for height,data in report['final'].items():
 for row in data['rows']:print(height,row['scenario'],round(row['average_fps'],2),round(row['p95_ms'],2),round(row['p99_ms'],2),row['over_50ms'],row['accepted_cuts'])
