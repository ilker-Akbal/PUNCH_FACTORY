"""Sequential native UI matrix; run after the full1920 acceptance, never during export."""
import argparse,subprocess,sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
cases=[(1080,2400,360,'en','A',False),(1080,1920,360,'tr','B',False),(1080,1920,360,'en','B',False),(1080,2400,360,'tr','B',False),(1080,2400,360,'en','B',False),(720,1280,320,'tr','B',True),(1536,2048,320,'en','B',True)]
p=argparse.ArgumentParser();p.add_argument('--start-index',type=int,default=0);a=p.parse_args()
for w,h,d,lang,profile,layout_only in cases[a.start_index:]:
 tag=f'{w}x{h}-{d}dpi-{lang}-{profile}'
 log=ROOT/'build/logs'/f'phase6-native-{tag}.log'
 args=[sys.executable,str(ROOT/'tools/validate_android_phase6.py'),'--width',str(w),'--height',str(h),'--dpi',str(d),'--language',lang,'--profile',profile]
 if layout_only:args.append('--layout-only')
 print('START',tag,flush=True)
 with log.open('wb') as stream: result=subprocess.run(args,stdout=stream,stderr=subprocess.STDOUT)
 print('PASS' if result.returncode==0 else 'FAIL',tag,flush=True)
 if result.returncode: print(log.read_text(encoding='utf-8',errors='replace')[-5000:]);sys.exit(result.returncode)
