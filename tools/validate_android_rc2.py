"""RC2 migration fixtures and version-aware UI controls. Build 4 journeys use validate_workshop_android.py."""
import argparse,copy,hashlib,json,time
from validate_android_rc import RCCheck
from validate_android import ROOT,PKG,LEVELS
class RC2Check(RCCheck):
 def __init__(self,*args,**kwargs):
  super().__init__(*args,**kwargs)
  self.strings.update(json.loads((ROOT/'data/rc2_translations.json').read_text(encoding='utf-8')))
  self.current='versionCode=11 ' in self.shell('dumpsys','package',PKG)
  if self.current:
   self.strings.update(json.loads((ROOT/'data/workshop_translations.json').read_text(encoding='utf-8')))
 def seed_named(self,name):self.seed(ROOT/'build/test-fixtures/rc2'/f'{name}.json')
 def button(self,key,literal=False,wait=.3):
  if self.current and key=='restart_free' and not literal and self.layout()['screen']=='game':
   super().button('pause');key='restart'
  if key=='restart_free' and not literal and self.layout()['screen']=='game':key='restart_free_short'
  return super().button(key,literal,wait)
 def live_button(self,key,wait=.9):
  # Commit-time layout may still carry the650ms disabled flag; hit live geometry
  # after waiting for that deadline, then assert the saved transaction outcome.
  time.sleep(.7)
  item=next(c for c in self.layout()['controls'] if c.get('caption')==self.tr(key))
  self.tap_px(*self.center(item['rect']),wait=wait)
 def run_revision(self):
  self.configure();self.seed_named('ready-loss');self.button('continue',wait=.8)
  before=self.read();self.audit('helpers-game',True)
  self.move(LEVELS[5],LEVELS[5]['trap_path'][-1],{},wait=1.1)
  self.check('Native accepted trap opens one saved loss',self.layout()['screen']=='loss' and self.read()['assists']['attempts']['campaign']['failed'])
  self.audit('loss');lost=self.read()
  self.stop();self.launch();self.button('continue',wait=.8)
  self.check('Native force-stop restores same loss and wallet',self.layout()['screen']=='loss' and self.read()['active']==lost['active'] and self.read()['assists']==lost['assists'])
  self.button('loss_undo',wait=.8);after=self.read()
  self.check('Native loss undo costs1 and returns exact previous cut',self.layout()['screen']=='game' and after['active']==before['active'] and after['assists']['wallet']==before['assists']['wallet']-1)
  self.button('restart_free',wait=.8)
  self.check('Native restart is free and clears failed history',not self.read()['active']['history'] and self.read()['assists']['wallet']==after['assists']['wallet'])
  self.seed_named('balance2');self.button('continue',wait=.8);before=self.read()
  self.button('hint_cost',wait=2)
  self.check('Native real solver hint spends2 at boundary',self.read()['assists']['wallet']==0 and bool(self.read()['assists']['attempts']['campaign']['paid_hints']))
  self.audit('paid-hint-zero',True);paid=self.read()
  self.stop();self.launch();self.button('continue',wait=.8)
  self.capture('automatically-restored-paid-hint')
  self.button('hint_cost',wait=.6)
  self.check('Native paid hint reopens free after process restart',self.read()==paid)
  self.capture('restored-paid-hint')
  self.seed_named('zero-loss');self.button('continue',wait=.8);before=self.read()
  self.audit('zero-loss')
  self.check('Zero balance explains disabled undo',any(c.get('caption')==self.tr('loss_undo') and not c['enabled'] for c in self.layout()['controls']))
  self.button('restart_free',wait=.8)
  self.check('Zero balance still allows free restart',self.layout()['screen']=='game' and self.read()['assists']['wallet']==0 and not self.read()['active']['history'])
  self.seed_named('new');self.button('new_game',wait=.8);self.solve(1)
  self.audit('first-result');before=self.read()
  if self.current:
   self.button('home');self.button('factory');self.audit('factory')
   self.check('No introductory gate or fee', self.layout()['screen']=='factory' and self.read()==before)
   self.button('cust');self.button(self.tr('f_buy')%100,literal=True,wait=.5)
   self.check('Requires confirmation',self.read()==before)
   self.button('confirm_b4')
   paid=self.read()
   self.check('Single target',paid['economy']['wallet']==0 and paid['economy']['owned']['press']==1 and paid['assists']['wallet']==8)
   self.button('back');self.audit('factory-reopened');self.button('back');self.button('levels');self.audit('reward-selector')
  else:
   self.button('go_factory');self.audit('factory-guide')
   self.check('Native guide preserves all earnings and ownership',self.read()==before)
   self.button('factory_guide_view');self.audit('factory-purpose')
   self.button(self.tr('f_buy')%100,literal=True,wait=.5)
   self.check('Native explicit first upgrade spends100Coins only',self.read()['economy']['wallet']==0 and self.read()['economy']['owned']['press']==1 and self.read()['assists']['wallet']==8)
   self.reveal_button('factory_guide');self.capture('factory-next-goal');self.button('factory_guide');self.audit('factory-guide-reopened')
   self.button('factory_guide_skip');self.button('back');self.button('levels');self.audit('reward-selector')
  self.seed_named('milestone');self.button('continue',wait=.8);before=self.read();self.solve(5);self.audit('milestone-result')
  self.check('Native first stable milestone gives100Coins and2Diamonds',self.read()['economy']['wallet']==before['economy']['wallet']+100 and self.read()['assists']['wallet']==before['assists']['wallet']+2)
  self.seed_named('daily-complete');self.button('modes');self.button('mode_daily');self.button('daily_result')
  self.reveal_button('ad_load');self.audit('daily-result-ad-accessible')
  self.report();self.stop()
 def upgrade_rc1(self):
  self.configure();old=ROOT/'build/archive/1.0.0-rc1/PunchFactory-debug.apk'
  self.stop();self.adb('install','-r','-d',old)
  self.seed(ROOT/'tests/fixtures/v1.0.0-rc1/profiles/premium.json');before=self.read()
  self.check('Archived actual RC1 runs with schema5 and paid fixture',before['schema_version']==5 and bool(before['commerce']['receipts']))
  self.stop();self.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk');self.launch();after=self.read()
  for key in ['completed','unlocked','active','active_signature','settings','economy','commerce','modes']:
   self.check('Actual install-r RC1 to RC2 preserves '+key,after[key]==before[key])
  self.check('RC1 to RC2 grants exact88 once with migration notice',after['schema_version']==6 and after['assists']['wallet']==88 and after['assists']['migration_amount']==88 and self.layout()['screen']=='helper_notice')
  self.audit('upgrade-notice');self.button('understood');self.button('continue',wait=.8)
  self.live_button('undo_cost');spent=self.read()
  self.check('Migrated active history pays actual1Diamond undo',spent['assists']['wallet']==87 and len(spent['active']['history'])==len(before['active']['history'])-1)
  self.stop();self.launch();self.check('Migration notice and grant do not repeat after spend',self.layout()['screen']=='home' and self.read()['assists']['wallet']==87 and self.read()['assists']['notice_seen'])
  self.evidence['upgrade']={'before':before,'after':after,'after_spend_reopen':self.read(),'old_apk_sha256':hashlib.sha256(old.read_bytes()).hexdigest(),'method':'Actual archived RC1 launched with isolated preserved RC1 premium fixture; install -r RC2, no data clear or uninstall','real_player_save_accessed':False,'premium':'Preserved automatic-provider fixture, not a real store transaction'}
  self.capture('upgrade-after-spend');self.report();self.stop()
if __name__=='__main__':
 p=argparse.ArgumentParser();p.add_argument('--mode',choices=['ui','upgrade','rush','ad','store'],default='ui');p.add_argument('--width',type=int,default=1080);p.add_argument('--height',type=int,default=1920);p.add_argument('--dpi',type=int,default=360);p.add_argument('--language',default='en');p.add_argument('--profile',default='A');a=p.parse_args()
 c=RC2Check(a.width,a.height,a.dpi,a.language,a.profile,sound=True);c.report_suffix='rc2-'+a.mode
 {'ui':c.run_revision,'upgrade':c.upgrade_rc1,'rush':c.real_rush,'ad':c.ad_attempt,'store':c.store_capture}[a.mode]()
