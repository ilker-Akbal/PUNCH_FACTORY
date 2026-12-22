extends SceneTree
const Rules = preload("res://scripts/core/ad_policy.gd")
var tests := 0
var failures := 0
func check(ok: bool, tag: String) -> void:
	tests += 1
	if not ok:
		failures += 1
		printerr("FAIL ",tag)

func _initialize() -> void:
	var c := {"age_checked":true, "audience":"adult", "platform":"ios", "territory_ok":true,
	"consent_checked":true, "can_request":true, "policy_enabled":true, "online":true,
	"foreground":true, "clear_screen":true, "config_ok":true, "no_fullscreen":true,
	"loaded":true, "screen":"campaign_result", "transition":"continue","has_next":true,
	"tutorial":false,"result_saved":true,"safe_slot":true,"now_s":86410,
	"next_fullscreen_s":86410, "identity_ok":true, "earned_day_eligible":true}
	var q := {"valid":true,"utc_day":1,"used":{"coins":0,"diamond":0,"hint":0,"undo":0,"daily_bonus":0}}
	var rule={"approved":true,"min_version":16,"age_signal":"not_required"}
	var reviewed={"markets":{"TR":{"ios":rule}}}
	check(Rules.territory(reviewed,"ios",16,"TR"),"approved OS")
	check(not Rules.territory(reviewed,"ios",15,"TR"),"older OS")
	check(not Rules.territory(reviewed,"ios",16,"XX"),"unlisted")
	check(not Rules.territory(reviewed,"android",16,"TR"),"platform mismatch")
	for requirement in ["adult","verified","child",null]:
		rule.age_signal=requirement
		check(not Rules.territory(reviewed,"ios",26,"TR"),"declaration cannot grant ads")
	check(Rules.INTERSTITIAL_GAP==60 and Rules.GAP==120,"independent 60/120 second intervals")
	c.next_fullscreen_s=86460
	c.now_s=86459
	check(not Rules.interstitial(c,true),"59 seconds protected")
	c.now_s=86460
	check(Rules.interstitial(c,true) and not Rules.interstitial(c,false),"60 seconds only with new trigger")
	c.next_fullscreen_s=86410
	c.now_s=86410
	var s := Rules.initial([])
	var opportunities := 0
	for level in range(1,301):
		var r := Rules.advance(s,"campaign",level,true)
		check(not s.seen.has(str(level)),"input stays unchanged")
		check(r.trigger == (level % 3 == 0),"cadence")
		c.has_next = level < 300
		if Rules.interstitial(c, r.trigger):
			opportunities += 1
		s = r.state
		check(not Rules.advance(s,"campaign",level,true).trigger,"duplicate")
		check(Rules.advance(s,"campaign",level,false).state==s,"replay")
	check(opportunities==99,"final level has no next")
	c.has_next=true
	s=Rules.initial([1,2,3,4,5])
	check(Rules.advance(s,"campaign",4,true).state.count==0,"migration")
	for mode in ["daily","rush","endless","campaign_bad"]:
		check(Rules.advance(s,mode,21,true).state == s,mode)
	for k in c:
		if k in ["safe_slot","earned_day_eligible","identity_ok"]:
			continue
		var partial := c.duplicate()
		partial.erase(k)
		check(not Rules.interstitial(partial,true),"missing "+k)
	for key in ["age_checked","consent_checked","online","clear_screen","territory_ok","platform","transition","result_saved","has_next","tutorial","screen","loaded","foreground","can_request","no_fullscreen","config_ok","policy_enabled"]:
		for bad in [1,"true",null,{}]:
			var invalid := c.duplicate()
			invalid[key]=bad
			check(not Rules.interstitial(invalid,true),"invalid "+key)
	for audience in ["unknown","teen","child","",false,1]:
		var u := c.duplicate()
		u.audience=audience
		check(not Rules.can_request(u),"age request")
		check(not Rules.interstitial(u,true),"age full")
		u.screen="home"
		check(not Rules.banner(u),"age banner")
		u.screen="shop"
		check(not Rules.offer(u,"undo",q).show,"age offer")
	c.platform="android"
	c.now_s=86409
	check(not Rules.interstitial(c,true),"cooldown")
	c.now_s=86410
	check(Rules.interstitial(c,true),"boundary")
	check(not Rules.interstitial(c,false),"no retroactive trigger")
	for name in ["levels","home","collection","board","rush","pause","shop","daily_result","campaign_result","tutorial","loss","factory","purchase"]:
		c.screen=name
		check(Rules.banner(c)==(name in ["home","levels","collection"]),name)
		c.safe_slot=false
		check(not Rules.banner(c),"unsafe")
		c.safe_slot=true
	c.screen="shop"
	for slot in ["coins","diamond","hint","undo","daily_bonus","missing"]:
		var a := Rules.offer(c,slot,q)
		check(a.show == (slot in ["coins","diamond","hint","undo"]),"placement")
		check(a.left==int({"coins":1,"diamond":1,"hint":1,"undo":2}.get(slot,0)),"counter")
	c.screen="daily_result"
	check(Rules.offer(c,"daily_bonus",q).show,"daily")
	c.earned_day_eligible=false
	check(not Rules.offer(c,"daily_bonus",q).show,"daily already")
	c.screen="shop"
	q.used.undo=1
	check(Rules.offer(c,"undo",q).left==1,"undo 1")
	q.used.undo=2
	check(not Rules.offer(c,"undo",q).show,"undo 2")
	c.next_fullscreen_s=86415
	check(Rules.offer(c,"coins",q).wait_s==5 and not Rules.offer(c,"coins",q).show,"wait")
	c.next_fullscreen_s=0
	for invalid in [-1,2,3,"1",null]:
		q.used.hint=invalid
		check(not Rules.offer(c,"coins",q).show,"corrupt")
	q.used.hint=0
	q.utc_day=0
	check(not Rules.offer(c,"hint",q).show,"stale")
	print("AD_POLICY checks=",tests," failures=",failures)
	quit(1 if failures else 0)
