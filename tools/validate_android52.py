"""Isolated Android acceptance. Only the tagged .lab52 installation on the existing API 34 AVD."""
from validate_city_android import *
import validate_city_android as city
import threading,shlex
D=Path("build/b52")
pkg="com.ilkerakbal.punchfactory.lab52"
marker="files/pf52-qa"
tag=D/'claim.id'
def device():
    q.adb('wait-for-device')
    assert q.adb('emu','avd','name').splitlines()[0].strip()=='PunchFactory_Phase1'
    assert q.sh('getprop','ro.build.version.sdk')=='34' and q.sh('getprop','sys.boot_completed')=='1'
def inventory():
    device()
    return dict(size=q.sh('wm','size'),density=q.sh('wm','density'),pkgs=sorted(q.sh('pm','list','packages','com.ilkerakbal.punchfactory').split()))
def connect(previous=False,install=False):
    device()
    q.pkg=pkg;q.BASE=D
    assert 'package:'+pkg not in json.loads((D/'device-before.json').read_text())['pkgs']
    q.APK=D/'packages'/('control/Blank.apk' if previous else 'android/PunchFactory-5.2.apk')
    q.SHA=hashlib.sha256(q.APK.read_bytes()).hexdigest()
    q.ROOT=D/'android'/q.SHA[:10]
    q.ROOT.mkdir(parents=True,exist_ok=True)
    q.DIR="files"; q.FILE="files/progress.json"
    q.claimed=False
    path=q.sh('pm','path',pkg,check=False).removeprefix('package:')
    if not path:
        assert install and not tag.exists() and 'Success' in q.adb('install',q.APK)
        q.app('mkdir','-p','files')
        assert not q.app('ls','files') and not q.app('test','-f',marker,check=False)
        text=secrets.token_hex(24)
        q.sh('-T',f"run-as {pkg} sh -c 'cat > {marker}'",stdin=text.encode())
        tag.write_text(text)
    else:
        assert tag.exists() and q.app('cat',marker)==tag.read_text()
        if q.sh('sha256sum',path).split()[0]!=q.SHA:
            assert install and 'Success' in q.adb('install','-r',q.APK)
            time.sleep(1.5)
    path=q.sh('pm','path',pkg).removeprefix('package:')
    assert path.endswith('/base.apk') and pkg in path and q.sh('sha256sum',path).split()[0]==q.SHA
    assert q.app('cat',marker)==tag.read_text()
    q.claimed=True
city.connect=connect

def prepare():
    path=D/'device-before.json'
    if not path.exists():
        state=inventory()
        assert 'package:'+pkg not in state['pkgs']
        path.write_text(json.dumps(state))
    (D/'fixtures').mkdir(exist_ok=True)
    for f in (D/'focused/fixtures').glob('*.json'):
        doc=json.loads(f.read_text('utf8'))
        p=json.loads(doc['payload'])
        p.update(audience=dict(version=1,group='teen'),ad_progress=dict(seen={str(x):True for x in p['completed']},count=0))
        for group in ['adult','teen']:
            p['audience']['group']=group
            doc['payload']=json.dumps(p,ensure_ascii=False,separators=(',',':'))
            doc['sha256']=hashlib.sha256(doc['payload'].encode()).hexdigest()
            (D/'fixtures'/((group+'-' if group=='adult' else '')+f.name)).write_text(json.dumps(doc),encoding='utf8')
def launch():
    q.sh('am','force-stop',pkg)
    t=time.monotonic()
    st=q.sh('am','start','-W','-n',pkg+'/com.godot.game.GodotAppLauncher')
    return {'wall':round(time.monotonic()-t,3),'am':re.findall(r'(?:TotalTime|WaitTime): [0-9]+',st)}

def measure_window(tag,task,duration=30):
    def memory():
        info=q.sh('dumpsys','meminfo',q.pkg)
        m=re.search(r'TOTAL PSS:\s+(\d+)\s+TOTAL RSS:\s+(\d+)',info)
        return dict(pss=int(m[1]),rss=int(m[2]))
    def host():
        out=subprocess.check_output(['powershell.exe','-NoProfile','-Command',
             '$cpu=(Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name=\'_Total\'").PercentProcessorTime;'+
             '$mem=(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory;Write-Output "$cpu $mem"'],creationflags=subprocess.CREATE_NO_WINDOW,timeout=15)
        a,b=out.decode().strip().split()
        return dict(cpu=int(a),free_kib=int(b))
    def measure(tag,task,duration=30):
        layer=next(l for l in q.sh('dumpsys','SurfaceFlinger','--list').splitlines() if l.startswith("SurfaceView[") and q.pkg in l and '(BLAST)' in l)
        def read():
            txt=q.sh('dumpsys SurfaceFlinger --latency '+shlex.quote(layer)).splitlines()
            return [int(x.split()[1]) for x in txt if len(x.split())==3 and 0<int(x.split()[1])<2**62]
        v={'memory_before':memory(),'host':host(),'layer':layer}
        time.sleep(10)
        t0=max(read())
        rows=set()
        samples=[]
        stop=threading.Event()
        errors=[]
        def tick():
            while not stop.wait(.52):
                try:
                    batch=read()
                    if not batch:raise RuntimeError('frame probe unavailable')
                    if rows and not rows.intersection(batch):raise RuntimeError('sample ring wrapped')
                    rows.update(batch)
                    samples.append(max(batch))
                except Exception as err:
                    errors.append(str(err));return
        timer=threading.Thread(target=tick,daemon=True)
        start=time.monotonic()
        timer.start()
        try:
            task()
            time.sleep(max(0,duration+.32-(time.monotonic()-start)))
        finally:
            stop.set()
            timer.join(timeout=4)
        rows.update(read())
        ts=sorted(t for t in rows|{t0} if t0<=t<=t0+round(duration*1e9))
        if errors:raise RuntimeError(errors)
        assert len(ts)>20 and ts[0]==t0 and ts[-1]-t0>(duration-.45)*1e9
        delta=[(b-a)*1e-6 for a,b in zip(ts,ts[1:])]
        v.update(duration=duration,warmup=10,ts_ns=ts,polls=samples,memory_after=memory(),
            median=round(statistics.median(delta),2),p95=round(sorted(delta)[math.ceil(.95*len(delta))-1],2),
            p99=round(sorted(delta)[math.ceil(.99*len(delta))-1],2),max=round(max(delta),2),over50=sum(t>50 for t in delta),fps=round(1000*len(delta)/sum(delta),2))
        print(q.pkg,tag,v['fps'],v['p95'],v['max'],v['memory_after'],flush=True)
        q.report['scenes'][tag]=v
        (q.folder/'samples.json').write_text(json.dumps(q.report,indent=2))
    measure(tag,task,duration)

def measure_scene(kind,rep):
    blank=kind=='blank'
    connect(blank)
    q.setup(kind)
    q.report.update(passed=False,rep=rep,package=q.pkg,condition=q.sh('wm','size'),density=q.sh('wm','density'),gpu=[l for l in q.sh('dumpsys','SurfaceFlinger').splitlines() if 'GLES:' in l][:1],measured='SurfaceFlinger actualPresentTime ns / PSS and RSS KiB',scenes={})
    assert q.report['condition']=='Physical size: 1080x1920' and q.report['density']=='Physical density: 360'
    try:
        action_fn=lambda:None
        if blank:
            q.report['cold']=launch()
            time.sleep(2)
        else:
            seed={'shop':'adult-full12','account':'adult-full12','spend':'example'}.get(kind,'full12')
            p=q.fixture(seed)
            q.report['settings']=p['settings']
            q.report['fixture']=seed
            if kind in ('world','city'):
                q.key('factory')
                if kind=='city':q.hit('Şehir')
                else:
                    q.status('factory')
                    def action_fn():
                        for i in range(10):
                            q.hit('‹' if i%2==0 else '›',1.96)
            if kind=='puzzle':
                q.fixture('p3')
                q.report['fixture']='p3'
                q.key('play_order',4,w=.62)
                ui=q.status('game')
                v=q.save()['active']
                assert v['level_id']==4 and not v['history']
                targets=q.levels[3]['solution'][:2]
                q.report['board']=v['board'];q.report['cuts']=targets;q.report['gap_seconds']=3.5
                a,b=[q.tile(ui,m['x'],m['y']) for m in targets]
                def action_fn():q.sh(f'input tap {a[0]} {a[1]}; sleep 3.5; input tap {b[0]} {b[1]}')
            if kind=='account':
                from validate_privacy52 import scroll
                q.key('settings')
                scroll('Hesap ve gizlilik')
                q.status('account')
                q.report['login']=False  # no real user credentials on the lab build
            if kind=='spend':
                q.key('factory')
                assert stage()==1 and q.save()['economy']['wallet']==1200
                def action_fn():
                    for n in (2,3,4):
                        pay(n,1.25)
                        assert stage()==n
            if kind=='shop':
                q.key('shop');q.status('shop')
            if kind=='rush':
                q.key('modes');q.key('mode_rush');q.key('mode_start');q.status('game')
        measure_window(kind,action_fn)
        if kind=='puzzle':
            q.report['accepted']=q.save()['active']['history']
            assert len(q.report['accepted'])==2
        if kind=='account':q.status('account')
        if kind=='spend':
            after=q.save()
            assert stage()==4 and after['economy']['wallet']==0 and after['commerce']==p['commerce']
            q.report['balance_after']=after['economy']['wallet']
        if kind=='rush':
            q.key('pause');q.status('mode_pause')
            before=q.save()['modes']['rush']
            assert before['status']=='PAUSED'
            time.sleep(1.5)
            assert q.save()['modes']['rush']['remaining_ms']==before['remaining_ms']
            q.report['paused_ms']=before['remaining_ms']
            if rep==1:
                q.key('resume')
                q.status('game')
                wait_until(lambda:q.layout()['screen']=='mode_result',60)
                q.report['ended']=q.save()['modes']['rush']['status']
        if kind=='city':assert map_open()
        q.report['passed']=True
    finally:
        q.sh('am','force-stop',pkg)
        q.finish()
if __name__=='__main__':
    prepare()
    for name in sys.argv[1:]:
        if name in ('install','control'):connect(name=='control',True)
        elif name in ('blank','world','shop','city','puzzle','rush','account','spend'):
            for n in range(1,4):measure_scene(name,n)
        else:city.run(name)
