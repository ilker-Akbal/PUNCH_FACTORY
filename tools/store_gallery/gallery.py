"""One-time preparation of empty default product-page slots, never a submission."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import sys
import time
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import Request
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'ios'))
from connect import API, Connect, urlopen

SOURCE = 'b033181f4e058c5155d9fbd040fa6ecfd3352b2e'
DIGEST = 'a45471764840a01733b9ddb70cbe5f738a19e7515be56feb991af0cd4168ff33'
SIZES = {'iPhone': ('APP_IPHONE_67', 1320, 2868),
         'iPad': ('APP_IPAD_PRO_3GEN_129', 2064, 2752)}
LOCALES = {'tr': 'tr', 'en-US': 'en'}
# All 28 files were visually reviewed from the artifact above. No storefront
# prices, test ads, account screenshots or device data are part of this list.
SCENES = ('level201', 'level300', 'result', 'city', 'night_track', 'collection', 'city_upgraded')
CONFIG = {'app_id': '6846812876', 'bundle_id': 'com.ilkerakbal.punchfactory',
          'sku': 'PUNCHFACTORY-IOS', 'primary_language': 'tr', 'version': '1.0.0'}


def require(ok):
    if not ok:
        raise ValueError('Gallery guard failed')


def ident(row):
    value = row['id']
    require(isinstance(value, str) and re.fullmatch('[a-zA-Z0-9_-]{1,128}', value))
    return value


def pixels(raw, width, height):
    require(raw[:8] == b'\x89PNG\r\n\x1a\n' and raw[12:16] == b'IHDR')
    require(struct.unpack('>II', raw[16:24]) == (width, height))
    return raw


def selected(archive):
    result = {}
    for locale, lang in LOCALES.items():
        for family, (kind, width, height) in SIZES.items():
            result[locale, kind] = {
                f'{i:02d}-{name}.png': pixels(archive.read(f'simulator/{family}/{lang}/{name}.png'), width, height)
                for i, name in enumerate(SCENES, 1)
            }
    return result


def read_artifact(path):
    require(path.stat().st_size == 59131594 and hashlib.sha256(path.read_bytes()).hexdigest() == DIGEST)
    with zipfile.ZipFile(path) as archive:
        require(len(set(archive.namelist())) == len(archive.namelist()))
        source = json.loads(archive.read('apple-preflight.json'))
        require(source['source'] == SOURCE and source['app_id'] == CONFIG['app_id'])
        require(source['version'] == CONFIG['version'] and source['eligible'] is True)
        return selected(archive)


def slots(api):
    api.verify_existing()
    versions = list(api.list('apps/6846812876/appStoreVersions',
                             {'filter[versionString]': '1.0.0', 'filter[platform]': 'IOS'}))
    require(len(versions) == 1)
    row = versions[0]
    attrs = row['attributes']
    require((attrs['platform'], attrs['versionString'], attrs['appStoreState']) ==
            ('IOS', '1.0.0', 'PREPARE_FOR_SUBMISSION'))
    local = {}
    for row in api.list('appStoreVersions/' + ident(row) + '/appStoreVersionLocalizations', {}):
        locale = row['attributes']['locale']
        if locale in LOCALES:
            require(locale not in local)
            local[locale] = ident(row)
    require(set(local) == set(LOCALES) and len(set(local.values())) == 2)
    return local


def find(api, language, kind):
    groups = [ident(r) for r in api.list('appStoreVersionLocalizations/' + language + '/appScreenshotSets', {})
              if r['attributes']['screenshotDisplayType'] == kind]
    require(len(groups) <= 1)
    return groups[0] if groups else None


def rows(api, group):
    return list(api.list('appScreenshotSets/' + group + '/appScreenshots', {}))


def change(api, resource, attrs, relation=None, item=None):
    if item:
        require(resource == 'appScreenshots' and relation is None and attrs['uploaded'] is True)
        route = resource + '/' + ident({'id': item})
        data = dict(type=resource, id=item, attributes=attrs)
    else:
        require(resource in ('appScreenshotSets', 'appScreenshots'))
        key, target, parent = relation
        data = dict(type=resource, attributes=attrs, relationships={
            key: {'data': {'type': target, 'id': ident({'id': parent})}}})
        route = resource
    request = Request(API + route, method='PATCH' if item else 'POST',
                      data=json.dumps({'data': data}).encode(),
                      headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + api.token()})
    # Mutations are never retried. An ambiguous result requires a fresh inventory.
    with urlopen(request, timeout=55) as response:
        result = json.load(response)['data']
    require(result['type'] == resource)
    if item:
        require(ident(result) == item)
    return result


def parts(operations, raw):
    offset = 0
    chunks = []
    for op in sorted(operations, key=lambda value: value['offset']):
        address = urlsplit(op['url'])
        require(address.scheme == 'https' and address.hostname and
                address.hostname.endswith('.blobstore.apple.com') and address.port in (None, 443)
                and not address.username and not address.password and not address.fragment)
        require(op['method'] == 'PUT' and op['offset'] == offset and op['length'] > 0)
        headers = {h['name']: h['value'] for h in op['requestHeaders']}
        require(all(k.lower() not in ('authorization', 'host', 'cookie', 'proxy-authorization') for k in headers))
        end = offset + op['length']
        require(end <= len(raw))
        chunks.append(Request(op['url'], data=raw[offset:end], headers=headers, method='PUT'))
        offset = end
    require(offset == len(raw))
    return chunks


def checksum(raw):
    # App Store Connect's transport field. The artifact is pinned by SHA-256.
    return hashlib.md5(raw, usedforsecurity=False).hexdigest()


def upload(api, group, name, raw):
    result = change(api, 'appScreenshots', {'fileName': name, 'fileSize': len(raw)},
                    ('appScreenshotSet', 'appScreenshotSets', group))
    item = ident(result)
    for request in parts(result['attributes']['uploadOperations'], raw):
        with urlopen(request, timeout=60) as response:
            require(200 <= response.status < 300)
    change(api, 'appScreenshots', {'uploaded': True, 'sourceFileChecksum': checksum(raw)}, item=item)
    return item


def inspect(api, group, made, images):
    observed = rows(api, group)
    require(len(observed) == len(made) and {ident(r) for r in observed} == set(made))
    ready = True
    for row in observed:
        attrs = row['attributes']
        name = made[ident(row)]
        require(attrs['fileName'] == name and attrs['fileSize'] == len(images[name]))
        state = attrs['assetDeliveryState']['state']
        require(state in ('AWAITING_UPLOAD', 'UPLOAD_COMPLETE', 'COMPLETE'))
        if state == 'COMPLETE':
            require(attrs['sourceFileChecksum'].lower() == checksum(images[name]))
        else:
            ready = False
    return ready


def populate(api, images):
    local = slots(api)
    pending = {}
    for (locale, kind), files in images.items():
        print(locale, kind, 'inspect', flush=True)
        require(local == slots(api))
        group = find(api, local[locale], kind)
        if group and rows(api, group):
            print(locale, kind, 'occupied, left untouched', flush=True)
            continue
        if not group:
            result = change(api, 'appScreenshotSets', {'screenshotDisplayType': kind},
                            ('appStoreVersionLocalization', 'appStoreVersionLocalizations', local[locale]))
            group = ident(result)
            require(find(api, local[locale], kind) == group)
        made = {}
        for name, raw in files.items():
            # Refuse to append if someone else supplied a screenshot meanwhile.
            require({ident(r) for r in rows(api, group)} == set(made))
            item = upload(api, group, name, raw)
            require(item not in made)
            made[item] = name
            print(locale, kind, name, 'committed', flush=True)
        pending[locale, kind] = (group, made)
    deadline = time.monotonic() + 420
    while pending and time.monotonic() < deadline:
        for key, (group, made) in list(pending.items()):
            if inspect(api, group, made, images[key]):
                require(local == slots(api) and find(api, local[key[0]], key[1]) == group)
                print(*key, 'COMPLETE', len(made), 'checksums verified', flush=True)
                del pending[key]
        if pending:
            time.sleep(10)
    require(not pending)


def inventory(api, images):
    """Read-only compatibility check. No Apple resource IDs, URLs or headers in logs."""
    local = slots(api)
    for locale, kind in images:
        found = [r for r in api.list('appStoreVersionLocalizations/' + local[locale] + '/appScreenshotSets', {})
                 if r['attributes']['screenshotDisplayType'] == kind]
        require(len(found) <= 1)
        if not found:
            print(locale, kind, 'absent', flush=True)
            continue
        opaque = found[0]['id']
        require(isinstance(opaque, str) and 0 < len(opaque) <= 1024)
        print(locale, kind, 'set', len(opaque), 'strict', bool(re.fullmatch('[a-zA-Z0-9_-]{1,128}', opaque)),
              'extra-characters', sorted({ord(c) for c in opaque if not c.isalnum() and c not in '_-'}))
        from urllib.parse import quote
        require(opaque not in ('.', '..'))
        items = rows(api, quote(opaque, safe=''))
        print(locale, kind, 'files', len(items))
        for item in items:
            if item['attributes'].get('assetDeliveryState', {}).get('state') != 'AWAITING_UPLOAD':
                print('occupied by an existing screenshot')
                continue
            resource = api.get(API+'appScreenshots/'+ident(item)+
                               '?fields[appScreenshots]=fileName,fileSize,sourceFileChecksum,uploadOperations,assetDeliveryState')['data']
            require(ident(resource) == ident(item))
            attrs = resource['attributes']
            print('pin', hashlib.sha256(ident(item).encode()).hexdigest())
            filename = attrs.get('fileName')
            expected = images[locale,kind].get(filename)
            state = attrs.get('assetDeliveryState', {}).get('state')
            print('matches', bool(expected and len(expected) == attrs.get('fileSize')),
                  'status', state if state in ('AWAITING_UPLOAD','UPLOAD_COMPLETE','COMPLETE','FAILED') else 'other',
                  'id-format', bool(re.fullmatch('[a-zA-Z0-9_-]{1,128}', item['id'])), len(item['id']))
            print('reserved-first', filename == '01-level201.png', 'parts', len(attrs.get('uploadOperations') or []))
            for op in attrs.get('uploadOperations') or []:
                url = urlsplit(op['url'])
                print('provider', 'blob' if url.hostname.endswith('.blobstore.apple.com') else 'apple'
                      if url.hostname.endswith('.apple.com') else 'icloud'
                      if url.hostname.endswith('.icloud.com') else 'amazon' if url.hostname.endswith('.amazonaws.com') else 'other')
                if url.hostname.endswith(('.apple.com', '.icloud.com')):
                    print('service', '.'.join(url.hostname.split('.')[-3:]) if re.fullmatch('[a-z-]{1,24}', url.hostname.split('.')[-3]) else 'unlisted')
                else:
                    print('domain', '.'.join(url.hostname.split('.')[-2:]) if re.fullmatch('[a-z-]{1,32}', url.hostname.split('.')[-2]) else 'other')
                print('part', op.get('method') == 'PUT', url.scheme == 'https',
                      url.hostname.endswith('.blobstore.apple.com'), url.hostname.endswith('.apple.com'),
                      url.port in (None,443), op.get('offset') == 0, op.get('length') == attrs.get('fileSize'),
                      'sensitive-header', any(h['name'].lower() in ('authorization','host','cookie','proxy-authorization')
                                              for h in op.get('requestHeaders',[])))
                try:
                    print('allowed requests', len(parts(attrs['uploadOperations'], expected)))
                except Exception as exc:
                    import traceback
                    print('part guard', type(exc).__name__, traceback.extract_tb(exc.__traceback__)[-2].lineno)
    print('Read-only gallery inspection completed')


def main():
    require(os.environ.get('GITHUB_REPOSITORY') == 'ilker-Akbal/PUNCH_FACTORY'
            and os.environ.get('GITHUB_REF') == 'refs/heads/main'
            and os.environ.get('GITHUB_EVENT_NAME') == 'push'
            and os.environ.get('GITHUB_RUN_ATTEMPT') == '1'
            and os.environ.get('APPROVED_SOURCE') == SOURCE)
    images = read_artifact(Path(os.environ['RUNNER_TEMP']) / 'gallery-source.zip')
    key = base64.b64decode(''.join(os.environ.pop('ASC_PRIVATE_KEY_BASE64').split()), validate=True)
    api = Connect(CONFIG, os.environ.pop('ASC_KEY_ID'), os.environ.pop('ASC_ISSUER_ID'), key)
    inventory(api, images)


if __name__ == '__main__':
    try:
        main()
    except Exception as exc:
        # No service response body, signed URL, credentials or tracebacks in public logs.
        code = exc.code if isinstance(exc, HTTPError) else 'not available'
        if re.fullmatch(r'App Store Connect returned HTTP \d{3}', str(exc)):
            code = str(exc)[-3:]
        import traceback
        line = [r.lineno for r in traceback.extract_tb(exc.__traceback__) if Path(r.filename).name == 'gallery.py']
        print('Stopped without retry:', type(exc).__name__, 'HTTP', code, 'stage', line[-4:])
        sys.exit(1)
