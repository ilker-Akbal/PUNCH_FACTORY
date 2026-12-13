"""Production gate. It never creates accounts, registers products, uploads or signs with unknown keys."""
from pathlib import Path
import json,re,sys
root=Path(__file__).resolve().parents[1]
c=json.loads((root/'data/mobile_services.json').read_text(encoding='utf-8'))
missing=[]
if c.get('environment')!='production':missing.append('production configuration (current build uses official test ads)')
for key in ['android_admob_app_id','rewarded_unit','play_public_key','support_email','privacy_url','target_audience']:
 v=c.get(key,'')
 if not v or '3940256099942544' in v or v=='UNCONFIRMED':missing.append(key)
if c.get('privacy_url') and not c['privacy_url'].startswith('https://'):missing.append('HTTPS privacy URL')
if c.get('support_email') and not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+',c['support_email']):missing.append('valid support email')
result={'production_config_ready':not missing,'missing':missing,'does_not_certify':'store registration, signing ownership, sandbox behavior, legal disclosure approval or store acceptance'}
(root/'build/test-results/release-config.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print(json.dumps(result,indent=2));sys.exit(0 if not missing else 2)
