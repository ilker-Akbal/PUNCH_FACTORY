"""Runs the existing Godot gates without PowerShell stderr promotion."""
from pathlib import Path
import subprocess, sys
ROOT=Path(__file__).resolve().parents[1]
GODOT=Path(r'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe')
tests=sys.argv[1:] or ['core','content','solver','save','economy','transactions','input','hint_ui','phase3_ui','factory_ui','mode_content','modes','rush_clock','phase4_persistence','phase4_ui','presentation','game_text','menu_text','audio','phase6_content','phase6_progress','phase6_ui']
for name in tests:
    script=ROOT/'tools'/('validate_'+name+'.gd')
    log=ROOT/'build/logs'/('validate_'+name+'.log')
    with log.open('wb') as stream:
        result=subprocess.run([str(GODOT),'--headless','--audio-driver','Dummy','--path',str(ROOT),'--script',str(script),'--quit-after','20000'],stdout=stream,stderr=subprocess.STDOUT,timeout=240)
    output=log.read_text(encoding='utf-8',errors='replace')
    failed=result.returncode or any(x in output for x in ['SCRIPT ERROR','Parse Error','Failed to load script','FAIL:','ERROR:'])
    print(name,'FAIL' if failed else 'PASS',flush=True)
    if failed:
        print(output[-12000:]);sys.exit(1)
