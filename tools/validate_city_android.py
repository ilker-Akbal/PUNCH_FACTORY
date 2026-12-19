"""Local smoke tests against the two temporary offline QA installs. No player data."""
from pathlib import Path
import time, json, sys, os, hashlib, subprocess, statistics, math, re, secrets
import validate_track_android as q

B=Path("build/b51")
CITY='com.ilkerakbal.punchfactory.city51'
PREVIOUS='com.ilkerakbal.punchfactory.pistler'
def connect(previous=False,install=False):
    q.adb('wait-for-device')
    assert q.adb('emu','avd','name').splitlines()[0].strip()=='PunchFactory_Phase1'
    assert q.sh('getprop','ro.build.version.sdk')=='34' and q.sh('getprop','sys.boot_completed')=='1'
    q.pkg=PREVIOUS if previous else CITY
    q.BASE=B
    q.APK=Path('build/b5-pistler/packages/android/PunchFactory-Pistler.apk') if previous else B/'packages/android/PunchFactory-City.apk'
    q.SHA=hashlib.sha256(q.APK.read_bytes()).hexdigest()
    q.ROOT=B/'android'/q.SHA[:10]
    q.ROOT.mkdir(parents=True,exist_ok=True)
    q.DIR='files/'+('pistler-v2' if previous else 'city-51')
    q.FILE=q.DIR+'/profile.json'
    q.claimed=False
    q.lang='tr'
    before=json.loads((B/'device-before.json').read_text())
    assert 'package:'+q.pkg not in before['pkgs']
    marker='files/city51-task'
    local=B/('pistler.id' if previous else 'city.id')
    path=q.sh('pm','path',q.pkg,check=False).removeprefix('package:')
    if not path:
        if not install or local.exists():raise RuntimeError('Fresh verified QA install required')
        assert 'Success' in q.adb('install',q.APK)
        q.claim_fresh_installation()
        q.app('mkdir','-p','files')
        text=secrets.token_hex(18)
        q.sh('-T',f"run-as {q.pkg} sh -c 'cat > {marker}'",stdin=text.encode())
        local.write_text(text,encoding='ascii')
    elif not local.exists() or q.app('cat',marker)!=local.read_text('ascii'):
        raise RuntimeError("Unrelated installation")
    path=q.sh('pm','path',q.pkg).removeprefix('package:')
    if q.sh('sha256sum',path).split()[0]!=q.SHA:
        if not install or previous:raise RuntimeError('Not expected binary')
        assert 'Success' in q.adb('install','-r',q.APK)
        path=q.sh('pm','path',q.pkg).removeprefix('package:')
    assert path.endswith('/base.apk') and q.pkg in path and q.sh('sha256sum',path).split()[0]==q.SHA
    assert q.app('cat',marker)==local.read_text('ascii')
    q.claimed=True

def action():
    u=q.status('factory')
    return next(v for v in u['controls'] if v.get('caption') and 990<logical(v,u)[1]<1140)
def logical(v,u):
    x,y=q.center(v['rect'])
    w,h=u['pixels']
    s=u['canvas_scale'][0]
    # use the measured back button as anchor for notches and aspect scaling
    back=q.ctrl(u,'back')
    px,py=q.center(back['rect'])
    z=back['rect'][2]/139
    return ((x-px)/z+87.5,(y-py)/z+66)
def locate(x,y):
    u=q.status('factory')
    back=q.ctrl(u,'back')
    px,py=q.center(back['rect'])
    z=back['rect'][2]/139
    return round(px+(x-87.5)*z),round(py+(y-66)*z)
def pick(i):
    p=[0,1,2,7,8,3,6,5,4].index(i)
    q.tap(*locate(23+(p%3+.5)*674/3,264+(p//3+.5)*728/3),.45)
def stage():
    return len(q.save()['economy']['circuits']['receipts'])
def wait_until(test,timeout=10):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        try:
            if test():return
        except (RuntimeError,ValueError,StopIteration):
            pass
        time.sleep(.12)
    raise RuntimeError('Condition timed out')
def cap(tag,screen='factory',delay=.14):
    return q.inspect(tag,screen,delay)
def pay(n,delay=.5):
    b=action()
    assert b['enabled'],b
    q.tap(*q.center(b['rect']),delay)
    wait_until(lambda:stage()==n,3)
    q.check(stage()==n,'confirmed '+str(n))
def world_open():
    return any(c.get('caption') in ('Şehir','City') for c in q.layout()['controls'])
def map_open():
    return any(c.get('caption') in ('Dünya','World') for c in q.layout()['controls'])

def lessons(lang='tr',large=False):
    en=lang=='en'
    for number in (41,81):
        p=q.fixture("p"+str(number-1),lang,large,large,large)
        q.key("play_order",number)
        label=str(number)
        cap(label,'practice')
        initial=q.save()
        cut='Cut' if en else 'Kes'
        if number==41:
            q.hit(cut)
            cap(label+'-wrong','practice')
            q.hit('Rotate' if en else 'Döndür')
            q.hit('Rotate' if en else 'Döndür')
            cap(label+'-rotated','practice')
        else:
            q.hit(cut)
            cap(label+'-revealed','practice')
        q.hit(cut)
        cap(label+'-clear','practice')
        q.check(q.save()==initial,'detached '+label)
        q.hit('Play level' if en else 'Bölüme geç')
        u=cap(label+'-play','game')
        current=q.save()
        k='mixed_die' if number==41 else 'two_layers'
        q.check(current['lessons'][k] and all(current[key]==initial[key] for key in initial if key!='lessons'),'record only skill '+label)
        q.check(current['active']['level_id']==number and not current['active']['history'],'pristine campaign '+label)
        q.sh('am','force-stop',q.pkg)
        q.start()
        q.key('continue')
        cap(label+'-resume','game')
        q.check(q.save()==current,'lesson once '+label)

def cards(lang="tr",large=False):
    en=lang=='en'
    q.fixture("p1",lang,large,large,large)
    q.key('levels')
    u=q.status('levels')
    def tile(id):
        return next(x for x in q.layout()['controls'] if x.get('level_id')==id)
    snap=q.save()
    q.photo(q.folder/'levels.png')
    for i in [3,5,300]:
        if i==300:
            q.key('levels_last')
            q.photo(q.folder/'levels-end.png')
        a=tile(i)['rect']
        q.tap(*q.center(a))
        u=cap('locked-'+str(i),'levels')
        texts=[c.get('text','') for c in u['controls']]
        q.check(any('+100' in t and ('+2' in t)==(i%5==0) for t in texts),'intrinsic reward '+str(i))
        if i==300:q.check(q.levels[299]['title_en' if en else 'title_tr'] in texts,'final level card')
        if i==5:q.hit('Back to levels' if en else 'Bölümlere dön')
        else:
            q.sh('input','keyevent',4)
            time.sleep(.62)
        q.check(q.save()==snap and tile(i)['rect']==a,'same list and save '+str(i))
    q.key('back')
    q.key('factory')
    cap('missing')
    q.hit('City' if en else 'Şehir')
    cap('city')
    for i in [1,4,8]:
        pick(i)
        cap('locked-world-'+str(i+1))
        q.check(not action()['enabled'] if 'Jeton' in action()['caption'] or 'coins' in action()['caption'] else True,'locked browse '+str(i))
        q.hit('City' if en else 'Şehir')
    pick(0)
    q.check(q.save()==snap,'city and locked worlds free')

def run(name):
    connect()
    q.setup(name)
    original=q.sh('wm','size'),q.sh('wm','density')
    assert original==('Physical size: 1080x1920','Physical density: 360')
    resize=name in ['phone','tablet','tall']
    q.report['passed']=False
    try:
        if resize:
            q.sh('am','force-stop',q.pkg)
            size,dpi,lang={'phone':('720x1280',320,'tr'),'tablet':('1200x1920',240,'en'),'tall':('1080x2400',420,'tr')}[name]
            q.sh('wm','size',size)
            q.sh('wm','density',dpi)
            time.sleep(1.4)
            q.report['display']=[q.sh('wm','size'),q.sh('wm','density')]
            cards(lang,True)
            lessons(lang,True)
            demo(lang,True)
        else:globals()[name]()
        q.report['passed']=not any(q.report['layout'].values())
    finally:
        if resize:
            q.sh('am','force-stop',q.pkg)
            q.sh('wm','size','reset')
            q.sh('wm','density','reset')
            time.sleep(.6)
            assert original==(q.sh('wm','size'),q.sh('wm','density'))
        q.finish()

def demo(lang='tr',large=False):
    p=q.fixture('example',lang,large,large,large)
    en=lang=='en'
    q.key('factory')
    cap('installed')
    before=q.save()
    x,y=q.center(action()['rect'])
    q.sh('input','touchscreen','swipe',x,y,x+90,y,310)
    time.sleep(.35)
    q.check(q.save()==before,'drag ignored')
    q.sh(f'input tap {x} {y}; input tap {x} {y}')
    wait_until(lambda:stage()==2,3)
    time.sleep(.81)
    cap('stands')
    q.check(q.save()['economy']['wallet']==900 and stage()==2,'rapid second tap ignored')
    for n,label,coins in [(3,'pair',500),(4,'night',0)]:
        pay(n,.33)
        cap(label)
        after=q.save()
        q.check(after['economy']['wallet']==coins and after['assists']==before['assists'],'one charge '+label)
        q.check(after['active']==before['active'] and after['commerce']==before['commerce'],'preserve wallet and game '+label)
    wait_until(lambda:'600' in action()['caption'],10)
    cap('space')
    q.check(not action()['enabled'] and stage()==4,'no auto charge')
    q.sh('input','keyevent',3)
    time.sleep(.8)
    q.sh('am','force-stop',q.pkg)
    q.start()
    q.key('factory')
    cap('reopened')
    q.hit('‹')
    cap('revisit')
    q.tap(*locate(366,610))
    q.check(q.save()==after,'suspend, reopen and replay free')
    q.hit('City' if en else 'Şehir')
    cap('map')
    pick(1)
    q.key('back')
    q.key('continue')
    cap('play','game')
    q.key('pause')
    cap('pause','pause')
    q.key('resume')
    cap('resume','game')
    q.fixture('last',lang,large,large,large)
    q.key('factory')
    cap('last')
    pay(36,.35)
    cap('cup')
    wait_until(map_open,10)
    cap('full')
    q.check(stage()==36,'final city')
    q.key('back')
    q.key('back')
    cap('gold-home','home')

def gallery():
    import cv2
    p=q.fixture('p300','tr',False,True,False)
    q.key('factory')
    assert q.sh('wm','size')=='Physical size: 1080x1920'
    rows=[]
    for i in range(9):
        prefix='%02d-'%(1+i)
        cap(prefix+'0')
        def area(tag):
            return cv2.imread(str(q.folder/(tag+'.png')))[362:1122,74:1006]
        previous=area(prefix+'0')
        for n in range(1,5):
            code=i*4+n
            btn=action()
            amount=int(re.search(r'(\d+) Jeton',btn['caption'])[1])
            pay(code,.27)
            after=q.save()
            q.check(after['economy']['wallet']==p['economy']['wallet']-amount,'debit '+str(code))
            p=after
            if n==4:
                if i<8:
                    wait_until(lambda:'Jeton' in action()['caption'],5)
                    q.hit('‹')
                else:
                    wait_until(map_open,6)
                    cap('all')
                    pick(8)
            name=prefix+str(n)
            cap(name)
            pic=area(name)
            changed=int((cv2.absdiff(pic,previous).max(axis=2)>35).sum())
            rows.append(dict(world=i+1,tier=n,coins=amount,changed_pixels=changed))
            q.check(changed>2000,'visible model change '+str(code))
            previous=pic
        if i<8:q.hit('›')
    q.check(p['economy']['wallet']==2100 and p['assists']['wallet']==128,'campaign-only earnings')
    q.report['scene_changes']=rows

def performance(previous):
    """Android layer presentation timestamps, sampled over identical inputs on the same AVD."""
    import threading, shlex
    connect(previous)
    q.setup("perf")
    q.report.update(passed=False,package=q.pkg,condition=q.sh('wm','size'),density=q.sh('wm','density'),
                    gpu=[l for l in q.sh('dumpsys','SurfaceFlinger').splitlines() if 'GLES:' in l][:1],
                    measured='SurfaceFlinger actualPresentTime ns, game BLAST SurfaceView; dumpsys meminfo KiB',scenes={})
    assert q.report['condition']=='Physical size: 1080x1920' and q.report['density']=='Physical density: 360'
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
    def measure(tag,task,duration=3.5):
        layer=next(l for l in q.sh('dumpsys','SurfaceFlinger','--list').splitlines() if l.startswith("SurfaceView[") and q.pkg in l and '(BLAST)' in l)
        def read():
            txt=q.sh('dumpsys SurfaceFlinger --latency '+shlex.quote(layer)).splitlines()
            return [int(x.split()[1]) for x in txt if len(x.split())==3 and 0<int(x.split()[1])<2**62]
        v={'memory_before':memory(),'host':host(),'layer':layer}
        time.sleep(.6)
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
        ts=sorted(t for t in rows if t0<=t<=t0+round(duration*1e9))
        if errors:raise RuntimeError(errors)
        assert len(ts)>20 and ts[0]==t0 and ts[-1]-t0>(duration-.45)*1e9
        delta=[(b-a)*1e-6 for a,b in zip(ts,ts[1:])]
        v.update(duration=duration,ts_ns=ts,polls=samples,memory_after=memory(),
            median=round(statistics.median(delta),2),p95=round(sorted(delta)[math.ceil(.95*len(delta))-1],2),
            max=round(max(delta),2),over50=sum(t>50 for t in delta),fps=round(1000*len(delta)/sum(delta),2))
        print(q.pkg,tag,v['fps'],v['p95'],v['max'],v['memory_after'],flush=True)
        q.report['scenes'][tag]=v
        (q.folder/'samples.json').write_text(json.dumps(q.report,indent=2))
    try:
        q.fixture('p3')
        x,y=q.center(q.ctrl(q.status("home"),"factory")["rect"])
        measure('factory',lambda:q.tap(x,y,0))
        q.status('factory')
        if not previous:
            x,y=q.center(next(b['rect'] for b in q.status("factory")['controls'] if b.get('caption')=='Şehir'))
            measure('city',lambda:q.tap(x,y,0))
            q.check(map_open(),'first city')
        q.fixture('full12')
        q.key('factory')
        q.check(stage()==12,'same slot 4')
        left=next(b for b in q.layout()['controls'] if b.get('caption')=='‹')
        x,y=q.center(left['rect'])
        measure('world',lambda:q.tap(x,y,0))
        q.check(any('Robot' in c.get('text','') for c in q.layout()['controls']),'world 4 to 3')
        q.fixture('p3')
        q.key('play_order',4,w=.62)
        ui=q.status('game')
        s=q.save()
        v=s['active']
        assert v['level_id']==4 and not v['history']
        targets=q.levels[3]['solution'][:2]
        q.report['board']=v['board']
        q.report['settings']=s['settings']
        q.report['cuts']=targets
        # Each of the first two dies is automatically selected in succession.
        a,b=[q.tile(ui,m['x'],m['y']) for m in targets]
        assert all(m['rotation']==0 for m in targets)
        measure('puzzle',lambda:q.sh(f'input tap {a[0]} {a[1]}; sleep 1.35; input tap {b[0]} {b[1]}'),4.5)
        after=q.save()['active']
        q.report['accepted']=after['history']
        q.check(len(after['history'])==2,'two committed actions')
        q.report['passed']=True
    finally:
        q.sh('am','force-stop',q.pkg)
        q.finish()

def record(label,action_fn):
    # One native screenrecord per distinct profile. Only this task's PID and file.
    remote='/data/local/tmp/pf-city51-'+str(time.time_ns())+'.mp4'
    assert q.sh(f'test ! -e {remote} && echo free')=='free'
    video=q.folder/(label+'.mp4')
    script=f'echo $$; exec screenrecord --size 720x1280 --bit-rate 7400000 --time-limit 179 {remote}'
    proc=subprocess.Popen([q.exe,'-s','emulator-5570','shell','-T',script],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    pid=proc.stdout.readline().strip().decode()
    assert pid.isdigit()
    start=time.monotonic()
    timeline=[]
    def mark(name):
        timeline.append([name,round(time.monotonic()-start,3)])
        (q.folder/(label+'-time.json')).write_text(json.dumps(timeline,indent=2))
        print(label,timeline[-1],flush=True)
    try:
        time.sleep(1.6)
        action_fn(mark)
        time.sleep(1.7)
        mark('end')
    finally:
        if proc.poll() is None and q.sh('cat',f'/proc/{pid}/comm',check=False)=='screenrecord' and remote in q.sh('cat',f'/proc/{pid}/cmdline',check=False):
            q.sh('kill','-2',pid)
        proc.communicate(timeout=180)
        assert proc.returncode==0 and q.sh('stat','-c','%F',remote)=='regular file'
        size=int(q.sh('stat','-c','%s',remote))
        video.write_bytes(q.adb('exec-out','cat',remote,raw=True))
        digest=hashlib.sha256(video.read_bytes()).hexdigest()
        assert digest==q.sh('sha256sum',remote).split()[0] and video.stat().st_size==size and size>50000
        q.report[label]=dict(sha256=digest,bytes=size,device_preview=q.sh('ls','-l',remote),pid=pid)
        print(q.report[label]['device_preview'],flush=True)
        if remote.startswith('/data/local/tmp/pf-city51-') and remote.endswith('.mp4') and q.sh('realpath',remote)==remote and q.sh('stat','-c','%s',remote)==str(size):
            q.sh('rm',remote)
            assert q.sh(f'test ! -e {remote} && echo clean')=='clean'

def movie():
    seed=q.fixture('p300')
    assert seed['economy']['wallet']==30000 and stage()==0
    q.key('factory')
    cap('before')
    coord=q.center(action()['rect'])
    def show(mark):
        q.hit('Şehir',.92)
        mark('city')
        pick(1)
        mark('locked')
        time.sleep(1.64)
        q.hit('Aktif dünyaya dön',1)
        for n in range(1,37):
            mark('tap'+str(n))
            q.tap(*coord,.16)
            wait_until(lambda:stage()==n,3)
            mark('saved'+str(n))
            q.check(stage()==n,'one charge '+str(n))
            if n%4==0:
                if n==36:wait_until(map_open,10)
                else:
                    wait_until(lambda: ('Jeton' in action()['caption'] and action()['enabled']),10)
                mark('auto'+str(n))
                time.sleep(.83)
            elif n==1:time.sleep(8.7)
            elif n in [2,3]:time.sleep(3.7)
            else:time.sleep(1.36)
        time.sleep(1.1)
        q.key('back')
        q.key('back')
        q.status('home')
        mark('home')
    record('city',show)
    cap('gold-home','home')
    s=q.save()
    q.check(stage()==36 and s['economy']['wallet']==2100 and s['assists']['wallet']==128,'normal-speed tour retains prices')

def lesson_movie():
    for n in (41,81):
        q.fixture('p'+str(n-1))
        q.key('play_order',n)
        q.status('practice')
        def exercise(mark):
            mark('start')
            if n==41:
                q.hit('Kes',1.21)
                q.hit('Döndür',.77)
                q.hit('Döndür',1.0)
            else:q.hit('Kes',1.63)
            mark('ready')
            q.hit('Kes',1.14)
            q.hit('Bölüme geç')
            q.status('game')
            mark('puzzle')
            q.check(q.save()['active']['history']==[],'practice separate '+str(n))
        record('level'+str(n),exercise)

if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cases",nargs="+",choices=["demo","cards","lessons","gallery","movie","lesson_movie","phone","tall","tablet","pair"])
    args=parser.parse_args()
    for case in args.cases:
        if case=="pair":
            for previous in (True,False):
                performance(previous)
        else:
            run(case)
