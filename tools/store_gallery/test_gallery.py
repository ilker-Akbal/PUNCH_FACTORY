import contextlib
import io
import json
import unittest
from unittest.mock import patch

import gallery as g


def slot(kind, key='group'):
    return dict(id=key, attributes=dict(screenshotDisplayType=kind))


class Draft:
    state = 'PREPARE_FOR_SUBMISSION'
    existing = True

    def verify_existing(self):
        self.checked = True

    def list(self, route, params):
        return {
            'apps/6846812876/appStoreVersions': [dict(id='page', attributes=dict(
                platform='IOS', versionString='1.0.0', appStoreState=self.state))],
            'appStoreVersions/page/appStoreVersionLocalizations': [
                dict(id=loc, attributes={'locale': loc}) for loc in g.LOCALES],
            'appStoreVersionLocalizations/tr/appScreenshotSets': [slot('APP_IPHONE_67')],
            'appScreenshotSets/group/appScreenshots': [{'id': 'user'}] if self.existing else []
        }[route]


class Tests(unittest.TestCase):
    def test_skip_occupied(self):
        with patch.object(g, 'change') as mutation, contextlib.redirect_stdout(io.StringIO()):
            g.populate(Draft(), {('tr', 'APP_IPHONE_67'): {'shot.png': b'picture'}})
            mutation.assert_not_called()

    def test_protect_non_draft(self):
        api = Draft()
        api.state = 'READY_FOR_SALE'
        with self.assertRaises(ValueError):
            g.slots(api)

    def test_invalid_image(self):
        with self.assertRaises(ValueError):
            g.pixels(b'x'*50, 1320, 2868)

    def test_block_external_uploads(self):
        safe = dict(url='https://store-030.blobstore.apple.com/part', offset=0,
                    length=2, requestHeaders=[], method='PUT')
        for bad in [dict(offset=1), dict(length=1), dict(method='POST'),
                    dict(url=safe['url'].replace('https:', 'http:')),
                    dict(url=safe['url'].replace('apple.com', 'apple.com.example.org')),
                    dict(requestHeaders=[dict(name='Authorization', value='invalid')])]:
            with self.assertRaises(ValueError):
                g.parts([{**safe, **bad}], b'12')
        ops = g.parts([{**safe, 'offset': 2}, safe], b'1234')
        self.assertEqual([request.data for request in ops], [b'12', b'34'])

    def test_protect_changes_mid_upload(self):
        api = Draft()
        api.existing = False
        files = {'shot.png': b'picture'}
        with patch.object(g, 'rows', side_effect=[[], [{'id': 'user'}]]), \
                patch.object(g, 'upload') as change, contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(ValueError):
                g.populate(api, {('tr', 'APP_IPHONE_67'): files})
            change.assert_not_called()

    def test_check_after_processing(self):
        attrs = dict(fileName='a.png', fileSize=2, sourceFileChecksum=g.checksum(b'12'),
                     assetDeliveryState={'state': 'UPLOAD_COMPLETE'})
        args = (Draft(), 'group', {'asset': 'a.png'}, {'a.png': b'12'})
        with patch.object(g, 'rows', return_value=[dict(id='asset', attributes=attrs)]):
            self.assertFalse(g.inspect(*args))
            attrs['assetDeliveryState']['state'] = 'COMPLETE'
            self.assertTrue(g.inspect(*args))
            attrs['sourceFileChecksum'] = 'wrong'
            with self.assertRaises(ValueError):
                g.inspect(*args)

    def test_single_upload(self):
        api = Draft()
        api.token = lambda: 'fixture'
        asset = {'type': 'appScreenshots', 'id': 'asset', 'attributes': {
            'uploadOperations': [dict(url='https://store-030.blobstore.apple.com/part',
                                      method='PUT', requestHeaders=[], offset=0, length=2)]}}
        def response():
            handle = io.BytesIO(json.dumps({'data': asset}).encode())
            handle.status = 200
            return handle
        with patch.object(g, 'urlopen', side_effect=[response(), response(), response()]) as send:
            self.assertEqual(g.upload(api, 'group', 'a.png', b'12'), 'asset')
            create, blob, commit = [args.args[0] for args in send.call_args_list]
            self.assertEqual([r.method for r in [create, blob, commit]], ['POST', 'PUT', 'PATCH'])
            self.assertEqual(blob.data, b'12')
            self.assertFalse(blob.has_header('Authorization'))
            self.assertEqual(json.loads(commit.data)['data']['attributes'],
                             dict(uploaded=True, sourceFileChecksum=g.checksum(b'12')))

    def test_unfilled_task_reservation_only(self):
        meta = dict(fileName='01-level201.png', fileSize=1, assetDeliveryState={'state': 'AWAITING_UPLOAD'})
        item = {'id': 'ours', 'attributes': meta}
        files = {'01-level201.png': b'1'}
        self.assertFalse(g.our_reservation([item], files))
        with patch.object(g, 'STALE', {g.hashlib.sha256(b'ours').hexdigest()}):
            self.assertTrue(g.our_reservation([item], files))
            self.assertFalse(g.our_reservation([item, item], files))
            for attrs in [{'imageAsset': {'height': 5}}, {'fileName': 'other.png'}, {'fileSize': 2},
                          {'assetDeliveryState': {'state': 'COMPLETE'}},
                          {'sourceFileChecksum': 'not empty'}, {'uploadOperations': [{}]}]:
                self.assertFalse(g.our_reservation([{**item, 'attributes': {**meta, **attrs}}], files))

    def test_pending_identity_and_no_delivered_content(self):
        meta = dict(fileName='01-level201.png', fileSize=1, assetDeliveryState={'state': 'AWAITING_UPLOAD'})
        files = {'01-level201.png': b'1'}
        with patch.object(g, 'STALE', {g.hashlib.sha256(b'ours').hexdigest()}), contextlib.redirect_stdout(io.StringIO()):
            g.unfinished({'id': 'ours', 'attributes': meta}, files)
            with self.assertRaises(ValueError):
                g.unfinished({'id': 'other', 'attributes': meta}, files)
            for bad in [{'assetDeliveryState': {'state': 'FAILED'}}, {'sourceFileChecksum': 'hash'},
                        {'imageAsset': {'width': 1320}}, {'fileName': 'other.png'}, {'fileSize': 2}]:
                with self.assertRaises(ValueError):
                    g.unfinished({'id': 'ours', 'attributes': {**meta, **bad}}, files)
