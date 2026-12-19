"""Local-only Godot pilot export. Never stages credentials or live service plugins."""
import sys, argparse, hashlib, json, os, shutil, subprocess, zipfile, re
from pathlib import Path
import android_env

ROOT = Path(__file__).resolve().parents[1]
CITY = '--city' in sys.argv[1:]
CIRCUITS = CITY or '--circuits' in sys.argv[1:]
BASE = ROOT/('build/b5-pistler' if CIRCUITS else 'build/b5')
OUT = BASE/'packages'
STAGE = BASE/'export-input'
APP = 'PunchFactory-Pistler' if CIRCUITS else 'PunchFactory-Pilot'
TITLE = 'PUNCH FACTORY Pistler' if CIRCUITS else 'PUNCH FACTORY Pilot'
FEATURE = 'circuit_pilot' if CIRCUITS else 'factory_pilot'
CODE = 13 if CIRCUITS else 12
SAVE = 'pistler-v2/profile.json' if CIRCUITS else 'track-pilot-v1/profile.json'
RETIRED = ('scripts/ui/track_screen.gd','scripts/ui/factory_hub.gd','scripts/ui/factory_screen.gd') if CIRCUITS else ()
PKG = 'com.ilkerakbal.punchfactory.pistler' if CIRCUITS else 'com.ilkerakbal.punchfactory.trackpilot'
if CITY:
    BASE = ROOT/'build/b51'
    OUT, STAGE = BASE/'packages', BASE/'export-input'
    APP, TITLE = 'PunchFactory-City', 'PUNCH FACTORY Oyuncak Sehri'
    FEATURE, CODE = 'city_pilot', 14
    SAVE = 'city-51/profile.json'
    PKG = 'com.ilkerakbal.punchfactory.city51'
    RETIRED += ('scripts/ui/circuit_hub.gd', 'data/circuit_paths.json')
GODOT = os.environ.get('PF_GODOT', str(ROOT.parent/'Godot'/'Godot_v4.7.2-stable_win64.exe'))

def sha(f):
    return hashlib.sha256(f.read_bytes()).hexdigest()

def run(label, argv, timeout=240):
    log=BASE/(label+'.log')
    with log.open('wb') as stream:
        p=subprocess.run(argv, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
    data=log.read_text('utf8',errors='replace')
    if p.returncode or any(w in data for w in ('ERROR:', 'SCRIPT ERROR','Parse Error')):
        raise RuntimeError('Failed '+label+' (see '+log.name+')')
    return data

def excluded(rel):
    key=rel.as_posix().removesuffix('.uid').removesuffix('.import')
    return key in RETIRED or (CITY and key.startswith('assets/circuits/land_'))

def stage():
    if STAGE.resolve()!=STAGE or OUT.resolve()!=OUT: raise RuntimeError('Unexpected build path')
    STAGE.mkdir(parents=True,exist_ok=True)
    source={}
    for folder in ('data','assets','scripts','scenes'):
        for path in (ROOT/folder).rglob('*'):
            if not path.is_file(): continue
            if path.suffix not in ('.gd','.uid','.tscn','.json','.wav','.import','.png','.webp','.svg','.txt'):
                raise RuntimeError('Review new resource '+str(path.relative_to(ROOT)))
            rel=path.relative_to(ROOT)
            if excluded(rel): continue
            target=STAGE/rel
            assert path.resolve()==path and target.resolve()==target
            target.parent.mkdir(parents=True,exist_ok=True)
            if not target.exists() or sha(path)!=sha(target):
                shutil.copy2(path,target)
            source[rel.as_posix()]=sha(path)
    for key in RETIRED:
        if (STAGE/key).exists(): raise RuntimeError('Unexpected legacy screen in staging')
    project=(ROOT/'project.godot').read_text('utf8')
    project=project.replace('config/name="PUNCH FACTORY"',f'config/name="{TITLE}"')
    assert f'config/name="{TITLE}"' in project
    (STAGE/'project.godot').write_text(project,encoding='utf8')
    config=(ROOT/'export_presets.cfg').read_text('utf8').split('[preset.2]')[0]
    if re.search('^(keystore/|.*password=|.*secret=)',config,re.M|re.I): raise RuntimeError('Do not stage credentials')
    config=config.replace('custom_features=""',f'custom_features="{FEATURE}"')
    config=config.replace('gradle_build/use_gradle_build=true','gradle_build/use_gradle_build=false')
    # The standard offline Android template already declares its SDK levels.
    config=re.sub(r'^gradle_build/(min|target)_sdk=.*$', '', config, flags=re.M)
    config=config.replace('package/unique_name="com.ilkerakbal.punchfactory"',f'package/unique_name="{PKG}"')
    config=config.replace('package/name="PUNCH FACTORY"',f'package/name="{TITLE}"')
    config=config.replace('version/code=11',f'version/code={CODE}')
    assert config.count(f'custom_features="{FEATURE}"')==2 and PKG in config
    (STAGE/'export_presets.cfg').write_text(config,encoding='utf8')
    return source

def main():
    args=argparse.ArgumentParser()
    args.add_argument('--city',action='store_true',help='Isolated Toy City 5.1 pilot')
    args.add_argument('--circuits',action='store_true',help='Isolated Pistler build and output folder')
    args.add_argument('--target',choices=['windows','android','all'],default='all')
    scope=args.parse_args().target
    if scope!='windows':android_env.configure()
    source=stage()
    cmd=[GODOT,'--headless','--path',str(STAGE)]
    info=run('pilot-import',[*cmd,'--editor','--import','--quit'])
    assert '4.7.2' in info
    for platform,preset,mode,suffix in [('android','Android','debug','.apk'),('windows','Windows Desktop','release','.exe')]:
        if scope not in ('all',platform): continue
        dest=OUT/platform
        dest.mkdir(exist_ok=True,parents=True)
        product=dest/(APP+suffix)
        run('export-'+platform,[*cmd,'--export-'+mode,preset,str(product)])
        files=[product]
        if platform=='android':
            sdk=android_env.shared_sdk()
            aapt=sorted((sdk/'build-tools').glob('*/aapt.exe'))[-1]
            dump=run('pilot-apk-info',[str(aapt),'dump','badging',str(product)])
            assert "name='"+PKG+"'" in dump and f"versionCode='{CODE}'" in dump
            assert 'arm64-v8a' in dump and 'x86_64' in dump
            run('pilot-apk-signature',[str(android_env.java()),'-jar',str(aapt.parent/'lib/apksigner.jar'),'verify',str(product)])
        else:
            for f in ('THIRD_PARTY_NOTICES.txt','MOBILE_NOTICES.txt'):
                shutil.copy2(ROOT/'assets'/f,dest/f)
            shutil.copy2(ROOT/'docs/ASSET_LICENSES.md',dest/'LICENSES.md')
            (dest/'README.txt').write_text(
                f'{TITLE} 1.0.0 / {"Build 5.1 / Oyuncak Şehri" if CITY else "Build 5 / Yerel pist denemesi"}\n'
                f'Klasörü çıkarıp {APP}.exe dosyasını açın.\n'
                'İkinci bölümde arabayı yapın. İlk üç farklı bölümü tamamlayınca Fabrika’da pisti kurabilirsiniz.\n'
                'Bu sürüm ayrı kayıt kullanır. Oyunu silmeden başlayın. Ödeme ve reklam kapalıdır.\n'
                f'Extract and run {APP}.exe. Build the car in level 2 and finish three levels to fund the track.\n'
                'Separate local profile. No real payments or ads. See LICENSES.md.\n',encoding='utf8')
            pack=OUT/(APP+'-Windows-x64.zip')
            with zipfile.ZipFile(pack,'w',zipfile.ZIP_DEFLATED) as z:
                for name in (APP+suffix,APP+'.pck','README.txt','THIRD_PARTY_NOTICES.txt','MOBILE_NOTICES.txt','LICENSES.md'):
                    z.write(dest/name,name)
            files.extend([dest/(APP+'.pck'),pack])
        meta=dict(engine='4.7.2',feature=FEATURE,profile=SAVE,source=source,files={f.name:sha(f) for f in files})
        (OUT/(platform+'.json')).write_text(json.dumps(meta,indent=2),encoding='utf8')
        print(platform,meta['files'],flush=True)
if __name__=='__main__':main()
