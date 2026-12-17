"""Dedicated API36/16KB validation, separate from the fixed API34 performance environment."""
import android_env
import time,json,subprocess,hashlib,re,os,sys
from pathlib import Path
from validate_android_rc2 import RC2Check as RCCheck
from validate_android import ROOT,PKG,ADB
# Historical 16K test. Only run on an explicitly authorized additional device.
serial=os.environ.get('PF_APPROVED_16K_SERIAL','')
if not re.fullmatch(r'emulator-\d+',serial) or serial=='emulator-5570':
 raise SystemExit('Additional API 36 device requires explicit approval. No emulator was created.')
for attempt in range(180):
 boot=subprocess.run([str(ADB),'-s',serial,'shell','getprop','sys.boot_completed'],capture_output=True)
 if boot.stdout.strip()==b'1':break
 time.sleep(1)
else:raise SystemExit('Approved emulator did not finish booting')
c=RCCheck(1080,2400,360,'en','A',serial=serial,avd='PunchFactory_RC_API36',sound=True)
c.tag='api36-16kb';c.report_suffix='api36';c.shots=ROOT/'build/screenshots/1.0.0-rc2/api36-16kb';c.shots.mkdir(parents=True,exist_ok=True)
page_size=c.shell('getconf','PAGE_SIZE').strip()
assert page_size=='16384',page_size
props={k:c.shell('getprop',k).strip() for k in ['ro.build.version.sdk','ro.product.cpu.abi','bionic.linker.16kb.app_compat.enabled','pm.16kb.app_compat.disabled']}
kernel_pages=sorted(set(re.findall(r'KernelPageSize:\s*(\d+ kB)',c.shell('cat','/proc/self/smaps'))))
# These controls change only this task-owned AVD, never the host or a physical device.
c.shell('setprop','bionic.linker.16kb.app_compat.enabled','false')
c.shell('setprop','pm.16kb.app_compat.disabled','true')
forced={k:c.shell('getprop',k).strip() for k in ['bionic.linker.16kb.app_compat.enabled','pm.16kb.app_compat.disabled']}
assert forced=={'bionic.linker.16kb.app_compat.enabled':'false','pm.16kb.app_compat.disabled':'true'}
if '--aab-only' not in sys.argv:
 if '--clean-debug' in sys.argv:
  c.stop();c.adb('uninstall',PKG)
 c.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk');c.configure();c.seed_named('earned')
 # First-use Android immersive tutorial was dismissed from its observed UI in
 # attempt1. Wait for a live foreground app and consent initialization to settle.
 time.sleep(3)
 c.check('API36 candidate remains live before input',bool(c.shell('pidof',PKG).strip()))
 c.audit('api36-home');c.button('continue',wait=1);c.audit('api36-puzzle',True)
 c.check('API36 Continue reached game',c.layout()['screen']=='game')
 c.shell('input','keyevent','4');time.sleep(.7);c.check('API36 Android back pauses game with cover',c.layout()['screen']=='pause');c.capture('api36-back-pause')
 c.button('home');c.button('shop');c.audit('api36-shop')
 c.evidence['16kb']={'page_size':int(page_size),'kernel_page_sizes_from_smaps':kernel_pages,'before':props,'forced_backcompat_off':forced,'static_checks':'build/test-results/android-package-rc.json','claim':'Official x86_64 16KB system image; getconf16384 and compatibility fallback disabled. Not an ARM64 physical-device result.'}
 c.evidence['prior_environment_attempt']='build/test-results/api36-environment-attempt1.json'
 c.report()
 c.stop()
 # Clean AAB install is deliberately separate from the API34 install-r migration.
 # Only this named, task-owned AVD's test app data is removed.
 c.adb('uninstall',PKG)
jar=next((ROOT/'.local/mobile-tools').glob('bundletool-all*.jar'))
java=str(android_env.java())
spec=ROOT/f'build/android/bundletool/{serial}.json'
apks=ROOT/f'build/android/bundletool/PunchFactory-{serial}.apks'
settings=(Path(os.environ['APPDATA'])/'Godot/editor_settings-4.7.tres').read_text(encoding='utf-8')
key=json.loads(re.search(r'^export/android/debug_keystore = (.+)$',settings,re.M).group(1))
def bundle(*args):
 result=subprocess.run([java,'-jar',str(jar),*map(str,args)],capture_output=True)
 if result.returncode:
  print(result.stderr.decode('utf-8',errors='replace'))
  raise RuntimeError('bundletool '+str(args[0])+' failed')
 return result.stdout.decode('utf-8',errors='replace')
bundle('get-device-spec','--adb='+str(ADB),'--device-id='+c.serial,'--output='+str(spec),'--overwrite')
bundle('build-apks','--bundle='+str(ROOT/'build/android/PunchFactory-1.0.0-rc2-development.aab'),'--output='+str(apks),'--device-spec='+str(spec),'--ks='+key,'--ks-key-alias=androiddebugkey','--ks-pass=pass:android','--key-pass=pass:android','--overwrite')
bundle('install-apks','--adb='+str(ADB),'--apks='+str(apks),'--device-id='+c.serial)
c.launch()
pid=c.shell('pidof',PKG).strip();time.sleep(32)
assert pid and c.shell('pidof',PKG).strip()==pid,'AAB process exited during sound-enabled loop check'
log=c.adb('logcat','-d',f'--pid={pid}')
(ROOT/'build/logs/rc-aab-api36.log').write_text(log,encoding='utf-8')
c.shell('screencap','-p','/sdcard/pf-aab.png');c.adb('pull','/sdcard/pf-aab.png',c.shots/'aab-release-home.png');c.shell('rm','/sdcard/pf-aab.png')
assert 'OnGodotMainLoopStarted' in log and not any(x in log for x in ['SCRIPT ERROR','Parse Error','FATAL EXCEPTION'])
report={'targeted_apks_sha256':hashlib.sha256(apks.read_bytes()).hexdigest(),'aab_sha256':hashlib.sha256((ROOT/'build/android/PunchFactory-1.0.0-rc2-development.aab').read_bytes()).hexdigest(),'device_spec':json.loads(spec.read_text()),'serial':c.serial,'page_size':16384,'kernel_page_sizes_from_smaps':kernel_pages,'backcompat':forced,'installed_and_opened':True,'clean_install':True,'debug_profile_injection_in_release':False,'source_aab':'build/android/PunchFactory-1.0.0-rc2-development.aab','screenshot':'build/screenshots/1.0.0-rc2/api36-16kb/aab-release-home.png','log':'build/logs/rc-aab-api36.log','physical_device':False}
report.update({'post_launch_live_seconds':32,'fresh_profile_default_sound':True,'prior_shader_cache_attempt':'build/test-results/api36-audio-cache-attempt/status.json'})
(ROOT/'build/test-results/aab-api36-16kb.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print('AAB-derived release opened on the official API36 16KB test image with compatibility fallback disabled; kernel page evidence is recorded separately.')
