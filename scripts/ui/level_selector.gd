extends Control
## A fixed pool of 50 controls covers the visible rows of the 300-order list.
var app: Control
var scroll: ScrollContainer
var grid: Control
var tiles: Array=[]
var range_label: Label
var bound_row=-1
const ROW_HEIGHT=124
const POOL_ROWS=10

func _ready() -> void:
	size=Vector2(720,1280)
	FactoryButton.create(self,app.t("back"),Rect2(42,24,154,96),app.show_home)
	FactoryPalette.label(self,app.t("levels"),Rect2(42,124,636,84),44)
	FactoryPalette.label(self,app.t("collection",[app.profile.completed.size(),app.levels.size()]),Rect2(42,210,636,50),28,FactoryPalette.MUTED)
	FactoryPalette.label(self,app.t("diamond_reward_legend"),Rect2(42,268,636,54),20,FactoryPalette.MUTED)
	range_label=FactoryPalette.label(self,"",Rect2(42,330,636,42),24,FactoryPalette.MUTED)
	scroll=ScrollContainer.new()
	scroll.name="CampaignScroll"
	scroll.position=Vector2(42,382)
	scroll.size=Vector2(676,750)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter=Control.MOUSE_FILTER_PASS
	grid=Control.new()
	grid.mouse_filter=Control.MOUSE_FILTER_PASS
	grid.custom_minimum_size=Vector2(632,ceili(app.levels.size()/5.0)*ROW_HEIGHT+8)
	grid.size=grid.custom_minimum_size
	scroll.add_child(grid)
	add_child(scroll)
	for index in range(POOL_ROWS*5):
		var tile=FactoryButton.create(grid,"",Rect2(0,0,116,100),func(): pass)
		tile.activated.connect(func():
			var id=int(tile.get_meta("level_id",0))
			if not is_inside_tree() or app.page.has_node("LockedInfo"):return
			if id<1 or id>app.levels.size():return
			if app.store.city and id>int(app.profile.unlocked):
				if app.store.release_city:app.mobile.privacy.hide_banner()
				var info=preload("res://scripts/ui/city_locked.gd").new()
				info.app=app
				info.item=app.levels[id-1]
				info.name="LockedInfo"
				info.owner_grid=self
				hide()
				app.page.add_child(info)
				app.call_deferred("dump_layout")
			else:app.start_level(id))
		tiles.append(tile)
	var gesture={"index":-1,"origin":Vector2.ZERO,"scroll":0,"dragged":false}
	scroll.gui_input.connect(FactoryLayout._scroll_touch.bind(scroll,gesture))
	scroll.get_v_scroll_bar().value_changed.connect(func(_value): bind_visible())
	FactoryButton.create(self,app.t("levels_first"),Rect2(42,1152,196,100),func(): scroll_to_level(1))
	FactoryButton.create(self,app.t("levels_unlocked"),Rect2(262,1152,196,100),func(): scroll_to_level(int(app.profile.unlocked)),true)
	FactoryButton.create(self,app.t("levels_last"),Rect2(482,1152,196,100),func(): scroll_to_level(app.levels.size()))
	bind_visible()
	call_deferred("scroll_to_level",int(app.level_page)*30+1)

func scroll_to_level(id: int) -> void:
	scroll.scroll_vertical=maxi(0,(clampi(id,1,app.levels.size())-1)/5*ROW_HEIGHT)
	bind_visible()

func bind_visible() -> void:
	var row=clampi(scroll.scroll_vertical/ROW_HEIGHT,0,maxi(0,ceili(app.levels.size()/5.0)-POOL_ROWS))
	if row!=bound_row:
		bound_row=row
		for index in range(tiles.size()):
			var level_index=(row+index/5)*5+index%5
			var tile: FactoryButton=tiles[index]
			tile.visible=level_index<app.levels.size()
			if not tile.visible: continue
			var id=int(app.levels[level_index].id)
			tile.set_meta("level_id",id)
			tile.position=Vector2((index%5)*130,(row+index/5)*ROW_HEIGHT)
			tile.caption="%03d"%id+("✓" if app.profile.completed.has(id) else "")
			if FactoryAssists.REWARD_IDS.has(id) and (not app.store.city or not app.profile.assists.campaign_ids.has(id)): tile.caption+="\n◇ +2"
			tile.caption_label.text=tile.caption
			tile.primary=id==int(app.profile.unlocked)
			var locked=id>int(app.profile.unlocked)
			tile.held=false
			tile.touch_id=-1
			tile.disabled=locked and not app.store.city
			tile.accessibility_name=tile.caption+(" · "+("Locked, view rewards" if app.locale.language=="en" else "Kilitli, ödülü gör") if locked else "")
			tile.set_meta("locked_detail",app.store.city and locked)
			tile.queue_redraw()
	var first=clampi(scroll.scroll_vertical/ROW_HEIGHT*5+1,1,app.levels.size())
	var last=mini(app.levels.size(),first+ceili(scroll.size.y/ROW_HEIGHT)*5-1)
	range_label.text=app.t("level_range",[first,last])
	app.call_deferred("dump_layout")
