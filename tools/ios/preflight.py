"""App Store Connect reads only. Never submit, attach or edit resources here."""
import base64
import json
import os
import sys

from connect import Connect, TARGET
from internal_beta import prior_group
from verify import CONFIG, ROOT, EVIDENCE


def inspect(client, save):
    candidate = client.inspect_target(save)
    previous = client.prior_release()
    route, _, _ = prior_group(client, previous, save)
    catalog = json.loads((ROOT/'data/store_catalog.json').read_text())['consumables']
    expected = {item['id'] for item in catalog}
    products = [r['attributes'] for r in client.list(client.app+'/inAppPurchasesV2', {})]
    actual = {p['productId'] for p in products if p['inAppPurchaseType']=='CONSUMABLE'}
    save(consumables_verified=len(expected & actual), eligible=False)
    if len(expected)!=6 or not expected.issubset(actual):
        raise RuntimeError('Unexpected Apple consumable catalog')
    if candidate != TARGET:
        raise RuntimeError('Build 4 is not the next unused number. Do not upload.')
    save(eligible=True, existing_record_verified=True)
    return previous, route


def main():
    if (os.getenv('GITHUB_REPOSITORY') != 'ilker-Akbal/PUNCH_FACTORY'
            or os.getenv('GITHUB_REF') != 'refs/heads/main'
            or os.getenv('GITHUB_EVENT_NAME') != 'push'):
        raise RuntimeError('Only a main push can run this read-only check')
    state = dict(source=os.environ['GITHUB_SHA'], app_id=CONFIG['app_id'], version=CONFIG['version'],
                 target=TARGET, eligible=False)
    EVIDENCE.mkdir(parents=True, exist_ok=True)

    def record(**data):
        state.update(data)
        (EVIDENCE/'apple-preflight.json').write_text(json.dumps(state, indent=2))
        print(json.dumps(data), flush=True)

    try:
        key = base64.b64decode(''.join(os.environ.pop('ASC_PRIVATE_KEY_BASE64').split()), validate=True)
        client = Connect(CONFIG, os.environ.pop('ASC_KEY_ID'), os.environ.pop('ASC_ISSUER_ID'), key)
        inspect(client, record)
    except Exception as exc:
        reason = str(exc) if type(exc) is RuntimeError else type(exc).__name__
        record(eligible=False, error=reason)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
