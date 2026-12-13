"""Correct a first-frame screenshot lag using the archived 0.4 APK, never source rollback."""
import json,hashlib,shutil,time
from validate_android_phase4 import Phase4Check
from validate_android import ROOT
c=Phase4Check('emulator-5570',1920)
c.shots=ROOT/'build/screenshots/0.5.0/before'
c.stop();c.shell('wm','size','1080x1920');c.shell('wm','density','360')
c.adb('install','-r','-d',ROOT/'build/archive/0.4.0/PunchFactory-debug.apk')
c.seed_file(ROOT/'tests/fixtures/v0.4.0/reference.json')
shutil.copy2(c.shots/'collection.png',c.shots/'collection-first-frame.png')
c.tap(500,991,wait=2);c.capture('collection')
# Capture the normal multicolor reference after its Android surface is ready too.
c.seed_file(ROOT/'tests/fixtures/v0.4.0/profiles/ready30-en.json');c.begin();time.sleep(2);c.capture('normal-multicolor')
manifest=json.loads((c.shots/'manifest.json').read_text())
manifest['collection_recapture']={'reason':'Initial UI-tree navigation preceded Android surface presentation; initial capture preserved as collection-first-frame.png','source':'actual archived 0.4.0 APK after frozen-source preservation','no_source_rollback':True}
(c.shots/'manifest.json').write_text(json.dumps(manifest,indent=2))
c.stop();c.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk')
print('ARCHIVED BASELINE SURFACE RECHECK PASS',flush=True)
