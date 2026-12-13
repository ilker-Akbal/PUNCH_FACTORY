"""Phase 4 native-touch acceptance on the explicitly selected project AVD.

Only this AVD's app profile is seeded. No host input, wall-clock adjustment,
uninstall, data clear, or emulator lifecycle operation is performed here.
"""
import argparse
import copy
import hashlib
import json
import re
import time
from pathlib import Path

from validate_android import AndroidCheck, ROOT, PKG


# Logical 720x1280 canvas coordinates; shared board controls keep their old layout.
# New page coordinates match mode_menus.gd and menu_screens.gd.
POINTS = {
    "home_modes": (360, 1184), "home_factory": (218, 991), "home_collection": (500, 991), "home_settings": (500, 1089),
    "collection_crane": (576, 664),
    "daily": (360, 351), "endless": (360, 593), "rush": (360, 835),
    "detail_primary": (360, 800), "detail_retry": (360, 905),
    "pause_resume": (360, 654), "pause_modes": (360, 761), "pause_finish": (360, 965),
    "campaign_home": (360, 965),
    "result_replay": (360, 800), "result_retry": (360, 905),
    "result_new": (360, 800), "result_modes": (360, 1015),
    "pause": (599, 65), "hint": (586, 953), "undo": (330, 1224),
    "restart": (556, 1224), "back": (119, 56), "language": (500, 338),
}


class Phase4Check(AndroidCheck):
    def __init__(self, serial, height):
        super().__init__(serial, height)
        self.shots = ROOT / "build/screenshots/0.4.0" / str(height)
        self.shots.mkdir(parents=True, exist_ok=True)
        self.fixtures = ROOT / "build/test-fixtures/phase4"
        self.evidence = {"upgrade": None, "real_rush": None, "screenshots": [], "seeded_fixtures": [], "runtime_logs": {}}
        self.launched_pids = set()

    def launch(self):
        super().launch()
        self.launched_pids.update(self.shell("pidof", PKG).split())

    def collect_runtime_logs(self):
        for pid in self.launched_pids:
            text = self.adb("logcat", "-d", f"--pid={pid}")
            path = ROOT / "build/logs" / f"android-{self.height}-0.4.0-pid{pid}.log"
            path.parent.mkdir(parents=True, exist_ok=True)
            if path.exists():
                text = "\n".join(dict.fromkeys(path.read_text(encoding="utf-8").splitlines() + text.splitlines())) + "\n"
            path.write_text(text, encoding="utf-8")
            errors = [line for line in text.splitlines()
                      if re.search(r"SCRIPT ERROR|Parse Error|Invalid call", line, re.I)
                      or (re.search(r"\bgodot\b", line, re.I) and re.search(r"(?:^|\s)ERROR:", line, re.I))]
            platform = [line for line in text.splitlines()
                        if line not in errors and re.search(r"(?:^|\s)ERROR:", line, re.I)]
            self.evidence["runtime_logs"][pid] = {
                "path": str(path.relative_to(ROOT)), "errors": errors, "platform_diagnostics": platform
            }

    def stop(self):
        if getattr(self, "launched_pids", None):
            self.collect_runtime_logs()
        super().stop()

    def ui(self, name, wait=.45):
        point = POINTS[name]
        if point is None:
            raise RuntimeError(f"Final UI coordinate not configured: {name}")
        self.tap(*point, wait=wait)

    def capture(self, name):
        destination = super().capture(name)
        self.evidence["screenshots"].append(str(destination.relative_to(ROOT)))
        return destination

    def report(self):
        self.collect_runtime_logs()
        path = ROOT / "build/test-results" / f"android-{self.height}-0.4.0.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        apk = ROOT / "build/android/PunchFactory-debug.apk"
        payload = {
            "version": "0.4.0", "serial": self.serial, "resolution": f"1080x{self.height}",
            "apk_sha256": hashlib.sha256(apk.read_bytes()).hexdigest() if apk.exists() else None,
            "result": "PASS" if self.results and all(item["pass"] for item in self.results) else "FAIL",
            "checks": self.results, "evidence": self.evidence,
            "scope": "Native Android touch on dedicated API34 host-GPU AVD; production-profile fixtures; screenshot review is separate. No physical-device, Windows GUI, audio quality, FPS, or human-play claim.",
        }
        path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")

    def seed_file(self, filename):
        fixture = Path(filename)
        if not fixture.is_absolute():
            fixture = self.fixtures / fixture
        if not fixture.is_file():
            raise FileNotFoundError(fixture)
        self.stop()
        self.adb("push", fixture, "/data/local/tmp/pf-phase4-fixture.json")
        self.shell("run-as", PKG, "mkdir", "-p", "files")
        self.shell("run-as", PKG, "cp", "/data/local/tmp/pf-phase4-fixture.json", "files/progress.json")
        self.shell("run-as", PKG, "rm", "-f", "files/progress.json.bak", "files/progress.json.tmp")
        self.shell("rm", "/data/local/tmp/pf-phase4-fixture.json")
        self.evidence["seeded_fixtures"].append({
            "path": str(fixture.relative_to(ROOT)), "sha256": hashlib.sha256(fixture.read_bytes()).hexdigest()
        })
        self.launch()

    def wait_profile(self, predicate, timeout=6):
        deadline = time.monotonic() + timeout
        latest = self.read()
        while time.monotonic() < deadline:
            latest = self.read()
            if predicate(latest):
                return latest
            time.sleep(.08)
        return latest

    def run_state(self, mode):
        return self.read()["modes"][mode]

    def wait_run(self, mode, predicate, timeout=6):
        return self.wait_profile(lambda p: bool(p["modes"][mode]) and predicate(p["modes"][mode]), timeout)["modes"][mode]

    def record(self, mode):
        profile = self.read()
        return profile["modes"]["records"][profile["modes"][mode]["rules_version"]]

    @staticmethod
    def protected_profile(profile):
        economy = copy.deepcopy(profile["economy"])
        economy.pop("wallet", None)
        economy.pop("daily_rewarded_ids", None)
        return {key: profile[key] for key in ("completed", "unlocked", "active")} | {"economy": economy}

    def modes_from_home(self):
        self.ui("home_modes")

    def enter_mode(self, mode):
        self.ui(mode)
        self.ui("detail_primary", 2.0)
        run = self.wait_run(mode, lambda r: r["status"] == "ACTIVE")
        self.check(f"Native {mode} entry opens its own saved run", bool(run) and run["status"] == "ACTIVE")
        return run

    def play_order(self, mode, rotations=None):
        initial = self.run_state(mode)
        level = initial["level"]
        order_index = initial["order_index"]
        rotations = {} if rotations is None else rotations
        # Callers only enter at a prefix of this frozen witness, or after restart.
        for move in level["solution"][len(initial["active"]["produced"]):]:
            before = self.run_state(mode)
            self.move(level, move, rotations, wait=2.0)
            accepted = self.wait_run(mode, lambda r: r["order_index"] != order_index
                                     or r["status"] == "COMPLETE"
                                     or len(r["active"]["history"]) == len(before["active"]["history"]) + 1)
            self.check(f"Native {mode} witness cut commits before the next input",
                       accepted["order_index"] != order_index or accepted["status"] == "COMPLETE"
                       or len(accepted["active"]["history"]) == len(before["active"]["history"]) + 1)
        result = self.wait_run(mode, lambda r: r["order_index"] != order_index or r["status"] == "COMPLETE")
        self.check(f"Native {mode} witness completes order {order_index} exactly once",
                   result["total_completed"] == initial["total_completed"] + 1)
        time.sleep(1.0)
        return result

    def first_cut(self, mode):
        run = self.run_state(mode)
        rotations = {}
        self.move(run["level"], run["level"]["solution"][0], rotations, wait=2.0)
        after = self.run_state(mode)
        self.check(f"Native {mode} accepts one witnessed cut", len(after["active"]["history"]) == 1)
        return rotations

    def pause(self, mode):
        self.ui("pause")
        run = self.wait_run(mode, lambda r: r["status"] == "PAUSED")
        self.check(f"Native {mode} pause persists PAUSED before leaving the board", run["status"] == "PAUSED")
        return run

    def upgrade(self):
        old_apk = ROOT / "build/archive/0.3.0/PunchFactory-debug.apk"
        fixture = ROOT / "tests/fixtures/v0.3.0/spent-midway116.json"
        self.stop()
        self.adb("install", "-r", "-d", old_apk)
        self.seed_file(fixture)
        old = self.read()
        self.check("Historical 0.3.0 APK loads spent wallet and midpoint 116",
                   old["schema_version"] == 3 and old["economy"]["wallet"] == 4300
                   and len(old["active"]["history"]) == 2 and "modes" not in old)
        self.begin()
        self.capture("00-actual03-midpoint116")
        self.stop()
        self.adb("install", "-r", ROOT / "build/android/PunchFactory-debug.apk")
        self.launch()
        new = self.read()
        expected_economy = old["economy"] | {"daily_rewarded_ids": []}
        self.check("Actual APK update preserves the entire spent profile without a second legacy grant",
                   new["schema_version"] == 4 and new["content_version"] == "0.4.0"
                   and all(new[key] == old[key] for key in ("completed", "unlocked", "active", "settings"))
                   and new["economy"] == expected_economy
                   and new["modes"] == {"daily": {}, "endless": {}, "rush": {}, "records": {}})
        self.capture("01-upgraded04-home")
        self.begin()
        self.ui("undo")
        expected = old["active"]["history"][-1] | {"history": old["active"]["history"][:-1]}
        self.check("Old two-layer pinned campaign history still undoes after APK update",
                   self.read()["active"] == expected and self.read()["economy"] == expected_economy)
        self.capture("02-upgraded04-undo")
        self.evidence["upgrade"] = {
            "old_apk_sha256": hashlib.sha256(old_apk.read_bytes()).hexdigest(),
            "old_schema": 3, "new_schema": 4, "wallet_before": 4300,
            "wallet_after": new["economy"]["wallet"], "installation": "adb install -r, no data clear",
        }

    def test_unlock_and_daily(self):
        self.seed_file("locked29-en.json")
        locked = self.read()
        self.modes_from_home()
        self.capture("03-modes-locked29-en")
        self.ui("daily")
        self.check("29 unique campaign completions keep all new mode entry locked", self.read() == locked)
        self.seed_file("ready30-en.json")
        original = self.read()
        self.modes_from_home()
        self.capture("04-modes-unlocked30-en")
        daily = self.enter_mode("daily")
        self.check("30 unique completions unlock a deterministic three-order daily series without spending",
                   len(daily["orders"]) == 3 and self.read()["economy"]["wallet"] == 3000)
        self.capture("05-daily-first-en")
        self.first_cut("daily")
        frozen = self.run_state("daily")
        self.stop()
        self.launch()
        self.check("Daily relaunch preserves frozen starts, current board and undo history", self.run_state("daily") == frozen)
        self.modes_from_home()
        self.enter_mode("daily")
        self.capture("06-daily-resumed")
        for index in range(1, 4):
            result = self.play_order("daily")
            self.capture(f"07-daily-after-{index}")
            self.check(f"Daily order {index} pays only on full-series completion",
                       self.read()["economy"]["wallet"] == (3100 if index == 3 else 3000))
        completed = self.read()
        self.check("Daily final order and date-only reward are one durable profile transaction",
                   result["status"] == "COMPLETE" and completed["economy"]["daily_rewarded_ids"] == ["daily:" + daily["day"]]
                   and self.protected_profile(completed) == self.protected_profile(original))
        self.ui("result_replay", .7)
        replay = self.run_state("daily")
        self.check("Daily replay reuses today's three frozen puzzles with a new run identity",
                   replay["orders"] == daily["orders"] and replay["run_id"] != daily["run_id"])
        for _ in range(3):
            self.play_order("daily")
        self.check("Native replay of all three daily orders pays zero extra coins", self.read()["economy"] == completed["economy"])
        self.capture("08-daily-replay-zero-reward")
        self.ui("result_modes")

    def test_endless(self):
        before = self.read()
        self.enter_mode("endless")
        first = self.play_order("endless")
        self.check("Endless first unassisted completion records total one and clean streak one",
                   first["total_completed"] == 1 and first["clean_streak"] == 1 and first["best_clean"] == 1)
        original_level = first["level"]
        self.ui("hint", .1)
        assisted = self.wait_run("endless", lambda r: r["order_assisted"], timeout=12)
        self.check("A displayed solved hint marks the current endless order assisted", assisted["order_assisted"])
        self.capture("09-endless-hint")
        self.ui("restart")
        self.check("Endless restart keeps exactly the same frozen order and assistance mark",
                   self.run_state("endless")["level"] == original_level and self.run_state("endless")["order_assisted"])
        self.first_cut("endless")
        self.ui("undo")
        self.check("Native endless undo restores only the puzzle and cannot erase assistance",
                   self.run_state("endless")["active"]["history"] == [] and self.run_state("endless")["order_assisted"])
        self.ui("restart")
        second = self.play_order("endless")
        self.check("Assisted product resets clean streak while preserving total and best",
                   second["total_completed"] == 2 and second["clean_streak"] == 0 and second["best_clean"] == 1)
        self.first_cut("endless")
        paused = self.pause("endless")
        self.capture("10-endless-saved-pause")
        self.ui("pause_modes")
        self.stop()
        self.launch()
        self.check("Endless reopening preserves seed, index, history and current order", self.run_state("endless") == paused)
        self.modes_from_home()
        self.enter_mode("endless")
        self.capture("11-endless-resumed")
        third = self.play_order("endless")
        self.check("Multiple native endless products advance once with no coins or campaign side effects",
                   third["total_completed"] == 3 and third["clean_streak"] == 1
                   and self.read()["economy"] == before["economy"]
                   and self.protected_profile(self.read()) == self.protected_profile(before)
                   and self.read()["modes"]["daily"] == before["modes"]["daily"])
        self.pause("endless")
        self.ui("pause_finish")
        self.check("Finish series records a stable personal result", self.run_state("endless")["status"] == "FINISHED" and self.record("endless")["endless_total"] == 3)
        self.capture("12-endless-result")
        self.ui("result_modes")

    def test_rush_lifecycle(self):
        before = self.read()
        initial = self.enter_mode("rush")
        self.capture("13-rush-start-en")
        self.play_order("rush")
        self.check("One native Rush product adds 100 score and zero coins", self.run_state("rush")["score"] == 100 and self.read()["economy"] == before["economy"])
        self.ui("hint", .1)
        hinted = self.wait_run("rush", lambda r: r["assisted"], timeout=12)
        self.check("Shown Rush hint permanently marks this run assisted", hinted["assisted"])
        self.capture("14-rush-hint")
        level = hinted["level"]
        self.ui("restart")
        self.first_cut("rush")
        cut_time = self.run_state("rush")["remaining_ms"]
        self.ui("undo")
        undone = self.run_state("rush")
        self.check("Rush undo neither restores time nor removes assistance", undone["remaining_ms"] <= cut_time and undone["assisted"] and undone["active"]["history"] == [])
        self.ui("restart")
        restarted = self.run_state("rush")
        self.check("Rush restart preserves frozen order, score and reduced time", restarted["level"] == level and restarted["score"] == 100 and restarted["remaining_ms"] <= undone["remaining_ms"])
        paused = self.pause("rush")
        self.capture("15-rush-pause-covered-en")
        self.tap(160, 450, .2)
        time.sleep(1)
        self.check("Paused board taps are blocked and saved remaining time is stable", self.run_state("rush") == paused)
        self.ui("pause_resume")
        self.shell("input", "keyevent", "KEYCODE_HOME")
        background = self.wait_run("rush", lambda r: r["status"] == "PAUSED")
        self.check("Android background transition durably pauses the Rush clock", background["status"] == "PAUSED" and background["remaining_ms"] <= paused["remaining_ms"])
        self.launch()
        self.capture("16-rush-background-covered")
        self.stop()
        self.launch()
        self.check("Clean PAUSED process restart preserves remaining time and durable score", self.run_state("rush") == background)
        self.modes_from_home()
        self.enter_mode("rush")
        # Entering an explicitly continued paused run should activate its saved clock.
        active = self.wait_run("rush", lambda r: r["status"] == "ACTIVE")
        self.check("Explicit Rush continue uses only saved remaining milliseconds", active["status"] == "ACTIVE" and active["remaining_ms"] <= background["remaining_ms"])
        self.stop()
        self.launch()
        interrupted = self.run_state("rush")
        self.check("ACTIVE force-stop is interrupted instead of replaying an old time checkpoint",
                   interrupted["status"] == "INTERRUPTED" and interrupted["remaining_ms"] == 0 and interrupted["score"] == 100 and interrupted["assisted"])
        self.modes_from_home()
        self.ui("rush")
        self.capture("17-rush-interrupted-detail")
        self.check("Assisted Rush cannot set the unassisted personal record", self.record("rush")["rush_best"] == 100 and self.record("rush")["rush_unassisted"] == 0)
        self.ui("detail_retry", .7)
        replay = self.run_state("rush")
        self.check("Rush Retry starts a fresh run with the same seed and first order",
                   replay["run_id"] != initial["run_id"] and replay["seed"] == initial["seed"]
                   and replay["level"] == initial["level"] and replay["score"] == 0
                   and 0 < replay["remaining_ms"] <= 90000 and not replay["assisted"])
        self.pause("rush")
        self.ui("pause_finish")
        self.ui("result_new", .7)
        new = self.run_state("rush")
        self.check("New Rush uses a fresh seed and does not carry over score", new["seed"] != replay["seed"] and new["run_id"] != replay["run_id"] and new["score"] == 0)
        self.pause("rush")
        self.ui("pause_finish")
        self.capture("18-rush-finished-result")
        self.check("Rush leaves completed daily, endless, campaign and factory profiles intact",
                   self.protected_profile(self.read()) == self.protected_profile(before)
                   and self.read()["economy"] == before["economy"]
                   and all(self.read()["modes"][mode] == before["modes"][mode] for mode in ("daily", "endless")))
        self.ui("result_modes")

    def test_real_rush(self):
        # This fresh run uses the application's real monotonic clock at normal speed.
        self.seed_file("ready30-en.json")
        self.modes_from_home()
        started = time.monotonic()
        self.enter_mode("rush")
        self.play_order("rush")
        self.capture("19-real90-active-score100")
        next_notice = 15
        while time.monotonic() - started < 105:
            run = self.run_state("rush")
            elapsed = time.monotonic() - started
            if run["status"] == "FINISHED":
                break
            if elapsed >= next_notice:
                print(f"REAL RUSH elapsed={elapsed:.1f}s status={run['status']} score={run['score']}", flush=True)
                next_notice += 15
            time.sleep(.25)
        elapsed = time.monotonic() - started
        run = self.run_state("rush")
        self.evidence["real_rush"] = {
            "host_monotonic_elapsed_seconds": round(elapsed, 3), "remaining_ms": run["remaining_ms"],
            "status": run["status"], "score": run["score"], "assisted": run["assisted"],
            "clock": "normal application monotonic timer; no accelerated clock or calendar changes",
        }
        self.check("A real 90-second active Rush expires once without pause or test-clock acceleration",
                   89 <= elapsed <= 105 and run["status"] == "FINISHED" and run["remaining_ms"] == 0 and run["score"] == 100)
        self.check("Unassisted real Rush updates the separate local best", not run["assisted"] and self.record("rush")["rush_unassisted"] == 100)
        finished = self.read()
        self.capture("20-real90-result")
        self.tap(146, 864, .2)
        self.check("Post-expiry board taps cannot add score or another completion", self.read() == finished)
        self.stop()
        self.launch()
        self.check("Reopening the finished Rush cannot duplicate its score", self.read() == finished)

    def test_language_and_returns(self):
        self.seed_file("all-modes-tr.json")
        profile = self.read()
        self.modes_from_home()
        self.capture("21-modes-tr-all-active")
        self.enter_mode("daily")
        self.capture("21a-daily-tr-resumed")
        self.pause("daily")
        self.capture("21b-daily-pause-tr")
        self.ui("pause_resume")
        for _ in range(3):
            self.play_order("daily")
        self.capture("21c-daily-result-tr")
        self.ui("result_modes")
        self.enter_mode("endless")
        self.capture("21d-endless-tr-resumed")
        self.pause("endless")
        self.capture("21e-endless-pause-tr")
        self.ui("pause_resume")
        self.play_order("endless")
        self.pause("endless")
        self.ui("pause_finish")
        self.capture("21f-endless-result-tr")
        self.ui("result_modes")
        self.enter_mode("rush")
        self.capture("22-rush-tr-long-status")
        self.pause("rush")
        self.capture("23-rush-pause-tr")
        self.ui("pause_finish")
        self.capture("23a-rush-result-tr")
        self.ui("result_modes")
        self.ui("back")
        self.begin()
        self.check("Returning from modes restores the independent campaign midpoint", self.read()["active"] == profile["active"])
        self.capture("24-campaign-return-tr")
        self.ui("pause")
        self.ui("campaign_home")
        self.ui("home_factory")
        self.capture("25-factory-return-tr")
        self.ui("back")
        self.ui("home_collection")
        self.capture("25a-collection-tr")
        self.ui("collection_crane")
        self.capture("25b-locked-crane-tr")
        self.check("Locked campaign collection preview does not grant mode-earned ownership",
                   "crane" not in self.read()["economy"]["collection"])
        self.ui("back")
        self.ui("home_settings")
        self.capture("26-settings-tr")
        orders = copy.deepcopy(self.read()["modes"]["daily"]["orders"])
        self.ui("language")
        self.check("TR/EN switch preserves all frozen daily puzzles", self.read()["settings"]["language"] == "en" and self.read()["modes"]["daily"]["orders"] == orders)
        self.capture("27-settings-en")
        self.ui("back")
        self.ui("home_collection")
        self.ui("collection_crane")
        self.capture("27a-locked-crane-en")
        self.ui("back")
        self.modes_from_home()
        self.capture("28-modes-en-all-active")

    def run_phase4(self, upgrade=False, real_rush=False):
        self.shell("wm", "size", f"1080x{self.height}")
        if upgrade:
            self.upgrade()
        else:
            self.stop()
            self.adb("install", "-r", ROOT / "build/android/PunchFactory-debug.apk")
        self.test_unlock_and_daily()
        self.test_endless()
        self.test_rush_lifecycle()
        if real_rush:
            self.test_real_rush()
        self.test_language_and_returns()
        self.collect_runtime_logs()
        self.check("Native app PID logs contain no Godot script, parse or invalid-call errors",
                   all(not item["errors"] for item in self.evidence["runtime_logs"].values()))
        self.report()

    def retest_language(self):
        """Continue the same-APK run after a final navigation-only harness correction."""
        report_path = ROOT / "build/test-results" / f"android-{self.height}-0.4.0.json"
        previous = json.loads(report_path.read_text(encoding="utf-8"))
        digest = hashlib.sha256((ROOT / "build/android/PunchFactory-debug.apk").read_bytes()).hexdigest()
        failures = [item["check"] for item in previous["checks"] if not item["pass"]]
        if previous["apk_sha256"] != digest or failures != ["TR/EN switch preserves all frozen daily puzzles"]:
            raise RuntimeError("Continuation requires the identical APK and only the diagnosed final harness-navigation failure")
        archived = report_path.with_name(report_path.stem + "-before-navigation-retest.json")
        archived.write_bytes(report_path.read_bytes())
        self.results = [item for item in previous["checks"] if item["pass"]]
        self.evidence = previous["evidence"]
        self.evidence["navigation_retest"] = {
            "previous_report": str(archived.relative_to(ROOT)),
            "reason": "Harness Android Back exited the app; use its explicit campaign Home button before Factory and Settings.",
            "same_apk_sha256": digest,
            "superseded_log": f"build/logs/android-{self.height}-0.4.0-attempt2-navigation.log",
            "superseded_images": [
                f"build/screenshots/0.4.0/{self.height}/attempt2-launcher-instead-of-factory.png",
                f"build/screenshots/0.4.0/{self.height}/attempt2-launcher-instead-of-settings.png",
            ],
            "navigation_scope": "Explicit application controls verified; Android system Back was not accepted as a passing navigation test.",
        }
        self.evidence["screenshots"] = [name for name in self.evidence["screenshots"] if not name.endswith("FAIL.png")]
        self.launched_pids = set(self.evidence["runtime_logs"])
        self.test_language_and_returns()
        self.collect_runtime_logs()
        self.check("Native app PID logs contain no Godot script, parse or invalid-call errors",
                   all(not item["errors"] for item in self.evidence["runtime_logs"].values()))
        self.report()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--serial", required=True)
    parser.add_argument("--height", type=int, choices=[1920, 2400], default=1920)
    parser.add_argument("--upgrade", action="store_true")
    parser.add_argument("--real-rush", action="store_true", help="run one complete real-time 90-second active Rush")
    parser.add_argument("--retest-language", action="store_true", help="continue identical-APK evidence after the diagnosed final navigation-only harness failure")
    args = parser.parse_args()
    check = Phase4Check(args.serial, args.height)
    check.retest_language() if args.retest_language else check.run_phase4(args.upgrade, args.real_rush)
