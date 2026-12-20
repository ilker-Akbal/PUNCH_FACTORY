"""Versioned API factory for a private HTTPS service. No deployed endpoint or public database."""
import time
import reconcile
import re
from fastapi import FastAPI,Request
from fastapi.responses import JSONResponse
from fastapi.concurrency import run_in_threadpool
from ledger import Book, check, BUNDLE, OFFERS, digest

def application(db,identity,stores,verifier,units,scope,clock=time.time,game=None):
    app=FastAPI(docs_url=None,redoc_url=None,openapi_url=None)
    def chain():
        return Book(db,environment=scope,units=units)

    def command(path,data,bearer):
        check(isinstance(data,dict) and bearer.startswith('Bearer ') and len(bearer)<16384,'auth')
        claims=identity.verify(bearer[7:])
        uid=claims['uid']
        now=int(clock())
        check(isinstance(uid,str) and 0<len(uid)<=128 and
              claims['firebase']['sign_in_provider'] in ('apple.com','google.com'),"provider")
        check(type(claims.get('auth_time')) is int and 0<claims['auth_time']<=now,"authentication")
        check(path in {'session','sync','progress','quota','purchase','spend','delete','merge','reserve','cancel'},'operation')
        if path in ('session','sync','progress','quota'):
            check(not data,'unexpected_payload')
        check(not {"uid","amount","owner","balance","credential","now"} & data.keys(),"unexpected_fields")
        book=chain()
        try:
            # This reference backend has no trusted edge market lookup. Never
            # infer advertising permission from ordinary provider sign-in.
            ordinary = "eligible_adult" not in claims and "ads_allowed" not in claims
            if path=="session" and not ordinary:
                book.db.execute("INSERT OR IGNORE INTO access_overrides SELECT owner FROM accounts WHERE owner=?",(uid,))
            standard = ordinary and not book.one("SELECT 1 FROM access_overrides WHERE owner=?",uid)
            check(path=="delete" or standard or claims.get("eligible_adult") is True,"eligibility_not_verified")
            if path=='session':
                check(not data,"session")
                handle=book.login(uid,claims['auth_time'])
                if not ordinary:
                    book.db.execute("INSERT OR IGNORE INTO access_overrides(owner) VALUES(?)",(uid,))
                linked=claims['firebase'].get('identities',{})
                return dict(account=handle,apple_linked=bool(linked.get('apple.com')) or claims['firebase']['sign_in_provider']=='apple.com',provider=claims["firebase"]["sign_in_provider"].split('.')[0],
                            wallet=book.wallet(uid),progress=book.progress(uid),built=book.built(uid))
            if path=='delete':
                check(set(data)=={'code'} and isinstance(data["code"],str) and len(data["code"])<=8192
                      and 0<=now-claims['auth_time']<=300,"recent_auth")
                if hasattr(identity,'require_erasable'):
                    identity.require_erasable(uid,data["code"])
                book.erase(uid,now,lambda:identity.erase(uid,data["code"]))
                return {"deleted":True}
            handle=book.owner(uid)
            if path=='quota':
                check(not data and claims.get("ads_allowed") is True,"consent")
                return book.quota(uid,now)
            if path=="reserve":
                check(claims.get('ads_allowed') is True and set(data)=={'slot','day','platform'},"consent")
                return dict(ticket=book.reserve(uid,data['platform'],data['slot'],now,data["day"] or None))
            if path=="cancel":
                # A client report is not proof that an impression was never shown.
                check(set(data)=={'ticket'},'ticket')
                ticket=data['ticket']
                check(book.one("SELECT 1 FROM rewards WHERE owner=? AND ticket=?",uid,ticket),"ticket")
                if game and game.never_presented(ticket):
                    return {"cancelled":book.confirmed_unshown(uid,ticket)}
                return {"cancelled":False}
            if path=="purchase":
                check(set(data)=={'platform','proof'},"proof")
                provider=data["platform"]
                fact=stores[provider].transaction(data['proof'],handle)
                reconcile.apply(book,uid,provider,fact,now)
                return {"wallet":book.wallet(uid),"verified":not fact.revoked,"product":fact.sku,
                        "transaction":digest(fact.tx)}
            if path=="spend":
                check(set(data)=={"command","action"} and isinstance(data["action"],dict),"command")
                action=data["action"]
                check(set(action)=={"city_step"} and re.fullmatch("[a-f0-9]{32}",data["command"]),"action")
                book.city_build(uid,data["command"],action["city_step"],now)
            elif path=="merge":
                check(game and set(data)=={"choice","snapshot","rev"} and type(data["rev"]) is int,"game_required")
                clean=game.verify_snapshot(uid,data["snapshot"])
                return book.merge(uid,data["rev"],clean,data["choice"])
            elif path=="progress":return book.progress(uid)
            else:check(path=="sync" and not data,"invalid_operation")
            return {"wallet":book.wallet(uid),"built":book.built(uid)}
        finally:book.db.close()

    @app.post("/v1/{operation}")
    async def post(operation:str,request:Request):
        try:
            check(request.headers.get("content-type","").split(";")[0]=="application/json","format")
            check(0<int(request.headers.get("content-length","0"))<131072,"length")
            raw=bytearray()
            async for part in request.stream():
                check(len(raw)+len(part)<131072,"size")
                raw.extend(part)
            check(len(raw)==int(request.headers['content-length']),"incomplete")
            import json
            def unique(fields):
                check(len(fields)==len(dict(fields)), "duplicate_fields")
                return dict(fields)
            data=json.loads(raw,object_pairs_hook=unique)
            return await run_in_threadpool(command,operation,data,request.headers.get("Authorization",""))
        except Exception:
            return JSONResponse({"error":"operation_denied"},status_code=403)
    @app.get("/v1/ssv")
    def ssv(request:Request):
        try:
            ticket,tx,suffix,item,qty,earned=verifier.verify(request.scope['query_string'])
            allowed=[u for platform in units.values() for u in platform.values() if u.split('/')[-1]==suffix]
            check(len(allowed)==1 and
                  (scope=="Production" or (scope=="Test" and allowed[0].startswith("test/"))),"unit_scope")
            book=chain()
            try:book.verified_ssv(ticket,tx,allowed[0],item,qty,earned,int(clock()))
            finally:book.db.close()
            return {"accepted":True}
        except Exception:
            return JSONResponse({"error":"rejected"},status_code=400)
    return app
