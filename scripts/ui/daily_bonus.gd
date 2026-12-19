extends Control
var app
var day=""

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_PASS
	app.mobile.changed.connect(refresh)
	refresh()

func refresh() -> void:
	app.call_deferred("dump_layout")
	for child in get_children(): remove_child(child);child.queue_free()
	if app.mobile.privacy:
		app.mobile.privacy.daily(self,day)
		return
	var rewarded=app.profile.commerce.ad_rewards.has("rewarded_daily_bonus:"+day)
	FactoryPalette.label(self,app.t("ad_reward_saved" if rewarded else "ad_offer"),Rect2(0,0,632,82),26,FactoryPalette.INK,true)
	FactoryPalette.label(self,app.t("ad_note"),Rect2(0,88,632,90),24,FactoryPalette.MUTED,true)
	if rewarded: return
	var mobile=app.mobile
	if not mobile.earned_retry.is_empty():
		FactoryButton.create(self,app.t("retry_save"),Rect2(0,190,632,110),mobile.retry_save,true)
		FactoryPalette.label(self,app.t("shop_save_failed"),Rect2(0,315,632,90),24,FactoryPalette.MUTED,true)
		return
	var ready=mobile.ad_status=="ready"
	var key="ad_watch" if ready else ("ad_loading" if mobile.ad_status=="loading" else "ad_load")
	var b=FactoryButton.create(self,app.t(key),Rect2(0,190,632,110),func(): mobile.watch(day) if ready else mobile.load_ad())
	b.disabled=mobile.ad_busy or mobile.ad_status=="loading" or mobile.native==null
	if mobile.ad_status=="unavailable": FactoryPalette.label(self,app.t("ad_unavailable"),Rect2(0,315,632,90),24,FactoryPalette.MUTED,true)
