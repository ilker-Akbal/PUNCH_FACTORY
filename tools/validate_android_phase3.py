"""Phase3 native-touch acceptance on the task-owned, explicitly selected AVD only."""
import argparse
import hashlib
import json
import time
from pathlib import Path
from PIL import Image, ImageChops
from validate_android import AndroidCheck, ROOT, PKG, LEVELS


class Phase3Check(AndroidCheck):
    def __init__(self,serial,height):
        super().__init__(serial,height)
        self.shots=ROOT/'build/screenshots/0.3.0'/str(height)
        self.shots.mkdir(parents=True,exist_ok=True)
        self.fixtures=ROOT/'build/fixtures/0.3.0'
        self.visual_pairs=[]

    def report(self):
        path=ROOT/'build/test-results'/f'android-{self.height}-0.3.0.json'
        payload={'version':'0.3.0','serial':self.serial,'resolution':f'1080x{self.height}',
                 'apk_sha256':hashlib.sha256((ROOT/'build/android/PunchFactory-debug.apk').read_bytes()).hexdigest(),
                 'checks':self.results,'visual_pairs':self.visual_pairs,
                 'scope':'Native Android touch on dedicated API34 hostGPU AVD; fixture progression is prepared through production economy; images require separate visual review; not human play or physical-device/FPS evidence'}
        path.write_text(json.dumps(payload,ensure_ascii=False,indent=2),encoding='utf-8')

    def seed_file(self,filename):
        self.stop()
        self.adb('push',self.fixtures/filename,'/data/local/tmp/pf-fixture.json')
        self.shell('run-as',PKG,'cp','/data/local/tmp/pf-fixture.json','files/progress.json')
        self.shell('run-as',PKG,'rm','-f','files/progress.json.bak','files/progress.json.tmp')
        self.shell('rm','/data/local/tmp/pf-fixture.json')
        self.launch()

    def factory(self): self.tap(218,991,.5)
    def room(self,index): self.tap(144+216*index,236,.4)
    def buy(self): self.tap(506,1057,1.0)
    def next_preview(self): self.tap(519,999,.3)
    def appearance(self,tier): self.tap(134+149*tier,1155,.3)
    def gallery_slot(self,slot): self.tap(159+202*slot,616,.3)

    def select_product(self,index):
        self.tap(144+(index%3)*216,312+(index//3)*176,.3)

    def place_product(self,slot,index):
        self.gallery_slot(slot)
        self.select_product(index)
        self.tap(245,1148,.4)
        product_id=json.loads((ROOT/'data/products.json').read_text(encoding='utf-8'))[index]['id']
        self.wait_profile(lambda p:p['economy']['exhibits'][slot]==product_id)
        time.sleep(.25)

    def wait_profile(self,predicate,timeout=5):
        deadline=time.monotonic()+timeout
        while time.monotonic()<deadline:
            profile=self.read()
            if predicate(profile): return profile
            time.sleep(.1)
        return self.read()

    def rapid_buy(self):
        x=round(506*1.5);y=round(1057*1.5+self.offset)
        self.shell('sh','-c',f"'input tap {x} {y}; input tap {x} {y}'")
        time.sleep(.6)

    def scene_diff(self,before,after,label):
        box=(66,round(278*1.5+self.offset),1014,round(658*1.5+self.offset))
        a=Image.open(before).convert('RGB').crop(box)
        b=Image.open(after).convert('RGB').crop(box)
        diff=ImageChops.difference(a,b)
        changed=sum(1 for pixel in diff.getdata() if max(pixel)>12)
        self.visual_pairs.append({'label':label,'before':str(before.relative_to(ROOT)),'after':str(after.relative_to(ROOT)),'scene_changed_pixels':changed})
        self.check(label+' changes actual scene pixels',changed>500)

    def upgrade(self):
        self.stop()
        self.adb('install','-r','-d',ROOT/'build/archive/0.2.0/PunchFactory-debug.apk')
        self.seed_file('legacy02-midway116.json')
        old=self.read()
        self.check('Historical0.2.0 APK opens actual pinned layered midpoint',old['schema_version']==2 and 'economy' not in old and len(old['active']['history'])==2)
        self.begin()
        self.capture('00-old02-midpoint')
        self.stop()
        self.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk')
        self.launch()
        p=self.read()
        self.check('Real APK update preserves board history preferences and grants only actual earnedcoins',p['schema_version']==3 and p['content_version']=='0.3.0' and p['active']==old['active'] and p['settings']==old['settings'] and p['completed']==old['completed'] and p['economy']['wallet']==len(old['completed'])*100 and p['economy']['rewarded_ids']==old['completed'])
        self.capture('01-one-migration-summary')
        self.tap(360,719,.4)
        self.check('Migration summary acknowledges once',self.read()['economy']['seen']['migration_notice'])
        saved=self.read()
        self.stop();self.launch()
        self.check('Reopen never grants migrationcoins twice',self.read()==saved)
        self.capture('02-upgraded-home')
        self.begin()
        self.tap(330,1224,.4)
        p=self.read()
        self.check('Old midpoint undo works after actual APK update without changing wallet',len(p['active']['history'])==1 and p['economy']==saved['economy'])
        self.capture('03-upgraded-undo')

    def run_phase3(self,upgrade=False):
        self.shell('wm','size',f'1080x{self.height}')
        if upgrade: self.upgrade()
        else:
            self.stop()
            self.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk')

        self.seed_file('fresh-en.json')
        self.check('Fresh nativeprofile has0coins and0products',self.read()['economy']['wallet']==0 and self.read()['economy']['collection']==[])
        self.capture('04-fresh-home')
        self.begin()
        self.move(LEVELS[0],LEVELS[0]['solution'][0],{},wait=2)
        p=self.read()
        self.check('First nativecompletion grants100coins andoneproduct atomically',p['completed']==[1] and p['economy']['wallet']==100 and p['economy']['rewarded_ids']==[1] and p['economy']['collection']==['robot'] and p['active']=={})
        self.capture('05-first-reward')
        self.tap(218,1172,.5)
        self.move(LEVELS[0],LEVELS[0]['solution'][0],{},wait=2)
        self.check('Native replay grants0coins andno duplicate product',self.read()['economy']==p['economy'])
        self.capture('06-replay-already-rewarded')
        self.tap(360,1080,.5)
        before=self.capture('07-first-upgrade-before')
        self.rapid_buy()
        p=self.read()
        self.check('First upgrade spends100once andinstallsPress1',p['economy']['wallet']==0 and p['economy']['owned']['press']==1 and p['economy']['equipped']['press']==1)
        after=self.capture('08-first-upgrade-after')
        self.scene_diff(before,after,'First press upgrade')
        self.next_preview()
        self.capture('09-next-tier-insufficient')
        self.buy()
        self.check('Unaffordable nexttier leavesprofile unchanged',self.read()==p)
        self.room(1)
        self.capture('10-locked-showroom')
        self.tap(520,1235,.4)
        self.capture('11-collection-one-owned')
        self.select_product(4)
        self.capture('12-locked-product-preview')
        self.check('Browsing locked products never grants ownership',self.read()['economy']['collection']==['robot'])

        self.seed_file('blocked19-en.json');self.factory();self.room(1)
        before=self.read()
        self.capture('13-room-needs20-orders')
        self.tap(360,1086,.3)
        self.check('19uniqueorders cannot unlockshowroom despite enoughcoins',self.read()==before and before['economy']['wallet']==1900)
        self.seed_file('poor20-en.json');self.factory();self.room(1)
        before=self.read()
        self.capture('14-room-condition-met-coins-short')
        self.tap(360,1086,.3)
        self.check('20orders without300coins cannot unlockshowroom',self.read()==before and before['economy']['wallet']==200)

        self.seed_file('rich-active-en.json')
        initial=self.read()['active']
        self.begin();self.capture('15-active-puzzle-before-factory')
        self.tap(599,65,.3);self.tap(218,1067,.5)
        before=self.capture('16-rich-workshop-before')
        self.rapid_buy()
        p=self.read()
        self.check('Rapid samebutton purchase with15000coins buys onlytarget1',p['economy']['wallet']==14900 and p['economy']['owned']['press']==1)
        self.next_preview();self.buy()
        self.check('Explicit nextpreview buys target2at200',self.read()['economy']['wallet']==14700 and self.read()['economy']['owned']['press']==2)
        self.capture('17-press-tier2')
        self.next_preview();self.buy()
        after=self.capture('18-press-tier3')
        self.scene_diff(before,after,'Tier3 press geometry')
        self.appearance(1)
        p=self.read()
        self.check('Ownedolderlook isfree andpreserves highesttier',p['economy']['wallet']==14400 and p['economy']['owned']['press']==3 and p['economy']['equipped']['press']==1)
        self.capture('19-free-older-appearance')
        self.tap(196,1235,.5)
        self.check('Returnfromfactory keeps exactactive puzzlehistory',self.read()['active']==initial)
        self.tap(330,1224,.4)
        expected=initial['history'][-1].copy();expected['history']=initial['history'][:-1]
        p=self.read()
        self.check('Undo precedingcut preservesfactoryspend andownership',p['active']==expected and p['economy']['wallet']==14400 and p['economy']['owned']['press']==3)
        self.capture('20-undo-after-purchase')
        self.tap(599,65,.3);self.tap(218,1067,.5);self.room(1)
        self.tap(360,1086,.4)
        self.check('Showroomunlock charges300 exactlyonce',self.read()['economy']['wallet']==14100 and 'showroom' in self.read()['economy']['rooms'])
        self.capture('21-showroom-empty')
        self.place_product(0,0);self.place_product(1,1)
        self.check('Two owned products occupy distinctgalleryslots',self.read()['economy']['exhibits']==['robot','car',''])
        self.place_product(1,0)
        self.check('Selecting alreadydisplayed product swaps withoutduplicates',self.read()['economy']['exhibits']==['car','robot',''])
        self.capture('22-exhibit-swap')
        self.place_product(2,8)
        self.capture('23-three-products-displayed')
        self.gallery_slot(0);self.tap(571,1148,.4)
        self.wait_profile(lambda p:p['economy']['exhibits'][0]=='')
        self.check('Clearingexhibit keepsallcollectionownership',self.read()['economy']['exhibits']==['','robot','crane'] and len(self.read()['economy']['collection'])==9)
        self.place_product(0,5)
        saved=self.read()
        self.stop();self.launch()
        self.check('Relaunch preserves wallet ownership oldlook exhibitlayout andactivehistory',self.read()==saved)
        self.factory();self.room(1);self.capture('24-showroom-after-reopen')
        self.room(2);self.tap(360,1086,.4)
        self.check('Shippingunlock charges600 withoutchangingcampaign',self.read()['economy']['wallet']==13500 and len(self.read()['completed'])==150 and 'shipping' in self.read()['economy']['rooms'])
        self.buy()
        self.check('Shippingobject usescatalog400coin tierprice',self.read()['economy']['wallet']==13100 and self.read()['economy']['owned']['packing_table']==1)
        self.capture('25-shipping-first-upgrade')
        self.tap(119,56,.3);self.tap(500,1089,.4)
        self.capture('26-settings-en')
        self.tap(500,338,.4)
        self.check('Phase3languagechange persistsTR',self.read()['settings']['language']=='tr')
        self.capture('27-settings-tr')
        self.tap(119,56,.3);self.factory();self.room(2)
        self.capture('28-shipping-tr')

        before_scenes=[]
        self.seed_file('full-catalog-hidden-tr.json');self.factory()
        for room in range(3):
            self.room(room)
            before_scenes.append(self.capture(f'29-room{room}-all-uninstalled'))
        self.seed_file('full-catalog-tr.json');self.factory()
        for room in range(3):
            self.room(room)
            after=self.capture(f'30-room{room}-all-tier3')
            self.scene_diff(before_scenes[room],after,f'Room{room} allthreeobjects upgraded')
        self.check('Fullyboughtcatalog leaves1500coins andall27tiers',self.read()['economy']['wallet']==1500 and sum(self.read()['economy']['owned'].values())==27)
        self.report()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--serial',required=True)
    parser.add_argument('--height',type=int,choices=[1920,2400],default=1920)
    parser.add_argument('--upgrade',action='store_true')
    args=parser.parse_args()
    Phase3Check(args.serial,args.height).run_phase3(args.upgrade)
