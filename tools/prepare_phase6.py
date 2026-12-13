"""Preserve actual Phase 5 sources, packages and measurement identities once."""
import hashlib, json, shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
fixture = ROOT / 'tests/fixtures/v0.5.0'
archive = ROOT / 'build/archive/0.5.0'
if (fixture / 'source-manifest.json').exists():
    raise SystemExit('Refusing to replace the frozen 0.5.0 snapshot')
source = fixture / 'source'
source.mkdir(parents=True, exist_ok=True)
archive.mkdir(parents=True, exist_ok=True)
(fixture / '.gdignore').write_text('')
files = []
for folder in ['scripts', 'scenes', 'data', 'assets']:
    for path in (ROOT / folder).rglob('*'):
        if path.is_file():
            relative = path.relative_to(ROOT)
            target = source / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
            files.append({'path': str(relative), 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()})
for name in ['project.godot', 'export_presets.cfg']:
    shutil.copy2(ROOT / name, source / name)
    files.append({'path': name, 'sha256': hashlib.sha256((ROOT / name).read_bytes()).hexdigest()})
for name in ['build/android/PunchFactory-debug.apk', 'build/PunchFactory-Windows-x64-0.5.0.zip', 'build/package-manifest.json',
             'build/android/PunchFactory-perf.apk', 'build/android/PunchFactory-perf.json',
             'build/android/PunchFactory-perf-final-low.apk', 'build/android/PunchFactory-perf-final-low.json',
             'build/android/PunchFactory-perf-final-control.apk', 'build/android/PunchFactory-perf-final-control.json',
             'tools/benchmark_probe.gd', 'tools/benchmark_control.gd', 'tools/build_perf.py', 'tools/run_benchmarks.py']:
    shutil.copy2(ROOT / name, archive / Path(name).name)
(fixture / 'source-manifest.json').write_text(json.dumps({'version': '0.5.0', 'files': files}, indent=2))
a = json.loads((archive / 'PunchFactory-perf.json').read_text())
b = json.loads((archive / 'PunchFactory-perf-final-low.json').read_text())
comparison = json.loads((ROOT / 'build/performance/comparison-0.5.0.json').read_text())
audit = {'final_apk_sha256': a['apk_sha256'], 'low_apk_sha256': b['apk_sha256'],
         'same_binary': a['apk_sha256'] == b['apk_sha256'], 'same_probe': a['probe_sha256'] == b['probe_sha256'],
         'runtime_differences': [key for key in a['runtime_sources'] if a['runtime_sources'][key] != b['runtime_sources'].get(key)],
         'export_setting_difference': 'benchmark/low_effects is compiled as false versus true in separate project copies',
         'observed_work': [{key: row[key] for key in ['run', 'pixels', 'scenario', 'accepted_cuts']} for row in comparison['rows']],
         'limitation': 'Old probe logs counts, not full sent/accepted schedules. Puzzle accepted workload differs (25/26), Rush counts match (28); exact sequence equivalence is not established.'}
(ROOT / 'build/performance/phase6-prior-method-audit.json').write_text(json.dumps(audit, indent=2))
print('Preserved actual 0.5.0 sources:', len(files), '; packages and prior measurement audit saved.')
