"""Run real Godot validations, preserving stderr warnings without treating them as exit failures."""
from pathlib import Path
import subprocess,sys,json,re,os,shutil
ROOT=Path(__file__).resolve().parents[1]
shared=ROOT.parent/'Godot'/'Godot_v4.7.2-stable_win64.exe'
GODOT=os.environ.get('PF_GODOT') or (str(shared) if shared.is_file() else shutil.which('godot'))
if not GODOT:raise SystemExit('Set PF_GODOT to the Godot 4.7.2 executable')
tests=['core','content','solver','save','economy','transactions','input','hint_ui','phase3_ui','factory_ui','mode_content','modes','rush_clock','phase4_persistence','phase4_ui','presentation','game_text','menu_text','audio','phase6_content','phase6_progress','phase6_ui','commerce','commerce_ui','assists','assist_ui']
tests.extend(['cut_audio','workshop','packs','build4','b5_input','track','world5','example','city','city_actions','release52','adpolicy','sandbox'])
if len(sys.argv)>1: tests=sys.argv[1:]
results=[]
for name in ['import']+tests:
    cmd=[GODOT,'--headless','--audio-driver','Dummy','--path',str(ROOT)]
    cmd+=['--editor','--import','--quit'] if name=='import' else ['--script',str(ROOT/'tools'/f'validate_{name}.gd')]
    run=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=240)
    text=run.stdout.decode('utf-8',errors='replace')
    (ROOT/'build/logs'/f'phase7-{name}.log').write_text(text,encoding='utf-8')
    errors=re.findall(r'^.*(?:SCRIPT ERROR|Parse Error|Failed to load script|^FAIL[: ]).*$',text,re.M)
    ok=run.returncode==0 and not errors
    results.append({'test':name,'exit_code':run.returncode,'pass':ok,'errors':errors,'log':f'build/logs/phase7-{name}.log'})
    print(name,'PASS' if ok else 'FAIL',flush=True)
    if not ok: print(text[-4000:],flush=True)
(ROOT/'build/test-results/headless-rc.json').write_text(json.dumps(results,indent=2),encoding='utf-8')
sys.exit(0 if all(x['pass'] for x in results) else 1)
