"""Pilot package parity and isolated Windows startup without desktop input."""
import hashlib
import json
import os
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile
from verify_packages import pck_entries, SDK, JAVA, ROOT, run_tool
from build_track_pilot import OUT, APP, PKG, BASE, sha, TITLE, CODE, FEATURE, RETIRED, CIRCUITS, SAVE, CITY, excluded

pck=OUT/'windows'/(APP+'.pck')
apk=OUT/'android'/(APP+'.apk')
info, files=pck_entries(pck)
assert info['engine']==[4,7,2]
sources=json.loads((OUT/'android.json').read_text())['source']
assert json.loads((OUT/'windows.json').read_text())['source']==sources
for path,digest in sources.items():
    assert sha(ROOT/path)==digest,path
for platform in ['windows','android']:
    table=json.loads((OUT/(platform+'.json')).read_text())['files']
    for name,digest in table.items():
        assert sha(OUT/name if name.endswith('.zip') else OUT/platform/name)==digest
assert all(s in files['project.binary'] for s in (TITLE.encode(),FEATURE.encode(),b'gl_compatibility'))
counts={}
with ZipFile(apk) as z:
    assert not z.testzip()
    assert sorted({n.split('/')[1] for n in z.namelist() if n.startswith('lib/')})==['arm64-v8a','x86_64']
    for key in list(files)+[p[7:] for p in z.namelist() if p.startswith('assets/')]:
        assert not any(key.startswith(name) for name in RETIRED)
        assert not key.startswith(('tools/','tests/','build/','.local/','native/'))
        assert not key.endswith(('.p8','.key','.p12','.mobileprovision','.pem','.keystore'))
    assert all(s in z.read('assets/project.binary') for s in (TITLE.encode(), FEATURE.encode(), b'gl_compatibility'))
    for pattern in ('data/*.json','scripts/**/*.gd','scenes/**/*.tscn','assets/audio/*.wav','assets/track/*.png','assets/circuits/*.webp','assets/circuits/*.png')+(('assets/city/*.webp','assets/city_tiles/*.webp') if CITY else ()):
        paths=[p for p in ROOT.glob(pattern) if not excluded(p.relative_to(ROOT))]
        counts[pattern]=len(paths)
        assert paths
        for src in paths:
            key=src.relative_to(ROOT).as_posix()
            if src.suffix=='.json':
                assert files[key]==src.read_bytes()
            else:
                remap=key+('.import' if src.suffix in ['.wav','.png','.webp'] else '.remap')
                assert z.read('assets/'+remap)==files[remap]
                key=re.search(r'path="res://([^"]+)"',files[remap].decode())[1]
            assert z.read('assets/'+key)==files[key],key
assert len(json.loads(files['data/levels.json']))==300
assert len(json.loads(files['data/store_catalog.json'])['consumables'])==6
_,frozen=pck_entries(ROOT/'build/b4/packages/windows/PunchFactory.pck')
for f in ('levels','products','store_catalog','mobile_services','factory_catalog'):
    key='data/'+f+'.json'
    assert files[key]==frozen[key],key
    # Git stores LF for a few CRLF working files. Both packages must match byte-for-byte.
    assert files[key].replace(b'\r\n',b'\n')==subprocess.check_output(['git','show','ed230f6:'+key],cwd=ROOT),key
for item in json.loads(next((ROOT/'build/b4/packages').rglob('packages.json')).read_text())['files']:
    assert sha(ROOT/item['path'])==item['sha256']
if CIRCUITS:
    assert counts['assets/circuits/*.png']==3
    if CITY:
        assert counts['assets/city_tiles/*.webp']==45
        assert counts['assets/city/*.webp']==42 and counts['assets/circuits/*.webp']==10
        assert len(json.loads(files['data/city_rail.json']))==360
        assert all(not k.startswith(('assets/circuits/land_','scripts/ui/circuit_hub.gd')) for k in files)
    else:
        assert counts['assets/circuits/*.webp']==50
        assert len(json.loads(files['data/circuit_paths.json']))==9
        assert all(len(path)==360 for path in json.loads(files['data/circuit_paths.json']))
    for platform in ['windows','android']:
        assert json.loads((OUT/(platform+'.json')).read_text())['profile']==SAVE
    for name,digest in json.loads((BASE/'before.json').read_text()).items():
        if name.startswith(('build/b4/packages/','build/b5/packages/','build/b5-pistler/packages/')): assert sha(ROOT/name)==digest,name
info_apk=run_tool([str(SDK/'aapt.exe'),'dump','badging',str(apk)])
assert f"name='{PKG}' versionCode='{CODE}'" in info_apk
run_tool([str(JAVA),'-jar',str(SDK/'lib/apksigner.jar'),'verify',str(apk)])
sandbox=BASE/'windows-smoke'
assert sandbox.resolve()==sandbox
sandbox.mkdir(exist_ok=True)
with ZipFile(OUT/(APP+'-Windows-x64.zip')) as z:
    assert set(z.namelist())=={APP+'.exe',APP+'.pck','README.txt','LICENSES.md','MOBILE_NOTICES.txt','THIRD_PARTY_NOTICES.txt'}
    for name in z.namelist():
        assert z.read(name)==(pck.parent/name).read_bytes()
        z.extract(name,sandbox)
env=os.environ.copy()
for k in ['APPDATA','LOCALAPPDATA']:
    (sandbox/k).mkdir(exist_ok=True)
    env[k]=str(sandbox/k)
log=BASE/'windows-start.log'
proc=subprocess.run([str(sandbox/(APP+'.exe')),'--headless','--audio-driver','Dummy','--log-file',str(log),'--quit-after','60'],
    cwd=sandbox,env=env,timeout=60,capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW)
stdout=log.read_text('utf8')+(proc.stdout+proc.stderr).decode('utf8','replace')
assert proc.returncode==0 and '4.7.2' in stdout and 'ERROR' not in stdout, 'See windows-start.log'
evidence=dict(pck=info,parity=counts,apk=sha(apk),windows_zip=sha(OUT/(APP+'-Windows-x64.zip')),signature=True,
    build4_packages_unchanged=True,prior_pilot_protected=CIRCUITS,headless_exit=proc.returncode)
(BASE/'parity.json').write_text(json.dumps(evidence,indent=2),encoding='utf8')
print(info,counts,'Windows startup OK')
