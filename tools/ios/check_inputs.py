"""Read booleans, never signing material. An unsigned run is not an upload."""
import json
import os
from pathlib import Path

names = ('IOS_DISTRIBUTION_P12_BASE64', 'IOS_DISTRIBUTION_PASSWORD',
         'IOS_APPSTORE_PROFILE_BASE64', 'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY_BASE64', 'IOS_FIREBASE_PLIST_BASE64')
missing = [k for k in names if os.environ.get(k) != 'true']
status = 'SIGNING_BLOCKED' if missing else 'CONFIGURED_UNVERIFIED'
dest = Path('build/ios/evidence')
dest.mkdir(parents=True, exist_ok=True)
(dest/'signing-inputs.json').write_text(json.dumps(dict(status=status, missing=missing), indent=2))
if missing:
    print('::notice::TestFlight signing unavailable. Missing ' + ', '.join(missing))
else:
    print('Signing inputs present. Delivery status requires a separate Apple response.')
