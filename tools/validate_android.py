"""Native ADB touch smoke test, restricted to the task-owned headless AVD.

Run after exporting/installing the current APK and create_test_fixtures.gd.
No host mouse/keyboard input is used. Only this AVD app's test save is replaced.
"""
import android_env
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
PKG = "com.ilkerakbal.punchfactory"
ADB = android_env.shared_sdk() / "platform-tools/adb.exe"
LEVELS = json.loads((ROOT / "data/levels.json").read_text(encoding="utf-8"))


class AndroidCheck:
    def __init__(self, serial, height, expected_avd="PunchFactory_Phase1"):
        self.serial = serial
        self.height = height
        self.offset = (height - 1920) / 2
        self.results = []
        self.report_suffix = ""
        self.shots = ROOT / "build/screenshots" / str(height)
        self.shots.mkdir(parents=True, exist_ok=True)
        name = self.adb("emu", "avd", "name")
        authorized = (expected_avd == android_env.AVD and serial == "emulator-5570") or (expected_avd == "PunchFactory_RC_API36" and serial == os.getenv("PF_APPROVED_16K_SERIAL") and serial != "emulator-5570")
        if not authorized or name.splitlines()[0].strip() != expected_avd or not serial.startswith("emulator-"):
            raise RuntimeError("Refusing to target anything except the dedicated PunchFactory_Phase1 AVD")

    def adb(self, *args, binary=False):
        result = subprocess.run([str(ADB), "-s", self.serial, *map(str, args)],
                                capture_output=True, timeout=45, check=True)
        return result.stdout if binary else result.stdout.decode("utf-8", errors="replace")

    def shell(self, *args):
        return self.adb("shell", *args)

    def check(self, label, condition):
        self.results.append({"check": label, "pass": bool(condition)})
        print(("PASS " if condition else "FAIL ") + label, flush=True)
        if not condition:
            self.capture("FAIL")
            self.report()
            raise AssertionError(label)

    def tap(self, x, y, wait=.30):
        self.shell("input", "tap", round(x*1.5), round(y*1.5+self.offset))
        time.sleep(wait)

    def swipe(self, start, end, duration=500):
        self.shell("input", "swipe", round(start[0]*1.5), round(start[1]*1.5+self.offset),
                   round(end[0]*1.5), round(end[1]*1.5+self.offset), duration)
        time.sleep(.9)

    def motion(self, action, x, y):
        self.shell("input","touchscreen","motionevent",action,round(x*1.5),round(y*1.5+self.offset))

    def capture(self, name):
        destination = self.shots / (name + ".png")
        self.shell("screencap", "-p", "/sdcard/pf-validation.png")
        self.adb("pull", "/sdcard/pf-validation.png", destination)
        self.shell("rm", "/sdcard/pf-validation.png")
        return destination

    def read(self):
        envelope = json.loads(self.shell("run-as", PKG, "cat", "files/progress.json"))
        payload = envelope["payload"]
        assert hashlib.sha256(payload.encode()).hexdigest() == envelope["sha256"]
        return json.loads(payload)

    def launch(self):
        self.shell("am", "start", "-n", PKG + "/com.godot.game.GodotAppLauncher")
        deadline=time.monotonic()+45
        while time.monotonic()<deadline:
            try:
                pid=self.shell("pidof",PKG).strip()
            except subprocess.CalledProcessError:
                pid=""
            if pid and "OnGodotMainLoopStarted" in self.adb("logcat","-d",f"--pid={pid}"):
                time.sleep(1.5)
                return
            time.sleep(.5)
        raise RuntimeError("Godot scene startup did not complete within45 seconds")

    def stop(self):
        self.shell("am", "force-stop", PKG)

    def seed(self, level, language="en"):
        self.stop()
        fixture = ROOT / "build/fixtures" / (f"level{level:02d}-{language}.json")
        if not fixture.exists():
            raise FileNotFoundError(f"Generate test fixtures first: {fixture}")
        self.adb("push", fixture, "/data/local/tmp/pf-fixture.json")
        self.shell("run-as", PKG, "cp", "/data/local/tmp/pf-fixture.json", "files/progress.json")
        self.shell("run-as", PKG, "rm", "-f", "files/progress.json.bak", "files/progress.json.tmp")
        self.shell("rm", "/data/local/tmp/pf-fixture.json")
        self.launch()

    def begin(self):
        self.tap(360,886,.5)

    def move(self, level, move, rotations, wait=.9):
        recipes = level["recipes"]
        index = next(i for i,r in enumerate(recipes) if r["id"] == move["recipe"])
        width = (632-16*(len(recipes)-1))/len(recipes)
        self.tap(44+index*(width+16)+width/2,1070,.12)
        recipe = recipes[index]
        target = move["rotation"]
        current = rotations.get(recipe["id"],0)
        while current != target:
            self.tap(134,1224,.12)
            allowed = recipe["rotations"]
            current = allowed[(allowed.index(current)+1)%len(allowed)]
        rotations[recipe["id"]] = current
        self.tap(114+move["x"]*82+32,422+move["y"]*82+32,wait)

    def report(self):
        path = ROOT / "build/test-results" / f"android-{self.height}{self.report_suffix}.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps({"environment":"API34 dedicated AVD; native adb touch input",
                                    "serial":self.serial,"resolution":f"1080x{self.height}",
                                    "checks":self.results},ensure_ascii=False,indent=2), encoding="utf-8")

    def run(self):
        self.shell("wm", "size", f"1080x{self.height}")
        self.seed(1)
        self.capture("01-menu-en")
        self.begin()
        self.capture("02-tutorial")
        before = self.read()["active"]
        self.tap(360,1070)
        self.tap(155,463)
        self.check("Invalid touch cut leaves entire saved state unchanged",self.read()["active"]==before)
        self.capture("03-invalid")
        self.motion("DOWN",360,1070)
        self.motion("MOVE",400,900)
        self.capture("03a-valid-drag-preview")
        self.motion("MOVE",180,550)
        self.capture("03b-invalid-drag-preview")
        self.motion("UP",700,850)
        self.swipe((360,1070),(700,850))
        self.check("Dropping outside board does not cut",self.read()["active"]==before)
        self.swipe((360,1070),(400,900))
        p = self.read()
        self.check("Native card drag reaches bottom row and completes tutorial once",p["completed"]==[1] and p["unlocked"]==2 and p["active"]=={})
        self.capture("04-result")
        self.tap(360,980,.5)
        self.check("Next button opens sequentially unlocked level",self.read()["active"]["level_id"]==2)
        self.capture("05-next-level")
        paused_state=self.read()["active"]
        self.tap(599,65,.4)
        self.capture("05a-pause")
        self.tap(360,650,.4)
        self.check("Pause and resume preserve current order",self.read()["active"]==paused_state)

        self.seed(11)
        self.begin()
        level=LEVELS[10]
        rotations={}
        self.move(level,level["solution"][0],rotations)
        first=self.read()["active"]
        self.check("Rotated die native touch produces exactly one piece",len(first["produced"])==1 and len(first["history"])==1)
        self.capture("06-rotation")
        self.tap(330,1224,.4)
        self.check("Undo restores board recipes and assembly together",self.read()["active"]["produced"]==[])
        self.move(level,level["solution"][0],rotations)
        saved=self.read()["active"]
        self.stop()
        self.launch()
        self.begin()
        self.check("Force-stop and Continue preserve state plus undo history",self.read()["active"]==saved)
        self.capture("07-resume")
        self.tap(330,1224,.4)
        self.check("Undo remains available after relaunch",len(self.read()["active"]["history"])==0)
        self.capture("08-undo-after-relaunch")
        rotations={}
        self.move(level,level["solution"][0],rotations,wait=.02)
        # Android queues MotionEvents. Observe the logical commit before interrupting;
        # killing before the release event is delivered is not an animation test.
        deadline=time.monotonic()+3
        while time.monotonic()<deadline and len(self.read()["active"]["produced"])!=1:
            time.sleep(.02)
        self.stop()
        after_interruption=self.read()["active"]
        self.launch()
        self.begin()
        self.check("Force-stop during cut animation reopens one complete logical move",len(after_interruption["produced"])==1 and self.read()["active"]==after_interruption)
        self.capture("08a-animation-interruption")
        self.tap(556,1224,.4)
        self.check("Restart resets board recipes assembly and history",self.read()["active"]["produced"]==[] and self.read()["active"]["history"]==[] and self.read()["active"]["board"]==level["board"])

        self.seed(21)
        self.begin()
        self.tap(200,1070,.1)
        for _ in range(3): self.tap(134,1224,.1)
        # This exact cut remains legal a second time, so two commits would be observable.
        x=round((114+2*82+32)*1.5)
        y=round((422+3*82+32)*1.5+self.offset)
        self.shell("sh","-c",f"'input tap {x} {y}; input tap {x} {y}'")
        time.sleep(.9)
        rapid=self.read()["active"]
        self.check("Rapid native repeated tap cannot commit two cuts during animation",len(rapid["produced"])==1 and len(rapid["history"])==1 and rapid["remaining"]["l21_r1"]==1)

        self.seed(21)
        self.begin()
        level=LEVELS[20]
        rotations={}
        for index,move in enumerate(level["solution"]):
            self.move(level,move,rotations)
            if index==0:
                self.check("Multicolor rotation matches pattern and mounts one slot",len(self.read()["active"]["produced"])==1)
                self.capture("09-multicolor")
        self.check("Multicolor full solution reaches result and unlocks22",21 in self.read()["completed"] and self.read()["unlocked"]==22)
        self.capture("10-rocket-complete")
        self.tap(500,1090,.4)
        self.tap(500,991,.4)
        self.capture("11-settings-en")
        self.tap(500,338,.4)
        self.check("Language button persists Turkish",self.read()["settings"]["language"]=="tr")
        self.tap(500,464,.15)
        self.tap(500,590,.15)
        self.check("Sound and haptics settings toggle independently",not self.read()["settings"]["sound"] and not self.read()["settings"]["haptics"])
        self.capture("12-settings-tr")
        self.tap(119,56,.4)
        self.capture("13-menu-tr")
        self.tap(218,991,.4)
        self.capture("14-level-select-tr")

        self.seed(8,"tr")
        self.begin()
        level=LEVELS[7]
        rotations={}
        for move in level["trap_path"]:
            self.move(level,move,rotations)
        self.capture("15-stuck-tr")
        self.check("Documented trap executes through native touch",len(self.read()["active"]["history"])==len(level["trap_path"]))
        for _ in level["trap_path"]:
            self.tap(330,1224,.35)
        self.check("Repeated free Undo recovers trap start",self.read()["active"]["produced"]==[])
        for move in level["solution"]:
            self.move(level,move,rotations)
        self.check("Recovered trap completes via native touch",8 in self.read()["completed"] and self.read()["active"]=={})
        self.capture("16-recovered-result-tr")
        self.tap(500,1090,.4)
        self.tap(500,991,.4)
        completed=self.read()["completed"]
        self.tap(360,976,.4)
        self.check("Replay tutorial preserves completed progress",self.read()["active"]["level_id"]==1 and self.read()["completed"]==completed)
        self.capture("17-replayed-tutorial-tr")
        self.report()

    def campaign_end(self):
        self.report_suffix="-campaign"
        self.shell("wm", "size", f"1080x{self.height}")
        self.seed(30,"tr")
        self.begin()
        self.capture("18-final-order")
        rotations={}
        for move in LEVELS[29]["solution"]:
            self.move(LEVELS[29],move,rotations)
        p=self.read()
        self.check("Final six-part rocket completes all30 orders exactly once",p["completed"]==list(range(1,31)) and p["unlocked"]==30 and p["active"]=={})
        self.capture("19-campaign-complete")
        self.stop()
        self.launch()
        self.check("Completed campaign persists without duplicate progress",self.read()["completed"]==list(range(1,31)) and self.read()["active"]=={})
        self.tap(218,991,.4)
        self.capture("20-all-levels-open")
        self.tap(100,370,.5)
        self.check("Completed first level can be replayed after campaign",self.read()["active"]["level_id"]==1 and self.read()["completed"]==list(range(1,31)))
        self.report()


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--serial",required=True)
    parser.add_argument("--height",type=int,choices=[1920,2400],default=1920)
    parser.add_argument("--campaign-end",action="store_true")
    args=parser.parse_args()
    check=AndroidCheck(args.serial,args.height)
    check.campaign_end() if args.campaign_end else check.run()
