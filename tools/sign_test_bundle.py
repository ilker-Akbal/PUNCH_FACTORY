"""Apply only the existing Android debug identity, pinned to this build's APK."""
import os, json, hashlib, re, subprocess, zipfile
from verify_packages import ROOT, JAVA, SDK
from service_config import internal

def run(cmd,env=None):
    result=subprocess.run(cmd,env=env,capture_output=True,timeout=90,creationflags=subprocess.CREATE_NO_WINDOW)
    if result.returncode:raise SystemExit('Debug signature check failed: '+cmd[0].name)
    return result.stdout

def sign():
    out=ROOT/'build/b52/packages'
    app=out/'android/PunchFactory-5.2.apk'
    bundle=out/'android/PunchFactory-5.2-test.aab'
    dst=out/'android/PunchFactory-5.2-test-signed.aab'
    assert not dst.exists() and dst.resolve()==dst
    manifest=json.loads((out/'bundle.json').read_text())
    assert hashlib.sha256(bundle.read_bytes()).hexdigest()==manifest['files'][bundle.name]
    with zipfile.ZipFile(bundle) as z:
        internal(json.loads(z.read('assetPackInstallTime/assets/data/mobile_services.json')))
        assert not any(f.startswith('META-INF/') for f in z.namelist())
    godot=ROOT.home()/'AppData/Roaming/Godot'
    cfg=(godot/'editor_settings-4.7.tres').read_text('utf8')
    def field(name):
        return json.loads(re.search('^export/android/'+name+r'\s*=\s*(".*?")\s*$',cfg,re.M)[1])
    key=type(ROOT)(field('debug_keystore')).resolve(strict=True)
    assert key in (godot/'keystores/debug.keystore',ROOT.home()/'.android/debug.keystore')
    environment={**os.environ,'PF_TEMP_DEBUG':field('debug_keystore_pass')}
    java=JAVA.parent
    provider=[java/'keytool.exe','-J-Duser.language=en']
    apk=run([JAVA,'-jar',SDK/'lib/apksigner.jar','verify','--print-certs',app]).decode()
    fingerprint=re.search('Signer #1 certificate SHA-256 digest: ([0-9a-f]{64})',apk)[1]
    assert 'godot' in apk.lower() and fingerprint==json.loads((out.parent/'debug-fingerprints.json').read_text())['SHA-256'].replace(':','').lower()
    alias='androiddebugkey'
    cert=run([*provider,'-exportcert','-keystore',key,'-storepass:env','PF_TEMP_DEBUG','-alias',alias],environment)
    assert hashlib.sha256(cert).hexdigest()==fingerprint
    run([java/'jarsigner.exe','-keystore',key,'-storepass:env','PF_TEMP_DEBUG','-keypass:env','PF_TEMP_DEBUG',
         '-signedjar',dst,bundle,alias],environment)
    verified=run([java/'jarsigner.exe','-J-Duser.language=en','-verify',dst])
    assert b'jar verified.' in verified
    leaf=run([*provider,'-printcert','-jarfile',dst]).decode(errors='replace')
    assert fingerprint in leaf.lower().replace(':','')
    manifest['debug_signer_matches_apk']=True
    manifest['files'][dst.name]=hashlib.sha256(dst.read_bytes()).hexdigest()
    (out/'bundle.json').write_text(json.dumps(manifest,indent=2))
    print('Signed test AAB, debug certificate matches the isolated APK.')
if __name__=='__main__':sign()
