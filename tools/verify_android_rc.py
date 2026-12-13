"""AAB/APK signatures, manifests, 16KB ELF/ZIP alignment, and reproducible bundletool output."""
from pathlib import Path
import subprocess,zipfile,json,struct,os,hashlib,re
ROOT=Path(__file__).resolve().parents[1]
SDK=Path(os.environ['LOCALAPPDATA'])/'Android/Sdk/build-tools/36.1.0'
JAVA=Path(r'C:\Program Files\Eclipse Adoptium\jdk-17.0.21.10002-hotspot\bin\java.exe')
JAR=next((ROOT/'.local/mobile-tools').glob('bundletool-all*.jar'))
AAB=ROOT/'build/android/PunchFactory-1.0.0-rc2-development.aab'
APK=ROOT/'build/android/PunchFactory-debug.apk'
OUT=ROOT/'build/android/bundletool';OUT.mkdir(parents=True,exist_ok=True)
def run(args):
 p=subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 text=p.stdout.decode('utf-8',errors='replace')
 if p.returncode:raise RuntimeError(text)
 return text
def bt(*args):return run([JAVA,'-jar',JAR,*args])
checks={}
checks['bundletool_validate']=bt('validate','--bundle='+str(AAB))
checks['bundle_manifest']=bt('dump','manifest','--bundle='+str(AAB),'--module=base')
checks['bundle_config']=bt('dump','config','--bundle='+str(AAB))
settings=(Path(os.environ['APPDATA'])/'Godot/editor_settings-4.7.tres').read_text(encoding='utf-8')
key=json.loads(re.search(r'^export/android/debug_keystore = (.+)$',settings,re.M).group(1))
apks=OUT/'PunchFactory-1.0.0-rc2.apks'
checks['build_apks']=bt('build-apks','--bundle='+str(AAB),'--output='+str(apks),'--mode=universal','--ks='+key,'--ks-key-alias=androiddebugkey','--ks-pass=pass:android','--key-pass=pass:android','--overwrite')
with zipfile.ZipFile(apks) as z:(OUT/'universal.apk').write_bytes(z.read('universal.apk'))
def elf(data):
 assert data[:4]==b'\x7fELF' and data[4]==2 and data[5]==1
 start=struct.unpack_from('<Q',data,32)[0];size,count=struct.unpack_from('<HH',data,54)
 rows=[]
 for i in range(count):
  entry=struct.unpack_from('<IIQQQQQQ',data,start+i*size)
  if entry[0]==1:rows.append({'offset':entry[2],'vaddr':entry[3],'align':entry[7],'compatible':entry[7]>=16384 and (entry[2]-entry[3])%16384==0})
 return rows
for path in [APK,OUT/'universal.apk']:
 info={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'badging':run([SDK/'aapt.exe','dump','badging',path]),'signature':run([JAVA,'-jar',SDK/'lib/apksigner.jar','verify','--verbose','--print-certs',path]),'zipalign':run([SDK/'zipalign.exe','-c','-P','16','-v','4',path]),'native':[]}
 with zipfile.ZipFile(path) as z:
  for name in z.namelist():
   if name.startswith('lib/') and name.endswith('.so'):
    rows=elf(z.read(name));info['native'].append({'path':name,'load_segments':rows,'all_16kb':all(x['compatible'] for x in rows)})
  info['abis']=sorted({x['path'].split('/')[1] for x in info['native']})
  info['forbidden_export_entries']=[n for n in z.namelist() if n.startswith(('assets/tests/','assets/tools/','assets/native/','assets/.local/')) or any(x in n.lower() for x in ['benchmark_profile','benchmark_probe','mock_admob'])]
 assert info['abis']==['arm64-v8a','x86_64'] and not info['forbidden_export_entries']
 assert all(row['all_16kb'] for row in info['native'])
 assert "versionCode='8'" in info['badging'] and "targetSdkVersion:'36'" in info['badging']
 assert "sdkVersion:'24'" in info['badging'] and "versionName='1.0.0'" in info['badging']
 checks[str(path.relative_to(ROOT))]=info
checks['aab_native']=[]
with zipfile.ZipFile(AAB) as z:
 for name in z.namelist():
  if name.startswith('base/lib/') and name.endswith('.so'):checks['aab_native'].append({'path':name,'load_segments':elf(z.read(name))})
checks['aab_sha256']=hashlib.sha256(AAB.read_bytes()).hexdigest()
assert all(segment['compatible'] for library in checks['aab_native'] for segment in library['load_segments'])
assert 'PAGE_ALIGNMENT_16K' in checks['bundle_config']
signature=run([JAVA.with_name('jarsigner.exe'),'-verify',str(AAB)])
assert 'jar verified' in signature.lower()
(ROOT/'build/test-results/aab-signature.json').write_text(json.dumps({'aab_sha256':checks['aab_sha256'],'jarsigner_verified':True,'output':signature,'signing':'existing development certificate; not production upload/Play App Signing'},indent=2),encoding='utf-8')
checks['signing']='existing local development certificate; NOT production upload/Play App Signing'
checks['runtime_16kb']='separate AVD evidence required; these are static checks only'
(ROOT/'build/test-results/android-package-rc.json').write_text(json.dumps(checks,indent=2),encoding='utf-8')
print('AAB validated, APK set generated, signatures/API/ABI/ZIP checked; ELF results saved.')
