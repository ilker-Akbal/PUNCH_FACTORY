"""External Windows profiles and entry points for local play. No edits to existing saves."""
from pathlib import Path
import os, subprocess, json, shutil, hashlib
ROOT=Path(__file__).resolve().parents[1]
B=ROOT/'build/b51'
GODOT=Path(os.environ.get('PF_GODOT',ROOT.parent/'Godot/Godot_v4.7.2-stable_win64.exe'))
def generate():
    assert GODOT.exists() and (B/'packages/windows/PunchFactory-City.pck').is_file()
    for label,base in {'1200':'example','30000':'p300','41':'p40','81':'p80'}.items():
        folder=B/'samples'/label
        profile=folder/'roaming/Godot/app_userdata/PUNCH FACTORY Oyuncak Sehri/city-51/profile.json'
        if profile.resolve()!=profile or profile.exists() or profile.with_name('profile.json.bak').exists():raise RuntimeError('Existing sample. No reseed.')
        profile.parent.mkdir(parents=True,exist_ok=True)
        (folder/'local').mkdir(exist_ok=True)
        data=(B/'fixtures'/(base+'.json')).read_bytes()
        e=json.loads(data)
        assert hashlib.sha256(e['payload'].encode()).hexdigest()==e['sha256']
        for tail in ('','.bak'):
            with open(str(profile)+tail,'xb') as out:out.write(data)
        cmd=B/('Oyna-'+label+'.cmd')
        with cmd.open('x',encoding='ascii') as out:out.write(fr'''@echo off
setlocal
set "PF_LOCAL_CITY={label}"
set "APPDATA=%~dp0samples\{label}\roaming"
set "LOCALAPPDATA=%~dp0samples\{label}\local"
if not exist "%APPDATA%\Godot\app_userdata\PUNCH FACTORY Oyuncak Sehri\city-51\profile.json" exit /b 2
set "GAME=%~dp0packages\windows\PunchFactory-City.pck"
set "ENTRY=%~dp0..\..\tools\city_start.gd"
if /i "%~1"=="check" (
    start "" /wait "{GODOT}" --headless --audio-driver Dummy --log-file "%~dp0samples\{label}\pck.log" --main-pack "%GAME%" --script "%ENTRY%"
    exit /b
)
start "" "{GODOT}" --main-pack "%GAME%" --script "%ENTRY%"
''')
def verify():
    for pass_no in range(2):
        for label in ('1200','30000','41','81'):
            p=B/('Oyna-'+label+'.cmd')
            res=subprocess.run([os.environ['COMSPEC'],'/d','/c',str(p),'check'],cwd=B,timeout=40,capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW)
            log=B/'samples'/label/'pck.log'
            text=log.read_text('utf8')
            print(pass_no,label,res.returncode,text[-184:],flush=True)
            assert res.returncode==0 and 'passed true' in text and 'ERROR' not in text
            shutil.copy2(log,log.with_name('test-'+str(pass_no)+'.log'))
if __name__=='__main__':
    import sys
    if '--generate' in sys.argv:generate()
    verify()
