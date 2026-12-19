"""Pistler QA. Headless ADB, one API 34 AVD, dedicated synthetic package only."""
import argparse, hashlib, json, subprocess, time, secrets
from pathlib import Path
import validate_track_android as q

def connect():
    q.configure_target(True)
    for _ in range(3):
        try:
            q.adb('wait-for-device')
            name=q.adb('emu','avd','name').splitlines()[0].strip()
            break
        except RuntimeError:
            time.sleep(1)
    else:
        raise RuntimeError('Task AVD unavailable')
    if name!='PunchFactory_Phase1' or q.sh('getprop','ro.build.version.sdk')!='34':
        raise RuntimeError('Unexpected device')
    path=q.sh('pm','path',q.pkg).removeprefix('package:')
    if q.pkg not in path or not path.endswith('/base.apk') or q.sh('sha256sum',path).split()[0]!=q.SHA:
        raise RuntimeError('Installed pilot hash mismatch')
    marker='files/pistler-qa'
    local=q.ROOT/'run.id'
    if not local.exists():
        q.claim_fresh_installation()
        q.app('mkdir','-p','files')
        text=secrets.token_hex(12)
        q.sh('-T',f"run-as {q.pkg} sh -c 'cat > {marker}'",stdin=text.encode('ascii'))
        local.write_text(text,encoding='ascii')
    if q.app('cat',marker)!=local.read_text('ascii'):
        raise RuntimeError('Not the temporary QA installation')
    q.claimed=True

def select(prefix,delay=.48,require=True):
    screen=q.status('factory')
    buttons=[b for b in screen['controls'] if b.get('caption','').startswith(prefix)]
    if len(buttons)!=1 or (require and not buttons[0]['enabled']):
        raise AssertionError([b['caption'] for b in screen['controls'] if 'caption' in b])
    q.tap(*q.center(buttons[0]['rect']),w=delay)

def jump():
    end=time.monotonic()+10
    while time.monotonic()<end:
        if any('600' in c.get('caption','') or '600' in c.get('text','') for c in q.layout()['controls']):return
        time.sleep(.15)
    raise RuntimeError('no auto advance')

def stage():
    return len(q.save()['economy']['circuits']['receipts'])

def inspect(tag,screen='factory',delay=.16):
    return q.inspect(tag,screen,delay)

def swipe(right):
    u=q.status('factory')
    x,y,w,h=q.ctrl(u,'back')['rect']
    a,b=[round(x+p*w/130) for p in (150,532)]
    mid=round(y+472*h/108)
    if not right:a,b=b,a
    q.sh('input','swipe',a,mid,b,mid,370)
    time.sleep(.54)

def example():
    p=q.fixture('example')
    inspect('home','home')
    q.key('factory')
    inspect('installed')
    select('Önizle')
    inspect('preview')
    select('Vazgeç')
    q.check(q.save()==p,'cancel restores scene and wallet')
    inspect('cancel')
    select('Önizle')
    q.sh('input','keyevent',4)
    time.sleep(.7)
    inspect('back')
    q.check(q.save()==p,'system back cancelled')
    for i,balance in enumerate([900,500,0]):
        original=q.save()
        select('Önizle')
        inspect('see'+str(i+1))
        q.check(q.save()==original,'preview free')
        select('Onayla')
        inspect(['stand','pair','night'][i])
        after=q.save()
        q.check(after['economy']['wallet']==balance and stage()==i+2,'debit '+str(i))
        q.check(after['assists']==p['assists'] and after['active']==p['active'],'wallet and board')
    jump()
    space=inspect('space')
    q.check(any('600 Jeton eksik' in c.get('text','') for c in space['controls']),'space shortfall')
    select('Önizle')
    u=inspect('short')
    q.check(any('600 Jeton eksik' in c.get('text','') for c in u['controls']),'preview shortfall')
    q.check(not next(b['enabled'] for b in u['controls'] if b.get('caption','').startswith('Onayla')),'insufficient')
    select('Onayla',require=False)
    q.check(q.save()==after,'disabled confirm')
    select('Vazgeç')
    q.sh('am','force-stop',q.pkg)
    q.start()
    q.key('factory')
    inspect('resume')
    swipe(True)
    u=inspect('returned')
    q.check(any(c.get('text')=='Yarış Pisti' for c in u['controls']),'swipe previous')
    q.tap(*q.center([c['rect'] for c in u['controls'] if c.get('caption')=='Geri'][0]),w=.7)
    inspect('night-home','home')
    q.key('factory')
    select('‹')
    u=q.layout()
    x,y,w,h=q.ctrl(u,'back')['rect']
    q.tap(x+336*w/130,y+675*h/108,.78)
    inspect('replay')
    q.check(q.save()==after,'night stored and lap free')
    q.key('back')
    q.key('continue')
    u=inspect('game','game')
    q.check(any('Ücretsiz' in b.get('caption','') for b in u['controls']),'free undo')
    q.key('pause')
    inspect('pause','pause')
    q.key('resume')
    inspect('resumed','game')

def fit(lang,tablet):
    q.fixture('example',lang,True,True,True)
    inspect('home','home')
    q.key('factory')
    inspect('installed')
    for i in range(3):
        select('Preview' if lang=='en' else 'Önizle',.53)
        inspect('preview'+str(i))
        select('Confirm' if lang=='en' else 'Onayla')
        inspect('built'+str(i))
    q.check(stage()==4 and q.save()['economy']['wallet']==0,'reduced motion transition')
    select('‹')
    inspect('night')
    select('›')
    inspect('space')
    q.key('back')
    inspect('home2','home')
    q.key('settings')
    inspect('settings','settings')
    q.key('back')
    q.key('product_collection')
    inspect('collection','collection')
    q.fixture('p1',lang,True,True,True)
    q.key('factory')
    inspect('missing-car')
    q.fixture('last',lang,True,True,True)
    q.key('factory')
    inspect('last')
    select('Preview' if lang=='en' else 'Önizle')
    inspect('final-preview')
    select('Confirm' if lang=='en' else 'Onayla')
    inspect('cup')
    q.check(stage()==36,'no tenth island')
    q.key('back')
    inspect('gold-home','home')

def visit():
    q.fixture('supporter')
    q.key('factory')
    inspect('supporter')
    select('Önizle')
    inspect('offer')
    q.check(q.save()['economy']['circuits']['carried'],'protected migrated snapshot')
    q.key('back')
    q.key('back')
    q.key('settings')
    time.sleep(.6)
    q.sh('input','swipe',498,1550,498,299,583)
    time.sleep(1.0)
    q.photo(q.folder/'restore.png')
    q.fixture('gold')
    q.key('factory')
    for i in range(9,0,-1):
        inspect('world'+str(i))
        if i>1:select('‹')
    q.check(stage()==36,'all completed visits are free')

def tour():
    # One live Android screen recording. All 36 pairs of taps go to the game.
    # Spend only earned currency on a synthetic 300-completion profile.
    p=q.fixture('p300')
    assert p['economy']['wallet']==30000 and stage()==0
    q.key('factory')
    u=inspect('empty')
    assert u['pixels']==[1080,1920]
    xx,yy=q.center(next(b['rect'] for b in u['controls'] if b.get('caption','').startswith('Önizle')))
    price_x=round(xx+109*1.5)
    remote='/data/local/tmp/punch-pistler-'+str(time.time_ns())+'.mp4'
    assert q.sh(f'test ! -e {remote} && echo free')=='free'
    video=q.folder/'Pistler-raw.mp4'
    script=f'echo $$; exec screenrecord --size 720x1280 --bit-rate 6800000 --time-limit 179 {remote}'
    proc=subprocess.Popen([q.exe,'-s','emulator-5570','shell','-T',script],stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    pid=proc.stdout.readline().strip().decode()
    assert pid.isdigit()
    start=time.monotonic()
    timeline=[]
    def mark(name):
        timeline.append([name,round(time.monotonic()-start,3)])
        (q.folder/'timeline.json').write_text(json.dumps(timeline,indent=2))
    def pair(a,b):
        return f'input tap {xx} {yy}; sleep {a}; input tap {price_x} {yy}; sleep {b}'
    def confirmed(n):
        until=time.monotonic()+2.8
        while stage()!=n and time.monotonic()<until:time.sleep(.14)
        q.check(stage()==n,'saved '+str(n))
        mark('stage'+str(n))
        print('committed',n,timeline[-1][1],flush=True)
    try:
        time.sleep(1.5)
        for i in range(1,6):
            q.sh(pair(1 if i==1 else .67,.61))
            confirmed(i)
            q.photo(q.folder/('stage%02d.png'%i))
            if i==4:
                jump()
                time.sleep(.24)
                q.photo(q.folder/'space.png')
                mark('space')
            elif i==1:
                time.sleep(7.35)
            elif i==5:time.sleep(3.78)
            else:time.sleep(2.24)
        mark('middle')
        for n in range(6,33):
            q.sh(pair(.57,.52))
            confirmed(n)
            if n%4==0:
                # Advance using the visible Next button only while the celebration is playing.
                q.tap(xx,yy,.53)
                if not any(b.get('caption','').startswith('Önizle') for b in q.status('factory')['controls']):
                    raise AssertionError(('missing next',n))
        mark('last')
        time.sleep(.8)
        q.photo(q.folder/'yard.png')
        for i in range(33,37):
            q.sh(pair(.73,.58))
            confirmed(i)
            time.sleep(1.12)
            q.photo(q.folder/('stage%02d.png'%i))
        time.sleep(4.45)
        mark('cup')
        inspect('cup')
        q.check(q.save()['economy']['wallet']==2100 and q.save()['assists']['wallet']==128,'all 36 funded after campaign')
    finally:
        if proc.poll() is None:
            if q.sh('cat',f'/proc/{pid}/comm',check=False)=='screenrecord' and remote in q.sh('cat',f'/proc/{pid}/cmdline',check=False):
                q.sh('kill','-2',pid)
        proc.communicate(timeout=180)
        q.report['record_returncode']=proc.returncode
        if q.sh('stat','-c','%F',remote,check=False)=='regular file':
            size=int(q.sh('stat','-c','%s',remote))
            video.write_bytes(q.adb('exec-out','cat',remote,raw=True))
            digest=hashlib.sha256(video.read_bytes()).hexdigest()
            assert digest==q.sh('sha256sum',remote).split()[0] and video.stat().st_size==size and size>50000
            q.report['raw']={'sha256':digest,'bytes':size,'device_preview':q.sh('ls','-l',remote)}
            print(q.report['raw']['device_preview'],flush=True)
            if remote.startswith('/data/local/tmp/punch-pistler-') and remote.endswith('.mp4') and q.sh('realpath',remote)==remote and q.sh('stat','-c','%s',remote)==str(size):
                q.sh('rm',remote)
                assert q.sh(f'test ! -e {remote} && echo clean')=='clean'
    assert video.exists() and proc.returncode==0

def gallery():
    """Capture all paid stages at rest, including night after the automatic switch."""
    import cv2
    p=q.fixture('p300','tr',False,True,False)
    q.key('factory')
    q.check(q.sh('wm','size')=='Physical size: 1080x1920','unmodified portrait screen')
    rows=[]
    for i in range(9):
        prefix=f'{i+1:02d}-'
        ui=inspect(prefix+'0')
        preview=q.center(next(b['rect'] for b in ui['controls'] if b.get('caption','').startswith('Önizle')))
        x,y=preview
        previous=cv2.imread(str(q.folder/(prefix+'0.png')))[375:1185,45:1035]
        for n in range(1,5):
            amount=[300*(i+1),300+50*(i//2),400+50*((i+1)//2),500+50*i][n-1]
            assert any(c.get('caption')==f'Önizle · {amount} Jeton' for c in ui['controls'])
            q.sh(f'input tap {x} {y}; sleep 0.65; input tap {x+164} {y}; sleep 0.53')
            code=i*4+n
            after=q.save()
            q.check(len(after['economy']['circuits']['receipts'])==code and after['economy']['wallet']==p['economy']['wallet']-amount,'debit '+str(code))
            p=after
            if n==4 and i<8:
                select('‹')
            name=prefix+str(n)
            ui=inspect(name)
            pic=cv2.imread(str(q.folder/(name+'.png')))[375:1185,45:1035]
            diff=cv2.absdiff(pic,previous).max(axis=2)
            changed=int((diff>35).sum())
            rows.append(dict(world=i+1,tier=n,coins=amount,changed_pixels=changed))
            q.check(changed>2000,'visible model change '+str(code))
            previous=pic
        if i<8:select('›')
    q.check(p['economy']['wallet']==2100 and p['assists']['wallet']==128,'campaign-only earnings')
    q.report['scene_changes']=rows

def run(name):
    connect()
    q.setup(name)
    original=q.sh('wm','size'),q.sh('wm','density')
    resize=name in ['phone','tablet']
    if resize and original!=('Physical size: 1080x1920','Physical density: 360'):
        raise RuntimeError('Unexpected initial screen settings')
    q.report['passed']=False
    try:
        if resize:
            q.sh('am','force-stop',q.pkg)
            tablet=name=='tablet'
            q.sh('wm','size','1200x1920' if tablet else '720x1280')
            q.sh('wm','density',240 if tablet else 320)
            time.sleep(1.4)
            q.report['display']=[q.sh('wm','size'),q.sh('wm','density')]
            fit('en' if tablet else 'tr',tablet)
        elif name=='example':example()
        elif name=='visit':visit()
        elif name=='tour':tour()
        elif name=='gallery':gallery()
        else:raise ValueError(name)
        q.report['passed']=not any(q.report['layout'].values())
    finally:
        if resize:
            q.sh('am','force-stop',q.pkg)
            q.sh('wm','size','reset')
            q.sh('wm','density','reset')
            assert original==(q.sh('wm','size'),q.sh('wm','density'))
        q.finish()

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('scenarios',nargs='+',choices=['example','phone','tablet','visit','tour','gallery'])
    for item in parser.parse_args().scenarios: run(item)
