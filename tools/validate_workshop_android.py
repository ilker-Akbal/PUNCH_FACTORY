"""Real taps on the task AVD only. All fixtures are synthetic, including IAP ownership."""
import argparse
import hashlib
import json
import time
import subprocess
from validate_android_phase5 import Phase5Check, ROOT, PKG, LEVELS


class Workshop(Phase5Check):
    def __init__(self, language, large, tablet=False):
        super().__init__(1536 if tablet else 720, 2048 if tablet else 1280,
                         320 if tablet else 240, language, 'B' if large else 'A')
        for name in ['phase6', 'store', 'rc2', 'workshop']:
            self.strings.update(json.loads((ROOT/f'data/{name}_translations.json').read_text('utf8')))
        self.apk = ROOT/'build/iap/packages/android/PunchFactory-debug.apk'
        self.sha = hashlib.sha256(self.apk.read_bytes()).hexdigest()
        self.shots = ROOT/'build/iap/android'/self.sha[:10]/self.tag
        self.shots=self.shots/str(time.time_ns())
        self.shots.mkdir(parents=True)
        self.sound_enabled = True

    def adb(self, *args, binary=False):
        # Retry a transient transport failure on a read only. Never repeat taps or writes.
        for attempt in range(4):
            try:
                return super().adb(*args, binary=binary)
            except subprocess.CalledProcessError as e:
                if attempt==3 or not (args[:2] in [('emu','avd'),('exec-out','screencap'),('shell','pidof')] or
                        args[:4]==('shell','run-as',PKG,'cat')):
                    raise
                print('Read retry', args[0], e.returncode)
                time.sleep(.6)

    def layout(self):
        for attempt in range(3):
            try:
                return super().layout()
            except json.JSONDecodeError:
                if attempt==2: raise
                time.sleep(.15)

    def button(self,key,literal=False,wait=.6):
        super().button(key,literal,max(.4,wait))

    def report(self):
        data=dict(apk=self.sha, checks=self.results, tag=self.tag, physical_device=False,
                  provider='isolated fixture / official test ads', pids=sorted(self.pids))
        (self.shots/'checks.json').write_text(json.dumps(data, indent=2))

    def fixture(self, name):
        self.seed(ROOT/f'build/test-fixtures/rc2/{name}.json')

    def page(self, name, expected=None):
        time.sleep(.45)
        layout=self.layout()
        deadline=time.monotonic()+8
        while layout['screen']!=(expected or name) and time.monotonic()<deadline:
            time.sleep(.25)
            layout=self.layout()
        self.check(name+' live page',layout['screen']==(expected or name))
        self.audit(name, layout['screen']=='game')
        if layout['screen']!='levels':
            rects=[c['rect'] for c in layout['controls'] if 'caption' in c]
            for x,y,w,h in rects:
                assert min(x,y)>=-1 and x+w<=self.width+1 and y+h<=self.height+1,(name,x,y,w,h)
            for i,(x,y,w,h) in enumerate(rects):
                for u,v,a,b in rects[:i]:
                    assert x+w<=u+1 or u+a<=x+1 or y+h<=v+1 or v+b<=y+1,(name,x,y,u,v)

    def upgrade(self, replay=False):
        old=ROOT/'build/archive/1.0.0-rc2/PunchFactory-debug.apk'
        self.configure()
        if replay:
            self.adb('install','-r',self.apk)
            self.fixture('premium')
            seed=ROOT/'build/test-fixtures/phase5'/f'{self.tag}.json'
            before=json.loads(json.loads(seed.read_text('utf8'))['payload'])
        else:
            self.adb('install','-r',old)
            self.fixture('premium')
            before=self.read()
            self.capture('before-home')
            self.button('factory')
            self.capture('before-factory')
            self.stop()
            self.adb('install','-r',self.apk)
            self.launch()
        assert before['active']['level_id']==116 and before['commerce']['receipts']
        after=self.read()
        for k in ['completed','unlocked','economy','settings','commerce','modes']:
            self.check('Update preserves '+k,after[k]==before[k])
        self.check('Untouched Diamond ledger',all(after['assists'][k]==before['assists'][k] for k in
                   ['operations','wallet','campaign_ids','daily_ids']))
        self.check('Changed active board only',after['active']['level_id']==116 and not after['active']['history']
                   and before['active_signature']!=after['active_signature'])
        self.page('recipe_notice')
        self.button('understood')
        self.stop()
        self.launch()
        self.page('after-home','home')
        self.button('continue')
        self.page('migrated','game')
        self.stop()
        self.report()

    def cards(self,balance):
        for currency in ('coins', 'diamonds'):
            if currency=='diamonds': self.button('diamonds_tab')
            self.page('shop_'+currency,'shop')
            controls=self.layout()['controls']
            buy=[c for c in controls if c.get('caption')==self.tr('pack_buy')]
            self.check('Three disabled offers without Play '+currency,len(buy)==3 and not any(c['enabled'] for c in buy))
            self.tap_px(*self.center(buy[0]['rect']))
            self.check('Disabled item keeps balance',self.read()['economy']['wallet']==balance)

    def level35(self):
        self.seed(ROOT/'build/test-fixtures/iap/level35.json')
        self.button('continue',wait=.8)
        self.page('level35','game')
        board=self.read()
        assert board['active']['level_id']==35 and board['economy']['equipped']['press']==3

    def shop_only(self):
        self.configure()
        self.adb('install','-r',self.apk)
        self.fixture('ready30')
        self.button('shop')
        self.cards(3000)
        self.level35()
        self.stop()
        self.report()

    def smoke(self):
        self.configure()
        self.adb('install','-r',self.apk)
        self.fixture('ready30')
        self.page('home')
        self.button('factory')
        self.page('factory')
        self.button(self.tr('f_buy')%100,True)
        self.page('purchased','factory')
        assert self.read()['economy']['wallet']==2900
        self.button('back')
        self.button('shop')
        self.cards(2900)
        self.button('back')
        self.button('factory')
        self.button('item_material_rack')
        self.button(self.tr('f_buy')%100,True)
        assert self.read()['economy']['owned']['material_rack']==1 and self.read()['economy']['wallet']==2800
        self.button('looks')
        self.button('supporter')
        self.page('legacy','factory')
        self.button('back')
        self.button('product_collection')
        self.page('collection')
        self.button('go_showroom')
        self.page('gallery-locked','factory')
        self.button(self.tr('f_unlock_room')%300,True)
        self.page('gallery','factory')
        self.button('exhibits')
        self.button('display_product')
        time.sleep(.35)
        assert self.read()['economy']['exhibits'][0]=='robot'
        self.page('exhibit','factory')
        self.button('back')
        self.button('modes')
        self.page('modes')
        self.button('mode_rush')
        self.button('mode_start',wait=1)
        self.page('rush','game')
        self.button('pause')
        self.page('mode_pause')
        left=self.read()['modes']['rush']['remaining_ms']
        self.button('restart',wait=.8)
        assert self.layout()['screen']=='game'
        self.button('pause')
        self.check('Restart never resets Rush time',0<self.read()['modes']['rush']['remaining_ms']<=left)
        self.button('home')
        self.button('levels')
        self.page('levels')
        self.button('levels_first',wait=.6)
        self.tap_px(*self.center(next(
            c['rect'] for c in self.layout()['controls'] if c.get('level_id')==2)),wait=.7)
        self.page('game')
        level=LEVELS[1]
        self.move(level,level['solution'][0],{})
        self.page('advanced','game')
        self.check('Committed cut advances to next die', [c['recipe'] for c in self.layout()['cards'] if c['selected']]==[level['solution'][1]['recipe']])
        self.button('undo_cost',wait=.6)
        assert self.read()['assists']['wallet']==19
        self.button('hint_cost',wait=1.8)
        assert self.read()['assists']['wallet']==17
        self.page('hint','game')
        self.button('pause')
        self.page('pause')
        self.button('settings')
        self.page('settings')
        self.button('back')
        self.button('restart')
        rotations={}
        for step in level['solution']:
            self.move(level,step,rotations)
        self.page('result')
        self.level35()
        self.fixture('loss')
        self.button('continue',wait=.6)
        self.page('loss')
        self.button('restart_free')
        self.page('restart','game')
        self.stop()
        self.report()


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    migration=parser.add_mutually_exclusive_group()
    migration.add_argument('--upgrade',action='store_true')
    migration.add_argument('--replay-migration',action='store_true')
    migration.add_argument('--shop-only',action='store_true')
    parser.add_argument('--large',action='store_true')
    parser.add_argument('--tablet',action='store_true')
    parser.add_argument('--language',choices=['tr','en'],default='tr')
    opts=parser.parse_args()
    c=Workshop(opts.language,opts.large,opts.tablet)
    assert c.adb('emu','avd','name').splitlines()[0].strip()=='PunchFactory_Phase1'
    c.adb('wait-for-device')
    assert c.shell('getprop','sys.boot_completed').strip()=='1'
    if opts.upgrade or opts.replay_migration: c.upgrade(opts.replay_migration)
    elif opts.shop_only: c.shop_only()
    else: c.smoke()
