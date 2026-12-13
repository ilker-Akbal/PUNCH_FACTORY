"""Numerical PCM inspection of the actual engine Master bus loop recording."""
from pathlib import Path
import json,wave
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
with wave.open(str(ROOT/'build/audio/engine-master-capture.wav')) as w:
 rate=w.getframerate();channels=w.getnchannels()
 pcm=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').reshape(-1,channels).astype(float)/32768
assert len(pcm)/rate>=8.1
delta=np.max(np.abs(np.diff(pcm,axis=0)),axis=1)
# The player starts immediately before the effect is attached; a wide window
# covers its first 8-second seam without assuming an exact output latency.
start=int(7.8*rate);end=min(len(pcm),int(8.2*rate))
silent=np.max(np.abs(pcm[start:end]),axis=1)<1/32768
longest=run=0
for value in silent:
 run=run+1 if value else 0;longest=max(longest,run)
report={'source':'Actual Godot Master bus capture, explicit Dummy driver','listening_test':False,'rate_hz':rate,'channels':channels,'seconds':len(pcm)/rate,'peak':float(np.max(np.abs(pcm))),'rms':float(np.sqrt(np.mean(pcm**2))),'clipped_samples':int(np.count_nonzero(np.abs(pcm)>=.999)),'loop_window_seconds':[7.8,8.2],'loop_window_max_adjacent_delta':float(np.max(delta[start:end-1])),'outside_window_max_adjacent_delta':float(np.max(np.concatenate([delta[:start],delta[end:]]))),'loop_window_longest_zero_ms':longest*1000/rate}
report['pass']=report['clipped_samples']==0 and report['peak']>0 and report['loop_window_max_adjacent_delta']<1.6*report['outside_window_max_adjacent_delta']+2/32768 and report['loop_window_longest_zero_ms']<5
(ROOT/'build/audio/engine-capture-analysis.json').write_text(json.dumps(report,indent=2))
assert report['pass'],report
print('ENGINE PCM CAPTURE ANALYSIS PASS',json.dumps(report))
