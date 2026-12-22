"""Offline staging and packaging checks. StoreKit is tested separately on Apple devices."""
import importlib.util
import json
import plistlib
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
                     "native/ios/LICENSE", "native/ios/application.json", "store/assets/apple-icon-1024.png"):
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

    def test_only_pinned_isolated_service_can_enable_accounts(self):
        status = dict(service="punch-factory", scope="Sandbox", version=1,
                      db=True, identity=True, appleRevocation=True, sandboxDeletion=True, store=False)
        with patch.object(export, "ROOT", self.src), patch.object(export, "build_opener") as http:
            response = http.return_value.open.return_value.__enter__.return_value
            response.status = 200
            response.read.return_value = json.dumps(status).encode()
            with self.assertRaises(ValueError):
                export.verified_sandbox_api("https://invalid.example/")
            http.assert_not_called()
            dest = self.tmp / "smoke"
            export.stage(dest, 1, True, api=export.SANDBOX_API)
            config = json.loads((dest / "data/mobile_services.json").read_text())
            self.assertTrue(config["accounts"] and config["apple_oauth"])
            self.assertFalse(config["account_store_ready"] or config["live_traffic"])
            for api in ("", export.SANDBOX_API):
                with self.assertRaises(ValueError):
                    export.stage(self.tmp / ("signed" if api else "empty"), 5, False, True, api, True)
            for change in (dict(scope="Production"), dict(appleRevocation=False), dict(identity=False),
                           dict(db=False), dict(sandboxDeletion=False), dict(service="other")):
                response.read.return_value = json.dumps({**status, "store": True, **change}).encode()
                with self.assertRaises(ValueError):
                    export.verified_sandbox_api(export.SANDBOX_API)
            response.read.return_value = json.dumps({**status, "store": True}).encode()
            dest = self.tmp / "complete"
            export.stage(dest, 5, False, True, export.SANDBOX_API, True)
            config = json.loads((dest / "data/mobile_services.json").read_text())
            self.assertTrue(config["account_store_ready"])
            self.assertEqual(config["ios_store"], "sandbox")
            self.assertFalse(config["live_traffic"])

    def test_signed_workflow_checks_services_for_both_builds_but_keeps_fixtures_offline(self):
        workflow = (ROOT / ".github/workflows/ios.yml").read_text(encoding="utf-8")
        flag = "PF_SIGNED_DELIVERY:"
        self.assertEqual(workflow.count(flag), 2)
        steps = workflow.split("      - name: ")
        for kind in ("simulator", "device"):
            step, = [s for s in steps if "run: bash tools/build_ios_rc.sh " + kind + " " in s]
            self.assertIn("        env:\n          " + flag + " ${{ github.event_name == 'workflow_dispatch'"
                          " && inputs.testflight && 'true' || 'false' }}", step)
        with patch.object(export, "ROOT", self.src), patch.object(export, "verified_sandbox_api") as health:
            target = self.tmp / "headless"
            export.stage(target, 5, False, api=export.SANDBOX_API)
            fixture = json.loads((target / "data/mobile_services.json").read_text())
            self.assertFalse(fixture["api"] or fixture["accounts"] or fixture["apple_oauth"])
            self.assertEqual(fixture["ios_store"], "catalog")
            health.assert_not_called()
            with self.assertRaises(ValueError):
                export.stage(self.tmp / "misconfigured", 5, False, api=export.SANDBOX_API, require_store=True)
            health.side_effect = ValueError("missing store")
            for smoke in (False, True):
                with self.assertRaisesRegex(ValueError, "missing store"):
                    export.stage(self.tmp / str(smoke), 5, smoke, not smoke, export.SANDBOX_API, True)
                health.assert_called_once_with(export.SANDBOX_API, require_store=True)
                health.reset_mock()

    def test_tracking_is_attributed_to_the_declaring_manifest_only(self):
        for name, tracks in (("a", True), ("b", False)):
            row = dict(NSPrivacyCollectedDataType="NSPrivacyCollectedDataTypeDeviceID",
                       NSPrivacyCollectedDataTypeTracking=tracks)
            manifest = dict(NSPrivacyTracking=False, NSPrivacyCollectedDataTypes=[row])
            (self.tmp / name).write_bytes(plistlib.dumps(manifest))
        result = verify.privacy_inventory(self.tmp, ["b", "a"])
        self.assertEqual(result["tracking_sources"], [])
        device = result["declared_data"]["NSPrivacyCollectedDataTypeDeviceID"]
        self.assertTrue(device["tracking"])
        self.assertEqual(device["sources"], ["a", "b"])
        self.assertEqual(device["tracking_sources"], ["a"])

    def test_distribution_requires_two_services_and_dormant_placements(self):
        import sys
        with patch.object(export, "ROOT", self.src), patch.object(sys, "path", [str(ROOT / "tools"), *sys.path]):
            import service_config
            source = json.loads((self.src / "data/mobile_services.json").read_text())
            with self.assertRaises(ValueError):
                service_config.distribution_settings(source, service_config.BUNDLE + ".lab52")
            with self.assertRaises(ValueError):
                service_config.distribution_settings(source, service_config.BUNDLE, source["ad_slots"])
            for option in (dict(smoke=True), dict(sandbox_iap=True), dict(require_store=True)):
                with self.assertRaises(ValueError):
                    export.stage(self.tmp / "unsafe", 5, distribution=True, **{"smoke": False, **option})
            with patch.object(export, "verified_service", side_effect=ValueError):
                with self.assertRaises(ValueError):
                    export.stage(self.tmp / "missing", 5, False, distribution=True)
            with patch.object(export, "verified_service", return_value=dict(commerce=7,liveAds=False)) as inspect:
                dest = self.tmp / "future"
                export.stage(dest, 5, False, distribution=True)
                self.assertEqual([c.args for c in inspect.call_args_list], [
                    (service_config.PRODUCTION_API, "Production"), (export.SANDBOX_API, "Sandbox")])
            config = json.loads((dest / "data/mobile_services.json").read_text())
            self.assertFalse(config["live_traffic"] or config["tracking"] or config["markets"])
            self.assertNotEqual(config["api"], config["review_api"])
            for name in ("ios", "android"):
                self.assertNotEqual(config["ad_slots"][name]["app_id"], source["ad_slots"][name]["app_id"])
            preset = (dest / "export_presets.cfg").read_text()
            self.assertIn("ios_production_iap,store_distribution", preset)
            self.assertNotIn("ios_sandbox_iap", preset)

    def test_store_candidate_keeps_one_routing_path_and_no_sample_units(self):
        import sys
        trial = Path('scripts/core/trial_ads.gd')
        (self.src / trial.parent).mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / trial, self.src / trial)
        with patch.object(export,'ROOT',self.src), patch.object(sys,'path',[str(ROOT/'tools'),*sys.path]):
            for name,state in [('live',dict(commerce=7,liveAds=True)),('stale',dict(commerce=6,liveAds=False))]:
                with patch.object(export,'verified_service',return_value=state),self.assertRaises(ValueError):
                    export.stage(self.tmp/name,7,False,distribution=True)
            dest = self.tmp/'release'
            with patch.object(export,'verified_service',return_value=dict(commerce=7,liveAds=False)):
                export.stage(dest,7,False,distribution=True)
            for path in (trial,Path('data/mobile_services.json')):
                self.assertNotIn('3940256099942544',(dest/path).read_text(encoding='utf-8'))
            self.assertIn('verified_units',(dest/trial).read_text(encoding='utf-8'))
            deployed = (dest/'data/mobile_services.json').read_bytes()
            self.assertEqual(json.loads(deployed),verify.production_config())
            self.assertEqual(deployed,(json.dumps(verify.production_config(), indent=2, sort_keys=True)+'\n').encode())
        self.assertIn('testFlightInternalTestingOnly=False',(ROOT/'tools/ios/distribute.py').read_text())

    def test_separate_store_project_never_repurposes_internal_product(self):
        import sys, plistlib
        with patch.object(sys, "path", [str(ROOT / "tools"), *sys.path]):
            import service_config as configs
        (self.src / "server/worker").mkdir(parents=True)
        file = "server/worker/placements.json"
        shutil.copyfile(ROOT / file, self.src / file)
        base = self.src / "build/store"
        plist = base / "xcode/PunchFactory/PunchFactory-Info.plist"
        project = base / "xcode/PunchFactory.xcodeproj/project.pbxproj"
        for path in (plist, project):
            path.parent.mkdir(parents=True)
        info = dict(CFBundleIdentifier=configs.BUNDLE, GADDelayAppMeasurementInit=True,
                    GADApplicationIdentifier=export.CONFIG["test_gad_app_id"])
        plist.write_bytes(plistlib.dumps(info))
        with patch.object(configs,"ROOT",self.src), patch.object(export,"ROOT",self.src), patch.object(export,"verified_service",return_value=dict(commerce=7,liveAds=False)):
            # Never invoke a native ad SDK in this test.
            export.stage(base/"game", 5, False, distribution=True)
            project.write_text("PF_IOS_SANDBOX")
            with self.assertRaises(ValueError):
                configs.prepare_distribution_project(base)
            self.assertEqual(plistlib.loads(plist.read_bytes()),info)
            project.write_text("device")
            options=configs.prepare_distribution_project(base)
            self.assertIn("PF_IOS_PRODUCTION",options.read_text())
            self.assertNotEqual(plistlib.loads(plist.read_bytes())["GADApplicationIdentifier"],info["GADApplicationIdentifier"])

    def test_only_original_draft_screenshot_inventory_is_read(self):
        from preflight import screenshot_inventory
        from types import SimpleNamespace
        def row(identifier, **attributes):
            return dict(id=identifier,attributes=attributes)
        draft = row("one",platform="IOS",versionString="1.0.0",appStoreState="PREPARE_FOR_SUBMISSION")
        responses = {
            "apps/6846812876/appStoreVersions": [draft],
            "appStoreVersions/one/appStoreVersionLocalizations": [row("tr",locale="tr"),row("en",locale="en-US")],
            "appStoreVersionLocalizations/tr/appScreenshotSets": [],
            "appStoreVersionLocalizations/en/appScreenshotSets": [row("existing",screenshotDisplayType="APP_IPHONE_67")],
            "appScreenshotSets/existing/appScreenshots": [row("keep")],
        }
        client = SimpleNamespace(app="apps/6846812876",config={"version":"1.0.0"},
                                 list=lambda route, params:responses[route])
        self.assertEqual(screenshot_inventory(client)["localizations"],{"tr":{},"en-US":{"APP_IPHONE_67":1}})
        draft["attributes"]["appStoreState"]="READY_FOR_SALE"
        self.assertEqual(screenshot_inventory(client),{"status":"not_draft"})
        client.app="apps/other"
        with self.assertRaises(ValueError):
            screenshot_inventory(client)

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
        self.assertRegex(sh, r'device\).*set -- --store-distribution ;;')
        for program in ("configure_ios_export.py", "attach.rb"):
            self.assertRegex(sh, program + r'.*"\$@"')
        rb = (ROOT / "tools/ios/attach.rb").read_text(encoding="utf8")
        self.assertIn("if store_options == ['--store-distribution']", rb)
        self.assertIn("SWIFT_ACTIVE_COMPILATION_CONDITIONS[sdk=iphoneos*]", rb)
        self.assertNotIn("PF_IOS_SANDBOX", rb)
        self.assertIn("PF_IOS_PRODUCTION", rb)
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
    device = b'ios_production_iap,store_distribution "ios_store": "production" "environment": "distribution" "account_store_ready": true'
    simulator = b'internal_ads ios_check.gd "ios_store": "catalog" "environment": "official_test_ads"'

    def test_artifact_mismatch_and_fixture_rejection(self):
        verify.check_store_resources(self.simulator, "simulator")
        verify.check_store_resources(self.device, "device")
        for blob in (self.simulator, self.device + b"ios_check.gd", self.device + b"validate_sandbox.gd",
                     self.device + b"fixture price", self.device + b"ios_sandbox_iap", self.device + b"internal_ads", self.device + b"ca-app-pub-3940256099942544/",
                     self.device.replace(b"ios_production_iap", b""), self.device.replace(b"store_distribution", b"")):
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
