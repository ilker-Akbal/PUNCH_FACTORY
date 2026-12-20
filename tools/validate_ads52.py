"""Google official test IDs only. No clicks or taps on ad surfaces."""
from validate_privacy52 import *
def verify(measure=False,reference=None):
    connect()
    q.setup('test-ads')
    try:
        q.report['passed']=False
        from service_config import internal
        from zipfile import ZipFile
        with ZipFile(q.APK) as apk:
            internal(json.loads(apk.read('assets/data/mobile_services.json')))
        doc=json.loads((D/'fixtures/adult-p3.json').read_text('utf8'))
        row=json.loads(doc['payload'])
        assert row['completed']==[1,2,3] and row['audience']=={'version':1,'group':'adult'}
        row['ad_progress']['count']=3
        doc['payload']=json.dumps(row,ensure_ascii=False,separators=(',',':'))
        doc['sha256']=hashlib.sha256(doc['payload'].encode()).hexdigest()
        (D/'fixtures/third.json').write_text(json.dumps(doc),encoding='utf8')
        q.fixture('third')
        before=q.status('home')
        def wait_for(what,limit=30):
            end=time.monotonic()+limit
            while time.monotonic()<end:
                ev=sdk()
                if any(x[0]==what and x[1] in ('ready','failed','open','unavailable') for x in ev):break
                time.sleep(1)
            print(what,ev,flush=True)
            q.report[what]=ev
            return ev
        events=wait_for('banner')
        after=cap('menu','home')
        q.check([v.get('rect') for v in before['controls'] if 'caption' in v]==[v.get('rect') for v in after['controls'] if 'caption' in v],'no banner reflow')
        assert ['consent','requested'] in events
        q.key('play_order',4,w=1)
        ui=cap('board','game')
        for i,move in enumerate(q.levels[3]['solution']):
            assert q.layout()['screen']=='game' and q.save()['active']['level_id']==4
            q.tap(*q.tile(ui,move['x'],move['y']),2.05)
            if i<2:assert len(q.save()['active']['history'])==i+1
        cap('result','result')
        assert q.save()['ad_progress']['count']==4
        events=wait_for('interstitial')
        saved=q.save()
        if measure:
            q.report.update(rep=measure,package=pkg,condition=q.sh('wm','size'),density=q.sh('wm','density'),scenes={})
            assert q.report['condition']=='Physical size: 1080x1920' and q.report['density']=='Physical density: 360'
            measure_window('ad_before',lambda:None)
        q.key('next',w=1.7,screen='result')
        ev=sdk()
        q.report['opened']=ev
        if ['ad','open'] in ev:
            q.photo(q.folder/'fullscreen.png')
            q.check(saved==q.save(),'no reward on open')
            time.sleep(6)
            # Use only the SDK's visible, enabled dismiss control. Never infer
            # a hit location on the creative or tap content.
            import xml.etree.ElementTree as ET
            from re import findall
            q.photo(q.folder/'after-countdown.png')
            current=q.sh("dumpsys window | grep mCurrentFocus")
            if q.pkg in current and "AdActivity" in current:
                # The AVD's web overlay exposes no accessible dismiss node.
                # Match only the reviewed SDK X, twice, in the same test build.
                import cv2,numpy as np
                original=next((f for f in q.ROOT.glob("test-ads-*/after-countdown.png")
                               if hashlib.sha256(f.read_bytes()).hexdigest()=="136b5c72cab52be2af9a1f1e3bef9373de77466987b6dea9c4191db6e2877219"),None)
                if not original and reference is not None and hashlib.sha256(reference.read_bytes()).hexdigest()=="136b5c72cab52be2af9a1f1e3bef9373de77466987b6dea9c4191db6e2877219":
                    original=reference
                if not original:raise RuntimeError("Dismiss control needs visual review")
                img=cv2.imread(str(original))
                assert img.shape[:2]==(1920,1080)
                icon=img[18:90,990:1062]
                assert icon.std()>40
                for _ in (1,2):
                    now=cv2.imdecode(np.frombuffer(q.adb("exec-out","screencap","-p",raw=True),np.uint8),1)
                    assert img.shape==now.shape and cv2.absdiff(icon,now[18:90,990:1062]).mean()<1.5
                    assert cv2.absdiff(img[:50,470:615],now[:50,470:615]).mean()<1.5
                current=q.sh("dumpsys window | grep mCurrentFocus")
                if q.pkg in current and "AdActivity" in current:q.tap(1026,54,.8)
            time.sleep(4)
            ev=sdk()
        q.report['final']=ev
        q.report['continued']=q.layout()['screen']=='game' and q.save()['active'].get('level_id')==5
        if q.report['continued']:cap('level5','game')
        if measure and q.report['continued'] and ['ad','open'] in ev and ['ad','closed'] in ev:
            measure_window('ad_after',lambda:None)
        q.report['passed']=q.report['continued'] and not any(q.report['layout'].values())
        print(ev,q.report['continued'],flush=True)
    finally:
        q.sh('am','force-stop',pkg)
        q.finish()
if __name__=='__main__':verify()
