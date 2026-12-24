extends RefCounted
## Only the isolated TestFlight save may contain this journal. No StoreKit
## receipt, cloud command, SSV ticket or transferable entitlement is created.
const IOS={
	"app_id":"ca-app-pub-3940256099942544~1458002511",
	"banner":"ca-app-pub-3940256099942544/2435281174",
	"interstitial":"ca-app-pub-3940256099942544/4411468910",
	"rewarded":"ca-app-pub-3940256099942544/1712485313"
}

static func test_only(slots):
	if IOS.is_empty():return false
	for unit in slots.values():
		if not str(unit).begins_with(IOS["app_id"].split("~")[0]):return false
	return true

static func verified_units(u):
	if not u is Dictionary or u.size()!=3:return false
	for key in ["banner","interstitial","rewarded"]:
		if not u.get(key) is String:return false
	return (u.banner+"|"+u.interstitial+"|"+u.rewarded).sha256_text()=="937494680857f3ab4b704d6d40227583600f6ef449d60966d82ca1c471e16e3b"

static func official(config):
	var slots=config.get("ad_slots",{})
	return config.get("environment")=="official_test_ads" and config.get("tracking")==false and config.get("live_traffic")==false and slots.get("environment")=="official_test_ads" and slots.get("live_traffic")==false and slots.get("ios")==IOS and config.get("ios_rewarded_unit")==IOS.get("rewarded","")

static func empty():
	return {"until":0,"grants":{},"uses":{}}

static func totals(e):
	var out={"coins":0,"diamond":0,"hint":0,"undo":0}
	var journal=e.get("ad_trial",empty())
	for entry in journal.grants.values():
		match entry.slot:
			"coins":out.coins+=300
			"daily_bonus":out.coins+=50
			_:out[entry.slot]+=1
	for use in journal.uses.values():out[use.kind]-=1
	return out

static func valid(e):
	var j=e.get("ad_trial")
	if not j is Dictionary or not j.get("until") is int or j.until<0:return false
	if j.has("owner"):
		if j.size()!=4 or not j.owner is String or j.owner.length()!=64 or not j.owner.is_valid_hex_number(false):return false
	elif j.size()!=3:return false
	if not j.get("grants") is Dictionary or not j.get("uses") is Dictionary:return false
	var counts={}
	var series={}
	var times=[]
	for key in j.grants:
		var r=j.grants[key]
		if not key is String or key.length()!=64 or not key.is_valid_hex_number(false):return false
		if not r is Dictionary or r.size()!=3 or not AdPolicy.LIMITS.has(r.get("slot")):return false
		if not r.get("at") is int or r.at<=0 or r.at+AdPolicy.GAP>j.until:return false
		if not r.get("series") is String:return false
		if r.slot=="daily_bonus":
			if series.has(r.series) or not e.get("daily_rewarded_ids") is Array or not ("daily:"+r.series) in e.daily_rewarded_ids:return false
			series[r.series]=true
		elif r.series!="":return false
		times.append(r.at)
		var day=r.at/86400
		if not counts.has(day):counts[day]={}
		counts[day][r.slot]=counts[day].get(r.slot,0)+1
		if counts[day][r.slot]>AdPolicy.LIMITS[r.slot]:return false
	times.sort()
	for i in range(1,times.size()):
		if times[i]-times[i-1]<AdPolicy.GAP:return false
	for key in j.uses:
		var use=j.uses[key]
		if not key is String or not use is Dictionary or use.size()!=1 or use.get("kind") not in ["hint","undo"]:return false
	var assets=totals(e)
	return assets.hint>=0 and assets.undo>=0

static func quota(e,now):
	var j=e.get("ad_trial",empty())
	var q={"valid":true,"utc_day":now/86400,"remaining":AdPolicy.DAILY,"next_fullscreen_s":j.until,"used":{},"series":[]}
	for slot in AdPolicy.LIMITS:q.used[slot]=0
	for r in j.grants.values():
		if r.at/86400==q.utc_day:
			q.used[r.slot]+=1
			q.remaining-=1
		if r.slot=="daily_bonus":q.series.append(r.series)
	return q

static func award(profile,id,slot,at,day):
	var e=profile.economy
	if not e.has("ad_trial") or id.length()!=32 or not id.is_valid_hex_number(false):return false
	var key=id.sha256_text()
	if e.ad_trial.grants.has(key) or not AdPolicy.LIMITS.has(slot):return false
	if slot=="daily_bonus" and (profile.modes.daily.get("day")!=day or profile.modes.daily.get("status")!="COMPLETE"):return false
	e.ad_trial.grants[key]={"slot":slot,"at":at,"series":day}
	if not valid(e):
		e.ad_trial.grants.erase(key)
		return false
	match slot:
		"coins":e.wallet+=300
		"daily_bonus":e.wallet+=50
		"diamond":profile.assists.wallet+=1
	return true
