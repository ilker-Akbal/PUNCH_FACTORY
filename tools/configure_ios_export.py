"""Stage only game resources. Never edit the developer's project or export credentials."""
import argparse
import json
import os
from urllib.request import HTTPRedirectHandler, Request, build_opener
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONFIG = json.loads((ROOT / 'native/ios/application.json').read_text(encoding='utf-8'))


SANDBOX_API = 'https://punch-factory-sandbox.ilkerakbal2.workers.dev/v1/'


def verified_sandbox_api(endpoint, require_store=True):
    return verified_service(endpoint, 'Sandbox', require_store)


def verified_service(endpoint, scope, require_store=True):
    origins = {'Sandbox': SANDBOX_API,
               'Production': 'https://punch-factory-production.ilkerakbal2.workers.dev/v1/'}
    if scope not in origins or endpoint != origins[scope]:
        raise ValueError('Unexpected service origin')
    class Direct(HTTPRedirectHandler):
        def redirect_request(self, *args):
            return None
    req = Request(endpoint+'health', headers={'User-Agent': 'PunchFactory-CI/5.2', 'Accept': 'application/json'})
    with build_opener(Direct()).open(req, timeout=12) as response:
        status = json.loads(response.read(4096))
        if (response.status != 200 or status.get('service') != 'punch-factory'
                or status.get('scope') != scope or status.get('version') != 1
                or any(status.get(k) is not True for k in ('db','identity','appleRevocation'))
                or (scope == 'Sandbox' and status.get('sandboxDeletion') is not True)
                or (require_store and status.get('store') is not True)):
            raise ValueError('Incomplete sandbox service')
    return status


def stage(destination, number, smoke, sandbox_iap=False, api='', require_store=False, distribution=False):
    if distribution and (smoke or sandbox_iap or api or require_store):
        raise ValueError('App Store and internal delivery paths must stay separate')
    if require_store and (not api or not (smoke or sandbox_iap)):
        raise ValueError('Signed delivery requires verified sandbox services')
    if smoke and sandbox_iap:
        raise ValueError('The simulator must remain catalog-only')
    if not 0 < number < 10**18:
        raise ValueError('iOS build number must be a positive integer')
    destination.mkdir(parents=True, exist_ok=False)
    for directory in ['data', 'assets', 'scripts', 'scenes']:
        shutil.copytree(ROOT / directory, destination / directory)
    settings = (ROOT / 'project.godot').read_text(encoding='utf-8')
    assert 'renderer/rendering_method.mobile="gl_compatibility"' in settings
    assert 'config/name="PUNCH FACTORY"' in settings
    if smoke:
        settings += '\n[autoload]\nIOSCheck="*res://ios_check.gd"\n'
        shutil.copy2(ROOT / 'tools/ios/ios_check.gd', destination / 'ios_check.gd')
    (destination / 'project.godot').write_text(settings, encoding='utf-8')

    config_path = destination / 'data/mobile_services.json'
    mobile = json.loads(config_path.read_text(encoding='utf-8'))
    if (mobile['environment'] != 'official_test_ads' or mobile.get('live_traffic') is not False
            or mobile.get('tracking') is not False or mobile.get('accounts') is not False
            or mobile.get('apple_oauth') is not False or mobile.get('api') != ''):
        raise ValueError('Only the evaluated offline/test configuration can be staged')
    units = mobile['ad_slots']['ios']
    if (units['app_id']!=CONFIG['test_gad_app_id'] or
            not all(v.startswith('ca-app-pub-3940256099942544/') for k,v in units.items() if k!='app_id')):
        raise ValueError('Unexpected iOS test placements')
    assert mobile['ios_rewarded_unit'] == 'ca-app-pub-3940256099942544/1712485313'
    assert CONFIG['test_gad_app_id'] == 'ca-app-pub-3940256099942544~1458002511'
    mobile['ios_bundle'] = CONFIG['bundle_id']
    mobile['ios_store'] = 'sandbox' if sandbox_iap else 'catalog'
    features = 'internal_ads,ios_sandbox_iap' if sandbox_iap else 'internal_ads'
    if distribution:
        from service_config import distribution_settings
        mobile = distribution_settings(mobile, CONFIG['bundle_id'])
        for endpoint, scope in [(mobile['api'], 'Production'), (mobile['review_api'], 'Sandbox')]:
            state = verified_service(endpoint, scope)
            if state.get('commerce') != 7 or state.get('liveAds') is not False:
                raise ValueError('Release service contract not ready')
        # Keep the sandbox validator digest but no sample placements in a distribution PCK.
        trial = destination/'scripts/core/trial_ads.gd'
        if trial.exists():
            src = trial.read_text('utf-8')
            trial.write_text(src[:src.index('const IOS=')] + 'const IOS={}\n\nstatic func test_only(_slots):return false\n\n' +
                             src[src.index('static func verified_units'):], encoding='utf-8')
        features = 'ios_production_iap,store_distribution'
    if api and (smoke or sandbox_iap):
        health = verified_sandbox_api(api, require_store=require_store)
        mobile.update(api=api, accounts=True, apple_oauth=True, account_store_ready=health.get('store') is True)
        if sandbox_iap:
            features += ',verified_sandbox_cloud'
    config_path.write_text(json.dumps(mobile, indent=2, sort_keys=distribution) + '\n', encoding='utf-8', newline='\n')
    shutil.copy2(ROOT / 'store/assets/apple-icon-1024.png', destination / 'assets/apple-icon.png')
    shutil.copy2(ROOT / 'native/ios/LICENSE', destination / 'assets/STOREKIT_LICENSE.txt')
    (destination / 'export_presets.cfg').write_text(f'''[preset.0]
name="iOS"
platform="iOS"
runnable=false
custom_features="{features}"
export_filter="all_resources"
include_filter="data/*.json,assets/*.txt"
exclude_filter=""
script_export_mode=2

[preset.0.options]
application/export_project_only=true
application/app_store_team_id="{CONFIG['team_id']}"
application/bundle_identifier="{CONFIG['bundle_id']}"
application/short_version="{CONFIG['version']}"
application/version="{number}"
application/targeted_device_family=2
application/min_ios_version="{CONFIG['minimum_ios']}"
icons/icon_1024x1024="res://assets/apple-icon.png"
icons/app_store_1024x1024="res://assets/apple-icon.png"
privacy/file_timestamp_access_reasons=2
privacy/system_boot_time_access_reasons=1
privacy/disk_space_access_reasons=1
privacy/user_defaults_access_reasons=4
''', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('destination', type=Path)
    parser.add_argument('--build', required=True, type=int)
    parser.add_argument('--smoke', action='store_true')
    parser.add_argument('--sandbox-iap', action='store_true')
    parser.add_argument('--store-distribution', action='store_true')
    args = parser.parse_args()
    stage(args.destination, args.build, args.smoke, args.sandbox_iap, '' if args.store_distribution else os.getenv('PF_SANDBOX_API',''),
          require_store=not args.store_distribution and os.getenv('PF_SIGNED_DELIVERY') == 'true', distribution=args.store_distribution)
