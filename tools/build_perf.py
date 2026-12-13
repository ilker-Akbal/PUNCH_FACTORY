"""Create a measured release export in a separate checkout; no runtime menu hooks."""
import argparse, pathlib, shutil, subprocess, json, hashlib, os, re
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();group=p.add_mutually_exclusive_group();group.add_argument('--baseline',action='store_true');group.add_argument('--low',action='store_true');group.add_argument('--control',action='store_true');args=p.parse_args()
source=ROOT/'tests/fixtures/v0.4.0/source' if args.baseline else ROOT
name='baseline' if args.baseline else ('final-low' if args.low else ('final-control' if args.control else 'final'))
dest=ROOT/'.local'/('perf-'+name);dest.mkdir(parents=True,exist_ok=True)
for folder in ['scripts','scenes','data','assets']:
    shutil.copytree(source/folder,dest/folder,dirs_exist_ok=True)
for file in ['project.godot','export_presets.cfg']:
    shutil.copy2(source/file,dest/file)
shutil.copy2(ROOT/'tools'/('benchmark_control.gd' if args.control else 'benchmark_probe.gd'),dest/'benchmark_probe.gd')
shutil.copy2(ROOT/'tests/fixtures/v0.4.0/reference.json',dest/'benchmark_profile.json')
project=(dest/'project.godot').read_text(encoding='utf-8')
project+='\n[autoload]\nBenchmark="*res://benchmark_probe.gd"\n[benchmark]\nlow_effects='+str(args.low).lower()+'\n'
(dest/'project.godot').write_text(project,encoding='utf-8')
cfg=(dest/'export_presets.cfg').read_text(encoding='utf-8').replace('include_filter="data/*.json,assets/*.txt"','include_filter="data/*.json,assets/*.txt,benchmark_profile.json"')
settings=next((pathlib.Path(os.environ['APPDATA'])/'Godot').glob('editor_settings-4*.tres')).read_text(encoding='utf-8')
for source_key,target_key in [('debug_keystore','release'),('debug_keystore_user','release_user'),('debug_keystore_pass','release_password')]:
    match=re.search(r'^export/android/'+source_key+r' = (.+)$',settings,re.M)
    if not match and source_key=='debug_keystore':raise SystemExit('Missing local test keystore path')
    value=match.group(1).strip() if match else json.dumps('androiddebugkey' if source_key.endswith('_user') else 'android')
    cfg+='\nkeystore/'+target_key+'='+value+'\n'
(dest/'export_presets.cfg').write_text(cfg,encoding='utf-8')
godot=r'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
apk=ROOT/'build/android'/('PunchFactory-perf-'+name+'.apk' if args.baseline or args.low or args.control else 'PunchFactory-perf.apk')
log=ROOT/'build/logs'/('perf-export-'+name+'.log')
with log.open('w',encoding='utf-8') as stream:
    subprocess.run([godot,'--headless','--path',str(dest),'--editor','--import'],stdout=stream,stderr=subprocess.STDOUT,check=True)
    subprocess.run([godot,'--headless','--path',str(dest),'--export-release','Android',str(apk)],stdout=stream,stderr=subprocess.STDOUT,check=True)
text=log.read_text(encoding='utf-8')
if any(x in text for x in ['SCRIPT ERROR','Parse Error','ERROR:']):raise SystemExit('Export error: '+str(log))
(apk.with_suffix('.json')).write_text(json.dumps({'export_type':'release','baseline':args.baseline,'low_effects':args.low,'apk_sha256':hashlib.sha256(apk.read_bytes()).hexdigest(),'probe_sha256':hashlib.sha256((dest/'benchmark_probe.gd').read_bytes()).hexdigest(),'source':str(source),'isolated_copy':str(dest),'runtime_sources':{str(f.relative_to(dest)):hashlib.sha256(f.read_bytes()).hexdigest() for folder in ['scripts','data','scenes'] for f in (dest/folder).rglob('*') if f.is_file() and f.suffix in ['.gd','.json','.tscn']}},indent=2),encoding='utf-8')
print(apk)
