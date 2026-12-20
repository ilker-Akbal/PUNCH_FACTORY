"""Offline integration tests. Disposable SQLite, fake identities and a local SSV signing fixture."""
import base64
import json
import tempfile
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from types import SimpleNamespace as Row
from unittest.mock import MagicMock, patch
from urllib.parse import urlencode

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from fastapi.testclient import TestClient

from api import application
from adapters import GoogleSSV, FirebaseIdentity, Proof, Apple, Play, PROJECT
from ledger import Book, BUNDLE, OFFERS, digest
from test_backend import DAY, SKU, UNITS


class Identity:
    def verify(self, token):
        if token in ("regular","removed"):
            return dict(uid="new" if token=="regular" else "one",auth_time=DAY,firebase={"sign_in_provider":"google.com"})
        uid, provider = {'A':('one','apple'), 'G':('one','google'), 'B':('two','google'),
                         'lost':('one','apple'), 'old':('one','apple'), 'optout':('one','google')}[token]
        return dict(uid=uid, auth_time=DAY-(301 if token=='old' else 0), eligible_adult=token!='lost',
                    ads_allowed=token not in ('lost','optout'), firebase={'sign_in_provider':provider+'.com'})

    def erase(self, uid, code):
        if code!='fresh': raise ValueError('blocked')


class Store:
    def transaction(self, proof, account):
        if proof not in ('order','another','reversal'): raise ValueError('proof')
        return Proof('order' if proof=='reversal' else proof,SKU,'ios','Test',proof=='reversal')


class LocalService(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.file=Path(temp.name)/'local.db'
        self.now=DAY
        self.book=Book(self.file,units=UNITS)
        self.addCleanup(self.book.db.close)
        self.key=ec.generate_private_key(ec.SECP256R1())
        public=self.key.public_key().public_bytes(serialization.Encoding.PEM,
                                                  serialization.PublicFormat.SubjectPublicKeyInfo)
        self.verify=GoogleSSV(lambda:{'11':public})
        self.client=TestClient(application(self.file,Identity(),{'ios':Store()},self.verify,
                                          UNITS,'Test',lambda:self.now))
        self.addCleanup(self.client.close)
        self.handle=self.post('session').json()['account']

    def test_automatic_cloud_does_not_create_roles(self):
        self.assertEqual(self.post('session','regular',eligible_adult=True).status_code,403)
        r=self.post('session','regular').json()
        self.assertIn('progress',r)
        self.assertNotIn('eligible_adult',r)
        self.assertEqual(self.post('sync','regular').status_code,200)
        self.assertEqual(self.post('quota','regular').status_code,403)
        self.assertEqual(self.post('sync','removed').status_code,403)
        self.assertTrue(self.post('delete','regular',code='fresh').json()['deleted'])

    def post(self, path, token='A', **params):
        return self.client.post('/v1/'+path,json=params,headers={'Authorization':'Bearer '+token})

    def buy(self, proof='order',token='A'):
        return self.post('purchase',token,platform='ios',proof=proof)

    def reserve(self, slot, platform='ios', day=''):
        return self.post('reserve',slot=slot,day=day,platform=platform)

    def callback(self, ticket, slot, platform, **override):
        data=dict(ad_network=123,ad_unit=UNITS[platform][slot].split('/')[-1],
                  custom_data=ticket,reward_amount=OFFERS[slot]['qty'],reward_item=OFFERS[slot]['item'],
                  timestamp=self.now*1000,transaction_id='event-'+ticket)
        data.update(override)
        raw=urlencode({k:v for k,v in data.items() if v is not None}).encode()
        sig=base64.urlsafe_b64encode(self.key.sign(raw,ec.ECDSA(hashes.SHA256()))).rstrip(b'=')
        return self.client.get('/v1/ssv?'+raw.decode()+'&signature='+sig.decode()+'&key_id=11')

    def race(self,fn):
        gate=threading.Barrier(2)
        def run(index):
            gate.wait(timeout=5)
            return fn(index)
        with ThreadPoolExecutor(2) as pool:
            return list(pool.map(run,(0,1)))

    def test_linked_accounts_and_concurrent_purchase_spend(self):
        self.assertEqual(self.post('session','G').json()['account'],self.handle)
        self.assertEqual([200,200],self.race(lambda _:self.buy().status_code))
        self.assertEqual(self.post('sync').json()['wallet']['coins'],500)
        self.assertEqual([200,200],self.race(lambda _:self.post('spend',command='a'*32,action={'city_step':0}).status_code))
        self.assertEqual(self.post('sync','G').json()['wallet']['coins'],200)
        self.assertEqual(self.buy().json()['wallet']['coins'],200)
        self.assertEqual(self.post('session','B').json()['wallet']['coins'],0)
        self.assertEqual(self.buy(token='B').status_code,403)
        self.assertEqual(self.buy('another').json()['wallet']['coins'],700)
        self.assertEqual(self.post('sync','B').json()['wallet']['coins'],0)

    def test_concurrent_150_of_200(self):
        self.buy()
        self.assertEqual(self.post('spend',command='f'*32,action={'city_step':0}).json()['wallet']['coins'],200)
        def spend(i):
            b=Book(self.file)
            try:return b.verified_spend('one',str(i),'coins',150,'fixture',DAY)
            except ValueError as e:
                self.assertEqual(str(e),'insufficient')
                return False
            finally:b.db.close()
        self.assertEqual(sum(self.race(spend)),1)
        self.assertEqual(self.post('sync','G').json()['wallet']['coins'],50)

    def test_reversal_blocks_stale_receipt(self):
        self.buy()
        for _ in range(2):
            self.assertFalse(self.buy('reversal').json()['verified'])
        self.assertEqual(self.buy().status_code,403)
        self.assertEqual(self.book.wallet('one')['coins'],0)

    def test_cross_platform_quota_and_signed_late_delivery(self):
        self.book.mark_daily('one','2025-01-02',DAY)
        for i,slot in enumerate(['coins','diamond','undo','undo','hint','daily_bonus']):
            platform=('ios','android')[i%2]
            t=self.reserve(slot,platform,'2025-01-02' if i==5 else '').json()['ticket']
            if i==0:
                self.assertEqual(self.reserve('hint','android').status_code,403)
                self.assertFalse(self.post('cancel',ticket=t).json()['cancelled'])
                for wrong in [dict(reward_amount=1),dict(ad_unit='20'),dict(transaction_id=None),dict(reward_item='Hint')]:
                    self.assertEqual(self.callback(t,slot,platform,**wrong).status_code,400)
            if i!=5:
                for _ in range(2):self.assertEqual(self.callback(t,slot,platform).status_code,200)
            self.now+=120
        self.assertEqual(self.post('quota').json()['remaining'],0)
        self.assertEqual(self.reserve('undo').status_code,403)
        earned=self.now-116
        self.now=DAY+86400
        self.assertEqual(self.post('quota').json()['remaining'],6)
        self.assertEqual(self.callback(t,slot,platform,timestamp=earned*1000).status_code,200)
        self.assertEqual(self.reserve('daily_bonus','ios','2025-01-02').status_code,403)
        self.assertEqual(self.post('sync').json()['wallet'],dict(coins=350,diamonds=1,hint=1,undo=2))
        self.assertEqual(self.post('quota','optout').status_code,403)
        self.assertEqual(self.client.get('/v1/ssv?invalid=true').status_code,400)

    def test_all_ten_slots_and_unshown_ticket(self):
        for platform in ('ios','android'):
            self.book.mark_daily('one','2025-01-02' if platform=='ios' else '2025-01-03',self.now)
            for slot in OFFERS:
                day=('2025-01-02' if platform=='ios' else '2025-01-03') if slot=='daily_bonus' else ''
                t=self.reserve(slot,platform,day).json()['ticket']
                if slot=='diamond':
                    self.assertTrue(self.book.confirmed_unshown('one',t))
                    self.assertEqual(self.callback(t,slot,platform).status_code,400)
                    t=self.reserve(slot,platform,day).json()['ticket']
                self.assertEqual(self.callback(t,slot,platform).status_code,200)
                self.now+=120
            self.now+=86400

    def test_deletion_does_not_require_marketing_or_age_grants(self):
        self.buy()
        for path in ('session','sync','quota','spend'):
            self.assertEqual(self.post(path,'lost').status_code,403)
        self.assertTrue(self.post('delete','lost',code='fresh').json()['deleted'])

    def test_deletion_fences_and_retention(self):
        self.buy()
        self.book.merge('one',0,dict(board={},settings={},completed=[1]),'local')
        t=self.reserve('coins').json()['ticket']
        self.assertEqual(self.post('delete','old',code='fresh').status_code,403)
        self.assertEqual(self.post('delete',code='bad').status_code,403)
        self.assertEqual(self.post('sync','G').status_code,403)
        self.assertTrue(self.post('delete',code='fresh').json()['deleted'])
        for op in ('sync','session','progress','quota'):
            self.assertEqual(self.post(op,'G').status_code,403)
        self.assertEqual(self.callback(t,'coins','ios').status_code,400)
        for table in ('entries','series','accounts','rewards','saves','queue'):
            self.assertFalse(self.book.one('SELECT 1 FROM '+table+' WHERE owner=?','one'))
        self.assertTrue(self.book.one('SELECT 1 FROM removed WHERE key=?','iap:ios:'+digest('order')))
        self.book.pending(DAY+181*86400)
        self.assertFalse(self.book.one('SELECT 1 FROM removed'))
        self.assertFalse(self.book.one('SELECT 1 FROM erased_sessions'))

    def test_schema_and_no_public_balance_payload(self):
        for path in ['progress','session','sync','quota','purchase','spend','cancel','delete']:
            self.assertEqual(self.post(path,extra=True).status_code,403)
        self.assertEqual(self.post('sync','unknown').status_code,403)
        self.assertEqual(self.post('spend',command='1'*32,action={'amount':0}).status_code,403)
        self.assertEqual(self.client.post('/v1/session',content=b'{"uid":"a","uid":"b"}',
                         headers={'Authorization':'Bearer A','Content-Type':'application/json'}).status_code,403)


class Providers(unittest.TestCase):
    def test_admin_subject_revocation_and_refresh(self):
        from adapters import FirebaseIdentity
        identity=FirebaseIdentity(Row(project_id=PROJECT))
        with patch.object(identity,'auth') as admin:
            verified=dict(uid='A',sub='A',aud=PROJECT,iss='https://securetoken.google.com/'+PROJECT,
                          firebase={'sign_in_provider':'google.com'})
            admin.verify_id_token.return_value=verified
            self.assertEqual(identity.verify('synthetic')['uid'],'A')
            self.assertTrue(admin.verify_id_token.call_args.kwargs['check_revoked'])
            for k in ('sub','iss','aud'):
                admin.verify_id_token.return_value={**verified,k:'other'}
                with self.assertRaises(ValueError):identity.verify('synthetic')
            admin.get_user.return_value=Row(provider_data=[Row(provider_id='apple.com',uid='hidden')])
            with self.assertRaises(ValueError):identity.require_erasable('A','code')
            identity.revoke_apple=MagicMock()
            identity.erase('A','code')
            identity.revoke_apple.assert_called_once_with('hidden','code')
            admin.revoke_refresh_tokens.assert_called_once()
            admin.delete_user.assert_called_once()

    def test_storekit_fresh_verified_binding(self):
        apple=Apple.__new__(Apple)
        apple.environment='Sandbox'
        apple.client=MagicMock()
        apple.verify=MagicMock()
        base=dict(transactionId='1',bundleId=BUNDLE,productId=SKU,quantity=1,appAccountToken='owner',
                  type=Row(value='Consumable'),inAppOwnershipType=Row(value='PURCHASED'),
                  environment=Row(value='Sandbox'),revocationDate=None)
        for change in [dict(quantity=2),dict(appAccountToken='other'),dict(transactionId='2'),
                       dict(bundleId='other'),dict(environment=Row(value='Production')),{}]:
            apple.verify.verify_and_decode_signed_transaction.side_effect=[Row(**base),Row(**{**base,**change})]
            if change:
                with self.assertRaises(ValueError):apple.transaction('proof','owner')
            else:self.assertEqual(apple.transaction('proof','owner').tx,'1')
        self.assertEqual(apple.client.get_transaction_info.call_count,6)

    def test_play_nested_quantity(self):
        play=Play.__new__(Play)
        play.api=MagicMock()
        call=play.api.purchases().productsv2().getproductpurchasev2()
        for qty in [2,0,True,'1',1]:
            call.execute.return_value=dict(productLineItem=[dict(productId=SKU,productOfferDetails={'quantity':qty})],
                         obfuscatedExternalAccountId='owner',purchaseCompletionTime='time',testPurchaseContext={},
                         purchaseStateContext={'purchaseState':'PURCHASED'})
            if type(qty) is int and qty==1:self.assertEqual(play.transaction('synthetic','owner').environment,'PlayTest')
            else:
                with self.assertRaises(ValueError):play.transaction('synthetic','owner')
