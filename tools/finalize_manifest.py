from pathlib import Path
import hashlib,json
ROOT=Path(__file__).resolve().parents[1]
paths=['build/windows/PunchFactory.exe','build/windows/PunchFactory.pck','build/PunchFactory-Windows-x64-0.6.0.zip','build/android/PunchFactory-debug.apk','build/android/PunchFactory-perf.apk']
manifest={'version':'0.6.0','engine':'4.7.2.stable.official.ed1daf0bf','target':'All','save_schema':4,'android_version_code':6,'performance_export':'release; development test key','files':[]}
for relative in paths:
 p=ROOT/relative;data=p.read_bytes()
 manifest['files'].append({'Path':str(p),'Bytes':len(data),'SHA256':hashlib.sha256(data).hexdigest().upper()})
(ROOT/'build/package-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
print('Final manifest recorded',len(paths),'real package hashes')
