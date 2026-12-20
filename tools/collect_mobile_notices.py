"""Collect only artifacts resolved by this project, not unrelated Gradle cache contents."""
from pathlib import Path
import argparse,hashlib,json,zipfile,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument('--inventory-dir',type=Path,default=ROOT/'build/test-results')
report=parser.parse_args().inventory_dir.resolve()
assert report.is_relative_to((ROOT/'build').resolve())
rows=json.loads((report/'android-sdk-inventory.json').read_text())
assert {'billing','play-services-ads','user-messaging-platform','firebase-auth','credentials','credentials-play-services-auth','googleid'} <= {r['name'] for r in rows}
out=['PUNCH FACTORY 1.0.0 — MOBILE DEPENDENCY NOTICES','Android: Billing 9.2.1, Google Mobile Ads 25.5.0, UMP 4.0.0, Firebase Auth 24.0.1, AndroidX Credentials 1.5.0, Google ID 1.1.1.','Google SDK usage terms: https://developers.google.com/terms and https://developer.android.com/studio/terms','iOS: StoreKit 2, AuthenticationServices, Firebase Auth 13.3.0, Google Sign-In 10.1.0, Google Mobile Ads 13.13.0 and UMP 3.1.0.', 'Firebase and Google Sign-In: https://github.com/firebase/firebase-ios-sdk and https://github.com/google/GoogleSignIn-iOS (Apache-2.0).', 'StoreKit bridge based on godot-storekit2 v0.2. See MIT terms below.', (ROOT/'native/ios/LICENSE').read_text(encoding='utf8'), 'Android resolved components and upstream license declarations follow.\n']
inventory=[]
seen=set()
# Optional local copy of upstream POM license entries for coordinates where
# Gradle reused the AAR/JAR but no longer retains its metadata.
fallback=report/'pom-licenses.json'
extra=json.loads(fallback.read_text(encoding='utf8')) if fallback.is_file() else {}
for row in rows:
 artifact=Path(row['file']);directory=artifact.parent.parent
 assert hashlib.sha256(artifact.read_bytes()).hexdigest()==row['sha256']
 coordinate=':'.join(row[k] for k in ('group','name','version'))
 if (coordinate,row['sha256']) in seen:continue
 seen.add((coordinate,row['sha256']))
 licenses=[];notices=[]
 for pom in directory.glob('*/*.pom'):
  try:
   root=ET.parse(pom).getroot();ns={'m':'http://maven.apache.org/POM/4.0.0'}
   for item in root.findall('m:licenses/m:license',ns):licenses.append({c.tag.split('}')[-1]:c.text for c in item})
  except ET.ParseError:pass
 if artifact.suffix in ['.jar','.aar']:
  with zipfile.ZipFile(artifact) as z:
   for name in z.namelist():
    if 'license' in name.lower() or 'notice' in name.lower():
     if not name.endswith('/') and z.getinfo(name).file_size<200000:
      try:notices.append((name,z.read(name).decode('utf-8')))
      except UnicodeDecodeError:pass
 if not licenses:licenses=extra.get(coordinate,[])
 out.append('\n=== '+':'.join(row[k] for k in ['group','name','version'])+' ===')
 out.extend(json.dumps(x,ensure_ascii=False) for x in licenses)
 out.extend(name+'\n'+text for name,text in notices)
 if not licenses and not notices:out.append('No embedded license text/POM license declaration found in cached artifact; see publisher SDK terms above.')
 inventory.append({**row,'pom_licenses':licenses,'embedded_notices':[x[0] for x in notices]})
# Preserve all notices, normalise line endings and trailing whitespace in the text asset.
body='\n'.join(line.rstrip() for line in '\n'.join(out).splitlines()).rstrip()+'\n'
(ROOT/'assets/MOBILE_NOTICES.txt').write_text(body,encoding='utf-8',newline='\n')
(report/'mobile-licenses.json').write_text(json.dumps(inventory,indent=2),encoding='utf-8')
print('Collected declarations for',len(inventory),'unique artifacts from',len(rows),'resolutions')
