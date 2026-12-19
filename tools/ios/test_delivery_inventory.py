"""No network, no keychain, no uploads. All Apple resources below are synthetic."""
import json
import unittest
from unittest.mock import patch

from connect import Connect, API
from preflight import inspect, validate_reservation
from distribute import reviewed_number
from verify import CONFIG, ROOT


class Inventory(unittest.TestCase):
    def setUp(self):
        self.client = Connect.__new__(Connect)
        self.client.app = 'apps/' + CONFIG['app_id']
        self.client.config = CONFIG
        self.builds = [dict(id='prior', attributes=dict(version='4', processingState='VALID', expired=False))]
        self.uploads = []
        self.catalog = [dict(attributes=dict(productId=p['id'], inAppPurchaseType='CONSUMABLE'))
                        for p in json.loads((ROOT/'data/store_catalog.json').read_text())['consumables']]
        self.events = {}
        self.client.get = self.fake

    def fake(self, url):
        route = url[len(API):].partition('?')[0]
        if route == self.client.app:
            return dict(data=dict(id=CONFIG['app_id'], attributes=dict(bundleId=CONFIG['bundle_id'],
                        name="Punch Factory", primaryLocale='tr', sku=CONFIG['sku'])))
        if route == 'builds/prior/buildBetaDetail':
            return dict(data=dict(attributes=dict(internalBuildState='IN_BETA_TESTING')))
        return dict(data={
            'builds': self.builds[:1] if 'filter%5Bversion%5D' in url else self.builds,
            self.client.app+'/buildUploads': self.uploads,
            self.client.app+'/appStoreVersions': [dict(attributes=dict(platform='IOS',versionString='1.0.0',
                                                                     appStoreState='PREPARE_FOR_SUBMISSION'))],
            self.client.app+'/inAppPurchasesV2': self.catalog,
            self.client.app+'/betaGroups':[dict(id='inside',attributes=dict(isInternalGroup=True))],
            'betaGroups/inside/relationships/builds':[dict(id='prior')],
            'betaGroups/inside/relationships/betaTesters':[dict(id='tester')]}[route])

    def upload(self, state):
        self.uploads.append(dict(attributes=dict(cfBundleVersion='5',state={'state':state})))

    def test_5_already_valid(self):
        self.builds.append(dict(attributes=dict(version='5',processingState='VALID')))
        inspect(self.client,self.events.update)
        self.assertEqual(self.client.target,6)
        with self.assertRaises(RuntimeError):
            inspect(self.client,self.events.update,5)

    def test_5_only_in_uploads(self):
        self.upload('FAILED')
        inspect(self.client,self.events.update)
        self.assertEqual(self.client.target,6)

    def test_terminal_upload_without_build_may_still_be_processing(self):
        for state in ('PROCESSING','AWAITING_UPLOAD','COMPLETE',None,'UNKNOWN'):
            self.uploads.clear()
            self.upload(state)
            with self.assertRaises(RuntimeError):
                inspect(self.client,self.events.update)
            self.assertFalse(self.events['eligible'])

    def test_race(self):
        inspect(self.client,self.events.update,5)
        self.upload('FAILED')
        with self.assertRaises(RuntimeError):
            validate_reservation(self.client,self.events.update,self.client.target)

    def test_preflight_binding(self):
        state=dict(source='ref',app_id=CONFIG['app_id'],version='1.0.0',pending_transfers=0,target=5,eligible=True)
        self.assertEqual(reviewed_number(state,'ref','5'),5)
        for ref,n in [('other','5'),('ref','6'),('ref',''),('ref','05'),('ref','4')]:
            with self.assertRaises(RuntimeError):
                reviewed_number(state,ref,n)

    def test_catalog_and_expiry(self):
        self.builds[0]['attributes']['expirationDate']='2021-01-01T00:00:00Z'
        with self.assertRaises(RuntimeError):
            inspect(self.client,self.events.update)
        self.builds[0]['attributes'].pop('expirationDate')
        self.catalog.pop()
        with self.assertRaises(RuntimeError):
            inspect(self.client,self.events.update)
        self.assertFalse(self.events['eligible'])

    def test_both_collections_paginated(self):
        seen=[]
        def paged(url):
            seen.append(url)
            row=self.fake(url)
            if 'page=2' in url:
                num=dict(cfBundleVersion='10',state='FAILED') if 'buildUploads' in url else dict(version='8',processingState='VALID')
                return dict(data=[dict(attributes=num)])
            if '/builds?' in url or '/buildUploads?' in url:
                row['links']=dict(next=url+'&page=2')
            return row
        self.client.get=paged
        self.assertEqual(validate_reservation(self.client,self.events.update),11)
        self.assertEqual(sum('page=2' in url for url in seen),2)

    def test_disconnected_or_mismatched(self):
        with patch.object(self.client,'get',side_effect=TimeoutError), self.assertRaises(TimeoutError):
            inspect(self.client,self.events.update)
        with patch.object(self.client,'get',return_value=dict(data=dict(id='other',attributes=dict(
                bundleId='other',sku='other')))), self.assertRaises(ValueError):
            inspect(self.client,self.events.update)
        self.assertFalse(self.events['eligible'])

    def test_wrong_version(self):
        with patch.object(self.client,'list',return_value=[dict(attributes=dict(
                versionString='2.0.0',platform='IOS'))]), self.assertRaises(RuntimeError):
            self.client.store_version()
