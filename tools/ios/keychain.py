"""Task-owned macOS signing keychain. No command arguments or diagnostics leave this module."""
from contextlib import contextmanager
import os
from pathlib import Path
import re
import secrets
import shlex
import subprocess
import tempfile

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.serialization import pkcs12


class KeychainFailure(RuntimeError):
    """Only a fixed stage identifier may reach the top-level delivery error handler."""


def wrap_for_import(source, password):
    """Rewrap only the verified pair for macOS 15 security. Never persist this as the source P12."""
    key, cert, _ = pkcs12.load_key_and_certificates(source, password.encode())
    if key is None or cert is None or key.public_key().public_numbers() != cert.public_key().public_numbers():
        raise ValueError('Invalid import identity')
    # The Intel runner rejected both PBES2 and SHA-256 MACs in a controlled test.
    # This compatibility encoding is confined to a one-use, randomly protected transfer.
    one_time = secrets.token_hex(32)
    scheme = (serialization.PrivateFormat.PKCS12.encryption_builder().kdf_rounds(50000)
              .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC)
              .hmac_hash(hashes.SHA1()).build(one_time.encode()))
    data = pkcs12.serialize_key_and_certificates(b'Punch Factory', key, cert, None, scheme)
    imported_key, imported_cert, _ = pkcs12.load_key_and_certificates(data, one_time.encode())
    if imported_cert != cert or imported_key.public_key().public_numbers() != key.public_key().public_numbers():
        raise ValueError('Import identity changed')
    return data, one_time


class _Failure(Exception):
    def __init__(self, category, code=None):
        self.category, self.code = category, code


def _classify(stderr):
    message = stderr.lower()
    for needle, category in (
        (b'mac verification failed', 'pkcs12-mac-verification'),
        (b'passphrase', 'passphrase-rejected'),
        (b'user interaction is not allowed', 'interaction-required'),
        (b'already exists', 'already-exists'),
        (b'could not be found', 'item-not-found'),
        (b'unknown format', 'unknown-format'),
        (b'invalid format', 'invalid-format'),
        (b'invalid argument', 'invalid-argument'),
        (b'authorization', 'authorization-denied'),
        (b'usage:', 'invalid-invocation'),
    ):
        if needle in message:
            return category
    return 'security-command-failed'


def security(*args):
    p = subprocess.run(['/usr/bin/security', *args], stdin=subprocess.DEVNULL,
                       capture_output=True, timeout=90)
    if p.returncode:
        raise _Failure(_classify(p.stderr), p.returncode)
    return p.stdout


@contextmanager
def stage(events, name):
    event = dict(stage=name, success=False, exit_code=None)
    events.append(event)
    try:
        yield
    except _Failure as error:
        event.update(error=error.category, exit_code=error.code)
    except subprocess.TimeoutExpired:
        event['error'] = 'timeout'
    except FileExistsError:
        event['error'] = 'already-exists'
    except PermissionError:
        event['error'] = 'permission-denied'
    except OSError:
        event['error'] = 'os-error'
    except Exception:
        event['error'] = 'unexpected-failure'
    else:
        event.update(success=True, exit_code=0)
        return
    raise KeychainFailure(name) from None


def search_list():
    paths = shlex.split(security('list-keychains', '-d', 'user').decode())
    if not paths or not all(os.path.isabs(path) for path in paths):
        raise _Failure('invalid-search-list', 0)
    return paths


def set_search_list(paths):
    security('list-keychains', '-d', 'user', '-s', *paths)
    if search_list() != paths:
        raise _Failure('search-list-mismatch', 0)


def verify_identity(chain, fingerprint, *, synthetic):
    # Untrusted synthetic certificates can prove pairing, never distribution trust.
    policy = ('-p', 'basic') if synthetic else ('-v', '-p', 'codesigning')
    identities = security('find-identity', *policy, chain)
    hashes = re.findall(rb'(?m)^\s*\d+\)\s+([A-Fa-f0-9]{40})\s+', identities)
    if fingerprint.encode() not in [h.upper() for h in hashes]:
        raise _Failure('expected-identity-not-found', 0)


@contextmanager
def signing_chain(tmp, payload, password, fingerprint, events, *, profile=None, synthetic=False):
    """Use a new private directory. Keep failures from cleanup separate from the primary error."""
    chain = str(tmp / 'build.keychain-db')
    secret = secrets.token_hex(32)
    with stage(events, 'list-original-keychains'):
        previous = search_list()
    created = False
    installed = None
    primary = False
    cleanup_errors = []

    def cleanup(name, operation):
        try:
            with stage(events, name):
                operation()
        except KeychainFailure as error:
            cleanup_errors.append(error)

    def remove_profile():
        current = installed.lstat()
        if (current.st_dev, current.st_ino) != owner:
            raise _Failure('profile-replaced')
        installed.unlink()

    try:
        with stage(events, 'create-temporary-keychain'):
            if os.path.lexists(chain) or chain in previous:
                raise _Failure('already-exists')
            security('create-keychain', '-p', secret, chain)
            created = True
        with stage(events, 'configure-keychain'):
            security('set-keychain-settings', '-lut', '3600', chain)
        with stage(events, 'unlock-keychain'):
            security('unlock-keychain', '-p', secret, chain)
        transfer = None
        try:
            with stage(events, 'import-distribution-p12'):
                fd, transfer = tempfile.mkstemp(suffix='.p12', dir=tmp)
                with os.fdopen(fd, 'wb') as stream:
                    stream.write(payload)
                security('import', transfer, '-k', chain, '-P', password,
                         '-T', '/usr/bin/codesign', '-T', '/usr/bin/security')
        finally:
            if transfer is not None:
                cleanup('remove-import-copy', lambda: os.unlink(transfer))
        if cleanup_errors:
            raise cleanup_errors[0]
        with stage(events, 'configure-key-partitions'):
            security('set-key-partition-list', '-S', 'apple-tool:,apple:,codesign:', '-s', '-k', secret, chain)
        with stage(events, 'register-keychain-search'):
            set_search_list([chain, *previous])
        with stage(events, 'verify-codesigning-identity'):
            verify_identity(chain, fingerprint, synthetic=synthetic)
        if not synthetic:
            with stage(events, 'install-provisioning-profile'):
                source, profile_id = profile
                if not re.fullmatch(r'[0-9A-Fa-f-]{36}', profile_id):
                    raise _Failure('invalid-profile-id')
                directory = Path.home() / 'Library/Developer/Xcode/UserData/Provisioning Profiles'
                directory.mkdir(parents=True, exist_ok=True)
                path = directory / (profile_id + '.mobileprovision')
                data = source.read_bytes()
                with path.open('xb') as stream:
                    info = os.fstat(stream.fileno())
                    owner = (info.st_dev, info.st_ino)
                    installed = path
                    stream.write(data)
        yield
    except BaseException:
        primary = True
        raise
    finally:
        if installed is not None:
            cleanup('remove-provisioning-profile', remove_profile)
        if created:
            cleanup('restore-original-keychains', lambda: set_search_list(previous))
            cleanup('delete-temporary-keychain', lambda: security('delete-keychain', chain))
        if cleanup_errors and not primary:
            raise cleanup_errors[0]
