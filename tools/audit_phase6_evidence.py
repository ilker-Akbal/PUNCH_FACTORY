"""Bind final source/package/test evidence; no stale result promoted to0.6."""
import hashlib,json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
def read(relative):return json.loads((ROOT/relative).read_text(encoding='utf-8-sig'))
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
checks=[]
def check(label,value):
 checks.append({'check':label,'pass':bool(value)})
 if not value:raise AssertionError(label)
levels=read('data/levels.json');old=read('tests/fixtures/v0.5.0/source/data/levels.json')
check('200 campaign objects with frozen first150',len(levels)==200 and levels[:150]==old)
for relative in ['data/mode_templates.json','scripts/core/order_generator.gd','scripts/core/rules.gd','scripts/core/solver.gd','scripts/services/rush_clock.gd','scripts/game_session.gd']:
 check('Unchanged rules/generator/session '+relative,(ROOT/relative).read_bytes()==(ROOT/'tests/fixtures/v0.5.0/source'/relative).read_bytes())
content=read('build/test-results/content.json');analysis=read('build/test-results/phase6-content-analysis.json')
check('200 complete production witnesses',content['solutions_verified']==200 and not content['failures'])
check('50 initial hints and10 alternate/recovery examples',len(analysis['levels'])==200 and len(analysis['representative_examples'])==10 and not analysis['failures'] and all(x['hint']['status']=='SOLVED' for x in analysis['levels'][150:]))
check('Legal-move UNSOLVABLE distinct from UNKNOWN',len(analysis['legal_but_unsolvable'])>=1 and analysis['budget_boundary']['status']=='UNKNOWN')
for name in ['phase6-progress','phase6-ui']:
 check(name+' no failures',not read('build/test-results/'+name+'.json')['failures'])
log_bytes=(ROOT/'build/logs/phase6-final-headless.log').read_bytes()
log=log_bytes.decode('utf-16' if log_bytes.startswith((b'\xff\xfe',b'\xfe\xff')) else 'utf-8-sig')
check('All22 headless gates passed',len([s for s in log.splitlines() if s.endswith(' PASS')])==22 and ' FAIL' not in log)
apk_sha=sha(ROOT/'build/android/PunchFactory-debug.apk')
tags=['1080x1920-360dpi-en-A','1080x2400-360dpi-en-A','1080x1920-360dpi-tr-B','1080x1920-360dpi-en-B','1080x2400-360dpi-tr-B','1080x2400-360dpi-en-B','720x1280-320dpi-tr-B','1536x2048-320dpi-en-B','upgrade','extra']
native=[]
for tag in tags:
 report=read('build/test-results/android-phase6-'+tag+'.json')
 check('Current APK native checks '+tag,report['apk_sha256']==apk_sha and all(c['pass'] for c in report['checks']) and not any(x['errors'] for x in report['logs'].values()))
 native.append({'tag':tag,'checks':len(report['checks']),'screenshots':len(report['screenshots'])})
extra=read('build/test-results/android-phase6-extra.json')
check('Current real90s run without injected clock',not extra['evidence']['real_rush']['clock_injected'] and extra['evidence']['real_rush']['final']['remaining_ms']==0)
comparison=read('build/performance/comparison-0.6.0.json');perf_sha=sha(ROOT/'build/android/PunchFactory-perf.apk')
check('Two resolution measurements tied to final release APK',all(x['apk_sha256']==perf_sha and len(x['rows'])==7 for x in comparison['final'].values()))
package=read('build/test-results/package-verification-0.6.0.json')
check('Final packaged bytes, signatures and isolated Windows startup',package['pass'])
review=read('build/test-results/phase6-visual-review.json')
check('Actually inspected screenshots retained',len(review['images'])>=12 and all(sha(ROOT/x['path'])==x['sha256'] for x in review['images']))
result={'version':'0.6.0','result':'PASS','checks':checks,'native_matrix':native,'apk_sha256':apk_sha,'performance_apk_sha256':perf_sha,'scope':'Technical source/package/test provenance. Performance target result remains separate; no human gameplay, physical device, Windows GUI, listening or iOS claim.'}
(ROOT/'build/test-results/phase6-evidence-audit.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print('PHASE6 EVIDENCE PASS',len(checks),'checks')
