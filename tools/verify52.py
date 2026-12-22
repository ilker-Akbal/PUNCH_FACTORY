"""Read the built Godot resources, signatures and ELF headers. Isolate Windows saves."""
import struct, os, json, re, subprocess, hashlib, sys, tempfile
from zipfile import ZipFile
from verify_packages import ROOT, SDK, JAVA, pck_entries
from service_config import internal, BUNDLE

BUILD7=os.environ.get('PF_BUILD7')=='1'
B=ROOT/('build/b52/build7' if BUILD7 else 'build/b52')
CODE='16' if BUILD7 else '15'
OUT=B/'packages'
WIN=OUT/'windows/PunchFactory-5.2.exe'
APK=OUT/'android/PunchFactory-5.2.apk'
AAB=OUT/'android/PunchFactory-5.2-test-signed.aab'
Z=OUT/'PunchFactory-5.2-Windows-x64.zip'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def command(*args):
    result=subprocess.run(args,capture_output=True,timeout=100,creationflags=subprocess.CREATE_NO_WINDOW)
    if result.returncode:raise RuntimeError('Tool failed '+str(args[0].name))
    return result.stdout.decode('utf8','replace')
def elf(z,prefix):
    entries={}
    for f in z.namelist():
        if not f.startswith(prefix+'lib/arm64-v8a/') or not f.endswith('.so'):continue
        data=z.read(f)
        assert data[:6]==b'\x7fELF\x02\x01' and struct.unpack_from('<H',data,18)[0]==183
        start=struct.unpack_from('<Q',data,32)[0]
        stride,count=struct.unpack_from('<HH',data,54)
        loads=[]
        for n in range(count):
            typ,flags,offset,vaddr,_,_,_,align=struct.unpack_from('<IIQQQQQQ',data,start+n*stride)
            if typ==1:
                assert align>=16384 and (vaddr-offset)%16384==0
                loads.append(align)
        assert loads
        entries[f]=loads
    assert len(entries)>=2
    return entries

def main():
    bundle='bundle' in sys.argv
    meta,files=pck_entries(WIN.with_suffix('.pck'))
    sources=json.loads((OUT/'android.json').read_text())['sources']
    assert meta['engine']==[4,7,2]
    for name in ('android','windows')+(('bundle',) if bundle else ()):
        md=json.loads((OUT/(name+'.json')).read_text())
        assert md['sources']==sources
        for filename,digest in md['files'].items():
            f=OUT/filename if filename.endswith('.zip') else OUT/('android' if name=='bundle' else name)/filename
            assert sha(f)==digest
    for key,digest in sources.items():assert sha(ROOT/key)==digest,key
    with ZipFile(Z) as z:
        assert not z.testzip() and set(z.namelist())=={x.name for x in WIN.parent.iterdir() if x.is_file()}
        for f in z.namelist():assert z.read(f)==(WIN.parent/f).read_bytes()
    out={'apk':sha(APK),'zip':sha(Z),'pck':meta,'matched':{},'engine':'4.7.2'}
    for platform,binary,prefix in [('apk',APK,'')]+([('aab',AAB,'base/')] if bundle else []):
        with ZipFile(binary) as z:
            assert not z.testzip()
            out[platform+'_arm64']=elf(z,prefix)
            if platform=='aab':prefix='assetPackInstallTime/'
            assert not any(f.endswith(('.p8','.p12','.keystore','.jks','.mobileprovision','.pem','google-services.json')) for f in z.namelist())
            for key in list(files)+[f[len(prefix+'assets/'):] for f in z.namelist() if f.startswith(prefix+'assets/')]:
                assert not key.startswith(('tools/','tests/','server/','build/','.local/','native/','blank.tscn'))
            matched=0
            for key in sources:
                if key.endswith(('.uid','.import')):continue
                if key.endswith(('.tscn','.gd','.wav','.webp','.png','.svg')):
                    remap=key+('.remap' if key.endswith(('.tscn','.gd')) else '.import')
                    assert z.read(prefix+'assets/'+remap)==files[remap],key
                    key=re.search(r'path="res://([^"]+)"',files[remap].decode())[1]
                else:
                    assert files[key]==(ROOT/key).read_bytes()
                actual=z.read(prefix+'assets/'+key)
                if actual!=files[key] and platform=='aab' and key.endswith('-main.scn'):
                    # A separate Godot import assigns an anonymous root node a fresh
                    # ID. Compare every other byte including script and properties.
                    marker=b'node_ids\0'+struct.pack('<II',32,1)
                    a,sep,b=actual.partition(marker)
                    c,ref,d=files[key].partition(marker)
                    assert sep and sep==ref and a==c and b[4:]==d[4:] and len(b)>4
                    assert b'node_ids' not in b and len((ROOT/'scenes/main.tscn').read_text().split('[node '))==2
                    out['aab_scene_difference']='Generated 4-byte root node ID only'
                else:assert actual==files[key],key
                matched+=1
            out['matched'][platform]=matched
            pb=z.read(prefix+'assets/project.binary')
            assert b'gl_compatibility' in pb
            assert (b'internal_ads' in pb)==(platform=='apk')
    internal(json.loads(files['data/mobile_services.json']))
    assert len(json.loads(files['data/levels.json']))==300
    assert len(json.loads(files['data/store_catalog.json'])['consumables'])==6
    _,previous=pck_entries(ROOT/'build/b51/packages/windows/PunchFactory-City.pck')
    for key in ('levels','store_catalog','products','factory_catalog'):
        key='data/'+key+'.json'
        if key=='data/store_catalog.json' and BUILD7:
            current=json.loads(files[key])
            assert current.pop('remove_ads')=={'type':'non_consumable','id':BUNDLE+'.remove_ads'}
            assert current==json.loads(previous[key])
        else:assert files[key]==previous[key]
    command(JAVA,'-jar',SDK/'lib/apksigner.jar','verify',APK)
    command(SDK/'zipalign.exe','-c','-P','16','4',APK)
    tree=command(SDK/'aapt.exe','dump','xmltree',APK,'AndroidManifest.xml')
    assert not any(x in tree for x in ['FirebaseInitProvider','MobileAdsInitProvider','ACCESS_ADSERVICES','permission.AD_ID','ACCESS_FINE_LOCATION','ACCESS_COARSE_LOCATION'])
    assert 'ca-app-pub-3940256099942544~3347511713' in tree
    info=command(SDK/'aapt.exe','dump','badging',APK)
    assert "name='"+BUNDLE+".lab52' versionCode='"+CODE+"' versionName='1.0.0'" in info
    out['permissions']=re.findall(r"uses-permission: name='([^']+)'",info)
    out['zipalign_16k']=out['apk_verified']=True
    if bundle:
        bt=ROOT/'.local/mobile-tools/bundletool-all-1.18.3.jar'
        command(JAVA,'-jar',bt,'validate','--bundle='+str(AAB))
        xml=command(JAVA,'-jar',bt,'dump','manifest','--bundle='+str(AAB))
        assert 'package="'+BUNDLE+'"' in xml and 'versionCode="'+CODE+'"' in xml
        assert not any(x in xml for x in ['FirebaseInitProvider','MobileAdsInitProvider','permission.AD_ID','ACCESS_ADSERVICES'])
        v=command(JAVA.parent/'jarsigner.exe','-J-Duser.language=en','-verify',AAB)
        assert 'jar verified.' in v and 'jar is unsigned' not in v
        out['aab']=sha(AAB)
        out['bundle_valid']=True
    sandbox=B/'windows-test'
    env=os.environ.copy()
    for key in ['APPDATA','LOCALAPPDATA']:
        folder=sandbox/key
        folder.mkdir(parents=True,exist_ok=True)
        env[key]=str(folder)
    for i in (1,2):
        log=B/f'windows-start-{i}.log'
        r=subprocess.run([WIN,'--headless','--audio-driver','Dummy','--log-file',log,'--quit-after','60'],env=env,cwd=WIN.parent,
                         capture_output=True,creationflags=subprocess.CREATE_NO_WINDOW,timeout=40)
        content=log.read_text('utf8')+(r.stdout+r.stderr).decode('utf8','replace')
        assert r.returncode==0 and '4.7.2' in content and 'ERROR' not in content
    out['isolated_windows_starts']=2
    (B/'verified-packages.json').write_text(json.dumps(out,indent=2))
    print('Verified',out['matched'],'APK signature, 16KB segments and zipalign. Windows x2. Bundle:',bundle)

if __name__=='__main__':main()
