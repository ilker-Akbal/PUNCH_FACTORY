"""No network, no keychain, no uploads. All Apple resources below are synthetic."""
import json
import unittest
from unittest.mock import patch

from connect import Connect, API
from preflight import inspect, validate_reservation
from distribute import reviewed_number, recheck_delivery
from verify import CONFIG, ROOT


class Inventory(unittest.TestCase):
    def setUp(self):
        self.client = Connect.__new__(Connect)
        self.client.app = 'apps/' + CONFIG['app_id']
        self.client.config = CONFIG
        self.builds = [dict(id='prior', attributes=dict(version='6', processingState='VALID', expired=False))]
        self.group_builds = [dict(id='prior')]
        self.beta_state = 'IN_BETA_TESTING'
        self.uploads = []
        self.catalog = [dict(attributes=dict(productId=p['id'], inAppPurchaseType='CONSUMABLE',state='READY_TO_SUBMIT'))
                        for p in json.loads((ROOT/'data/store_catalog.json').read_text())['consumables']]
        self.catalog.append(dict(attributes=dict(productId='com.ilkerakbal.punchfactory.remove_ads',
                         inAppPurchaseType='NON_CONSUMABLE',state='READY_TO_SUBMIT')))
        self.events = {}
        self.client.get = self.fake

    def fake(self, url):
        route = url[len(API):].partition('?')[0]
        if route == self.client.app:
            return dict(data=dict(id=CONFIG['app_id'], attributes=dict(bundleId=CONFIG['bundle_id'],
                        name="Punch Factory", primaryLocale='tr', sku=CONFIG['sku'])))
        if route == 'builds/prior/buildBetaDetail':
            return dict(data=dict(attributes=dict(internalBuildState=self.beta_state)))
        return dict(data={
            'builds': self.builds[:1] if 'filter%5Bversion%5D' in url else self.builds,
            self.client.app+'/buildUploads': self.uploads,
            self.client.app+'/appStoreVersions': [dict(attributes=dict(platform='IOS',versionString='1.0.0',
                                                                     appStoreState='PREPARE_FOR_SUBMISSION'))],
            self.client.app+'/inAppPurchasesV2': self.catalog,
            self.client.app+'/betaGroups':[dict(id='inside',attributes=dict(isInternalGroup=True))],
            'betaGroups/inside/relationships/builds':self.group_builds,
            'betaGroups/inside/relationships/betaTesters':[dict(id='tester')]}[route])

    def upload(self, state):
        self.uploads.append(dict(attributes=dict(cfBundleVersion='7',state={'state':state})))

    def test_active_six_and_expired_five(self):
        self.builds.append(dict(id='older',attributes=dict(version='5',processingState='VALID',expired=True)))
        inspect(self.client,self.events.update,7)
        self.assertEqual((self.events['previous_build'],self.events['target']),(6,7))
        self.assertTrue(self.events['previous_in_group'])
        self.assertEqual(reviewed_number(dict(self.events,source='ref',app_id=CONFIG['app_id'],
                                              version='1.0.0'),'ref','7'),7)

    def test_expired_missing_inactive_or_ungrouped_six(self):
        for case in ('expired','missing','inactive','wrong_group'):
            with self.subTest(case=case):
                self.setUp()
                if case=='expired':
                    self.builds[0]['attributes']['expired']=True
                if case=='missing':
                    self.builds[0]['attributes']['version']='5'
                if case=='inactive':
                    self.beta_state='READY_FOR_BETA_TESTING'
                if case=='wrong_group':
                    self.group_builds[:]=[dict(id='older')]
                with self.assertRaises(RuntimeError):
                    inspect(self.client,self.events.update,7)
                self.assertFalse(self.events['eligible'])

    def test_no_automatic_next_build(self):
        for state in ('VALID','PROCESSING','INVALID',None):
            self.builds[1:]=[dict(id='prior',attributes=dict(version='7',processingState=state))]
            with self.assertRaises(RuntimeError):
                inspect(self.client,self.events.update)
            self.assertFalse(self.events['eligible'])
        self.builds.pop()
        for state in ('FAILED','INVALID','CANCELED'):
            self.uploads.clear()
            self.upload(state)
            with self.assertRaises(RuntimeError):
                inspect(self.client,self.events.update,7)
            self.assertFalse(self.events['eligible'])

    def test_active_release_and_group_rechecked_before_upload(self):
        prior,group=inspect(self.client,self.events.update,7)
        with patch('distribute.save',self.events.update):
            recheck_delivery(self.client,7,prior,group)
            with self.assertRaises(RuntimeError):
                recheck_delivery(self.client,7,prior,'other-group')
            self.group_builds.clear()
            with self.assertRaises(RuntimeError):
                recheck_delivery(self.client,7,prior,group)

    def test_terminal_upload_without_build_may_still_be_processing(self):
        for state in ('PROCESSING','AWAITING_UPLOAD','COMPLETE',None,'UNKNOWN'):
            self.uploads.clear()
            self.upload(state)
            with self.assertRaises(RuntimeError):
                inspect(self.client,self.events.update)
            self.assertFalse(self.events['eligible'])

    def test_race(self):
        inspect(self.client,self.events.update,7)
        self.upload('FAILED')
        with self.assertRaises(RuntimeError):
            validate_reservation(self.client,self.events.update,self.client.target)

    def test_preflight_binding(self):
        inspect(self.client,self.events.update,7)
        state=dict(self.events,source='ref',app_id=CONFIG['app_id'],version='1.0.0')
        self.assertEqual(reviewed_number(state,'ref','7'),7)
        for ref,n in [('other','7'),('ref','8'),('ref',''),('ref','07'),('ref','6'),('ref','5')]:
            with self.assertRaises(RuntimeError):
                reviewed_number(state,ref,n)
        for key in ('previous_build','previous_processing','previous_in_group','previous_group_has_testers',
                    'previous_internal','target_uploads','target_builds','pending_transfers'):
            with self.assertRaises(RuntimeError):
                reviewed_number(dict(state,**{key:None}),'ref','7')

    def test_distinct_remove_ads_identity_type_and_completion(self):
        attrs = self.catalog[-1]['attributes']
        for key,value in [('state','MISSING_METADATA'),('inAppPurchaseType','CONSUMABLE'),
                          ('productId','com.ilkerakbal.punchfactory.supporter_pack')]:
            with patch.dict(attrs,{key:value}), self.assertRaises(RuntimeError):
                inspect(self.client,self.events.update,7)
            self.assertFalse(self.events['eligible'])
        self.catalog.pop(0)
        with self.assertRaises(RuntimeError):
            inspect(self.client,self.events.update,7)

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
        with self.assertRaises(RuntimeError):
            validate_reservation(self.client,self.events.update)
        self.assertEqual(self.events['next_build'],11)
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
