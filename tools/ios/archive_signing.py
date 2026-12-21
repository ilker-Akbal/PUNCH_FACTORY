"""Keep manual distribution settings on the application target only."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import uuid

from verify import ROOT, CONFIG, EVIDENCE

# Raw Xcode lines can contain keys, team names, paths, profile IDs and tokens.
# Only these literal categories and booleans may leave the process.
SIGNING_ISSUES = {
    'resource-profile': ('does not support provisioning profiles', 'does not support a provisioning profile'),
    'profile-missing': ('no profile for team', 'no profiles for', 'requires a provisioning profile',
                        "couldn't find any provisioning profiles", 'no provisioning profile'),
    'identity-missing': ('no signing certificate', 'no certificate for team', 'missing private key',
                         'no valid signing identities', 'no valid signing certificate'),
    'entitlement': ('doesn’t include the', "doesn't include the", 'entitlement', 'capability'),
    'profile-certificate': ('include signing certificate', 'expired', 'doesn’t match', "doesn't match"),
    'signing-style': ('conflicting provisioning settings', 'requires a development team'),
    'codesign': ('command codesign failed', 'errsecinternalcomponent', 'unable to build chain'),
    'dependency': ('could not resolve package', 'package resolution', 'package.resolved', 'package graph'),
    'link': ('linker command failed', 'undefined symbols', 'library not found', 'framework not found'),
    'resources': ('multiple commands produce', 'missing package product', 'input file cannot be found'),
    'disk': ('no space left on device',),
    'export': ('error: exportarchive', 'distribution failed'),
}


def categories(output):
    found = set()
    for raw in output.splitlines():
        line = raw[:16384].decode('utf-8', errors='replace').lower()
        if not any(token in line for token in ('error:', 'failed', 'errsecinternalcomponent')):
            continue
        for name, patterns in SIGNING_ISSUES.items():
            if any(pattern in line for pattern in patterns):
                found.add(name)
    return sorted(found)


def resource_targets(output):
    # Never emit an arbitrary dependency name from a diagnostic.
    lines = [line.lower() for line in output.splitlines()
             if b'does not support provisioning profile' in line.lower()]
    return [name for name in ('Firebase', 'GoogleSignIn', 'GoogleMobileAds', 'GoogleUtilities',
                              'GTMSessionFetcher', 'AppAuth', 'GTMAppAuth')
            if any(name.lower().encode() in line for line in lines)]


def settings(number, profile_id, derived):
    # No global signing override. Only the generated PunchFactory target
    # references this user-defined build setting.
    if str(uuid.UUID(profile_id)).lower() != profile_id.lower() or not 0 < number < 10**18:
        raise ValueError('Invalid archive setting')
    return ['-project', ROOT/'build/ios/device/xcode/PunchFactory.xcodeproj',
            '-scheme', 'PunchFactory', '-configuration', 'Release',
            '-destination', 'generic/platform=iOS', '-derivedDataPath', derived,
            '-clonedSourcePackagesDirPath', Path(os.environ['RUNNER_TEMP'])/'pf-godot/packages',
            '-disableAutomaticPackageResolution', 'ARCHS=arm64', 'PF_APP_PROFILE='+profile_id,
            'CURRENT_PROJECT_VERSION='+str(number), 'MARKETING_VERSION='+CONFIG['version']]


def check_effective(rows, profile_id):
    apps = [row for row in rows if row['target'] == 'PunchFactory']
    if len(apps) != 1:
        raise ValueError('Expected one application target')
    required = dict(PRODUCT_BUNDLE_IDENTIFIER=CONFIG['bundle_id'], DEVELOPMENT_TEAM=CONFIG['team_id'],
                    CODE_SIGN_STYLE='Manual', CODE_SIGN_IDENTITY='Apple Distribution',
                    PROVISIONING_PROFILE_SPECIFIER=profile_id, PRODUCT_TYPE='com.apple.product-type.application')
    actual = apps[0]['buildSettings']
    if any(actual.get(k) != v for k, v in required.items()):
        raise ValueError('Unexpected application signing settings')
    for row in rows:
        if row['target'] != 'PunchFactory' and row['buildSettings'].get('PROVISIONING_PROFILE_SPECIFIER'):
            raise ValueError('Profile assigned to a dependency')


def probe(number, tmp):
    # Never import a key, install a profile or export an archive in this test.
    dummy = str(uuid.uuid4()).upper()
    args = settings(number, dummy, tmp/'derived')
    info = subprocess.run(['xcodebuild', *args, '-showBuildSettings', '-json'],
                          capture_output=True, timeout=240)
    if info.returncode:
        raise RuntimeError('Xcode could not query the Release target')
    check_effective(json.loads(info.stdout), dummy)
    results = dict(app_target_checked=True)
    legacy = [arg for arg in args if not str(arg).startswith('PF_APP_PROFILE=')]
    legacy.extend(['CODE_SIGN_STYLE=Manual', 'DEVELOPMENT_TEAM='+CONFIG['team_id'],
                   'CODE_SIGN_IDENTITY=Apple Distribution', 'PROVISIONING_PROFILE_SPECIFIER='+dummy])
    for mode, flags in [('global', legacy), ('app', args)]:
        p = subprocess.run(['xcodebuild', 'archive', '-dry-run', '-archivePath', tmp/(mode+'.xcarchive'),
                            *flags], capture_output=True, timeout=300)
        output = p.stdout+b'\n'+p.stderr
        results[mode] = dict(exit=p.returncode, categories=categories(output),
                             resource_families=resource_targets(output))
        if (tmp/(mode+'.xcarchive')/'Products').exists():
            raise RuntimeError('Unexpected archive during dry run')
    return results


def main():
    with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as name:
        result = probe(int(sys.argv[1]), Path(name))
    payload = json.dumps(result, sort_keys=True)
    (EVIDENCE/'archive-scope.json').write_text(payload+'\n', encoding='utf8')
    print('Synthetic profile dry run', payload, flush=True)
    check_probe(result['app'])


def check_probe(app):
    # With no signing inputs the only expected rejection is a missing
    # profile or identity. A real archive never takes this path.
    if 'resource-profile' in app['categories'] or app['resource_families']:
        raise RuntimeError('A resource bundle still inherits the application profile')
    issues = set(app['categories'])
    if app['exit'] == 0 and not issues:
        return
    if app['exit'] != 65 or not issues or issues - {'profile-missing', 'identity-missing'}:
        raise RuntimeError('Unexpected Xcode failure with synthetic profile')


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        sys.exit('Archive settings check failed: '+type(exc).__name__)
