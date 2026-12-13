"""Collect bounded end-of-window data; screenshots and memory queries stay outside sampling."""
import argparse,hashlib,json,re,time,subprocess
from collections import defaultdict
from validate_android import AndroidCheck,ROOT,PKG
p=argparse.ArgumentParser();p.add_argument('--apk',required=True);p.add_argument('--tag',required=True);p.add_argument('--heights',default='2400');args=p.parse_args()
out=ROOT/'build/performance'/args.tag
if out.exists():raise SystemExit('Use a new run tag; never overwrite prior runs')
out.mkdir(parents=True)
apk=ROOT/args.apk
manifest=json.loads(apk.with_suffix('.json').read_text())
environment={'apk':str(apk),'apk_sha256':hashlib.sha256(apk.read_bytes()).hexdigest(),'export_manifest':manifest,
             'serial':'emulator-5570','gpu_mode':'host','no_window':True,'no_audio':True,
             'avd_config':(ROOT/'.local/avd/PunchFactory_Phase1.avd/config.ini').read_text()}
assert manifest['apk_sha256']==environment['apk_sha256']
(out/'environment.json').write_text(json.dumps(environment,indent=2),encoding='utf-8')
c=AndroidCheck('emulator-5570',2400)
c.adb('logcat','-G','16M')
environment['log_buffers']=c.adb('logcat','-g')
c.stop();c.adb('install','-r',apk)
environment.update(android=c.shell('getprop','ro.build.version.release').strip(),abi=c.shell('getprop','ro.product.cpu.abi').strip())
for height in map(int,args.heights.split(',')):
    c.stop();c.shell('wm','size',f'1080x{height}');c.shell('wm','density','360');c.launch()
    pid=c.shell('pidof',PKG).strip();last='';deadline=time.monotonic()+720
    while time.monotonic()<deadline:
        log=c.adb('logcat','-d',f'--pid={pid}')
        starts=re.findall(r'PF7_START:([^\r\n]+)',log)
        if starts and starts[-1]!=last:last=starts[-1];print(args.tag,height,last,flush=True)
        if any(error in log for error in ['SCRIPT ERROR','Parse Error']) or re.search(r'godot.*ERROR:',log):
            (out/f'{height}-aborted.log').write_text(log,encoding='utf-8');raise RuntimeError(log[-4000:])
        if 'PF7_DONE' in log:break
        try:alive_pid=c.shell('pidof',PKG).strip()
        except subprocess.CalledProcessError:alive_pid=''
        if alive_pid!=pid:
            (out/f'{height}-aborted.log').write_text(log,encoding='utf-8')
            (out/f'{height}-system.log').write_text(c.adb('logcat','-d'),encoding='utf-8')
            (out/f'{height}-INCOMPLETE.json').write_text(json.dumps({'status':'INCOMPLETE','reason':'Native process exited before all samples were emitted','pid':pid,'last_case':last,'valid_performance_result':False},indent=2),encoding='utf-8')
            raise RuntimeError('Native process exited; partial and system logs retained, no performance result claimed')
        time.sleep(2)
    else:
        (out/f'{height}-aborted.log').write_text(log,encoding='utf-8');raise RuntimeError('Measurement timeout')
    (out/f'{height}-logcat.log').write_text(log,encoding='utf-8')
    parts=defaultdict(dict);cases=defaultdict(dict)
    for case,kind,offset,fragment in re.findall(r'PF7_PART:(-?\d+):(\w+):(\d+):([^\r\n]+)',log):parts[(int(case),kind)][int(offset)]=fragment
    for case,kind,length in re.findall(r'PF7_END:(-?\d+):(\w+):(\d+)',log):
        fragments=parts[(int(case),kind)];encoded=''.join(fragments[k] for k in sorted(fragments))
        assert sorted(fragments)==list(range(0,int(length),600)),(case,kind,'missing chunk offset')
        assert len(encoded)==int(length),(case,kind,'truncated')
        cases[int(case)][kind]=json.loads(encoded)
    cold=cases.pop(-1,{}).get('cold')
    assert cold is not None, 'Missing separate startup trace'
    expected=12
    required={'metrics','inputs','events','frame_starts_us','intervals_ms'}
    missing={i:sorted(required-set(cases[i])) for i in range(expected) if required-set(cases[i])}
    if missing or len(cases)!=expected:
        (out/f'{height}-INCOMPLETE.json').write_text(json.dumps({'status':'INCOMPLETE','missing':missing,'raw_log':f'{height}-logcat.log'},indent=2),encoding='utf-8')
        c.stop()
        raise RuntimeError('Incomplete measurement transport; original log retained: '+str(missing))
    for case in cases.values():
        metric=case['metrics'];intervals=case['intervals_ms'];starts=case['frame_starts_us'];events=case['events']
        assert not metric['engine_debug_build'] and not metric['trace_truncated']
        assert len(intervals)==len(starts)==metric['frames']
        assert abs(len(intervals)*1000/sum(intervals)-metric['average_fps'])<.00001
        assert 29.9<=metric['sampling_seconds']<=31 and metric['warmup_seconds']==10
        assert metric['pixels']==[1080,height] and metric['density_dpi']==360
        # Nested spans overlap: sums must not be called total CPU time.
        related=[];costs=defaultdict(list)
        for begin,end,label in events:
            if begin>=10000000:costs[label].append((end-begin)/1000)
        for begin,ms in zip(starts,intervals):
            if ms<=33.3:continue
            matched=[{'event':label,'span_wall_ms':round((b-a)/1000,3)} for a,b,label in events if a<begin+ms*1000 and b>=begin]
            related.append({'frame_start_us':begin,'interval_ms':ms,'overlapping_spans':matched})
        case['long_frame_correlations']=related
        case['span_summary']={label:{'calls':len(values),'median_wall_ms':sorted(values)[len(values)//2],'max_wall_ms':max(values)} for label,values in costs.items()}
        print(metric['scenario'],'FPS',round(metric['average_fps'],2),'p95',round(metric['p95_ms'],2),'p99',round(metric['p99_ms'],2),flush=True)
    standard=next(x['metrics'] for x in cases.values() if x['metrics']['scenario']=='factory-standard')
    low=next(x['metrics'] for x in cases.values() if x['metrics']['scenario']=='factory-low')
    assert {k:v for k,v in standard['settings'].items() if k!='effects'}=={k:v for k,v in low['settings'].items() if k!='effects'}
    environment['render_log']=[line for line in log.splitlines() if 'OpenGL API' in line]
    data={'environment':environment,'cases':[cases[i] for i in sorted(cases)],'cold_trace':cold,'same_apk_all_cases':True,'standard_low_only_setting_difference':'effects',
          'trace_note':'Elapsed call spans overlap and include possible scheduling stalls; correlation is not a causal CPU/GPU attribution.'}
    (out/f'{height}.json').write_text(json.dumps(data,indent=2),encoding='utf-8')
    c.height=height;c.shots=out;c.capture(f'{height}-render-proof')
    c.stop()
