"""Manual TestFlight delivery from main. No Apple app creation or App Review submission."""
import base64
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile

from cryptography import x509
from cryptography.hazmat.primitives import serialization, hashes
from cryptography.hazmat.primitives.serialization.pkcs12 import load_key_and_certificates
from cryptography.x509.oid import NameOID
from connect import Connect, PREVIOUS
from preflight import inspect, expected_number
from internal_beta import configure
from keychain import KeychainFailure, signing_chain, wrap_for_import
from verify import ROOT, CONFIG, EVIDENCE, verify
from archive_signing import categories, resource_targets, settings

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


def run(*args, label, env=None, cwd=None):
    # Never forward raw keychain, Xcode signing or transporter output to logs.
    p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env, cwd=cwd)
    if p.returncode and label in ('Signed archive', 'IPA export'):
        output = p.stdout+b'\n'+p.stderr
        save(xcode_failure=dict(stage=label, exit=p.returncode, categories=categories(output) or ['unclassified'],
                                resource_families=resource_targets(output)))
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
    require(ent.get('com.apple.developer.applesignin') == ['Default'], 'Sign in with Apple entitlement required')
    require(ent.get('beta-reports-active') is True and ent.get('get-task-allow') is False and
            not profile.get('ProvisionsAllDevices') and 'ProvisionedDevices' not in profile, 'App Store profile required')
    require(certificate.public_bytes(serialization.Encoding.DER) in profile['DeveloperCertificates'],
            'Distribution certificate is absent from provisioning profile')
    require(re.fullmatch(r'[0-9A-Fa-f-]{36}', profile['UUID']), 'Invalid provisioning UUID')
    return certificate


def verify_signing_leaf(tmp, app, expected):
    # Apple TN3161: codesign0 is the signer. Never reuse output from an earlier verification.
    target = app.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix='signer-', dir=tmp) as directory:
        run('codesign', '--display', '--extract-certificates', target,
            cwd=directory, label='Extract signing certificate')
        leaf = Path(directory) / 'codesign0'
        require(not leaf.is_symlink() and leaf.is_file(), 'Signing leaf missing')
        der = leaf.read_bytes()
        require(der, 'Signing leaf empty')
        try:
            signer = x509.load_der_x509_certificate(der)
        except ValueError:
            raise RuntimeError('Invalid signing leaf DER') from None
        require(signer.fingerprint(hashes.SHA1()) == expected.fingerprint(hashes.SHA1()) and
                signer.fingerprint(hashes.SHA256()) == expected.fingerprint(hashes.SHA256()) and
                der == expected.public_bytes(serialization.Encoding.DER), 'Wrong signing leaf')


def verify_signature(tmp, app, number, kind, uuid, certificate):
    verify(app, kind, number)
    run('codesign','--verify','--deep','--strict',app,label='Signature check')
    ent = plistlib.loads(run('codesign','-d','--entitlements',':-',app,label='Signed entitlements'))
    require(ent['application-identifier'] == TEAM + '.' + BUNDLE and
            ent.get('com.apple.developer.team-identifier') == TEAM and ent.get('get-task-allow') is False and
            ent.get('com.apple.developer.applesignin') == ['Default'],
            'Incorrect signed entitlements')
    verify_signing_leaf(tmp, app, certificate)
    embedded = plistlib.loads(run('security','cms','-D','-i',app/'embedded.mobileprovision',label='Read embedded profile'))
    require(embedded['UUID']==uuid and embedded['TeamIdentifier']==[TEAM] and
            certificate.public_bytes(serialization.Encoding.DER) in embedded['DeveloperCertificates'] and
            embedded['Entitlements'].get('com.apple.developer.applesignin')==['Default'] and
            embedded['Entitlements']['application-identifier']==ent['application-identifier'] and
            embedded['Entitlements'].get('get-task-allow') is False and
            'ProvisionedDevices' not in embedded and not embedded.get('ProvisionsAllDevices'),
            'Embedded profile changed')
    save(**{kind + '_signature_verified': True})


def archive_export(tmp, number, profile_id, certificate):
    archive = tmp/'PunchFactory.xcarchive'
    run('xcodebuild','archive','-archivePath',archive,
        *settings(number, profile_id, tmp/'archive-data'), label='Signed archive')
    verify_signature(tmp,archive/'Products/Applications/PunchFactory.app',number,'archive',profile_id,certificate)
    options = tmp/'ExportOptions.plist'
    options.write_bytes(plistlib.dumps(dict(method='app-store-connect',destination='export',teamID=TEAM,
        provisioningProfiles={BUNDLE:profile_id},signingCertificate=certificate.fingerprint(hashes.SHA1()).hex().upper(),
        signingStyle='manual',testFlightInternalTestingOnly=False,
        manageAppVersionAndBuildNumber=False,uploadSymbols=True)))
    run('xcodebuild','-exportArchive','-archivePath',archive,'-exportOptionsPlist',options,
        '-exportPath',tmp/'ipa',label='IPA export')
    ipa, = (tmp/'ipa').glob('*.ipa')
    run('ditto','-x','-k',ipa,tmp/'extracted',label='Extract IPA')
    app, = (tmp/'extracted/Payload').glob('*.app')
    verify_signature(tmp,app,number,'ipa',profile_id,certificate)
    require((app/'PunchFactory.pck').read_bytes() == (ROOT/'build/ios/device/xcode/PunchFactory.pck').read_bytes(),
            'IPA does not contain the tested device resources')
    save(ipa_sha256=hashlib.sha256(ipa.read_bytes()).hexdigest())
    target = ROOT / 'build/ios/distribution'
    target.mkdir(exist_ok=False)
    ipa = ipa.rename(target / f'PunchFactory-{number}.ipa')
    run('ditto','-c','-k','--keepParent',archive,target/'PunchFactory.xcarchive.zip',label='Archive packaging')
    return ipa


def reviewed_number(state, source, raw):
    number = expected_number(raw)
    if (not source or state.get('source') != source or state.get('eligible') is not True
            or state.get('app_id') != CONFIG['app_id'] or state.get('version') != CONFIG['version']
            or state.get('pending_transfers') != 0 or state.get('target') != number
            or state.get('target_builds') != 0 or state.get('target_uploads') != 0
            or state.get('remove_ads_verified') is not True or state.get('consumables_verified') != 6
            or state.get('previous_build') != PREVIOUS or state.get('previous_processing') != 'VALID'
            or state.get('previous_internal') != 'IN_BETA_TESTING'
            or state.get('previous_in_group') is not True or state.get('previous_group_has_testers') is not True):
        raise RuntimeError('Missing or mismatched TestFlight preflight')
    return number


def recheck_delivery(client, approved, previous, group):
    if inspect(client, save, approved) != (previous, group):
        raise RuntimeError('Previous TestFlight build or group changed')


def deliver(tmp, values):
    approved = reviewed_number(json.loads((EVIDENCE/'apple-preflight.json').read_text()),
                               os.getenv('GITHUB_SHA'), os.getenv('PF_EXPECTED_BUILD'))
    def decode(name):
        return base64.b64decode(''.join(values[name].split()), validate=True)
    key_id, issuer = values['ASC_KEY_ID'], values['ASC_ISSUER_ID']
    require(re.fullmatch('[A-Z0-9]{10}', key_id) and re.fullmatch('[0-9a-fA-F-]{36}',issuer), 'Invalid team API key metadata')
    p12 = decode('IOS_DISTRIBUTION_P12_BASE64')
    mobile = tmp/'store.mobileprovision'
    mobile.write_bytes(decode('IOS_APPSTORE_PROFILE_BASE64'))
    profile = plistlib.loads(run('security','cms','-D','-i',mobile,label='Read provisioning profile'))
    password = values['IOS_DISTRIBUTION_PASSWORD']
    certificate = validate_identity(profile,p12,password)
    fingerprint = certificate.fingerprint(hashes.SHA1()).hex().upper()
    private = decode('ASC_PRIVATE_KEY_BASE64')
    (tmp/('AuthKey_'+key_id+'.p8')).write_bytes(private)
    client = Connect(CONFIG,key_id,issuer,private)
    previous_id, group = inspect(client, save, approved)
    number = client.target
    save(build=number,existing_record_verified=True,processing='NOT_UPLOADED')
    payload, transfer_password = wrap_for_import(p12, password)
    stages = []
    try:
        with signing_chain(tmp, payload, transfer_password, fingerprint, stages, profile=(mobile, profile['UUID'])):
            recheck_delivery(client, approved, previous_id, group)
            ipa = archive_export(tmp,number,profile['UUID'],certificate)
    finally:
        save(keychain=stages)
    recheck_delivery(client, approved, previous_id, group)
    save(upload_attempted=True, processing='UPLOAD_UNCONFIRMED')
    try:
        run('xcrun','altool','--upload-app','--type','ios','--file',ipa,'--apiKey',key_id,'--apiIssuer',issuer,
            '--output-format','json',env={**os.environ,'API_PRIVATE_KEYS_DIR':str(tmp)},label='App Store Connect upload')
        save(uploaded=True,processing='AWAITING_APPLE')
        build_id = client.check_processing(number, save)
        product = json.loads((ROOT/'data/store_catalog.json').read_text())['platform_products']['ios']
        configure(client, number, build_id, previous_id, product, save, expected_group=group)
        require(client.prior_release()==previous_id, 'Previous build changed')
        save(previous_preserved=True)
    except Exception:
        # Do not replay altool or metadata writes after an uncertain response.
        try:
            client.inspect_target(save)
        except Exception as exc:
            save(reconciliation_error=type(exc).__name__)
        raise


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
    require(os.environ.get('GITHUB_RUN_ATTEMPT') == '1', 'A rerun cannot submit a build')
    os.umask(0o077)
    with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as path:
        deliver(Path(path),values)
    save(status='APPLE_PROCESSING_VALID')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except KeychainFailure as error:
        save(status='DELIVERY_INCOMPLETE', failed_stage=str(error))
        sys.exit(1)
    except (RuntimeError,TimeoutError) as error:
        save(status='DELIVERY_INCOMPLETE',reason=str(error))
        sys.exit(1)
    except Exception as error:
        save(status='DELIVERY_INCOMPLETE',reason=type(error).__name__)
        sys.exit(1)
