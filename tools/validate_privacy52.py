"""Real APK navigation. No taps on ads, purchase buttons, links, or mail."""
from validate_android52 import *
def sdk():
    pid=q.sh('pidof',pkg)
    assert pid.isdigit()
    raw=q.adb('logcat','-d','--pid='+pid,'-s','godot')
    q.check('SCRIPT ERROR' not in raw and 'ERROR:' not in raw,'No game errors')
    ev=[]
    for line in raw.splitlines():
        if 'PF_MOBILE:' not in line:continue
        row=json.loads(line.split('PF_MOBILE:')[-1])
        if row.get("kind") in ('consent','auth','ads','banner','interstitial','ad','store','services'):
            ev.append([row['kind'],row.get('status')])
    return ev
def scroll(label):
    for i in range(5):
        target=next(x for x in q.status('settings')['controls'] if x.get('caption')==label)
        y=q.center(target['rect'])[1]
        if 95<y<1770:
            q.hit(label)
            return
        q.sh('input','swipe',214,1542,214,570,397)
        time.sleep(.84)
    raise RuntimeError('Not in viewport')
def run(lang):
    connect()
    q.setup('services-'+lang)
    en=lang=='en'
    def txt(t,e):return e if en else t
    try:
        q.report['passed']=False
        q.report['sdk']={}
        base=q.fixture('fresh',lang,en,en,en)
        base['audience']['group']='unset'
        q.sh('am','force-stop',pkg)
        body=json.dumps(base,ensure_ascii=False,separators=(',',':'))
        blob=json.dumps(dict(payload=body,sha256=hashlib.sha256(body.encode()).hexdigest()),ensure_ascii=False).encode()
        for f in [q.FILE,q.FILE+'.bak']:
            q.sh('-T',f"run-as {pkg} sh -c 'cat > {f}'",stdin=blob)
        launch()
        first=cap("first","age")
        choices=[v for v in first["controls"] if "caption" in v]
        expected=["Under 13","13–17","18 or over"] if en else ["13 yaş altı","13–17 yaş","18 yaş ve üstü"]
        q.check([v['caption'] for v in choices]==expected,'exactly three age groups')
        q.check(all(v['enabled'] and v['caption_fits'] and v['rect'][2:]==choices[0]['rect'][2:] for v in choices),'equal age targets')
        q.sh("input","keyevent",4)
        time.sleep(.42)
        q.check(q.layout()['screen']=='age','back cannot bypass')
        q.hit(txt("13 yaş altı","Under 13"))
        cap("guest","home")
        q.key('shop')
        cap('blocked','choices')
        q.check(q.save()['audience']['group']=='child','age committed')
        q.report['sdk']['child']=sdk()
        q.check(all(e[0]=='store' for e in q.report['sdk']['child']),'no child ad/social callbacks')
        q.sh('am','force-stop',pkg)
        q.start()
        q.key("settings")
        settings=cap("child-settings","settings")
        q.check(not any(c.get("caption") in ("Destek","Support",q.msg("privacy_policy")) for c in settings['controls']),'no links')
        q.report['sdk']['child2']=sdk()
        q.check(all(e[0]=='store' for e in q.report['sdk']['child2']),'no callbacks after relaunch')
        q.fixture('adult-full12',lang,en,en,en)
        time.sleep(4)
        cap("adult","home")
        q.report['sdk']['adult']=sdk()
        q.key("shop")
        buttons=cap("shop","shop")["controls"]
        q.check(all(v.get("caption")!=txt("Reklamla kazan","Earn with ads") for v in buttons),"no unverified reward action")
        q.key('back')
        q.key('settings')
        cap("adult-settings","settings")
        scroll(txt("Destek","Support"))
        cap("support","support")
        q.key("back")
        scroll(q.msg("privacy_policy"))
        cap("privacy","support")
        q.key("back")
        scroll(txt("Hesap ve gizlilik","Account & privacy"))
        controls=cap("account","account")["controls"]
        q.check(all(v.get("caption") not in ("Apple ile giriş","Google ile giriş","Sign in with Apple","Sign in with Google") for v in controls),"offline account actions hidden")
        q.hit(txt("Hesabımı sil · Bilgi","Account deletion · Help"))
        cap("deletion","support")
        q.key("back")
        q.hit(txt("Reklam bildir","Report an ad"))
        cap("report","report")
        q.key('back')
        q.hit(txt("Reklam tercihleri","Ad choices"))
        cap("choices","choices")
        q.hit(txt("Reklam isteğini durdur","Stop ad requests"))
        cap("stopped","choices")
        q.check(q.save()['audience']=={'group':'adult','version':2},'ad withdrawal saved')
        q.sh('am','force-stop',pkg)
        q.start()
        time.sleep(1)
        q.report['sdk']['withdrawn']=sdk()
        q.check(all(e[0]=='store' for e in q.report['sdk']['withdrawn']),'no ad callbacks after opt-out')
        q.report['passed']=not any(q.report['layout'].values())
    finally:
        q.sh('am','force-stop',pkg)
        print(q.report['sdk'])
        q.finish()
if __name__=='__main__':
    for lang in sys.argv[1:]:run(lang)
