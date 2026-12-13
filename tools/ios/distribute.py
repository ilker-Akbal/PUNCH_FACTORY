"""Manual TestFlight delivery from main. No Apple app creation or App Review submission."""
import base64
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import subprocess
import sys
import tempfile
from contextlib import contextmanager

from cryptography.hazmat.primitives import serialization, hashes
from cryptography.hazmat.primitives.serialization.pkcs12 import load_key_and_certificates
from cryptography.x509.oid import NameOID
from connect import Connect
from verify import ROOT, CONFIG, EVIDENCE, verify

REQUIRED = ('IOS_DISTRIBUTION_P12_BASE64', 'IOS_DISTRIBUTION_PASSWORD',
            'IOS_APPSTORE_PROFILE_BASE64', 'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY_BASE64')
TEAM = CONFIG['team_id']
BUNDLE = CONFIG['bundle_id']
STATE = EVIDENCE / 'testflight.json'
RECORD = {'app_id':CONFIG['app_id'], 'version':CONFIG['version'], 'uploaded':False,
          'processing':'NOT_QUERIED', 'source':os.getenv('GITHUB_SHA')}


def save(**data):
    RECORD.update(data)
    STATE.write_text(json.dumps(RECORD, indent=2))
    print(json.dumps(data), flush=True)


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def run(*args, label, env=None):
    # Never forward raw keychain, Xcode signing or transporter output to logs.
    p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
    require(p.returncode == 0, f'{label} failed (exit {p.returncode})')
    return p.stdout


def validate_identity(profile, p12, password):
    private, certificate, _ = load_key_and_certificates(p12, password.encode())
    require(private is not None and certificate is not None, 'Missing private key or certificate in PKCS#12')
    require(private.public_key().public_numbers() == certificate.public_key().public_numbers(),
            'Certificate and private key do not match')
    subject = certificate.subject
    team = [a.value for a in subject.get_attributes_for_oid(NameOID.ORGANIZATIONAL_UNIT_NAME)]
    common = [a.value for a in subject.get_attributes_for_oid(NameOID.COMMON_NAME)]
    require(team == [TEAM] and any(n.startswith('Apple Distribution:') for n in common),
            'Expected an Apple Distribution identity for this team')
    now = dt.datetime.now(dt.timezone.utc)
    require(certificate.not_valid_before_utc <= now < certificate.not_valid_after_utc, 'Certificate outside validity period')
    require(profile['ExpirationDate'].replace(tzinfo=dt.timezone.utc) > now, 'Profile expired')
    require(profile['TeamIdentifier'] == [TEAM] and 'iOS' in profile['Platform'], 'Unexpected provisioning team or platform')
    ent = profile['Entitlements']
    require(ent['application-identifier'] == TEAM + '.' + BUNDLE and ent['com.apple.developer.team-identifier'] == TEAM,
            'Provisioning profile belongs to another app or team')
    require(ent.get('beta-reports-active') is True and not ent.get('get-task-allow') and
            not profile.get('ProvisionsAllDevices') and 'ProvisionedDevices' not in profile, 'App Store profile required')
    require(certificate.public_bytes(serialization.Encoding.DER) in profile['DeveloperCertificates'],
            'Distribution certificate is absent from provisioning profile')
    require(re.fullmatch(r'[0-9A-Fa-f-]{36}', profile['UUID']), 'Invalid provisioning UUID')
    return certificate.fingerprint(hashes.SHA1()).hex().upper()


@contextmanager
def signing_chain(tmp, p12_path, password, profile_path, profile_id, fingerprint):
    sec = lambda *args: run('security', *args, label='Temporary signing keychain')
    previous = re.findall(r'"([^"]+)"', sec('list-keychains','-d','user').decode())
    require(previous, 'Missing original keychain search list')
    keychain = str(tmp / 'build.keychain-db')
    secret = secrets.token_urlsafe(40)
    profiles = Path.home() / 'Library/Developer/Xcode/UserData/Provisioning Profiles'
    profiles.mkdir(parents=True, exist_ok=True)
    installed = profiles / (profile_id + '.mobileprovision')
    require(not installed.exists(), 'Refusing to replace an installed profile')
    sec('create-keychain','-p',secret,keychain)
    try:
        sec('set-keychain-settings','-lut','3600',keychain)
        sec('unlock-keychain','-p',secret,keychain)
        sec('import',p12_path,'-k',keychain,'-P',password,'-T','/usr/bin/codesign','-T','/usr/bin/security')
        sec('set-key-partition-list','-S','apple-tool:,apple:,codesign:','-s','-k',secret,keychain)
        sec('list-keychains','-d','user','-s',keychain,*previous)
        require(fingerprint in sec('find-identity','-v','-p','codesigning',keychain).decode(), 'Untrusted Apple identity')
        installed.write_bytes(profile_path.read_bytes())
        yield
    finally:
        installed.unlink(missing_ok=True)
        try:
            sec('list-keychains','-d','user','-s',*previous)
        finally:
            sec('delete-keychain',keychain)


def verify_signature(tmp, app, number, kind, uuid, fingerprint):
    verify(app, kind, number)
    run('codesign','--verify','--deep','--strict',app,label='Signature check')
    ent = plistlib.loads(run('codesign','-d','--entitlements',':-',app,label='Signed entitlements'))
    require(ent['application-identifier'] == TEAM + '.' + BUNDLE and
            ent.get('com.apple.developer.team-identifier') == TEAM and not ent.get('get-task-allow'),
            'Incorrect signed entitlements')
    run('codesign','-d','--extract-certificates',str(tmp / kind),app,label='Extract signing certificate')
    require(hashlib.sha1((tmp / (kind+'0')).read_bytes()).hexdigest().upper() == fingerprint, 'Wrong signing leaf')
    embedded = plistlib.loads(run('security','cms','-D','-i',app/'embedded.mobileprovision',label='Read embedded profile'))
    require(embedded['UUID']==uuid, 'Embedded profile changed')


def archive_export(tmp, number, profile_id, fingerprint):
    project = ROOT/'build/ios/device/xcode/PunchFactory.xcodeproj'
    archive = tmp/'PunchFactory.xcarchive'
    run('xcodebuild','archive','-project',project,'-scheme','PunchFactory','-configuration','Release',
        '-destination','generic/platform=iOS','-archivePath',archive,'-derivedDataPath',tmp/'archive-data',
        '-clonedSourcePackagesDirPath',Path(os.environ['RUNNER_TEMP'])/'pf-godot/packages',
        '-disableAutomaticPackageResolution', 'ARCHS=arm64', 'CODE_SIGN_STYLE=Manual',
        'DEVELOPMENT_TEAM='+TEAM, 'CODE_SIGN_IDENTITY=Apple Distribution',
        'PROVISIONING_PROFILE_SPECIFIER='+profile_id, 'CURRENT_PROJECT_VERSION='+str(number),
        'MARKETING_VERSION='+CONFIG['version'],label='Signed archive')
    verify_signature(tmp,archive/'Products/Applications/PunchFactory.app',number,'archive',profile_id,fingerprint)
    options = tmp/'ExportOptions.plist'
    options.write_bytes(plistlib.dumps(dict(method='app-store-connect',destination='export',teamID=TEAM,
        provisioningProfiles={BUNDLE:profile_id},signingCertificate=fingerprint,signingStyle='manual',
        manageAppVersionAndBuildNumber=False,uploadSymbols=True)))
    run('xcodebuild','-exportArchive','-archivePath',archive,'-exportOptionsPlist',options,
        '-exportPath',tmp/'ipa',label='IPA export')
    ipa, = (tmp/'ipa').glob('*.ipa')
    run('ditto','-x','-k',ipa,tmp/'extracted',label='Extract IPA')
    app, = (tmp/'extracted/Payload').glob('*.app')
    verify_signature(tmp,app,number,'ipa',profile_id,fingerprint)
    require((app/'PunchFactory.pck').read_bytes() == (ROOT/'build/ios/device/xcode/PunchFactory.pck').read_bytes(),
            'IPA does not contain the tested device resources')
    save(archive_signature_verified=True,ipa_signature_verified=True,ipa_sha256=hashlib.sha256(ipa.read_bytes()).hexdigest())
    target = ROOT / 'build/ios/distribution'
    target.mkdir(exist_ok=False)
    ipa = ipa.rename(target / f'PunchFactory-{number}.ipa')
    run('ditto','-c','-k','--keepParent',archive,target/'PunchFactory.xcarchive.zip',label='Archive packaging')
    return ipa


def deliver(tmp, values):
    def decode(name):
        return base64.b64decode(''.join(values[name].split()), validate=True)
    key_id, issuer = values['ASC_KEY_ID'], values['ASC_ISSUER_ID']
    require(re.fullmatch('[A-Z0-9]{10}', key_id) and re.fullmatch('[0-9a-fA-F-]{36}',issuer), 'Invalid team API key metadata')
    p12 = tmp/'dist.p12'
    p12.write_bytes(decode('IOS_DISTRIBUTION_P12_BASE64'))
    mobile = tmp/'store.mobileprovision'
    mobile.write_bytes(decode('IOS_APPSTORE_PROFILE_BASE64'))
    profile = plistlib.loads(run('security','cms','-D','-i',mobile,label='Read provisioning profile'))
    password = values['IOS_DISTRIBUTION_PASSWORD']
    fingerprint = validate_identity(profile,p12.read_bytes(),password)
    private = decode('ASC_PRIVATE_KEY_BASE64')
    (tmp/('AuthKey_'+key_id+'.p8')).write_bytes(private)
    client = Connect(CONFIG,key_id,issuer,private)
    number = client.first_unused()
    save(build=number,existing_record_verified=True,processing='NOT_UPLOADED')
    with signing_chain(tmp,p12,password,mobile,profile['UUID'],fingerprint):
        ipa = archive_export(tmp,number,profile['UUID'],fingerprint)
    require(client.first_unused() == number, 'Another upload has used this number. Start a fresh delivery.')
    run('xcrun','altool','--upload-app','--type','ios','--file',ipa,'--apiKey',key_id,'--apiIssuer',issuer,
        '--output-format','json',env={**os.environ,'API_PRIVATE_KEYS_DIR':str(tmp)},label='App Store Connect upload')
    save(uploaded=True,processing='AWAITING_APPLE')
    client.check_processing(number,save)


def main():
    EVIDENCE.mkdir(parents=True,exist_ok=True)
    values = {name:os.environ.pop(name,'') for name in REQUIRED}
    missing = [k for k,v in values.items() if not v]
    if missing:
        save(status='SIGNING_BLOCKED',missing=missing)
        return 2 if '--deliver' in sys.argv else 0
    if '--deliver' not in sys.argv:
        save(status='CONFIGURED_NOT_REQUESTED')
        return 0
    require(os.environ.get('GITHUB_REF') == 'refs/heads/main' and
            os.environ.get('GITHUB_EVENT_NAME') == 'workflow_dispatch' and
            os.environ.get('GITHUB_REPOSITORY') == 'ilker-Akbal/PUNCH_FACTORY', 'Manual delivery from main only')
    os.umask(0o077)
    with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as path:
        deliver(Path(path),values)
    save(status='APPLE_PROCESSING_VALID')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (RuntimeError,TimeoutError) as error:
        save(status='DELIVERY_INCOMPLETE',reason=str(error))
        sys.exit(1)
    except Exception as error:
        save(status='DELIVERY_INCOMPLETE',reason=type(error).__name__)
        sys.exit(1)
