from pathlib import Path
import subprocess,sys
ROOT=Path(__file__).resolve().parents[1]
matrix=[(1080,2400,360,'tr','B'),(720,1280,240,'en','B'),(1536,2048,320,'tr','A'),(1536,2048,320,'en','A')]
for w,h,dpi,lang,profile in matrix:
 tag=f'{w}x{h}-{dpi}-{lang}-{profile}'
 print('START',tag,flush=True)
 with (ROOT/'build/logs'/f'rc-native-ui-{tag}.log').open('w',encoding='utf-8') as log:
  result=subprocess.run([sys.executable,str(ROOT/'tools/validate_android_rc.py'),'--mode','ui','--width',str(w),'--height',str(h),'--dpi',str(dpi),'--language',lang,'--profile',profile],stdout=log,stderr=subprocess.STDOUT)
 if result.returncode:raise SystemExit('FAILED '+tag)
 print('PASS',tag,flush=True)
