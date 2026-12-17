"""Verify the two local 1.0.0 exports, without starting the game or accessing saves."""
import json
import argparse
from pathlib import Path
import re
from zipfile import ZipFile

from verify_packages import SDK, ROOT, JAVA, digest, pck_entries, run_tool


def verify():
    parser=argparse.ArgumentParser()
    parser.add_argument('--out',type=Path,default=Path('build'))
    out = ROOT / parser.parse_args().out
    pck = out / 'windows/PunchFactory.pck'
    exe = pck.with_suffix('.exe')
    apk = out / 'android/PunchFactory-debug.apk'
    win = out / 'PunchFactory-Windows-x64-1.0.0.zip'
    info, files = pck_entries(pck)
    assert info['engine'] == [4, 7, 2]
    assert all(x in files['project.binary'] for x in (b'1.0.0', b'PUNCH FACTORY', b'gl_compatibility'))
    with ZipFile(win) as z:
        assert sorted(z.namelist()) == sorted(['PunchFactory.exe', 'PunchFactory.pck', 'README.txt',
                                               'LICENSES.md', 'MOBILE_NOTICES.txt', 'THIRD_PARTY_NOTICES.txt'])
        for name in z.namelist():
            assert z.read(name) == (pck.parent / name).read_bytes()
    manifest = json.loads(apk.with_suffix('.source.json').read_text('utf8'))
    for package in [apk, exe]:
        source = json.loads(package.with_suffix('.source.json').read_text('utf8'))
        assert digest(package.read_bytes()) == source['artifact_sha256']
        assert source['runtime_sources'] == manifest['runtime_sources']
        assert digest((ROOT / 'project.godot').read_bytes()) == source['project_sha256']
    for path, sha in manifest['runtime_sources'].items():
        assert digest((ROOT / path).read_bytes()) == sha, path
    badging = run_tool([str(SDK / 'aapt2.exe'), 'dump', 'badging', str(apk)])
    assert "name='com.ilkerakbal.punchfactory' versionCode='10' versionName='1.0.0'" in badging
    assert 'application-debuggable' in badging
    run_tool([str(JAVA), '-jar', str(SDK / 'lib/apksigner.jar'), 'verify', str(apk)])
    counts = {}
    with ZipFile(apk) as z:
        abis = sorted({p.split('/')[1] for p in z.namelist() if p.startswith('lib/')})
        assert abis == ['arm64-v8a', 'x86_64']
        for path in list(files) + [p[7:] for p in z.namelist() if p.startswith('assets/')]:
            assert not path.startswith(('tools/', 'tests/', 'docs/', 'build/', '.local/')), path
            assert not path.endswith(('.p8', '.key', '.p12', '.mobileprovision', '.pem', '.keystore')), path
        for pattern in ['data/*.json', 'scripts/**/*.gd', 'scenes/**/*.tscn', 'assets/audio/*.wav']:
            sources = list(ROOT.glob(pattern))
            assert sources, pattern
            counts[pattern] = len(sources)
            for src in sources:
                path = src.relative_to(ROOT).as_posix()
                if src.suffix == '.json':
                    assert files[path] == src.read_bytes()
                else:
                    remap = path + ('.import' if src.suffix == '.wav' else '.remap')
                    assert files[remap] == z.read('assets/' + remap)
                    path = re.search(r'path="res://([^"]+)"', files[remap].decode('utf8'))[1]
                assert files[path] == z.read('assets/' + path), path
    assert len(json.loads(files['data/levels.json'])) == 200
    products = json.loads(files['data/store_catalog.json'])['consumables']
    assert {x['id'] for x in products} == {'com.ilkerakbal.punchfactory.'+suffix for suffix in
        ['coins_500','coins_1500','coins_4500','diamonds_10','diamonds_30','diamonds_80']}
    result = dict(version='1.0.0', save_schema=6, pck=info, parity=counts, android_debug_signature=True,
                  android_version_code=10, abis=abis, files=[
                      dict(path=p.relative_to(ROOT).as_posix(), bytes=p.stat().st_size, sha256=digest(p.read_bytes()))
                      for p in [exe, pck, win, apk]])
    (out / 'revision').mkdir(exist_ok=True)
    (out / 'revision/packages.json').write_text(json.dumps(result, indent=2), encoding='utf8')
    print('Verified', info, counts, abis)


if __name__ == '__main__':
    verify()
