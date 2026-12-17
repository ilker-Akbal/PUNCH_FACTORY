"""Real taps on the task AVD only. All fixtures are synthetic, including IAP ownership."""
import argparse
import android_env
import hashlib
import json
import time
import subprocess
from validate_android_phase5 import Phase5Check, ROOT, PKG, LEVELS


class Workshop(Phase5Check):
    def __init__(self, language, large, tablet=False, tall=False):
        super().__init__(1536 if tablet else (1080 if tall else 720), 2048 if tablet else (2400 if tall else 1280),
                         320 if tablet else (450 if tall else 300), language, 'B' if large else 'A')
        for name in ['phase6', 'store', 'rc2', 'workshop']:
            self.strings.update(json.loads((ROOT/f'data/{name}_translations.json').read_text('utf8')))
        self.apk = ROOT/'build/b4/packages/android/PunchFactory-debug.apk'
        self.sha = hashlib.sha256(self.apk.read_bytes()).hexdigest()
        self.shots = ROOT/'build/b4/android'/self.sha[:10]/self.tag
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

    def inject(self, name, legacy=False):
        # Both slots belong to the dedicated, previously backed up QA app.
        self.stop()
        folder='tests/fixtures/build3' if legacy else 'build/test-fixtures/b4'
        p=json.loads(json.loads((ROOT/f'{folder}/{name}.json').read_text('utf8'))['payload'])
        large=self.profile=='B'
        p['settings'].update(language=self.language, sound=True, haptics=False,
                             text_size='large' if large else 'normal', high_contrast=large,
                             reduced_motion=large, effects='low' if large else 'standard')
        body=json.dumps(p,separators=(',',':'),ensure_ascii=False)
        blob=json.dumps(dict(payload=body,sha256=hashlib.sha256(body.encode()).hexdigest()),ensure_ascii=False).encode()
        self.shell('run-as',PKG,'mkdir','-p','files')
        for file in ['progress.json','progress.json.bak']:
            subprocess.run([str(android_env.shared_sdk()/'platform-tools/adb.exe'),'-s',self.serial,
                            'shell','-T',f"run-as {PKG} sh -c 'cat > files/{file}'"],
                           input=blob,capture_output=True,timeout=30,check=True)
        assert self.read()==p
        return p

    def fixture(self,name):
        self.inject(name)
        self.launch()

    def capture(self,name):
        layout=self.layout()
        (self.shots/(name+'-layout.json')).write_text(json.dumps(layout,ensure_ascii=False,indent=2),encoding='utf8')
        data=self.adb('exec-out','screencap','-p',binary=True)
        assert data.startswith(b'\x89PNG')
        (self.shots/(name+'.png')).write_bytes(data)

    def page(self, name, expected=None):
        time.sleep(.45)
        layout=self.layout()
        deadline=time.monotonic()+8
        while layout['screen']!=(expected or name) and time.monotonic()<deadline:
            time.sleep(.25)
            layout=self.layout()
        self.check(name+' live page',layout['screen']==(expected or name))
        self.audit(name, layout['screen']=='game')
        self.check(name+' no help detour', not any(c.get('caption','').casefold() in
                       ('bilgi','info','more','i','rehber','guide') for c in layout['controls']))
        if layout['screen'] not in ['levels','settings']:
            rects=[c['rect'] for c in layout['controls'] if 'caption' in c]
            for x,y,w,h in rects:
                assert min(x,y)>=-1 and x+w<=self.width+1 and y+h<=self.height+1,(name,x,y,w,h)
            for i,(x,y,w,h) in enumerate(rects):
                for u,v,a,b in rects[:i]:
                    assert x+w<=u+1 or u+a<=x+1 or y+h<=v+1 or v+b<=y+1,(name,x,y,u,v)

    def upgrade(self):
        self.configure()
        before=self.inject('hint_rooms',True)
        self.adb('install','-r',self.apk)
        self.launch()
        self.page('migrated-home','home')
        after=self.read()
        for k in ['completed','unlocked','settings','commerce','modes','active','active_signature','assists']:
            self.check('schema 6 to 7 preserves '+k,after[k]==before[k])
        self.check('One fee refund',after['economy']['wallet']==before['economy']['wallet']+900 and after['schema_version']==7)
        self.button('continue')
        self.page('migrated-hint','game')
        self.stop()
        self.launch()
        self.check('Reopen does not pay twice',self.read()['economy']==after['economy'])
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


    def action(self,prefix,wait=.65):
        for _ in range(22):
            for control in self.layout()['controls']:
                if control.get('caption','').startswith(self.tr(prefix)) and control['enabled']:
                    self.tap_px(*self.center(control['rect']),wait=wait)
                    return
            time.sleep(.25)
        raise AssertionError('Missing '+prefix)

    def launch_board(self,name):
        self.fixture(name)
        self.button('continue',wait=.85)

    def shipment(self):
        self.fixture('four')
        self.page('home')
        self.button('factory')
        self.page('factory')
        p=self.read()
        self.action('line_up')
        self.page('upgrade-cost','factory')
        self.check('Await confirmation',self.read()==p)
        self.button('confirm_b4')
        self.page('line-one','factory')
        self.check('Upgrade single 300 charge',self.read()['economy']['wallet']==100)
        self.action('make_boost')
        self.page('shortfall','factory')
        self.check('Cannot overdraw',not any(x.get('caption')==self.tr('confirm_b4') and x['enabled'] for x in self.layout()['controls']))
        self.button('drop_trial')
        self.button('continue')
        self.page('game')
        level=LEVELS[4]
        rotations={}
        for i,step in enumerate(level['solution']):
            self.move(level,step,rotations,drag=i==0,wait=1.05)
            if i<len(level['solution'])-1:
                self.check('Drag/tap cut '+str(i),len(self.read()['active']['history'])==i+1)
        self.page('shipment','result')
        p=self.read()
        self.check('5th box grants once',len(p['completed'])==5 and p['economy']['wallet']==200 and p['assists']['wallet']==10)
        self.button('next')
        self.page('next-level','game')
        self.check('Next immediately',self.read()['active']['level_id']==6)
        self.button('pause')
        self.page('pause')
        self.button('settings')
        self.page('settings')
        self.button('back')
        self.button('home')
        self.button('settings')
        self.button('license_b4')
        self.page('licenses')
        self.button('back')
        self.button('back')
        self.button('shop')
        self.cards(200)
        self.button('back')
        self.button('factory')
        self.page('after-shipment','factory')
        self.button('cust')
        self.page('customize')
        self.button('supporter')
        self.page('restore','customize')
        self.button('back')
        self.button('back')
        self.button('product_collection')
        self.page('collection')
        self.button(self.tr('slot_label')%1,True)
        self.check('Exhibit on same page', self.read()['economy']['exhibits'][0]=='robot' and self.layout()['screen']=='collection')
        self.page('exhibit','collection')
        self.report()

    def practice(self):
        self.launch_board('practice')
        self.page('level35','game')
        before=self.read()
        level=LEVELS[34]
        m=level['solution'][0]
        self.button('trial')
        self.page('trial-stock','game')
        self.button('confirm_b4')
        self.button('drop_trial')
        self.check('Cancel before result free',self.read()==before)
        self.button('trial')
        self.button('confirm_b4')
        rotations={}
        self.move(level,m,rotations,wait=.75)
        self.page('trial-result','game')
        paid=self.read()
        ops=paid['economy']['production']['operations']
        self.check('Trial takes stock only, no move',paid['active']==before['active'] and paid['economy']['wallet']==before['economy']['wallet'] and len(ops)==1 and ops[0]['cost']==0 and ops[0]['used']==1)
        self.button('try_again')
        self.move(level,m,rotations,wait=.75)
        self.button('drop_trial')
        self.check('Second trial free',self.read()==paid)
        self.shell('input','keyevent','4')
        self.page('android-back','pause')
        self.button('resume')
        self.shell('input','keyevent','3')
        time.sleep(1)
        self.launch()
        self.page('foreground','game')
        self.stop()
        self.launch()
        self.button('continue')
        self.button('trial')
        self.move(level,m,{},wait=.75)
        self.check('Paid position survives relaunch',self.read()==paid)
        self.button('cut_now',wait=1.2)
        self.page('committed','game')
        after=self.read()
        self.check('Single cut closes access',len(after['active']['history'])==1 and 'trial' not in after['assists']['attempts']['campaign'])
        self.button('undo_cost')
        self.check('Undo -1',self.read()['assists']['wallet']==paid['assists']['wallet']-1)
        self.button('hint_cost',wait=2)
        self.check('Hint -2',self.read()['assists']['wallet']==paid['assists']['wallet']-3)
        self.page('paid-hint','game')
        self.report()

    def rescue(self):
        self.launch_board('lost35')
        self.page('lost35','loss')
        before=self.read()
        self.action('rescue')
        self.page('confirm-rescue','loss')
        self.button('confirm_b4')
        self.page('rescued','game')
        p=self.read()
        self.check('Nearest 2, retain 1, one right',len(p['active']['produced'])==1 and len(p['active']['history'])==1 and p['economy']['wallet']==before['economy']['wallet'] and p['economy']['production']['operations'][-1]['kind']=='rescue')
        self.launch_board('lost36')
        self.page('lost36','loss')
        self.check('No rescue at origin',not any(c.get('caption','').startswith(self.tr('rescue')) for c in self.layout()['controls']))
        self.button('restart_free')
        self.page('restarted36','game')
        self.check('Free restart',not self.read()['economy']['production']['operations'])
        self.report()

    def last(self):
        self.launch_board('last')
        self.page('last-puzzle','game')
        d=LEVELS[299]
        assert len(self.read()['active']['history'])==len(d['solution'])-1
        self.move(d,d['solution'][-1],{},wait=1.2)
        self.page('campaign-complete','result')
        p=self.read()
        self.check('Campaign cap',p['unlocked']==300 and len(p['completed'])==300 and p['assists']['wallet']==128)
        self.check('60 shipments',any(self.tr('boxes_done') in c.get('text','') for c in self.layout()['controls']))
        self.button('home')
        self.button('factory')
        self.page('full','factory')
        self.check('No level 301',any(c.get('caption')==self.tr('play_order')%300 for c in self.layout()['controls']))
        self.button('back')
        self.button('levels')
        self.button('levels_last')
        self.page('last-selection','levels')
        self.check('Final selector',any(c.get('level_id')==300 and c['enabled'] for c in self.layout()['controls']))
        self.report()

    def direct(self):
        self.launch_board('direct')
        self.page('empty-stock','loss')
        before=self.read()
        self.action('rescue')
        self.page('instant-cost','loss')
        self.button('drop_trial')
        self.check('Instant purchase cancellation',self.read()==before)
        self.action('rescue')
        self.button('confirm_b4')
        self.page('instant-rescue','game')
        p=self.read()
        op=p['economy']['production']['operations'][-1]
        self.check('One 275 payment',before['economy']['wallet']==p['economy']['wallet']+275 and op['used']==op['made']==1)
        self.button('pause')
        self.button('home')
        self.button('factory')
        self.action('make_boost')
        self.page('stock-confirm','factory')
        self.button('confirm_b4')
        self.page('stock-added','factory')
        final=self.read()
        self.check('Crafted one only',final['economy']['wallet']==p['economy']['wallet']-175 and final['economy']['production']['operations'][-1]['used']==0)
        self.report()

    def rush(self):
        self.fixture('practice')
        self.button('modes')
        self.button('mode_rush')
        self.button('mode_start',wait=1.3)
        self.page('rush','game')
        self.check('No boosters in Rush',not any(c.get('caption')==self.tr('trial') for c in self.layout()['controls']))
        self.button('pause')
        self.page('covered','mode_pause')
        saved=self.read()['modes']['rush']
        left=saved['remaining_ms']
        self.check('Rush paused',saved['status']=='PAUSED' and 0<left<90000)
        time.sleep(2)
        self.check('Paused time frozen',self.read()['modes']['rush']==saved)
        self.button('restart',wait=1)
        self.button('pause')
        left2=self.read()['modes']['rush']['remaining_ms']
        self.check('Restart never resets Rush',0<left2<=left)
        started=time.monotonic()
        self.button('resume')
        self.page('running','game')
        time.sleep(max(0,left2/1000-6))
        self.check('Still running before actual deadline',self.layout()['screen']=='game')
        while self.layout()['screen']=='game' and time.monotonic()-started<left2/1000+8: time.sleep(.4)
        elapsed=time.monotonic()-started
        self.page('rush-finish','mode_result')
        end=self.read()['modes']['rush']
        self.check('90s realtime completed',end['status']=='FINISHED' and end['remaining_ms']==0 and -1<elapsed-left2/1000<6)
        (self.shots/'rush-duration.json').write_text(json.dumps(dict(duration_ms=90000,before_restart=left,after_restart=left2,seconds_until_result=elapsed)))
        self.report()

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--large',action='store_true')
    parser.add_argument('--tablet',action='store_true')
    parser.add_argument('--tall',action='store_true')
    parser.add_argument('--language',choices=['tr','en'],default='tr')
    parser.add_argument('--flows',default='shipment,practice,rescue')
    opts=parser.parse_args()
    c=Workshop(opts.language,opts.large,opts.tablet,opts.tall)
    assert c.shell('getprop','sys.boot_completed').strip()=='1'
    for name in ('progress.json','progress.json.bak','ui-layout.json'):
        assert (ROOT/'build/b4/android/before'/name).is_file()
    assert c.serial=='emulator-5570'
    # Do not touch a device if another profile has arrived since the backup.
    p=c.read()
    saved=json.loads(json.loads((ROOT/'build/b4/android/before/progress.json').read_text('utf8'))['payload'])
    checkpoint=ROOT/'build/b4/android/last-qa.sha256'
    assert p==saved or (checkpoint.is_file() and checkpoint.read_text()==hashlib.sha256(
        json.dumps(p,sort_keys=True).encode()).hexdigest())
    if opts.flows=='upgrade':
        c.upgrade()
    else:
        c.configure()
        assert 'versionCode=11 ' in c.shell('dumpsys','package',PKG)
        apk_path=c.shell('pm','path',PKG).strip().removeprefix('package:')
        assert c.shell('sha256sum',apk_path).split()[0]==c.sha
        for flow in opts.flows.split(','):
            assert flow in ('shipment','practice','rescue','rush','last','direct')
            getattr(c,flow)()
        c.stop()
    c.report()
    checkpoint.write_text(hashlib.sha256(json.dumps(c.read(),sort_keys=True).encode()).hexdigest())
    print(c.shots)
