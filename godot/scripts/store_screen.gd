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
	UiKit.clear(self)
	_card_rims.clear()
	_slot_rims.clear()
	var back := ColorRect.new()
	back.color = Color8(10, 16, 36)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# --- header: back, the title on a plate, the motto, the runic band ---
	var head := MarginContainer.new()
	for k in ["left", "right"]:
		head.add_theme_constant_override("margin_" + k, 14)
	head.add_theme_constant_override("margin_top", 16)
	head.add_theme_constant_override("margin_bottom", 6)
	root.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	head.add_child(hv)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hv.add_child(hrow)
	hrow.add_child(UiKit.round_icon_button(MapArt.icon("g-back"), func(): _back(), 58.0, UiKit.GOLD))
	var plate := Control.new()
	plate.custom_minimum_size = Vector2(0, 58)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var parts := UiKit.plate_parts("plate_navy")
	plate.draw.connect(func(): UiKit.draw_plate(plate, parts, Rect2(Vector2.ZERO, plate.size)))
	var t := UiKit.title(I18n.t("Xaqanlar mağazası").to_upper(), 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.add_child(t)
	hrow.add_child(plate)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 58
	hrow.add_child(spacer)
	var motto := UiKit.label(I18n.t("Dövlətini seç. Taleyinə hökm et."), 17, UiKit.TEXT)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hv.add_child(motto)
	var band := TextureRect.new()
	band.texture = UiKit.art("rune_band")
	band.stretch_mode = TextureRect.STRETCH_TILE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.custom_minimum_size.y = 20
	root.add_child(band)

	# --- the states, two cards a row ---
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)
	var sm := MarginContainer.new()
	sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sm.mouse_filter = Control.MOUSE_FILTER_PASS
	for k in ["left", "right", "top", "bottom"]:
		sm.add_theme_constant_override("margin_" + k, 10)
	_scroll.add_child(sm)
	var grid := GridContainer.new()
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.columns = 2 if get_viewport_rect().size.x < 1100.0 else 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	sm.add_child(grid)
	for c in Data.civ_ids:
		grid.add_child(_card(c))
	_scroll.set_deferred("scroll_vertical", _scroll_pos)

	# --- the chosen ruler, the pack, buy / back ---
	_detail_holder = VBoxContainer.new()
	_detail_holder.add_theme_constant_override("separation", 0)
	root.add_child(_detail_holder)
	_detail_holder.add_child(_detail())


## Choose a ruler: only the two frames and the bottom panel change, the list is not rebuilt
## (rebuilding 53 cards took long enough on a phone to freeze the scrolling)
func _select(civ: String, lvl: int) -> void:
	var old_civ := sel_civ
	var old_lvl := sel_lvl
	sel_civ = civ
	sel_lvl = lvl
	note = ""
	_paint_slot(old_civ, old_lvl)
	_paint_slot(civ, lvl)
	for c in [old_civ, civ]:
		var cs: StyleBoxFlat = _card_rims.get(c)
		if cs != null:
			cs.border_color = _card_rim(c)
	UiKit.clear(_detail_holder)
	_detail_holder.add_child(_detail())


func _card_rim(civ: String) -> Color:
	return UiKit.GOLD if civ == sel_civ else Color(UiKit.GOLD, 0.55)


func _paint_slot(civ: String, lvl: int) -> void:
	var fs: StyleBoxFlat = _slot_rims.get("%s:%d" % [civ, lvl])
	if fs == null:
		return
	var chosen := civ == sel_civ and lvl == sel_lvl
	fs.border_color = UiKit.GOLD if chosen else (UiKit.TURQ if Store.owns(civ, lvl) else Color(UiKit.GOLD, 0.45))
	fs.set_border_width_all(3 if chosen else 2)


## One state: its banner on the left, the three rulers, the name on a ribbon
func _card(civ: String) -> Control:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.box(Color("16204a"), 8, _card_rim(civ))
	sb.set_border_width_all(2)
	_card_rims[civ] = sb
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	card.add_theme_stylebox_override("panel", sb)
	card.clip_contents = true
	# PASS all the way up, so a finger dragging over a card scrolls the list on a phone
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var layers := Control.new()
	layers.mouse_filter = Control.MOUSE_FILTER_PASS
	layers.custom_minimum_size.y = 206
	card.add_child(layers)
	if _strip != null:
		var land := TextureRect.new()
		land.texture = _strip
		land.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		land.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		land.modulate = Color(0.75, 0.8, 0.95, 0.75)
		land.set_anchors_preset(Control.PRESET_FULL_RECT)
		land.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layers.add_child(land)
	# the state's flag in its own shape, in a small gold frame at the top left
	var flag := _flag(civ)
	if flag != null:
		var fr := PanelContainer.new()
		var fs := UiKit.box(Color("0c1230"), 4, UiKit.GOLD)
		fs.set_border_width_all(2)
		for k in ["left", "right", "top", "bottom"]:
			fs.set("content_margin_" + k, 2)
		fr.add_theme_stylebox_override("panel", fs)
		fr.position = Vector2(6, 5)
		fr.size = Vector2(84, 58)
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := TextureRect.new()
		f.texture = flag
		f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		f.stretch_mode = TextureRect.STRETCH_SCALE
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.add_child(f)
		layers.add_child(fr)
	# the name on a dark ribbon along the top
	var ribbon := PanelContainer.new()
	var rs := UiKit.box(Color(0.06, 0.08, 0.2, 0.88), 0)
	rs.content_margin_left = 8
	rs.content_margin_right = 8
	rs.content_margin_top = 2
	rs.content_margin_bottom = 3
	ribbon.add_theme_stylebox_override("panel", rs)
	ribbon.anchor_left = 0.0
	ribbon.anchor_right = 1.0
	ribbon.offset_left = 96
	ribbon.offset_top = 16
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name := UiKit.title(I18n.civ_name(civ), 19, Color("f3e1b0"))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_OFF
	name.clip_text = true
	ribbon.add_child(name)
	layers.add_child(ribbon)
	# the three rulers
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.anchor_right = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = 6
	row.offset_right = -6
	row.offset_top = 68
	row.offset_bottom = -6
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	layers.add_child(row)
	for l in [1, 2, 3]:
		row.add_child(_slot(civ, l))
	return card


## One ruler: the portrait (locked when not owned), "Sv N", and owned / free / the price
func _slot(civ: String, lvl: int) -> Control:
	var mine: bool = Store.owns(civ, lvl)
	var chosen := civ == sel_civ and lvl == sel_lvl
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS  ## lets a drag that starts on a ruler reach the ScrollContainer
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.button_down.connect(func(): _press_scroll = _scroll.scroll_vertical)
	b.pressed.connect(func():
		# a finger that scrolled the list and lifted on a ruler did not mean to choose it
		if absi(_scroll.scroll_vertical - _press_scroll) > 6:
			return
		UiKit._click()
		_select(civ, lvl))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var frame := PanelContainer.new()
	var rim: Color = UiKit.GOLD if chosen else (UiKit.TURQ if mine else Color(UiKit.GOLD, 0.45))
	var fs := UiKit.box(Color("0c1230"), 6, rim)
	fs.set_border_width_all(3 if chosen else 2)
	_slot_rims["%s:%d" % [civ, lvl]] = fs
	fs.content_margin_left = 2
	fs.content_margin_right = 2
	fs.content_margin_top = 2
	fs.content_margin_bottom = 2
	frame.add_theme_stylebox_override("panel", fs)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_contents = true
	v.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = _portrait(civ, lvl)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not mine:
		pic.modulate = Color(0.62, 0.62, 0.7)
	frame.add_child(pic)
	if not mine:
		var lock := TextureRect.new()
		lock.texture = MapArt.icon("lock")
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.custom_minimum_size = Vector2(26, 26)
		lock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		lock.size_flags_vertical = Control.SIZE_SHRINK_END
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(lock)
	var lv := UiKit.label(I18n.t("Sv {n}", {"n": lvl}), 12, UiKit.TEXT, true)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_color_override("font_outline_color", Color("0b1222"))
	lv.add_theme_constant_override("outline_size", 4)
	v.add_child(lv)
	var chip_text: String
	var chip_col: Color
	if Store.is_free(civ, lvl) and not Store.premium:
		chip_text = I18n.t("Pulsuz")
		chip_col = UiKit.TURQ
	elif mine:
		chip_text = I18n.t("Səndə")
		chip_col = UiKit.TURQ
	else:
		chip_text = Store.price_text(Store.parse(Store.product_id("king", civ, str(lvl))))
		chip_col = UiKit.GOLD
	v.add_child(_chip(chip_text, chip_col))
	return b


static func _chip(text: String, c: Color) -> Control:
	var p := PanelContainer.new()
	var s := UiKit.box(Color(0.03, 0.05, 0.14, 0.9), 9, c)
	s.set_border_width_all(1)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 0
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiKit.label(text, 12, c, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	p.add_child(l)
	return p


## The bottom panel: the chosen ruler big, its level and price, buy and back; the state's pack above it
func _detail() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var pack := {}
	for p in Store.offers_for(sel_civ):
		if p.levels.size() > 1 and Store.buy_blocker(p) == "":
			pack = p
	if not pack.is_empty():
		var bar := PanelContainer.new()
		var bs := UiKit.box(Color("2a1f12"), 0, UiKit.GOLD)
		bs.border_width_top = 2
		bs.content_margin_left = 14
		bs.content_margin_right = 14
		bs.content_margin_top = 8
		bs.content_margin_bottom = 8
		bar.add_theme_stylebox_override("panel", bs)
		wrap.add_child(bar)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		bar.add_child(h)
		var tag := UiKit.title(I18n.t("Paket −25%"), 22, UiKit.GOLD)
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tag)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", -2)
		pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(pv)
		var what: String = I18n.t("{civ} – 3 hökmdar (Sv 1, 2, 3)", {"civ": I18n.civ_name(sel_civ)}) if pack.levels.size() == 3 else I18n.t("{civ} – 2 hökmdar (Sv 2, 3)", {"civ": I18n.civ_name(sel_civ)})
		pv.add_child(UiKit.label(what, 15, UiKit.TEXT))
		var price := UiKit.label(Store.price_text(pack), 22, UiKit.GOLD, true)
		pv.add_child(price)
		h.add_child(_plate_btn(I18n.t("Paketi al"), func(): Store.buy(pack), "plate_gold", 170.0))

	var panel := PanelContainer.new()
	var ps := UiKit.box(Color("0f1430"), 0, UiKit.GOLD)
	ps.border_width_top = 2
	ps.content_margin_left = 14
	ps.content_margin_right = 14
	ps.content_margin_top = 12
	ps.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", ps)
	wrap.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var frame := PanelContainer.new()
	var fs := UiKit.box(Color("0c1230"), 8, UiKit.GOLD)
	fs.set_border_width_all(2)
	for k in ["left", "right", "top", "bottom"]:
		fs.set("content_margin_" + k, 2)
	frame.add_theme_stylebox_override("panel", fs)
	frame.custom_minimum_size = Vector2(112, 124)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true
	row.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = _portrait(sel_civ, sel_lvl)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	var names: Array = Data.rulers[sel_civ].get(I18n.lang, Data.rulers[sel_civ].az)
	info.add_child(UiKit.title(String(names[sel_lvl - 1]), 26, UiKit.TEXT))
	info.add_child(UiKit.label(I18n.civ_name(sel_civ), 17, UiKit.TURQ))
	var mine: bool = Store.owns(sel_civ, sel_lvl)
	var p := Store.parse(Store.product_id("king", sel_civ, str(sel_lvl)))
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	info.add_child(lv)
	if not mine:
		var lk := TextureRect.new()
		lk.texture = MapArt.icon("lock")
		lk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lk.custom_minimum_size = Vector2(22, 22)
		lk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lv.add_child(lk)
	var lvl_l := UiKit.label(I18n.t("Sv {n}", {"n": sel_lvl}), 20, UiKit.TEXT, true)
	lvl_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	lv.add_child(lvl_l)
	var status := (I18n.t("Pulsuz") if Store.is_free(sel_civ, sel_lvl) else I18n.t("Səndə")) if mine else Store.price_text(p)
	info.add_child(UiKit.label(status, 24, UiKit.TURQ if mine else UiKit.GOLD, true))
	var why: String = "" if mine else Store.buy_blocker(p)
	if note != "" or why != "":
		var nl := UiKit.label(note if note != "" else I18n.t(why), 13, UiKit.DIM)
		info.add_child(nl)
	var btns := VBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	btns.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(btns)
	var buy := _plate_btn(I18n.t("Al"), func(): Store.buy(p), "plate_gold", 150.0)
	buy.disabled = mine or why != ""
	btns.add_child(buy)
	btns.add_child(_plate_btn(I18n.t("Geri"), func(): _back(), "plate_navy", 150.0))
	return wrap


## A button drawn on a mock-up plate with its label in the title font
static func _plate_btn(text: String, cb: Callable, kind: String, width: float) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(width, 54)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var parts := UiKit.plate_parts(kind)
	b.draw.connect(func():
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var tint := Color(0.5, 0.5, 0.55) if b.disabled else (Color(1.08, 1.08, 1.08) if mode == BaseButton.DRAW_HOVER else Color.WHITE)
		UiKit.draw_plate(b, parts, Rect2(Vector2(0, 2.0 if down else 0.0), b.size), tint))
	var l := UiKit.label(text.to_upper(), 22, UiKit.ON_GOLD if kind == "plate_gold" else UiKit.TEXT)
	l.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	return b


static func _portrait(civ: String, lvl: int) -> Texture2D:
	var path := "res://art/portraits/%s_%d.webp" % [civ, lvl - 1]
	if ResourceLoader.exists(path):
		return load(path)
	return MapArt.portrait(civ)


static func _flag(civ: String) -> Texture2D:
	for ext in ["webp", "png"]:
		var p := "res://art/flags/%s.%s" % [civ, ext]
		if ResourceLoader.exists(p):
			return load(p)
	return null
