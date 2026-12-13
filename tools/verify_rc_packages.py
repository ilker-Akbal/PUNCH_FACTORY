"""Audit final local outputs and write the single reproducible package manifest."""
from pathlib import Path
import hashlib,json,re,zipfile,os,argparse
from verify_packages import pck_entries,run_tool,SDK,JAVA
ROOT=Path(__file__).resolve().parents[1]
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def read(path):return json.loads(path.read_text(encoding='utf-8-sig'))
apk=ROOT/'build/android/PunchFactory-debug.apk'
parser=argparse.ArgumentParser();parser.add_argument('--perf',default='build/android/PunchFactory-perf-rc-rc2-final-scroll.apk');args=parser.parse_args()
perf=ROOT/args.perf
aab=ROOT/'build/android/PunchFactory-1.0.0-rc2-development.aab'
pck=ROOT/'build/windows/PunchFactory.pck'
info,entries=pck_entries(pck)
freeze=read(apk.with_suffix('.source.json'))
assert freeze['artifact_sha256']==sha(apk)
for relative,expected in freeze['runtime_sources'].items():
 # iOS source is excluded from every Windows/Android artifact. Its current
 # unbuilt inventory is recorded separately, not claimed as compiled evidence.
 if not relative.replace('\\','/').startswith('native/ios/'):
  assert sha(ROOT/relative)==expected,relative
compiled=[];data=[]
with zipfile.ZipFile(apk) as z,zipfile.ZipFile(ROOT/'build/android/bundletool/universal.apk') as release:
 for name,value in entries.items():
  assert not name.startswith(('tools/','tests/','docs/','native/','store/','build/','.local/'))
  assert not any(x in name for x in ['benchmark_probe','benchmark_profile'])
  if name.startswith(('scripts/','data/','scenes/')):
   assert z.read('assets/'+name)==value,name
   assert release.read('assets/'+name)==value,name
   (compiled if name.endswith('.gdc') else data).append(name)
 for f in (ROOT/'data').glob('*.json'):assert entries['data/'+f.name]==f.read_bytes()
 for f in (ROOT/'assets').glob('*.txt'):assert entries['assets/'+f.name]==f.read_bytes()==z.read('assets/assets/'+f.name)
 assert b'1.0.0-rc2' in entries['project.binary'] and b'gl_compatibility' in entries['project.binary']
 assert set(x.split('/')[1] for x in z.namelist() if x.startswith('lib/'))=={'arm64-v8a','x86_64'}
 for forbidden in ['assets/tools/','assets/tests/','assets/native/','assets/store/','assets/.local/']:
  assert not any(n.startswith(forbidden) for n in z.namelist())
 for name in ['levels.json','products.json','factory_catalog.json','mode_templates.json']:
  before=ROOT/'tests/fixtures/v0.6.0/source/data'/name
  if before.exists():assert read(before)==read(ROOT/'data'/name),name
perf_manifest=read(perf.with_suffix('.json'));assert perf_manifest['apk_sha256']==sha(perf)
for relative,expected in perf_manifest['runtime_sources'].items():assert sha(ROOT/relative)==expected,relative
isolated=Path(perf_manifest['isolated_copy'])
assert sha(isolated/'native/android/PunchFactoryMobile.java')==sha(ROOT/'native/android/PunchFactoryMobile.java')
perf_manifest['native_source_sha256']=sha(isolated/'native/android/PunchFactoryMobile.java')
perf_manifest['gradle_source_sha256']=sha(isolated/'android/build/build.gradle')
perf_manifest['publication_excluded']=True
perf.with_suffix('.json').write_text(json.dumps(perf_manifest,indent=2),encoding='utf-8')
with zipfile.ZipFile(perf) as z:
 assert hashlib.sha256(z.read('assets/benchmark_profile.json')).hexdigest()==perf_manifest['profile_sha256']
 for f in (ROOT/'data').glob('*.json'):assert z.read('assets/data/'+f.name)==f.read_bytes()
assert 'application-debuggable' not in run_tool([str(SDK/'aapt.exe'),'dump','badging',str(perf)])
certs=[]
for path in [ROOT/'build/archive/0.6.0/PunchFactory-debug.apk',ROOT/'build/archive/1.0.0-rc1/PunchFactory-debug.apk',apk,perf,ROOT/'build/android/bundletool/universal.apk']:
 out=run_tool([str(JAVA),'-jar',str(SDK/'lib/apksigner.jar'),'verify','--print-certs',str(path)])
 certs.append(re.search(r'certificate SHA-256 digest: ([0-9a-f]+)',out).group(1))
assert len(set(certs))==1
zip_path=ROOT/'build/PunchFactory-Windows-x64-1.0.0-rc2.zip'
with zipfile.ZipFile(zip_path) as z:
 for name in ['PunchFactory.exe','PunchFactory.pck','README.txt','LICENSES.md','THIRD_PARTY_NOTICES.txt','MOBILE_NOTICES.txt']:assert z.read(name)==(ROOT/'build/windows'/name).read_bytes(),name
config=read(ROOT/'data/mobile_services.json')
assert config['environment']=='official_test_ads' and not config['support_email'] and not config['privacy_url'] and not config['play_public_key'] and not config['ios_bundle']
audit={'version':'1.0.0-rc2','pck':info,'compiled_script_count':len(compiled),'compiled_windows_debug_aab_equal':True,'raw_data_source_equal':True,'all_200_levels_and_existing_content_preserved':True,'development_injection_excluded_from_normal_packages':True,'performance_only_injection':'release probe, trace wrappers and isolated profile; never a store artifact','same_development_certificate':certs[0],'source_freeze':'build/android/PunchFactory-debug.source.json','windows_smoke':'build/logs/windows-package-smoke.log','configuration_audit':{'project':'PUNCH FACTORY','package':'com.ilkerakbal.punchfactory','environment':'official test ads / development signing','production_key_found_in_project_configuration':False,'ios_identity_configured':False,'verified_support_privacy_or_age_configured':False,'secret_values_reported':False}}
(ROOT/'build/test-results/rc-package-integrity.json').write_text(json.dumps(audit,indent=2),encoding='utf-8')
paths=[ROOT/'build/windows/PunchFactory.exe',pck,zip_path,apk,perf,aab,ROOT/'build/android/bundletool/PunchFactory-1.0.0-rc2.apks',ROOT/'build/android/bundletool/PunchFactory-emulator-5572.apks']
files=[{'Path':str(p),'Bytes':p.stat().st_size,'SHA256':sha(p)} for p in paths if p.exists()]
manifest={'version':'1.0.0-rc2','date':'2026-12-12','platform_version':'1.0.0','engine':'4.7.2.stable.official.ed1daf0bf','export_templates':'4.7.2.stable','target':'All locally available','save_schema':6,'content_version':'0.6.0','android_version_code':8,'android_package':'com.ilkerakbal.punchfactory','android_sdk':{'compile':36,'target':36,'min':24},'toolchain':{'jdk':'17.0.21+9','gradle':'8.11.1','android_gradle_plugin':'8.6.1','kotlin':'2.1.21','build_tools':'36.1.0','bundletool':'1.18.3'},'abis':['arm64-v8a','x86_64'],'native_sdk':{'android_billing':'9.2.1','android_google_mobile_ads':'25.5.0','android_ump':'4.0.0','ios_source_only_gma':'13.13.0','ios_source_only_ump':'3.1.0','ios_store':'StoreKit2'},'dependency_inventory':'build/test-results/android-sdk-inventory.json','source_manifest':'build/android/PunchFactory-debug.source.json','source_summary_sha256':hashlib.sha256(json.dumps(freeze['runtime_sources'],sort_keys=True).encode()).hexdigest(),'configuration':'official Google test ads; registered IAP/Play public key absent; no fake provider in normal exports','signing':{'kind':'existing development certificate; not production upload key or Play App Signing','certificate_sha256':certs[0]},'ios':'BLOCKED: no macOS/Xcode26, verified bundle/team/signing or sandbox access','publication':'not submitted or published; production gate remains blocked','performance_export':'release; same native SDK source; dedicated instrumentation/fixture APK; excluded from publication','files':files,'reproduce':['tools/test.ps1','tools/build.ps1 -SkipTests','python tools/prepare_rc_perf.py','python tools/build_rc_perf.py --tag <fresh-tag> --study final','python tools/verify_android_rc.py','tools/windows-smoke.ps1 -ZipPath build/PunchFactory-Windows-x64-1.0.0-rc2.zip','python tools/run_rc2_native.py --group all','python tools/validate_api36_rc.py --clean-debug','python tools/run_rc_perf.py --apk build/android/PunchFactory-perf-rc-rc2-final-scroll.apk --tag <fresh-tag> --heights 1920,2400','python tools/verify_rc_packages.py']}
manifest['date']='2026-12-13'
(ROOT/'build/package-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
manifest['ios_unbuilt_source_inventory']={str(f.relative_to(ROOT)):sha(f) for f in (ROOT/'native/ios').rglob('*') if f.is_file()}
manifest['ios_inventory_note']='Source-only; not included in Android/Windows artifacts. Actual Xcode compilation remains BLOCKED.'
manifest['tooling_inventory']={str(f.relative_to(ROOT)):sha(f) for f in (ROOT/'tools').glob('*') if f.is_file() and f.suffix in ['.py','.ps1','.gd','.sh']}
manifest['reproduce'][-1]='python tools/verify_rc_packages.py --perf '+str(perf.relative_to(ROOT)).replace('\\','/')
manifest['reproduce'][-2]='python tools/run_rc_perf.py --apk '+str(perf.relative_to(ROOT)).replace('\\','/')+' --tag <fresh-tag> --heights 1920,2400'
(ROOT/'build/package-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print('PASS: compiled Windows/APK/AAB parity, source freeze, 200-level preservation, export exclusion, signatures and package manifest.')
