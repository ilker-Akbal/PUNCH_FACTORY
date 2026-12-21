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
                re.fullmatch(r'[a-z0-9.-]+\.(?:apple|icloud)\.com', address.hostname)
                and address.port in (None, 443) and address.hostname != 'api.appstoreconnect.apple.com'
                and not address.username and not address.password and not address.fragment)
        require(op['method'] == 'PUT' and op['offset'] == offset and op['length'] > 0)
        headers = {h['name']: h['value'] for h in op['requestHeaders']}
        for key, value in headers.items():
            require(key.lower() not in ('cookie', 'proxy-authorization', 'transfer-encoding', 'connection'))
            if key.lower() == 'host':
                require(value.lower() == address.netloc.lower())
            if key.lower() == 'authorization':
                require(value.startswith('AWS4-HMAC-SHA256 '))
            if key.lower() == 'content-length':
                require(int(value) == op['length'])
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
    operations = result['attributes']['uploadOperations']
    try:
        transfers = parts(operations, raw)
    except Exception:
        print('Reservation guard', hashlib.sha256(item.encode()).hexdigest(), len(operations))
        for op in operations:
            host = urlsplit(op['url']).hostname or ''
            print('Operation metadata', op.get('method') == 'PUT', op.get('offset') == 0,
                  op.get('length') == len(raw), host.endswith('.apple.com'),
                  host.endswith('.blobstore.apple.com'), host.endswith('.icloud.com'),
                  'headers', [h['name'].lower() for h in op['requestHeaders']
                              if h['name'].lower() in ('authorization','host','cookie','content-length')])
        raise
    for request in transfers:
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


# The initial run found no sets, created the first reservation and stopped
# before committing any file. Two read-only inventories confirmed this exact
# unfilled reservation and the lack of reusable upload operations.
STALE = {'1d061044ee388148cf39d53c827b62ceee10436353cb6fd3400ef09801616523'}


def our_reservation(rows_in_set, files):
    if len(rows_in_set) != 1:
        return False
    item = rows_in_set[0]
    attrs = item['attributes']
    return (hashlib.sha256(ident(item).encode()).hexdigest() in STALE
            and attrs.get('assetDeliveryState', {}).get('state') == 'AWAITING_UPLOAD'
            and attrs.get('fileName') == '01-level201.png'
            and attrs.get('fileSize') == len(files['01-level201.png'])
            and not attrs.get('sourceFileChecksum') and not attrs.get('imageAsset')
            and not attrs.get('uploadOperations'))


def unfinished(item, files):
    a = item['attributes']
    raw = files['01-level201.png']
    state = a.get('assetDeliveryState', {}).get('state')
    asset = a.get('imageAsset') or {}
    checks = (hashlib.sha256(ident(item).encode()).hexdigest() in STALE,
              state == 'AWAITING_UPLOAD', a.get('fileName') == '01-level201.png',
              a.get('fileSize') == len(raw), not a.get('sourceFileChecksum'),
              not asset.get('width') and not asset.get('height'))
    print('Pinned reservation, unfilled, name, size, no checksum, no dimensions:', *checks,
          'operations:', len(a.get('uploadOperations') or []), flush=True)
    require(all(checks))


def verify_completed(api, local, locale, kind, files):
    group = find(api, local[locale], kind)
    require(group)
    existing = rows(api, group)
    made = {ident(r): r['attributes']['fileName'] for r in existing}
    require(len(made) == len(files) and set(made.values()) == set(files))
    require(inspect(api, group, made, files))
    print(locale, kind, 'COMPLETE', len(made), 'checksums verified', flush=True)


def finish_draft(api, images):
    local = slots(api)
    target = ('tr', 'APP_IPHONE_67')
    for key, files in images.items():
        if key != target:
            verify_completed(api, local, *key, files)
    files = images[target]
    group = find(api, local['tr'], target[1])
    require(group)
    existing = rows(api, group)
    if len(existing) == len(files):
        verify_completed(api, local, *target, files)
        return
    require(len(existing) == 1)
    first = existing[0]
    item = ident(first)
    unfinished(first, files)
    detail = api.get(API + 'appScreenshots/' + item)['data']
    require(ident(detail) == item)
    unfinished(detail, files)
    require(local == slots(api) and find(api, local['tr'], target[1]) == group)
    current, = rows(api, group)
    require(ident(current) == item)
    unfinished(current, files)
    made = {}
    operations = detail['attributes'].get('uploadOperations') or current['attributes'].get('uploadOperations')
    if operations:
        raw = files['01-level201.png']
        for request in parts(operations, raw):
            with urlopen(request, timeout=60) as response:
                require(200 <= response.status < 300)
        change(api, 'appScreenshots', {'uploaded': True, 'sourceFileChecksum': checksum(raw)}, item=item)
        made[item] = '01-level201.png'
        print(*target, made[item], 'committed', flush=True)
    else:
        # This single ID was reserved during this task. Apple does not return
        # the original transient PUT URLs here. No screenshot was committed.
        require(not first['attributes'].get('uploadOperations'))
        request = Request(API + 'appScreenshots/' + item, method='DELETE',
                          headers={'Authorization': 'Bearer ' + api.token()})
        with urlopen(request, timeout=45) as response:
            require(response.status == 204)
        require(not rows(api, group))
        print('Released unfilled task reservation only', flush=True)
    for name, raw in files.items():
        if name in made.values():
            continue
        require({ident(r) for r in rows(api, group)} == set(made))
        item = upload(api, group, name, raw)
        require(item not in made)
        made[item] = name
        print(*target, name, 'committed', flush=True)
    deadline = time.monotonic() + 420
    while not inspect(api, group, made, files):
        require(time.monotonic() < deadline)
        time.sleep(8)
    require(slots(api) == local)
    verify_completed(api, local, *target, files)


def populate(api, images):
    local = slots(api)
    pending = {}
    for locale, kind in sorted(images, key=lambda pair: pair == ('tr', 'APP_IPHONE_67')):
        files = images[locale, kind]
        print(locale, kind, 'inspect', flush=True)
        require(local == slots(api))
        group = find(api, local[locale], kind)
        current = rows(api, group) if group else []
        if current:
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


def main():
    require(os.environ.get('GITHUB_REPOSITORY') == 'ilker-Akbal/PUNCH_FACTORY'
            and os.environ.get('GITHUB_REF') == 'refs/heads/main'
            and os.environ.get('GITHUB_EVENT_NAME') == 'push'
            and os.environ.get('GITHUB_RUN_ATTEMPT') == '1'
            and os.environ.get('APPROVED_SOURCE') == SOURCE)
    images = read_artifact(Path(os.environ['RUNNER_TEMP']) / 'gallery-source.zip')
    key = base64.b64decode(''.join(os.environ.pop('ASC_PRIVATE_KEY_BASE64').split()), validate=True)
    api = Connect(CONFIG, os.environ.pop('ASC_KEY_ID'), os.environ.pop('ASC_ISSUER_ID'), key)
    finish_draft(api, images)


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
