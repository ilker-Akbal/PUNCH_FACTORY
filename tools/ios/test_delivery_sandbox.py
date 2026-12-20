"""Offline staging and packaging checks. StoreKit is tested separately on Apple devices."""
import importlib.util
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import verify

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("ios_export", ROOT / "tools/configure_ios_export.py")
export = importlib.util.module_from_spec(spec)
spec.loader.exec_module(export)


class StorePackaging(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.tmp = Path(work.name)
        # Use real settings with only the files required to exercise staging.
        self.src = self.tmp / "src"
        for folder in ("data", "assets", "scripts", "scenes", "store/assets", "native/ios", "tools/ios"):
            (self.src / folder).mkdir(parents=True)
        for path in ("project.godot", "data/mobile_services.json", "tools/ios/ios_check.gd",
                     "native/ios/LICENSE", "store/assets/apple-icon-1024.png"):
            shutil.copyfile(ROOT / path, self.src / path)

    def stage(self, name, smoke=False, sandbox=False):
        out = self.tmp / name
        with patch.object(export, "ROOT", self.src):
            export.stage(out, 1, smoke, sandbox)
        config = json.loads((out / "data/mobile_services.json").read_text(encoding="utf8"))
        self.assertEqual(config["environment"], "official_test_ads")
        self.assertEqual(config["ios_bundle"], "com.ilkerakbal.punchfactory")
        self.assertFalse(any(config[k] for k in ("tracking", "live_traffic", "accounts", "apple_oauth", "api")))
        self.assertFalse({"prices", "mock_prices", "fake_prices"} & config.keys())
        self.assertFalse((out / "tools").exists())
        self.assertEqual((out / "ios_check.gd").exists(), smoke)
        self.assertEqual("IOSCheck=" in (out / "project.godot").read_text(encoding="utf8"), smoke)
        preset = (out / "export_presets.cfg").read_text(encoding="utf8")
        features = next(line for line in preset.splitlines() if line.startswith("custom_features="))
        return config["ios_store"], features.split('"')[1].split(",")

    def test_default_does_not_enable_orders(self):
        self.assertEqual(self.stage("default"), ("catalog", ["internal_ads"]))

    def test_simulator_is_catalog_only(self):
        self.assertEqual(self.stage("sim", smoke=True), ("catalog", ["internal_ads"]))
        with self.assertRaises(ValueError):
            self.stage("conflict", smoke=True, sandbox=True)
        self.assertFalse((self.tmp / "conflict").exists())

    def test_internal_device_is_explicit_and_does_not_modify_source(self):
        config = self.src / "data/mobile_services.json"
        original = config.read_bytes()
        self.assertEqual(self.stage("device", sandbox=True), ("sandbox", ["internal_ads", "ios_sandbox_iap"]))
        self.assertEqual(config.read_bytes(), original)
        self.assertEqual(self.stage("next"), ("catalog", ["internal_ads"]))

    def test_no_live_ads_accounts_or_backend(self):
        config = self.src / "data/mobile_services.json"
        original = json.loads(config.read_text(encoding="utf8"))
        for key in ("tracking", "live_traffic", "accounts", "apple_oauth", "api", "environment"):
            with self.subTest(key=key), self.assertRaises(ValueError):
                config.write_text(json.dumps({**original, key: True}), encoding="utf8")
                self.stage(key, sandbox=True)
        original["ad_slots"]["ios"]["banner"] = "unapproved"
        config.write_text(json.dumps(original), encoding="utf8")
        with self.assertRaises(ValueError):
            self.stage("wrong_unit", sandbox=True)

    def test_build_forwards_mode_to_godot_and_swift(self):
        sh = (ROOT / "tools/build_ios_rc.sh").read_text(encoding="utf8")
        self.assertRegex(sh, r'simulator\).*set -- --smoke ;;')
        self.assertRegex(sh, r'device\).*set -- --sandbox-iap ;;')
        for program in ("configure_ios_export.py", "attach.rb"):
            self.assertRegex(sh, program + r'.*"\$@"')
        rb = (ROOT / "tools/ios/attach.rb").read_text(encoding="utf8")
        self.assertIn("if store_options == ['--sandbox-iap']", rb)
        self.assertIn("SWIFT_ACTIVE_COMPILATION_CONDITIONS[sdk=iphoneos*]", rb)
        self.assertIn("PF_IOS_SANDBOX", rb)
        self.assertNotIn("PF_IOS_PRODUCTION", rb)
        for path in ("project.godot", "tools/build52.py"):
            self.assertNotIn("ios_sandbox_iap", (ROOT / path).read_text(encoding="utf8"))

    def test_new_orders_require_one_shot_authorization_and_verified_app(self):
        # A source contract, not a Swift compilation or StoreKit simulation.
        swift = (ROOT / "native/ios/godot-storekit2/GodotStoreKit2Swift.swift").read_text(encoding="utf8")
        self.assertIn("PF_IOS_SANDBOX && !PF_IOS_PRODUCTION && !targetEnvironment(simulator)", swift)
        self.assertIn('d["audience"] as? String == "adult"', swift)
        app = swift.split("private func verifiedApp()", 1)[1].split("private func checkEnvironment", 1)[0]
        for check in ("case .verified(let app)", "AppTransaction.shared", "app.bundleID == expectedBundle",
                      "app.environment == .sandbox", "app.environment == .production"):
            self.assertIn(check, app)
        self.assertEqual(swift.count("product.purchase("), 1)
        order = swift.split("@objc func purchase(", 1)[1].split("product.purchase(", 1)[0]
        for check in ("authorizedSKU = nil", "permission == sku", "readyToBuy", "await verifiedApp()",
                      "owner == account", "packIDs.contains(sku)", "product.price > 0", "pendingSKU == nil"):
            self.assertIn(check, order)

    def test_native_replay_uses_same_verified_receipt_path(self):
        swift = (ROOT / "native/ios/godot-storekit2/GodotStoreKit2Swift.swift").read_text(encoding="utf8")
        self.assertIn("Transaction.updates { await self?.accept(result)", swift)
        self.assertIn("Transaction.unfinished { await accept(result)", swift)
        self.assertIn(".success(let result): await accept(result, requested: sku)", swift)
        accept = swift.split("private func accept(", 1)[1].split('event("receipt"', 1)[0]
        for check in ("case .verified(let transaction)", "transaction.environment == app.environment",
                      "transaction.appBundleID == expectedBundle", "await verifiedApp()",
                      "transaction.purchasedQuantity == 1", "transaction.ownershipType == .purchased",
                      "transaction.revocationDate == nil", "transaction.appAccountToken == account"):
            self.assertIn(check, accept)
        self.assertNotIn(".finish()", accept)
        self.assertEqual(swift.count("transaction.finish()"), 1)


class ResourceChecks(unittest.TestCase):
    device = b'internal_ads,ios_sandbox_iap "ios_store": "sandbox" "environment": "official_test_ads"'
    simulator = b'internal_ads ios_check.gd "ios_store": "catalog" "environment": "official_test_ads"'

    def test_artifact_mismatch_and_fixture_rejection(self):
        verify.check_store_resources(self.simulator, "simulator")
        verify.check_store_resources(self.device, "device")
        for blob in (self.simulator, self.device + b"ios_check.gd", self.device + b"validate_sandbox.gd",
                     self.device + b"fixture price", self.device + b"ios_production_iap",
                     self.device.replace(b"ios_sandbox_iap", b""), self.device.replace(b"internal_ads", b"")):
            with self.assertRaises(ValueError):
                verify.check_store_resources(blob, "device")
        with self.assertRaises(ValueError):
            verify.check_store_resources(self.device, "simulator")

    def test_archive_and_ipa_must_match_verified_arm64_pck(self):
        digest = verify.check_store_resources(self.device, "device")
        with tempfile.TemporaryDirectory() as tmp, patch.object(verify, "EVIDENCE", Path(tmp)):
            (Path(tmp) / "device.json").write_text(json.dumps({"pck_sha256": digest}), encoding="utf8")
            for kind in ("archive", "ipa"):
                self.assertEqual(verify.check_store_resources(self.device, kind), digest)
                with self.assertRaises(ValueError):
                    verify.check_store_resources(self.device + b"changed", kind)


if __name__ == "__main__":
    unittest.main()
