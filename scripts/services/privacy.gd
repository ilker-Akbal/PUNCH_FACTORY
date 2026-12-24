extends Node
## Production rewards always require SSV. The local journal is TestFlight-only.
const TrialAds=preload("res://scripts/core/trial_ads.gd")
var restore_started=false
var restoring_identity=false
var reconnect_at=0
var refresh_at=0
var offline_account=false
var sync_after=0
var syncing=false
var awaiting_choice=false
var last_snapshot=""
var sent_snapshot=""
var automatic_ms=0
var ad_revision=0
var sdk_ready=false
var banner_state=""
var ump_state="pending"
var trial_request={}
var trial_time=0
var trial_ticks=0
var banner_px=0
const Routes=preload("res://scripts/services/support_urls.gd")
const LOGIN_STAGES=["auth_config","apple_provider","apple_credential","google_provider","google_return","firebase_auth","firebase_refresh","http","session","request","firebase_token","firebase_keys","firebase_lookup","d1_realm","d1_session","owner","merge"]
var diagnosis=""
var auth_deadline=0
var next_recovery=0
var provider_to_link=""
var delete_only=false
var app
var service
var active=true
var consent=false
var policy=false
var started=false
var banner_height=0.0
var banner_reserved=false
var banner_deadline=0
var earn_clock=-1
var earn_summary:Label
var pending_refresh=0
var offer_buttons={}
var generation=0
var pending_level=0
var pending_page
var loading=false
var ad_ready=false
var reporting=""
var next_ms=0
var enable_test=false
var quota={}
var busy=""
var user=""
var confirming={}
var sync_preview={}
var local_backup={}
var guest_store
var account_store
var merge_gen=-1
var request_id=""
var serial=0
var message=""
var issued={}
var placement=""
var server_time=0
var measured=0
var available={}
var wallet={}
var token=""
var epoch=0
var grant_generation=-1
var close_by=0
var queued={}
var pending_cost={}
var ads_until=0
var policy_revision=0
var checked_page=-1
var withdrawn=false
var remote=preload("res://scripts/services/cloud_client.gd").new()

func setup(m):
	service=m
	app=m.app
	add_child(remote)
	remote.configure("" if m.distribution_pending or (app.store.sandbox_source!=null and not m.sandbox_cloud()) else m.config.api,reply)

func tr2(a,b):return b if app.locale.language=="en" else a
func text(s,y,h=104,pt=26):return app.text_at(s,Rect2(44,y,632,h),pt,FactoryPalette.INK,true)
func btn(s,y,cb,primary=false):return app.button(s,Rect2(52,y,616,106),cb,primary)
func adult():return app.profile.audience.group=="adult"
func native_call(command,values={}):
	if command not in ["privacy_probe","logout","cancel","hide","pause_ads","stop_ads"] and not adult():return false
	# Godot JNI methods are dynamically exposed, unlike ClassDB methods.
	if service.native!=null and (OS.get_name()=="Android" or service.native.has_method("action")):
		service.native.action(JSON.stringify({"action":command,"data":values,"epoch":epoch}))
		return true
	return false

# A legacy "unknown" value is a valid save, but no longer a completed choice.
const AGE_GROUPS = ["child", "teen", "adult"]

func needs_age_group() -> bool:
	return app.profile.audience.group not in AGE_GROUPS

func age_screen():
	app._new_page("age")
	text(tr2("Yaş grubunu seç","Choose your age group"),131,118,39)
	text(tr2("Yaşına uygun gizlilik ayarlarını uygulamak için yaş grubunu soruyoruz.",
		"We ask for your age group to choose the right privacy settings for you."),256,164)
	var labels = tr2(["13 yaş altı","13–17 yaş","18 yaş ve üstü"],["Under 13","13–17","18 or over"])
	for i in AGE_GROUPS.size():
		btn(labels[i],466+i*146,choose.bind(AGE_GROUPS[i]))
	text(tr2("Seçimin bu cihazda kalır. Doğum tarihini sormayız.",
		"Your choice stays on this device. We don’t ask for your date of birth."),924,129,24)
	text(tr2("Reklam tercihleri ayrı yönetilir.","Ad choices are separate."),1062,104,24)

func choose(group):
	if app.current_screen!="age" or not needs_age_group():return
	if not group is String or group not in AGE_GROUPS:return
	var p=app.profile.duplicate(true)
	p.audience.group=group
	if not app._commit_profile(p):return
	app.show_home()
	begin()

func begin():
	if not active or not adult() or started or not service.native:return
	service.start_services()
	started=true
	next_recovery=Time.get_ticks_msec()+1000
	var platform=OS.get_name().to_lower()
	var c=service.config
	if c.environment=="distribution":
		refresh_guest_policy()
		if not service.distribution_pending and service.config.accounts and remote.available:
			call_deferred("services_verified")
		return
	var env=c.ad_slots
	enable_test=OS.has_feature("internal_ads") and c.environment=="official_test_ads" and not c.live_traffic
	if not env.has(platform) or env.environment!=c.environment or c.tracking:return
	var slot=env[platform]
	if enable_test:
		if platform=="ios" and not TrialAds.official(c):return
		if not TrialAds.test_only(slot):return
	policy=enable_test
	if app.profile.audience.version==1 and policy and (enable_test or c.live_traffic):
		native_call("consent",slot)

func refresh_guest_policy():
	if not active or not started or not adult() or app.profile.audience.version!=1 or not local_guest() or busy!="":return
	if service.config.get("environment")!="distribution" or service.config.api!=service.PRODUCTION_API or service.config.tracking:return
	if service.store_channel=="production" and service.store_environment!="verified":return
	if service.store_channel in ["standard","production"] and not service.distribution_pending:refresh_policy()

# A new page or return from the background needs a fresh edge decision.
# Never wait for the network in the continue button or interrupt gameplay.
func refresh_policy():
	if service.review_selected or service.config.get("environment")!="distribution" or not active or not started or offline_account or not adult() or withdrawn or delete_only or app.profile.audience.version!=1:return
	if not local_guest() and (user.is_empty() or remote.token.is_empty()):return
	policy_revision+=1
	checked_page=-1
	if not remote.check_policy(policy_reply.bind(policy_revision,user)):
		distribution_policy({})

func policy_reply(_path,ok,result,revision,owner):
	if revision!=policy_revision or owner!=user or not active:return
	distribution_policy(result if ok else {})
	if policy:place(generation)

func page_ready()->bool:
	return policy and (enable_test or (checked_page==generation and ads_until>Time.get_ticks_msec()))

# Only a reviewed server response may activate distribution placements.
# Never accept an adult decision, market or grant from the local save.
func distribution_policy(result:Dictionary):
	var c=service.config
	if c.get("environment")!="distribution" or service.review_selected:return
	var platform=OS.get_name().to_lower()
	var access=result.get("advertising",{})
	var country=access.get("country","") if access is Dictionary else ""
	var allowed=access is Dictionary and access.get("enabled")==true and country is String and country.length()==2 and access.get("rules") is Dictionary
	var verified=service.store_channel=="standard" if platform=="android" else service.store_channel=="production" and service.store_environment=="verified"
	if allowed and verified and active and not withdrawn and adult() and app.profile.audience.version==1 and not delete_only and (user!="" or local_guest()) and c.api==service.PRODUCTION_API and not c.tracking and c.ad_slots.has(platform):
		c.markets={country:access.rules}
		if AdPolicy.territory(c,platform,int(OS.get_version().get_slice(".",0)),country):
			checked_page=generation
			ads_until=Time.get_ticks_msec()+60000
			if not c.live_traffic:
				policy=true
				c.live_traffic=true
				native_call("consent",c.ad_slots[platform])
			return
	policy_revision+=1
	checked_page=-1
	ads_until=0
	c.markets={}
	policy=false
	quota.clear()
	if c.live_traffic:
		c.live_traffic=false
		suspend_ads()

func local_guest() -> bool:
	return user.is_empty() and guest_store==null and account_store==null and remote.token.is_empty()

func sandbox_owner(id)->bool:
	if service.store_channel!="sandbox" or not adult() or app.store.sandbox_blocked:return false
	if local_guest():return id=="" and app.store.sandbox_source!=null and (not remote.available or service.sandbox_cloud())
	return service.sandbox_cloud() and service.config.get("account_store_ready")==true and id==user and connected_cache() and guest_store.sandbox_source!=null

func purchase_reason()->String:
	if not adult():return "age"
	if not active:return "background"
	if delete_only:return "delete_only"
	if busy!="" or restoring_identity:return "session"
	if not confirming.is_empty():return "confirming"
	if request_id!="":return "overlay"
	if offline_account:return "offline"
	if awaiting_choice:return "conflict"
	if not local_guest() and (not connected_cache() or remote.token.is_empty() or not service.config.get("account_store_ready",false)):return "account"
	if service.store_channel=="sandbox" and not sandbox_owner(user):return "sandbox_owner"
	if service.store_channel not in ["sandbox","standard","production"]:return "catalog"
	return ""

func allow_purchase() -> bool:
	return purchase_reason()==""

func services_verified():
	if not adult() or not started or service.distribution_pending:return
	if service.store_environment=="verified" and service.review_selected and not enable_test and not withdrawn and app.profile.audience.version==1:
		remote.test_units(review_units)
	if not restore_started and service.config.accounts and remote.available and service.config.get("environment")=="distribution":
		restore_account()

func review_units(_path,ok,result):
	if not service.review_selected or not ok or not adult() or withdrawn or not result is Dictionary:return
	if service.store_environment!="verified" or remote.url!=service.REVIEW_API:return
	var units=result.get("units",{})
	if not TrialAds.verified_units(units):return
	enable_test=true
	policy=true
	service.config.review_units=units
	if app.profile.audience.version==1:native_call("consent",units)

func restore_account():
	if not adult() or not active or not remote.available or busy!="" or service.purchase_busy or not confirming.is_empty() or app.current_screen in ["delete","delete_confirm","merge","game","mode_game","loss"]:return
	restore_started=true
	restoring_identity=true
	reconnect_at=0
	refresh_at=0
	epoch+=1
	busy="restore"
	auth_deadline=Time.get_ticks_msec()+16000
	if user.is_empty():service._set_overlay(true)
	service.changed.emit()
	if not native_call("resume_auth",{"audience":"adult"}):offline_retry()

func cache_for(id):
	var storage=SaveStore.new(deletion_base()+"."+id.sha256_text()+".account",false,false,false,true)
	storage.account_owner=id.sha256_text()
	var base=guest_store if guest_store!=null else app.store
	if service.sandbox_cloud() and base.sandbox_source!=null:storage.trial_parent=base
	return storage

func offline_retry():
	busy=""
	auth_deadline=0
	restoring_identity=false
	reconnect_at=Time.get_ticks_msec()+20000
	offline_account=true
	service._set_overlay(false)
	distribution_policy({})
	service.changed.emit()

func snapshot(profile):
	var state={"board":profile.active.duplicate(true),"settings":profile.settings.duplicate(true),"completed":profile.completed.duplicate()}
	var count=CircuitBook.count(profile.economy)
	if count>0:state.city=count
	return state

func signature(state):
	return JSON.stringify(state,"",true,true).sha256_text()

func store_snapshot():
	if syncing or awaiting_choice or offline_account or not connected_cache() or busy!="" or remote.token=="" or not available.has("progress"):return
	var state=snapshot(app.profile)
	sent_snapshot=signature(state)
	if sent_snapshot==last_snapshot:return
	syncing=true
	if not remote.send("merge",{"snapshot":state,"rev":available.progress.rev,"choice":"local"}):syncing=false

func prepare_account(result,was_restore):
	var storage=cache_for(user)
	var cached=storage.load_profile(app.levels)
	var exists=storage.last_load_source!="new"
	if not exists and (FileAccess.file_exists(storage.path) or FileAccess.file_exists(storage.path+".bak")):return false
	var cloud=result.progress
	if not cloud.get("rev") is int or cloud.rev<0 or not cloud.get("state") is Dictionary:return false
	var local=cached if exists or was_restore or result.get("recreated",false) else app.profile
	var view=snapshot(local)
	if cloud.rev>0:
		if not cloud.state.get("completed") is Array or not cloud.state.get("board") is Dictionary or not cloud.state.get("settings") is Dictionary:return false
		var marker=cached.commerce.get("cloud_stamp","")
		var synced=signature(cloud.state)
		var local_hash=signature(view)
		var has_local=not view.completed.is_empty() or not view.board.is_empty()
		var has_remote=not cloud.state.completed.is_empty() or not cloud.state.board.is_empty()
		var conflicting=view.completed!=cloud.state.completed or view.board!=cloud.state.board or view.get("city",0)!=cloud.state.get("city",0)
		if conflicting and has_local and has_remote and marker!=local_hash and marker!=synced:
			awaiting_choice=true
			if exists and app.store.path!=storage.path:
				if guest_store==null:guest_store=app.store
				account_store=storage
				change_store(storage,cached)
			sync_screen()
			return true
		if not has_local or marker==local_hash or (not conflicting and not exists):view=cloud.state
		last_snapshot=synced
	else:last_snapshot=""
	if not apply_state({"rev":cloud.rev+1,"state":view},last_snapshot):return false
	offline_account=false
	awaiting_choice=false
	sync_after=Time.get_ticks_msec()+350
	return true

func session_event(e):
	if e.get("epoch")!=epoch or busy!="restore":return
	auth_deadline=0
	var handle=e.get("account","")
	if e.status=="none" or e.status=="invalid":
		restoring_identity=false
		busy=""
		service._set_overlay(false)
		if user!="" or e.status=="invalid":
			clear_session()
			app.show_home()
		offline_account=false
		service.changed.emit()
		return
	if e.status=="offline" or not e.get("token") is String or e.token.is_empty():
		if handle is String and handle.length()==36 and user.is_empty() and not FileAccess.file_exists(deletion_base()+".pending-"+handle.sha256_text()):
			var cache=cache_for(handle)
			var p=cache.load_profile(app.levels)
			if cache.last_load_source!="new" and p.audience.group=="adult":
				user=handle
				guest_store=app.store
				account_store=cache
				change_store(cache,p)
				app.show_home()
		offline_retry()
		return
	if not adult() or e.status!="ok" or (user!="" and user!=handle):
		sign_out()
		return
	remote.token=e.token
	busy="session"
	if not remote.send("session",{"mode":"restore"}) and busy=="session":offline_retry()

func parent_notice():
	app._new_page("choices")
	text(tr2("Mağaza kapalı","Store unavailable"),264,108,38)
	text(tr2("Bu profilde satın alma ve dış bağlantılar kapalı. Tüm bölümleri ücretsiz oynayabilirsin.","Purchases and external links are off for this profile. All levels are free to play."),430,248)
	btn(app.t("home"),886,app.show_home,true)

func account():
	app._new_page("account")
	text(tr2("Hesap ve gizlilik","Account & privacy"),54,109,35)
	if not adult():
		text(tr2("Misafir oyunu. Kayıt bu cihazda. Reklam, hesap bağlantısı ve izleme kapalı.","Guest play. Saves stay on this device. Ads, account sign-in and tracking are off."),345,206)
	else:
		if delete_only:
			text(message if message!="" else tr2("Bu oturumda yalnızca hesabı silebilir veya çıkış yapabilirsin.","You can delete this account or sign out."),243,205)
			btn(tr2("Hesabı sil","Delete account"),490,delete_screen)
			btn(tr2("Çıkış yap","Sign out"),640,sign_out)
			btn(app.t("back"),1090,app.show_home)
			return
		var ready=active and service.config.accounts and remote.available
		var title=tr2("Misafir · Kayıt bu cihazda","Guest · Saved on this device")
		if user!="":title=tr2("Bağlı hesap","Connected account")
		if not ready:title+="\n"+tr2("Çevrimdışı oynayabilirsin.","You can play offline.")
		text(message if message!="" else title,165,132,24)
		if user=="":
			if ready and service.config.apple_oauth:
				btn(tr2("Apple ile giriş","Sign in with Apple"),319,auth.bind("apple","login"))
			if ready:btn(tr2("Google ile giriş","Sign in with Google"),442,auth.bind("google","login"))
		else:
			btn(tr2("Hesap bağla","Link a provider"),319,link_screen)
			btn(tr2("Çıkış yap","Sign out"),442,sign_out)
		btn(tr2("Reklam tercihleri","Ad choices"),565,choices)
		btn(tr2("Reklam bildir","Report an ad"),688,report)
		if user!="":
			btn(tr2("Cüzdan ve kayıt","Wallet & saves"),811,sync_screen)
		else:btn(tr2("Misafir devam et","Continue as guest"),811,app.show_home,true)
		btn(tr2("Hesap silme","Account deletion") if user=="" else tr2("Hesabı sil","Delete account"),934,delete_screen)
	if FactoryCommerce.owns(app.profile):
		app.button(tr2("Destekçi","Supporter"),Rect2(52,1090,294,106),looks)
		app.button(app.t("back"),Rect2(370,1090,298,106),app.show_settings.bind(app.settings_source))
		return
	btn(app.t("back"),1090,app.show_settings.bind(app.settings_source))

func looks():
	if not FactoryCommerce.owns(app.profile):return
	app._new_page("looks")
	text(tr2("Destekçi görünümleri","Supporter styles"),103,125,36)
	var i=0
	for room in FactoryCommerce.LOOKS:
		var active_look=app.profile.commerce.premium_equipped.get(room,"")!=""
		var name=tr2(["Atölye","Sergi","Sevkiyat"][i],["Workshop","Gallery","Dispatch"][i])
		var row=btn(name+" · "+app.t("on" if active_look else "off"),330+i*171,change_look.bind(room,not active_look))
		row.disabled=not app.profile.economy.rooms.has(room)
		i+=1
	btn(app.t("back"),1000,account)

func change_look(room,on):
	service.equip(room,on)
	looks()

func route(key):
	return Routes.for_game(key,app.locale.language) if adult() else ""

func support(key="support"):
	# Older callers must also stay inside the app.
	if key=="delete_account":
		delete_screen()
		return
	var dest=route(key)
	if dest.is_empty():return
	app._new_page("support")
	var index=["support","privacy","marketing","report_ad"].find(key)
	text(tr2(["Destek","Gizlilik Politikası","Oyun sayfası","Reklam bildir"][index],["Support","Privacy Policy","Game page","Report an ad"][index]),58,102,34)
	var status=text(tr2("Sayfa tarayıcıda açılır. Bağlantı yoksa adresi kopyalayabilirsin. Oyun kaydın burada kalır.","Opens in your browser. If offline, copy the email address. Your game stays here."),180,188,23)
	var mail=service.config.support_email
	text(mail,376,82,24)
	btn(tr2("Sayfayı aç","Open page"),500,open_link.bind(key,status),true)
	btn(tr2("E-postayı kopyala","Copy email address"),640,copy_email.bind(status))
	if key=="support":btn(tr2("Oyun sayfası","Game page"),780,support.bind("marketing"))
	btn(app.t("back"),1000,app.show_settings.bind(app.settings_source))

func open_link(key,status):
	if key=="delete_account":
		delete_screen()
		return
	var url=route(key)
	if not url.is_empty() and OS.shell_open(url)!=OK:
		status.text=tr2("Sayfa açılamadı. Bağlantını kontrol et.","Page unavailable. Check your connection.")

func copy_email(status):
	if not adult():return
	DisplayServer.clipboard_set(service.config.support_email)
	status.text=tr2("Adres kopyalandı.","Address copied.") if DisplayServer.clipboard_get()==service.config.support_email else tr2("Adres kopyalanamadı.","Unable to copy.")

func report():
	if not adult():return
	app._new_page("report")
	text(tr2("Reklam bildir","Report an ad"),108,120,37)
	text(tr2("Reklama tıklaman gerekmez. Yalnız reklam türü ve platform taslağa eklenir. Göndermeden önce metni kontrol et.","No ad click needed. Only format and platform are included. Review the email before sending."),280,290)
	var details=(reporting if reporting!="" else tr2("Tür belirtilmedi","Format unspecified"))+" · "+OS.get_name()
	var detail=text(details,569)
	btn(tr2("Bildirim sayfası","Report page"),693,open_link.bind("report_ad",detail))
	btn(tr2("E-posta taslağını aç","Open email draft"),825,func():OS.shell_open("mailto:"+service.config.support_email+"?subject=PUNCH%20FACTORY&body="+details.uri_encode()))
	btn(app.t("back"),1000,account)

func choices():
	app._new_page("choices")
	text(tr2("Reklam tercihleri","Ad choices"),130,112,36)
	text(tr2("Kişiselleştirme ve uygulamalar arası izleme kapalı. Reklamlar içerik ve genel bölgeye göre değişebilir. Tercihini geri çekince reklam istekleri durur.","Personalisation and cross-app tracking are off. Ads may vary by context and general region. Withdrawing stops ad requests."),286,327)
	if service.privacy_required:btn(app.t("privacy_options"),655,service.privacy_options)
	elif trial_channel() and ump_state=="error" and app.profile.audience.version==1:
		btn(tr2("Bağlantıyı yeniden dene","Retry connection"),655,retry_consent)
	if app.profile.audience.version==1:btn(tr2("Reklam isteğini durdur","Stop ad requests"),820,withdraw)
	elif adult():btn(tr2("Tercihleri yeniden kontrol et","Check choices again"),820,recheck_ads)
	btn(app.t("back"),1000,account)

func retry_consent():
	if not active or not adult() or not trial_channel() or not enable_test or not policy or withdrawn or app.profile.audience.version!=1:return
	if app.current_screen!="choices" or ump_state!="error":return
	ump_state="pending"
	native_call("consent",service.config.get("review_units",service.config.ad_slots.ios))
	choices()

func recheck_ads():
	if not adult() or not active or app.current_screen!="choices" or app.profile.audience.version!=2:return
	var profile=app.profile.duplicate(true)
	profile.audience.version=1
	if not app._commit_profile(profile):return
	withdrawn=false
	# This permits a new UMP check only. A choice is never an SDK grant.
	consent=false
	if enable_test and policy:
		var platform=OS.get_name().to_lower()
		if service.config.ad_slots.has(platform):native_call("consent",service.config.get("review_units",service.config.ad_slots[platform]))
	elif local_guest():refresh_guest_policy()
	elif not delete_only:refresh_policy()
	choices()

func suspend_ads():
	sdk_ready=false
	trial_request.clear()
	consent=false
	native_call("pause_ads")
	loading=false
	ad_ready=false
	hide_banner()

func withdraw():
	if not adult():return
	withdrawn=true
	distribution_policy({})
	suspend_ads()
	native_call("stop_ads")
	var p=app.profile.duplicate(true)
	p.audience.version=2
	if guest_store!=null:
		var original=guest_store.load_profile(app.levels)
		original.audience.version=2
		if not guest_store.save_profile(original):return
	if app._commit_profile(p):choices()

func change_store(storage,profile):
	app.store=storage
	app.profile=profile
	app.transactions=ProfileTransactions.new(storage,app.levels)
	app._apply_settings()

func clear_session():
	restoring_identity=false
	offline_account=false
	syncing=false
	awaiting_choice=false
	refresh_at=0
	reconnect_at=0
	last_snapshot=""
	service._set_overlay(false)
	if busy in ["login","session","link","reauth","delete","deleting"]:service._set_overlay(false)
	distribution_policy({})
	if guest_store!=null:
		change_store(guest_store,guest_store.load_profile(app.levels))
		guest_store=null
		account_store=null
	epoch+=1
	ad_ready=false
	loading=false
	pending_page=null
	grant_generation=-1
	placement=""
	close_by=0
	pending_level=0
	server_time=0
	measured=0
	if not pending_cost.is_empty():service._set_overlay(false)
	pending_cost.clear()
	queued.clear()
	pending_refresh=0
	user=""
	delete_only=false
	confirming.clear()
	local_backup.clear()
	sync_preview.clear()
	provider_to_link=""
	message=""
	wallet={}
	token=""
	quota={}
	issued.clear()
	trial_request.clear()
	busy=""
	request_id=""
	available.clear()
	remote.cancel()
	native_call("logout")
	service.changed.emit()

func sign_out():
	clear_session()
	app.show_home()
	refresh_guest_policy()

func link_screen():
	app._new_page("link")
	text(tr2("Hesap bağlama","Link a provider"),124,100,36)
	text(tr2("Yeni giriş yöntemini bu hesaba bağlamak için önce yeniden doğrula. E-posta adreslerine göre birleştirme yapılmaz.","Verify again before linking another provider to this account. Email addresses are never used for merging."),271,290)
	btn(tr2("Apple bağla","Link Apple"),668,start_link.bind("apple")).disabled=not service.config.apple_oauth
	btn(tr2("Google bağla","Link Google"),808,start_link.bind("google"))
	btn(app.t("back"),995,account)

func start_link(provider):
	if user=="" or busy!="" or app.current_screen!="link":return
	provider_to_link=provider
	auth(available.provider,"reauth")

func deletion_provider():
	return "apple" if available.get("apple_linked")==true else available.get("provider","")

func sandbox_deletion()->bool:
	return remote.url==service.REVIEW_API

func deletion_confirmed(result:Dictionary)->bool:
	return result.get("deleted") is bool and result.deleted and result.get("sandbox",false) is bool and result.get("sandbox",false)==sandbox_deletion()

func deletion_notice()->String:
	if sandbox_deletion():
		return tr2("Bu sürümdeki hesabın silindi. Misafir kaydın korundu.","Account for this edition deleted. Guest save retained.")
	return tr2("Hesabın silindi. Misafir kaydın korundu.","Account deleted. Guest save retained.")

func delete_screen():
	if not adult() or busy!="":return
	app._new_page("delete")
	text(tr2("Hesabı sil","Delete account"),82,105,39)
	if user.is_empty():
		# A guest has no verified owner. Do not create a Firebase account, erase
		# a local save or call a provider just because this page was opened.
		text(tr2("Şu an misafir olarak oynuyorsun. Bu cihazdaki oyun kaydın korunur.","You’re playing as a guest. Your save on this device stays safe."),256,171)
		text(tr2("Bir oyun hesabını silmek için önce o hesapla giriş yap. Ardından Hesabı sil’i seç ve kimliğini doğrula.","To delete an existing game account, sign in to that account first. Then choose Delete account and verify your identity."),480,231)
		if active and service.config.accounts and remote.available:
			btn(tr2("Giriş seçenekleri","Sign-in options"),841,account,true)
		else:
			text(tr2("Oturum açılamıyor. Bağlantını kontrol edip tekrar dene.","Sign-in is unavailable. Check your connection and try again."),748,165,24)
			btn(app.t("back"),980,account)
		return
	if sandbox_deletion():
		text(tr2("Yalnız bu sürümdeki oyun hesabın, bulut kaydın ve bakiyen silinir. Diğer sürümdeki hesabın, misafir kaydın ve Apple veya Google bağlantın korunur.","Only the game account, cloud save and balance for this edition will be deleted. Your other account, guest save and Apple or Google connection stay intact."),198,231,25)
	else:
		text(tr2("Oyun hesabın, bulut kaydın, oturumların ve çevrimiçi bakiyen kalıcı olarak silinir. Misafir kaydın ve Apple veya Google hesabın korunur.","Your game account, cloud save, sessions and online balance will be permanently deleted. Your guest save and Apple or Google account stay intact."),198,231,25)
	text(tr2("Hesaptan ayrılmış işlem özetleri 180 gün, eski oturumları engelleyen kimlik özeti 24 saat saklanır.","Unlinked transaction digests are kept for 180 days. A user ID digest blocks old sessions for 24 hours."),441,182,23)
	if not delete_only:text(str(wallet.get("coins",0))+" "+app.t("coins_tab")+" · "+str(wallet.get("diamonds",0))+" "+app.t("diamonds_tab"),670)
	btn(tr2("Yeniden doğrula","Verify again"),817,verify_deletion.bind(user,generation))
	btn(app.t("back"),980,account)

func verify_deletion(owner,page):
	if app.current_screen!="delete" or page!=generation or not adult() or owner!=user or user=="" or busy!="":return
	if service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty():
		deletion_retry(tr2("Bekleyen satın alma tamamlanınca tekrar dene.","Try again once your pending purchase is complete."))
		return
	auth(deletion_provider(),"delete")
	if busy=="" and page==generation:
		deletion_retry(tr2("Kimlik doğrulama başlatılamadı.","Verification could not start."))

func deletion_retry(reason):
	app._new_page("delete")
	text(tr2("Hesabı sil","Delete account"),112,103,36)
	text(reason,348,276)
	btn(tr2("Tekrar dene","Try again"),762,delete_screen,true)
	btn(app.t("back"),947,account)

func connected_cache()->bool:
	return not delete_only and adult() and active and not user.is_empty() and remote.available and service.config.accounts and account_store!=null and account_store==app.store and app.store.account_owner==user.sha256_text() and guest_store!=null

func city_share(offer:Dictionary)->int:
	if not connected_cache() or busy!="" or offline_account or offer.is_empty() or offer!=CircuitBook.quote(app.profile.economy) or not app.profile.economy.collection.has("car"):return 0
	var key="city:"+str(offer.step)
	if retryable(key):return app.profile.commerce.outbox.get("part",offer.cost)
	var covered=available.get("city_funds",{}).get(str(offer.step),0)
	var part=covered if covered else maxi(0,int(offer.cost)-int(app.profile.economy.wallet))
	if part<=0 or part>offer.cost or part+int(app.profile.economy.wallet)<offer.cost:return 0
	if not covered and int(wallet.get("coins",0))<part:return 0
	return part

func online_city(offer:Dictionary)->bool:
	return city_share(offer)>0

func retryable(key:String)->bool:
	return app.profile.commerce.get("outbox",{}).get("id")==FactoryPacks.Costs.command(app.store.account_owner,key)

func helper_source(kind:String,key:String)->String:
	if not connected_cache() or busy!="" or offline_account or app.session.mode!="campaign" or TrackPilot.remaining(app.profile,kind)>0:return ""
	if retryable(key):return app.profile.commerce.outbox.fund
	if int(wallet.get(kind,0))>0:return kind
	var cost=2 if kind=="hint" else 1
	if int(app.profile.assists.wallet)<cost and int(wallet.get("diamonds",0))+int(app.profile.assists.wallet)>=cost:return "diamonds"
	return ""

func confirm_online(key:String,action:Dictionary,title:String,price:String,apply:Callable):
	if not connected_cache() or busy!="" or offline_account or not apply.is_valid():return
	var ticket=generation
	var owner=user
	var id=FactoryPacks.Costs.command(app.store.account_owner,key)
	if action.get("fund")=="diamonds" and action.get("helper")=="hint":
		if retryable(key):
			if app.profile.commerce.outbox.has("part"):action.contribution=app.profile.commerce.outbox.part
		elif int(wallet.get("diamonds",0))<2:action.contribution=1
	var explanation=tr2("Çevrimiçi cüzdandan kullan. Cihazdaki bakiyen değişmez.","Use your online wallet. Your device balance stays the same.")
	if action.has("contribution"):
		var total=CircuitBook.quote(app.profile.economy).cost if action.has("city_step") else 2
		explanation=tr2("Bu cihazdan %d, çevrimiçi cüzdandan %d kullan.","Use %d from this device and %d from your online wallet.")%[total-action.contribution,action.contribution]
	var go=func():
		if not connected_cache() or busy!="" or offline_account or ticket!=generation or owner!=user or not apply.is_valid():return
		var snapshot=app.profile.duplicate(true)
		# Persist the stable operation key before network I/O. On timeout,
		# repeating the same action obtains the original debit and no new charge.
		snapshot.commerce.outbox={"id":id,"fund":action.get("fund","coins")}
		if action.has("contribution"):snapshot.commerce.outbox.part=action.contribution
		if not app._commit_profile(snapshot):return
		pending_cost={"id":id,"owner":owner,"ticket":ticket,"apply":apply}
		busy="spend"
		service._set_overlay(true)
		if not remote.send("spend",{"command":id,"action":action}) and busy=="spend":complete_cost(false,{})
	app.confirm_cost(title,explanation,price,0,go)

func complete_cost(ok:bool,result:Dictionary):
	if busy!="spend" or pending_cost.is_empty():return
	var pending=pending_cost
	pending_cost={}
	busy=""
	service._set_overlay(false)
	if not ok or pending.owner!=user or not connected_cache() or not pending.apply.is_valid() or generation!=pending.ticket or result.get("command")!=pending.id or result.get("applied",0)!=app.profile.commerce.get("outbox",{}).get("part",0) or not result.get("wallet") is Dictionary:
		message=tr2("İşlem doğrulanamadı. Aynı işlemi yeniden dene.","Could not confirm. Retry the same action.")
		return
	wallet=result.wallet
	available.built=result.built
	available.city_funds=result.get("city_funds",{})
	pending.apply.call(pending.id)
	FactoryBalance.refresh(app)

func diagnostic(stage,reason="rejected",status=0):
	# Never display or log provider messages, URLs, raw payloads or server fields.
	var key=stage if stage in LOGIN_STAGES else "auth_config"
	diagnosis=key+" / "+(reason if reason in ["timeout","cancelled","rejected","offline","invalid"] else "rejected")
	if status is int and status>=100 and status<=599:diagnosis+=" / "+str(status)
	print("PF_SIGNIN ",diagnosis)
	return ""

func auth(provider,op):
	if app.store.sandbox_source!=null and not service.sandbox_cloud():return
	if service.distribution_pending or (service.needs_environment() and service.store_environment!="verified" and op!="delete"):return
	if not active or not adult() or not remote.available or not service.config.accounts or busy!="" or service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty():return
	if delete_only and op!="delete":return
	if op=="delete" and (app.current_screen!="delete" or provider!=deletion_provider()):return
	if provider not in ["google","apple"] or (provider=="apple" and not service.config.apple_oauth):return
	if op not in ["login","reauth","link","delete"] or (op=="login")!=(user==""):return
	epoch+=1
	busy=op
	reconnect_at=0
	restoring_identity=false
	diagnosis=""
	auth_deadline=Time.get_ticks_msec()+160000
	service._set_overlay(true)
	if not native_call("auth",{"provider":provider,"operation":op,"audience":app.profile.audience.group}):
		handle({"kind":"auth","status":"failed","epoch":epoch,"stage":"auth_config"})

func reply(path,ok,result):
	if path=="merge" and syncing:
		syncing=false
		if not connected_cache():return
		if ok and result.get("rev")==available.progress.rev+1 and result.get("state") is Dictionary:
			available.progress=result
			last_snapshot=sent_snapshot
			if signature(snapshot(app.profile))==last_snapshot:
				var next=app.profile.duplicate(true)
				next.commerce.cloud_stamp=last_snapshot
				app._commit_profile(next)
		else:reconnect_at=Time.get_ticks_msec()+9000
		return
	if path=="delete":
		finish_deletion(ok,result)
		return
	# Late background replies must not reset or replace a provider operation.
	if busy in ["login","reauth","link","session","delete","deleting"] and path in ["sync","quota","daily","cancel"]:
		if path=="daily":queued.clear()
		if not ok:
			quota.clear()
			distribution_policy({})
		return
	if path=="spend":
		complete_cost(ok,result)
		return
	if not ok:
		if path in ["session","sync","quota","daily","reserve"]:distribution_policy({})
		if path=="daily":
			queued.clear()
			return
		if path in ["quota","sync"]:quota.clear()
		if path=="purchase":
			confirming.clear()
			service.note="unverified"
			service.changed.emit()
		if path=="session":
			if remote.http_status not in [401,403] and (restoring_identity or service.config.get("environment")=="distribution"):
				offline_retry()
				return
			clear_session()
			message=tr2("Oyun sunucusu oturumu doğrulayamadı. Yerel kaydın korunuyor.","The game server could not confirm your session. Your local save is safe.")+diagnostic(remote.failure_stage if remote.failure_stage!="" else "session","rejected",remote.http_status)
			account()
			return
		if path in ["merge","sync"] and user!="" and app.current_screen=="merge":
			busy=""
			message=tr2("Kayıt eşitlenemedi. Cüzdan ve kayıt bölümünden tekrar dene.","Save not synced. Retry from Wallet & saves.")+diagnostic("merge")
			account()
			return
		message=tr2("Bağlantı kurulamadı. Yerel kaydın korunuyor.","Connection failed. Your local save is safe.")
		busy=""
		if app.current_screen=="account":account()
		return
	if path=="session":
		var was_restore=restoring_identity
		restoring_identity=false
		busy=""
		service._set_overlay(false)
		if was_restore and result.get("absent")==true:
			sign_out()
			return
		if result.get("delete_only")==true:
			distribution_policy({})
			if not result.get("account") is String or result.account.length()!=36 or (user!="" and user!=result.account):
				diagnostic("owner","invalid")
				sign_out()
				return
			if guest_store!=null:
				change_store(guest_store,guest_store.load_profile(app.levels))
				guest_store=null
				account_store=null
			delete_only=true
			message=""
			user=result.account
			available=result
			wallet={}
			quota={}
			account()
			return
		if not result.get("account") is String or result.account.length()!=36 or not result.get("wallet") is Dictionary or not result.get("progress") is Dictionary or (user!="" and user!=result.account):
			diagnostic("owner","invalid")
			sign_out()
			return
		user=result.account
		offline_account=false
		refresh_at=Time.get_ticks_msec()+2700000
		native_call("owner",{"id":user})
		wallet=result.wallet
		available=result
		policy_revision+=1
		distribution_policy(result)
		message=""
		if not prepare_account(result,was_restore):
			sign_out()
			return
		if not awaiting_choice:
			if not was_restore:account()
			elif app.current_screen=="home":app.show_home()
			elif app.current_screen=="account":account()
			service.resume()
		service.changed.emit()
		if service.config.live_traffic and consent:remote.send("quota",{})
	elif path=="purchase":
		var tx=result.get("transaction","")
		var receipt=confirming.get(tx,{})
		confirming.erase(tx)
		if receipt.get("product")==service.REMOVE and receipt.get("account")==user and result.get("product")==service.REMOVE and result.get("verified")==true and result.get("revoked") is bool:
			service.apply_ownership(not result.revoked,true)
			service.native.finish(receipt.id)
			return
		if user!="" and receipt.get("account")==user and result.get("verified")==true and result.get("product")==receipt.product and result.get("wallet") is Dictionary:
			wallet=result.wallet
			FactoryBalance.refresh(app)
			if app._commit_profile(app.profile.duplicate(true)) and app.store.confirm_delivery(app.profile):
				service.pending.erase(receipt.product)
				service.native.finish(receipt.id)
				service.note="complete"
			else:service.note="save_failed"
		else:service.note="unverified"
		service.changed.emit()
	elif path=="merge":
		busy=""
		if user=="" or generation!=merge_gen or app.current_screen!="merge":return
		if not apply_state(result):
			message=tr2("Kayıt uyuşmuyor. Yerel kopyan korundu.","Save conflict. Local copy retained.")+diagnostic("merge","invalid")
			account()
			return
		available.progress=result
		awaiting_choice=false
		last_snapshot=signature(result.state)
		service.resume()
		sync_screen()
	elif path in ["quota","daily"]:
		quota=result
		server_time=int(result.now_s)
		measured=Time.get_ticks_msec()
		service.changed.emit()
	elif path=="reserve":
		var slot=busy
		busy=""
		if grant_generation!=generation or not active or not consent or not adult() or not policy or not slot in AdPolicy.LIMITS:
			remote.send("cancel",{"ticket":result.ticket})
			return
		issued[result.ticket]=slot
		show_ad(slot,result.ticket)
	elif path=="sync":
		if user=="" or not result.get("wallet") is Dictionary:return
		if result.wallet!=wallet:
			message=tr2("Cüzdan güncellendi.","Wallet updated.")
			pending_refresh=0
		wallet=result.wallet
		if result.has("built"):available.built=result.built
		if result.has("city_funds"):available.city_funds=result.city_funds
		FactoryBalance.refresh(app)
		if result.get("advertising",{}).get("enabled")!=true:distribution_policy({})
		elif not policy:refresh_policy()
		if service.config.live_traffic and consent:remote.send("quota",{})

func deliver_owned(receipt):
	if delete_only or (not FactoryPacks.valid(receipt) and receipt.get("product")!=service.REMOVE) or user=="" or receipt.get("account")!=user or not remote.available:return
	var key=receipt.id.sha256_text()
	if confirming.has(key):return
	confirming[key]=receipt
	if not remote.send("purchase",{"platform":receipt.platform,"proof":receipt.id if receipt.platform=="android" else receipt.proof}):
		confirming.erase(key)

func sync_screen():
	if delete_only or user=="":return
	app._new_page("merge")
	var state=available.progress
	text(tr2("Çevrimiçi cüzdan","Online wallet"),52,108,35)
	text("%d %s  ·  %d %s"%[wallet.coins,app.t("coins_tab"),wallet.diamonds,app.t("diamonds_tab")],177)
	text(tr2("Yerel bitirişler","Local clears")+" · "+str(app.profile.completed.size())+"\n"+tr2("Hesaptaki bitirişler","Account clears")+" · "+str(state.state.get("completed",[]).size()),307,159)
	text(tr2("Tamamlanan bölümler birleşir. Tahta ve ayarlar için bir kaynak seç. Yerel cüzdan ayrı kalır.","Clears are combined. Pick a board and settings. The local wallet stays separate."),468,176,23)
	btn(tr2("Bu cihazı seç","Use this device"),656,merge.bind("local")).disabled=busy!=""
	btn(tr2("Hesabı seç","Use account"),775,merge.bind("remote")).disabled=busy!="" or state.rev==0
	if state.rev>1:
		btn(tr2("Önceki kayıt","Previous save"),895,merge.bind("rollback")).disabled=busy!=""
		app.button(tr2("Çıkış yap","Sign out"),Rect2(52,1052,291,106),sign_out)
		app.button(app.t("back"),Rect2(366,1052,302,106),account)
		return
	btn(tr2("Çıkış yap","Sign out"),901,sign_out)
	btn(app.t("back"),1052,account)

func merge(choice):
	if delete_only or user=="" or busy!="" or syncing or app.current_screen!="merge":return
	merge_gen=generation
	if not app.store.save_profile(app.profile):return
	local_backup=app.profile.duplicate(true)
	var chosen=snapshot(app.profile)
	busy="merge"
	if not remote.send("merge",{"snapshot":chosen,"choice":choice,"rev":available.progress.rev}):busy=""

func apply_state(result,stamp=""):
	if app.store.sandbox_source!=null and not service.sandbox_cloud():return false
	# The guest file and account data have separate stores. Do not copy receipts,
	# paid funds, local purchases, ad tickets or audience data from a peer.
	if delete_only or user.is_empty() or not result.get("state") is Dictionary or not result.get("rev") is int:return false
	var state=result.state
	if not state.get("completed") is Array or not state.get("board") is Dictionary or not state.get("settings") is Dictionary:return false
	if result.rev!=available.progress.rev+1 or state.completed!=app.store._valid_completed(state.completed):return false
	var storage=cache_for(user)
	var profile=storage.load_profile(app.levels)
	for n in state.completed:
		if n in profile.completed:continue
		var r=FactoryEconomy.completion(profile,n,app.levels)
		if not r.ok:return false
		profile=r.profile
	profile.audience=app.profile.audience.duplicate()
	profile.ad_progress.seen=AdPolicy.initial(profile.completed).seen
	profile.commerce.cloud_stamp=stamp if stamp!="" else signature(state)
	var steps=available.get("built",0)
	if not steps is int or steps<0 or steps>CircuitBook.LIMIT:return false
	var parts=available.get("city_funds",{})
	var target=state.get("city",0)
	if not parts is Dictionary or not target is int or target<0 or target>CircuitBook.LIMIT:return false
	target=maxi(steps,target)
	for k in parts:
		if not k is String or not k.is_valid_int() or str(int(k))!=k or int(k)<0 or int(k)>=CircuitBook.LIMIT or not parts[k] is int or parts[k]<=0 or parts[k]>CircuitBook.price(int(k)):return false
		target=maxi(target,int(k)+1)
	while CircuitBook.count(profile.economy)<target and profile.economy.collection.has("car"):
		var offer=CircuitBook.quote(profile.economy)
		var portion=parts.get(str(offer.step),0)
		var restored={}
		if offer.step<steps or portion>0:
			restored=FactoryPacks.Costs.build(profile,storage.account_owner,offer,portion)
		elif CircuitBook.can_build(profile.economy,offer):
			# A cloud step never mints currency. Replay only local earned funds.
			restored=CircuitBook.build(profile,offer)
		if restored.is_empty():break
		profile=restored
	profile.active=state.board.duplicate(true)
	profile.settings=state.settings.duplicate(true)
	if not profile.active.is_empty():
		var n=profile.active.get("level_id")
		if not n is int or n<1 or n>profile.unlocked or not storage._valid_active(profile.active,app.levels[n-1]):return false
	FactoryAssists.sync(profile,app.levels)
	if not storage.save_profile(profile):return false
	if guest_store==null:guest_store=app.store
	account_store=storage
	change_store(storage,storage.last_saved_profile)
	return true

func trial_channel():
	if service.review_selected:
		var base_slot=guest_store if guest_store!=null else app.store
		return service.sandbox_cloud() and base_slot.sandbox_source!=null and not base_slot.sandbox_blocked and TrialAds.verified_units(service.config.get("review_units"))
	if not OS.has_feature("internal_ads") or not OS.has_feature("ios_sandbox_iap") or OS.has_feature("ios_production_iap"):return false
	if service.store_channel!="sandbox" or service.review_selected or service.distribution_pending or service.config.get("ios_store")!="sandbox":return false
	if service.config.get("ios_bundle")!=FactoryPacks.BUNDLE:return false
	if service.config.get("api")!="" and (service.config.api!=service.REVIEW_API or not service.sandbox_cloud()):return false
	var base=guest_store if guest_store!=null else app.store
	return base.sandbox_source!=null and base.path!=base.sandbox_source.path and not base.sandbox_blocked and TrialAds.official(service.config)

func trial_ready():
	if awaiting_choice or not (local_guest() or (connected_cache() and app.store.trial_parent==guest_store and remote.token!="")):return false
	return not offline_account and not restoring_identity and enable_test and policy and started and sdk_ready and consent and active and not withdrawn and not delete_only and adult() and app.profile.audience.version==1 and service.store_environment=="verified" and trial_channel()

func trial_now():
	# UTC is for the isolated, non-transferable trial only. Production uses the server clock.
	if trial_time==0:
		trial_time=int(Time.get_unix_time_from_system())
		trial_ticks=Time.get_ticks_msec()
	return trial_time+(Time.get_ticks_msec()-trial_ticks)/1000

# TestFlight rewards belong to the active spendable profile. Never credit the
# inactive guest file or mutate the server wallet reserved for verified SSV.
func trial_save(candidate):
	return trial_ready() and app._commit_profile(candidate)

func trial_refresh():
	var p=app.profile
	if p.audience.group!="adult" or p.audience.version!=1:return false
	quota=TrialAds.quota(p.economy,trial_now())
	# Production lists eligible series. The local journal records already claimed ones.
	var run=p.modes.daily
	var day=run.get("day","")
	var eligible=run.get("status")=="COMPLETE" and ("daily:"+day) in p.economy.daily_rewarded_ids and not day in quota.series
	quota.series=[day] if eligible else []
	return true

func trial_open():
	var p=app.profile.duplicate(true)
	var now=trial_now()
	if not p.economy.has("ad_trial"):
		p.economy.ad_trial=TrialAds.empty()
		if app.store.account_owner!="":p.economy.ad_trial.owner=app.store.account_owner
	if p.economy.ad_trial.until>now:return
	p.economy.ad_trial.until=now+AdPolicy.GAP
	if not trial_save(p):
		message=tr2("Kayıt yapılamadı.","Could not save.")
		return
	trial_refresh()
	if trial_request.get("id")==request_id:trial_request.at=now

func trial_earned(id):
	var grant=trial_request
	trial_request={}
	if not trial_ready() or grant.get("id")!=id or grant.get("generation")!=generation or grant.get("epoch")!=epoch:return
	if not grant.has("at") or grant.slot!=placement or grant.store!=app.store or grant.owner!=user:return
	var before=reward_balance(grant.slot)
	var candidate=app.profile.duplicate(true)
	var amount={"coins":300,"daily_bonus":50,"diamond":1,"hint":1,"undo":1}[grant.slot]
	if TrialAds.award(candidate,id,grant.slot,grant.at,grant.day) and trial_save(candidate) \
			and reward_balance(grant.slot)==before+amount and app.store.confirm_delivery(app.profile):
		trial_refresh()
		var unit={"coins":tr2("Jeton","coins"),"daily_bonus":tr2("Jeton","coins"),"diamond":tr2("Elmas","diamond"),"hint":tr2("ipucu","hint"),"undo":tr2("geri alma","undo")}[grant.slot]
		message=tr2("+%d %s · Yeni toplam %d","+%d %s · New total %d")%[amount,unit,before+amount]
		FactoryBalance.refresh(app)
	else:message=tr2("Ödül kaydı doğrulanamadı.","Could not verify the reward.")
	if is_instance_valid(earn_summary):earn_summary.text=summary_caption()
	service.changed.emit()

func reward_balance(slot):
	if slot in ["hint","undo"]:return TrackPilot.remaining(app.profile,slot)
	return FactoryBalance.visible_amount(app,slot=="diamond")

func ctx():
	var now=server_time+int((Time.get_ticks_msec()-measured)/1000) if server_time else 0
	var trial=trial_ready()
	var deadline=int(quota.get("next_fullscreen_s",0))
	if trial:
		now=trial_now()
		deadline=int(app.profile.economy.get("ad_trial",{}).get("until",0))
	return {"age_checked":adult(),"audience":app.profile.audience.group,"territory_ok":policy,"consent_checked":consent,"can_request":consent,
	"policy_enabled":policy,"online":active,"foreground":active,"config_ok":started,"platform":"ios" if trial else OS.get_name().to_lower(),"clear_screen":not service.overlay and not app.page.has_node("Checkout"),
	"no_fullscreen":request_id=="","loaded":ad_ready,"screen":app.current_screen,"identity_ok":user!="" or trial,"now_s":now,
	"next_fullscreen_s":maxi(deadline,now+ceili(maxi(0,next_ms-Time.get_ticks_msec())/1000.0))}

func offers_visible():
	if enable_test:return can_offer()
	return adult() and app.profile.audience.version==1 and not enable_test and policy and service.config.live_traffic and connected_cache() and can_offer()

func can_offer():
	if enable_test:return trial_ready() and AdPolicy.can_request(ctx()) and trial_refresh()
	return remote.available and service.config.accounts and AdPolicy.can_request(ctx()) and user!="" and quota.get("valid")==true and quota.get("utc_day")==int(ctx().now_s)/86400

func daily(panel,day):
	if not offers_visible():return
	var run=app.profile.modes.daily
	if run.get("day")!=day or run.get("status")!="COMPLETE":return
	if not day in quota.get("series",[]):
		if run.has("daily_moves") and not queued.has(day) and service.config.live_traffic:
			queued[day]=true
			remote.send("daily",{"day":day,"orders":run.daily_moves})
		return
	var info=offer("daily_bonus",day)
	var b=FactoryButton.create(panel,caption("daily_bonus",info),Rect2(0,110,632,114),request.bind("daily_bonus",day),true)
	b.disabled=not can_offer() or not info.show

func offer(slot,day=""):
	if trial_ready():trial_refresh()
	var context=ctx()
	context.screen="daily_result" if slot=="daily_bonus" else "shop"
	context.loaded=true
	context.earned_day_eligible=day in quota.get("series",[]) and app.profile.modes.daily.get("day")==day and app.profile.modes.daily.get("status")=="COMPLETE"
	return AdPolicy.offer(context,slot,quota)

func caption(slot,row):
	var name={"coins":tr2("300 Jeton","300 coins"),"diamond":tr2("1 Elmas","1 diamond"),"hint":tr2("1 ipucu","1 hint"),"undo":tr2("1 geri alma","1 undo"),"daily_bonus":tr2("50 Jeton","50 coins")}[slot]
	if not can_offer():return name+" · "+tr2("Kullanılamıyor","Unavailable")
	var secs=row.wait_s if row.left else 86400-int(ctx().now_s)%86400
	if secs>0:return name+" · %d/%d · %02d:%02d:%02d"%[row.left,AdPolicy.LIMITS[slot],secs/3600,(secs/60)%60,secs%60]
	return name+" · %d/%d · "%[row.left,AdPolicy.LIMITS[slot]]+tr2("Reklam izle","Watch ad")

func earn():
	if not offers_visible():return
	message=""
	app._new_page("earn")
	text(tr2("Reklamla kazan","Earn with ads"),54,112,38)
	for i in 4:
		var slot=["coins","diamond","hint","undo"][i]
		var row=offer(slot)
		var button=btn(caption(slot,row),238+i*157,request.bind(slot,""))
		button.disabled=not can_offer() or not row.show
		offer_buttons[slot]=button
	earn_summary=text(summary_caption(),889,131,23)
	btn(app.t("back"),1050,app.show_shop)

func summary_caption():
	var remaining=86400-int(ctx().now_s)%86400
	var summary=tr2("Kalan %d/6 · Yenilenme %02d:%02d:%02d","%d/6 left · Reset in %02d:%02d:%02d")%[int(quota.get("remaining",0)),remaining/3600,(remaining/60)%60,remaining%60]
	if trial_ready():
		var p=app.profile
		var status=tr2("%d Jeton · %d Elmas · %d ipucu · %d geri alma","%d coins · %d diamonds · %d hints · %d undos")%[reward_balance("coins"),reward_balance("diamond"),TrackPilot.remaining(p,"hint"),TrackPilot.remaining(p,"undo")]
		return summary+"\n"+(status if message=="" else message)
	return message if message!="" else summary

func ad_helper(kind:String)->bool:
	if not offers_visible() or kind not in ["hint","undo"] or app.session.mode!="campaign" or app.current_screen not in ["game","loss"]:return false
	if TrackPilot.remaining(app.profile,kind)>0 or app.profile.assists.wallet>=(2 if kind=="hint" else 1):return false
	var row=offer(kind)
	if not row.show:return false
	var owner=generation
	var confirm=func():
		if owner!=generation or not offers_visible() or not offer(kind).show:return
		reserve_ad(kind,"")
	app.confirm_cost(app.t(kind),caption(kind,row),summary_caption(),0,confirm)
	return true

func request(slot,day):
	if busy!="" or not offers_visible() or not offer(slot,day).show:return
	if app.current_screen!=("mode_result" if day!="" else "earn"):return
	reserve_ad(slot,day)

func reserve_ad(slot,day):
	if busy!="" or not offers_visible() or not offer(slot,day).show:return
	if enable_test:
		if not trial_ready() or request_id!="" or service.purchase_busy:return
		var id=Crypto.new().generate_random_bytes(16).hex_encode()
		if id.length()!=32:return
		message=""
		trial_request={"id":id,"slot":slot,"day":day,"generation":generation,"epoch":epoch,"store":app.store,"owner":user}
		show_ad(slot,id)
		return
	busy=slot
	grant_generation=generation
	if not remote.send("reserve",{"slot":slot,"day":day,"platform":OS.get_name().to_lower()}):busy=""

func cancel_automatic():
	hide_banner()
	app.completion_event.erase("interstitial")
	ad_ready=false
	loading=false
	native_call("cancel_automatic")
	if placement=="interstitial" and request_id!="" and close_by>0:finish()

func automatic_wait(slot):
	return AdPolicy.INTERSTITIAL_GAP if slot=="interstitial" else AdPolicy.GAP

func transition_now():
	return trial_now() if trial_time>0 and trial_channel() else int(Time.get_unix_time_from_system())

func protect_transition(slot):
	var wait=automatic_wait(slot)
	automatic_ms=maxi(automatic_ms,Time.get_ticks_msec()+wait*1000)
	var candidate=app.profile.duplicate(true)
	candidate.ad_progress.until=maxi(int(candidate.ad_progress.get("until",0)),transition_now()+wait)
	app._commit_profile(candidate)

func purchase_cooldown():
	protect_transition("purchase")
	# Never interleave a store sheet and an ad, including cancelled purchases.
	next_ms=maxi(next_ms,Time.get_ticks_msec()+AdPolicy.GAP*1000)
	app.completion_event.erase("interstitial")

func hide_banner():
	banner_px=0
	banner_deadline=0
	if banner_reserved:
		banner_reserved=false
		native_call("hide")
	if banner_height:
		banner_height=0
		app._layout()

func reserve_banner():
	if not service.automatic_allowed() or banner_height or not active or not adult() or withdrawn or app.profile.audience.version!=1 or app.size.y<1180:return
	if app.current_screen not in AdPolicy.BANNER:return
	if started and enable_test and (not policy or ump_state in ["error","off"]):return
	banner_deadline=Time.get_ticks_msec()+12000
	banner_height=178.0
	app._layout()

func page_change(screen):
	generation+=1
	offer_buttons.clear()
	earn_summary=null
	hide_banner()
	if screen!="result":
		pending_level=0
		app.completion_event.erase("interstitial")
	# Reserve before the new screen becomes interactive. A late SDK result may
	# fill the slot but never reflow the buttons under the player's finger.
	if policy or OS.has_feature("internal_ads"):reserve_banner()
	if not enable_test and policy and (screen in AdPolicy.BANNER or screen=="result"):
		refresh_policy()
	elif not enable_test and screen=="home" and started and service.config.get("environment")=="distribution":
		if local_guest():refresh_guest_policy()
		elif user!="":refresh_policy()
	else:call_deferred("place",generation)

func place(ticket,physical=DisplayServer.screen_get_size()):
	if generation!=ticket or not consent or not sdk_ready or not active or not page_ready() or withdrawn:return
	var c=ctx()
	c.safe_slot=app.size.y>=1180 and not app.page.has_node("LockedInfo")
	if service.automatic_allowed() and AdPolicy.banner(c) and not banner_reserved:
		reserve_banner()
		if not banner_height:return
		banner_px=floori((banner_height-24.0)*physical.y/app.size.y)
		banner_reserved=true
		banner_state="loading"
		banner_deadline=Time.get_ticks_msec()+12000
		if banner_px<=0 or not native_call("banner",{"generation":generation,"max_px":banner_px}):
			banner_state="size"
			hide_banner()
	if service.automatic_allowed() and c.screen=="result" and app.completion_event.get("interstitial",false) and AdPolicy.can_request(c) and not ad_ready and not loading:
		loading=native_call("prepare")

func advance(level,owner):
	if not is_instance_valid(owner) or owner!=app.page or app.current_screen!="result" or pending_level:return
	var trigger=app.completion_event.get("interstitial",false)
	app.completion_event.erase("interstitial")
	var c=ctx()
	c.screen="campaign_result"
	c.transition="continue"
	c.result_saved=not app.save_failed
	c.has_next=level<300
	c.tutorial=level<3 or not CityDiscovery.pending(app.levels[level],app.profile.lessons,"campaign",true).is_empty() if level<300 else true
	# A missed opportunity expires with this tap.
	c.now_s=transition_now()
	c.next_fullscreen_s=int(app.profile.ad_progress.get("until",0))
	if service.automatic_allowed() and busy=="" and not service.purchase_busy and automatic_ms<=Time.get_ticks_msec() and page_ready() and AdPolicy.interstitial(c,trigger):
		pending_level=level+1
		pending_page=owner
		ad_ready=false
		show_ad("interstitial",Crypto.new().generate_random_bytes(16).hex_encode())
	else:app.start_level(level+1)

func show_ad(slot,id):
	request_id=id
	placement=slot
	close_by=Time.get_ticks_msec()+12000
	service._set_overlay(true)
	if not native_call("show",{"id":id,"slot":slot,"trial":enable_test}):finish()

func finish():
	if request_id=="":return
	native_call("cancel")
	trial_request={}
	request_id=""
	close_by=0
	service._set_overlay(false)
	var next=pending_level
	pending_level=0
	if next and is_instance_valid(pending_page) and app.page==pending_page:app.start_level(next)
	elif user!="" and not enable_test:remote.send("sync",{})

func background():
	active=false
	app.completion_event.erase("interstitial")
	policy_revision+=1
	checked_page=-1
	service.changed.emit()
	if close_by>0:
		trial_request.clear()
		if pending_level==0:finish()
		else:native_call("cancel")
	if banner_reserved:
		banner_reserved=false
		native_call("hide")
	grant_generation=-1

func foreground():
	active=true
	next_recovery=Time.get_ticks_msec()+1000
	if not adult():return
	if not started and (not service.native or service.native.has_method("start") or OS.get_name()=="Android"):begin()
	service.changed.emit()
	if not request_id.is_empty():close_by=Time.get_ticks_msec()+3000
	elif enable_test:place(generation)
	if (offline_account or user!="") and service.config.get("environment")=="distribution" and not delete_only and busy=="":
		restore_account()
	elif user!="" and not delete_only and busy=="" and app.current_screen not in ["delete","delete_confirm"]:
		refresh_policy()
		remote.send("sync",{})
	elif local_guest():refresh_guest_policy()

func _process(_dt):
	var ticks=Time.get_ticks_msec()
	if active and busy=="restore" and ticks>auth_deadline:offline_retry()
	if active and busy=="" and ((reconnect_at>0 and ticks>=reconnect_at) or (refresh_at>0 and ticks>=refresh_at)):
		restore_account()
	if active and user!="" and not offline_account and ticks>=sync_after:
		sync_after=ticks+12000
		store_snapshot()
	if active and busy in ["login","reauth","link","delete"] and auth_deadline>0 and Time.get_ticks_msec()>auth_deadline:
		handle({"kind":"auth","status":"failed","epoch":epoch,"stage":"auth_config","reason":"timeout"})
	if active and next_recovery>0 and Time.get_ticks_msec()>=next_recovery and busy=="":
		recover_deletions()
	if ads_until>0 and Time.get_ticks_msec()>=ads_until:
		distribution_policy({})
	elif active and ads_until>0 and checked_page!=-1 and Time.get_ticks_msec()+15000>=ads_until:
		refresh_policy()
	if banner_deadline>0 and Time.get_ticks_msec()>=banner_deadline:
		banner_state="timeout"
		hide_banner()
	if not enable_test and active and user!="" and not quota.is_empty() and quota.get("utc_day")!=int(ctx().now_s)/86400:
		quota.clear()
		remote.send("quota",{})
	if active and user!="" and pending_refresh>0 and Time.get_ticks_msec()>=pending_refresh:
		pending_refresh=0
		remote.send("sync",{})
	if active and close_by>0 and Time.get_ticks_msec()>close_by:
		if not trial_request.is_empty():message=tr2("Reklam zamanında yüklenemedi.","Ad request timed out.")
		finish()
	if banner_reserved and (app.page.has_node("LockedInfo") or app.page.has_node("Checkout") or service.overlay):
		native_call("hide")
		banner_reserved=false
	if not offer_buttons.is_empty() and earn_clock!=Time.get_ticks_msec()/1000:
		earn_clock=Time.get_ticks_msec()/1000
		if is_instance_valid(earn_summary):earn_summary.text=summary_caption()
		for key in offer_buttons:
			var item=offer_buttons[key]
			if not is_instance_valid(item):continue
			var entry=offer(key)
			item.caption=caption(key,entry)
			item.caption_label.text=item.caption
			item.disabled=busy!="" or not can_offer() or not entry.show

# A random status-only capability survives a lost HTTP response. It can never
# authorize a delete, sign in, reveal a balance or replace provider credentials.
func deletion_base():
	return guest_store.path if guest_store!=null else app.store.path

func remember_deletion(receipt):
	var path=deletion_base()+".pending-"+user.sha256_text()
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK:return false
	var file=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null:return false
	# Bind the final local instruction to this exact slot and profile. This
	# checksum is never sent and cannot authorize erasure on the server.
	var marker=receipt+"\n"+(path+":"+receipt).sha256_text()
	file.store_string(marker)
	file.close()
	if FileAccess.get_file_as_string(path+".tmp")!=marker:return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

func remove_account_cache(base,key):
	if key.length()!=64 or not key.is_valid_hex_number(false):return false
	var cache=base+"."+key+".account"
	for suffix in ["",".tmp",".bak",".bak.tmp"]:
		if FileAccess.file_exists(cache+suffix) and DirAccess.remove_absolute(cache+suffix)!=OK:return false
	var pending=base+".pending-"+key
	for suffix in [".tmp",""]:
		if FileAccess.file_exists(pending+suffix) and DirAccess.remove_absolute(pending+suffix)!=OK:return false
	return true

func pending_receipt(path:String)->String:
	var saved=FileAccess.get_file_as_string(path)
	var receipt=saved.get_slice("\n",0)
	if receipt.length()!=64 or not receipt.is_valid_hex_number(false):return ""
	if saved==receipt or saved==receipt+"\n"+(path+":"+receipt).sha256_text():return receipt
	return ""

func recover_deletions(now=Time.get_unix_time_from_system()):
	next_recovery=0
	if not active or not adult() or not remote.available or not service.config.accounts or busy!="":return
	var base=deletion_base()
	var dir=DirAccess.open(base.get_base_dir())
	if dir==null:return
	var prefix=base.get_file()+".pending-"
	for name in dir.get_files():
		if not name.begins_with(prefix):continue
		var key=name.trim_prefix(prefix)
		if key.length()!=64 or not key.is_valid_hex_number(false):continue
		var path=base+".pending-"+key
		var receipt=pending_receipt(path)
		if receipt.is_empty():continue
		if now-FileAccess.get_modified_time(path)>=86400:
			# A timed-out receipt is not a server acknowledgement. Expire
			# only the disposable cache covered by the confirmed instruction.
			if sandbox_deletion() and FileAccess.get_file_as_string(path).length()>64:
				if not user.is_empty() and user.sha256_text()==key:
					if service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty():
						next_recovery=Time.get_ticks_msec()+60000
						continue
					clear_session()
					account()
				if not remove_account_cache(base,key):next_recovery=Time.get_ticks_msec()+60000
				if user.is_empty():
					message=tr2("Silme onayı zaman aşımına uğradı. Hesap durumu doğrulanamadı.","Deletion confirmation expired. Account status could not be verified.")
					if app.current_screen in ["account","delete","delete_confirm"]:account()
			else:DirAccess.remove_absolute(path)
			continue
		next_recovery=Time.get_ticks_msec()+60000
		remote.deletion_status(receipt,recovered.bind(base,key,receipt))

func recovered(_path,ok,result,base,key,receipt):
	if not ok or not result is Dictionary or not result.get("deleted") is bool:return
	if result.deleted and not deletion_confirmed(result):return
	if not result.deleted and (sandbox_deletion() or not result.get("cloud_purged") is bool or not result.cloud_purged):return
	var path=base+".pending-"+key
	if not FileAccess.file_exists(path) or pending_receipt(path)!=receipt:return
	if base!=deletion_base() or busy!="":return
	var same=not user.is_empty() and user.sha256_text()==key
	if same and (service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty()):return
	if not result.deleted:
		if same:clear_session()
		if remove_account_cache(base,key) and user.is_empty():
			message=tr2("Bulut kaydı silindi. Hesap silme onayı alınamadı.","Cloud save removed. Account deletion could not be confirmed.")
			if app.current_screen in ["account","delete","delete_confirm"]:account()
		return
	if same:
		busy="deleting"
		finish_deletion(true,result)
	elif remove_account_cache(base,key) and user.is_empty():
		message=deletion_notice()
		if app.current_screen=="account":account()

func confirm_delete(code,owner,stamp,page):
	if stamp!=epoch or owner!=user or owner=="" or app.current_screen!="delete_confirm" or generation!=page or busy!="":return
	if not active or not adult() or not service.config.accounts or remote.token.is_empty():return
	if service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty():
		delete_screen()
		return
	if not code is String or (deletion_provider()=="apple" and code.strip_edges().is_empty()):return
	var receipt=Crypto.new().generate_random_bytes(32).hex_encode()
	if receipt.length()!=64 or not remember_deletion(receipt):
		deletion_retry(tr2("Cihaza kaydedilemedi. Silme isteği gönderilmedi.","Could not save on this device. No deletion request was sent."))
		return
	busy="deleting"
	next_recovery=Time.get_ticks_msec()+5000
	app._new_page("delete")
	text(tr2("Bu sürümdeki hesabın siliniyor…","Deleting your account for this edition…") if sandbox_deletion() else tr2("Hesabın siliniyor…","Deleting your account…"),420,185,32)
	# A request may fail synchronously, including invoking reply before returning.
	var payload={"receipt":receipt} if sandbox_deletion() else {"code":code,"receipt":receipt}
	if not remote.send("delete",payload) and busy=="deleting":finish_deletion(false,{})

func finish_deletion(ok,result):
	if busy!="deleting" or user.is_empty():return
	busy=""
	if not ok or not result is Dictionary or not deletion_confirmed(result):
		deletion_retry(tr2("Sunucudan silme onayı alınamadı. Misafir kaydın korunuyor. Tekrar denemek için yeniden doğrula.","The server did not confirm deletion. Your guest save is safe. Verify again to retry."))
		return
	# The guest save is never a deletion target, even in a delete-only session.
	var removed=remove_account_cache(deletion_base(),user.sha256_text())
	clear_session()
	app._new_page("delete_done")
	text(tr2("Bu sürümdeki hesabın silindi","Account for this edition deleted") if sandbox_deletion() else tr2("Hesabın silindi","Account deleted"),200,140,37)
	text(tr2("Bulut kaydın silindi. Misafir olarak oynamaya devam edebilirsin.","Your cloud save was deleted. You can keep playing as a guest."),404,238)
	if not removed:
		text(tr2("Bu cihazda önbelleğin bir kısmı kaldı.","Some cached account data remains on this device."),675,158,23)
	btn(app.t("home"),937,app.show_home,true)

func handle(e):
	var kind=e.get("kind","")
	var status=e.get("status","")
	if kind=="resume_auth":
		session_event(e)
		return true
	if kind=="auth":
		if e.get("epoch")!=epoch or busy not in ["login","reauth","link","delete"]:return true
		service._set_overlay(false)
		auth_deadline=0
		var op=busy
		busy=""
		var credential=e.get("token")
		if status=="ok" and adult() and service.config.accounts and remote.available and credential is String and not credential.strip_edges().is_empty():
			remote.token=credential
			if op=="reauth" and app.current_screen=="link" and user!="" and provider_to_link!="":
				var target=provider_to_link
				provider_to_link=""
				auth(target,"link")
			elif op=="delete" and app.current_screen=="delete":
				var code=e.get("code","")
				if not code is String or (deletion_provider()=="apple" and code.strip_edges().is_empty()):
					deletion_retry(tr2("Apple doğrulaması tamamlanmadı.","Apple verification did not finish."))
					return true
				app._new_page("delete_confirm")
				text(tr2("Yalnız bu sürümdeki oyun hesabını kalıcı olarak silmek istiyor musun?","Permanently delete just the game account for this edition?") if sandbox_deletion() else tr2("Hesabı kalıcı olarak silmek istiyor musun?","Permanently delete this account?"),324,213)
				btn(tr2("Silinmesini onayla","Confirm deletion"),682,confirm_delete.bind(code,user,epoch,generation))
				btn(app.t("back"),904,account)
			elif op in ["link","login"]:
				busy="session"
				service._set_overlay(true)
				if not remote.send("session",{"mode":"login" if op=="login" else "restore"}) and busy=="session":reply("session",false,{})
		elif op=="delete" and adult() and app.current_screen=="delete":
			deletion_retry(tr2("Doğrulama tamamlanmadı. Silme isteği gönderilmedi.","Verification did not finish. No deletion request was sent.")+diagnostic(e.get("stage"),e.get("reason")))
		else:
			message=tr2("Giriş tamamlanmadı.","Sign-in did not finish.")+diagnostic(e.get("stage"),e.get("reason"))
			account()
		return true
	if kind=="overlay" and status=="closed":call_deferred("place",generation)
	if kind=="consent" and status=="requested":return true
	if kind=="consent":
		sdk_ready=false
		consent=not withdrawn and app.profile.audience.version==1 and status=="ready" and e.get("can_request_ads")==true and policy and adult()
		service.privacy_required=e.get("privacy_required")==true
		ump_state="ready" if consent else "error" if status=="error" else "off"
		if app.current_screen=="choices" and adult() and trial_channel():choices()
		if not consent:
			trial_request.clear()
			service.changed.emit()
			hide_banner()
			ad_ready=false
			loading=false
		else:
			if service.config.live_traffic and not user.is_empty():remote.send("quota",{})
			if not enable_test:refresh_policy()
		return true
	if kind=="ads" and status=="initialized":
		sdk_ready=consent and policy and not withdrawn and adult() and app.profile.audience.version==1
		if sdk_ready:place(generation)
		if app.current_screen=="choices" and adult() and trial_channel():choices()
		service.changed.emit()
		return true
	if kind=="banner":
		if e.get("generation")!=generation or not banner_reserved:return true
		if status=="failed":
			banner_state="failed"
			hide_banner()
		elif status=="ready":
			if enable_test and (trial_channel() or OS.get_name()=="iOS") and (int(e.get("height_px",0))<=0 or int(e.height_px)>banner_px):
				banner_state="size"
				hide_banner()
				return true
			banner_state="ready"
			banner_deadline=0
			reporting="Banner"
		return true
	if kind=="interstitial":
		loading=false
		ad_ready=status=="ready" and service.automatic_allowed() and policy and consent and not withdrawn
		return true
	if kind!="ad":return false
	var id=e.get("id","")
	if enable_test and status=="earned":
		if id!="" and id==request_id and trial_request.get("id")==id:trial_earned(id)
		return true
	if status=="earned" and issued.has(id):
		issued.erase(id)
		message=tr2("Ödül doğrulanıyor","Verifying reward")
		pending_refresh=Time.get_ticks_msec()+6000
		remote.send("sync",{})
	if request_id=="" or request_id!=id:return true
	if status=="open":
		if not active and close_by>0:return true
		if close_by>0 and trial_ready():trial_open()
		close_by=0
		protect_transition(placement)
		next_ms=Time.get_ticks_msec()+AdPolicy.GAP*1000
		reporting=placement
	elif status in ["closed","unavailable"]:
		if status=="closed":
			protect_transition(placement)
			next_ms=maxi(next_ms,Time.get_ticks_msec()+AdPolicy.GAP*1000)
		elif not trial_request.is_empty():message=tr2("Reklam yüklenemedi. Tekrar dene.","Ad unavailable. Try again.")
		elif issued.has(id):
			issued.erase(id)
			remote.send("cancel",{"ticket":id})
		finish()
	return true
