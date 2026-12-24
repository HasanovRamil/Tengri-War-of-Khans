class_name RulerStore
extends Control

## Screen to return to: the store (its Krallar tab opens this list)
static var return_to_scene := "store"
## Every ruler for real money (opened from the store's Krallar tab): every state as a card with its banner and three rulers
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
var _built_for := Vector2.ZERO
var _resize_queued := false
var _wide_layout := false
var _filter := "all"
var _search_text := ""
var _search: LineEdit
var _grid_holder: VBoxContainer
var _detail_dock: Control

const REGION_IDS := {
	"asia": ["greatHuns", "ottoman", "safavid", "gokturk", "seljuk", "timurid", "goldenHorde", "saka", "persia", "mughal", "china", "mongols", "japan", "akkoyunlu", "karakoyunlu", "afshar", "ghaznavid", "khazar", "uyghur", "karakhanid", "khwarazm", "hephthalite", "eldiguzid", "maratha", "sassanid", "babylon", "assyria", "hittite", "georgia"],
	"europe": ["europeanHuns", "bulgar", "avar", "macedon", "rome", "france", "russia", "spain", "prussia", "england", "poland", "lithuania", "hungary", "byzantium", "austria", "sweden", "portugal", "netherlands", "sparta", "vikings"],
	"africa": ["egypt", "ayyubid", "mamluk", "mali", "zulu"],
	"america": ["inca", "aztec"]
}


func _back() -> void:
	var destination := return_to_scene
	return_to_scene = "store"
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
	Store.login_required.connect(_on_login_required)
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


func _on_login_required() -> void:
	AccountScreen.open_for_store()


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
	_card_rims.clear()
	_slot_rims.clear()
	_search = null
	_grid_holder = null
	_detail_dock = null

	# the menu frame: side menu (wide) or bottom tabs (phone); the store fills the rest
	var holder := UiKit.nav_frame(self, "store")
	var root := VBoxContainer.new()
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 0)
	holder.add_child(root)

	# Header: compact title plate and motto
	var head := MarginContainer.new()
	for k in ["left", "right"]:
		head.add_theme_constant_override("margin_" + k, 16)
	head.add_theme_constant_override("margin_top", 18)
	head.add_theme_constant_override("margin_bottom", 12)
	root.add_child(head)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 3)
	head.add_child(hv)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hv.add_child(hrow)
	# the same header as every other screen: round "←", the title, and how much of the collection is yours
	hrow.add_child(UiKit.back_button(func(): _back(), 56.0))
	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.alignment = BoxContainer.ALIGNMENT_CENTER
	tcol.add_theme_constant_override("separation", 0)
	hrow.add_child(tcol)
	tcol.add_child(UiKit.title(I18n.t("Mağaza"), 38))
	var motto := UiKit.label(I18n.t("Dövlətini seç. Taleyinə hökm et."), 15, UiKit.DIM)
	tcol.add_child(motto)
	var owned := 0
	var total := 0
	for civ in Data.civ_ids:
		for lvl in 3:
			total += 1
			if Store.owns(civ, lvl + 1):
				owned += 1
	var count := PanelContainer.new()
	count.name = "OwnedCount"
	var cs := UiKit.box(Color(UiKit.TURQ, 0.12), 12, Color(UiKit.TURQ, 0.5))
	cs.content_margin_top = 6
	cs.content_margin_bottom = 6
	count.add_theme_stylebox_override("panel", cs)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var cl := UiKit.label(I18n.t("{n} / {all} hökmdar", {"n": owned, "all": total}), 16, UiKit.TURQ, true)
	cl.autowrap_mode = TextServer.AUTOWRAP_OFF
	count.add_child(cl)
	hrow.add_child(count)
	var band := ColorRect.new()
	band.color = Color(UiKit.LINE, 0.5)
	band.custom_minimum_size.y = 1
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
	for spec in [["all", "Hamısı"], ["asia", "Asiya"], ["europe", "Avropa"], ["africa", "Afrika"], ["america", "Amerika"], ["turk", "Türk xalqları"]]:
		var key: String = spec[0]
		var fb := UiKit.button(I18n.t(spec[1]), func(): _set_filter(key), "tab_on" if _filter == key else "second")
		fb.custom_minimum_size = Vector2(0, 42)
		fb.add_theme_font_size_override("font_size", 17)
		filters.add_child(fb)

	# Wide screens use a side-by-side catalogue + fixed ruler detail dock.
	var content: BoxContainer = HBoxContainer.new() if _wide_layout else VBoxContainer.new()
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
	var visible_ids := _filtered_civs()
	if not visible_ids.is_empty() and not visible_ids.has(sel_civ):
		sel_civ = String(visible_ids[0])
		sel_lvl = _first_locked(sel_civ)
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
		# a phone: the chosen ruler is a sheet under the grid that scrolls on its own and never takes
		# more than ~45% of the screen, so the rulers stay visible (it used to fill the whole screen)
		var sheet := ScrollContainer.new()
		sheet.name = "DetailSheet"
		sheet.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sheet.scroll_deadzone = 12
		sheet.custom_minimum_size.y = clampf(get_viewport_rect().size.y * 0.45, 300.0, 620.0)
		root.add_child(sheet)
		_detail_holder = VBoxContainer.new()
		_detail_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_detail_holder.add_theme_constant_override("separation", 0)
		sheet.add_child(_detail_holder)
		_detail_holder.add_child(_detail())


func _on_search_changed(value: String) -> void:
	_search_text = value
	_scroll_pos = 0
	var ids := _filtered_civs()
	if not ids.is_empty() and not ids.has(sel_civ):
		sel_civ = String(ids[0])
		sel_lvl = _first_locked(sel_civ)
		_refresh_grid()
		if _detail_holder != null and is_instance_valid(_detail_holder):
			UiKit.clear(_detail_holder)
			_detail_holder.add_child(_detail())
	else:
		_refresh_grid()


func _set_filter(value: String) -> void:
	_filter = value
	_scroll_pos = 0
	_build()


func _filtered_civs() -> Array:
	var out: Array = []
	var query := _search_text.strip_edges().to_lower()
	# once every ruler is yours the store still shows them all (to look at), not an empty page
	var all_mine := Data.civ_ids.all(func(c): return fully_owned(String(c)))
	for civ in Data.civ_ids:
		var id := String(civ)
		# a state leaves the store once all three of its rulers are yours: the list shrinks as you buy
		if fully_owned(id) and not all_mine:
			continue
		var name := I18n.civ_name(id).to_lower()
		var short_name := I18n.civ_short(id).to_lower()
		if query != "" and not name.contains(query) and not short_name.contains(query) and not id.to_lower().contains(query):
			continue
		if _filter == "turk" and Data.civs[id].group != "turk":
			continue
		if _filter in ["asia", "europe", "africa", "america"] and not (REGION_IDS[_filter] as Array).has(id):
			continue
		out.append(id)
	return out


static func fully_owned(civ: String) -> bool:
	return Store.owns(civ, 1) and Store.owns(civ, 2) and Store.owns(civ, 3)


func _refresh_grid() -> void:
	if _grid_holder == null or not is_instance_valid(_grid_holder):
		return
	UiKit.clear(_grid_holder)
	var ids := _filtered_civs()
	var grid := GridContainer.new()
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	# the width left for the cards: minus the side menu and the selected-ruler dock
	var available := size.x
	if UiKit.is_wide(self):
		available -= 262.0
	if _wide_layout:
		available -= clampf(get_viewport_rect().size.x * 0.25, 290.0, 360.0)
	grid.columns = 3 if available >= 1080.0 else 2
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not ids.is_empty() and Data.civ_ids.all(func(c): return fully_owned(String(c))):
		var done := PanelContainer.new()
		done.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, UiKit.GOLD))
		done.add_child(UiKit.label("♛  " + I18n.t("Bütün dövlətlər artıq səndədir."), 18, UiKit.GOLD, true))
		_grid_holder.add_child(done)
	_grid_holder.add_child(grid)
	for civ in ids:
		grid.add_child(_card(String(civ)))
	if ids.is_empty():
		var empty := PanelContainer.new()
		empty.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 14, UiKit.LINE))
		var all_mine := Data.civ_ids.all(func(c): return fully_owned(String(c)))
		empty.add_child(UiKit.label(I18n.t("Bütün dövlətlər artıq səndədir.") if all_mine else I18n.t("Axtarışa uyğun dövlət tapılmadı."), 18, UiKit.DIM))
		_grid_holder.add_child(empty)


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
	var sb := UiKit.box(Color("3f3126"), 8, _card_rim(civ))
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
		var fs := UiKit.box(Color("281f17"), 4, UiKit.GOLD)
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
	var rs := UiKit.box(Color(0.1, 0.075, 0.05, 0.88), 0)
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
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name.size_flags_vertical = Control.SIZE_FILL
	# a long name in a narrow card: smaller, then on two lines (it was cut at both ends)
	name.set_meta("ts", true)
	ribbon.resized.connect(func(): _fit_name(name, ribbon.size.x - 16.0))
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
	var fs := UiKit.box(Color("281f17"), 6, rim)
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
	# "Sv 2 · 11 ⚔": the level and how many soldiers that ruler leads
	var lv := UiKit.label(I18n.t("Səviyyə {n}", {"n": lvl}) + " · %d ⚔" % ArmyView.units_of(civ, lvl - 1).size(), 12, UiKit.TEXT, true)
	lv.autowrap_mode = TextServer.AUTOWRAP_OFF
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_color_override("font_outline_color", Color("1d1712"))
	lv.add_theme_constant_override("outline_size", 4)
	# in a narrow card only the numbers: the whole line ran into the next ruler's
	lv.clip_text = true
	var long_text := lv.text
	lv.resized.connect(func():
		var tw := lv.get_theme_font("font").get_string_size(long_text, HORIZONTAL_ALIGNMENT_LEFT, -1, lv.get_theme_font_size("font_size")).x
		lv.text = long_text if tw <= lv.size.x else "%d · %d ⚔" % [lvl, ArmyView.units_of(civ, lvl - 1).size()])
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
	var s := UiKit.box(Color(0.07, 0.05, 0.035, 0.9), 9, c)
	s.set_border_width_all(1)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 0
	s.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiKit.label(text, 13, c, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	p.add_child(l)
	return p


static func _fit_name(l: Label, w: float) -> void:
	if w <= 0.0:
		return
	var f := l.get_theme_font("font")
	var top := roundi(19 * App.text_factor())
	for fs in range(top, 13, -1):
		if f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w - 4.0:
			l.add_theme_font_size_override("font_size", fs)
			return
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 2
	l.add_theme_constant_override("line_spacing", -4)
	for fs in range(14, 9, -1):
		l.add_theme_font_size_override("font_size", fs)
		var full := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w - 4.0, fs).y
		if full <= f.get_height(fs) * 2.0 + 1.0 and _widest_word(f, l.text, fs) <= w - 4.0:
			break
	# room for both lines (a Label only shows the lines it has the height for)
	l.custom_minimum_size.y = ceilf(f.get_height(l.get_theme_font_size("font_size")) * 2.0)


static func _widest_word(f: Font, text: String, fs: int) -> float:
	var m := 0.0
	for word in text.split(" "):
		m = maxf(m, f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return m


func _make_detail_dock() -> Control:
	var panel := PanelContainer.new()
	var ps := UiKit.box(Color("292019"), 14, UiKit.GOLD)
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
func _detail() -> Control:
	return _detail_wide() if _wide_layout else _detail_mobile()


func _available_bundle() -> Dictionary:
	for offer in Store.offers_for(sel_civ):
		if offer.levels.size() > 1 and Store.buy_blocker(offer) == "":
			return offer
	return {}


func _ruler_traits() -> Control:
	var traits := VBoxContainer.new()
	traits.add_theme_constant_override("separation", 4)
	var civ_data: Dictionary = Data.civs.get(sel_civ, {})
	var levels: Array = I18n.civ_levels(sel_civ) if civ_data.size() else []
	if sel_lvl > 0 and sel_lvl <= levels.size():
		var level_data: Dictionary = levels[sel_lvl - 1]
		var trait_title := UiKit.label(String(level_data.get("title", "")), 15, UiKit.GOLD, true)
		traits.add_child(trait_title)
		var trait_text := UiKit.label(String(level_data.get("text", "")), 13, UiKit.TEXT)
		trait_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		traits.add_child(trait_text)
	# the short form: how many soldiers, and beside it the button to the full-screen sheet
	# (every soldier, the city guard and the commanders with pictures, all the traits)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	traits.add_child(row)
	# the roster ruler of this level (its own 11th soldier, as in the game setup), if the catalogue has him
	var rid := ""
	for id in Data.roster:
		if Data.roster[id].get("legacy") == "%s:%d" % [sel_civ, sel_lvl]:
			rid = String(id)
			break
	var royal := String(Data.roster[rid].get("unitType", "")) if rid != "" else ""
	var count := UiKit.label("⚔ " + ArmyView.count_text(sel_civ, sel_lvl - 1, royal), 15, UiKit.GOLD, true)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	row.add_child(RulerSheet.more_button(self, sel_civ, sel_lvl - 1, royal, rid))
	return traits


func _detail_wide() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)
	var pack := _available_bundle()
	if not pack.is_empty():
		var bar := PanelContainer.new()
		var bs := UiKit.box(Color("2a1f12"), 10, UiKit.GOLD)
		bar.add_theme_stylebox_override("panel", bs)
		wrap.add_child(bar)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 5)
		bar.add_child(pv)
		pv.add_child(UiKit.title(I18n.t("Hökmdar paketi · 25% endirim"), 20, UiKit.GOLD))
		var what: String = I18n.t("{civ} – 3 hökmdar (səviyyə 1, 2, 3)", {"civ": I18n.civ_name(sel_civ)}) if pack.levels.size() == 3 else I18n.t("{civ} – 2 hökmdar (səviyyə 2, 3)", {"civ": I18n.civ_name(sel_civ)})
		pv.add_child(UiKit.label(what, 14, UiKit.TEXT))
		pv.add_child(UiKit.label(I18n.t("25% endirim tətbiq olunub"), 13, UiKit.TURQ, true))
		pv.add_child(UiKit.label(Store.price_text(pack), 22, UiKit.GOLD, true))
		var pack_btn := _plate_btn(I18n.t("Paketi al"), func(): Store.buy(pack), "plate_gold", 220.0 if _wide_layout else 170.0)
		pack_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_child(pack_btn)

	if _wide_layout:
		var wide_panel := PanelContainer.new()
		var wide_style := UiKit.box(Color("292019"), 10, UiKit.GOLD)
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
		var pfs := UiKit.box(Color("281f17"), 8, UiKit.GOLD)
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
		body.add_child(_ruler_traits())
		var status := (I18n.t("Pulsuz") if Store.is_free(sel_civ, sel_lvl) else I18n.t("Səndə")) if mine else Store.price_text(p)
		var status_label := UiKit.label(status, 23, UiKit.TURQ if mine else UiKit.GOLD, true)
		status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(status_label)
		if note != "" or why != "":
			var msg := UiKit.label(note if note != "" else I18n.t(why), 13, UiKit.DIM)
			msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(msg)
		# the store is left with "←" at the top; this panel only buys (its "Geri" used to leave the store)
		if not mine:
			var buy := _plate_btn(I18n.t("Al"), func(): Store.buy(p), "plate_gold", 220.0)
			buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buy.disabled = why != ""
			body.add_child(buy)
			body.add_child(_one_time_note())
		return wrap
	return wrap


func _detail_mobile() -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	var pack := _available_bundle()
	var bar: PanelContainer = null
	if not pack.is_empty():
		bar = PanelContainer.new()
		var bs := UiKit.box(Color("2a1f12"), 0, UiKit.GOLD)
		bs.border_width_top = 2
		bs.content_margin_left = 14
		bs.content_margin_right = 14
		bs.content_margin_top = 8
		bs.content_margin_bottom = 8
		bar.add_theme_stylebox_override("panel", bs)
		wrap.add_child(bar)
		var bundle_content := VBoxContainer.new()
		bundle_content.add_theme_constant_override("separation", 5)
		bar.add_child(bundle_content)
		var tag := UiKit.title(I18n.t("Hökmdar paketi · 25% endirim"), 20, UiKit.GOLD)
		tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bundle_content.add_child(tag)
		var what: String = I18n.t("{civ} – 3 hökmdar (səviyyə 1, 2, 3)", {"civ": I18n.civ_name(sel_civ)}) if pack.levels.size() == 3 else I18n.t("{civ} – 2 hökmdar (səviyyə 2, 3)", {"civ": I18n.civ_name(sel_civ)})
		bundle_content.add_child(UiKit.label(what, 15, UiKit.TEXT))
		bundle_content.add_child(UiKit.label(I18n.t("25% endirim tətbiq olunub"), 12, UiKit.TURQ, true))
		var price := UiKit.label(Store.price_text(pack), 22, UiKit.GOLD, true)
		bundle_content.add_child(price)
		var bundle_buy := _plate_btn(I18n.t("Paketi al"), func(): Store.buy(pack), "plate_gold", 170.0)
		bundle_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bundle_content.add_child(bundle_buy)

	var panel := PanelContainer.new()
	var ps := UiKit.box(Color("292019"), 0, UiKit.GOLD)
	ps.border_width_top = 2
	ps.content_margin_left = 14
	ps.content_margin_right = 14
	ps.content_margin_top = 12
	ps.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", ps)
	wrap.add_child(panel)
	var panel_content := VBoxContainer.new()
	panel_content.add_theme_constant_override("separation", 10)
	panel.add_child(panel_content)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel_content.add_child(row)
	var frame := PanelContainer.new()
	var fs := UiKit.box(Color("281f17"), 8, UiKit.GOLD)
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
	var lvl_l := UiKit.label(I18n.t("Səviyyə {n}", {"n": sel_lvl}), 20, UiKit.TEXT, true)
	lvl_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	lv.add_child(lvl_l)
	var status := (I18n.t("Pulsuz") if Store.is_free(sel_civ, sel_lvl) else I18n.t("Səndə")) if mine else Store.price_text(p)
	info.add_child(UiKit.label(status, 24, UiKit.TURQ if mine else UiKit.GOLD, true))
	var why: String = "" if mine else Store.buy_blocker(p)
	if note != "" or why != "":
		var nl := UiKit.label(note if note != "" else I18n.t(why), 13, UiKit.DIM)
		info.add_child(nl)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	panel_content.add_child(actions)
	if not mine:
		var buy := _plate_btn(I18n.t("Al"), func(): Store.buy(p), "plate_gold", 150.0)
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.disabled = why != ""
		actions.add_child(buy)
		panel_content.add_child(_one_time_note())
	panel_content.add_child(_ruler_traits())
	# the chosen ruler first; the bundle offer under it (it used to push the ruler off a phone screen)
	if bar != null:
		wrap.move_child(bar, -1)
	return wrap


## Under «Al»: the purchase is once, not a subscription (the rules, part 11; consumer laws want it said before paying)
static func _one_time_note() -> Label:
	var l := UiKit.label(I18n.t("Birdəfəlik alışdır: abunə deyil, avtomatik yenilənmə və təkrar ödəniş yoxdur."), 13, UiKit.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.set_meta("one_time_note", true)
	return l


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
	var l := UiKit.label(I18n.upper(text), 22, UiKit.ON_GOLD if kind == "plate_gold" else UiKit.TEXT)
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
	for ext in ["webp"]:
		var p := "res://art/flags/%s.%s" % [civ, ext]
		if ResourceLoader.exists(p):
			return load(p)
	return null
