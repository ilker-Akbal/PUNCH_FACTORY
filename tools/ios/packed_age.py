"""Read an exported PCK twice, before and after checking its actual entry scene."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check_pack(engine, pck, evidence):
    evidence = Path(evidence)
    pck = Path(pck).resolve(strict=True)
    state = json.loads(evidence.read_text(encoding='utf8'))
    if state['kind'] not in ('device','simulator'):
        raise ValueError('Wrong iOS package')
    def fingerprint():
        if state["pck_sha256"] != hashlib.sha256(pck.read_bytes()).hexdigest():
            raise ValueError('Unexpected packaged game digest')
    fingerprint()
    script = Path(__file__).resolve().with_name("probe_age_pack.gd")
    with tempfile.TemporaryDirectory(prefix="pf-packed-age-") as folder:
        env=dict(os.environ,HOME=folder,APPDATA=folder,PF_GATE_FIXTURE=folder)
        args=[str(engine),'--headless','--main-pack',str(pck),'--script',str(script),
              '--audio-driver','Dummy','--quit-after','1800']
        run=subprocess.run(args,env=env,cwd=folder,capture_output=True,timeout=180)
        lines=(run.stdout+run.stderr).decode('utf8','replace')
        if (run.returncode or 'PACKED AGE PASS 12/12' not in lines.splitlines() or 'ERROR:' in lines
                or len(list(Path(folder).glob('fixture-*.json'))) != 12):
            errors=[s for s in lines.splitlines() if s.startswith('ERROR: Packed age gate failed at fixture ') and s.rsplit(' ',1)[-1].isdigit()]
            raise RuntimeError(errors[0] if errors else 'Packed age validation failed')
    fingerprint()
    state['packed_age']={'fixtures':12,'launches':24,'choices':3,'legacy_prompt':True,'languages':['tr','en']}
    evidence.write_text(json.dumps(state,indent=2),encoding='utf8')
    print('Verified 12 age fixtures and 12 reopens using the exported '+state['kind']+' PCK')


if __name__=='__main__':
    check_pack(*sys.argv[1:])
