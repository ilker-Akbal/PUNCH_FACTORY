"""App Store Connect reads only. Never submit, attach or edit resources here."""
import base64
import json
import os
import sys
import re

from connect import Connect, PREVIOUS
from internal_beta import prior_group
from verify import CONFIG, ROOT, EVIDENCE


def validate_reservation(client, save, expected=None):
    candidate = client.inspect_target(save)
    if client.pending_transfers:
        raise RuntimeError('Apple transfer or processing still unresolved')
    if type(candidate) is not int or not PREVIOUS < candidate < 10**18:
        raise RuntimeError('Apple inventory did not return a safe build number')
    if expected is not None and candidate != expected:
        raise RuntimeError('Apple build number changed. Stop without uploading.')
    return candidate


def expected_number(raw):
    if not re.fullmatch(r'[1-9][0-9]{0,17}', raw or '') or int(raw) <= PREVIOUS:
        raise RuntimeError('Enter the exact build number reviewed on this source revision')
    return int(raw)


def inspect(client, save, expected=None):
    save(eligible=False)
    candidate = validate_reservation(client, save, expected)
    save(store_version=client.config['version'], store_state=client.store_version())
    previous = client.prior_release()
    route, _, _ = prior_group(client, previous, save)
    catalog = json.loads((ROOT/'data/store_catalog.json').read_text())['consumables']
    expected = {item['id'] for item in catalog}
    products = [r['attributes'] for r in client.list(client.app+'/inAppPurchasesV2', {})]
    actual = {p['productId'] for p in products if p['inAppPurchaseType']=='CONSUMABLE'}
    save(consumables_verified=len(expected & actual), eligible=False)
    if len(expected)!=6 or expected != actual or sum(p['inAppPurchaseType']=='CONSUMABLE' for p in products)!=6:
        raise RuntimeError('Unexpected Apple consumable catalog')
    client.target=candidate
    save(target=candidate)
    save(eligible=True, existing_record_verified=True)
    return previous, route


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
    except Exception as exc:
        reason = str(exc) if type(exc) is RuntimeError else type(exc).__name__
        record(eligible=False, error=reason)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
