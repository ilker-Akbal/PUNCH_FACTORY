"""Freeze actual 0.4 sources/artifacts before any Phase 5 runtime edits."""
import hashlib, json, shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
snapshot=ROOT/'tests/fixtures/v0.4.0/source'
archive=ROOT/'build/archive/0.4.0'
snapshot.mkdir(parents=True,exist_ok=True); archive.mkdir(parents=True,exist_ok=True)
if (snapshot.parent/'source-manifest.json').exists():
    raise SystemExit('Frozen snapshot already exists; refusing to replace it.')
files=[]
for name in ['scripts','scenes','data','assets']:
    for p in (ROOT/name).rglob('*'):
        if p.is_file() and not p.name.endswith('.import'):
            rel=p.relative_to(ROOT); dest=snapshot/rel
            dest.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(p,dest)
            files.append({'path':str(rel),'sha256':hashlib.sha256(p.read_bytes()).hexdigest()})
for name in ['project.godot','export_presets.cfg']:
    shutil.copy2(ROOT/name,snapshot/name)
    files.append({'path':name,'sha256':hashlib.sha256((ROOT/name).read_bytes()).hexdigest()})
for name in ['build/android/PunchFactory-debug.apk','build/PunchFactory-Windows-x64-0.4.0.zip','build/package-manifest.json']:
    shutil.copy2(ROOT/name,archive/Path(name).name)
shutil.copytree(ROOT/'build/test-fixtures/phase4',snapshot.parent/'profiles',dirs_exist_ok=True)
(snapshot.parent/'source-manifest.json').write_text(json.dumps({'version':'0.4.0','files':files},indent=2),encoding='utf-8')
print('Frozen actual 0.4.0:',len(files),'sources and original packages')
