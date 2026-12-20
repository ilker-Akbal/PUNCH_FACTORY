extends Node
## A single scene generation owns requests. Only server-confirmed awards can change a balance.
const Routes=preload("res://scripts/services/support_urls.gd")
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
	var platform=OS.get_name().to_lower()
	var c=service.config
	if c.environment=="distribution":
		refresh_guest_policy()
		return
	var env=c.ad_slots
	enable_test=OS.has_feature("internal_ads") and c.environment=="official_test_ads" and not c.live_traffic
	if not env.has(platform) or env.environment!=c.environment or c.tracking:return
	var slot=env[platform]
	if enable_test:
		for unit in slot.values():
			if not str(unit).begins_with("ca-app-pub-3940256099942544"):return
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
	if service.config.get("environment")!="distribution" or not active or not started or not adult() or withdrawn or delete_only or app.profile.audience.version!=1:return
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
	if c.get("environment")!="distribution":return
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

func allow_purchase() -> bool:
	if delete_only or not adult() or not active or not confirming.is_empty() or busy!="" or not request_id.is_empty():
		return false
	if service.store_channel=="sandbox":
		return sandbox_owner(user)
	return service.store_channel in ["standard","production"] and (local_guest() or remote.available and not user.is_empty())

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
			btn(tr2("Hesabı sil","Delete account"),442,delete_screen)
		btn(tr2("Reklam tercihleri","Ad choices"),565,choices)
		btn(tr2("Reklam bildir","Report an ad"),688,report)
		if user!="":
			btn(tr2("Cüzdan ve kayıt","Wallet & saves"),811,sync_screen)
		else:btn(tr2("Misafir devam et","Continue as guest"),811,app.show_home,true)
		btn(tr2("Hesabımı sil · Bilgi","Account deletion · Help"),934,support.bind("delete_account"))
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
	var dest=route(key)
	if dest.is_empty():return
	app._new_page("support")
	var index=["support","privacy","marketing","report_ad","delete_account"].find(key)
	text(tr2(["Destek","Gizlilik Politikası","Oyun sayfası","Reklam bildir","Hesabımı sil"][index],["Support","Privacy Policy","Game page","Report an ad","Delete account"][index]),58,102,34)
	var status=text(tr2("Sayfa tarayıcıda açılır. Bağlantı yoksa adresi kopyalayabilirsin. Oyun kaydın burada kalır.","Opens in your browser. If offline, copy the email address. Your game stays here."),180,188,23)
	var mail=service.config.support_email
	text(mail,376,82,24)
	btn(tr2("Sayfayı aç","Open page"),500,open_link.bind(key,status),true)
	btn(tr2("E-postayı kopyala","Copy email address"),640,copy_email.bind(status))
	if key=="support":btn(tr2("Oyun sayfası","Game page"),780,support.bind("marketing"))
	btn(app.t("back"),1000,account if key=="delete_account" else app.show_settings.bind(app.settings_source))

func open_link(key,status):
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
	if app.profile.audience.version==1:btn(tr2("Reklam isteğini durdur","Stop ad requests"),820,withdraw)
	elif adult():btn(tr2("Tercihleri yeniden kontrol et","Check choices again"),820,recheck_ads)
	btn(app.t("back"),1000,account)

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
		if service.config.ad_slots.has(platform):native_call("consent",service.config.ad_slots[platform])
	elif local_guest():refresh_guest_policy()
	elif not delete_only:refresh_policy()
	choices()

func suspend_ads():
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
	busy=""
	request_id=""
	available.clear()
	remote.cancel()
	native_call("logout")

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

func delete_screen():
	app._new_page("delete")
	text(tr2("Hesabı sil","Delete account"),82,105,39)
	text(tr2("Bağlı hesap, oturumlar ve kalan çevrimiçi haklar silinir. Cihazdaki misafir kaydın ayrı kalır. İade ve çifte teslimi önlemek için işlem özetleri 180 gün saklanır. Onaydan önce yeniden giriş gerekir.","Your account, sessions and online balance will be removed. The local guest save stays separate. Transaction digests are retained for refunds and duplicates for 180 days. Sign in again before confirming."),245,395)
	if not delete_only:text(str(wallet.get("coins",0))+" "+app.t("coins_tab")+" · "+str(wallet.get("diamonds",0))+" "+app.t("diamonds_tab"),670)
	btn(tr2("Yeniden doğrula","Verify again"),817,auth.bind("apple" if available.get("apple_linked",false) else available.get("provider","google"),"delete"))
	btn(app.t("back"),980,account)

func connected_cache()->bool:
	return not delete_only and adult() and active and not user.is_empty() and remote.available and service.config.accounts and account_store!=null and account_store==app.store and app.store.account_owner==user.sha256_text() and guest_store!=null

func online_city(offer:Dictionary)->bool:
	return connected_cache() and busy=="" and not offer.is_empty() and offer.credit==0 and offer.step==available.get("built",-1) and offer==CircuitBook.quote(app.profile.economy) and app.profile.economy.collection.has("car") and (int(wallet.get("coins",0))>=offer.cost or retryable("city:"+str(offer.step)))

func retryable(key:String)->bool:
	return app.profile.commerce.get("outbox",{}).get("id")==FactoryPacks.Costs.command(app.store.account_owner,key)

func helper_source(kind:String,key:String)->String:
	if not connected_cache() or busy!="" or app.session.mode!="campaign" or TrackPilot.remaining(app.profile,kind)>0:return ""
	if retryable(key):return app.profile.commerce.outbox.fund
	if int(wallet.get(kind,0))>0:return kind
	var cost=2 if kind=="hint" else 1
	if int(app.profile.assists.wallet)<cost and int(wallet.get("diamonds",0))>=cost:return "diamonds"
	return ""

func confirm_online(key:String,action:Dictionary,title:String,price:String,apply:Callable):
	if not connected_cache() or busy!="" or not apply.is_valid():return
	var ticket=generation
	var owner=user
	var id=FactoryPacks.Costs.command(app.store.account_owner,key)
	var go=func():
		if not connected_cache() or busy!="" or ticket!=generation or owner!=user or not apply.is_valid():return
		var snapshot=app.profile.duplicate(true)
		# Persist the stable operation key before network I/O. On timeout,
		# repeating the same action obtains the original debit and no new charge.
		snapshot.commerce.outbox={"id":id,"fund":action.get("fund","coins")}
		if not app._commit_profile(snapshot):return
		pending_cost={"id":id,"owner":owner,"ticket":ticket,"apply":apply}
		busy="spend"
		service._set_overlay(true)
		if not remote.send("spend",{"command":id,"action":action}) and busy=="spend":complete_cost(false,{})
	app.confirm_cost(title,tr2("Çevrimiçi cüzdandan kullan. Cihazdaki bakiyen değişmez.","Use your online wallet. Your device balance stays the same."),price,0,go)

func complete_cost(ok:bool,result:Dictionary):
	if busy!="spend" or pending_cost.is_empty():return
	var pending=pending_cost
	pending_cost={}
	busy=""
	service._set_overlay(false)
	if not ok or pending.owner!=user or not connected_cache() or not pending.apply.is_valid() or generation!=pending.ticket or result.get("command")!=pending.id or not result.get("wallet") is Dictionary:
		message=tr2("İşlem doğrulanamadı. Aynı işlemi yeniden dene.","Could not confirm. Retry the same action.")
		return
	wallet=result.wallet
	available.built=result.built
	pending.apply.call(pending.id)

func auth(provider,op):
	if app.store.sandbox_source!=null and not service.sandbox_cloud():return
	if not active or not adult() or not remote.available or not service.config.accounts or busy!="" or service.purchase_busy or not service.pending.is_empty() or not confirming.is_empty():return
	if delete_only and op!="delete":return
	if provider not in ["google","apple"] or (provider=="apple" and not service.config.apple_oauth):return
	if op not in ["login","reauth","link","delete"] or (op=="login")!=(user==""):return
	epoch+=1
	busy=op
	service._set_overlay(true)
	if not native_call("auth",{"provider":provider,"operation":op,"audience":app.profile.audience.group}):
		busy=""
		service._set_overlay(false)

func reply(path,ok,result):
	if path=="spend":
		complete_cost(ok,result)
		return
	if not ok:
		if path in ["session","sync","quota","daily","reserve"]:distribution_policy({})
		if path=="daily":
			queued.clear()
			return
		if path in ["quota","sync"]:quota.clear()
		if path=="delete":
			busy=""
			message=tr2("Silme doğrulanamadı. Yeniden giriş yap veya desteğe başvur.","Deletion could not be verified. Sign in again or contact support.")
			account()
			return
		if path=="purchase":
			confirming.clear()
			service.note="unverified"
			service.changed.emit()
		if path=="session":clear_session()
		if path in ["merge","sync"] and user!="" and app.current_screen=="merge":
			busy=""
			message=tr2("Kayıt eşitlenemedi. Cüzdan ve kayıt bölümünden tekrar dene.","Save not synced. Retry from Wallet & saves.")
			account()
			return
		message=tr2("Bağlantı kurulamadı. Yerel kaydın korunuyor.","Connection failed. Your local save is safe.")
		busy=""
		if app.current_screen=="account":account()
		return
	if path=="session":
		busy=""
		if result.get("delete_only")==true:
			distribution_policy({})
			if not result.get("account") is String or result.account.length()!=36 or (user!="" and user!=result.account):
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
			sign_out()
			return
		user=result.account
		native_call("owner",{"id":user})
		wallet=result.wallet
		available=result
		policy_revision+=1
		distribution_policy(result)
		service.resume()
		message=""
		account()
		if service.config.live_traffic and consent:remote.send("quota",{})
	elif path=="purchase":
		var tx=result.get("transaction","")
		var receipt=confirming.get(tx,{})
		confirming.erase(tx)
		if user!="" and receipt.get("account")==user and result.get("verified")==true and result.get("product")==receipt.product and result.get("wallet") is Dictionary:
			wallet=result.wallet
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
			message=tr2("Kayıt uyuşmuyor. Yerel kopyan korundu.","Save conflict. Local copy retained.")
			account()
			return
		available.progress=result
		sync_screen()
	elif path=="delete" and result.get("deleted")==true and busy=="deleting" and user!="":
		# Only the separate account cache can be cleared. Never remove guest saves.
		var base=guest_store if guest_store!=null else app.store
		var cache=base.path+"."+user.sha256_text()+".account"
		var removed=true
		for suffix in ["",".tmp",".bak",".bak.tmp"]:
			if FileAccess.file_exists(cache+suffix):
				if DirAccess.remove_absolute(ProjectSettings.globalize_path(cache+suffix))!=OK:removed=false
		clear_session()
		if removed:app.show_home()
		else:
			message=tr2("Hesap silindi. Yerel kopya kaldı. Desteğe başvur.","Account deleted. A cached copy remains. Contact support.")
			account()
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
		if result.get("advertising",{}).get("enabled")!=true:distribution_policy({})
		elif not policy:refresh_policy()
		if service.config.live_traffic and consent:remote.send("quota",{})

func deliver_owned(receipt):
	if delete_only or not FactoryPacks.valid(receipt) or user=="" or receipt.get("account")!=user or not remote.available:return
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
	if delete_only or user=="" or busy!="" or app.current_screen!="merge":return
	merge_gen=generation
	if not app.store.save_profile(app.profile):return
	local_backup=app.profile.duplicate(true)
	var snapshot={"board":app.profile.active,"settings":app.profile.settings,"completed":app.profile.completed}
	busy="merge"
	if not remote.send("merge",{"snapshot":snapshot,"choice":choice,"rev":available.progress.rev}):busy=""

func apply_state(result):
	if app.store.sandbox_source!=null and not service.sandbox_cloud():return false
	# The guest file and account data have separate stores. Do not copy receipts,
	# paid funds, local purchases, ad tickets or audience data from a peer.
	if delete_only or user.is_empty() or not result.get("state") is Dictionary or not result.get("rev") is int:return false
	var state=result.state
	if not state.get("completed") is Array or not state.get("board") is Dictionary or not state.get("settings") is Dictionary:return false
	if result.rev!=available.progress.rev+1 or state.completed!=app.store._valid_completed(state.completed):return false
	var filename=app.store.path if guest_store!=null else app.store.path+"."+user.sha256_text()+".account"
	var storage=SaveStore.new(filename,false,false,false,true)
	storage.account_owner=user.sha256_text()
	var profile=storage.load_profile(app.levels)
	for n in state.completed:
		if n in profile.completed:continue
		var r=FactoryEconomy.completion(profile,n,app.levels)
		if not r.ok:return false
		profile=r.profile
	profile.audience=app.profile.audience.duplicate()
	profile.ad_progress.seen=AdPolicy.initial(profile.completed).seen
	var steps=available.get("built",0)
	if not steps is int or steps<0 or steps>CircuitBook.LIMIT:return false
	while CircuitBook.count(profile.economy)<steps and profile.economy.collection.has("car"):
		var restored=FactoryPacks.Costs.build(profile,storage.account_owner,CircuitBook.quote(profile.economy))
		if restored.is_empty():return false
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

func ctx():
	var now=server_time+int((Time.get_ticks_msec()-measured)/1000) if server_time else 0
	return {"age_checked":adult(),"audience":app.profile.audience.group,"territory_ok":policy,"consent_checked":consent,"can_request":consent,
	"policy_enabled":policy,"online":active,"foreground":active,"config_ok":started,"platform":OS.get_name().to_lower(),"clear_screen":not service.overlay and not app.page.has_node("Checkout"),
	"no_fullscreen":request_id=="","loaded":ad_ready,"screen":app.current_screen,"identity_ok":user!="","now_s":now,
	"next_fullscreen_s":maxi(int(quota.get("next_fullscreen_s",0)),now+ceili(maxi(0,next_ms-Time.get_ticks_msec())/1000.0))}

func offers_visible():
	return adult() and app.profile.audience.version==1 and not enable_test and policy and service.config.live_traffic and connected_cache() and can_offer()

func can_offer():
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
	busy=slot
	grant_generation=generation
	if not remote.send("reserve",{"slot":slot,"day":day,"platform":OS.get_name().to_lower()}):busy=""

func purchase_cooldown():
	# Never interleave a store sheet and an ad, including cancelled purchases.
	next_ms=maxi(next_ms,Time.get_ticks_msec()+AdPolicy.GAP*1000)
	app.completion_event.erase("interstitial")

func hide_banner():
	banner_deadline=0
	if banner_reserved:
		banner_reserved=false
		native_call("hide")
	if banner_height:
		banner_height=0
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
	if screen in AdPolicy.BANNER and adult() and app.profile.audience.version==1 and app.size.y>=1180 and (policy or OS.has_feature("internal_ads")):
		banner_deadline=Time.get_ticks_msec()+12000
		banner_height=178.0
		app._layout()
	if not enable_test and policy and (screen in AdPolicy.BANNER or screen=="result"):
		refresh_policy()
	elif not enable_test and screen=="home" and started and service.config.get("environment")=="distribution":
		if local_guest():refresh_guest_policy()
		elif user!="":refresh_policy()
	else:call_deferred("place",generation)

func place(ticket):
	if generation!=ticket or not consent or not active or not page_ready():return
	var c=ctx()
	c.safe_slot=app.size.y>=1180 and not app.page.has_node("LockedInfo")
	if AdPolicy.banner(c) and banner_height and not banner_reserved:
		banner_reserved=true
		banner_deadline=Time.get_ticks_msec()+12000
		if not native_call("banner",{"generation":generation,"max_px":int(app.get_viewport().get_screen_transform().get_scale().y*154)}):
			hide_banner()
	if c.screen=="result" and AdPolicy.can_request(c) and not ad_ready and not loading:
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
	if c.now_s==0 and user.is_empty():
		c.now_s=1+Time.get_ticks_msec()/1000
		c.next_fullscreen_s=1+next_ms/1000
	if page_ready() and AdPolicy.interstitial(c,trigger):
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
	if not native_call("show",{"id":id,"slot":slot}):finish()

func finish():
	if request_id=="":return
	native_call("cancel")
	request_id=""
	close_by=0
	service._set_overlay(false)
	var next=pending_level
	pending_level=0
	if next and is_instance_valid(pending_page) and app.page==pending_page:app.start_level(next)
	elif user!="":remote.send("sync",{})

func background():
	active=false
	policy_revision+=1
	checked_page=-1
	service.changed.emit()
	if close_by>0:native_call("cancel")
	if banner_reserved:
		banner_reserved=false
		native_call("hide")
	grant_generation=-1

func foreground():
	active=true
	if not adult():return
	if not started and (not service.native or service.native.has_method("start") or OS.get_name()=="Android"):begin()
	service.changed.emit()
	if not request_id.is_empty():close_by=Time.get_ticks_msec()+3000
	elif enable_test:place(generation)
	if user!="" and not delete_only:
		refresh_policy()
		remote.send("sync",{})
	elif local_guest():refresh_guest_policy()

func _process(_dt):
	if ads_until>0 and Time.get_ticks_msec()>=ads_until:
		distribution_policy({})
	elif active and ads_until>0 and checked_page!=-1 and Time.get_ticks_msec()+15000>=ads_until:
		refresh_policy()
	if banner_deadline>0 and Time.get_ticks_msec()>=banner_deadline:
		hide_banner()
	if active and user!="" and not quota.is_empty() and quota.get("utc_day")!=int(ctx().now_s)/86400:
		quota.clear()
		remote.send("quota",{})
	if active and user!="" and pending_refresh>0 and Time.get_ticks_msec()>=pending_refresh:
		pending_refresh=0
		remote.send("sync",{})
	if active and close_by>0 and Time.get_ticks_msec()>close_by:finish()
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

func confirm_delete(code,owner,stamp):
	if stamp!=epoch or owner!=user or owner=="" or app.current_screen!="delete" or busy!="":return
	busy="deleting"
	if not remote.send("delete",{"code":code}):busy=""

func handle(e):
	var kind=e.get("kind","")
	var status=e.get("status","")
	if kind=="auth":
		if e.get("epoch")!=epoch or busy not in ["login","reauth","link","delete"]:return true
		service._set_overlay(false)
		var op=busy
		busy=""
		if status=="ok" and adult() and service.config.accounts and remote.available:
			remote.token=e.get("token","")
			if op=="reauth" and app.current_screen=="link" and user!="" and provider_to_link!="":
				var target=provider_to_link
				provider_to_link=""
				auth(target,"link")
			elif op=="delete" and app.current_screen=="delete":
				app._new_page("delete")
				text(tr2("Hesabı kalıcı olarak silmek istiyor musun?","Permanently delete this account?"),324,213)
				btn(tr2("Silinmesini onayla","Confirm deletion"),682,confirm_delete.bind(e.get("code",""),user,epoch))
				btn(app.t("back"),904,account)
			elif op in ["link","login"]:
				busy="session"
				remote.send("session",{})
		else:
			message=tr2("Giriş tamamlanmadı.","Sign-in did not finish.")
			account()
		return true
	if kind=="consent" and status=="requested":return true
	if kind=="consent":
		consent=not withdrawn and app.profile.audience.version==1 and status=="ready" and e.get("can_request_ads")==true and policy and adult()
		service.privacy_required=e.get("privacy_required")==true
		if not consent:
			hide_banner()
			ad_ready=false
			loading=false
		else:
			if service.config.live_traffic and not user.is_empty():remote.send("quota",{})
			if not enable_test:refresh_policy()
		return true
	if kind=="ads" and status=="initialized":
		place(generation)
		return true
	if kind=="banner":
		if e.get("generation")!=generation or not banner_reserved:return true
		if status=="failed":hide_banner()
		elif status=="ready":
			banner_deadline=0
			reporting="Banner"
		return true
	if kind=="interstitial":
		loading=false
		ad_ready=status=="ready" and policy and consent and not withdrawn
		return true
	if kind!="ad":return false
	var id=e.get("id","")
	if status=="earned" and issued.has(id):
		issued.erase(id)
		message=tr2("Ödül doğrulanıyor","Verifying reward")
		pending_refresh=Time.get_ticks_msec()+6000
		remote.send("sync",{})
	if request_id=="" or request_id!=id:return true
	if status=="open":
		close_by=0
		next_ms=Time.get_ticks_msec()+120000
		reporting=placement
	elif status in ["closed","unavailable"]:
		if status=="closed":
			next_ms=maxi(next_ms,Time.get_ticks_msec()+AdPolicy.GAP*1000)
		elif issued.has(id):
			issued.erase(id)
			remote.send("cancel",{"ticket":id})
		finish()
	return true
