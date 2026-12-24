"""Offline checks. These use ephemeral synthetic inputs and never contact Apple."""
import base64
import datetime as dt
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
import uuid
from unittest.mock import patch

from cryptography import x509
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization as ser
from cryptography.hazmat.primitives.asymmetric import ec, rsa, utils
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

import internal_beta as beta_api
from connect import API, Connect, next_number
from distribute import CONFIG, BUNDLE, TEAM, validate_identity, verify_signing_leaf
from keychain import KeychainFailure, signing_chain, wrap_for_import


class DeliveryChecks(unittest.TestCase):
    def test_profile(self):
        self.check_identity(ec.generate_private_key(ec.SECP256R1()))

    def test_rsa_2048_protected_p12(self):
        self.check_identity(rsa.generate_private_key(public_exponent=65537, key_size=2048))

    def check_identity(self, key):
        now = dt.datetime.now(dt.timezone.utc)
        name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'Apple Distribution: Synthetic test'),
                          x509.NameAttribute(NameOID.ORGANIZATIONAL_UNIT_NAME, TEAM)])
        cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
                .serial_number(x509.random_serial_number()).not_valid_before(now - dt.timedelta(days=1))
                .not_valid_after(now + dt.timedelta(days=1)).sign(key, hashes.SHA256()))
        pwd = os.urandom(16).hex()
        p12 = pkcs12.serialize_key_and_certificates(None, key, cert, None, ser.BestAvailableEncryption(pwd.encode()))
        ent = {'application-identifier': TEAM+'.'+BUNDLE, 'com.apple.developer.team-identifier': TEAM,
               'get-task-allow': False, 'beta-reports-active': True, 'com.apple.developer.applesignin':['Default']}
        profile = dict(ExpirationDate=now+dt.timedelta(hours=1), TeamIdentifier=[TEAM], Entitlements=ent,
                       DeveloperCertificates=[cert.public_bytes(ser.Encoding.DER)], Platform=['iOS'], UUID=str(uuid.uuid4()))
        self.assertEqual(validate_identity(profile, p12, pwd), cert)
        for wrong in (None, [], ["Other"], "Default"):
            with self.assertRaises(RuntimeError):
                validate_identity(dict(profile, Entitlements={**ent, "com.apple.developer.applesignin":wrong}), p12, pwd)
        with self.assertRaises(ValueError):
            validate_identity(profile, p12, pwd + 'wrong')
        wrapped, one_time = wrap_for_import(p12, pwd)
        self.assertNotEqual(one_time, pwd)
        self.assertEqual(validate_identity(profile, wrapped, one_time), cert)
        with self.assertRaises(ValueError):
            wrap_for_import(p12, pwd + 'wrong')
        with self.assertRaises(ValueError):
            pkcs12.load_key_and_certificates(wrapped, pwd.encode())
        for change in [dict(TeamIdentifier=['WRONG']), dict(Platform=['tvOS']), dict(DeveloperCertificates=[]),
                       dict(Entitlements={**ent,'application-identifier': TEAM+'.*'}),
                       dict(Entitlements={**ent,'get-task-allow': True}),
                       dict(ExpirationDate=now-dt.timedelta(hours=1)), dict(ProvisionedDevices=['synthetic'])]:
            with self.assertRaises(RuntimeError):
                validate_identity({**profile, **change}, p12, pwd)

    def test_es256_token(self):
        key = ec.generate_private_key(ec.SECP256R1())
        pem = key.private_bytes(ser.Encoding.PEM, ser.PrivateFormat.PKCS8, ser.NoEncryption())
        issuer = str(uuid.uuid4())
        client = Connect(CONFIG, 'SYNTHETIC', issuer, pem)
        now = int(time.time())
        header, claims, raw = client.token().split('.')

        def decode(value):
            return base64.urlsafe_b64decode(value + '=' * (-len(value) % 4))

        self.assertEqual(json.loads(decode(header)), {'alg':'ES256', 'kid':'SYNTHETIC', 'typ':'JWT'})
        body = json.loads(decode(claims))
        self.assertEqual(body['iss'], issuer)
        self.assertEqual(body['aud'], 'appstoreconnect-v1')
        self.assertLessEqual(body['iat'], now)
        self.assertTrue(now < body['exp'] <= body['iat'] + 1200)
        sig = decode(raw)
        self.assertEqual(len(sig), 64)
        der = utils.encode_dss_signature(int.from_bytes(sig[:32], 'big'), int.from_bytes(sig[32:], 'big'))
        message = (header + '.' + claims).encode('ascii')
        public = key.public_key()
        public.verify(der, message, ec.ECDSA(hashes.SHA256()))
        with self.assertRaises(InvalidSignature):
            public.verify(der, message + b'x', ec.ECDSA(hashes.SHA256()))

    def test_number(self):
        self.assertEqual(next_number([]), 1)
        self.assertEqual(next_number(['1','2']), 3)
        self.assertEqual(next_number(['7', '16.1.2', '11']), 17)
        with self.assertRaises(ValueError):
            next_number(['2a'])

    def test_existing_app_and_pages(self):
        client = Connect.__new__(Connect)
        client.config = CONFIG
        client.app = 'apps/'+CONFIG['app_id']
        attrs = dict(bundleId=BUNDLE, sku=CONFIG['sku'], primaryLocale='tr-TR', name='PUNCH FACTORY')
        app = dict(data=dict(id=CONFIG['app_id'], attributes=attrs))
        with patch.object(client,'get',side_effect=[app,
                dict(data=[dict(attributes=dict(version='5'))], links=dict(next=API+'builds?page=2')),
                dict(data=[dict(attributes=dict(version='10'))]),
                dict(data=[dict(attributes=dict(cfBundleVersion='11'))])]) as fetch:
            self.assertEqual(client.first_unused(),12)
            self.assertIn('buildUploads', fetch.call_args.args[0])
        attrs['sku'] = 'unrelated'
        with patch.object(client,'get',return_value=app), self.assertRaises(ValueError):
            client.first_unused()

    def test_build_inventory_and_previous_version(self):
        client = Connect.__new__(Connect)
        client.config = CONFIG
        client.app = 'apps/'+CONFIG['app_id']
        old = dict(id='prior',attributes=dict(version='7',processingState='VALID',expired=False))
        with patch.object(client,'verify_existing'), patch.object(client,'list',return_value=iter([old])) as listing:
            self.assertEqual(client.prior_release(),'prior')
            self.assertEqual(listing.call_args.args[1]['filter[version]'],'7')
        for bad in [dict(expired=True),dict(processingState='PROCESSING'),dict(version='2')]:
            with patch.object(client,'verify_existing'), patch.object(client,'list',return_value=[
                    dict(old,attributes={**old['attributes'],**bad})]), self.assertRaises(RuntimeError):
                client.prior_release()
        state = {}
        with patch.object(client,'inventory',return_value=([old],[])):
            self.assertEqual(client.inspect_target(state.update),8)
            client.target=8
        for status in ('FAILED','PROCESSING','COMPLETE'):
            upload = dict(attributes=dict(cfBundleVersion='8', state=dict(state=status)))
            with patch.object(client,'inventory',return_value=([old],[upload])):
                self.assertEqual(client.inspect_target(state.update),9)
                self.assertEqual(state['target_upload_states'],[status])
        with patch.object(client,'inventory',return_value=([old],[dict(attributes=dict(cfBundleVersion=None))])):
            with self.assertRaises(ValueError):
                client.inspect_target(state.update)

    def test_processing(self):
        client = Connect.__new__(Connect)
        client.config = CONFIG
        client.app = 'apps/'+CONFIG['app_id']
        def builds(status):
            return [dict(id='dummy',attributes=dict(processingState=status,version='5',expired=False))]
        events = {}
        beta = dict(data=dict(attributes=dict(internalBuildState='READY_FOR_BETA_TESTING',
                                              externalBuildState='READY_FOR_BETA_SUBMISSION')))
        with patch('connect.time.sleep'), patch.object(client,'get',return_value=beta), \
                patch.object(client,'list',side_effect=[[],[dict(attributes=dict(state=dict(state='PROCESSING')))],
                                                         builds('PROCESSING'), builds('VALID')]):
            client.check_processing(5,events.update)
        self.assertEqual(events['processing'],'VALID')
        self.assertEqual(events['internal'],'READY_FOR_BETA_TESTING')
        with patch.object(client,'list',return_value=builds('INVALID')), self.assertRaises(RuntimeError):
            client.check_processing(5,events.update)
        with self.assertRaises(TimeoutError):
            client.check_processing(5,events.update,timeout=0)


class SigningLeafChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp = Path(folder.name)
        self.app = self.tmp/'Signing Probe.app'
        self.app.mkdir()
        key = ec.generate_private_key(ec.SECP256R1())
        now = dt.datetime.now(dt.timezone.utc)
        def issue():
            name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'Synthetic test')])
            return (x509.CertificateBuilder().subject_name(name).issuer_name(name)
                    .public_key(key.public_key()).serial_number(x509.random_serial_number())
                    .not_valid_before(now-dt.timedelta(hours=1)).not_valid_after(now+dt.timedelta(hours=1))
                    .sign(key, hashes.SHA256()))
        self.cert, self.other = issue(), issue()
        self.der = self.cert.public_bytes(ser.Encoding.DER)
        self.directories = []

    def extract(self, data, code=0):
        def command(args, **kwargs):
            self.assertEqual([str(a) for a in args],
                             ['codesign', '--display', '--extract-certificates', str(self.app.resolve())])
            directory = Path(kwargs['cwd'])
            self.directories.append(directory)
            self.assertEqual(directory.parent, self.tmp)
            self.assertFalse(list(directory.iterdir()))
            if data is not None:
                (directory/'codesign0').write_bytes(data)
            # The expected cert elsewhere in the chain cannot substitute for the signer.
            (directory/'codesign1').write_bytes(self.der)
            return subprocess.CompletedProcess(args, code, b'private-output', b'private-diagnostic')
        with patch('distribute.subprocess.run', side_effect=command):
            try:
                verify_signing_leaf(self.tmp, self.app, self.cert)
            finally:
                self.assertFalse(any(p.exists() for p in self.directories))

    def test_isolated_der_and_cleanup(self):
        self.extract(self.der)
        self.extract(self.der)
        self.assertEqual(len(set(self.directories)), 2)

    def test_reject_invalid_or_missing_leaf(self):
        for data in (None, b'', b'invalid', self.cert.public_bytes(ser.Encoding.PEM), self.der + b'junk'):
            with self.subTest(kind='invalid output'), self.assertRaises(RuntimeError):
                self.extract(data)

    def test_wrong_leaf_same_public_key_is_rejected(self):
        with self.assertRaisesRegex(RuntimeError, 'Wrong signing leaf'):
            self.extract(self.other.public_bytes(ser.Encoding.DER))

    def test_bad_exit_rejects_even_matching_der(self):
        with self.assertRaisesRegex(RuntimeError, r'^Extract signing certificate failed \(exit 1\)$'):
            self.extract(self.der, code=1)


class KeychainChecks(unittest.TestCase):
    """Fault injection at the process boundary, without access to a user's keychains."""
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.tmp = Path(folder.name)
        self.chain = self.tmp/'build.keychain-db'
        self.source = self.tmp/'source'
        self.source.write_bytes(b'temporary fixture')
        self.uid = str(uuid.uuid4())
        self.target = self.tmp/'Library/Developer/Xcode/UserData/Provisioning Profiles'/(self.uid+'.mobileprovision')
        self.original = [str((self.tmp/'login keychain').as_posix())]
        self.search = self.original[:]
        self.events = []
        self.failures = {}
        self.missing = False
        self.deleted = False
        self.commands = []
        for obj in (patch('keychain.Path.home', return_value=self.tmp),
                    patch('keychain.subprocess.run', side_effect=self.security)):
            obj.start()
            self.addCleanup(obj.stop)

    def security(self, command, **options):
        _, op, *args = command
        self.commands.append(op)
        if op == 'list-keychains' and '-s' in args:
            self.search = args[args.index('-s')+1:]
            op = 'restore' if self.search == self.original else 'register'
        if op in self.failures:
            return subprocess.CompletedProcess([], self.failures[op], b'private-output',
                                               b'MAC verification failed: do-not-log')
        data = b''
        if op == 'list-keychains':
            data = '\n'.join(json.dumps(p) for p in self.search).encode()
        if op == 'find-identity' and not self.missing:
            if args[:3] == ['-v','-p','codesigning']:
                data = b'  1) '+b'A'*40+b' "Synthetic fixture"'
        if op == 'delete-keychain':
            self.deleted = args == [str(self.chain)]
        if op == 'import' and '-A' in args:
            raise RuntimeError('Unexpected broad access')
        return subprocess.CompletedProcess([], 0, data, b'')

    def open(self):
        return signing_chain(self.tmp, b'fixture', 'private-password', 'A'*40, self.events,
                             profile=(self.source, self.uid))

    def test_scope_and_restoration(self):
        with self.open():
            self.assertEqual(self.target.read_bytes(), self.source.read_bytes())
            self.assertEqual(self.search, [str(self.chain), *self.original])
            self.assertFalse(list(self.tmp.glob('*.p12')))
        self.assertFalse(self.target.exists())
        self.assertEqual(self.search, self.original)
        self.assertTrue(self.deleted)
        self.assertTrue(all(e['success'] for e in self.events))

    def test_import_and_cleanup_failures_are_independent(self):
        self.failures = {'import':1, 'restore':2, 'delete-keychain':3}
        with self.assertRaisesRegex(KeychainFailure, '^import-distribution-p12$'):
            with self.open():
                self.fail('import should stop')
        failed = [(e['stage'], e['exit_code']) for e in self.events if not e['success']]
        self.assertEqual(failed, [('import-distribution-p12', 1), ('restore-original-keychains', 2),
                                  ('delete-temporary-keychain', 3)])
        self.assertEqual(self.events[4]['error'], 'pkcs12-mac-verification')
        self.assertFalse(list(self.tmp.glob('*.p12')))
        self.assertNotIn('set-key-partition-list', self.commands)
        self.assertNotRegex(json.dumps(self.events), 'private-output|do-not-log|private-password|keychain-db')
        self.assertTrue(all(set(e) <= {'stage','success','exit_code','error'} for e in self.events))

    def test_missing_identity(self):
        self.missing = True
        with self.assertRaisesRegex(KeychainFailure, '^verify-codesigning-identity$'):
            with self.open():
                self.fail('missing identity should stop')
        self.assertTrue(self.deleted)
        self.assertEqual(self.original, self.search)
        self.assertFalse(self.target.exists())

    def test_cleanup_blocks_upload_even_after_success(self):
        self.failures['restore'] = 9
        with self.assertRaisesRegex(KeychainFailure, '^restore-original-keychains$'):
            with self.open():
                pass
        self.assertTrue(self.deleted)

    def test_archive_failure_survives_cleanup_failure(self):
        self.failures['delete-keychain'] = 1
        with self.assertRaisesRegex(RuntimeError, '^archive failed$'):
            with self.open():
                raise RuntimeError('archive failed')
        self.assertEqual(self.events[-1]['stage'], 'delete-temporary-keychain')
        self.assertFalse(self.events[-1]['success'])
        self.assertFalse(self.target.exists())

    def test_never_replace_profile_or_delete_existing_keychain(self):
        self.target.parent.mkdir(parents=True)
        self.target.write_bytes(b'existing')
        with self.assertRaisesRegex(KeychainFailure, '^install-provisioning-profile$'):
            with self.open():
                self.fail('profile conflict should stop')
        self.assertEqual(self.target.read_bytes(), b'existing')
        self.assertTrue(self.deleted)
        self.chain.touch()
        self.commands.clear()
        with self.assertRaisesRegex(KeychainFailure, '^create-temporary-keychain$'):
            with self.open():
                self.fail('existing keychain should stop')
        self.assertEqual(self.commands, ['list-keychains'])


class InternalBetaChecks(unittest.TestCase):
    def setUp(self):
        self.client = Connect.__new__(Connect)
        self.client.config = CONFIG
        self.client.app = 'apps/'+CONFIG['app_id']
        self.events = {}
        self.client.prior_release = lambda: 'old'
        self.client.target = 8
        self.client.release = lambda number: 'new' if number==8 else 'old'
        self.client.get = lambda url: {'data':{'attributes':{'internalBuildState':'IN_BETA_TESTING'}}}
        self.groups = [{'id':'ext','attributes':{'isInternalGroup':False}},
                       {'id':'int','attributes':{'isInternalGroup':True,'hasAccessToAllBuilds':False}}]
        self.assigned = [{'id':'old'}]
        self.testers = [{'id':'fixture'}]
        self.writes = []
        self.locales = {'tr':{'id':'tr','attributes':{'locale':'tr','whatsNew':'old text'}}}
        self.client.list = self.rows

    def rows(self, route, params):
        return iter({self.client.app+'/betaGroups': self.groups,
            self.client.app+'/inAppPurchasesV2': [],
            'betaGroups/int/relationships/builds': self.assigned,
            'betaGroups/int/relationships/betaTesters':self.testers,
            'builds/new/betaBuildLocalizations':list(self.locales.values())}[route])

    def write(self, client, method, route, data):
        self.writes.append((method,route))
        if route=='betaGroups/int/relationships/builds':
            self.assertEqual(data,[{'type':'builds','id':'new'}])
            self.assigned.extend(data)
        elif method=='POST':
            self.assertEqual(data['relationships']['build']['data']['id'],'new')
            self.assertIn(data['attributes']['locale'], ('tr', 'en-US'))
            self.locales[data['attributes']['locale']]=data
        else:
            self.assertEqual(route,'betaBuildLocalizations/tr')
            self.locales['tr']['attributes'].update(data['attributes'])

    def run_beta(self):
        with patch.object(beta_api,'write',side_effect=self.write), patch('internal_beta.time.sleep'):
            beta_api.configure(self.client,8,'new','old','fixture.product',self.events.update)

    def test_manual_internal_and_bilingual_update(self):
        self.run_beta()
        self.assertTrue(self.events['internal_access_verified'])
        self.assertEqual(self.events['supporter_product'],'MISSING')
        self.assertEqual(self.events['what_to_test'],['tr','en-US'])
        self.assertEqual(len(self.writes),3)
        self.run_beta()
        self.assertEqual(len(self.writes),3)

    def test_empty_build_uses_apple_beta_locales(self):
        # App Store Connect BetaBuildLocalization uses tr, unlike an OS locale.
        self.locales.clear()
        with patch.object(beta_api, 'write', side_effect=self.write):
            beta_api.what_to_test(self.client, 'new', self.events.update)
            self.assertEqual(set(self.locales), {'tr', 'en-US'})
            self.assertEqual(len(self.writes), 2)
            beta_api.what_to_test(self.client, 'new', self.events.update)
            self.assertEqual(len(self.writes), 2)

    def test_target_and_group_before_upload(self):
        from preflight import inspect
        self.client.config = CONFIG
        self.client.pending_transfers = 0
        self.client.store_version = lambda:'PREPARE_FOR_SUBMISSION'
        from verify import ROOT
        items = json.loads((ROOT/'data/store_catalog.json').read_text())['consumables']
        catalog = [dict(attributes=dict(productId=i['id'],inAppPurchaseType='CONSUMABLE',state='READY_TO_SUBMIT')) for i in items]
        catalog.append(dict(attributes=dict(productId='com.ilkerakbal.punchfactory.remove_ads',
                         inAppPurchaseType='NON_CONSUMABLE',state='READY_TO_SUBMIT')))
        self.client.list = lambda route, params: iter(catalog) if route.endswith('inAppPurchasesV2') else self.rows(route,params)
        for candidate in (3,4,5,6,7,8,9):
            with patch.object(self.client,'inspect_target',return_value=candidate):
                if candidate==8:
                    self.assertEqual(inspect(self.client,self.events.update),('old','betaGroups/int/relationships/'))
                    self.assertTrue(self.events['eligible'])
                else:
                    with self.assertRaises(RuntimeError):
                        inspect(self.client,self.events.update)
                    self.assertFalse(self.events['eligible'])
        self.assigned.clear()
        with patch.object(self.client,'inspect_target',return_value=8), self.assertRaises(RuntimeError):
            inspect(self.client,self.events.update)
        self.assertFalse(self.writes)

    def test_exclude_previous_and_unexpected_builds(self):
        for number in (1,2,3,4,5,6,7,9):
            with self.assertRaises(ValueError):
                beta_api.configure(self.client,number,'new','old','sku',self.events.update)
        with patch.object(self.client,'release',return_value='other'), self.assertRaises(RuntimeError):
            self.run_beta()
        self.assertFalse(self.writes)

    def test_auto_without_explicit_access_is_not_success(self):
        self.groups[1]['attributes']['hasAccessToAllBuilds']=True
        with self.assertRaises(RuntimeError):
            self.run_beta()
        self.assertFalse(self.events['internal_access_verified'])

    def test_auto_does_not_change_group(self):
        self.assigned.append({'id':'new'})
        self.groups[1]['attributes']['hasAccessToAllBuilds']=True
        self.run_beta()
        self.assertEqual(len(self.writes),2)
        self.assertTrue(self.events['automatic_distribution'])

    def test_no_group_or_tester_is_not_access(self):
        self.testers=[]
        with self.assertRaises(RuntimeError):
            self.run_beta()
        self.assertFalse(self.events['internal_access_verified'])
        self.groups=[]
        with self.assertRaises(RuntimeError):
            self.run_beta()
        self.assertEqual(self.events['internal_groups'],0)

    def test_protect_build_one(self):
        with self.assertRaises(ValueError):
            beta_api.configure(self.client,1,'old','old','sku',self.events.update)
        with self.assertRaises(ValueError):
            beta_api.configure(self.client,2,'other','old','sku',self.events.update)
        self.assertFalse(self.writes)

    def test_ambiguous_internal_does_not_post(self):
        self.groups.append(self.groups[1])
        with self.assertRaises(RuntimeError):
            self.run_beta()
        self.assertFalse(any('relationships/builds' in path for _,path in self.writes))


if __name__ == '__main__':
    unittest.main(verbosity=2)
