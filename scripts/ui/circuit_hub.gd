extends Control
const W=preload("res://scripts/core/circuit_book.gd")
const Island=preload("res://scripts/ui/circuit_island.gd")
const P=preload("res://scripts/ui/palette.gd")
const TEAL=Color("18645b")
var app
var en=false
var index=0
var pane: Control
var art
var proposal: Dictionary={}
var blocked=false
var jumping=false
var sequence=0
var confirm_after=0

func _ready() -> void:
	size=Vector2(720,1280)
	en=app.locale.language=="en"
	index=W.active(app.profile.economy)
	refresh()

func tr2(a: String,b: String) -> String:
	return b if en else a

static func _button(parent: Control,caption: String,rect: Rect2,action: Callable,primary=false) -> FactoryButton:
	var b=FactoryButton.create(parent,caption,rect,action,primary)
	b.tab=primary
	b.accessibility_name=caption
	b.caption_label.add_theme_font_size_override("font_size",roundi(26*P.text_scale))
	return b

static func _place(profile: Dictionary,parent: Control,area: Rect2,i: int,n: int,small=false,build=false):
	var v=Island.new()
	v.name="Island"
	v.has_car=profile.economy.collection.has("car")
	v.patron=FactoryCommerce.owns(profile)
	v.heirloom=not profile.economy.get("room_looks_owned",[]).is_empty()
	v.position=area.position
	v.size=area.size
	parent.add_child(v)
	v.setup(i,n,small,build)
	return v

static func home(owner) -> void:
	var e=owner.profile.economy
	var en_us=owner.locale.language=="en"
	FactoryBalance.pair(owner)
	owner.text_at("PUNCH FACTORY",Rect2(24,110,672,80),40,P.INK,true)
	var i=clampi((W.count(e)-1)/4,0,8)
	var toy=_place(owner.profile,owner.page,Rect2(72,188,576,480),i,W.stage(e,i),true)
	toy.golden=W.count(e)==36
	var num=int(owner.profile.active.get("level_id",owner.profile.unlocked))
	var play=owner.t("new_game") if num==1 else owner.t("play_order",[num])
	if not owner.profile.active.is_empty(): play=owner.t("continue")
	_button(owner.page,play,Rect2(36,698,648,126),owner.continue_game,true)
	var actions=[owner.show_factory,func(): owner.show_collection(),owner.show_levels,owner.show_modes,owner.show_shop,func(): owner.show_settings("home")]
	var captions=["factory","product_collection","levels","modes","shop","settings"]
	for j in 6:
		var b=_button(owner.page,owner.t(captions[j]),Rect2(36+j%2*332,850+j/2*136,316,112),actions[j])
		if P.text_scale<=1: b.decorated(captions[j])
		if j==0 and W.can_build(e,W.quote(e)):
			b.draw.connect(func():
				b.draw_circle(Vector2(298,14),14,Color.WHITE,true,-1,true)
				b.draw_circle(Vector2(298,14),11,P.ACCENT,true,-1,true))
			b.accessibility_name+=(" · Upgrade available" if en_us else " · Geliştirme hazır")

static func result_line(owner,note: String,event: Dictionary) -> void:
	var e=owner.profile.economy
	var us=owner.locale.language=="en"
	var wins=[]
	if event.get("world_hint",0)>0: wins.append("+1 "+("hint" if us else "ipucu"))
	if event.get("world_undo",0)>0: wins.append("+1 "+("undo" if us else "geri al"))
	if event.get("world_coins",0)>0: wins.append(("+%d bonus"%event.world_coins))
	if wins.size()>0: note="  ·  ".join(wins) if e.rewarded_ids.size()<300 else note+"\n"+"  ·  ".join(wins)
	owner.text_at(note,Rect2(32,680,656,108),25,TEAL,true)
	var offer=W.quote(e)
	if W.can_build(e,offer):
		var txt=owner.t("factory")+" · "+W.name_for(int(offer.step),us)
		_button(owner.page,txt,Rect2(56,790,608,108),owner.show_factory)
	else:
		var r=W.rewards(e)
		var txt=""
		if r.undo_wait>0 and e.rewarded_ids.size()+r.undo_wait<=300:
			txt=("Next free undo in %d new clears" if us else "%d yeni bölüm sonra ücretsiz geri al")%r.undo_wait
		owner.text_at(txt,Rect2(40,786,640,108),24,P.MUTED,true)

func cancel_quote() -> bool:
	return cancel_preview()

func cancel_preview() -> bool:
	if proposal.is_empty(): return false
	proposal={}
	refresh()
	return true

func browse(dir: int) -> void:
	if blocked or not proposal.is_empty(): return
	var next=clampi(index+dir,0,W.active(app.profile.economy))
	if next==index: return
	index=next
	refresh()

func _buttons(panel: Panel,rect: Rect2,label: String,action: Callable,main=true) -> FactoryButton:
	return _button(panel,label,rect,action,main)

func refresh(built=false,notice="") -> void:
	sequence+=1
	if is_instance_valid(pane):
		remove_child(pane)
		pane.queue_free()
	pane=Control.new()
	pane.size=size
	add_child(pane)
	var e=app.profile.economy
	var n=W.stage(e,index)
	var asking=not proposal.is_empty()
	var done=W.count(e)==W.LIMIT
	jumping=built and n==4 and index<8
	_button(pane,app.t("back"),Rect2(24,12,130,108),back)
	P.label(pane,tr2("Pistler","Tracks"),Rect2(158,12,177,108),25,P.INK,true)
	FactoryBalance.create(pane,false,e.wallet,Rect2(338,26,192,76))
	FactoryBalance.create(pane,true,app.profile.assists.wallet,Rect2(536,26,168,76))
	var prev=_button(pane,"‹",Rect2(18,130,108,108),browse.bind(-1))
	var next=_button(pane,"›",Rect2(594,130,108,108),browse.bind(1))
	prev.accessibility_name=tr2("Önceki pist","Previous track")
	next.accessibility_name=tr2("Sonraki pist","Next track")
	prev.disabled=index==0 or asking
	next.disabled=index==W.active(e) or asking
	for b in [prev,next]:
		b.caption_label.add_theme_font_size_override("font_size",46)
	P.label(pane,W.zone(index,en)+"  ·  %d / 9"%(index+1),Rect2(127,128,466,48),24,TEAL,true)
	P.label(pane,W.title(index,en),Rect2(124,173,472,70),29,P.INK,true)
	art=_place(app.profile,pane,Rect2(24,240,672,562),index,n+int(asking),false,built)
	art.golden=index==8 and (done or (asking and n==3))
	art.preview=asking
	art.accessibility_name=W.ACTION_EN[index] if en else W.ACTION_TR[index]
	art.swipe.connect(browse)
	var card=FactoryMenus.panel(pane,Rect2(24,804,672,336))
	var info=tr2("Kurulum","Build")
	if n>0:
		var rights=W.rewards(e)
		info="%d / 4   ·   "%n+tr2("İpucu × %d   ·   Geri al × %d","Hints × %d   ·   Undos × %d")%[rights.hint,rights.undo]
	if asking: info=tr2("Ücretsiz önizleme","Free preview")
	var width=138
	for j in 4:
		var color=TEAL if j<n else (Color("f0a423") if asking and j==n else Color("dce6df"))
		var cell=Panel.new()
		cell.mouse_filter=MOUSE_FILTER_IGNORE
		cell.position=Vector2(45+j*148,63)
		cell.size=Vector2(width,12)
		cell.add_theme_stylebox_override("panel",P.box(color,6))
		card.add_child(cell)
	var offer=W.quote(e)
	var title=""
	var detail=""
	if n==4:
		title=tr2("Altın kupa senin!","The gold cup is yours!") if done and index==8 else tr2("Sıradaki · ","Next · ")+W.title(mini(index+1,8),en)
		detail=tr2("Oyuncağa dokun, tekrar oynat","Tap the toy to replay")
		if P.reduced_motion: detail=tr2("Tüm geliştirmeler tamam","All upgrades complete")
		if built and done: detail=tr2("+3 ipucu ve +3 geri al","+3 hints and +3 undos")
		if index<8:
			_buttons(card,Rect2(24,206,624,108),tr2("Sonraki piste geç","Next track"),browse.bind(1))
		else:
			_buttons(card,Rect2(24,206,624,108),tr2("İlk piste dön","Back to track one"),browse.bind(-8))
	else:
		title=W.name_for(offer.step,en)
		var r=W.rewards(e)
		if n==0:
			detail=W.perk(index,en)
			if index==0 and not e.collection.has("car"): detail=tr2("Önce 2. bölümde arabayı üret","Make the car in level 2 first")
		else:
			detail=tr2("%d yeni bölüm sonra +1 geri al","%d new clears to +1 undo")%r.undo_wait
			if r.hint_wait>0 and r.hint_wait<r.undo_wait:
				detail=tr2("%d yeni bölüm sonra +1 ipucu","%d new clears to +1 hint")%r.hint_wait
			if r.coin_wait>0 and r.coin_wait<=r.undo_wait and (not r.hint_wait or r.coin_wait<=r.hint_wait):
				detail=tr2("%d yeni bölüm sonra +%d Jeton","%d new clears to +%d coins")%[r.coin_wait,r.coin_rate]
		var wait=301
		if n==0 and index<8:
			var next_reward=W.gross(e.circuits.receipts+[offer],e.rewarded_ids.size())
			wait=next_reward[["undo_wait","hint_wait","coin_wait"][index%3]]
		else:
			for counter in [r.undo_wait,r.hint_wait,r.coin_wait]:
				if counter>0: wait=mini(wait,counter)
		if e.rewarded_ids.size()+wait>300:
			detail=tr2("Yeni ödüller için bölüm kalmadı","No new clears left for this reward")
			if n==0 and index==0: detail=tr2("+1 ipucu · Geri al için bölüm kalmadı","+1 hint · No more undo milestones")
		if index==8: detail=W.perk(index,en)
		var unit=tr2(" Jeton"," coins")
		var cost=str(offer.cost)+unit if offer.cost>0 else tr2("Ücretsiz","Free")
		if asking:
			if offer.credit>0: info+=tr2(" · %d mahsup"," · %d credit")%offer.credit
			if offer.cost>e.wallet: info=tr2("Önizleme · %d Jeton eksik","Preview · %d coins short")%(offer.cost-e.wallet)
			_buttons(card,Rect2(24,206,202,108),tr2("Vazgeç","Cancel"),cancel_preview,false)
			var ok=_buttons(card,Rect2(242,206,406,108),tr2("Onayla · ","Confirm · ")+cost,confirm)
			ok.name="Confirm"
			ok.disabled=not W.can_build(e,proposal)
		else:
			var label=tr2("Önizle · ","Preview · ")+cost
			var can_buy=W.can_build(e,offer)
			if offer.cost>e.wallet:
				info=tr2("%d Jeton eksik","%d more coins needed")%(offer.cost-e.wallet)
			elif offer.credit>0:
				info=tr2("Önceki yatırım · %d Jeton","Previous investment · %d coins")%offer.credit
			var show=_buttons(card,Rect2(24,206,624,108),label,preview.bind(offer),can_buy)
			show.name="Preview"
	if built and W.count(e)==1:
		info=tr2("+1 ipucu","+1 hint")+"   ·   "+info
	if not notice.is_empty(): info=notice
	P.label(card,info,Rect2(16,1,640,61),23,TEAL,true)
	P.label(card,title,Rect2(8,78,656,59),26,P.INK,true)
	P.label(card,detail,Rect2(12,132,648,72),22,P.MUTED,true)
	var num=int(app.profile.active.get("level_id",app.profile.unlocked))
	var play=tr2("Oyna · Bölüm %d","Play · Level %d")%num if app.profile.active.is_empty() else app.t("continue")
	_button(pane,play,Rect2(24,1157,672,108),app.continue_game,not asking and not W.can_build(e,offer))
	app.call_deferred("dump_layout")
	if jumping:
		var ticket=sequence
		if P.reduced_motion: _advance(ticket)
		else: art.finished.connect(_advance.bind(ticket),CONNECT_ONE_SHOT)

func _advance(ticket: int) -> void:
	if is_inside_tree() and ticket==sequence and jumping: browse(1)

func back() -> void:
	if not cancel_preview(): app.show_home()

func preview(q: Dictionary) -> void:
	if blocked or not is_inside_tree() or index!=W.active(app.profile.economy) or q.is_empty() or not proposal.is_empty() or q!=W.quote(app.profile.economy): return
	proposal=q.duplicate(true)
	confirm_after=Time.get_ticks_msec()+350
	refresh()

func confirm() -> void:
	if blocked or not is_inside_tree() or proposal.is_empty() or Time.get_ticks_msec()<confirm_after: return
	if proposal!=W.quote(app.profile.economy) or not W.can_build(app.profile.economy,proposal): return
	blocked=true
	var result=app.transactions.build_circuit(app.profile,proposal)
	proposal={}
	blocked=false
	app._set_save_status(result.error=="save_failed")
	if not result.ok:
		refresh(false,tr2("İşlem yapılmadı","No charge"))
		return
	app.profile=result.profile
	app.sound.play("upgrade")
	refresh(true)
