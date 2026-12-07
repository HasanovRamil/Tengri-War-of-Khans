class_name StoreScreen
extends Control

## Screen to return to after opening the store; defaults to the main menu.
static var return_to_scene := "home"
## The khans store (mock-up "Rulers Store"): every state as a card with its banner and three rulers
## (owned / free / price, a lock on the ones not owned); tap a ruler to see it below and buy it,
## or buy the state's pack. Prices are real money (Google Play / itch), see Store.

var sel_civ := ""
var sel_lvl := 1
var note := ""
var _scroll: ScrollContainer
var _scroll_pos := 0
var _strip: AtlasTexture  ## the steppe of the menu picture, behind each card
var _detail_holder: VBoxContainer  ## the bottom panel; choosing a ruler rebuilds only this
var _card_rims := {}  ## civ -> the card's StyleBoxFlat
var _slot_rims := {}  ## "civ:lvl" -> the portrait frame's StyleBoxFlat
var _press_scroll := 0  ## where the list stood when a ruler was pressed: a drag is not a tap
var _touch_scroll_active := false
var _touch_scroll_index := -1
var _touch_scroll_y := 0.0
var _touch_scroll_start := 0
var _built_for := Vector2.ZERO
var _resize_queued := false
var _wide_layout := false
var _filter := "all"
var _search_text := ""
var _search: LineEdit
var _grid_holder: VBoxContainer
var _detail_dock: Control

const REGION_IDS := {
	"asia": ["greatHuns", "ottoman", "safavid", "gokturk", "seljuk", "timurid", "goldenHorde", "massagetae", "persia", "mughal", "china", "mongols", "japan", "akkoyunlu", "karakoyunlu", "afshar", "ghaznavid", "khazar", "uyghur", "karakhanid", "khwarazm", "hephthalite", "eldiguzid", "maratha", "sassanid", "babylon", "assyria", "hittite", "georgia"],
	"europe": ["europeanHuns", "macedon", "rome", "france", "russia", "spain", "prussia", "england", "poland", "hungary", "byzantium", "austria", "sweden", "portugal", "netherlands", "sparta", "vikings"],
	"africa": ["egypt", "ayyubid", "mamluk", "mali", "zulu"]
}


func _back() -> void:
	var destination := return_to_scene
	return_to_scene = "home"
	App.go(destination)


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := UiKit.art("menu_bg")
	if bg != null:
		_strip = AtlasTexture.new()
		_strip.atlas = bg
		_strip.region = Rect2(0, 600, 853, 300)
	Store.changed.connect(_rebuild)
	Store.message.connect(func(t: String):
		note = I18n.t(t)
		_rebuild())
	Store.sync_account()
	for c in Data.civ_ids:
		if not Store.offers_for(c).is_empty():
			sel_civ = c
			break
	if sel_civ == "":
		sel_civ = Data.civ_ids[0]
	sel_lvl = _first_locked(sel_civ)
	_build()
	_built_for = size
	resized.connect(_on_resized)
	# Layout centres desktop menus after the scene enters the tree. Rebuild once that
	# final size has been applied, just as the home screen does.
	_on_resized.call_deferred()


func _on_resized() -> void:
	if not is_inside_tree() or _resize_queued:
		return
	if size.distance_to(_built_for) <= 1.0:
		return
	_resize_queued = true
	call_deferred("_rebuild_for_size")


func _rebuild_for_size() -> void:
	_resize_queued = false
	if not is_inside_tree() or size.distance_to(_built_for) <= 1.0:
		return
	_built_for = size
	_build()


## Capture mobile swipe gestures before child portrait buttons can consume them.
## ScrollContainer's native drag handling is inconsistent when a Button is under the finger.
func _input(event: InputEvent) -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _scroll.get_global_rect().has_point(event.position):
				_touch_scroll_active = true
				_touch_scroll_index = event.index
				_touch_scroll_y = event.position.y
				_touch_scroll_start = _scroll.scroll_vertical
		else:
			if _touch_scroll_active and event.index == _touch_scroll_index:
				_touch_scroll_active = false
	elif event is InputEventScreenDrag:
		if _touch_scroll_active and event.index == _touch_scroll_index:
			var delta_y: float = _touch_scroll_y - float(event.position.y)
			if absf(delta_y) > 6.0:
				_scroll.scroll_vertical = maxi(0, _touch_scroll_start + roundi(delta_y))
				get_viewport().set_input_as_handled()


func _first_locked(civ: String) -> int:
	for l in [1, 2, 3]:
		if not Store.owns(civ, l):
			return l
	return 1


func _rebuild() -> void:
	if is_inside_tree():
		_build()


func _build() -> void:
	if _scroll != null and is_instance_valid(_scroll):
		_scroll_pos = _scroll.scroll_vertical
	if _search != null and is_instance_valid(_search):
		_search_text = _search.text
	_wide_layout = get_viewport_rect().size.x > get_viewport_rect().size.y and get_viewport_rect().size.x >= 1000.0
	UiKit.clear(self)
	_card_rims.clear()
	_slot_rims.clear()
	_search = null
	_grid_holder = null
	_detail_dock = null

	var back := ColorRect.new()
	back.color = Color8(10, 16, 36)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# Header: compact title plate and motto
	var head := MarginContainer.new()
	for k in ["left", "right"]:
		head.add_theme_constant_override("margin_" + k, 16)
	head.add_theme_constant_override("margin_top", 12)
	head.add_theme_constant_override("margin_bottom", 6)
	root.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 3)
	head.add_child(hv)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hv.add_child(hrow)
	hrow.add_child(UiKit.round_icon_button(MapArt.icon("g-back"), func(): _back(), 54.0, UiKit.GOLD))
	var plate := Control.new()
	plate.custom_minimum_size = Vector2(0, 54)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parts := UiKit.plate_parts("plate_navy")
	plate.draw.connect(func(): UiKit.draw_plate(plate, parts, Rect2(Vector2.ZERO, plate.size)))
	var t := UiKit.title(I18n.t("Xaqanlar mağazası").to_upper(), 27)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.add_child(t)
	hrow.add_child(plate)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 54
	hrow.add_child(spacer)
	var motto := UiKit.label(I18n.t("Dövlətini seç. Taleyinə hökm et."), 15, UiKit.TEXT)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(motto)
	var band := TextureRect.new()
	band.texture = UiKit.art("rune_band")
	band.stretch_mode = TextureRect.STRETCH_TILE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.custom_minimum_size.y = 16
	root.add_child(band)

	# Search by civilization name, plus continent / Turkic filters
	var tools := MarginContainer.new()
	for k in ["left", "right"]:
		tools.add_theme_constant_override("margin_" + k, 14)
	tools.add_theme_constant_override("margin_top", 8)
	tools.add_theme_constant_override("margin_bottom", 8)
	root.add_child(tools)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 7)
	tools.add_child(tv)
	_search = UiKit.input(I18n.t("Dövlət axtar…"), _search_text)
	_search.custom_minimum_size.y = 48
	_search.add_theme_font_size_override("font_size", 18)
	_search.text_changed.connect(_on_search_changed)
	tv.add_child(_search)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 7)
	filters.add_theme_constant_override("v_separation", 5)
	tv.add_child(filters)
	for spec in [["all", "Hamısı"], ["asia", "Asiya"], ["europe", "Avropa"], ["africa", "Afrika"], ["turk", "Türk xalqları"]]:
		var key: String = spec[0]
		var fb := UiKit.button(I18n.t(spec[1]), func(): _set_filter(key), "main" if _filter == key else "second")
		fb.custom_minimum_size = Vector2(0, 42)
		fb.add_theme_font_size_override("font_size", 17)
		filters.add_child(fb)

	# Wide screens use a side-by-side catalogue + fixed ruler detail dock.
	var content := HBoxContainer.new() if _wide_layout else VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(content)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_scroll)
	var sm := MarginContainer.new()
	sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sm.mouse_filter = Control.MOUSE_FILTER_PASS
	for k in ["left", "right", "top", "bottom"]:
		sm.add_theme_constant_override("margin_" + k, 10 if not _wide_layout else 8)
	_scroll.add_child(sm)
	_grid_holder = VBoxContainer.new()
	_grid_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_holder.add_theme_constant_override("separation", 8)
	sm.add_child(_grid_holder)
	_refresh_grid()
	_scroll.set_deferred("scroll_vertical", _scroll_pos)

	if _wide_layout:
		_detail_dock = _make_detail_dock()
		_detail_dock.custom_minimum_size.x = clampf(get_viewport_rect().size.x * 0.25, 290.0, 360.0)
		_detail_dock.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(_detail_dock)
	else:
		_detail_holder = VBoxContainer.new()
		_detail_holder.add_theme_constant_override("separation", 0)
		root.add_child(_detail_holder)
		_detail_holder.add_child(_detail())


func _on_search_changed(value: String) -> void:
	_search_text = value
	_scroll_pos = 0
	_refresh_grid()


func _set_filter(value: String) -> void:
	_filter = value
	_scroll_pos = 0
	_build()


func _filtered_civs() -> Array:
	var out: Array = []
	var query := _search_text.strip_edges().to_lower()
	for civ in Data.civ_ids:
		var id := String(civ)
		var name := I18n.civ_name(id).to_lower()
		var short_name := I18n.civ_short(id).to_lower()
		if query != "" and not name.contains(query) and not short_name.contains(query) and not id.to_lower().contains(query):
			continue
		if _filter == "turk" and Data.civs[id].group != "turk":
			continue
		if _filter in ["asia", "europe", "africa"] and not (REGION_IDS[_filter] as Array).has(id):
			continue
		out.append(id)
	return out


func _refresh_grid() -> void:
	if _grid_holder == null or not is_instance_valid(_grid_holder):
		return
	UiKit.clear(_grid_holder)
	var ids := _filtered_civs()
	var grid := GridContainer.new()
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	var available := maxf(_scroll.size.x, size.x - (360.0 if _wide_layout else 0.0)) if _scroll != null else size.x
	grid.columns = 3 if available >= 1080.0 else 2
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_holder.add_child(grid)
	for civ in ids:
		grid.add_child(_card(String(civ)))
	if ids.is_empty():
		var empty := PanelContainer.new()
		empty.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, UiKit.LINE))
		empty.add_child(UiKit.label(I18n.t("Axtarışa uyğun dövlət tapılmadı."), 18, UiKit.DIM))
		_grid_holder.add_child(empty)


func _make_detail_dock() -> Control:
	var panel := PanelContainer.new()
	var ps := UiKit.box(Color("0f1430"), 14, UiKit.GOLD)
	ps.set_border_width_all(2)
	ps.content_margin_left = 12
	ps.content_margin_right = 12
	ps.content_margin_top = 12
	ps.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", ps)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(sc)
	_detail_holder = VBoxContainer.new()
	_detail_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_holder.add_theme_constant_override("separation", 0)
	sc.add_child(_detail_holder)
	_detail_holder.add_child(_detail())
	return panel
	if not pack.is_empty():
		var bar := PanelContainer.new()
		var bs := UiKit.box(Color("2a1f12"), 10, UiKit.GOLD)
		bar.add_theme_stylebox_override("panel", bs)
		wrap.add_child(bar)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 5)
		bar.add_child(pv)
		pv.add_child(UiKit.title(I18n.t("Paket −25%"), 20, UiKit.GOLD))
		var what: String = I18n.t("{civ} – 3 hökmdar (Sv 1, 2, 3)", {"civ": I18n.civ_name(sel_civ)}) if pack.levels.size() == 3 else I18n.t("{civ} – 2 hökmdar (Sv 2, 3)", {"civ": I18n.civ_name(sel_civ)})
		pv.add_child(UiKit.label(what, 14, UiKit.TEXT))
		pv.add_child(UiKit.label(Store.price_text(pack), 20, UiKit.GOLD, true))
		var pack_btn := _plate_btn(I18n.t("Paketi al"), func(): Store.buy(pack), "plate_gold", 220.0 if _wide_layout else 170.0)
		pack_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_child(pack_btn)

	if _wide_layout:
		var wide_panel := PanelContainer.new()
		var wide_style := UiKit.box(Color("0f1430"), 10, UiKit.GOLD)
		wide_style.content_margin_left = 10
		wide_style.content_margin_right = 10
		wide_style.content_margin_top = 10
		wide_style.content_margin_bottom = 10
		wide_panel.add_theme_stylebox_override("panel", wide_style)
		wrap.add_child(wide_panel)
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 7)
		wide_panel.add_child(body)
		var names: Array = Data.rulers[sel_civ].get(I18n.lang, Data.rulers[sel_civ].az)
		var mine: bool = Store.owns(sel_civ, sel_lvl)
		var p := Store.parse(Store.product_id("king", sel_civ, str(sel_lvl)))
		var why: String = "" if mine else Store.buy_blocker(p)
		body.add_child(UiKit.title(I18n.t("Seçilmiş hökmdar"), 20, UiKit.GOLD))
		var portrait_frame := PanelContainer.new()
		var pfs := UiKit.box(Color("0c1230"), 8, UiKit.GOLD)
		pfs.set_border_width_all(2)
		pfs.content_margin_left = 2
		pfs.content_margin_right = 2
		pfs.content_margin_top = 2
		pfs.content_margin_bottom = 2
		portrait_frame.add_theme_stylebox_override("panel", pfs)
		portrait_frame.custom_minimum_size = Vector2(0, 190)
		portrait_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		portrait_frame.clip_contents = true
		body.add_child(portrait_frame)
		var portrait := TextureRect.new()
		portrait.texture = _portrait(sel_civ, sel_lvl)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		portrait_frame.add_child(portrait)
		var ruler_name := UiKit.title(String(names[sel_lvl - 1]), 25, UiKit.TEXT)
		ruler_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(ruler_name)
		var civ_name := UiKit.label(I18n.civ_name(sel_civ), 16, UiKit.TURQ, true)
		civ_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(civ_name)
		var level_text := UiKit.label(I18n.t("Səviyyə {n}", {"n": sel_lvl}), 17, UiKit.TEXT, true)
		level_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(level_text)
		var status := (I18n.t("Pulsuz") if Store.is_free(sel_civ, sel_lvl) else I18n.t("Səndə")) if mine else Store.price_text(p)
		var status_label := UiKit.label(status, 23, UiKit.TURQ if mine else UiKit.GOLD, true)
		status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(status_label)
		if note != "" or why != "":
			var msg := UiKit.label(note if note != "" else I18n.t(why), 13, UiKit.DIM)
			msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(msg)
		var buy := _plate_btn(I18n.t("Al"), func(): Store.buy(p), "plate_gold", 220.0)
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = mine or why != ""
		body.add_child(buy)
		var back_btn := _plate_btn(I18n.t("Geri"), func(): _back(), "plate_navy", 220.0)
		back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(back_btn)
		return wrap
