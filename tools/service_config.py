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

if __name__=='__main__':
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
