from pathlib import Path
import subprocess,sys
from validate_android import AndroidCheck,ROOT

c=AndroidCheck('emulator-5570',1920)
c.stop();c.adb('install','-r',ROOT/'build/android/PunchFactory-debug.apk')
matrix=[(1080,1920,360,'tr','B'),(1080,1920,360,'en','A'),(1080,1920,360,'en','B'),(1080,1920,360,'tr','A'),
        (1080,2400,360,'en','A'),(1080,2400,360,'en','B'),(1080,2400,360,'tr','A'),(1080,2400,360,'tr','B'),
        (720,1280,320,'tr','B'),(1536,2048,320,'en','B')]
for w,h,dpi,lang,profile in matrix:
    tag=f'{w}x{h}-{dpi}dpi-{lang}-{profile}'
    print('MATRIX_START',tag,flush=True)
    with (ROOT/'build/logs'/('phase5-native-'+tag+'.log')).open('wb') as output:
        result=subprocess.run([sys.executable,str(ROOT/'tools/validate_android_phase5.py'),'--width',str(w),'--height',str(h),'--dpi',str(dpi),'--language',lang,'--profile',profile],stdout=output,stderr=subprocess.STDOUT)
    if result.returncode: raise SystemExit('MATRIX_FAIL '+tag)
    print('MATRIX_PASS',tag,flush=True)
