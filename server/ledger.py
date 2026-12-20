"""Internal transaction boundary. Only normalized facts from the trusted adapters enter here."""
from datetime import date
import uuid,time
from contextlib import contextmanager
import hashlib
import json
import secrets
import sqlite3
from pathlib import Path

HERE=Path(__file__).resolve().parent
RULES=json.loads((HERE/"policy.json").read_text("utf8"))
OFFERS=RULES["rewards"]
CATALOG=json.loads((HERE.parent/"data/store_catalog.json").read_text("utf8"))
PACKS={p["id"]:p for p in CATALOG["consumables"]}
BUNDLE="com.ilkerakbal.punchfactory"
ASSETS=("coins","diamonds","hint","undo")

def check(ok, label):
    if not ok:
        raise ValueError(label)

def ident(s):
    return isinstance(s,str) and 0 < len(s) <= 8192 and s.strip() == s

def digest(label):
    return hashlib.sha256(label.encode()).hexdigest()

class Book:
    def __init__(self, filename=":memory:", *, units=None, environment="Test"):
        self.units=units or {}
        self.environment=environment
        check(environment in ("Sandbox","PlayTest","Production","Test"),"environment")
        self.db=sqlite3.connect(filename, isolation_level=None, timeout=5)
        self.db.row_factory=sqlite3.Row
        self.db.executescript("""
        PRAGMA foreign_keys=ON;
        PRAGMA secure_delete=ON;
        CREATE TABLE IF NOT EXISTS scope(environment TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS accounts(owner TEXT PRIMARY KEY, handle TEXT UNIQUE, cooldown INTEGER DEFAULT 0, deleting INTEGER DEFAULT 0);
        CREATE TABLE IF NOT EXISTS access_overrides(owner TEXT PRIMARY KEY);
        CREATE TABLE IF NOT EXISTS series(owner TEXT, series TEXT, PRIMARY KEY(owner,series));
        CREATE TABLE IF NOT EXISTS saves(owner TEXT PRIMARY KEY, rev INTEGER, state TEXT, previous TEXT);
        CREATE TABLE IF NOT EXISTS removed(key TEXT PRIMARY KEY, until INTEGER);
        CREATE TABLE IF NOT EXISTS erased_sessions(subject TEXT PRIMARY KEY, erased INTEGER);
        CREATE TABLE IF NOT EXISTS queue(key TEXT PRIMARY KEY, owner TEXT, kind TEXT, since INTEGER, attempts INTEGER DEFAULT 0);
        CREATE TABLE IF NOT EXISTS entries(
            key TEXT PRIMARY KEY, owner TEXT NOT NULL, asset TEXT NOT NULL,
            delta INTEGER NOT NULL CHECK(delta != 0), source TEXT NOT NULL,
            ref TEXT NOT NULL, event_time INTEGER NOT NULL);
        CREATE INDEX IF NOT EXISTS by_owner ON entries(owner,asset);
        CREATE TABLE IF NOT EXISTS rewards(
            ticket TEXT PRIMARY KEY, owner TEXT NOT NULL, platform TEXT NOT NULL,
            slot TEXT NOT NULL, bucket INTEGER NOT NULL, series TEXT, created INTEGER NOT NULL,
            event TEXT UNIQUE, UNIQUE(owner,series));
        CREATE INDEX IF NOT EXISTS by_day ON rewards(owner,bucket,slot);
        """)
        with self.tx():
            self.db.execute("INSERT OR IGNORE INTO scope VALUES(?)",(environment,))
            check(self.one("SELECT count(*) FROM scope")[0]==1,"environment")
    def login(self,uid,authenticated_at=None):
        check(ident(uid) and len(uid)<=128,"uid")
        with self.tx():
            if authenticated_at is not None:
                prior=self.one("SELECT erased FROM erased_sessions WHERE subject=?",digest(uid))
                check(not prior or authenticated_at>prior[0],"stale_login")
            self.db.execute("INSERT OR IGNORE INTO accounts(owner,handle) VALUES(?,?)",(uid,str(uuid.uuid4())))
            return self.owner(uid)
    def owner(self,uid):
        r=self.one("SELECT * FROM accounts WHERE owner=? AND deleting=0",uid)
        check(r is not None,"account_inactive")
        return r["handle"]
    def wallet(self,uid):
        self.owner(uid)
        return {k:max(0,self.balance(uid,k)) for k in ASSETS}
    def quota(self,uid,now):
        self.owner(uid)
        counts={k:0 for k in OFFERS}
        for slot,n in self.db.execute("SELECT slot,count(*) FROM rewards WHERE owner=? AND bucket=? GROUP BY slot",(uid,now//86400)):
            counts[slot]=n
        dates=[r[0] for r in self.db.execute("SELECT series FROM series WHERE owner=? EXCEPT SELECT series FROM rewards WHERE owner=?",(uid,uid))]
        return dict(now_s=now,utc_day=now//86400,reset_s=(now//86400+1)*86400,
                    remaining=RULES['utc_daily_total']-sum(counts.values()),used=counts,valid=True,series=dates,
                    next_fullscreen_s=self.one("SELECT cooldown FROM accounts WHERE owner=?",uid)[0])
    def mark_daily(self,uid,day,now):
        check(date.fromisoformat(day).isoformat()==day and day<=time.strftime("%Y-%m-%d",time.gmtime(now)),"date")
        with self.tx():
            self.owner(uid)
            self.db.execute("INSERT OR IGNORE INTO series VALUES(?,?)",(uid,day))
    def merge(self,uid,rev,local,choice):
        # Sync nonfinancial fields only. The caller validates board legality against FactoryRules.
        check(choice in ("local","remote","rollback"),"explicit_choice")
        with self.tx():
            self.owner(uid)
            row=self.one("SELECT rev,state,previous FROM saves WHERE owner=?",uid)
            check((row[0] if row else 0)==rev,"conflict")
            original=json.loads(row[1]) if row else {}
            if choice=="rollback":
                check(row and row[2],"no_backup")
                selected=json.loads(row[2])
            else:
                check(choice!="remote" or row,"no_remote")
                selected=local if choice=="local" else original
            check(set(selected)=={"completed","board","settings"} and isinstance(selected["completed"],list),"snapshot")
            ids=original.get("completed",[])+local["completed"]
            check(len(ids)<=600 and all(type(i) is int and 1<=i<=300 for i in ids),"ids")
            selected={**selected,"completed":sorted(set(ids))}
            self.db.execute("INSERT OR REPLACE INTO saves VALUES(?,?,?,?)",(uid,rev+1,json.dumps(selected),row[1] if row else None))
            return {"rev":rev+1,"state":selected}
    def progress(self,uid):
        self.owner(uid)
        row=self.one("SELECT rev,state FROM saves WHERE owner=?",uid)
        return {"rev":row[0],"state":json.loads(row[1])} if row else {"rev":0,"state":{}}
    @contextmanager
    def tx(self):
        self.db.execute("BEGIN IMMEDIATE")
        try:
            yield
            self.db.execute("COMMIT")
        except BaseException:
            if self.db.in_transaction:
                self.db.execute("ROLLBACK")
            raise
    def one(self,q,*p):
        return self.db.execute(q,p).fetchone()
    def balance(self,uid,asset):
        return self.one("SELECT COALESCE(SUM(delta),0) FROM entries WHERE owner=? AND asset=?",uid,asset)[0]
    def _entry(self,key,uid,asset,delta,source,ref,now):
        check(ident(uid) and type(now) is int and now>0, "identity_or_clock")
        self.owner(uid)
        check(not self.one("SELECT key FROM removed WHERE key=?",key),"deleted_tx")
        prior=self.one("SELECT owner,asset,delta,source,ref FROM entries WHERE key=?",key)
        attrs=(uid,asset,delta,source,ref)
        if prior:
            check(tuple(prior)==attrs,"conflicting_replay")
            return False
        check(source=="refund" or delta>0 or self.balance(uid,asset)+delta>=0,"insufficient")
        self.db.execute("INSERT INTO entries VALUES(?,?,?,?,?,?,?)",(key,*attrs,now))
        return True
    def verified_purchase(self,uid,platform,server_tx,sku,server_bundle,environment,now):
        # Requires prior verification of a single, paid, non-revoked item and owner.
        # Test and live providers never share a ledger.
        check(platform in ("ios","android") and environment==self.environment and server_bundle==BUNDLE,"scope")
        check(sku in PACKS and ident(server_tx),"sku_or_transaction")
        item=PACKS[sku]
        with self.tx():
            key="iap:"+platform+":"+digest(server_tx)
            check(not self.one("SELECT 1 FROM entries WHERE key=?","refund:"+key),"refunded")
            return self._entry(key,uid,item["currency"],
                               item["amount"],"purchase",sku,now)
    def city_build(self,uid,command,step,now):
        # Mirrors CircuitBook.price(). Coins and the permanent step share one row.
        check(type(step) is int and 0<=step<36 and ident(command),"step")
        world,part=divmod(step,4)
        cost=(300*(world+1),300+50*(world//2),400+50*((world+1)//2),500+50*world)[part]
        with self.tx():
            self.owner(uid)
            key="build:"+digest(uid)+":"+digest(command)
            prior=self.one("SELECT ref FROM entries WHERE key=?",key)
            ref="city:"+str(step)
            if prior:
                check(prior[0]==ref,"idempotency_conflict")
                return False
            count=self.one("SELECT count(*) FROM entries WHERE owner=? AND source='city'",uid)[0]
            check(count==step,"step_conflict")
            return self._entry(key,uid,"coins",-cost,"city",ref,now)
    def built(self,uid):
        self.owner(uid)
        return self.one("SELECT count(*) FROM entries WHERE owner=? AND source='city'",uid)[0]
    def verified_spend(self,uid,command,asset,cost,ref,now):
        # Only the server's own catalog / validated move may determine cost and ref.
        check(ident(uid) and ident(command) and ident(ref) and type(cost) is int and cost>0,"bad_spend")
        check(asset in ("coins","diamonds","hint","undo"),"asset")
        with self.tx():
            return self._entry("spend:"+digest(uid)+":"+digest(command),uid,asset,-cost,"spend",ref,now)
    def reserve(self,uid,platform,slot,now,eligible_daily=None):
        # Called after identity, age, ad eligibility and consent gates, ready creative,
        # full-screen cooldown and explicit click. Server supplies completion day.
        check(ident(uid) and platform in self.units and slot in OFFERS and type(now) is int and now>0,"context")
        daily=slot=="daily_bonus"
        check((daily and ident(eligible_daily)) or (not daily and eligible_daily is None),"daily_eligibility")
        day=now//86400
        with self.tx():
            self.owner(uid)
            if daily:check(self.one("SELECT 1 FROM series WHERE owner=? AND series=?",uid,eligible_daily),"missing_series")
            check(self.one("SELECT cooldown FROM accounts WHERE owner=?",uid)[0]<=now,"cooldown")
            row=self.one("SELECT count(*),coalesce(sum(slot=?),0) FROM rewards WHERE owner=? AND bucket=?",slot,uid,day)
            check(row[0]<RULES["utc_daily_total"] and row[1]<OFFERS[slot]["daily"],"limit")
            check(not self.one("SELECT 1 FROM rewards WHERE owner=? AND series=?",uid,eligible_daily),"daily_used")
            last=self.one("SELECT max(created) FROM rewards WHERE owner=?",uid)[0]
            check(last is None or now-last>=RULES["fullscreen_cooldown_s"],"cooldown")
            token=secrets.token_urlsafe(32)
            self.db.execute("INSERT INTO rewards VALUES(?,?,?,?,?,?,?,NULL)",(token,uid,platform,slot,day,eligible_daily,now))
            self.db.execute("UPDATE accounts SET cooldown=? WHERE owner=?",(now+120,uid))
            return token
    def confirmed_unshown(self,uid,token):
        # Only for a trusted cancellation before showing. Never from app close or timeout.
        with self.tx():
            r=self.one("SELECT created FROM rewards WHERE ticket=? AND owner=? AND event IS NULL",token,uid)
            if not r:return False
            self.db.execute("UPDATE accounts SET cooldown=0 WHERE owner=? AND cooldown=?",(uid,r[0]+120))
            return self.db.execute("DELETE FROM rewards WHERE ticket=? AND owner=? AND event IS NULL",(token,uid)).rowcount==1
    def verified_ssv(self,token,transaction_id,ad_unit_id,item,qty,earned_at,received_at):
        # Adapter verifies Google signature on ORIGINAL callback and normalizes unit ID.
        # Quota belongs to the day of reservation, even for a delayed callback.
        check(ident(token) and ident(transaction_id) and type(qty) is int,"invalid_event")
        check(type(earned_at) is int and type(received_at) is int and earned_at<=received_at+60,"time")
        with self.tx():
            r=self.one("SELECT * FROM rewards WHERE ticket=?",token)
            check(r and r["created"]-60<=earned_at<=r["created"]+3600,"ticket_or_window")
            offer=OFFERS[r["slot"]]
            check((ad_unit_id,item,qty)==(self.units[r["platform"]][r["slot"]],offer["item"],offer["qty"]),"ad_mismatch")
            key="ssv:"+digest(transaction_id)
            check(r["event"] is None or r["event"]==key,"ticket_used")
            fresh=self._entry(key,r["owner"],offer["credit"],offer["qty"],"reward",digest(token),received_at)
            self.db.execute("UPDATE rewards SET event=? WHERE ticket=?",(key,token))
            return fresh


    def refund(self,platform,transaction,now):
        key="iap:"+platform+":"+digest(transaction)
        with self.tx():
            row=self.one("SELECT * FROM entries WHERE key=?",key)
            check(row,"unknown_purchase")
            return self._entry("refund:"+key,row["owner"],row["asset"],-row["delta"],"refund",key,now)
    def grant(self,uid,grant_id,kind,amount,now):
        check(kind in ASSETS and type(amount) is int and amount>0,"bad_grant")
        with self.tx():return self._entry("gift:"+digest(grant_id),uid,kind,amount,"gift","promotion",now)
    def pending(self,now):
        # Never release timed-out impressions. A late authentic callback can still settle.
        self.db.execute("INSERT OR IGNORE INTO queue(key,owner,kind,since) SELECT ticket,owner,'ssv',created FROM rewards WHERE event IS NULL AND created<?",(now-3600,))
        self.db.execute("DELETE FROM queue WHERE kind='ssv' AND key IN(SELECT ticket FROM rewards WHERE event IS NOT NULL)")
        self.db.execute("DELETE FROM removed WHERE until<?",(now,))
        self.db.execute("DELETE FROM erased_sessions WHERE erased<?",(now-86400,))
        return self.db.execute("SELECT kind,count(*) FROM queue GROUP BY kind").fetchall()
    def erase(self,uid,now,revoke):
        # Block new credits immediately. Retain only detached transaction digests on success.
        with self.tx():
            check(self.one("SELECT owner FROM accounts WHERE owner=?",uid),"account_absent")
            self.db.execute("UPDATE accounts SET deleting=1 WHERE owner=?",(uid,))
            self.db.execute("INSERT OR IGNORE INTO queue(key,owner,kind,since) VALUES(?,?,?,?)",("erase:"+uid,uid,"erase",now))
        revoke()
        with self.tx():
            self.db.execute("INSERT OR REPLACE INTO erased_sessions VALUES(?,?)",(digest(uid),now))
            self.db.execute("INSERT OR IGNORE INTO removed SELECT key,? FROM entries WHERE owner=? AND source IN ('purchase','reward')",(now+180*86400,uid))
            for table in ["access_overrides","entries","accounts","saves","queue","series","rewards"]:
                self.db.execute("DELETE FROM "+table+" WHERE owner=?",(uid,))
    def backup(self,filename):
        # Caller supplies a protected volume outside the application and web roots.
        with Path(filename).open("xb"):pass
        dest=sqlite3.connect(filename)
        try:self.db.backup(dest)
        finally:dest.close()
