"""Offline checks, picked up by the existing test_delivery*.py discovery."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from xcode_diagnostics import summarize

ROOT = Path(__file__).resolve().parents[2]
BRIDGE = ROOT / "native/ios/godot-storekit2/GodotStoreKit2Swift.swift"
HELPER = ROOT / "tools/ios/xcode_diagnostics.py"
RENAME = (b"/private/fixture/GodotStoreKit2Swift.swift:233:17: error: "
          b"'customRewardString' has been renamed to 'customRewardText'\n")


class BuildDiagnostics(unittest.TestCase):
    def test_reward_binding_preserves_id_before_presentation(self):
        source = BRIDGE.read_text(encoding="utf-8")
        body = source.split("func showRewarded(", 1)[1].split("func adWillPresent", 1)[0]
        self.assertNotIn("options.customRewardString", source)
        texts = ["let options = ServerSideVerificationOptions()", "options.customRewardText = id",
                 "ad.serverSideVerificationOptions = options", "ad.present("]
        offsets = [body.index(text) for text in texts]
        self.assertEqual(sorted(offsets), offsets)

    def test_first_location_and_renamed_api(self):
        data = summarize([b"warning: sample", RENAME, RENAME], "simulator", 65)
        self.assertEqual(data, {"kind": "simulator", "xcode_exit": 65, "diagnostics": [
            {"category": "renamed", "source": BRIDGE.name, "line": 233, "column": 17,
             "symbols": ["customRewardString", "customRewardText"]}]})

    def test_does_not_print_private_input_or_workflow_commands(self):
        logs = [b"::warning::private-marker\n", b"/Users/private-marker/private.swift:3:4: error: secret-value\n",
                b"\033[31m/tmp/private-marker/register_types.mm:22:3: fatal error: 'private-marker' file not found\033[0m\n",
                b"/tmp/private-marker/GoogleService-Info.plist: error: https://private-marker/?code=secret-value\n",
                b"error: \xff\xfe ::add-mask::secret-value\n"]
        report = summarize(logs, "device", 1)
        self.assertEqual(report["diagnostics"], [{"category": "other"},
            {"source": "register_types.mm", "line": 22, "column": 3, "category": "missing-file"}])

    def test_package_and_linker(self):
        log = [b"xcodebuild: error: Could not resolve package dependencies:",
               b"ld: warning: this is not a failure", b"Undefined symbols for architecture arm64:",
               b"clang: error: linker command failed with exit code 1"]
        data = summarize(log, "device", 65)
        self.assertEqual([i["category"] for i in data["diagnostics"]],
                         ["package-resolution", "architecture", "link"])

    def test_limit_and_fallback(self):
        lines = [f"dummy.cpp:{n}:2: error: undeclared identifier".encode() for n in range(1, 400)]
        self.assertEqual(len(summarize(lines, "device", 65)["diagnostics"]), 12)
        self.assertEqual(summarize([b"** BUILD FAILED **"], "simulator", 65)["diagnostics"], [])

    def test_unknown_stage_or_status(self):
        for stage, code in (("../test", 1), ("archive", 65), ("device", 0), ("device", 256)):
            with self.assertRaises(ValueError):
                summarize([], stage, code)

    def test_evidence_json_and_console(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "build/ios/evidence"
            out.mkdir(parents=True)
            for stage in ("simulator", "device"):
                proc = subprocess.run([sys.executable, str(HELPER), stage, "65"], cwd=tmp,
                                      input=RENAME, capture_output=True, check=True)
                payload = (out / f"xcode-{stage}.json").read_bytes()
                self.assertEqual(json.loads(payload), summarize([RENAME], stage, 65))
                self.assertNotIn(b"private", proc.stdout + proc.stderr + payload)
                self.assertIn(payload.strip(), proc.stdout)


if __name__ == "__main__":
    unittest.main()
