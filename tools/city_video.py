"""Local 1x edits from Android screenrecord. Lossless PNG frame grabs are kept separate."""
from pathlib import Path
import json, sys, hashlib, subprocess, os, math
import cv2
B=Path(__file__).resolve().parents[1]/'build/b51'
E=B/'android'/json.loads((B/'parity.json').read_text())['apk'][:10]
FF=next((B/'video-tools/imageio_ffmpeg/binaries').glob('ffmpeg*.exe'),os.getenv('FFMPEG','ffmpeg'))
def approved(prefix):
    for f in sorted(E.glob(prefix+'-*/checks.json'),reverse=True):
        if json.loads(f.read_text())['passed']:return f.parent
    raise RuntimeError('No approved recording: '+prefix)
def read_times(p):
    return dict(json.loads(p.with_name(p.stem+'-time.json').read_text()))
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
def ff(*args):
    subprocess.run([str(FF),'-hide_banner','-nostdin','-v','error',*map(str,args)],check=True,timeout=300,creationflags=subprocess.CREATE_NO_WINDOW)

def build():
    city=approved('movie')/'city.mp4'
    lessons=approved('lesson_movie')
    sources=[city,lessons/'level41.mp4',lessons/'level81.mp4']
    for p in sources:
        assert digest(p)==json.loads((p.parent/'checks.json').read_text())[p.stem]['sha256']
    t=read_times(city)
    # These timestamps come from the ADB click timeline, never substitute animation.
    segments=[(0,0,t['auto4']+0.7,'city, workshop, stands, second car, night, automatic opening')]
    for i in range(2,10):
        n=i*4
        start=t['tap'+str(n)]-.4
        if i==9:start=t['tap33']-.28
        end=(t['auto'+str(n)]-.14) if i!=9 else t['end']-.25
        segments.append((0,start,end,'world '+str(i)))
    for idx in [1,2]:
        segments.append((idx,.18,read_times(sources[idx])['end']-.3,sources[idx].stem))
    args=[]
    for p in sources:args+=['-i',p]
    chain=[];sequence=''
    for i,(src,a,b,label) in enumerate(segments):
        assert b>a
        chain.append(f'[{src}:v]trim=start={a:.4f}:end={b:.4f},setpts=PTS-STARTPTS,fps=30[c{i}]')
        sequence+=f'[c{i}]'
    out=B/'Oyuncak-Sehri-1x.mp4'
    chain.append(sequence+f'concat=n={len(segments)}:v=1:a=0[out]')
    ff('-y',*args,'-filter_complex',';'.join(chain),'-map','[out]','-an','-c:v','libx264','-preset','veryfast','-threads','4','-crf','17','-pix_fmt','yuv420p','-movflags','+faststart',out)
    proof={'segments':segments,'speed':1,'videos':{},'audio':False}
    for path in sources+[out]:
        obj=cv2.VideoCapture(str(path))
        framecount=0
        while obj.grab():framecount+=1
        assert framecount==int(obj.get(cv2.CAP_PROP_FRAME_COUNT)) and framecount>80
        duration=framecount/obj.get(cv2.CAP_PROP_FPS)
        proof['videos'][path.name]=dict(frames=framecount,duration=duration,sha256=digest(path),size=path.stat().st_size)
        print(path.name,framecount,duration,flush=True)
        obj.release()
    assert abs(duration-sum(b-a for _,a,b,_ in segments))<1.1
    (B/'video.json').write_text(json.dumps(proof,indent=2))
    points={
        'workshop':t['tap1']+.64,'near':t['tap3']+.68,'far':t['tap3']+1.95,
        'night':t['tap4']+1.87,'space':t['auto4']+.19,'rocket':t['tap8']+2.92,
        'robot':t['tap12']+2.85,'arch':t['tap16']+2.11,'flight':t['tap20']+2.84,
        'sail':t['tap24']+2.27,'rescue':t['tap28']+2.85,'drill':t['tap32']+2.85,
        'gold':t['tap36']+2.82,'city':t['auto36']+.66}
    gallery=B/'motion'
    gallery.mkdir(exist_ok=True)
    for name,when in points.items():
        ff('-y','-ss',when,'-i',city,'-frames:v',1,gallery/(name+'.png'))
    (gallery/'times.json').write_text(json.dumps(points,indent=2))
if __name__=='__main__':build()
