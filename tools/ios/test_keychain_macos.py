"""Disposable macOS integration test. Run only on a GitHub-hosted Intel Mac without secrets."""
import datetime as dt
import json
import os
from pathlib import Path
import platform
import secrets
import sys
import tempfile

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

from keychain import KeychainFailure, search_list, signing_chain, wrap_for_import


def fixture():
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    now = dt.datetime.now(dt.timezone.utc)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'Punch Factory ephemeral test')])
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
            .serial_number(x509.random_serial_number()).public_key(key.public_key())
            .not_valid_before(now-dt.timedelta(hours=1)).not_valid_after(now+dt.timedelta(hours=1))
            .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
            .sign(key, hashes.SHA256()))
    password = secrets.token_hex(32)
    data = pkcs12.serialize_key_and_certificates(b'Synthetic', key, cert, None,
                                                serialization.BestAvailableEncryption(password.encode()))
    return data, password, cert.fingerprint(hashes.SHA1()).hex().upper()


def exercise(data, password, fingerprint, expected=None):
    events = []
    before = search_list()
    with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as tmp:
        try:
            with signing_chain(Path(tmp), data, password, fingerprint, events, synthetic=True):
                if expected is not None:
                    raise RuntimeError('Expected rejection did not occur')
        except KeychainFailure as error:
            if str(error) != expected:
                raise
        finally:
            for event in events:
                print(json.dumps(event), flush=True)
        failed = [e['stage'] for e in events if not e['success']]
        if failed != ([expected] if expected else []):
            raise RuntimeError('Unexpected integration or cleanup failure')
        if search_list() != before or any(Path(tmp).iterdir()):
            raise RuntimeError('Keychain cleanup not confirmed')


def main():
    if (sys.platform != 'darwin' or platform.machine() != 'x86_64' or
            os.getenv('GITHUB_ACTIONS') != 'true' or os.getenv('RUNNER_ENVIRONMENT') != 'github-hosted'
            or any(k.startswith(('ASC_', 'IOS_DISTRIBUTION_', 'IOS_APPSTORE_')) for k in os.environ)):
        raise RuntimeError('Expected an isolated Intel macOS runner without signing inputs')
    os.umask(0o077)
    data, password, fingerprint = fixture()
    data, password = wrap_for_import(data, password)
    exercise(data, password, fingerprint)
    exercise(data, secrets.token_hex(32), fingerprint, 'import-distribution-p12')
    exercise(b'invalid test container', password, fingerprint, 'import-distribution-p12')
    exercise(data, password, '0'*40, 'verify-codesigning-identity')
    print('Synthetic Keychain integration passed', flush=True)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('Synthetic Keychain integration failed:', type(error).__name__, flush=True)
        sys.exit(1)
