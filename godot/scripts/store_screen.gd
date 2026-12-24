class_name StoreScreen
extends Control
## The store, drawn like Ramil's four pictures (756×1344): the yurt, "‹ MAĞAZA", the Qut pill and the
## daily badge, four tabs, the band with the sound switches at the bottom.
##   Sandıqlar: Standart / Nadir / Epik crates for Qut (one roster ruler each, a duplicate pays Qut), the odds
##              of the chosen crate, the starter crate once per account, the week's crate (30 rulers, each once)
##   Qut al:    six Qut packs (Google Play consumables, itch.io sub-products)
##   Krallar:   the week's three Epic rulers, every ruler of the roster (filters, "?" where there is no
##              portrait yet, the ruler's 11th soldier) and every state's collection
##   Pulsuz:    the login chain (365 days, restore with Qut), level and missions, videos, online games,
##              the week's leaderboard and the Qut history
## The rules and the balance are on the server (src/game/wallet.ts); this screen shows Store.wallet and
## asks the server (Store.wallet_act). The pictures (art/ui/st_*.webp) are cut from the pictures and laid
## out in their own pixels; a wide window shows the same tall screen in the middle.

static var return_to_scene := "home"
static var tab := "chests"
static var chosen_chest := "standard"
## Krallar: "rulers" (every ruler, a page at a time) or "collections" (every state's set)
static var kings_mode := "rulers"
static var roster_filter := "all"
static var roster_page := 0
const PAGE := 8

const REF := Vector2(756.0, 1344.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const TURQ := Color("8fe6dc")
const RED := Color("ff8a80")
const TABS := [["chests", "Sandıqlar"], ["weekly", "Həftəlik"], ["kings", "Hökmdarlar"], ["qut", "Qut al"], ["free", "Pulsuz"]]
## the chest cards' tint: the Standard one plain wood, the Rare one blue, the Epic one gold-red
const CHEST_TINT := [Color(1, 1, 1), Color(0.72, 0.88, 1.25), Color(1.3, 0.95, 0.75), Color(1.45, 1.05, 0.55)]
const RARITY_COLORS := [Color("e2b48a"), Color("9fd0ff"), Color("e3b3ff"), Color("ffb347")]

var _built_for := Vector2.ZERO
var _wide := false
var _body: VBoxContainer
var _built_tab := ""
var _sx := 0.0
var _sw := 0.0
var _u := 1.0
var _content: Control
var _modal: Control
var _dirty := false
var _timer_label: Label
var _toast: Label
var _toast_left := 0.0
var _rotation := {} ## the week's rulers for a signed-out visitor (GET /api/store/rotation)
var _collections: Array = [] ## every state's collection (GET /api/collections)
var _starter_offered := false


func _back() -> void:
	var destination := return_to_scene
	return_to_scene = "home"
	App.go(destination)


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("full_width", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Store.changed.connect(_rebuild)
	Store.wallet_changed.connect(_rebuild)
	Store.message.connect(func(t: String): _say(t))
	Store.login_required.connect(func(): AccountScreen.open_for_store())
	Store.sync_account()
	Store.load_wallet()
	_load_rotation()
	if tab == "kings" and kings_mode == "collections":
		_load_collections()
	Store.wallet_changed.connect(_offer_starter)
	_build()
	resized.connect(func():
		if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
			_build())
	Layout.fullscreen_changed.connect(func():
		if is_inside_tree():
			_build())


func _process(delta: float) -> void:
	if _toast != null and is_instance_valid(_toast) and _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			_toast.visible = false
	if _timer_label != null and is_instance_valid(_timer_label) and Engine.get_process_frames() % 30 == 0:
		_timer_label.text = "⌛ " + _week_left_text()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _modal != null and is_instance_valid(_modal):
		_dirty = true
		return
	_build()


func _load_rotation() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/store/rotation")
	if r.ok and r.data is Dictionary and is_inside_tree():
		_rotation = r.data
		if tab == "kings":
			_rebuild()


func set_tab(t: String) -> void:
	tab = t
	_build()


# ---------- the frame ----------


## The low-poly store (mock-ups 6–10): "‹ MAĞAZA", the Qut pill and the gear, five tabs, the tab's page
## in a scroll, the round buttons at the bottom
func _build() -> void:
	var parts := Yurt.frame(self, I18n.t("Mağaza"), _back, {"no_panel": true, "qut_pill": true, "page": "store:" + tab})
	_timer_label = null
	_modal = null
	_built_for = size
	_built_tab = tab
	_u = parts.u
	_wide = parts.wide
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_sw = minf(vs.x, Yurt.PHONE.x * _u)
	_sx = (vs.x - _sw) / 2.0
	# the tabs stand above the scroll
	var panel: VBoxContainer = parts.panel
	var tabs := Yurt.tabs(TABS.map(func(t): return [t[0], I18n.t(t[1])]), tab, func(id: String): set_tab(id), (50.0 if _wide else 54.0) * _u)
	tabs.name = "Tabs"
	if _wide:
		tabs.custom_minimum_size.x = 980.0 * _u
		tabs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for b in tabs.get_children():
		(b as Button).add_theme_font_size_override("font_size", roundi((17.0 if _wide else 15.0) * _u))
		(b as Button).add_theme_constant_override("outline_size", 3)
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBoxEmpty = (b as Button).get_theme_stylebox(st)
			e.content_margin_left = 10.0 * _u
			e.content_margin_right = 10.0 * _u
	panel.add_child(tabs)
	panel.move_child(tabs, 1)
	_body = parts.body
	_body.add_theme_constant_override("separation", int(14 * _u))
	_content = VBoxContainer.new()
	_content.name = "Page_" + tab
	_content.add_theme_constant_override("separation", int(16 * _u))
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_content)
	match tab:
		"weekly":
			_tab_weekly()
		"kings":
			_tab_kings()
		"qut":
			_tab_qut()
		"free":
			_tab_free()
		_:
			_tab_chests()
	_toast = Home.outlined("", 17.0 * _u, CREAM, _sw - 40.0 * _u, 2)
	_toast.name = "Toast"
	_toast.visible = false
	add_child(_toast)


# ---------- pieces ----------


## A label with the dark outline; wrap: the width it wraps in (0 = one line)
func _t(text: String, px: float, color: Color, wrap := false) -> Label:
	var l := UiKit.label(text, int(px * _u), color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(px * 0.16 * _u)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _tc(text: String, px: float, color: Color, wrap := false) -> Label:
	var l := _t(text, px, color, wrap)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A framed wooden card (the mock-ups' carved frame); tint colours the whole card
func _card(tint := Color.WHITE, pad := 18.0) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Yurt.small_box("yt_panel_s", 43, 0.6, Vector4(pad, pad * 0.9, pad, pad) * _u)
	sb.modulate_color = tint
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## A small dark plate (the price pill, the notes at the bottom)
func _plate(pad := 12.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.small_box("yt_plate", 17, 0.7, Vector4(pad, pad * 0.45, pad, pad * 0.45) * _u))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _v(sep := 8.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 10.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## A chest's picture (art/ui/lp_chest_<id>: standard, rare, epic, legendary)
func _chest_img(id: String, sz: Vector2) -> TextureRect:
	return _img("lp_chest_" + id, sz)


## A percentage as the odds are written: 75, 4.5, 0.5
static func _pct(v: float) -> String:
	return "%d" % int(v) if is_equal_approx(v, round(v)) else "%.1f" % v


func _img(pic: String, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiKit.art(pic)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = sz * _u
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The coin and "1,200 QUT" on a dark plate
func _price_pill(n: int, px := 20.0) -> PanelContainer:
	var p := _plate(14.0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var h := _h(8)
	var coin := _img("st_coin", Vector2(px * 1.3, px * 1.3))
	h.add_child(coin)
	var l := _t(_num(n) + " QUT", px, CREAM)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	p.add_child(h)
	return p


## The gold button (the main action), its text on one line
func _gold(text: String, cb: Callable, h := 54.0, enabled := true) -> Button:
	var b := Yurt.gold_button(I18n.upper(text), cb, enabled, h * _u)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_size_override("font_size", roundi(h * 0.38 * _u))
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e: StyleBoxEmpty = b.get_theme_stylebox(st)
		e.content_margin_left = h * 0.55 * _u
		e.content_margin_right = h * 0.55 * _u
	return b


## The wooden button (the second actions)
func _wood(text: String, cb: Callable, h := 48.0, enabled := true) -> Button:
	var b := Yurt.plate_button(I18n.upper(text), cb, null, enabled, h * _u)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_size_override("font_size", roundi(h * 0.36 * _u))
	return b


## A gold bar in a dark groove; segments > 0 draws that many parts (the daily chain)
func _bar(frac: float, h := 14.0, segments := 0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h * _u)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var r := Rect2(Vector2.ZERO, c.size)
		c.draw_rect(r, Color("2a1a0e"))
		c.draw_rect(r, Color("8a6a3c"), false, maxf(1.0, 2.0 * _u))
		var inner := r.grow(-3.0 * _u)
		if segments > 0:
			var gap := 3.0 * _u
			var w := (inner.size.x - gap * (segments - 1)) / segments
			for i in segments:
				if float(i) < frac * segments - 0.001:
					c.draw_rect(Rect2(inner.position + Vector2((w + gap) * i, 0), Vector2(w, inner.size.y)), Color("e8b64c"))
		else:
			c.draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(frac, 0.0, 1.0), inner.size.y)), Color("e8b64c")))
	return c


## A ruler's square portrait in the low-poly tile frame (a "?" where there is no picture yet); the frame
## is tinted by rarity, and a Legendary one gets the gold edge; dim: faded (opened from the week's chest)
func _face(r: Dictionary, sz: float, rarity_tint := true) -> PanelContainer:
	var frame := PanelContainer.new()
	var sb: StyleBoxTexture
	if rarity_tint:
		sb = CollectionScreen.rarity_box(_rar_i(r), sz * _u, 4.0 * _u, false, CHEST_TINT[_rar_i(r)], sz * _u)
	else:
		sb = Yurt.small_box("lp_tile", 17, clampf(sz / 90.0, 0.4, 1.0), Vector4(4, 4, 4, 4) * _u)
	frame.add_theme_stylebox_override("panel", sb)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := _portrait(r)
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.custom_minimum_size = Vector2(sz - 8, sz - 8) * _u
		t.clip_contents = true
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(t)
	else:
		var q := _tc("?", sz * 0.5, LABEL_GOLD)
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.custom_minimum_size = Vector2(sz - 8, sz - 8) * _u
		frame.add_child(q)
	# Əfsanəvi: the gold rim with a glow and corner gems, as on the collection and setup cards
	if _rar_i(r) == 3 and not (rarity_tint and CollectionScreen.has_frame_art(3)):
		CollectionScreen.legend_edge(frame, _u * clampf(sz / 160.0, 0.55, 1.0), 0.0, 8.0)
	return frame


## A row of cards that wraps: n per line
func _grid(n: int, sep := 14.0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.add_theme_constant_override("h_separation", int(sep * _u))
	g.add_theme_constant_override("v_separation", int(sep * _u))
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## A note on a plate at the page's foot
func _foot(text: String, id := "") -> PanelContainer:
	var p := _plate(18.0)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _wide else Control.SIZE_FILL
	var l := _tc(text, 15.0, SOFT, true)
	if _wide:
		l.custom_minimum_size.x = 720.0 * _u
	if id != "":
		l.name = id
	p.add_child(l)
	return p


## The page's title on a plank (the weekly chest's "BU HƏFTƏNİN SANDIĞI"), a line under it
func _plank(text: String, sub := "") -> Control:
	var v := _v(2)
	v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var plank := PanelContainer.new()
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 46.0 * _u
	e.content_margin_right = 46.0 * _u
	e.content_margin_top = 10.0 * _u
	e.content_margin_bottom = 10.0 * _u
	plank.add_theme_stylebox_override("panel", e)
	plank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plank.draw.connect(func(): Yurt.draw_plate(plank, "lp_plank", Rect2(Vector2.ZERO, plank.size)))
	plank.add_child(_tc(I18n.upper(text), 24.0, CREAM))
	v.add_child(plank)
	if sub != "":
		var s := _tc(sub, 15.0, SOFT)
		s.name = "Sub"
		v.add_child(s)
	return v


# ---------- Sandıqlar (mock-up 6) ----------


func _tab_chests() -> void:
	var why := _chest_blocker()
	var text := why if why != "" else I18n.t("Hər sandıqdan bir hökmdar çıxır. Səndə olan çıxsa, onun yerinə Qut alırsan.")
	# with the whole collection a chest can only give back less Qut than it cost: say so first
	var missing := 0
	for rid in Data.roster:
		if not Store.owns_ruler(rid):
			missing += 1
	if why == "" and missing == 0 and Data.roster.size() > 0:
		text = I18n.t("Bütün hökmdarlar səndədir: sandıqdan yalnız Qut qayıdır, sandığın qiymətindən az.")
	var note := _tc(text, 16.0, RED if why != "" or missing == 0 else CREAM, true)
	note.name = "ChestNote"
	_content.add_child(note)
	var starter = Store.wallet.get("starter")
	if starter is Dictionary and bool(starter.get("available", false)):
		_content.add_child(_free_row("lp_chest_standard", I18n.t("Başlanğıc hədiyyəsi"), I18n.t("Pulsuz Standart sandıq"), 1.0, I18n.t("Götür"), true, _claim_starter, "StarterRow", "1 / 1"))
	var list := _chests()
	var holder: Container = _grid(4, 14) if _wide else _v(16)
	_content.add_child(holder)
	for i in mini(4, list.size()):
		holder.add_child(_chest_card(list[i], i, why))
	var dup := _dup_qut()
	_content.add_child(_foot(I18n.t("Təkrar hökmdar düşsə Qut qaytarılır: {a} / {b} / {c} / {d}", {"a": _num(int(dup.get("standard", 250))), "b": _num(int(dup.get("rare", 600))), "c": _num(int(dup.get("epic", 1500))), "d": _num(int(dup.get("legendary", 3000)))})))
	_content.add_child(_tc(I18n.t("* Hökmdarlar güc baxımından bərabərdir: nadirlik yalnız şöhrətdir, üstünlük vermir."), 13.0, SOFT, true))


## One chest: the picture, its name, the price, the odds, "AÇ" (a column on a PC, a row on a phone)
func _chest_card(c: Dictionary, i: int, why: String) -> Control:
	var id := String(c.id)
	var card := _card(CHEST_TINT[i], 20.0)
	card.name = "Chest_" + id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var odds: Array = c.get("odds", [0, 0, 0, 0])
	var info := _v(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := _t(I18n.upper(I18n.t(CHEST_NAMES.get(id, id))), 24.0, CREAM)
	info.add_child(name_l)
	var pill := _price_pill(int(c.cost), 19.0)
	info.add_child(pill)
	var parts := []
	for k in mini(RARITIES.size(), odds.size()):
		if float(odds[k]) > 0.0:
			parts.append([I18n.t(RARITY_NAMES[k]), float(odds[k]), k])
	var buy := _gold(I18n.t("Aç") if why == "" else I18n.t("Bağlıdır"), func(): _ask_chest(id), 54.0, true)
	buy.name = "Open_" + id
	if why != "":
		buy.modulate = Color(0.65, 0.62, 0.6)
	if _wide:
		# the PC mock-up: the name and price on top, the chest, the odds as a small table, "AÇ"
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.add_child(_chest_img(id, Vector2(200, 150)))
		var odds_box := _v(2)
		odds_box.name = "Odds_" + id
		odds_box.add_child(_t(I18n.t("Şans:"), 17.0, CREAM))
		for x in parts:
			var row := _h(6)
			var a := _t(x[0], 17.0, RARITY_COLORS[x[2]])
			a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(a)
			row.add_child(_t(_pct(x[1]) + "%", 17.0, CREAM))
			odds_box.add_child(row)
		for k in RARITIES.size() - parts.size():
			odds_box.add_child(_t(" ", 17.0, CREAM))
		var pad := MarginContainer.new()
		for side in ["left", "right"]:
			pad.add_theme_constant_override("margin_" + side, int(26 * _u))
		pad.add_child(odds_box)
		info.add_child(pad)
		buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		buy.custom_minimum_size.x = 190.0 * _u
		info.add_child(buy)
		card.add_child(info)
		return card
	var row := _h(14)
	row.add_child(_chest_img(id, Vector2(220, 170)))
	var line := ", ".join(parts.map(func(x): return "%s %s%%" % [x[0], _pct(x[1])]))
	var ol := _t(I18n.t("Şans: {list}", {"list": line}), 15.0, SOFT, true)
	ol.name = "Odds_" + id
	info.add_child(ol)
	buy.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	buy.custom_minimum_size.x = 190.0 * _u
	info.add_child(buy)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	card.add_child(row)
	return card


# ---------- Həftəlik (mock-up 7) ----------


## When this week ends: Monday 00:00 in Baku (UTC+4), as the server's week turns
func _week_end() -> float:
	var now := Time.get_unix_time_from_system() + 4.0 * 3600.0
	var day := floori(now / 86400.0)
	var monday := day - posmod(day + 3, 7)
	return float(monday + 7) * 86400.0 - 4.0 * 3600.0


func _week_left_text() -> String:
	var left := maxi(0, int(_week_end() - Time.get_unix_time_from_system()))
	return I18n.t("Bitməsinə {d} gün {h} saat", {"d": left / 86400, "h": (left % 86400) / 3600})


func _tab_weekly() -> void:
	var wk = Store.wallet.get("weekly")
	var cfg: Dictionary = Store.data.get("qut", {}).get("weeklyChest", {})
	var cost := int(wk.get("cost", cfg.get("cost", 1000))) if wk is Dictionary else int(cfg.get("cost", 1000))
	var head := _plank(I18n.t("Bu həftənin sandığı"), "⌛ " + _week_left_text())
	_timer_label = head.get_node("Sub")
	_content.add_child(head)
	var pool: Array = wk.get("pool", []) if wk is Dictionary else []
	var opened: Array = wk.get("opened", []) if wk is Dictionary else []
	var still: Array = (wk.get("left", []) if wk is Dictionary and wk.get("left") is Array else pool.filter(func(x): return not opened.has(x)))
	# the chest
	var card := _card(Color(1.2, 0.92, 0.85), 22.0)
	card.name = "WeeklyChest"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if _wide else Control.SIZE_FILL
	if _wide:
		card.custom_minimum_size.x = 640.0 * _u
	var row := _h(18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_img("lp_weekly", Vector2(230, 170)))
	var info := _v(10)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_child(_t(I18n.upper(I18n.t("Həftəlik sandıq")), 24.0, CREAM))
	info.add_child(_price_pill(cost, 19.0))
	var b := _gold(I18n.t("Aç"), _ask_weekly, 56.0, true)
	b.name = "OpenWeekly"
	b.custom_minimum_size.x = 200.0 * _u
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if not pool.is_empty() and still.is_empty():
		b.modulate = Color(0.62, 0.6, 0.58)
	info.add_child(b)
	row.add_child(info)
	card.add_child(row)
	_content.add_child(card)
	var odds := _tc(_weekly_odds_line(wk), 14.0, CREAM, true)
	odds.name = "WeeklyOdds"
	_content.add_child(odds)
	# the week's 30 rulers: the Legendary and the Epics on top, then the Rare and the Standard ones; opened ones say "ÇIXIB"
	var sec := _card(Color.WHITE, 20.0)
	sec.name = "WeeklyRulers"
	var v := _v(12)
	v.add_child(_plank(I18n.t("Hökmdarlar")))
	if pool.is_empty():
		v.add_child(_tc(I18n.t("Həftəlik sandığı görmək üçün hesaba daxil ol") if not Net.logged_in() else "⟳  " + I18n.t("Yüklənir…"), 17.0, SOFT, true))
	else:
		var by := [[], [], [], []]
		for id in pool:
			by[_rar_i(_ruler(String(id)))].append(String(id))
		var cols := 10 if _wide else 7
		var sz := 74.0 if _wide else 80.0
		for k in [3, 2, 1, 0]:
			if (by[k] as Array).is_empty():
				continue
			var g := _grid(mini(cols, (by[k] as Array).size()), 8)
			g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			for id in by[k]:
				var f := _face(_ruler(id), sz)
				f.name = "Weekly_" + id.replace(".", "_")
				f.tooltip_text = _rname(_ruler(id))
				f.mouse_filter = Control.MOUSE_FILTER_PASS
				if not still.has(id):
					f.modulate = Color(0.5, 0.48, 0.46)
					var stamp := _t(I18n.upper(I18n.t("Çıxıb")), 13.0, CREAM)
					stamp.rotation = -0.3
					stamp.position = Vector2(4, sz * 0.42) * _u
					f.add_child(stamp)
					f.get_child(0).modulate.a = 0.5
				g.add_child(f)
			v.add_child(g)
	sec.add_child(v)
	_content.add_child(sec)
	# how many are left, and the rule
	var foot := _plate(20.0)
	var fv := _v(6)
	var n_left := still.size()
	var lt := _tc(I18n.t("Qalan: {a} / {b}", {"a": n_left, "b": pool.size()}), 17.0, CREAM)
	lt.name = "WeeklyLeft"
	fv.add_child(lt)
	var bar := _bar(float(n_left) / maxf(1.0, float(pool.size())), 12.0)
	fv.add_child(bar)
	var epics := 0
	for id in pool:
		if _rar_i(_ruler(String(id))) >= 2:
			epics += 1
	fv.add_child(_tc(I18n.t("Çıxan hökmdar bir daha düşmür. Hamısını açan {n} Epik və Əfsanəvini mütləq alır.", {"n": epics}), 15.0, SOFT, true))
	foot.add_child(fv)
	_content.add_child(foot)


# ---------- Hökmdarlar (mock-up 8) ----------


func _tab_kings() -> void:
	_content.add_child(_foot(I18n.t("Burada Epik və Əfsanəvi hökmdarlar satılır")))
	var row := _h(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_t(I18n.upper(I18n.t("Süzgəc")) + ":", 16.0, CREAM))
	var modes := [["all", "Hamısı"], ["missing", "Səndə olmayanlar"], ["collections", "Kolleksiyalar"]]
	var chosen := "collections" if kings_mode == "collections" else ("missing" if roster_filter == "missing" else "all")
	var t := Yurt.tabs(modes.map(func(m): return [m[0], I18n.t(m[1])]), chosen, func(id: String):
		roster_page = 0
		if id == "collections":
			kings_mode = "collections"
			_load_collections()
		else:
			kings_mode = "rulers"
			roster_filter = id
		_build(), 44.0 * _u)
	for b in t.get_children():
		(b as Button).name = "Mode_collections" if b.name == "Tab_collections" else "Filter_" + String(b.name).trim_prefix("Tab_")
		(b as Button).add_theme_font_size_override("font_size", roundi(15.0 * _u))
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBoxEmpty = (b as Button).get_theme_stylebox(st)
			e.content_margin_left = 22.0 * _u
			e.content_margin_right = 22.0 * _u
		(b as Button).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		(b as Button).clip_text = false
	row.add_child(t)
	_content.add_child(row)
	if kings_mode == "collections":
		_collections_list()
		return
	var ids := _epic_ids()
	var pages := maxi(1, ceili(float(ids.size()) / PAGE))
	roster_page = clampi(roster_page, 0, pages - 1)
	var g := _grid(4 if _wide else 2, 16)
	for k in range(roster_page * PAGE, mini(ids.size(), (roster_page + 1) * PAGE)):
		g.add_child(_king_card(String(ids[k])))
	_content.add_child(g)
	if ids.is_empty():
		_content.add_child(_tc(I18n.t("Hamısı səndədir!"), 18.0, TURQ))
	if pages > 1:
		var nav := _h(14)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		var prev := _wood("‹ " + I18n.t("Geri"), func():
			if roster_page > 0:
				roster_page -= 1
				_build(), 46.0, roster_page > 0)
		prev.name = "PrevPage"
		nav.add_child(prev)
		nav.add_child(_t("%d / %d" % [roster_page + 1, pages], 17.0, CREAM))
		var next := _wood(I18n.t("İrəli") + " ›", func():
			if roster_page < pages - 1:
				roster_page += 1
				_build(), 46.0, roster_page < pages - 1)
		next.name = "NextPage"
		nav.add_child(next)
		_content.add_child(nav)
	var go := _wood(I18n.t("Hökmdarları real pulla almaq"), _to_rulers, 50.0)
	go.name = "ToRulers"
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(go)


## The Epic rulers on sale (the week's three first), or the ones the player does not have
func _epic_ids() -> Array:
	var week: Array = _rot().get("rulers", []).map(func(x): return String(x.id))
	var out := week.filter(func(id): return Data.roster.has(id))
	for id in Data.roster:
		if out.has(id):
			continue
		var r: Dictionary = Data.roster[id]
		if _direct(r) or (Store.owns_ruler(id) and String(r.get("rarity", "")) in ["epic", "legendary"]):
			out.append(id)
	if roster_filter == "missing":
		out = out.filter(func(id): return not Store.owns_ruler(id))
	return out


## One Epic ruler: the portrait, the name, the state, the price and "AL" (or "SƏNDƏ VAR")
func _king_card(id: String) -> Control:
	var r := _ruler(id)
	var card := _card(Color.WHITE, 16.0)
	card.name = "King_" + id.replace(".", "_")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(6)
	var face := Button.new()
	face.flat = true
	face.focus_mode = Control.FOCUS_NONE
	face.name = "Portrait_" + id.replace(".", "_")
	face.custom_minimum_size = Vector2(0, (180.0 if _wide else 230.0) * _u)
	face.pressed.connect(func(): _ruler_sheet(id))
	var f := _face(r, 170.0 if _wide else 220.0, false)
	f.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	face.add_child(f)
	f.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.add_child(face)
	var in_week := false
	for x in _rot().get("rulers", []):
		if String(x.id) == id:
			in_week = true
	# the line is there on every card, so the cards of a row stay level
	v.add_child(_tc(I18n.upper(I18n.t("Həftənin seçimi")) if in_week else " ", 13.0, LABEL_GOLD))
	var nm := _tc(I18n.upper(_rname(r)), 20.0, CREAM)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	v.add_child(nm)
	v.add_child(_tc(_civ_name(String(r.civId)), 14.0, SOFT))
	var u := _tc(I18n.t("11-ci birlik:") + " " + I18n.unit_name(String(r.get("unitType", ""))), 13.0, SOFT)
	u.clip_text = true
	u.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(u)
	var mine := Store.owns_ruler(id)
	var buy_row := _h(8)
	buy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	if mine:
		var b := _wood(I18n.t("Səndə var"), func(): _ruler_sheet(id), 46.0)
		b.name = "BuyKing_" + id.replace(".", "_")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy_row.add_child(b)
	else:
		buy_row.add_child(_t(_num(_price(id)) + " QUT", 17.0, CREAM))
		var b := _gold(I18n.t("Al"), func(): _ask_ruler(id), 46.0)
		b.name = "BuyKing_" + id.replace(".", "_")
		buy_row.add_child(b)
	v.add_child(buy_row)
	card.add_child(v)
	return card


func _collections_list() -> void:
	_content.add_child(_tc(I18n.t("Bir dövlətin bütün hökmdarlarını topla. Çatmayan Epik və Əfsanəviləri bir düymə ilə al, Standart və Nadirlər sandıqdan çıxır."), 15.0, CREAM, true))
	if not Net.logged_in():
		_content.add_child(_tc(I18n.t("Kolleksiyanı görmək üçün hesaba daxil ol"), 17.0, LABEL_GOLD, true))
		return
	if _collections.is_empty():
		_content.add_child(_tc("⟳  " + I18n.t("Yüklənir…"), 17.0, SOFT))
		return
	var g := _grid(2 if _wide else 1, 12)
	for c in _collections:
		var civ := String(c.civId)
		var total := int(c.total)
		var have := int(c.owned)
		var cost := int(c.cost)
		var done := have >= total
		var can := not done and cost > 0 and (c.get("buyable", []) as Array).size() > 0
		var label := I18n.t("Tamamdır") if done else (I18n.t("Al") if can else "—")
		var sub := I18n.t("{a} / {b} hökmdar", {"a": have, "b": total}) + ("  ·  " + _num(cost) + " QUT" if can else "")
		g.add_child(_free_row("lp_i_collection", _civ_name(civ), sub, float(have) / maxf(1.0, float(total)), label, can, func(): _ask_collection(c), "Collection_" + civ))
	_content.add_child(g)


# ---------- Qut al (mock-up 9) ----------


func _tab_qut() -> void:
	var packs: Array = Store.data.get("qut", {}).get("packs", [])
	var g := _grid(3 if _wide else 2, 18)
	for i in packs.size():
		var p: Dictionary = packs[i]
		var card := _card(Color.WHITE, 16.0)
		card.name = "Pack_" + String(p.id)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := _v(8)
		var tag := ""
		var tag_col := Color("8e2a1e")
		if bool(p.get("best", false)):
			tag = I18n.t("Ən sərfəli")
			tag_col = Color("2c6e6a")
		elif bool(p.get("popular", false)):
			tag = I18n.t("Ən populyar")
		var rib := PanelContainer.new()
		rib.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := UiKit.box(tag_col, 4, Color("d9b061"), 2)
		sb.content_margin_left = 14 * _u
		sb.content_margin_right = 14 * _u
		sb.content_margin_top = 2 * _u
		sb.content_margin_bottom = 2 * _u
		rib.add_theme_stylebox_override("panel", sb)
		rib.add_child(_tc(I18n.upper(tag) if tag != "" else " ", 13.0, CREAM))
		if tag == "":
			rib.self_modulate.a = 0.0
		else:
			rib.name = "Popular_" + String(p.id)
		v.add_child(rib)
		var amount := _tc(_num(int(p.qut)) + " QUT", 24.0, CREAM)
		v.add_child(amount)
		if int(p.get("bonus", 0)) > 0:
			v.add_child(_tc(I18n.t("+{n} bonus", {"n": _num(int(p.bonus))}), 14.0, TURQ))
		v.add_child(_img("lp_pack%d" % mini(i, 5), Vector2(200, 130 if _wide else 140)))
		var b := _gold(Store.qut_price_text(p), func(): Store.buy(p), 50.0)
		b.name = "Buy_" + String(p.id)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size.x = 170.0 * _u
		v.add_child(b)
		card.add_child(v)
		g.add_child(card)
	_content.add_child(g)
	_content.add_child(_foot(I18n.t("Ödəniş Google Play və ya itch.io vasitəsilə")))


# ---------- Pulsuz (mock-up 10) ----------


## A card of the free tab: the picture, the title, the line under it, the bar, the count, the button
func _free_row(pic: String, title: String, sub: String, frac: float, button: String, can: bool, cb: Callable, id: String, count := "", always := false, segments := 0) -> Control:
	var card := _card(Color.WHITE, 18.0)
	card.name = id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := _h(14)
	row.add_child(_img(pic, Vector2(96, 96)))
	var v := _v(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_t(I18n.upper(title), 21.0, CREAM))
	if sub != "":
		var s := _t(sub, 14.0, SOFT, true)
		s.name = "Sub"
		v.add_child(s)
	var br := _h(10)
	var bar := _bar(frac, 16.0, segments)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	br.add_child(bar)
	if button != "":
		var b: Button
		if can:
			b = _gold(button, cb, 46.0)
		else:
			b = _wood(button, func():
				if always:
					cb.call()
				elif not Net.logged_in():
					Store.login_required.emit(), 44.0)
		b.name = "Take"
		b.custom_minimum_size.x = 130.0 * _u
		br.add_child(b)
	v.add_child(br)
	if count != "":
		v.add_child(_t(count, 13.0, SOFT))
	row.add_child(v)
	card.add_child(row)
	return card


## The coupon field: type a code from a post, get its Qut (the server checks it, once per account)
func _promo_card() -> Control:
	var card := _card(Color.WHITE, 18.0)
	card.name = "PromoRow"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := _h(14)
	row.add_child(_img("lp_i_key", Vector2(96, 96)))
	var v := _v(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_t(I18n.upper(I18n.t("Kupon kodu")), 21.0, CREAM))
	v.add_child(_t(I18n.t("Sosial şəbəkələrdə paylaşılan kodu yaz, Qut qazan"), 14.0, SOFT, true))
	var h := _h(10)
	var e := LineEdit.new()
	e.name = "PromoEdit"
	e.placeholder_text = I18n.t("Kodu yaz…")
	e.max_length = 32
	e.custom_minimum_size = Vector2(0, 46.0 * _u)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.virtual_keyboard_enabled = true
	e.set("virtual_keyboard_show_on_focus", true)
	e.add_theme_font_size_override("font_size", int(17 * _u))
	e.add_theme_color_override("font_color", CREAM)
	e.add_theme_color_override("font_placeholder_color", Color(SOFT, 0.6))
	for st in ["normal", "focus", "read_only"]:
		e.add_theme_stylebox_override(st, Yurt.field_box(14))
	e.text_changed.connect(func(t: String):
		var up := _promo_up(t)
		if up != t:
			var col := e.caret_column
			e.text = up
			e.caret_column = col)
	h.add_child(e)
	var b := _gold(I18n.t("Təsdiqlə"), func(): _redeem_promo(e), 46.0)
	b.name = "PromoGo"
	b.custom_minimum_size.x = 130.0 * _u
	h.add_child(b)
	e.text_submitted.connect(func(_t): _redeem_promo(e))
	v.add_child(h)
	row.add_child(v)
	card.add_child(row)
	return card


var _promo_busy := false


## A code in capitals; a Turkish keyboard's "İ" and "ı" become the plain I the codes use
static func _promo_up(t: String) -> String:
	return t.replace("İ", "I").replace("ı", "I").to_upper()


func _redeem_promo(e: LineEdit) -> void:
	var code := _promo_up(e.text.strip_edges())
	if code == "":
		_say(I18n.t("Kupon kodunu yaz"))
		return
	if _promo_busy:
		return
	_promo_busy = true
	var r: Dictionary = await Store.wallet_act("promo", {"code": code})
	_promo_busy = false
	if not r.ok:
		_say(r.error)
		return
	if is_instance_valid(e):
		e.text = ""
	_say(I18n.t("Kupon qəbul olundu: +{q} Qut", {"q": int(r.result.get("qut", 0))}))


func _tab_free() -> void:
	var w: Dictionary = Store.wallet
	var g := _grid(2 if _wide else 1, 14)
	_content.add_child(g)
	# a promo code (from Instagram and the like): its Qut, once per account; first, so it is found
	g.add_child(_promo_card())
	# a video: +10 Qut (phone apps only: the PC and itch.io builds have no ads)
	var v: Dictionary = w.get("video", {}) if w.get("video") is Dictionary else {}
	var vn := int(v.get("n", 0))
	var vmax := int(v.get("perDay", 10))
	if Layout.has_ads():
		g.add_child(_free_row("lp_f_video", I18n.t("Video izlə"), I18n.t("+{q} Qut · Bu gün {a} / {b}", {"q": int(v.get("qut", 10)), "a": vn, "b": vmax}), float(vn) / maxf(1.0, float(vmax)), I18n.t("İzlə"), false, _watch_video, "VideoRow", "%d / %d" % [vn, vmax], true))
	# the starter gift: once per account
	var starter = w.get("starter")
	if starter is Dictionary and bool(starter.get("available", false)):
		g.add_child(_free_row("lp_chest_standard", I18n.t("Başlanğıc hədiyyəsi"), I18n.t("Pulsuz Standart sandıq"), 1.0, I18n.t("Götür"), true, _claim_starter, "StarterFree", "1 / 1"))
	# the daily chain: today's gift, the week's seven days
	var st: Dictionary = w.get("streak", {}) if w.get("streak") is Dictionary else {}
	var up: Array = st.get("upcoming", [])
	var today := Net.logged_in() and not st.is_empty() and not bool(st.get("claimedToday", true))
	var day := int(st.get("next", 1))
	var gift := _gift_text(up[0]) if not up.is_empty() else ""
	var in_week := posmod(int(st.get("count", 0)), 7)
	var sub := I18n.t("Bu günün mükafatı: {g} · {n}-ci gün", {"g": gift, "n": day}) if today else I18n.t("Zəncir: {n} gün ard-arda · 365 günə qədər", {"n": int(st.get("count", 0))})
	var daily := _free_row("lp_f_daily", I18n.t("Gündəlik zəncir"), sub, float(in_week) / 7.0, I18n.t("Götür") if today else I18n.t("Bax"), today, func(): _claim_daily(true, false), "DailyRow", "%d / 7" % in_week, false, 7)
	if not today:
		var tb: Button = daily.find_child("Take", true, false)
		for c in tb.pressed.get_connections():
			tb.pressed.disconnect(c.callable)
		tb.pressed.connect(UiKit._click)
		tb.pressed.connect(func(): StreakScreen.return_to_scene = "store"; App.go("streak"))
	g.add_child(daily)
	if int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false)):
		var cost := int(st.get("restoreCost", 0))
		var bv := _v(8)
		bv.add_child(_tc(I18n.t("Zəncir qırıldı: {m} gün buraxdın. Bərpa etsən, {n} günlük zəncir davam edir.", {"m": int(st.missed), "n": int(st.count)}), 15.0, RED, true))
		var bh := _h(12)
		bh.alignment = BoxContainer.ALIGNMENT_CENTER
		var keep := _gold(I18n.t("Bərpa et") + " · " + _num(cost) + " QUT", func(): _restore_streak(cost), 46.0)
		keep.name = "RestoreStreak"
		bh.add_child(keep)
		var again := _wood(I18n.t("Yenidən başla"), func(): _claim_daily(true, true), 46.0)
		again.name = "RestartStreak"
		bh.add_child(again)
		bv.add_child(bh)
		_content.add_child(bv)
	# online games
	var on: Dictionary = w.get("online", {}) if w.get("online") is Dictionary else {}
	var onn := int(on.get("n", 0))
	# perDay 0 = no daily cap (only 3 paid games a day against the same rival)
	var onmax := int(on.get("perDay", 0))
	var won := {"w": int(on.get("win", 25)), "l": int(on.get("loss", 5)), "a": onn, "b": onmax}
	var onsub := I18n.t("Qələbə +{w} Qut, məğlubiyyət +{l} Qut · Bu gün {a} / {b}", won) if onmax > 0 else I18n.t("Qələbə +{w} Qut, məğlubiyyət +{l} Qut", won)
	var oncount := I18n.t("{a} / {b} oyun", won) if onmax > 0 else I18n.t("Bu gün: {n} oyun", {"n": onn})
	g.add_child(_free_row("lp_f_online", I18n.t("Onlayn oyna"), onsub, float(onn) / maxf(1.0, float(onmax)) if onmax > 0 else 0.0, I18n.t("Oyna"), true, func(): App.go("online"), "OnlineRow", oncount))
	# the week's leaderboard
	var lb: Dictionary = w.get("leaderboard", {}) if w.get("leaderboard") is Dictionary else {}
	g.add_child(_free_row("lp_f_trophy", I18n.t("Həftəlik liderlik"), I18n.t("{p} xal · {g} oyun", {"p": int(lb.get("pts", 0)), "g": int(lb.get("games", 0))}) + " · " + _week_left_text(), 0.0, I18n.t("Bax"), true, func(): LeaderboardScreen.return_to_scene = "store"; App.go("leaderboard"), "LeaderboardRow"))
	# the level and the day's missions
	var level := int(w.get("level", 1))
	var pending := int(w.get("levelPending", 0))
	var lt := I18n.t("Səviyyə artımı (Lv. {a} → {b}): +{q} Qut", {"a": level, "b": level + 1, "q": int(w.get("levelReward", 50))})
	if pending > 0:
		lt = I18n.t("Səviyyə {n} mükafatı: +{q} Qut", {"n": level - pending + 1, "q": int(w.get("levelReward", 50))})
	g.add_child(_free_row("st_badge", I18n.t("Səviyyə {n}", {"n": level}), lt, float(w.get("xpIn", 0)) / maxf(1.0, float(w.get("xpNeed", 100))), I18n.t("Al"), pending > 0, func(): _claim("level", {}), "LevelRow", "XP: %s / %s" % [_num(int(w.get("xpIn", 0))), _num(int(w.get("xpNeed", 100)))]))
	for m in w.get("missions", []):
		var mid := String(m.id)
		var can := not bool(m.claimed) and int(m.progress) >= int(m.target)
		g.add_child(_free_row("lp_i_swords", I18n.t("Günlük tapşırıq"), "%s (+%d Qut)" % [I18n.t(String(m.text)), int(m.qut)], float(m.progress) / maxf(1.0, float(m.target)), I18n.t("Alındı") if bool(m.claimed) else I18n.t("Al"), can, func(): _claim("mission", {"id": mid}), "Mission_" + mid, "%d / %d" % [int(m.progress), int(m.target)]))
	g.add_child(_free_row("st_coin", I18n.t("Qut tarixçəsi"), I18n.t("Qut tarixçəsi: hər qazanc və xərc"), 0.0, I18n.t("Bax"), Net.logged_in(), func(): LedgerScreen.return_to_scene = "store"; App.go("ledger"), "LedgerRow"))
	if not Net.logged_in():
		_content.add_child(_tc(I18n.t("Mükafatları almaq üçün hesaba daxil ol"), 17.0, LABEL_GOLD, true))
	_content.add_child(_foot(I18n.t("Pulsuz mükafatlar hər gün Bakı vaxtı ilə 00:00-da yenilənir")))


# ---------- the roster ----------


const RARITIES := ["standard", "rare", "epic", "legendary"]
const RARITY_NAMES := ["Standart", "Nadir", "Epik", "Əfsanəvi"]


func _ruler(id: String) -> Dictionary:
	return Data.roster.get(id, {})


func _rar_i(r: Dictionary) -> int:
	return maxi(0, RARITIES.find(String(r.get("rarity", "standard"))))


## The ruler's name in the player's language: an old ruler by the translated list, a new one as the catalogue writes it
func _rname(r: Dictionary) -> String:
	var leg = r.get("legacy")
	if leg is String and Data.rulers.has(String(r.civId)):
		var names: Array = Data.rulers[r.civId].get(I18n.lang, Data.rulers[r.civId].az)
		var lvl := int(String(leg).split(":")[1])
		if lvl >= 1 and lvl <= names.size():
			return String(names[lvl - 1])
	return I18n.roster_name(String(r.get("id", "")), String(r.get("name", "")))


func _civ_name(civ: String) -> String:
	return I18n.civ_short(civ) if Data.civs.has(civ) else I18n.t("Qüds")


func _portrait(r: Dictionary) -> Texture2D:
	var p = r.get("portrait")
	if p is String:
		var kp := "res://art/kings/%s.webp" % p
		if ResourceLoader.exists(kp):
			return load(kp)
	return null


## A square portrait, or a big "?" where the catalogue has none yet
func _portrait_at(parent: Control, r: Dictionary, rect: Rect2) -> void:
	var pic := RulerSheet.picture(_portrait(r), rect.size.x)
	pic.position = rect.position
	pic.size = rect.size
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)


func _unit_line(r: Dictionary) -> String:
	var ut := String(r.get("unitType", ""))
	var b: Dictionary = Data.units.base.get(ut, {})
	var name := I18n.unit_name(ut) if ut != "" else String(r.get("unique", {}).get("name", ""))
	if b.is_empty():
		return name
	var stats := I18n.t("Can {hp} · Hücum {a} · Müdafiə {d} · Gediş {m}", {"hp": int(b.hp), "a": int(b.attack), "d": int(b.defense), "m": int(b.move)})
	if int(b.get("range", 1)) > 1:
		stats += " · " + I18n.t("Məsafə {r}", {"r": int(b.range)})
	return name + " — " + stats


## On sale: it has its own soldier, its state is on the map, and the state's sale is not paused
func _on_sale(r: Dictionary) -> bool:
	return r.has("unitType") and Data.civs.has(String(r.civId)) and not Store.sale_hold().has(String(r.civId))


## Sold on its own for Qut: only the rarities in shop.directSale (Epic, Legendary); Standard and Rare come from crates
func _direct(r: Dictionary) -> bool:
	return _on_sale(r) and (Store.data.get("shop", {}).get("directSale", RARITIES) as Array).has(String(r.get("rarity", "")))


## The ruler's Qut price (src/game/roster.ts priceOf): the week's sale price when it is one of the week's rulers
func _price(id: String) -> int:
	for x in _rot().get("rulers", []):
		if String(x.id) == id:
			return int(x.price)
	var shop: Dictionary = Store.data.get("shop", {})
	var r := _ruler(id)
	var rar := String(r.get("rarity", "standard"))
	var rp: Dictionary = shop.get("rulerPrice", {})
	if not rp.get(rar) is Dictionary:
		return int(rp.get(rar, 0))
	# Epic and Legendary: by fame tier (1 expensive, 2 medium, 3 or not listed cheap)
	var tiers: Dictionary = shop.get("legendaryTiers" if rar == "legendary" else "epicTiers", {})
	var tier := str(int(tiers.get(id, 3)))
	var prices: Dictionary = rp.get(rar)
	return int(prices.get(tier, prices.get("3", 0)))


func _dup_qut() -> Dictionary:
	var c = Store.wallet.get("chests")
	if c is Dictionary and c.get("duplicateQut") is Dictionary:
		return c.duplicateQut
	return Store.data.get("shop", {}).get("duplicateQut", {"standard": 250, "rare": 600, "epic": 1500, "legendary": 3000})


# ---------- Sandıqlar ----------


func _chests() -> Array:
	var w: Dictionary = Store.wallet
	if w.get("chests") is Dictionary:
		return w.chests.get("list", [])
	return Store.data.get("qut", {}).get("chests", [])


func _chest(id: String) -> Dictionary:
	for c in _chests():
		if String(c.id) == id:
			return c
	return _chests()[0] if not _chests().is_empty() else {}


func _chest_blocker() -> String:
	var c = Store.wallet.get("chests")
	if c is Dictionary and String(c.get("blocker", "")) != "":
		return I18n.t(String(c.blocker), {"age": int(c.get("minAge", 18))})
	return ""


const CHEST_NAMES := {"standard": "Standart sandıq", "rare": "Nadir sandıq", "epic": "Epik sandıq", "legendary": "Əfsanəvi sandıq"}


func _ask_chest(id: String) -> void:
	if not Net.logged_in():
		Store.login_required.emit()
		return
	var why := _chest_blocker()
	if why != "":
		_say(why)
		return
	var c := _chest(id)
	if Store.qut() < int(c.get("cost", 0)):
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(int(c.cost))}))
		set_tab("qut")
		return
	_confirm(I18n.t("{chest} açılsın? {n} Qut xərclənəcək.", {"chest": I18n.t(CHEST_NAMES.get(id, id)), "n": _num(int(c.cost))}), I18n.t("Aç"), func():
		var r: Dictionary = await Store.wallet_act("/api/shop/crate", {"id": id})
		if not r.ok:
			_say(r.error)
			return
		_show_drops(I18n.t("Sandıq açıldı!"), r.result.get("drops", []), id))


## This opening's chances: they change with every opening, so they are shown before each one
func _weekly_odds_line(wk) -> String:
	var o = wk.get("odds") if wk is Dictionary else null
	if not o is Dictionary:
		return I18n.t("Epik şansı: {p}%", {"p": "%.1f" % (float(wk.get("epicChance", 0.0)) * 100.0 if wk is Dictionary else 0.0)})
	return I18n.t("Bu açılışda: Standart {s}% · Nadir {r}% · Epik {e}% · Əfsanəvi {l}%", {"s": "%.1f" % (float(o.get("standard", 0)) * 100.0), "r": "%.1f" % (float(o.get("rare", 0)) * 100.0), "e": "%.1f" % (float(o.get("epic", 0)) * 100.0), "l": "%.1f" % (float(o.get("legendary", 0)) * 100.0)})


func _ask_weekly() -> void:
	if not Net.logged_in():
		Store.login_required.emit()
		return
	var why := _chest_blocker()
	if why != "":
		_say(why)
		return
	var wk = Store.wallet.get("weekly")
	var cost := int(wk.get("cost", 1000)) if wk is Dictionary else 1000
	if Store.qut() < cost:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(cost)}))
		set_tab("qut")
		return
	_confirm(I18n.t("Həftəlik sandıq açılsın? {n} Qut xərclənəcək.", {"n": _num(cost)}) + "\n" + _weekly_odds_line(wk), I18n.t("Aç"), func():
		var r: Dictionary = await Store.wallet_act("/api/shop/weekly", {})
		if not r.ok:
			_say(r.error)
			return
		var drop = r.result.get("drop")
		_show_drops(I18n.t("Sandıq açıldı!"), [drop] if drop is Dictionary else [], "weekly"))


func _claim_starter() -> void:
	var r: Dictionary = await Store.wallet_act("starter", {})
	if not r.ok:
		_say(r.error)
		return
	_show_drops(I18n.t("İlk hökmdarın!"), r.result.get("drops", []), "starter")


# ---------- Qut al ----------


func _rot() -> Dictionary:
	var r = Store.wallet.get("rotation")
	return r if r is Dictionary else _rotation


func _time_left_text() -> String:
	var ends := float(_rot().get("ends", 0)) / 1000.0
	var left := maxi(0, int(ends - Time.get_unix_time_from_system()))
	var days := left / 86400
	var hours := (left % 86400) / 3600
	if days > 0:
		return I18n.t("Qalan vaxt: {d} gün {h} saat", {"d": days, "h": hours})
	return I18n.t("Qalan vaxt: {h} saat {m} dəqiqə", {"h": hours, "m": (left % 3600) / 60})


func _roster_ids() -> Array:
	var out := []
	for id in Data.roster:
		var r: Dictionary = Data.roster[id]
		var mine := Store.owns_ruler(id)
		if not mine and not _on_sale(r):
			continue
		match roster_filter:
			"mine":
				if not mine:
					continue
			"standard", "rare", "epic", "legendary":
				if String(r.rarity) != roster_filter:
					continue
		out.append(id)
	return out


## One ruler: the portrait (or "?"), the state, the rarity, the 11th soldier, the price
func _ruler_sheet(id: String) -> void:
	var r := _ruler(id)
	if r.is_empty():
		return
	var ri := _rar_i(r)
	var o := _overlay()
	var h := 520.0
	var at := _modal_panel(o, h)
	var pic := Control.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.position = at + Vector2(40, 46) * _u
	pic.size = Vector2(180, 180) * _u
	o.add_child(pic)
	_portrait_at(pic, r, Rect2(Vector2.ZERO, pic.size))
	var lines := [[_rname(r), 26.0, LABEL_GOLD], [_civ_name(String(r.civId)), 17.0, CREAM], [I18n.upper(I18n.t(RARITY_NAMES[ri])), 16.0, RARITY_COLORS[ri]]]
	var ly := 70.0
	for ln in lines:
		var l := Home.outlined(String(ln[0]), float(ln[1]) * _u, ln[2], 400.0 * _u, 2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.position = at + Vector2(244 * _u, ly * _u - l.size.y / 2.0)
		o.add_child(l)
		ly += 46.0
	var u: Dictionary = r.get("unique", {})
	var t1 := Home.outlined(I18n.t("11-ci birlik:") + " " + I18n.unit_name(String(r.get("unitType", ""))) + (" (" + String(u.get("role", "")) + ")" if I18n.lang == "az" and String(u.get("role", "")) != "" else ""), 17.0 * _u, CREAM, 600.0 * _u, 2)
	t1.position = at + Vector2(338 * _u - t1.size.x / 2.0, 270 * _u)
	o.add_child(t1)
	var t2 := Home.outlined(_unit_line(r).get_slice(" — ", 1), 15.0 * _u, SOFT, 600.0 * _u, 2)
	t2.position = at + Vector2(338 * _u - t2.size.x / 2.0, 330 * _u)
	o.add_child(t2)
	var mine := Store.owns_ruler(id)
	var note := I18n.t("Bu hökmdar səndədir: oyuna başlayanda onu seç.") if mine else (I18n.t("Qiymət: {n} Qut", {"n": _num(_price(id))}) if _direct(r) else (I18n.t("Bu hökmdar yalnız sandıqdan çıxır") if _on_sale(r) else I18n.t("Bu hökmdar hələ satışda deyil")))
	var t3 := Home.outlined(note, 17.0 * _u, TURQ if mine else LABEL_GOLD, 600.0 * _u, 2)
	t3.position = at + Vector2(338 * _u - t3.size.x / 2.0, 384 * _u)
	o.add_child(t3)
	var close := _picture_button(o, "on_join", Rect2(at + Vector2(110, h - 90) * _u, Vector2(180, 56) * _u), _close_modal)
	close.name = "Close"
	close.add_to_group(UiKit.BACK_CLOSES)
	_label_on(close, I18n.upper(I18n.t("Bağla")), Vector2(close.get_meta("tex_w", 140.0) / 2.0, close.get_meta("tex_h", 56.0) / 2.0), 18, CREAM, 120)
	if not mine and _direct(r):
		var buy := _picture_button(o, "on_gold", Rect2(at + Vector2(356, h - 94) * _u, Vector2(210, 64) * _u), func():
			_close_modal()
			_ask_ruler(id))
		buy.name = "BuyRuler"
		_label_on(buy, I18n.upper(I18n.t("Al")) + " · " + _num(_price(id)), Vector2(105, 32), 20, CREAM, 180)


func _ask_ruler(id: String) -> void:
	var r := _ruler(id)
	if Store.owns_ruler(id):
		_ruler_sheet(id)
		return
	if not _on_sale(r):
		_say(I18n.t("Bu hökmdar hələ satışda deyil"))
		return
	if not _direct(r):
		_say(I18n.t("Bu hökmdar yalnız sandıqdan çıxır"))
		set_tab("chests")
		return
	if not Net.logged_in():
		Store.login_required.emit()
		return
	var price := _price(id)
	if Store.qut() < price:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(price)}))
		set_tab("qut")
		return
	_confirm(I18n.t("{name} ({civ}) alınsın? {n} Qut xərclənəcək.", {"name": _rname(r), "civ": _civ_name(String(r.civId)), "n": _num(price)}), I18n.t("Al"), func():
		var res: Dictionary = await Store.wallet_act("/api/shop/ruler", {"rulerId": id})
		if not res.ok:
			_say(res.error)
			return
		_show_drops(I18n.t("Hökmdar səndədir!"), [{"rulerId": id, "civId": String(r.civId), "rarity": String(r.rarity)}]))


func _load_collections() -> void:
	if not Net.logged_in():
		return
	var r: Dictionary = await Net.call_api("GET", "/api/collections")
	if r.ok and r.data is Array and is_inside_tree():
		_collections = r.data
		if tab == "kings" and kings_mode == "collections":
			_rebuild()


func _ask_collection(c: Dictionary) -> void:
	var cost := int(c.cost)
	if Store.qut() < cost:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(cost)}))
		set_tab("qut")
		return
	var n := (c.get("buyable", []) as Array).size()
	_confirm(I18n.t("{civ}: çatmayan {k} Epik və Əfsanəvi hökmdar alınsın? {n} Qut.", {"civ": _civ_name(String(c.civId)), "k": n, "n": _num(cost)}), I18n.t("Al"), func():
		var r: Dictionary = await Store.wallet_act("/api/collections/%s/complete" % String(c.civId), {"cost": cost})
		if not r.ok:
			_say(r.error)
			return
		var drops := []
		for id in r.result.get("rulers", []):
			var rr := _ruler(String(id))
			drops.append({"rulerId": String(id), "civId": String(rr.get("civId", "")), "rarity": String(rr.get("rarity", "standard"))})
		_load_collections()
		_show_drops(I18n.t("Kolleksiya tamamlandı!"), drops))


func _to_rulers() -> void:
	RulerStore.return_to_scene = "store"
	App.go("rulers")


# ---------- Pulsuz ----------


func _gift_text(g: Dictionary) -> String:
	if g.has("chest"):
		return I18n.t(CHEST_NAMES.get(String(g.chest), String(g.chest)))
	return "+%d Qut" % int(g.get("qut", 0))


func _claim_daily(today: bool, restart: bool) -> void:
	if not Net.logged_in():
		Store.login_required.emit()
		return
	if not today:
		return
	var st: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	if not restart and int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false)):
		_say(I18n.t("Zəncir qırılıb: əvvəl bərpa et və ya yenidən başla"))
		return
	var go := func():
		var r: Dictionary = await Store.wallet_act("daily", {"restart": true} if restart else {})
		if not r.ok:
			_say(r.error)
			return
		var drops: Array = r.result.get("drops", [])
		if not drops.is_empty():
			_show_drops(I18n.t("Gün {n}: sandıq hədiyyə!", {"n": int(r.result.day)}), drops)
		else:
			_say(I18n.t("Gün {n}: +{q} Qut", {"n": int(r.result.get("day", 1)), "q": int(r.result.get("qut", 0))}))
	if restart:
		_confirm(I18n.t("Zəncir sıfırdan başlasın? {n} günlük zəncir itəcək.", {"n": int(st.get("count", 0))}), I18n.t("Yenidən başla"), go)
	else:
		go.call()


func _restore_streak(cost: int) -> void:
	if Store.qut() < cost:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(cost)}))
		set_tab("qut")
		return
	_confirm(I18n.t("Zəncir bərpa olunsun? {n} Qut xərclənəcək.", {"n": _num(cost)}), I18n.t("Bərpa et"), func():
		var r: Dictionary = await Store.wallet_act("streak/restore", {"cost": cost})
		if not r.ok:
			_say(r.error)
			return
		_say(I18n.t("Zəncir bərpa olundu: {n} gün", {"n": int(r.result.get("count", 0))})))


## A rewarded video pays only when the ad network tells the server it was watched to its end
## (/api/ads/ssv). The ad player is the Ads autoload (scripts/ads.gd, Google AdMob); a build without it
## (PC, the debug APK) says so instead of pretending.
func _watch_video() -> void:
	if not Layout.has_ads():
		return
	if not Net.logged_in():
		Store.login_required.emit()
		return
	var ads := get_node_or_null("/root/Ads")
	if ads != null and ads.has_method("show_rewarded"):
		# the privacy policy's promise: non-personalised, restricted processing, under-age tag (store.json qut.video.adRequest)
		ads.show_rewarded(Store.data.get("qut", {}).get("video", {}).get("adRequest", {"npa": 1, "rdp": 1, "tagForUnderAgeOfConsent": true}))
		return
	_say(I18n.t("Video reklamlar bu versiyada hələ yoxdur"))


func _claim(path: String, body: Dictionary) -> void:
	var r: Dictionary = await Store.wallet_act(path, body)
	if not r.ok:
		_say(r.error)
		return
	_say(I18n.t("+{q} Qut", {"q": int(r.result.get("qut", 0))}))


## The week's standings: the top players, your place, the prizes
func _leaderboard() -> void:
	var o := _list_modal(I18n.t("Həftənin liderləri"))
	var r: Dictionary = await Net.call_api("GET", "/api/leaderboard")
	if not is_instance_valid(o):
		return
	var lines: Array = []
	if not r.ok or not (r.data is Dictionary):
		lines.append(I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et."))
	else:
		var d: Dictionary = r.data
		if d.get("me") != null:
			lines.append([I18n.t("Sənin yerin: {n}", {"n": int(d.me)}), LABEL_GOLD])
		for x in d.get("rows", []):
			var prize := _prize(d, int(x.rank), int(x.games))
			lines.append(["%d. %s — %s%s" % [int(x.rank), String(x.name), I18n.t("{p} xal · {w}/{g} qələbə", {"p": int(x.pts), "w": int(x.wins), "g": int(x.games)}), "  ·  +%s Qut" % _num(prize) if prize > 0 else ""], TURQ if x.get("me") else CREAM])
		if (d.get("rows", []) as Array).is_empty():
			lines.append(I18n.t("Bu həftə hələ heç kim oynamayıb"))
		lines.append(["", CREAM])
		lines.append([I18n.t("Həftənin sonunda mükafatlar:"), LABEL_GOLD])
		for p in d.get("rewards", []):
			var place := "%d" % int(p.from) if int(p.from) == int(p.to) else "%d–%d" % [int(p.from), int(p.to)]
			lines.append(I18n.t("{place}-ci yer: {n} Qut", {"place": place, "n": _num(int(p.qut))}))
		var part = d.get("participation")
		if part is Dictionary:
			lines.append(I18n.t("Ən az {g} oyun oynayan hər kəs: {n} Qut", {"g": int(part.minGames), "n": int(part.qut)}))
	_fill_list(o, lines)


## The Qut a place pays at the week's end (wallet.ts leaderboardPrize): the place's prize, else the participation one
func _prize(d: Dictionary, rank: int, games: int) -> int:
	for p in d.get("rewards", []):
		if rank >= int(p.from) and rank <= int(p.to):
			return int(p.qut)
	var part = d.get("participation")
	return int(part.qut) if part is Dictionary and games >= int(part.minGames) else 0


## The account's Qut history, newest first (GET /api/wallet/ledger)
func _ledger() -> void:
	var o := _list_modal(I18n.t("Qut tarixçəsi"))
	var r: Dictionary = await Net.call_api("GET", "/api/wallet/ledger?limit=100")
	if not is_instance_valid(o):
		return
	var lines: Array = []
	if not r.ok or not (r.data is Dictionary):
		lines.append(I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et."))
	else:
		for x in r.data.get("rows", []):
			var when := Time.get_datetime_string_from_unix_time(int(float(x.at) / 1000.0 + 4 * 3600), true).substr(0, 16)
			var delta := int(x.delta)
			if delta == 0:
				continue
			lines.append(["%s   %s%s Qut   %s" % [when, "+" if delta > 0 else "", _num(delta), _ledger_kind(String(x.kind))], TURQ if delta > 0 else CREAM])
		if lines.is_empty():
			lines.append(I18n.t("Hələ heç nə yoxdur"))
	_fill_list(o, lines)


const LEDGER_KINDS := {"streak": "Günlük giriş", "video": "Video", "online": "Onlayn oyun", "leaderboard": "Liderlər cədvəli", "level": "Səviyyə", "mission": "Tapşırıq", "chest": "Sandıq", "weekly": "Həftəlik sandıq", "ruler": "Hökmdar", "collection": "Kolleksiya", "pack": "Qut paketi", "refund": "Geri qaytarma", "admin": "Hədiyyə", "starter": "Başlanğıc sandığı", "dup": "Dublikat"}


func _ledger_kind(kind: String) -> String:
	var head := kind.get_slice(":", 0)
	for k in LEDGER_KINDS:
		if head.begins_with(k):
			return I18n.t(LEDGER_KINDS[k])
	return head


func _list_modal(title: String) -> Control:
	var o := _overlay()
	var h := 900.0
	var at := _modal_panel(o, h)
	var t := Home.outlined(I18n.upper(title), 24.0 * _u, LABEL_GOLD, 600.0 * _u)
	t.position = at + Vector2(338 * _u - t.size.x / 2.0, 46 * _u - t.size.y / 2.0)
	o.add_child(t)
	var sc := ScrollContainer.new()
	sc.name = "List"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.position = at + Vector2(40, 86) * _u
	sc.size = Vector2(596, h - 200) * _u
	o.add_child(sc)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(580 * _u, 0)
	box.add_theme_constant_override("separation", int(6 * _u))
	sc.add_child(box)
	box.add_child(Home.outlined("⟳  " + I18n.t("Yüklənir…"), 16.0 * _u, SOFT, 580.0 * _u))
	var ok := _picture_button(o, "on_gold", Rect2(at + Vector2(233, h - 90) * _u, Vector2(210, 64) * _u), _close_modal)
	ok.name = "Done"
	_label_on(ok, I18n.upper(I18n.t("Oldu")), Vector2(105, 32), 23, CREAM, 160)
	return o


func _fill_list(o: Control, lines: Array) -> void:
	var box: VBoxContainer = o.get_node("List").get_child(0)
	for c in box.get_children():
		c.queue_free()
	for ln in lines:
		var text: String = ln[0] if ln is Array else String(ln)
		var color: Color = ln[1] if ln is Array else CREAM
		var l := Home.outlined(text, 15.0 * _u, color, 580.0 * _u, 2)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)


# ---------- dialogs ----------


func _overlay() -> Control:
	var o := Control.new()
	o.name = "Modal"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	add_child(o)
	_modal = o
	return o


func _close_modal() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null
	if _dirty:
		_dirty = false
		_build.call_deferred()


func _modal_panel(o: Control, h: float) -> Vector2:
	var vs := size if size.x > 0.0 else get_viewport_rect().size
	var top := vs.y / 2.0 - h * _u / 2.0
	var p := NinePatchRect.new()
	p.texture = UiKit.art("st_panel")
	for k in ["left", "right", "top", "bottom"]:
		p.set("patch_margin_" + k, 40)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.position = Vector2(_sx + 40 * _u, top)
	p.size = Vector2(676, h)
	p.scale = Vector2(_u, _u)
	o.add_child(p)
	return Vector2(_sx + 40 * _u, top)


func _confirm(text: String, ok_text: String, cb: Callable) -> void:
	var o := _overlay()
	var at := _modal_panel(o, 260.0)
	var l := Home.outlined(text, 21.0 * _u, CREAM, 580.0 * _u, 3)
	l.position = at + Vector2(338 * _u - l.size.x / 2.0, 92 * _u - l.size.y / 2.0)
	o.add_child(l)
	var ok := _picture_button(o, "on_gold", Rect2(at + Vector2(356, 166) * _u, Vector2(210, 64) * _u), func():
		_close_modal()
		cb.call())
	ok.name = "Confirm"
	_label_on(ok, I18n.upper(ok_text), Vector2(105, 32), 23, CREAM, 160)
	var no := _picture_button(o, "on_join", Rect2(at + Vector2(110, 170) * _u, Vector2(180, 56) * _u), _close_modal)
	no.name = "Cancel"
	no.add_to_group(UiKit.BACK_CLOSES)
	_label_on(no, I18n.upper(I18n.t("Ləğv et")), Vector2(no.get_meta("tex_w", 140.0) / 2.0, no.get_meta("tex_h", 56.0) / 2.0), 18, CREAM, 120)


## A new account's first ruler: offered once when the store opens and the starter crate is still closed
func _offer_starter() -> void:
	if _starter_offered or not is_inside_tree() or (_modal != null and is_instance_valid(_modal)):
		return
	var starter = Store.wallet.get("starter")
	if not (starter is Dictionary and bool(starter.get("available", false))):
		return
	_starter_offered = true
	_confirm(I18n.t("Başlanğıc sandığın hazırdır! Aç və ilk hökmdarınla oyna."), I18n.t("Aç"), _claim_starter)


func _say(text: String) -> void:
	if _toast == null or not is_instance_valid(_toast) or text == "":
		return
	var l := Home.outlined(text, 17.0 * _u, CREAM, _sw - 40.0 * _u, 2)
	_toast.text = l.text
	_toast.add_theme_font_size_override("font_size", l.get_theme_font_size("font_size"))
	_toast.size = l.size
	l.free()
	var vs := size if size.x > 0.0 else get_viewport_rect().size
	_toast.position = Vector2(vs.x / 2.0 - _toast.size.x / 2.0, vs.y - 150.0 * _u - _toast.size.y / 2.0)
	_toast.visible = true
	_toast_left = 3.5
	move_child(_toast, get_child_count() - 1)


# ---------- helpers ----------


## 1250 -> "1,250"
static func _num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## A label over a control, centred on `at` (in the pictures' pixels from the control's corner)
func _label_on(host: Control, text: String, at: Vector2, size_px: float, color: Color, width: float) -> void:
	var k := host.size.x / float(host.get_meta("tex_w", host.size.x / _u)) if host.has_meta("tex_w") else _u
	var l := Home.outlined(text, size_px * k, color, width * k)
	l.position = at * k - l.size / 2.0
	host.add_child(l)


func _picture(parent: Node, pic: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.art(pic)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	parent.add_child(t)
	return t


func _picture_tex(tex: Texture2D, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	_content.add_child(t)
	return t


## A picture that is a button: a little brighter under the mouse, darker while pressed
func _picture_button(parent: Node, pic: String, r: Rect2, cb: Callable) -> TextureButton:
	var b := TextureButton.new()
	if pic != "":
		b.texture_normal = UiKit.art(pic)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	if b.texture_normal != null:
		b.set_meta("tex_w", float(b.texture_normal.get_width()))
		b.set_meta("tex_h", float(b.texture_normal.get_height()))
	b.position = r.position
	b.size = r.size
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	Home._press_look(b, b)
	parent.add_child(b)
	return b


## An invisible button over a button that is part of a picture (the chest cards' gold buttons)
## A button of any size: the picture stretched over it and a label in the pictures' pixels (`r` is already on screen)
func _wide_button(parent: Node, pic: String, r: Rect2, text: String, size_px: float, cb: Callable, color := CREAM) -> Button:
	var b := _bare(parent, r, cb)
	var t := _picture(b, pic, Rect2(Vector2.ZERO, r.size))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Home.outlined(text, size_px * _u, color, r.size.x - 16.0 * _u)
	l.position = r.size / 2.0 - l.size / 2.0
	b.add_child(l)
	return b


func _bare(parent: Node, r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = r.position
	b.size = r.size
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _icon_in(b: Control, tex: Texture2D, part: float, at := Rect2()) -> void:
	if tex == null:
		return
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at.size != Vector2.ZERO:
		t.position = at.position
		t.size = at.size
	else:
		t.size = b.size * part
		t.position = (b.size - t.size) / 2.0
	b.add_child(t)



# ---------- a chest opens (mock-up 11) ----------


const OPENING := {"standard": "Standart sandıq açılır…", "rare": "Nadir sandıq açılır…", "epic": "Epik sandıq açılır…", "legendary": "Əfsanəvi sandıq açılır…", "weekly": "Həftəlik sandıq açılır…", "starter": "Başlanğıc sandığı açılır…"}


## The whole screen for an opening: the yurt behind, a column in the middle
func _stage() -> VBoxContainer:
	var o := _overlay()
	var vs := size if size.x > 0.0 else get_viewport_rect().size
	var bg := Yurt.picture(o, "lp_bg_pc" if _wide else "lp_bg", Rect2(Vector2.ZERO, vs))
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(0.85, 0.8, 0.76)
	var v := _v(18)
	v.name = "Stage"
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 20 * _u
	v.offset_right = -20 * _u
	v.offset_top = 30 * _u
	v.offset_bottom = -30 * _u
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	o.add_child(v)
	return v


## What came out. chest: the kind that was opened ("standard", "weekly", …): first the closed chest
## ("… açılır", tap to open), then the rulers; without it the rulers at once (a ruler bought, a collection)
func _show_drops(title: String, drops: Array, chest := "") -> void:
	if chest == "":
		_reveal(title, drops, chest)
		return
	var v := _stage()
	v.add_child(_plank(I18n.t(OPENING.get(chest, "Sandıq açılır…"))))
	var pic := _img("lp_weekly", Vector2(420, 330) if not _wide else Vector2(380, 290)) if chest == "weekly" else _chest_img(chest if chest in RARITIES else "standard", Vector2(420, 330) if not _wide else Vector2(380, 290))
	pic.name = "Chest"
	pic.pivot_offset = pic.custom_minimum_size / 2.0
	v.add_child(pic)
	var tap := _plate(30.0)
	tap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tap.add_child(_tc(I18n.t("Açılmaq üçün toxun…"), 22.0, CREAM))
	v.add_child(tap)
	# the chest breathes, a tap shakes it open
	var tw := pic.create_tween().set_loops()
	tw.tween_property(pic, "scale", Vector2(1.05, 1.05), 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pic, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	var opened := [false]
	var go := func():
		if opened[0]:
			return
		opened[0] = true
		tw.kill()
		var sh := pic.create_tween()
		for i in 4:
			sh.tween_property(pic, "rotation", 0.06 if i % 2 == 0 else -0.06, 0.06)
		sh.tween_property(pic, "rotation", 0.0, 0.05)
		sh.tween_property(pic, "modulate", Color(2.2, 2.0, 1.4, 0.0), 0.25)
		await sh.finished
		if is_instance_valid(v):
			_close_modal_now()
			_reveal(title, drops, chest)
	var hit := Button.new()
	hit.name = "TapToOpen"
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	hit.pressed.connect(go)
	v.get_parent().add_child(hit)


## Closes the dialog without building the page again (one dialog follows another)
func _close_modal_now() -> void:
	if _modal != null and is_instance_valid(_modal):
		_modal.queue_free()
	_modal = null


## "YENİ HÖKMDAR!": each ruler's card (portrait or "?", name, state, rarity); a duplicate says the Qut it paid;
## "Kolleksiyaya bax" and, after a chest, "Yenə aç" at the price of the chest just opened
func _reveal(title: String, drops: Array, chest: String) -> void:
	var v := _stage()
	var all_dup := not drops.is_empty() and drops.all(func(d): return bool(d.get("duplicate", false)))
	var head := title
	if chest != "" and not drops.is_empty():
		head = I18n.t("Təkrar hökmdar!") if all_dup else (I18n.t("Yeni hökmdar!") if drops.size() == 1 else I18n.t("Yeni hökmdarlar!"))
	v.add_child(_plank(head))
	if drops.is_empty():
		v.add_child(_tc(I18n.t("Hökmdar qalmadı"), 18.0, TURQ))
	var row := _h(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var big := drops.size() == 1
	for dr in drops:
		var r := _ruler(String(dr.get("rulerId", "")))
		var ri := maxi(0, RARITIES.find(String(dr.get("rarity", r.get("rarity", "standard")))))
		var card := _card(CHEST_TINT[ri], 16.0)
		card.name = "Drop_" + String(dr.get("rulerId", "")).replace(".", "_")
		var cv := _v(6)
		var sz := (300.0 if big else 150.0) if not _wide else (230.0 if big else 140.0)
		cv.add_child(_face(r, sz, false))
		var nm := _tc(I18n.upper(_rname(r)) if not r.is_empty() else "?", 24.0 if big else 16.0, CREAM)
		nm.custom_minimum_size.x = sz * _u
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(nm)
		cv.add_child(_tc(_civ_name(String(dr.get("civId", r.get("civId", "")))), 16.0 if big else 13.0, SOFT))
		var chip := _plate(14.0)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		chip.add_child(_tc(I18n.upper(I18n.t(RARITY_NAMES[ri])), 15.0, RARITY_COLORS[ri]))
		cv.add_child(chip)
		if bool(dr.get("duplicate", false)):
			var dup := _plate(12.0)
			dup.name = "Duplicate"
			dup.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var dv := _v(2)
			dv.add_child(_tc(I18n.upper(I18n.t("Təkrar hökmdar")) + ":", 13.0, SOFT))
			dv.add_child(_tc(I18n.t("+{n} Qut qaytarıldı", {"n": _num(int(dr.get("qut", 0)))}), 16.0, LABEL_GOLD))
			dup.add_child(dv)
			cv.add_child(dup)
		card.add_child(cv)
		row.add_child(card)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(row)
	scroll.add_child(center)
	scroll.custom_minimum_size.y = row.get_combined_minimum_size().y
	v.add_child(scroll)
	var btns := _h(16)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var coll := _wood(I18n.t("Kolleksiyaya bax"), func():
		_close_modal()
		CollectionScreen.return_to_scene = "store"
		App.go("collection"), 56.0)
	coll.name = "ToCollection"
	btns.add_child(coll)
	var cost := 0
	if chest in RARITIES:
		cost = int(_chest(chest).get("cost", 0))
	elif chest == "weekly":
		var wk = Store.wallet.get("weekly")
		cost = int(wk.get("cost", 1000)) if wk is Dictionary else 1000
	if cost > 0:
		var again := _gold(I18n.t("Yenə aç") + " (" + _num(cost) + " QUT)", func():
			_close_modal()
			if chest == "weekly":
				_ask_weekly()
			else:
				_ask_chest(chest), 56.0)
		again.name = "OpenAgain"
		btns.add_child(again)
	else:
		var ok := _gold(I18n.t("Oldu"), _close_modal, 56.0)
		ok.name = "Done"
		btns.add_child(ok)
	v.add_child(btns)
