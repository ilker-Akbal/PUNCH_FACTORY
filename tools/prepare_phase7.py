"""Freeze the actual 0.6.0 baseline before Phase 7 edits or exports."""
import hashlib,json,shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
fixture=ROOT/'tests/fixtures/v0.6.0'
archive=ROOT/'build/archive/0.6.0'
if (fixture/'source-manifest.json').exists():raise SystemExit('Frozen 0.6.0 snapshot already exists; refusing replacement')
fixture.mkdir(parents=True,exist_ok=True);archive.mkdir(parents=True,exist_ok=True)
(fixture/'.gdignore').write_text('',encoding='utf-8')
files=[]
for folder in ['scripts','scenes','data','assets']:
 for source in (ROOT/folder).rglob('*'):
  if not source.is_file():continue
  relative=source.relative_to(ROOT);target=fixture/'source'/relative
  target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
  files.append({'path':relative.as_posix(),'sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
for name in ['project.godot','export_presets.cfg']:
 shutil.copy2(ROOT/name,fixture/'source'/name)
 files.append({'path':name,'sha256':hashlib.sha256((ROOT/name).read_bytes()).hexdigest()})
paths=['build/android/PunchFactory-debug.apk','build/android/PunchFactory-perf.apk','build/android/PunchFactory-perf.json',
 'build/PunchFactory-Windows-x64-0.6.0.zip','build/package-manifest.json',
 'build/performance/comparison-0.6.0.json','build/test-results/phase6-evidence-audit.json',
 'tools/phase6_benchmark_probe.gd','tools/phase6_perf_trace.gd','tools/instrument_phase6.py','tools/build_phase6_perf.py','tools/run_phase6_perf.py']
packages=[]
for relative in paths:
 source=ROOT/relative;target=archive/source.name
 if target.exists():raise SystemExit('Refusing to replace '+str(target))
 shutil.copy2(source,target)
 packages.append({'source':relative,'archive':str(target.relative_to(ROOT)),'sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
shutil.copytree(ROOT/'build/test-fixtures/phase6',fixture/'profiles')
(fixture/'source-manifest.json').write_text(json.dumps({'version':'0.6.0','files':files,'archive':packages},indent=2),encoding='utf-8')
print('Frozen actual0.6.0 source files:',len(files),'and archive objects:',len(packages))
