"""0.2.0 native-touch checks; only PunchFactory_Phase1 task AVD is accepted.
Historical debug APK/save seeding is confined to that AVD. No game debug hooks.
"""
import argparse
import hashlib
import json
import time
from pathlib import Path
from PIL import Image
from validate_android import AndroidCheck, ROOT, PKG, LEVELS


class Phase2Check(AndroidCheck):
    def __init__(self, serial, height):
        super().__init__(serial, height)
        self.report_suffix="-0.2.0"
        self.shots=ROOT/"build/screenshots/0.2.0"/str(height)
        self.shots.mkdir(parents=True,exist_ok=True)
        self.oracles=json.loads((ROOT/"build/fixtures/hint_oracles.json").read_text(encoding="utf-8"))
        self.hint_timings=[]

    def report(self):
        report={"version":"0.2.0","serial":self.serial,"resolution":f"1080x{self.height}",
                "apk_sha256":hashlib.sha256((ROOT/"build/android/PunchFactory-debug.apk").read_bytes()).hexdigest(),
                "checks":self.results,"hint_request_to_capture_ms":self.hint_timings,
                "scope":"Dedicated API34 AVD, native Android touch input; timing includes ADB/capture overhead; not physical-device or human-play evidence"}
        path=ROOT/"build/test-results"/f"android-{self.height}-0.2.0.json"
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding="utf-8")

    def seed_file(self, filename):
        self.stop()
        source=ROOT/"build/fixtures"/filename
        self.adb("push",source,"/data/local/tmp/pf-fixture.json")
        self.shell("run-as",PKG,"cp","/data/local/tmp/pf-fixture.json","files/progress.json")
        self.shell("run-as",PKG,"rm","-f","files/progress.json.bak","files/progress.json.tmp")
        self.shell("rm","/data/local/tmp/pf-fixture.json")
        self.launch()

    def green_preview(self,path):
        image=Image.open(path).convert("RGB")
        board=image.crop((171,round(633+self.offset),909,round(1371+self.offset)))
        return sum(1 for r,g,b in board.getdata() if abs(r-212)<4 and abs(g-245)<4 and abs(b-162)<4)>300

    def hint_cut(self, oracle_key, screenshot):
        oracle=self.oracles[oracle_key]
        before=self.read()["active"]
        self.check(f"Hint {oracle_key} starts from expected current state",before==oracle["state"])
        started=time.monotonic()
        self.tap(586,953,.08)
        deadline=time.monotonic()+4
        preview=False
        while time.monotonic()<deadline:
            path=self.capture(screenshot)
            if self.green_preview(path):
                preview=True
                break
            time.sleep(.08)
        self.hint_timings.append({"case":oracle_key,"elapsed_ms":round((time.monotonic()-started)*1000,2),"preview":preview})
        self.check(f"Hint {oracle_key} highlights a verified move without changing state",preview and self.read()["active"]==before)
        move=oracle["move"]
        # Deliberately do NOT select a card or rotate: the hint must have done both.
        self.tap(114+move["x"]*82+32,422+move["y"]*82+32,2.0)
        self.check(f"Hint {oracle_key} selects correct recipe orientation and position",self.read()["active"]==oracle["expected_after"])

    def finish_recorded(self, level_id, start=0):
        rotations={}
        for index,move in enumerate(LEVELS[level_id-1]["solution"][start:],start=start):
            self.move(LEVELS[level_id-1],move,rotations,wait=2.0)
            profile=self.read()
            committed=(profile["active"]=={} and level_id in profile["completed"]) or len(profile["active"].get("produced",[]))==index+1
            if not committed:
                self.check(f"Level{level_id} recorded cut{index+1} commits through native touch",False)
        self.check(f"Level{level_id} mounts all required parts once",level_id in self.read()["completed"] and self.read()["active"]=={})

    def upgrade(self):
        self.stop()
        self.adb("install","-r","-d",ROOT/"build/archive/0.1.0/PunchFactory-debug.apk")
        self.seed_file("legacy-midway.json")
        legacy=self.read()
        self.check("Historical APK really opens the captured0.1.0 midpoint",legacy["schema_version"]==1 and len(legacy["active"]["history"])==1)
        self.begin()
        self.capture("00-old-apk-midpoint")
        self.stop()
        self.adb("install","-r",ROOT/"build/android/PunchFactory-debug.apk")
        self.launch()
        migrated=self.read()
        self.check("APK update keeps progress preferences and active undo history",migrated["schema_version"]==2 and migrated["content_version"]=="0.2.0" and migrated["completed"]==legacy["completed"] and migrated["settings"]==legacy["settings"] and len(migrated["active"]["history"])==1 and migrated["active"]["produced"]==legacy["active"]["produced"])
        self.begin()
        self.capture("01-upgraded-midpoint")
        self.tap(330,1224,.4)
        self.check("Undo from an actual updated APK restores the pre0.2.0 attempt",self.read()["active"]["history"]==[] and self.read()["active"]["produced"]==[])

    def firetruck(self):
        self.seed(47)
        self.begin()
        self.finish_recorded(47)
        self.capture("26-firetruck-assembled")

    def run_phase2(self, upgrade=False):
        self.shell("wm","size",f"1080x{self.height}")
        if upgrade: self.upgrade()
        else:
            self.stop()
            self.adb("install","-r",ROOT/"build/android/PunchFactory-debug.apk")

        self.seed_file("legacy-completed30.json")
        self.check("Legacy completed campaign unlocks31 without tutorial reset",self.read()["unlocked"]==31 and self.read()["completed"]==list(range(1,31)) and self.read()["active"]=={})
        self.begin()
        self.check("Continue after old campaign opens level31",self.read()["active"]["level_id"]==31)
        self.capture("02-first-new-product")
        self.finish_recorded(31)
        self.capture("03-train-assembled")

        self.seed(46)
        self.begin()
        self.capture("04-pin-tutorial")
        before=self.read()["active"]
        self.tap(144,1070,.15)
        self.tap(392,782,.4)
        self.check("A cut covering a fixed pin is rejected without state mutation",self.read()["active"]==before)
        self.motion("DOWN",144,1070)
        self.motion("MOVE",392,850)
        self.capture("05-pin-collision-preview")
        self.motion("UP",700,850)
        self.hint_cut("start46","06-pin-hint")
        self.check("L cut may wrap a pin in its uncovered corner",self.read()["active"]["pins"]==before["pins"])
        self.tap(330,1224,.4)
        self.check("Undo restores pinned board and assembly",self.read()["active"]==before)
        self.finish_recorded(46)
        self.capture("07-helicopter-assembled")

        self.seed(81)
        self.begin()
        self.capture("08-layer-tutorial")
        before=self.read()["active"]
        self.hint_cut("start81","09-layer-hint")
        self.capture("10-lower-layer-revealed")
        self.check("One layered cut creates exactly one piece",len(self.read()["active"]["produced"])==1)
        self.tap(330,1224,.4)
        self.check("Undo restores both visible and buried colors",self.read()["active"]==before)
        self.finish_recorded(81)
        self.capture("11-sailboat-assembled")

        self.seed(116)
        self.begin()
        self.capture("12-combined-board")
        self.hint_cut("start116","13-combined-hint")
        self.tap(330,1224,.4)
        hinted=self.oracles["start116"]["move"]
        # Undo preserves card orientation; account for the orientation selected by Hint.
        self.move(LEVELS[115],LEVELS[115]["solution"][0],{hinted["recipe"]:hinted["rotation"]},wait=.02)
        deadline=time.monotonic()+3
        while time.monotonic()<deadline and len(self.read()["active"]["produced"])!=1:
            time.sleep(.02)
        interrupted=self.read()["active"]
        self.stop()
        self.launch()
        self.begin()
        self.check("Closing during a combined cut preserves one complete logical transaction",interrupted==self.oracles["after116"]["state"] and self.read()["active"]==interrupted)
        self.hint_cut("after116","14-current-state-hint")
        self.tap(330,1224,.4)
        saved=self.read()["active"]
        self.stop()
        self.launch()
        self.begin()
        self.check("Combined pins/layers save and undo history survive force-stop",self.read()["active"]==saved)
        self.capture("15-combined-resumed")
        self.finish_recorded(116,start=1)
        self.capture("16-plane-assembled")

        self.seed(99)
        self.begin()
        initial=self.read()["active"]
        started=time.monotonic()
        self.tap(586,953,.05)
        path=self.capture("17-search-in-progress")
        elapsed=time.monotonic()-started
        self.check("Hard search yields while board remains interactive",elapsed<1.5 and not self.green_preview(path) and self.read()["active"]==initial)
        self.tap(556,1224,.1)
        time.sleep(1.6)
        path=self.capture("18-restart-cancelled-search")
        self.check("Restart during search prevents stale results on the new attempt",self.read()["active"]==initial and not self.green_preview(path))

        self.seed(30)
        self.begin()
        self.finish_recorded(30)
        self.capture("19-level30-is-no-longer-the-end")
        self.tap(360,980,.5)
        self.check("Next after30 reaches31 in the new campaign",self.read()["active"]["level_id"]==31)

        self.seed(150,"tr")
        self.begin()
        self.capture("20-final-order-tr")
        self.finish_recorded(150)
        self.check("150th order finishes the expanded campaign exactly once",self.read()["completed"]==list(range(1,151)) and self.read()["unlocked"]==150)
        self.capture("21-final-crane-and-campaign")
        self.tap(360,980,.5)
        self.capture("22-last-level-page")
        self.tap(130,1148,.4)
        self.capture("23-previous-level-page")
        self.check("Pagination preserves completed progress",self.read()["completed"]==list(range(1,151)))
        self.tap(119,56,.4)
        self.tap(500,991,.4)
        self.capture("24-settings-tr")
        self.tap(500,338,.4)
        self.check("TR to EN preference persists on0.2.0",self.read()["settings"]["language"]=="en")
        self.capture("25-settings-en")
        self.firetruck()
        self.report()


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--serial",required=True)
    parser.add_argument("--height",type=int,choices=[1920,2400],default=1920)
    parser.add_argument("--upgrade",action="store_true",help="Exercise real historical APK→new APK update in the dedicatedAVD")
    args=parser.parse_args()
    Phase2Check(args.serial,args.height).run_phase2(args.upgrade)
