"""Loopback service. Run from the project root with server requirements.
No hosted endpoint. No account registration, sandbox bypass or sample credentials.
"""
import os
import json
import sys
import tempfile
import subprocess
from pathlib import Path
from ledger import Book, BUNDLE, check, OFFERS
from adapters import PROJECT, Apple, Play, FirebaseIdentity, GoogleSSV
from api import application

ROOT=Path(__file__).resolve().parents[1]

class Rules:
    def __init__(self,engine,private):
        self.engine=engine
        self.private=private

    def verify_snapshot(self,uid,state):
        check(isinstance(state,dict) and set(state)=={"board","settings","completed"},"snapshot")
        ids=state["completed"]
        check(isinstance(ids,list) and len(ids)<=300 and all(type(n) is int and n==i+1 for i,n in enumerate(ids)),"order")
        check(isinstance(state["settings"],dict) and isinstance(state["board"],dict),"shape")
        # Use the exact canonical game rules for legal replay. Input never contains
        # a receipt, credential, balances or player identifiers. No shell or save file.
        blob=json.dumps(state,allow_nan=False,separators=(',',':')).encode()
        check(len(blob)<122880,"limit")
        with tempfile.TemporaryDirectory(dir=self.private) as folder:
            env=dict(os.environ,APPDATA=folder,LOCALAPPDATA=folder,XDG_DATA_HOME=folder,HOME=folder)
            file=Path(folder)/'snapshot.json'
            file.write_bytes(blob)
            result=subprocess.run([self.engine,'--headless','--disable-crash-handler','--path',str(ROOT),
                                   '--script',str(ROOT/'server/validate_snapshot.gd'),'--',str(file)],
                                   timeout=12,env=env,cwd=ROOT,capture_output=True)
            check(result.returncode==0 and b'PF_SNAPSHOT_VALID' in result.stdout and
                  b'ERROR:' not in result.stderr+result.stdout,"invalid_game_state")
        return state

    def never_presented(self,ticket):
        return False  # Cannot be inferred from the device closing or a timeout.

def external(key,folder=False):
    file=Path(os.environ[key]).resolve(strict=True)
    check(ROOT not in file.parents and ROOT!=file and (file.is_dir() if folder else file.is_file()),"private_path")
    return file

def configured():
    import firebase_admin
    from firebase_admin import credentials
    sys.path.insert(0,str(ROOT/'tools'))
    from service_config import release_layout
    scope=os.environ['PF_STORE_SCOPE']
    check(scope in ['Sandbox','PlayTest'],'local_service_test_only')
    private=external('PF_PRIVATE_DIR',True)
    cred=credentials.Certificate(str(external("PF_FIREBASE_ADMIN")))
    check(cred.project_id==PROJECT and 'FIREBASE_AUTH_EMULATOR_HOST' not in os.environ,"project")
    identity=FirebaseIdentity(firebase_admin.initialize_app(cred,{"projectId":PROJECT}))
    units=release_layout(json.loads(external('PF_APPROVED_MAP').read_text('utf8')),BUNDLE)
    units={p:{k:v[k] for k in OFFERS} for p,v in units.items()}
    if scope=='Sandbox':
        keys=[p.read_bytes() for p in external("PF_APPLE_ROOTS",True).glob("*.cer")]
        check(keys,"missing_roots")
        stores={'ios':Apple(keys,external("PF_IAP_PRIVATE_KEY").read_bytes(),
                           os.environ["PF_IAP_KEY_ID"],os.environ["PF_IAP_ISSUER"],True)}
    else:
        from google.oauth2.service_account import Credentials
        stores={'android':Play(Credentials.from_service_account_file(str(external("PF_PLAY_CREDENTIALS")),
                                  scopes=['https://www.googleapis.com/auth/androidpublisher']))}
    database=private/(scope+'.sqlite')
    check(not database.is_symlink(),"database")
    return application(database,identity,stores,GoogleSSV(),units,scope,game=Rules(os.environ['PF_GODOT'],private))

if __name__=='__main__':
    import uvicorn
    try:app=configured()
    except Exception:raise SystemExit("Service disabled. Verify private operator settings.") from None
    uvicorn.run(app,host='127.0.0.1',port=8752,access_log=False,log_level='warning',proxy_headers=False)
