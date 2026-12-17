"""Local RC packaging only. AAB uses the existing development certificate, never Play signing."""
import android_env
from pathlib import Path
import argparse,subprocess,json,os,re,hashlib,zipfile,shutil
ROOT=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('--target',choices=['debug','aab','windows','all'],default='all')
p.add_argument('--out', type=Path,default=Path('build'))
a=p.parse_args()
out=(ROOT/a.out).resolve()
if not out.is_relative_to((ROOT/'build').resolve()): p.error('Use a build subdirectory')
if a.target!='windows': android_env.configure()
godot=os.environ.get('PF_GODOT',r'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe')
if a.target!='windows': subprocess.run(['python',str(ROOT/'tools/prepare_android_rc.py')],check=True)
cfg=ROOT/'export_presets.cfg';s=cfg.read_text(encoding='utf-8')
if '[preset.2]' not in s:
    section=s[s.index('[preset.1]'):].replace('[preset.1','[preset.2').replace('name="Android"','name="Android AAB"').replace('gradle_build/export_format=0','gradle_build/export_format=1')
    section=section.replace('export_path="build/android/PunchFactory-debug.apk"','export_path="build/android/PunchFactory-1.0.0-development.aab"')
    settings=(Path(os.environ['APPDATA'])/'Godot/editor_settings-4.7.tres').read_text(encoding='utf-8')
    key=re.search(r'^export/android/debug_keystore = (.+)$',settings,re.M).group(1)
    section+='\nkeystore/release='+key+'\nkeystore/release_user="androiddebugkey"\nkeystore/release_password="android"\n'
    cfg.write_text(s+'\n'+section,encoding='utf-8')
tasks=[]
if a.target in ['debug','all']: tasks.append(('Android','debug','build/android/PunchFactory-debug.apk'))
if a.target in ['aab','all']: tasks.append(('Android AAB','release','build/android/PunchFactory-1.0.0-development.aab'))
if a.target in ['windows','all']: tasks.append(('Windows Desktop','release','build/windows/PunchFactory.exe'))
for preset,mode,path in tasks:
    path=out/Path(path).relative_to('build')
    path.parent.mkdir(exist_ok=True,parents=True)
    name=preset.replace(' ','-').lower()
    (out/'logs').mkdir(exist_ok=True)
    log=out/'logs'/f'rc-export-{name}.log'
    with log.open('w',encoding='utf-8') as stream:
        run=subprocess.run([godot,'--headless','--path',str(ROOT),'--export-'+mode,preset,str(ROOT/path)],stdout=stream,stderr=subprocess.STDOUT)
    text=log.read_text(encoding='utf-8')
    if run.returncode or any(x in text for x in ['SCRIPT ERROR','Parse Error','ERROR:']): raise SystemExit('Export failed: '+str(log))
    print('Exported',path,flush=True)
    source_manifest={'artifact_sha256':hashlib.sha256((ROOT/path).read_bytes()).hexdigest(),'version':'1.0.0','runtime_sources':{str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest() for folder in ['scripts','scenes','data','assets','native'] for f in (ROOT/folder).rglob('*') if f.is_file() and f.suffix not in ['.uid','.import']},'export_presets_sha256':hashlib.sha256(cfg.read_bytes()).hexdigest(),'project_sha256':hashlib.sha256((ROOT/'project.godot').read_bytes()).hexdigest()}
    (ROOT/path).with_suffix('.source.json').write_text(json.dumps(source_manifest,indent=2),encoding='utf-8')
    if preset=='Windows Desktop':
        shutil.copy2(ROOT/'assets/THIRD_PARTY_NOTICES.txt',out/'windows/THIRD_PARTY_NOTICES.txt')
        shutil.copy2(ROOT/'assets/MOBILE_NOTICES.txt',out/'windows/MOBILE_NOTICES.txt')
        shutil.copy2(ROOT/'docs/ASSET_LICENSES.md',out/'windows/LICENSES.md')
        (out/'windows/README.txt').write_text('PUNCH FACTORY 1.0.0\n300 puzzle levels with offline campaign, Daily, Endless and Rush.\nShip five boxes to earn a Tryout or Rescue. Coins fund crafting, equipment and decor. Mobile store/rewarded services are unavailable on Windows.\nSave: %APPDATA%/Godot/app_userdata/PUNCH FACTORY/progress.json\nSee LICENSES.md and THIRD_PARTY_NOTICES.txt.\n',encoding='utf-8')
        with zipfile.ZipFile(out/'PunchFactory-Windows-x64-1.0.0.zip','w',zipfile.ZIP_DEFLATED) as z:
            for filename in ['PunchFactory.exe','PunchFactory.pck','README.txt','LICENSES.md','THIRD_PARTY_NOTICES.txt','MOBILE_NOTICES.txt']:
                z.write(out/'windows'/filename,filename)
