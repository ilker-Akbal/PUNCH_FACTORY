"""Optional CI app descriptor. Validate before writing, never print contents."""
import os, base64, plistlib, sys, hashlib, re
from pathlib import Path

# Identity-only fingerprint of the two matching Firebase iOS configurations.
# Refresh deliberately on OAuth rotation. No API key or client ID in source.
CLIENT_PIN = "6ea413f2b435ef2e9337ae5a293b0c6bd57922421efd3c1ed2c043778d50ea98"
FIELDS = frozenset("""CLIENT_ID REVERSED_CLIENT_ID ANDROID_CLIENT_ID API_KEY GCM_SENDER_ID
PLIST_VERSION BUNDLE_ID PROJECT_ID STORAGE_BUCKET IS_ADS_ENABLED IS_ANALYTICS_ENABLED
IS_APPINVITE_ENABLED IS_GCM_ENABLED IS_SIGNIN_ENABLED GOOGLE_APP_ID""".split())


def pin(data):
    return hashlib.sha256(('\n'.join(data[k] for k in ('GOOGLE_APP_ID','CLIENT_ID','REVERSED_CLIENT_ID'))).encode()).hexdigest()


def validate(blob, expected=CLIENT_PIN):
    data=plistlib.loads(blob)
    if (not isinstance(data,dict) or set(data)-FIELDS or
            any(type(v) not in (str,bool) for v in data.values())):
        raise ValueError("Unexpected descriptor structure")
    cid=data.get('CLIENT_ID','')
    good=(data.get('BUNDLE_ID')=='com.ilkerakbal.punchfactory'
          and data.get('PROJECT_ID')=='punch-factory' and str(data.get('GCM_SENDER_ID'))=='414480143028'
          and isinstance(cid,str) and re.fullmatch(r'414480143028-[a-z0-9]+\.apps\.googleusercontent\.com',cid)
          and data.get('IS_SIGNIN_ENABLED') is True and data.get('IS_ANALYTICS_ENABLED') is False
          and re.fullmatch(r'AIza[0-9A-Za-z_-]{35}',str(data.get('API_KEY','')))
          and data.get('REVERSED_CLIENT_ID')=='.'.join(reversed(cid.split('.')))
          and re.fullmatch('1:414480143028:ios:[0-9a-f]{12,40}',str(data.get('GOOGLE_APP_ID','')))
          and pin(data)==expected)
    if not good: raise ValueError('descriptor mismatch')

def main():
    data=os.environ.pop('IOS_FIREBASE_PLIST_BASE64','')
    if not data:
        if '--required' in sys.argv:
            raise SystemExit('iOS client unavailable. Distribution stopped.')
        print('No iOS client. Offline simulator validation only.')
        return
    try:
        blob=base64.b64decode(data,validate=True)
        validate(blob)
        p=Path(os.environ['RUNNER_TEMP'])/'PF52-client.plist'
        with os.fdopen(os.open(p,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),'wb') as stream:
            stream.write(blob)
        with open(os.environ['GITHUB_ENV'],'a',encoding='utf8') as env:
            env.write('PF_IOS_FIREBASE_PLIST='+str(p)+'\n')
    except Exception:
        raise SystemExit('Rejected iOS client descriptor.') from None
if __name__=='__main__':main()
