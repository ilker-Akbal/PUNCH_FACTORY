"""Two identical probes over hash-verified RC1/RC2 sources; never player exports."""
import argparse,hashlib,json,os,pathlib,re,shutil,subprocess
from instrument_phase6 import SPANS,instrument
ROOT=pathlib.Path(__file__).resolve().parents[1]
OUT=ROOT/'build/performance/rc2-matched-20261213'
GODOT=r'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe'
parser=argparse.ArgumentParser();parser.add_argument('--revision',default='20261213b');args=parser.parse_args()
assert re.fullmatch(r'[a-z0-9]+',args.revision)
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def runtime(root): return {str(p.relative_to(root)):sha(p) for d in ['scripts','scenes','data'] for p in (root/d).rglob('*') if p.suffix in ['.gd','.json','.tscn']}
protected=['project.godot','build/package-manifest.json','build/android/PunchFactory-debug.apk','build/android/PunchFactory-1.0.0-rc2-development.aab','build/windows/PunchFactory.exe','build/windows/PunchFactory.pck','build/PunchFactory-Windows-x64-1.0.0-rc2.zip']
protected += [str(p.relative_to(ROOT)) for p in (ROOT/'build/performance').rglob('*') if p.is_file() and OUT not in p.parents]
snapshot={p:sha(ROOT/p) for p in protected if (ROOT/p).exists()}
if not (OUT/'protected-before.json').exists():
 (OUT/'protected-before.json').write_text(json.dumps({'files':snapshot,'runtime':runtime(ROOT)},indent=2))
else:
 previous=json.loads((OUT/'protected-before.json').read_text())
 assert all(sha(ROOT/p)==h for p,h in previous['files'].items()) and runtime(ROOT)==previous['runtime']
COMMON={
 'scripts/main.gd':{'_commit_profile':'profile.commit','start_level':'game.start_level'},
 'scripts/ui/game_screen.gd':{'_request':'game.cut_request'},
 'scripts/services/save_store.gd':{'save_profile':'profile.save','_write_document':'profile.serialize_write','_read_document':'profile.read_verify','_sanitize_profile':'profile.sanitize'},
 'scripts/core/rules.gd':{'is_stuck':'helpers.legal_cut_check'},
 'scripts/core/solver.gd':{'step':'hint.search_slice'},
}
for version,old_tag,profile in [('rc1','rc1-final-audio','phase7'),('rc2','rc2-final-scroll','rc2')]:
 source=ROOT/'tests/fixtures/v1.0.0-rc1/source' if version=='rc1' else ROOT
 old=ROOT/'.local'/('rc-perf-'+old_tag)
 prior=json.loads((ROOT/f'build/android/PunchFactory-perf-rc-{old_tag}.json').read_text())
 pristine=runtime(source)
 assert pristine==prior['runtime_sources'],version+' source differs from archived measurement build'
 if version=='rc2':
  frozen=json.loads((ROOT/'build/android/PunchFactory-debug.source.json').read_text())
  assert all(sha(ROOT/p)==h for p,h in frozen['runtime_sources'].items())
 destination=ROOT/'.local'/('matched-'+version+'-'+args.revision)
 destination.mkdir(exist_ok=False)
 for folder in ['scripts','scenes','data']:shutil.copytree(source/folder,destination/folder)
 shutil.copytree(old/'assets',destination/'assets')
 shutil.copytree(ROOT/'.godot/imported',destination/'.godot/imported')
 shutil.copytree(old/'android',destination/'android',ignore=shutil.ignore_patterns('.gradle','intermediates','outputs','tmp','assets','assetPacks','reports','generated'))
 shutil.copytree(old/'native/android',destination/'native/android')
 native=destination/'native/android/PunchFactoryMobile.java'
 assert sha(native)==prior['native_source_sha256']
 assert sha(destination/'android/build/build.gradle')==prior['gradle_source_sha256']
 shutil.copy2(old/'export_presets.cfg',destination/'export_presets.cfg')
 (destination/'project.godot').write_text((source/'project.godot').read_text(encoding='utf-8')+'\n[autoload]\nBenchmark="*res://benchmark_probe.gd"\n',encoding='utf-8')
 shutil.copy2(ROOT/'tools/rc_matched_probe.gd',destination/'benchmark_probe.gd')
 shutil.copy2(ROOT/'tools/phase6_perf_trace.gd',destination/'phase6_perf_trace.gd')
 fixture=ROOT/f'build/test-fixtures/{profile}/performance.json'
 raw=json.loads(json.loads(fixture.read_text())['payload'])
 assert raw['schema_version']==(5 if version=='rc1' else 6)
 shutil.copy2(fixture,destination/'benchmark_profile.json')
 SPANS.clear();SPANS.update({p:m.copy() for p,m in COMMON.items()})
 if version=='rc2':
  SPANS.update({'scripts/core/assists.gd':{'sync':'helpers.sync','proof_valid':'helpers.replay_proof'},'scripts/services/profile_transactions.gd':{'assist':'helpers.transaction'},'scripts/services/assist_controller.gd':{'deliver_hint':'helpers.hint_delivery','undo':'helpers.undo'}})
 spans=instrument(destination)
 apk=ROOT/f'build/android/PunchFactory-perf-matched-{version}-{args.revision}.apk'
 assert not apk.exists()
 log=OUT/f'export-{version}-{args.revision}.log'
 with log.open('w',encoding='utf-8') as stream:
  subprocess.run([GODOT,'--headless','--path',str(destination),'--editor','--import','--quit'],stdout=stream,stderr=subprocess.STDOUT,check=True)
  if any(x in log.read_text(encoding='utf-8') for x in ['SCRIPT ERROR','Parse Error','ERROR:']):raise RuntimeError(str(log))
  subprocess.run([GODOT,'--headless','--path',str(destination),'--export-release','Android',str(apk)],stdout=stream,stderr=subprocess.STDOUT,check=True)
 assert not any(x in log.read_text(encoding='utf-8') for x in ['SCRIPT ERROR','Parse Error','ERROR:']),str(log)
 manifest={'version':version,'export_type':'release','publication_excluded':True,'signing':'local development key','apk':str(apk.relative_to(ROOT)),'apk_sha256':sha(apk),'probe_sha256':sha(destination/'benchmark_probe.gd'),'trace_sha256':sha(destination/'phase6_perf_trace.gd'),'profile_sha256':sha(fixture),'profile_source':str(fixture.relative_to(ROOT)),'schema':raw['schema_version'],'runtime_sources':pristine,'native_source_sha256':sha(native),'gradle_source_sha256':prior['gradle_source_sha256'],'sdk_versions':prior['sdk_versions'],'instrumentation':spans,'isolated_copy':str(destination),'source_reference_apk':f'build/android/PunchFactory-perf-rc-{old_tag}.apk','source_reference_apk_sha256':prior['apk_sha256']}
 apk.with_suffix('.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
 print(version,'measurement APK ready',sha(apk),flush=True)
assert all(sha(ROOT/p)==h for p,h in snapshot.items())
print('Protected prior evidence and player packages unchanged.',flush=True)
