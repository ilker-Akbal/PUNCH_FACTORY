"""Index actual evidence types without equating a provider fixture with a store purchase."""
from pathlib import Path
import json,hashlib,argparse
parser=argparse.ArgumentParser();parser.add_argument('--perf-tag',default='rc2-final-scroll');args=parser.parse_args()
ROOT=Path(__file__).resolve().parents[1]
def read(path):return json.loads(path.read_text(encoding='utf-8-sig'))
freeze=read(ROOT/'build/android/PunchFactory-debug.source.json');digest=freeze['artifact_sha256'];tag=digest[:8]
headless=read(ROOT/'build/test-results/headless-rc.json');assert all(x['pass'] for x in headless)
native=[]
for p in (ROOT/'build/test-results').glob('android-rc-*.json'):
 d=read(p)
 if d.get('apk_sha256')!=digest:continue
 assert all(x['pass'] for x in d['checks']),p
 native.append({'path':str(p.relative_to(ROOT)),'checks':len(d['checks']),'evidence_kinds':list(d['evidence'])})
ad=read(ROOT/f'build/test-results/android-rc-rc2-ad-1080x1920-360dpi-en-A-{tag}.json');assert ad['evidence']['real_sdk_ad']['earned']
rush=read(ROOT/f'build/test-results/android-rc-rc2-rush-1080x1920-360dpi-en-A-{tag}.json');assert rush['evidence']['real90']['run']['remaining_ms']==0
assert ad['sound_setting'] and rush['sound_setting']
aab=read(ROOT/'build/test-results/aab-api36-16kb.json');assert aab['installed_and_opened'] and aab['clean_install']
assert aab['aab_sha256']==hashlib.sha256((ROOT/aab['source_aab']).read_bytes()).hexdigest()
perf=read(ROOT/'build/performance/comparison-1.0.0-rc2.json')
assert len(perf['rc'])==24
store=read(ROOT/'store/artifact-manifest.json');assert all(x['apk_sha256']==digest for x in store['screenshots'])
assert read(ROOT/'build/test-results/store-assets.json')['status']=='PASS'
result={'version':'1.0.0-rc2','date':'2026-12-12','apk_sha256':digest,'headless':{'passed_groups_including_import':len(headless),'path':'build/test-results/headless-rc.json','commerce':'build/test-results/commerce.json','provider_fault_lifecycle_ui':'build/test-results/commerce-ui.json'},'actual_native_reports':native,'actual_sdk_ad':{'earned':True,'base_wallet':ad['evidence']['real_sdk_ad']['before_wallet'],'after_wallet':ad['evidence']['real_sdk_ad']['after']['economy']['wallet'],'provider':'Google official test rewarded ad, actual native earned callback'},'actual_store_sandbox':'BLOCKED: no registered product, licensing key or test-account access; automatic provider coverage is not sandbox proof','actual_90s_rush':rush['evidence']['real90']['elapsed_seconds'],'aab':'build/test-results/aab-api36-16kb.json','android16kb_scope':'Official x86_64 ps16k image reports16384 userspace pages; /proc/self/smaps reports4KB kernel pages; compatibility fallback forced off. Static ELF/ZIP checks pass. Not physical ARM64 or native16KB-kernel proof.','performance':{'path':'build/performance/comparison-1.0.0-rc2.json','target_complete':perf['target_complete'],'raw':'build/performance/'+args.perf_tag+'/'},'visuals':{'manifest':'store/artifact-manifest.json','unmodified_captures':len(store['screenshots']),'review':'build/test-results/rc-visual-review.json'},'initial_api36_limits':'First1536MB AVD boot killed the foreground app under memory pressure and displayed the OS immersive tutorial; failed attempt retained. Later settled-system clean AAB launch passed; low-memory physical-device assurance remains open.','back_fix':'Actual API36 logs showed two callbacks3ms apart; navigation duplicate guard keeps pause. build/test-results/api36-back-guard.json','ios':'Source/build automation only; macOS/Xcode26/iOS26 SDK compile, signing, sandbox and screenshots BLOCKED','not_performed':['Windows GUI/manual mouse test','physical Android/iOS device test','human listening quality','human enjoyment/difficulty/playtesting','store submission/publication','production signing or live ad traffic'],'publication_inputs':'store/disclosure-draft.json','single_user_report':'docs/GELISTIRME_RAPORU.md'}
result['audio_loop_fix']={'headless':'build/logs/phase7-audio.log','native':'Final candidate native rewarded ad and real90s Rush completed with sound enabled; final performance also includes sound-on cases','fix':'Copy original PCM, append first frame as endpoint guard, retain original loop period; original imported asset is unchanged','failed_before_fix':'build/performance/rc1-final/status.json','listening':False}
result['environment_resumption']='build/test-results/rc-resume-environment.json'
result['api36_shader_cache_attempt']='build/test-results/api36-audio-cache-attempt/status.json; failed engine-cache attempt retained; clean debug UI and separate clean AAB installation passed afterwards'
result['native_consent_scope']='Actual UMP callback reported can_request_ads=true and privacy_required=false in this AVD. A required consent/privacy form was not exercised; this is not production consent-form certification.'
result['human_feedback']='Initial user evaluation received: core game, appearance and general experience liked. RC2 revises loss, helper economy and factory explanation. Not broad player difficulty/enjoyment, market or all-platform manual validation.'
result['not_performed']=[s for s in result['not_performed'] if s!='human enjoyment/difficulty/playtesting']+['broad player/market difficulty or enjoyment validation']
result['revision_tests']={'ledger':'build/test-results/assists.json','actual_ui':'build/test-results/assist-ui.json','real_rc1_upgrade':f'build/test-results/android-rc-rc2-upgrade-1080x1920-360dpi-en-A-{tag}.json','baseline':'build/test-results/rc2-baseline.json'}
result['date']='2026-12-13'
result['performance']['current_environment_rc1_control']='build/performance/rc2-current-env-rc1-control/control.json'
result['initial_api36_limits']={'failed_rc2_attempt':'build/test-results/rc2-api36-initial/status.json','reason':'Android LOW_MEMORY kill on1536MB task AVD; failed report, screenshots and system log retained.','successful_followup_ram_mb':3072,'same_apk_and_host_gpu':True,'scope':'Compatibility validation on3GB AVD does not close low-memory physical-device testing.'}
result['historical_rc1_shader_cache_attempt']=result.pop('api36_shader_cache_attempt')
result['historical_rc1_environment_resumption']=result.pop('environment_resumption')
(ROOT/'build/test-results/rc-evidence-index.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print('Final evidence indexed: headless, native SDK, sandbox blocked, AAB, bounded performance and unperformed human/platform checks remain distinct.')
