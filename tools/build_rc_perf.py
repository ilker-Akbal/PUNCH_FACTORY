"""One release APK contains control, standard, low and (final) room-look cases."""
import argparse,hashlib,json,os,pathlib,re,shutil,subprocess
from instrument_phase6 import instrument,SPANS
SPANS["scripts/ui/factory_room_view.gd"].update({"_draw_static":"render.static_room_cache", "_prepare_static":"render.prepare_room_cache"})
SPANS["scripts/main.gd"]["_ready"]="cold.app_ready"
SPANS["scripts/services/sound_bank.gd"]["configure"]="audio.configure"
SPANS["scripts/core/rules.gd"]={"is_stuck":"helpers.legal_cut_check"}
SPANS["scripts/core/assists.gd"]={"sync":"helpers.sync", "proof_valid":"helpers.replay_proof"}
SPANS["scripts/services/profile_transactions.gd"]={"assist":"helpers.transaction"}
SPANS["scripts/services/assist_controller.gd"]={"deliver_hint":"helpers.hint_delivery", "show_loss":"helpers.loss_page"}
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--tag',required=True);p.add_argument('--study',choices=['targeted','final'],default='targeted');args=p.parse_args()
if not re.fullmatch(r'[a-z0-9-]+',args.tag):raise SystemExit('Invalid tag')
destination=ROOT/'.local'/('rc-perf-'+args.tag)
if destination.exists():raise SystemExit('Use a fresh tag; existing measurement copies are preserved')
destination.mkdir(parents=True)
for folder in ['scripts','scenes','data','assets']:shutil.copytree(ROOT/folder,destination/folder)
# Reuse the already imported, unchanged assets; the editor still scans scripts
# and imports anything missing in the isolated export copy.
if (ROOT/'.godot/imported').exists():shutil.copytree(ROOT/'.godot/imported',destination/'.godot/imported')
shutil.copytree(ROOT/'android',destination/'android',ignore=shutil.ignore_patterns('.gradle','intermediates','outputs','tmp','assets','assetPacks','reports','generated'))
shutil.copytree(ROOT/'native/android',destination/'native/android')
for filename in ['project.godot','export_presets.cfg']:shutil.copy2(ROOT/filename,destination/filename)
shutil.copy2(ROOT/'tools/phase6_perf_trace.gd',destination/'phase6_perf_trace.gd')
probe=(ROOT/'tools/rc_benchmark_probe.gd').read_text(encoding='utf-8').replace('res://tools/phase6_perf_trace.gd','res://phase6_perf_trace.gd')
(destination/'benchmark_probe.gd').write_text(probe,encoding='utf-8')
profile=ROOT/('build/test-fixtures/phase7/performance.json' if args.study=='final' else 'tests/fixtures/v0.4.0/reference.json')
shutil.copy2(profile,destination/'benchmark_profile.json')
spans=instrument(destination)
project=(destination/'project.godot').read_text(encoding='utf-8')
project+='\n[autoload]\nBenchmark="*res://benchmark_probe.gd"\n[benchmark]\nstudy="'+args.study+'"\n'
(destination/'project.godot').write_text(project,encoding='utf-8')
cfg=(destination/'export_presets.cfg').read_text(encoding='utf-8').replace('include_filter="data/*.json,assets/*.txt"','include_filter="data/*.json,assets/*.txt,benchmark_profile.json"')
settings=next((pathlib.Path(os.environ['APPDATA'])/'Godot').glob('editor_settings-4*.tres')).read_text(encoding='utf-8')
for source_key,target_key in [('debug_keystore','release'),('debug_keystore_user','release_user'),('debug_keystore_pass','release_password')]:
    match=re.search(r'^export/android/'+source_key+r' = (.+)$',settings,re.M)
    if not match and source_key=='debug_keystore':raise SystemExit('Missing local test keystore path')
    value=match.group(1).strip() if match else json.dumps('androiddebugkey' if source_key.endswith('_user') else 'android')
    cfg=cfg.replace('[preset.2]', '\nkeystore/'+target_key+'='+value+'\n\n[preset.2]',1)
(destination/'export_presets.cfg').write_text(cfg,encoding='utf-8')
apk=ROOT/'build/android'/('PunchFactory-perf-rc-'+args.tag+'.apk')
log=ROOT/'build/logs'/('rc-perf-export-'+args.tag+'.log')
godot=os.environ.get('PF_GODOT',r'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe')
with log.open('w',encoding='utf-8') as stream:
    subprocess.run([godot,'--headless','--path',str(destination),'--editor','--import','--quit'],stdout=stream,stderr=subprocess.STDOUT,check=True)
    subprocess.run([godot,'--headless','--path',str(destination),'--export-release','Android',str(apk)],stdout=stream,stderr=subprocess.STDOUT,check=True)
output=log.read_text(encoding='utf-8')
if any(value in output for value in ['SCRIPT ERROR','Parse Error','ERROR:']):raise SystemExit('Export failed; see '+str(log))
manifest={'export_type':'release','signing':'local development test key','study':args.study,'apk_sha256':hashlib.sha256(apk.read_bytes()).hexdigest(),
          'probe_sha256':hashlib.sha256((destination/'benchmark_probe.gd').read_bytes()).hexdigest(),
          'trace_sha256':hashlib.sha256((destination/'phase6_perf_trace.gd').read_bytes()).hexdigest(),
          'profile_sha256':hashlib.sha256(profile.read_bytes()).hexdigest(),'profile_source':str(profile),
          'sdk_versions':{'billing':'9.2.1','ads':'25.5.0','ump':'4.0.0'},'runtime_sources':{str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest() for folder in ['scripts','scenes','data'] for f in (ROOT/folder).rglob('*') if f.suffix in ['.gd','.json','.tscn']},
          'instrumentation':spans,'isolated_copy':str(destination)}
apk.with_suffix('.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print(apk)
