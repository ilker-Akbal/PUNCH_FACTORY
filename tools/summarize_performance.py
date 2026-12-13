"""Derive a compact raw comparison only from complete, matched release runs."""
from pathlib import Path
import hashlib,json
ROOT=Path(__file__).resolve().parents[1]
runs={'baseline':'baseline-0.4.0-v4','final':'final-0.5.0-v7','low':'low-0.5.0-v5'}
rows=[];probes=set();profiles=set();configs=set();render_settings=set();devices=set()
for kind,tag in runs.items():
 for height in ([2400] if kind=='low' else [1920,2400]):
  p=json.loads((ROOT/'build/performance'/tag/f'{height}.json').read_text())
  env=p['environment'];export=env['export_manifest']
  probes.add(export['probe_sha256']);profiles.add(env['initial_profile_sha256']);configs.add(env['avd_config'])
  gpu_lines=[line[line.index('OpenGL API'):] for line in env['render_log'] if 'OpenGL API' in line]
  assert len(gpu_lines)==1 and 'NVIDIA GeForce RTX 3050' in gpu_lines[0]
  devices.add((env['serial'],env['android'],env['abi'],env['gpu_mode'],gpu_lines[0]))
  assert env['apk_sha256']==hashlib.sha256(Path(env['apk']).read_bytes()).hexdigest()
  for metric in p['metrics']:
   assert not metric['engine_debug_build'] and metric['export']=='release'
   assert 29.9<=metric['sampling_seconds']<=31 and metric['warmup_seconds']==10
   assert metric['screen_pixels']==[1080,height] and metric['dpi']==360
   assert metric['low_effects']==(kind=='low')
   render_settings.add((metric['engine'],metric['renderer'],metric['vsync'],metric['fps_cap']))
   row={k:metric[k] for k in ['scenario','average_fps','median_ms','p95_ms','p99_ms','over_33_3ms','over_50ms','frames','sampling_seconds','accepted_cuts','draw_calls']}
   row.update(run=kind,source=str(Path(tag)/f'{height}.json'),apk_sha256=env['apk_sha256'],pixels=[1080,height],target_average_pass=metric['average_fps']>=58,target_p95_pass=metric['p95_ms']<=20)
   rows.append(row)
assert len(probes)==len(profiles)==len(configs)==len(render_settings)==len(devices)==1
controls=[]
for tag in ['control-0.5.0','control-0.5.0-v2','control-0.5.0-v3','control-0.5.0-v4']:
 p=json.loads((ROOT/'build/performance'/tag/'2400.json').read_text())
 metric=p['metrics'][0]
 controls.append({'source':str(Path(tag)/'2400.json'),**{k:metric[k] for k in ['average_fps','median_ms','p95_ms','p99_ms','over_33_3ms','over_50ms','frames']}})
result={'measurement':'Android AVD + host GPU; monotonic engine process-start frame intervals','warmup_seconds':10,'sample_seconds':30,'same_probe_profile_avd':True,'verified_render_settings':list(render_settings)[0],'verified_device':list(devices)[0],'cpu_execution_ms':None,'gpu_ms':None,'presentation_ms':None,'rows':rows,'static_controls':controls,'environment_context':{'method':'The primary baseline, final and low runs were repeated sequentially after restarting only the task AVD with identical host GPU options. Static control v3 precedes this sequence and v4 follows it. No host power/GPU configuration or unrelated process was changed.','prior_slow_run':'final-0.5.0-v6','prior_slow_run_note':'Retained as an observed result: 32.66-36.63 FPS; a subsequent static control v2 also slowed to 14.61 FPS. This does not identify a specific host cause or make the slower observations invalid.','aborted_low_run':'low-0.5.0-v4: startup exceeded 45 seconds before sampling; no metrics produced.'}}
(ROOT/'build/performance/comparison-0.5.0.json').write_text(json.dumps(result,indent=2))
for r in rows:
 print(r['run'],r['pixels'][1],r['scenario'],'FPS %.2f / median %.2f / p95 %.2f / p99 %.2f / >33.3 %d / >50 %d'%(r['average_fps'],r['median_ms'],r['p95_ms'],r['p99_ms'],r['over_33_3ms'],r['over_50ms']))
