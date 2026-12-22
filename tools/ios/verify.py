"""Check the built app itself, including its actual Mach-O platform and bundled resources."""
import hashlib
import os
from client import validate as validate_descriptor
import json
import plistlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT / "native/ios/application.json").read_text())
EVIDENCE = ROOT / "build/ios/evidence"


def check_store_resources(pck, kind):
    """Verify the package itself, including the device-to-IPA chain."""
    if kind not in {"simulator", "device", "archive", "ipa"}:
        raise ValueError("Unknown iOS artifact")
    simulator = kind == "simulator"
    required = ((b'internal_ads', b'"environment": "official_test_ads"', b'"ios_store": "catalog"', b'ios_check.gd')
                if simulator else (b'ios_production_iap', b'store_distribution', b'"environment": "distribution"',
                                   b'"ios_store": "production"', b'"account_store_ready": true'))
    excluded = (b'validate_sandbox.gd', b'validate_packs.gd', b'fixture price', b'ios_sandbox_iap') + (
        (b'ios_production_iap', b'store_distribution') if simulator else
        (b'internal_ads', b'ios_check.gd', b'ca-app-pub-3940256099942544/', b'ca-app-pub-3940256099942544~',
         b'"ios_store": "sandbox"', b'"environment": "official_test_ads"', b'verified_sandbox_cloud'))
    if any(x in pck for x in excluded) or not all(x in pck for x in required):
        raise ValueError("Unexpected iOS commerce or ad mode")
    digest = hashlib.sha256(pck).hexdigest()
    if kind in {"archive", "ipa"}:
        device = json.loads((EVIDENCE / "device.json").read_text(encoding="utf-8"))
        if digest != device["pck_sha256"]:
            raise ValueError("Device PCK changed after validation")
    return digest


def privacy_inventory(app, manifests):
    # Union by category and purpose. Keep component sources to explain
    # conflicts. A declaration does not prove an SDK sent a network request.
    linked, domains, reasons, tracking = {}, set(), {}, []
    for path in sorted(manifests):
        data = plistlib.loads((app / path).read_bytes())
        if data.get('NSPrivacyTracking') is True:
            tracking.append(path)
        domains.update(data.get('NSPrivacyTrackingDomains', []))
        for row in data.get('NSPrivacyCollectedDataTypes', []):
            name = row['NSPrivacyCollectedDataType']
            item = linked.setdefault(name, dict(linked=False, tracking=False, purposes=[], sources=[],
                                                tracking_sources=[]))
            item['linked'] |= row.get('NSPrivacyCollectedDataTypeLinked') is True
            if row.get('NSPrivacyCollectedDataTypeTracking') is True:
                item['tracking'] = True
                item['tracking_sources'].append(path)
            item['sources'].append(path)
            item['purposes'] = sorted(set(item['purposes']).union(row.get('NSPrivacyCollectedDataTypePurposes', [])))
        for row in data.get('NSPrivacyAccessedAPITypes', []):
            category = row['NSPrivacyAccessedAPIType']
            reasons[category] = sorted(set(reasons.get(category, [])).union(row.get('NSPrivacyAccessedAPITypeReasons', [])))
    return dict(manifest_count=len(manifests), declared_data=linked, required_reasons=reasons,
                tracking_sources=tracking, tracking_domains=sorted(domains))


def production_config():
    sys.path.insert(0, str(ROOT/'tools'))
    try:
        from service_config import distribution_settings
        return distribution_settings(json.loads((ROOT/'data/mobile_services.json').read_text()),CONFIG["bundle_id"])
    finally:
        sys.path.pop(0)


def verify(app, kind, number):
    config = None if kind == 'simulator' else production_config()
    plist = plistlib.loads((app / "Info.plist").read_bytes())
    expected = {
        "CFBundleIdentifier": CONFIG["bundle_id"], "CFBundleVersion": str(number),
        "CFBundleShortVersionString": CONFIG["version"], "CFBundleDisplayName": "PUNCH FACTORY",
        "GADApplicationIdentifier": CONFIG["test_gad_app_id"] if not config else config["ad_slots"]["ios"]["app_id"], "GADDelayAppMeasurementInit": True,
        "MinimumOSVersion": CONFIG["minimum_ios"],
        "DTPlatformName": "iphonesimulator" if kind == "simulator" else "iphoneos",
    }
    for key, target in expected.items():
        if plist.get(key) != target:
            raise ValueError(f"Unexpected metadata field {key}")
    assert plist.get('FirebaseAppDelegateProxyEnabled') is False and plist.get('FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED') is True
    assert sorted(row['SKAdNetworkIdentifier'] for row in plist['SKAdNetworkItems'])==json.loads((ROOT/'native/ios/skadnetwork.json').read_text())['ids']
    descriptor=app/'GoogleService-Info.plist'
    if os.environ.get("PF_IOS_FIREBASE_PLIST"):
        if not descriptor.is_file() or descriptor.is_symlink():
            raise ValueError("Missing configured client")
        if plistlib.loads(descriptor.read_bytes()) != plistlib.loads(Path(os.environ["PF_IOS_FIREBASE_PLIST"]).read_bytes()):
            raise ValueError("Packaged descriptor changed")
    elif kind in ("archive", "ipa"):
        raise ValueError("Signed build requires the verified client")
    if descriptor.exists():
        validate_descriptor(descriptor.read_bytes())
        client=plistlib.loads(descriptor.read_bytes())
        if plist.get('PFGoogleRedirectScheme')!=client.get('REVERSED_CLIENT_ID'):
            raise ValueError("Invalid callback routing")
        assert client['PROJECT_ID']=='punch-factory' and client['BUNDLE_ID']==CONFIG['bundle_id']
        assert client['REVERSED_CLIENT_ID'] in [s for obj in plist['CFBundleURLTypes'] for s in obj['CFBundleURLSchemes']]
    assert sorted(plist["UIDeviceFamily"]) == [1, 2]
    assert set(plist["CFBundleLocalizations"]) == {"tr", "en"}
    assert all(plist[k]["CFBundlePrimaryIcon"]["CFBundleIconName"] for k in ("CFBundleIcons","CFBundleIcons~ipad"))
    assert int(plist["DTSDKName"].replace(expected["DTPlatformName"], "").split(".")[0]) >= 26
    exe = app / plist["CFBundleExecutable"]
    archs = subprocess.check_output(["lipo", "-archs", exe], text=True).split()
    assert archs == (["x86_64"] if kind == "simulator" else ["arm64"])
    binary = exe.read_bytes()
    assert b"PunchFactoryProxy" in binary and b"PunchFactoryMobile" in binary
    pck = (app / "PunchFactory.pck").read_bytes()
    assert len(pck) > 100000
    pck_digest = check_store_resources(pck, kind)
    if config:
        expected_json = (json.dumps(config, indent=2, sort_keys=True)+'\n').encode()
        if expected_json not in pck or b'com.ilkerakbal.punchfactory.remove_ads' not in pck:
            raise ValueError('Missing or modified release configuration')
        if b'ca-app-pub-3940256099942544/' in binary or b'ca-app-pub-3940256099942544~' in binary:
            raise ValueError('Demo placements in application executable')
    manifests = [str(p.relative_to(app)) for p in app.rglob("PrivacyInfo.xcprivacy")]
    assert "PrivacyInfo.xcprivacy" in manifests
    for framework in ("GoogleMobileAds", "UserMessagingPlatform"):
        root = f"Frameworks/{framework}.framework"
        assert f"{root}/PrivacyInfo.xcprivacy" in manifests and (app / root / framework).is_file()
    app_privacy = privacy_inventory(app, ['PrivacyInfo.xcprivacy'])
    for usage in ('UserID', 'GameplayContent', 'PurchaseHistory'):
        category = app_privacy['declared_data']['NSPrivacyCollectedDataType'+usage]
        if not category['linked'] or category['tracking'] or 'NSPrivacyCollectedDataTypePurposeAppFunctionality' not in category['purposes']:
            raise ValueError('Incomplete app privacy declaration')
    if 'CA92.1' not in app_privacy['required_reasons'].get('NSPrivacyAccessedAPICategoryUserDefaults', []):
        raise ValueError('Missing app preferences reason')
    inventory = privacy_inventory(app, manifests)
    inventory['app_only'] = app_privacy
    inventory['tracking_categories'] = sorted(k for k,v in inventory['declared_data'].items() if v['tracking'])
    inventory['att_usage_description'] = bool(plist.get('NSUserTrackingUsageDescription'))
    versions = json.loads((EVIDENCE / f"packages-{'simulator' if kind == 'simulator' else 'device'}.json").read_text())
    pins = {p['identity']: p['state']['version'] for p in versions['pins']}
    assert pins['swift-package-manager-google-mobile-ads'] == CONFIG['google_mobile_ads']
    assert pins['swift-package-manager-google-user-messaging-platform'] == CONFIG['ump']
    assert pins['firebase-ios-sdk']==CONFIG['firebase'] and pins['googlesignin-ios']==CONFIG['google_signin']
    result = dict(kind=kind, identity=expected, architectures=archs, families=plist['UIDeviceFamily'],
                  sdk=plist['DTSDKName'], privacy_manifests=manifests, privacy_inventory=inventory, packages=pins,
                  executable_sha256=hashlib.sha256(binary).hexdigest(), pck_sha256=pck_digest)
    (EVIDENCE / f"{kind}.json").write_text(json.dumps(result, indent=2))
    print(f"Verified {kind}: {expected['CFBundleIdentifier']} {CONFIG['version']} ({number}) {plist['DTSDKName']}")


if __name__ == "__main__":
    verify(Path(sys.argv[1]), sys.argv[2], int(sys.argv[3]))
