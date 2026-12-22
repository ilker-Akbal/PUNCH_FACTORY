extends Control
const W=preload("res://scripts/core/circuit_book.gd")
const Island=preload("res://scripts/ui/city_island.gd")
const P=preload("res://scripts/ui/palette.gd")
const TEAL=Color("18645b")
var app
var en=false
var index=0
var pane: Control
var art
const D=preload("res://scripts/core/discovery.gd")
var map_open=false
var blocked=false
var jumping=false
var sequence=0
var shown_wallet=-1
var shown_offer={}
var shown_button
var change_timer:Timer
const Pay=preload("res://scripts/ui/city_action.gd")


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

static func _place(profile:Dictionary,parent: Control,area: Rect2,i: int,n: int,small=false,build=false):
	var v=Island.new()
	v.name="Island"
	v.has_car=profile.economy.collection.has("car")
	v.produced=profile.economy.collection.has(D.TOYS[i])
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
	if W.count(e)==36:
		var map=preload("res://scripts/ui/city_map.gd").new()
		map.position=Vector2(89,168)
		map.size=Vector2(542,516)
		map.small=true
		map.e=e
		map.en=en_us
		owner.page.add_child(map)
	else:
		_place(owner.profile,owner.page,Rect2(72,188,576,480),i,W.stage(e,i),true)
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
		var txt="Go to factory" if us else "Fabrikaya git"
		_button(owner.page,txt,Rect2(56,790,608,108),owner.show_factory)
	else:
		var r=W.rewards(e)
		var txt=""
		if r.undo_wait>0 and e.rewarded_ids.size()+r.undo_wait<=300:
			txt=("Next free undo in %d new clears" if us else "%d yeni bölüm sonra ücretsiz geri al")%r.undo_wait
		owner.text_at(txt,Rect2(40,786,640,108),24,P.MUTED,true)

func cancel_quote() -> bool:
	return cancel_preview()

func cancel_preview()->bool:
	# Adapter for the existing platform back handler.
	if not map_open:
		if index==W.active(app.profile.economy):return false
		city()
		return true
	select(W.active(app.profile.economy))
	return true

func select(i:int):
	if blocked or i<0 or i>=W.COUNT:return
	index=i
	map_open=false
	refresh()

func browse(dir:int):
	if not map_open and index+dir>=0 and index+dir<W.COUNT:select(index+dir)

func city():
	if blocked:return
	map_open=true
	refresh()

func _advance(ticket:int):
	if not is_inside_tree() or not is_visible_in_tree() or ticket!=sequence or not jumping:return
	if index==8:city()
	else:browse(1)

func _return():
	if not cancel_preview():app.show_home()

func _txt(parent,label:String,y:int,h:int,fs:int=24,color=TEAL):
	return P.label(parent,label,Rect2(9,y,parent.size.x-18,h),fs,color,true)

func _progress(e:Dictionary,view:Dictionary)->String:
	var i=int(view.id)
	if i==8:return view.perk
	var kind=["undo","hint","coin"][i%3]
	var rates=W.rewards(e)
	var left=int(rates[kind+"_wait"])
	var remaining=app.levels.size()-e.rewarded_ids.size()
	if remaining==0:return tr2("Kampanya tamamlandı","Campaign complete")
	if left>remaining or left==0:return tr2("Son bölümler · Kalan %d","Final levels · %d left")%remaining
	var reward={"undo":tr2("1 geri alma","1 undo"),"hint":tr2("1 ipucu","1 hint"),"coin":tr2("%d Jeton","%d coins")%rates.coin_rate}[kind]
	return tr2("%d yeni bölüm sonra %s","%d new clears to %s")%[left,reward]

# Hold only the next visible upgrade. Let ResourceLoader decode the plate
# during play, never wait for a worker on a tap. A direct load still works
# if the player moves faster than the prefetch.
var warm_images: Array[Texture2D]=[]
var in_flight: Dictionary={}

func _warm_next(world:int,tier:int):
	var paths=[]
	if tier<4:
		if world==0:
			paths.append("res://assets/track/circuit.png" if tier==0 else "res://assets/circuits/race_%d.png"%(tier+1))
			if tier==2:paths.append("res://assets/circuits/toy_9.webp")
		else:
			paths.append("res://assets/city/land_%d_%d.webp"%[world,tier+1])
	warm_images.clear()
	for path in paths:
		if in_flight.has(path):
			in_flight[path]=sequence
		elif ResourceLoader.load_threaded_request(path,"Texture2D")==OK:
			in_flight[path]=sequence
	set_process(not in_flight.is_empty())

func _process(_delta):
	for path in in_flight.keys():
		var status=ResourceLoader.load_threaded_get_status(path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var image=ResourceLoader.load_threaded_get(path)
			if image and in_flight[path]==sequence:warm_images.append(image)
		in_flight.erase(path)
	if in_flight.is_empty():set_process(false)

func _exit_tree():
	# Release our ResourceLoader references even after immediate navigation.
	for path in in_flight:
		ResourceLoader.load_threaded_get(path)
	in_flight.clear()
	sequence+=1
	jumping=false
	if is_instance_valid(change_timer):change_timer.stop()

func refresh(built=false,notice=""):
	sequence+=1
	jumping=false
	shown_offer={}
	shown_wallet=-1
	shown_button=null
	art=null
	if is_instance_valid(change_timer):change_timer.stop()
	if is_instance_valid(pane):
		remove_child(pane)
		pane.queue_free()
	pane=Control.new()
	pane.size=size
	add_child(pane)
	var e=app.profile.economy
	var a=W.active(e)
	var m=D.world(e,index,en)
	var n=int(m.stage)
	var done=W.count(e)==W.LIMIT
	var unit=tr2(" Jeton"," coins")
	_button(pane,app.t("back"),Rect2(18,16,139,100),_return)
	_button(pane,tr2("Şehir","City") if not map_open else tr2("Dünya","World"),Rect2(169,16,157,100),city if not map_open else select.bind(a))
	FactoryBalance.create(pane,false,FactoryBalance.visible_amount(app,false),Rect2(334,27,199,76))
	FactoryBalance.create(pane,true,FactoryBalance.visible_amount(app,true),Rect2(541,27,163,76))
	if map_open:
		_txt(pane,tr2("Oyuncak Şehri","Toy City"),125,68,34,P.INK)
		_txt(pane,(tr2("%d / 9 dünya tamamlandı","%d / 9 worlds complete")%int(W.count(e)/4)),195,62)
		var map=preload("res://scripts/ui/city_map.gd").new()
		map.size=Vector2(674,728)
		map.position=Vector2(23,264)
		map.e=e
		map.en=en
		map.picked.connect(select)
		map.name="CityMap"
		pane.add_child(map)
		_txt(pane,tr2("Bir dünyaya dokun ve avantajını gör.","Tap a world to see its benefit."),995,129,25,P.MUTED)
	else:
		var prev=_button(pane,"‹",Rect2(22,132,101,100),browse.bind(-1))
		var next=_button(pane,"›",Rect2(597,132,101,100),browse.bind(1))
		prev.disabled=index==0
		next.disabled=index==8
		prev.accessibility_name=tr2("Önceki dünya","Previous world")
		next.accessibility_name=tr2("Sonraki dünya","Next world")
		for b in [prev,next]:b.caption_label.add_theme_font_size_override("font_size",46)
		var region=W.zone(index,en) if not m.locked else tr2("Kilitli","Locked")
		P.label(pane,region+" · %d/9"%(index+1),Rect2(129,122,462,53),24,TEAL,true)
		P.label(pane,m.name,Rect2(128,169,464,68),28,P.INK,true)
		art=_place(app.profile,pane,Rect2(42,225,636,530),index,4 if m.locked else n,false,built)
		_warm_next(index,4 if m.locked else n)
		art.preview=m.locked
		art.golden=done and index==8
		art.swipe.connect(browse)
		art.accessibility_name=m.name if m.locked or n==0 else (W.ACTION_EN[index] if en else W.ACTION_TR[index])
		if done and index==8:art.accessibility_name=tr2("Kutlamayı tekrarla","Replay celebration")
		if m.locked:art.modulate=Color(.92,.95,.96)
		var card=FactoryMenus.panel(pane,Rect2(24,754,672,386))
		var status=tr2("Kurulum","Build") if n==0 else tr2("Etkin","Active")
		if index==8:status=tr2("Final ödülü","Final prize")
		elif e.rewarded_ids.size()==app.levels.size() and n>0:status=tr2("Şehir gelişimi","City progress")
		if m.locked:status=tr2("Kurulum ","Build ")+str(m.next_cost)
		if n<4:status+=tr2(" · Kalan "," · Left ")+str(m.remaining_cost)+unit
		if n==4:status=tr2("Tamamlandı","Complete")
		if built and index==0 and n==1:status=tr2("+1 ipucu","+1 hint")
		if notice!="":status=notice
		_txt(card,status+"   ·   %d/4"%n,0,56)
		for j in 4:
			var bar=Panel.new()
			bar.mouse_filter=MOUSE_FILTER_IGNORE
			bar.position=Vector2(28+j*155,55)
			bar.size=Vector2(147,12)
			bar.add_theme_stylebox_override("panel",P.box(TEAL if j<n else Color("dce6df"),6))
			card.add_child(bar)
		var detail=m.perk
		var remaining=app.levels.size()-e.rewarded_ids.size()
		if index<8 and remaining==0:
			if index==0 and n==0: detail=tr2("Kurunca +1 ipucu · Kampanya bitti","Build for +1 hint · Campaign complete")
			elif n==0:detail=tr2("Görsel kurulum · Bölüm ödülleri bitti","Visual build · No new level rewards")
			else:detail=m.perk.trim_suffix(".")+tr2(" · Kampanya bitti"," · Campaign complete")
		elif index<8 and not m.locked and n>0:
			detail=detail.trim_suffix(".")+" · "+_progress(e,m)
		elif index<8 and n==0 and remaining<[5,10,5,1,1,5,1,1][index]:
			detail=tr2("Yeni ödül için yeterli bölüm yok","Not enough new clears for a reward")
			if index==0:detail=tr2("Kurunca +1 ipucu","Build for +1 hint")
		elif n==0 and index in [1,2,3,4,5,6,7]:
			detail=tr2("Kurunca · ","On build · ")+detail
		_txt(card,detail,69,109,22,P.INK)
		var line=""
		var call=Callable()
		var title=""
		var primary=true
		if m.locked:
			line=tr2("Önce %s tamamlanmalı.","Finish %s first.")%W.title(index-1,en)
			title=tr2("Aktif dünyaya dön","Back to active world")
			call=select.bind(a)
			primary=false
			if m.next_cost>e.wallet:line+=tr2(" %d eksik"," %d short")%(m.next_cost-e.wallet)
		elif n==4:
			line=tr2("Oyuncağa dokun ve tekrar oynat","Tap the toy to replay")
			if index==8:
				line=tr2("Altın kupa senin!","The gold cup is yours!")
				title=tr2("Şehrimi gör","Visit my city")
				call=city
			else:
				title=tr2("Aktif dünyaya dön","Back to current world") if index+1!=a else tr2("Devam · ","Next · ")+W.title(a,en)
				call=select.bind(a)
		else:
			var offer=m.offer
			var cost=str(offer.cost)+unit
			title=m.action+" · "+cost
			if m.made:
				if n==0:line=app.t("product_"+m.toy)+tr2(" hazır"," ready")
				elif remaining==0 and index<8:line=tr2("Görsel geliştirme","Visual upgrade")
				else:line=tr2("Sıradaki geliştirme","Next upgrade")
			if not m.made:
				line=app.t("product_"+m.toy)+tr2(" · Bölüm %d"," · Level %d")%D.toy_order(app.levels,index)
			if m.missing>0:
				line=(line+" · " if not m.made else "")+tr2("%d Jeton eksik","%d more coins needed")%m.missing
			if m.available:call=purchase.bind(index,offer.duplicate(true),sequence)
			elif app.mobile and app.mobile.privacy and app.mobile.privacy.online_city(offer):
				line=tr2("Çevrimiçi cüzdan","Online wallet")
				call=_buy_online.bind(offer.duplicate(true),sequence)
				m.available=true
			if offer.credit>0:
				var credit=tr2("Eski fabrika yatırımından %d Jeton","%d coins from past upgrades")%offer.credit
				if m.missing>0:
					line=credit+"\n"+(tr2("Çevrimiçi cüzdan","Online wallet") if m.available else tr2("%d Jeton eksik","%d more coins needed")%m.missing)
				elif not m.made:line=credit+"\n"+line
				else:line=credit
		_txt(card,line,177,82,23,P.MUTED)
		if not m.offer.is_empty():
			shown_wallet=int(e.wallet)
			shown_offer=m.offer.duplicate(true)
			shown_button=Pay.new()
			shown_button.name="WorldAction"
			shown_button.caption=title
			shown_button.accessibility_name=title+(". "+line if m.offer.get("credit",0)>0 else "")
			shown_button.primary=m.available
			shown_button.tab=true
			shown_button.position=Vector2(22,263)
			shown_button.size=Vector2(628,108)
			shown_button.disabled=not m.available
			shown_button.blocked_until=app.next_build_after
			if call.is_valid():shown_button.activated.connect(call)
			card.add_child(shown_button)
			shown_button.caption_label.add_theme_font_size_override("font_size",roundi(26*P.text_scale))
		else:
			_button(card,title,Rect2(22,263,628,108),call,primary)
		jumping=built and n==4
		if jumping:
			if P.reduced_motion:
				change_timer=Timer.new()
				change_timer.one_shot=true
				change_timer.timeout.connect(_advance.bind(sequence),CONNECT_ONE_SHOT)
				pane.add_child(change_timer)
				change_timer.start(1.45)
			else:art.finished.connect(_advance.bind(sequence),CONNECT_ONE_SHOT)
	var num=int(app.profile.active.get("level_id",app.profile.unlocked))
	var text=tr2("Oyna · Bölüm %d","Play · Level %d")%num if app.profile.active.is_empty() else app.t("continue")
	if e.rewarded_ids.size()>=app.levels.size() and app.profile.active.is_empty():
		text=tr2("Bölümleri tekrar oyna","Replay levels")
	_button(pane,text,Rect2(24,1156,672,106),app.show_levels if e.rewarded_ids.size()>=app.levels.size() and app.profile.active.is_empty() else app.continue_game,not m.available or map_open)
	app.call_deferred("dump_layout")

func _buy_online(offer:Dictionary,ticket:int):
	if ticket!=sequence or blocked or map_open or get_parent()!=app.page or app.current_screen!="factory":return
	var privacy=app.mobile.privacy
	if not privacy.online_city(offer):return
	var part=privacy.city_share(offer)
	var bill={"city_step":offer.step,"contribution":part}
	var legacy=privacy.retryable("city:"+str(offer.step)) and not app.profile.commerce.outbox.has("part")
	if legacy:bill.erase("contribution")
	var deliver=func(id):
		if ticket!=sequence or get_parent()!=app.page or app.profile.commerce.get("outbox",{}).get("id")!=id:return
		var next=FactoryPacks.Costs.build(app.profile,app.store.account_owner,offer,0 if legacy else part)
		if next.is_empty() or not app._commit_profile(next):return
		app.next_build_after=Time.get_ticks_msec()+720
		app.sound.play("upgrade")
		refresh(true)
	privacy.confirm_online("city:"+str(offer.step),bill,W.title(index,en),str(offer.cost)+tr2(" Jeton"," coins"),deliver)

func purchase(i:int,offer:Dictionary,ticket:int):
	if not is_inside_tree() or not is_visible_in_tree() or blocked or map_open or ticket!=sequence or i!=index:return
	if app.current_screen!="factory" or get_parent()!=app.page or not is_instance_valid(shown_button) or shown_button.disabled:return
	if not shown_button.is_visible_in_tree() or not shown_button.is_inside_tree() or shown_button.is_queued_for_deletion():return
	if app.profile.economy.wallet!=shown_wallet or offer!=shown_offer:return
	if Time.get_ticks_msec()<app.next_build_after or not D.accepts(app.profile,i,offer):return
	blocked=true
	var result=app.transactions.build_circuit(app.profile,offer)
	app.next_build_after=Time.get_ticks_msec()+720
	blocked=false
	app._set_save_status(result.error=="save_failed")
	if not result.ok:
		refresh(false,tr2("İşlem yapılmadı","No charge"))
		return
	app.profile=result.profile
	app.sound.play("upgrade")
	refresh(true)
