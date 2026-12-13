"""Original procedural toy-workshop PCM, CC0. No samples or external libraries."""
from pathlib import Path
import array, json, math, wave
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/audio'; OUT.mkdir(parents=True,exist_ok=True)
RATE=22050
def save(name, samples):
    data=array.array('h',(round(max(-1,min(1,x))*32767) for x in samples))
    with wave.open(str(OUT/(name+'.wav')),'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE); f.writeframes(data.tobytes())
    return dict(frames=len(data),duration=len(data)/RATE,peak=max(abs(x) for x in data)/32768,
                rms=(sum((x/32768)**2 for x in data)/len(data))**.5,
                seam_delta=abs(data[-1]-data[0])/32768)
specs={'ui':(880,.07), 'invalid':(185,.15), 'press':(105,.13), 'separate':(430,.10),
       'fall':(250,.11),'assembly':(780,.18),'complete':(523.25,.46),'upgrade':(659.25,.34),
       'mode_start':(392,.34),'mode_result':(587.33,.42),'warning':(660,.12)}
stats={}
for name,(freq,duration) in specs.items():
    samples=[]
    for i in range(round(RATE*duration)):
        t=i/RATE; u=t/duration
        envelope=min(1,t/.008)*(1-u)**2
        pitch=freq*(1-.35*u) if name in ('press','fall','separate') else freq
        note=math.sin(2*math.pi*pitch*t)+.18*math.sin(2*math.pi*pitch*2*t)
        if name in ('complete','upgrade','mode_start','mode_result'):
            note+=.35*math.sin(2*math.pi*freq*1.25*t)+.25*math.sin(2*math.pi*freq*1.5*t)
        samples.append(.32*envelope*note)
    stats[name]=save(name,samples)
samples=[0.0]*(RATE*8)
for offset,freq in [(0,261.625), (1,329.625),(2,392),(3,329.625),(4,293.625),(5,349.25),(6,440),(7,349.25)]:
    length=RATE*2
    for j in range(length):
        t=j/RATE; env=math.sin(math.pi*j/(length-1))**2
        # The wrapped final note crosses zero at the loop seam. This also
        # avoids a resampler/start-padding transient in the actual Godot mix.
        phase=2*math.pi*freq*(t-1 if offset==7 else t)
        samples[(offset*RATE+j)%len(samples)]+=.12*env*(math.sin(phase)+.12*math.sin(2*phase))
stats['workshop_loop']=save('workshop_loop',samples)
path=ROOT/'build/audio';path.mkdir(parents=True,exist_ok=True)
(path/'pcm-analysis.json').write_text(json.dumps(stats,indent=2))
print('Generated',len(stats),'original PCM files')
