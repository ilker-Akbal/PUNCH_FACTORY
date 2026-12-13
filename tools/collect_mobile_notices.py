"""Collect only artifacts resolved by this project, not unrelated Gradle cache contents."""
from pathlib import Path
import json,zipfile,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
rows=json.loads((ROOT/'build/test-results/android-sdk-inventory.json').read_text())
out=['PUNCH FACTORY 1.0.0-rc1 — MOBILE DEPENDENCY NOTICES','Direct dependencies: Billing9.2.1, Google Mobile Ads25.5.0, UMP4.0.0.','Google SDK usage terms: https://developers.google.com/terms and https://developer.android.com/studio/terms','Resolved components and upstream license declarations follow. Full dependency hashes are in the package manifest.\n']
inventory=[]
for row in rows:
 artifact=Path(row['file']);directory=artifact.parent.parent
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
 out.append('\n=== '+':'.join(row[k] for k in ['group','name','version'])+' ===')
 out.extend(json.dumps(x,ensure_ascii=False) for x in licenses)
 out.extend(name+'\n'+text for name,text in notices)
 if not licenses and not notices:out.append('No embedded license text/POM license declaration found in cached artifact; see publisher SDK terms above.')
 inventory.append({**row,'pom_licenses':licenses,'embedded_notices':[x[0] for x in notices]})
(ROOT/'assets/MOBILE_NOTICES.txt').write_text('\n'.join(out)+'\n',encoding='utf-8')
(ROOT/'build/test-results/mobile-licenses.json').write_text(json.dumps(inventory,indent=2),encoding='utf-8')
print('Collected declarations for',len(rows),'resolved artifacts')
