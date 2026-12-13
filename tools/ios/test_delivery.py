"""Offline checks. These use ephemeral synthetic inputs and never contact Apple."""
import base64
import datetime as dt
import json
import os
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

from connect import API, Connect, next_number
from distribute import CONFIG, BUNDLE, TEAM, validate_identity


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
               'get-task-allow': False, 'beta-reports-active': True}
        profile = dict(ExpirationDate=now+dt.timedelta(hours=1), TeamIdentifier=[TEAM], Entitlements=ent,
                       DeveloperCertificates=[cert.public_bytes(ser.Encoding.DER)], Platform=['iOS'], UUID=str(uuid.uuid4()))
        self.assertEqual(validate_identity(profile, p12, pwd), cert.fingerprint(hashes.SHA1()).hex().upper())
        with self.assertRaises(ValueError):
            validate_identity(profile, p12, pwd + 'wrong')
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
        self.assertEqual(next_number(['7', '16.1.2', '11']), 17)
        with self.assertRaises(ValueError):
            next_number(['2a'])

    def test_existing_app_and_pages(self):
        client = Connect.__new__(Connect)
        client.config = CONFIG
        client.app = 'apps/'+CONFIG['app_id']
        attrs = dict(bundleId=BUNDLE, sku=CONFIG['sku'], primaryLocale='tr-TR')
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

    def test_processing(self):
        client = Connect.__new__(Connect)
        client.config = CONFIG
        client.app = 'apps/'+CONFIG['app_id']
        def builds(status):
            return [dict(id='dummy',attributes=dict(processingState=status,version='5'))]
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


if __name__ == '__main__':
    unittest.main(verbosity=2)
