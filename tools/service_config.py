"""Validate both build maps offline. No network or publishing switches here."""
import hashlib, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUNDLE = "com.ilkerakbal.punchfactory"
CANONICAL = "563f81821c0d8ed2a0863129235b1c15898b4bc54a5691cf41548d01d08ab1f1"
def check(condition):
    if not condition:
        raise ValueError("Service layout mismatch, refuse rollout")

def release_layout(document, package):
    # The approved inventory digest pins platform, format and reward, not just publisher.
    check(package == BUNDLE)
    check(hashlib.sha256(json.dumps(document, sort_keys=True, separators=(',', ':')).encode()).hexdigest() == CANONICAL)
    check(document['default_mode']=='off' and document['live_traffic'] is False and document['content_rating']=='G')
    rewards=json.loads((ROOT/'server/policy.json').read_text('utf8'))['rewards']
    output={}
    for platform,label in [('ios','PF_iOS_'),('android','PF_Android_')]:
        meta=document['platforms'][platform]
        def unit(suffix):
            return meta['units'][label+suffix]['unit_id']
        slots={key:unit('Rewarded_'+row['unit']) for key,row in rewards.items()}
        output[platform]=dict(slots,app_id=meta['app_id'],banner=unit('Banner_Bottom'),
                              interstitial=unit('Interstitial_Campaign'),rewarded=slots['daily_bonus'])
        check(len(set(slots.values()))==5)
    check(len({v for p in output.values() for k,v in p.items() if k not in ('app_id','rewarded')})==14)
    return output

def internal(config):
    check(config["android_package"]==config["ios_bundle"]==BUNDLE)
    layout=config['ad_slots']
    check(layout['environment']==config['environment']=='official_test_ads')
    check(all(config[k] is False for k in ['live_traffic','accounts','apple_oauth','tracking']))
    check(not config['markets'] and not config['api'] and layout["live_traffic"] is False)
    check(config["ios_rewarded_unit"]==layout["ios"]["rewarded"])
    check(config["android_admob_app_id"]==layout["android"]["app_id"])
    check(config["rewarded_unit"]==layout["android"]["rewarded"])
    for p in ['ios','android']:
        check(set(layout[p])=={'banner','rewarded','app_id','interstitial'})
        check(all(u.startswith('ca-app-pub-3940256099942544') for u in layout[p].values()))
    check(layout["ios"]["app_id"]==json.loads((ROOT/"native/ios/application.json").read_text())['test_gad_app_id'])
    return layout

PRODUCTION_API = "https://punch-factory-production.ilkerakbal2.workers.dev/v1/"
REVIEW_API = "https://punch-factory-sandbox.ilkerakbal2.workers.dev/v1/"
DISTRIBUTION_DIGEST = "bbfd03e7da33e112cd987522e38982448cbdaa039da542898c57781db649e4b1"

def distribution_settings(source, package, layout=None):
    """Prepare store IDs offline. No client setting gives permission for ad traffic."""
    internal(source)
    check(package == BUNDLE)
    if layout is None:
        layout=json.loads((ROOT/'server/worker/placements.json').read_text('utf8'))
    check(hashlib.sha256(json.dumps(layout,sort_keys=True,separators=(',',':')).encode()).hexdigest()==DISTRIBUTION_DIGEST)
    return dict(source,environment='distribution',api=PRODUCTION_API,review_api=REVIEW_API,
                accounts=True,apple_oauth=True,ios_store='production',account_store_ready=True,
                ios_rewarded_unit=layout['ios']['rewarded'],android_admob_app_id=layout['android']['app_id'],
                rewarded_unit=layout['android']['rewarded'],live_traffic=False,markets={},
                ad_slots=dict(layout,environment='distribution',live_traffic=False))

def prepare_distribution_project(base):
    """Prepare only an isolated future store export. Never sign, launch or upload."""
    import plistlib
    base=Path(base).resolve(strict=True)
    check(base.is_relative_to((ROOT/'build').resolve()) and base != (ROOT/'build').resolve())
    settings=base/'game/data/mobile_services.json'
    cfg=base/'game/export_presets.cfg'
    plist=base/'xcode/PunchFactory/PunchFactory-Info.plist'
    project=base/'xcode/PunchFactory.xcodeproj/project.pbxproj'
    options=base/'Distribution.xcconfig'
    for f in (settings,cfg,plist,project):
        check(f.is_file() and f==f.resolve())
    check(not options.exists() and not options.is_symlink())
    source=json.loads((ROOT/'data/mobile_services.json').read_text('utf8'))
    expected=distribution_settings(source,BUNDLE)
    check(json.loads(settings.read_text('utf8'))==expected)
    check('custom_features="ios_production_iap,store_distribution"' in cfg.read_text('utf8'))
    check('PF_IOS_SANDBOX' not in project.read_text('utf8'))
    meta=plistlib.loads(plist.read_bytes())
    check(meta.get('GADDelayAppMeasurementInit') is True and
          meta.get('GADApplicationIdentifier')==source['ad_slots']['ios']['app_id'] and
          meta.get('CFBundleIdentifier') in (BUNDLE,'$(PRODUCT_BUNDLE_IDENTIFIER)'))
    meta['GADApplicationIdentifier']=expected['ad_slots']['ios']['app_id']
    flag='SWIFT_ACTIVE_COMPILATION_CONDITIONS[sdk=iphoneos*] = $(inherited) PF_IOS_PRODUCTION'
    with options.open('x',encoding='utf8') as f:
        print(flag,file=f)
    plist.write_bytes(plistlib.dumps(meta))
    check(plistlib.loads(plist.read_bytes())==meta)
    return options

if __name__=='__main__':
    if sys.argv[1:2]==['--prepare-distribution'] and len(sys.argv)==3:
        prepare_distribution_project(sys.argv[2])
        print("Distribution.xcconfig ready for explicit -xcconfig use on this store project only.")
        sys.exit(0)
    from copy import deepcopy
    ref=Path(sys.argv[1]).resolve(strict=True)
    check(ROOT not in ref.parents)
    document=json.loads((ref/'admob.production.json').read_text())
    demo=json.loads((ref/'admob.test.json').read_text())
    cfg=json.loads((ROOT/'data/mobile_services.json').read_text('utf8'))
    check(internal(cfg)==demo)
    release_layout(document,BUNDLE)
    bad=deepcopy(document)
    bad['platforms']['ios']['units']=document['platforms']['android']['units']
    for bad_func in [lambda:release_layout(bad,BUNDLE),lambda:release_layout(document,BUNDLE+'.lab52'),
                     lambda:release_layout({**document,'live_traffic':True},BUNDLE),
                     lambda:internal({**cfg,'tracking':True}),lambda:internal({**cfg,'ad_slots':document})]:
        try:bad_func()
        except (ValueError,KeyError):continue
        raise AssertionError("untrusted layout accepted")
    print("PASS 14 pinned placements, 2 official test layouts, 5 rejected configurations. No requests.")
