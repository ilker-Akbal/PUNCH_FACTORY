"""Check the built app itself, including its actual Mach-O platform and bundled resources."""
import hashlib
import json
import plistlib
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT / "native/ios/application.json").read_text())
EVIDENCE = ROOT / "build/ios/evidence"


def verify(app, kind, number):
    plist = plistlib.loads((app / "Info.plist").read_bytes())
    expected = {
        "CFBundleIdentifier": CONFIG["bundle_id"], "CFBundleVersion": str(number),
        "CFBundleShortVersionString": CONFIG["version"], "CFBundleDisplayName": "PUNCH FACTORY",
        "GADApplicationIdentifier": CONFIG["test_gad_app_id"], "GADDelayAppMeasurementInit": True,
        "MinimumOSVersion": CONFIG["minimum_ios"],
        "DTPlatformName": "iphonesimulator" if kind == "simulator" else "iphoneos",
    }
    for key, target in expected.items():
        if plist.get(key) != target:
            raise ValueError(f"Unexpected {key}: {plist.get(key)!r}, expected {target!r}")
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
    assert len(pck) > 100000 and (b'ios_check.gd' in pck) == (kind == 'simulator')
    manifests = [str(p.relative_to(app)) for p in app.rglob("PrivacyInfo.xcprivacy")]
    assert "PrivacyInfo.xcprivacy" in manifests
    for framework in ("GoogleMobileAds", "UserMessagingPlatform"):
        root = f"Frameworks/{framework}.framework"
        assert f"{root}/PrivacyInfo.xcprivacy" in manifests and (app / root / framework).is_file()
    for path in manifests:
        plistlib.loads((app / path).read_bytes())
    versions = json.loads((EVIDENCE / f"packages-{'simulator' if kind == 'simulator' else 'device'}.json").read_text())
    pins = {p['identity']: p['state']['version'] for p in versions['pins']}
    assert pins['swift-package-manager-google-mobile-ads'] == CONFIG['google_mobile_ads']
    assert pins['swift-package-manager-google-user-messaging-platform'] == CONFIG['ump']
    result = dict(kind=kind, identity=expected, architectures=archs, families=plist['UIDeviceFamily'],
                  sdk=plist['DTSDKName'], privacy_manifests=manifests, packages=pins,
                  executable_sha256=hashlib.sha256(binary).hexdigest(), pck_sha256=hashlib.sha256(pck).hexdigest())
    (EVIDENCE / f"{kind}.json").write_text(json.dumps(result, indent=2))
    print(f"Verified {kind}: {expected['CFBundleIdentifier']} {CONFIG['version']} ({number}) {plist['DTSDKName']}")


if __name__ == "__main__":
    verify(Path(sys.argv[1]), sys.argv[2], int(sys.argv[3]))
