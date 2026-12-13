"""Wait for standalone headless tool scripts and keep their engine logs isolated."""
import argparse,pathlib,subprocess,sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser();p.add_argument('script');p.add_argument('args',nargs=argparse.REMAINDER);args=p.parse_args()
script=ROOT/'tools'/(args.script.removesuffix('.gd')+'.gd')
if not script.is_file() or script.parent!=ROOT/'tools':raise SystemExit('Unknown tool script')
log=ROOT/'build/logs'/('phase6-'+script.stem+'.log')
engine_log=log.with_name(log.stem+'-engine.log')
extra=args.args[1:] if args.args[:1]==['--'] else args.args
command=[r'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe','--headless','--audio-driver','Dummy','--log-file',str(engine_log),'--path',str(ROOT),'--script','res://tools/'+script.name]
if extra:command+=['--']+extra
with log.open('wb') as stream:
    result=subprocess.run(command,stdout=stream,stderr=subprocess.STDOUT,timeout=600)
output=log.read_text(encoding='utf-8',errors='replace')
failed=result.returncode or any(error in output for error in ['SCRIPT ERROR','Parse Error','FAIL:','ERROR:'])
print(output[-12000:] if failed else output[-1800:])
sys.exit(1 if failed else 0)
