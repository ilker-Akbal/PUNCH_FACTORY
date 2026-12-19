"""No store traffic, API secrets, external identities or player files."""
import base64
import tempfile
import unittest
import sqlite3
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from cryptography.hazmat.primitives import serialization,hashes
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.exceptions import InvalidSignature
from ledger import Book, BUNDLE, PACKS, OFFERS
from adapters import GoogleSSV,Proof,Play

UNITS={p:{k:'test/'+str(i*10+j+10) for j,k in enumerate(OFFERS)} for i,p in enumerate(('ios','android'))}
SKU=next(iter(PACKS))
DAY=1735776000  # 2025-01-02 00:00 UTC
class LedgerChecks(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.file=Path(self.temp.name)/'private.db'
        self.b=Book(self.file,units=UNITS)
        self.a=self.b.login('a')
        self.b.login('b')
    def tearDown(self):
        self.b.db.close()
        self.temp.cleanup()

    def buy(self,id='first',owner='a',sku=SKU):
        return self.b.verified_purchase(owner,'ios',id,sku,BUNDLE,'Test',DAY)
    def test_balance_handoff(self):
        self.buy()
        self.assertTrue(self.b.verified_spend('a','one','coins',300,'stand',DAY))
        other=Book(self.file)
        try:
            self.assertEqual(other.wallet('a')['coins'],200)
            self.assertFalse(self.buy())
            self.assertFalse(self.b.verified_spend('a','one','coins',300,'stand',DAY))
            self.assertEqual(other.wallet('a')['coins'],200)
            with self.assertRaises(ValueError):self.buy(owner='b')
            self.assertEqual(other.wallet('b')['coins'],0)
            self.buy('second')
            self.assertEqual(other.wallet('a')['coins'],700)
        finally:other.db.close()
    def test_reconcile_worker_and_notification(self):
        from reconcile import notification,refresh,apply
        self.buy()
        expected=self.a
        class Store:
            def notification(self,envelope,account):
                if envelope!="authenticated" or account!=expected:raise ValueError()
                return Proof("first",SKU,"ios","Test",True)
            def transaction(self,proof,account):
                return self.notification(proof,account)
        stores={"ios":Store()}
        self.assertEqual(refresh(self.b,[("a","ios",lambda:"unavailable","first")],stores,DAY),(0,1))
        self.assertEqual(self.b.wallet("a")["coins"],500)
        with self.assertRaises(ValueError):
            apply(self.b,"b","ios",Proof("first",SKU,"ios","Test",True),DAY)
        self.assertTrue(notification(self.b,"a","ios","authenticated",stores,DAY))
        self.assertFalse(notification(self.b,"a","ios","authenticated",stores,DAY))
        self.assertEqual(refresh(self.b,[("a","ios",lambda:"authenticated","first")],stores,DAY),(1,0))
        self.assertEqual(self.b.wallet("a")["coins"],0)
        self.assertEqual(self.b.one("SELECT COUNT(*) FROM queue")[0],0)
    def test_catalog_steps(self):
        self.b.grant('a','first','coins',30000,DAY)
        for step in range(36):
            self.assertTrue(self.b.city_build('a',str(step),step,DAY))
            self.assertFalse(self.b.city_build('a',str(step),step,DAY))
            with self.assertRaises(ValueError):self.b.city_build('a','other'+str(step),step,DAY)
        self.assertEqual(self.b.wallet('a')['coins'],2100)
        self.assertEqual(self.b.built('a'),36)
        self.assertEqual(self.b.built('b'),0)
        with self.assertRaises(ValueError):self.b.city_build('b','attempt',1,DAY)
    def test_purchase_scope(self):
        for k in PACKS:
            self.assertTrue(self.buy(k,sku=k))
            self.assertFalse(self.buy(k,sku=k))
        for field in ('coins','diamonds'):
            self.assertEqual(self.b.wallet('a')[field],sum(x['amount'] for x in PACKS.values() if x['currency']==field))
        with self.assertRaises(ValueError):self.b.verified_purchase('a','ios','x',SKU,BUNDLE,'Production',DAY)
        with self.assertRaises(ValueError):self.buy(sku="invalid")
    def test_double_spend(self):
        self.buy()
        def work(serial):
            b=Book(self.file)
            try:return b.verified_spend('a',serial,'coins',300,'stand',DAY)
            except ValueError:return False
            finally:b.db.close()
        with ThreadPoolExecutor(2) as pool:self.assertEqual(sum(pool.map(work,['x','y'])),1)
        self.assertEqual(self.b.wallet('a')['coins'],200)
    def test_refund_after_use(self):
        self.buy()
        self.b.verified_spend('a','one','coins',300,'stand',DAY)
        self.assertTrue(self.b.refund('ios','first',DAY))
        self.assertFalse(self.b.refund('ios','first',DAY))
        self.assertEqual(self.b.wallet('a')['coins'],0)
        self.buy('second')
        self.assertEqual(self.b.wallet('a')['coins'],200)
    def test_reservation(self):
        with self.assertRaises(ValueError):self.b.reserve('a','ios','daily_bonus',DAY,"2025-01-01")
        self.b.mark_daily('a','2025-01-01',DAY)
        for j,k in enumerate(['undo','coins','hint','diamond','undo','daily_bonus']):
            self.b.reserve('a','ios',k,DAY+120*j,'2025-01-01' if j==5 else None)
        self.assertEqual(sum(self.b.quota('a',DAY+900)['used'].values()),6)
        with self.assertRaises(ValueError):self.b.reserve('a','android','undo',DAY+800)
        with self.assertRaises(ValueError):self.b.reserve('a','ios','daily_bonus',DAY+86500,'2025-01-01')
    def test_late(self):
        ticket=self.b.reserve('a','android','coins',DAY-60)
        with self.assertRaises(ValueError):self.b.reserve('a','ios','hint',DAY)
        self.assertTrue(self.b.pending(DAY+5000))
        for unit,item,n in [('xyz','Jeton',300),('test/20','Elmas',300),('test/20','Jeton',301)]:
            with self.assertRaises(ValueError):self.b.verified_ssv(ticket,'tx',unit,item,n,DAY,DAY+5000)
        for expected in (True,False):
            self.assertEqual(self.b.verified_ssv(ticket,'tx','test/20','Jeton',300,DAY,DAY+5000),expected)
        self.assertFalse(self.b.pending(DAY+5100))
        self.assertEqual(self.b.wallet('a')['coins'],300)
        self.assertEqual(self.b.quota('a',DAY)['used']['coins'],0)
        with self.assertRaises(ValueError):self.b.verified_ssv(ticket,'duplicate','test/20','Jeton',300,DAY,DAY+5000)
    def test_cancel(self):
        t=self.b.reserve('a','ios','undo',DAY)
        self.assertFalse(self.b.confirmed_unshown('b',t))
        self.assertTrue(self.b.confirmed_unshown('a',t))
        self.b.reserve('a','ios','undo',DAY+1)
    def test_signed_raw_query(self):
        key=ec.generate_private_key(ec.SECP256R1())
        pub=key.public_key().public_bytes(serialization.Encoding.PEM,serialization.PublicFormat.SubjectPublicKeyInfo)
        verify=GoogleSSV(lambda:{'5':pub})
        raw=b'ad_unit=123&custom_data='+b'a'*36+b'&reward_amount=1&reward_item=%48int&timestamp=123000&transaction_id=abc'
        sig=key.sign(raw,ec.ECDSA(hashes.SHA256()))
        msg=raw+b'&signature='+base64.urlsafe_b64encode(sig)+b'&key_id=5'
        self.assertEqual(verify.verify(msg)[2:],('123','Hint',1,123))
        with self.assertRaises(InvalidSignature):verify.verify(msg.replace(b'%48',b'H'))
        with self.assertRaises(ValueError):verify.verify(msg+b'&timestamp=0')
        with self.assertRaises(ValueError):verify.verify(msg[:-1]+b'2')
    def test_merge_and_conflict(self):
        p=dict(completed=[1],board='abc',settings={})
        self.b.merge('a',0,p,'local')
        with self.assertRaises(ValueError):self.b.merge('a',0,p,'remote')
        other=dict(completed=[2],board='def',settings={})
        self.assertEqual(self.b.merge('a',1,other,'remote')['state']['completed'],[1,2])
        self.b.merge('a',2,other,'local')
        self.assertEqual(self.b.merge('a',3,other,'rollback')['state']['board'],'abc')
        self.assertEqual(self.b.progress('b')['rev'],0)
        self.assertEqual(self.b.wallet('a')['coins'],0)
        with self.assertRaises(ValueError):self.b.merge('a',4,{**other,'wallet':1},'local')
    def test_delete_retry(self):
        self.buy()
        with self.assertRaises(OSError):self.b.erase('a',DAY,lambda:(_ for _ in ()).throw(OSError()))
        with self.assertRaises(ValueError):self.b.wallet('a')
        self.b.erase('a',DAY+1,lambda:None)
        self.assertNotEqual(self.a,self.b.login('a'))
        with self.assertRaises(ValueError):self.buy()
        self.assertEqual(self.b.wallet('a')['coins'],0)
        self.assertEqual(len(self.b.pending(DAY+181*86400)),0)
    def test_backup(self):
        self.b.grant('a','gift','hint',1,DAY)
        self.b.backup(self.file.with_suffix('.backup'))
        with self.assertRaises(FileExistsError):self.b.backup(self.file.with_suffix('.backup'))
        b=Book(self.file.with_suffix('.backup'))
        self.assertEqual(b.wallet('a')['hint'],1)
        b.db.close()

class AdapterChecks(unittest.TestCase):
    def test_play_binding(self):
        obj=Play.__new__(Play)
        obj.api=self
        self.row={'obfuscatedExternalAccountId':'owner','productLineItem':[{'productId':SKU}],
                  'purchaseStateContext':{'purchaseState':'PENDING'},'purchaseCompletionTime':'recent'}
        with self.assertRaises(ValueError):obj.transaction('token','owner')
        self.row['purchaseStateContext']['purchaseState']='PURCHASED'
        self.assertEqual(obj.transaction('token','owner').sku,SKU)
        with self.assertRaises(ValueError):obj.transaction('token','someone')
        self.row['testPurchaseContext']={}
        self.assertEqual(obj.transaction('token','owner').environment,'PlayTest')
    def purchases(self):return self
    def productsv2(self):return self
    def getproductpurchasev2(self,packageName,token):
        self.assertEqual(packageName,BUNDLE)
        return self
    def execute(self):return self.row

    def test_revocation_bound_to_apple_subject(self):
        from adapters import AppleRevocation
        calls=[]
        def wire(path,body):
            calls.append(path)
            if path=="/auth/token":
                return {"id_token":"signed-fixture","refresh_token":"test"}
        revoke=AppleRevocation(lambda audience:"test",wire,lambda _:{"sub":"provider-account"})
        with self.assertRaises(ValueError):revoke("other","test")
        with self.assertRaises(ValueError):revoke("provider-account","")
        self.assertEqual(calls,["/auth/token"])
        revoke("provider-account","test")
        self.assertEqual(calls[-2:],["/auth/token","/auth/revoke"])

    def test_authenticated_api(self):
        from fastapi.testclient import TestClient
        from api import application
        class Identity:
            def verify(self,t):
                if t not in ['a','b','expired','minor']:raise ValueError()
                return dict(uid=t,eligible_adult=t!='minor',auth_time=DAY-350 if t=='expired' else DAY,
                            firebase={'sign_in_provider':'apple.com'},email='private-relay')
            def erase(self,u,c):return None
        class Store:
            def transaction(self,proof,owner):
                if proof not in ('valid','second'):raise ValueError()
                return Proof(proof,SKU,'ios','Test')
        with tempfile.TemporaryDirectory() as folder:
            db=Path(folder)/'test.db'
            api=application(db,Identity(),{'ios':Store()},None,UNITS,'Test',lambda:DAY)
            with TestClient(api) as http:
                def post(op,u,body={}):return http.post('/v1/'+op,json=body,headers={'Authorization':'Bearer '+u})
                self.assertEqual(post('session','invalid').status_code,403)
                self.assertEqual(post('session','minor').status_code,403)
                self.assertEqual(post('session','a',{'uid':'b'}).status_code,403)
                self.assertNotEqual(post('session','a').json()['account'],post('session','b').json()['account'])
                self.assertEqual(post('purchase','a',dict(platform='ios',proof='fake')).status_code,403)
                self.assertEqual(post('purchase','a',dict(platform='ios',proof='valid')).json()['wallet']['coins'],500)
                order=dict(command="a"*32,action={"city_step":0})
                self.assertEqual(post("spend","a",{**order,"amount":1}).status_code,403)
                self.assertEqual(post("spend","a",order).json()["wallet"]["coins"],200)
                self.assertEqual(post("spend","a",order).json()["wallet"]["coins"],200)
                self.assertEqual(post("spend","a",{**order,"command":"b"*32}).status_code,403)
                self.assertEqual(post("sync","a").json()["wallet"]["coins"],200)
                self.assertEqual(post('purchase','a',dict(platform='ios',proof='valid')).json()['wallet']['coins'],200)
                self.assertEqual(post('sync','b').json()['wallet']['coins'],0)
                self.assertEqual(post('purchase','a',dict(platform='ios',proof='second')).json()['wallet']['coins'],700)
                self.assertEqual(post('purchase','b',dict(platform='ios',proof='valid')).status_code,403)
                self.assertEqual(post('delete','expired',dict(code="")).status_code,403)
                self.assertEqual(post('reserve','a',dict(platform='ios',slot='coins',day='',now=DAY)).status_code,403)
                self.assertEqual(post('delete','a',dict(code='authorization')).status_code,200)
                self.assertEqual(post('sync','a').status_code,403)
