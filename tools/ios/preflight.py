"""App Store Connect reads only. Never submit, attach or edit resources here."""
import base64
import json
import os
import sys
import re

from connect import Connect, PREVIOUS, TARGET
from internal_beta import prior_group
from verify import CONFIG, ROOT, EVIDENCE


def validate_reservation(client, save, expected=None):
    candidate = client.inspect_target(save)
    if client.pending_transfers:
        raise RuntimeError('Apple transfer or processing still unresolved')
    if type(candidate) is not int or candidate != TARGET or candidate <= PREVIOUS:
        raise RuntimeError('Apple inventory did not return a safe build number')
    if expected is not None and candidate != expected:
        raise RuntimeError('Apple build number changed. Stop without uploading.')
    return candidate


def expected_number(raw):
    if not re.fullmatch(r'[1-9][0-9]{0,17}', raw or '') or int(raw) != TARGET or int(raw) <= PREVIOUS:
        raise RuntimeError('Enter the exact build number reviewed on this source revision')
    return int(raw)


def inspect(client, save, expected=None):
    save(eligible=False)
    candidate = validate_reservation(client, save, expected)
    save(store_version=client.config['version'], store_state=client.store_version())
    previous = client.prior_release()
    route, _, _ = prior_group(client, previous, save)
    book = json.loads((ROOT/'data/store_catalog.json').read_text())
    catalog = book['consumables']
    expected = {item['id'] for item in catalog}
    products = [r['attributes'] for r in client.list(client.app+'/inAppPurchasesV2', {})]
    actual = {p['productId'] for p in products if p['inAppPurchaseType']=='CONSUMABLE'}
    save(consumables_verified=len(expected & actual), eligible=False)
    if len(expected)!=6 or expected != actual or sum(p['inAppPurchaseType']=='CONSUMABLE' for p in products)!=6:
        raise RuntimeError('Unexpected Apple consumable catalog')
    sku = 'com.ilkerakbal.punchfactory.remove_ads'
    states = {'READY_TO_SUBMIT','APPROVED','PENDING_BINARY_APPROVAL','WAITING_FOR_REVIEW','IN_REVIEW'}
    rights = [p for p in products if p['productId']==sku]
    if (book.get('remove_ads') != {'id':sku,'type':'non_consumable'} or len(rights)!=1
            or rights[0]['inAppPurchaseType']!='NON_CONSUMABLE'
            or any(row.get('state') not in states for row in products if row['productId'] in expected | {sku})):
        raise RuntimeError('Incomplete sale catalog or invalid Remove Ads product')
    save(remove_ads_verified=True, remove_ads_state=rights[0]['state'])
    client.target=candidate
    save(target=candidate)
    save(eligible=True, existing_record_verified=True)
    return previous, route


def screenshot_inventory(client):
    """Review only the product-page draft. No Custom Product Pages or asset writes."""
    def identifier(row):
        if not re.fullmatch('[A-Za-z0-9_-]{1,128}', row['id']):
            raise ValueError('Unexpected Apple resource ID')
        return row['id']

    if client.app != 'apps/6846812876' or client.config['version'] != '1.0.0':
        raise ValueError('Wrong app for artwork')
    versions = list(client.list(client.app + '/appStoreVersions',
                                {'filter[versionString]':'1.0.0','filter[platform]':'IOS'}))
    if len(versions) != 1:
        raise ValueError('Ambiguous iOS version')
    row = versions[0]
    attrs = row['attributes']
    if (attrs['platform'],attrs['versionString'],attrs['appStoreState']) != ('IOS','1.0.0','PREPARE_FOR_SUBMISSION'):
        return {'status':'not_draft'}
    output = {}
    for language in client.list('appStoreVersions/'+identifier(row)+'/appStoreVersionLocalizations', {}):
        locale = language['attributes']['locale']
        if locale not in ('tr','en-US','en-GB','en-CA','en-AU'):
            continue
        if locale in output:
            raise ValueError('Ambiguous product page')
        slots = {}
        for group in client.list('appStoreVersionLocalizations/'+identifier(language)+'/appScreenshotSets', {}):
            kind = group['attributes']['screenshotDisplayType']
            if not re.fullmatch('APP_[A-Z0-9_]+',kind) or kind in slots:
                raise ValueError('Unexpected display type')
            slots[kind] = sum(1 for _ in client.list('appScreenshotSets/'+identifier(group)+'/appScreenshots', {}))
        output[locale] = slots
    return {'status':'read_only','localizations':output}


def main():
    if (os.getenv('GITHUB_REPOSITORY') != 'ilker-Akbal/PUNCH_FACTORY'
            or os.getenv('GITHUB_REF') != 'refs/heads/main'
            or os.getenv('GITHUB_EVENT_NAME') not in ('push', 'workflow_dispatch')):
        raise RuntimeError('Only protected main can run this read-only check')
    state = dict(source=os.environ['GITHUB_SHA'], app_id=CONFIG['app_id'], version=CONFIG['version'],
                 target=None, eligible=False)
    EVIDENCE.mkdir(parents=True, exist_ok=True)

    def record(**data):
        state.update(data)
        (EVIDENCE/'apple-preflight.json').write_text(json.dumps(state, indent=2))
        print(json.dumps(data), flush=True)

    try:
        key = base64.b64decode(''.join(os.environ.pop('ASC_PRIVATE_KEY_BASE64').split()), validate=True)
        client = Connect(CONFIG, os.environ.pop('ASC_KEY_ID'), os.environ.pop('ASC_ISSUER_ID'), key)
        expected = None
        if os.getenv('GITHUB_EVENT_NAME') == 'workflow_dispatch':
            expected = expected_number(os.getenv('PF_EXPECTED_BUILD'))
        inspect(client, record, expected)
        if os.getenv('GITHUB_EVENT_NAME') == 'push':
            try:
                record(screenshots=screenshot_inventory(client))
            except RuntimeError as error:
                if str(error) not in ('App Store Connect returned HTTP 403', 'App Store Connect returned HTTP 404'):
                    raise
                record(screenshots={'status':'unavailable','http':int(str(error)[-3:])})
    except Exception as exc:
        reason = str(exc) if type(exc) is RuntimeError else type(exc).__name__
        record(eligible=False, error=reason)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
