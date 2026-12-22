"""Build isolated local 5.2 previews. Source and player data are never staged together."""
from pathlib import Path
import os,sys,subprocess,json,hashlib,re,zipfile,shutil
import android_env
ROOT=Path(__file__).resolve().parents[1]
BUILD7=os.environ.get('PF_BUILD7')=='1'
D=ROOT/('build/b52/build7' if BUILD7 else 'build/b52')
D.mkdir(parents=True,exist_ok=True)
CODE='16' if BUILD7 else '15'
ST=D/('stage-bundle' if sys.argv[1:]==['bundle'] else 'stage')
OUT=D/'packages'
APP='com.ilkerakbal.punchfactory'
G=os.environ.get('PF_GODOT','godot')
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def run(name,args):
    p=subprocess.run(args,cwd=ROOT,capture_output=True,timeout=640)
    t=(p.stdout+p.stderr).decode(errors='replace')
    log=re.sub(r'(?im)^.*(?:credential|password|api.key|private.key|access.token|AIza|eyJ[A-Za-z_0-9-]{10}).*$','[filtered]',t)
    (D/(name+'.log')).write_text(log,encoding='utf8')
    if p.returncode or 'ERROR:' in t or 'SCRIPT ERROR' in t:raise SystemExit(name+' failed')
    return log
def clients(path):
    from xml.etree import ElementTree as ET
    cfg=json.loads(Path(path).read_text('utf-8-sig'))
    info=cfg['project_info']
    assert info['project_id']=='punch-factory' and str(info['project_number'])=='414480143028'
    row=next(x for x in cfg['client'] if x['client_info']['android_client_info']['package_name']==APP)
    web=next(x['client_id'] for x in row['oauth_client'] if x['client_type']==3)
    assert web.startswith('414480143028-') and web.endswith('.apps.googleusercontent.com')
    fields=dict(google_app_id=row['client_info']['mobilesdk_app_id'],google_api_key=row['api_key'][0]['current_key'],
                project_id=info['project_id'],gcm_defaultSenderId=str(info['project_number']),default_web_client_id=web)
    assert fields['google_app_id'].startswith('1:414480143028:android:')
    r=ET.Element('resources')
    for k,v in fields.items():ET.SubElement(r,'string',name=k,translatable='false').text=v
    # The config is a public Android client descriptor, never a backend credential.
    file=ST/'android/build/src/main/res/values/pf_firebase.xml'
    file.parent.mkdir(exist_ok=True,parents=True)
    ET.ElementTree(r).write(file,encoding='utf-8',xml_declaration=True)
def build(target):
    from service_config import internal
    internal(json.loads((ROOT/'data/mobile_services.json').read_text('utf8')))
    assert ROOT==Path.cwd().resolve() and ST==ST.resolve() and OUT==OUT.resolve()
    android_env.configure()
    source={}
    for folder in ['scripts','scenes','data','assets']:
        for f in (ROOT/folder).rglob('*'):
            if not f.is_file():continue
            rel=f.relative_to(ROOT)
            assert f.resolve()==f and f.suffix in ('.gd','.uid','.tscn','.json','.wav','.import','.png','.webp','.svg','.txt')
            dest=ST/rel
            dest.parent.mkdir(exist_ok=True,parents=True)
            if not dest.exists() or sha(dest)!=sha(f):shutil.copy2(f,dest)
            source[rel.as_posix()]=sha(f)
    project=(ROOT/'project.godot').read_text('utf8')
    cfg=(ROOT/'export_presets.cfg').read_text('utf8')
    cfg=re.sub('(?m)^keystore/.*$','',cfg)
    assert not re.search('(?im)^.*(?:password|secret)=',cfg)
    cfg=cfg.replace('version/code=11','version/code='+CODE)
    assert cfg.count('version/code='+CODE)==2
    if target!='bundle':
        project=project.replace('config/name="PUNCH FACTORY"','config/name="PUNCH FACTORY 5.2 B7"' if BUILD7 else 'config/name="PUNCH FACTORY 5.2"')
        cfg=cfg.replace('package/unique_name="'+APP+'"','package/unique_name="'+APP+'.lab52"')
    if target=='control':
        project=project.replace('run/main_scene="res://scenes/main.tscn"','run/main_scene="res://blank.tscn"')
        (ST/'blank.tscn').write_text('[gd_scene format=3]\n[node name="Control" type="Node"]\n')
    if target=='android':
        cfg=cfg.replace('custom_features=""','custom_features="internal_ads,store_catalog_only"')
    if target!='control':
        cfg=cfg.replace('exclude_filter="','exclude_filter="blank.tscn,')
    (ST/'project.godot').write_text(project,encoding='utf8')
    (ST/'export_presets.cfg').write_text(cfg,encoding='utf8')
    if target!='windows':
        os.environ['PF_ANDROID_STAGE']=str(ST)
        run('prepare-'+target,[sys.executable,str(ROOT/'tools/prepare_android_rc.py')])
        f=ST/'android/build/src/main/res/values/pf_firebase.xml'
        if target=='bundle' and os.environ.get('PF_ANDROID_CLIENT'):clients(os.environ['PF_ANDROID_CLIENT'])
        elif f.exists():raise RuntimeError('Use a clean preview stage or separate client distribution')
    argv=[G,'--headless','--path',str(ST)]
    run('import-'+target,[*argv,'--editor','--import','--quit'])
    file={'control':'control/Blank.apk','android':'android/PunchFactory-5.2.apk',
          'bundle':'android/PunchFactory-5.2-test.aab','windows':'windows/PunchFactory-5.2.exe'}[target]
    dest=OUT/file
    dest.parent.mkdir(exist_ok=True,parents=True)
    preset={'windows':'Windows Desktop','bundle':'Android AAB'}.get(target,'Android')
    run('export-'+target,[*argv,'--export-release' if target=='windows' else '--export-debug',preset,str(dest)])
    files=[dest]
    if target=='windows':
        for n in ('MOBILE_NOTICES.txt','THIRD_PARTY_NOTICES.txt'):shutil.copy2(ROOT/'assets'/n,dest.parent/n)
        shutil.copy2(ROOT/'docs/ASSET_LICENSES.md',dest.parent/'LICENSES.md')
        z=OUT/'PunchFactory-5.2-Windows-x64.zip'
        with zipfile.ZipFile(z,'w',zipfile.ZIP_DEFLATED) as p:
            for f in (dest,dest.with_suffix('.pck'),*dest.parent.glob('*.txt'),dest.parent/'LICENSES.md'):p.write(f,f.name)
        files.extend([dest.with_suffix('.pck'),z])
    elif target!='bundle':
        aapt=sorted((android_env.shared_sdk()/'build-tools').glob('*/aapt.exe'))[-1]
        md=run('info-'+target,[aapt,'dump','badging',dest])
        assert "name='"+APP+".lab52'" in md and "versionCode='"+CODE+"'" in md and 'arm64-v8a' in md and 'x86_64' in md
        run('signature-'+target,[android_env.java(),'-jar',aapt.parent/'lib/apksigner.jar','verify','--verbose','--print-certs',dest])
    (OUT/(target+'.json')).write_text(json.dumps(dict(engine='4.7.2',sources=source,files={f.name:sha(f) for f in files}),indent=2))
    print(target,sha(dest),flush=True)
for target in sys.argv[1:]:build(target)
