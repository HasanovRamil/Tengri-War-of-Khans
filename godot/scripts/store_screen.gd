class_name StoreScreen
extends Control
## The store: the page of the new look (ui/tg.gd) with four tabs.
##   Sandıqlar: four crates for Qut (one roster ruler each, a duplicate pays Qut) with their odds, the starter
##              crate once per account, the week's crate (30 rulers, each once) on the red carpet
##   Qut al:    six Qut packs (Google Play consumables, itch.io sub-products)
##   Krallar:   the week's three Epic rulers, every ruler of the roster (filters, "?" where there is no
##              portrait yet, the ruler's 11th soldier) and every state's collection
##   Pulsuz:    the login chain (365 days, restore with Qut), level and missions, videos, online games,
##              the week's leaderboard and the Qut history
## The rules and the balance are on the server (src/game/wallet.ts); this screen shows Store.wallet and
## asks the server (Store.wallet_act).

const Tg := preload("res://scripts/ui/tg.gd")

static var return_to_scene := "home"
static var tab := "chests"
## Krallar: "rulers" (every ruler, a page at a time) or "collections" (every state's set)
static var kings_mode := "rulers"
static var roster_filter := "all"
static var roster_page := 0
const PAGE := 8

const Welcome := preload("res://scripts/ui/welcome.gd")
const ChestShow := preload("res://scripts/ui/chest_show.gd")

const CREAM := Tg.TEXT
const LABEL_GOLD := Tg.LIGHT_GOLD
const SOFT := Tg.MUTED
const TURQ := Tg.ONLINE
const RED := Color("ffa08c")
const TABS := [["chests", "Sandıqlar"], ["qut", "Qut al"], ["kings", "Hökmdarlar"], ["free", "Pulsuz"]]

var _built_for := Vector2.ZERO
var _wide := false
var _body: VBoxContainer
var _built_tab := ""
var _sx := 0.0
var _sw := 0.0
var _u := 1.0 ## a unit of the page (ui/tg.gd)
var _content: Control
var _modal: Control
var _dirty := false
var _timer_label: Label
var _toast: Label
var _toast_left := 0.0
var _rotation := {} ## the week's rulers for a signed-out visitor (GET /api/store/rotation)
var _collections: Array = [] ## every state's collection (GET /api/collections)
var _starter_offered := false
var _gift_qut := 0 ## what the starter gift paid where chests are closed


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
	_starter_offered = Welcome.active or Welcome.gift
	Store.wallet_changed.connect(_offer_starter)
	_build()
	if Welcome.active or Welcome.gift:
		_welcome()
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
		_timer_label.text = _week_left_text()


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


## The page (ui/tg.gd): the camp, "‹ Mağaza", the Qut pill, four tabs, the tab's page in a scroll, the four
## sections at the bottom. The week's chest is opened from the red carpet on the chests' page.
func _build() -> void:
	var parts := Tg.page(self, I18n.t("Mağaza"), _back, {"page": "store:" + tab, "section": 0,
		"tabs": TABS, "tab": "chests" if tab == "weekly" else tab, "on_tab": func(id: String): set_tab(id)})
	_timer_label = null
	_modal = null
	_built_for = size
	_built_tab = tab
	_u = parts.u
	_wide = parts.wide
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_sw = minf(vs.x, 390.0 * _u)
	_sx = (vs.x - _sw) / 2.0
	_body = parts.body
	_content = VBoxContainer.new()
	_content.name = "Page_" + tab
	_content.add_theme_constant_override("separation", int(8 * _u))
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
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
	_toast = Tg.words("", 17.0 * _u, Tg.TEXT, true, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_toast.name = "Toast"
	var tb := StyleBoxFlat.new()
	tb.bg_color = Tg.MENU
	tb.border_color = Tg.RIM
	tb.border_width_top = roundi(2.0 * _u)
	tb.set_content_margin_all(12.0 * _u)
	_toast.add_theme_stylebox_override("normal", tb)
	_toast.visible = false
	add_child(_toast)


# ---------- pieces ----------


func _t(text: String, px: float, color: Color, wrap := false, font := Tg.BOLD) -> Label:
	return Tg.words(text, px * _u, color, wrap, font)


func _tc(text: String, px: float, color: Color, wrap := false, font := Tg.BOLD) -> Label:
	return Tg.words(text, px * _u, color, wrap, font, HORIZONTAL_ALIGNMENT_CENTER)


## A title on one line, made smaller until it fits `width` units
func _title(text: String, px: float, width: float, align := HORIZONTAL_ALIGNMENT_CENTER, font := Tg.TITLE) -> Label:
	var f := UiKit.font(font)
	var fs := roundi(px * _u)
	while fs > 8 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width * _u:
		fs -= 1
	return Tg.words(text, fs, CREAM, false, font, align)


func _card(pad := 10.0) -> PanelContainer:
	return Tg.plate(Tg.PANEL, Vector2(pad, pad) * _u)


func _v(sep := 4.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 6.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## A percentage as the odds are written: 75, 4.5, 0.5
static func _pct(v: float) -> String:
	return "%d" % int(v) if is_equal_approx(v, round(v)) else "%.1f" % v


func _img(pic: String, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiKit.art(pic)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = sz * _u
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The gold button: the one main action of a page
func _gold(text: String, cb: Callable, h := 50.0, enabled := true) -> Button:
	return Tg.button(text, cb, true, _u, h, enabled)


## The turquoise button; pic: an icon before the words
func _teal(text: String, cb: Callable, h := 48.0, enabled := true, pic := "") -> Button:
	return Tg.button(text, cb, false, _u, h, enabled, pic)


## A button with a price: the coin and the number in the plain font
func _price_button(n: int, cb: Callable, h := 48.0, gold := false) -> Button:
	var b := Tg.button(_num(n), cb, gold, _u, h, true, "tg_i_coin", 19.0)
	b.add_theme_font_override("font", UiKit.font(Tg.HEAVY))
	return b


## A thin gold bar in a dark groove
func _bar(frac: float, h := 6.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h * _u)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Tg.TILE)
		c.draw_rect(Rect2(0, 0, c.size.x * clampf(frac, 0.0, 1.0), c.size.y), Tg.RIM))
	return c


## A ruler's picture (the ruler and the state's flag) on a turquoise ground; "?" where there is none yet
func _face(r: Dictionary, sz: float) -> PanelContainer:
	var frame := Tg.plate(Color("1f626a"), Vector2(2, 2) * _u)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := _portrait(r)
	if tex != null:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		t.custom_minimum_size = Vector2(sz - 4, sz - 4) * _u
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(t)
	else:
		var q := _tc("?", sz * 0.5, LABEL_GOLD, false, Tg.TITLE)
		q.custom_minimum_size = Vector2(sz - 4, sz - 4) * _u
		frame.add_child(q)
	Tg.fame_plate(frame, _rar_i(r), _u)
	return frame


## A row of cards that wraps: n per line, all as wide as each other
func _grid(n: int, sep := 8.0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = n
	g.add_theme_constant_override("h_separation", int(sep * _u))
	g.add_theme_constant_override("v_separation", int(sep * _u))
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## A quiet line at the page's foot
func _foot(text: String, id := "") -> Label:
	var l := _tc(text, 15.0, SOFT, true, Tg.BODY)
	if id != "":
		l.name = id
	return l


## A heading, a line under it
func _plank(text: String, sub := "") -> Control:
	var v := _v(1)
	v.add_child(_title(text, 25.0, 340.0))
	if sub != "":
		var s := _tc(sub, 16.0, LABEL_GOLD, false, Tg.HEAVY)
		s.name = "Sub"
		v.add_child(s)
	return v


# ---------- Sandıqlar ----------


func _tab_chests() -> void:
	var why := _chest_blocker()
	var text := why if why != "" else I18n.t("Hər sandıqdan bir hökmdar çıxır. Səndə olan çıxsa, onun yerinə Qut alırsan.")
	# with the whole collection a chest can only give back less Qut than it cost: say so first
	var missing := 0
	for rid in Data.roster:
		if not Store.owns_ruler(rid):
			missing += 1
	var all_mine := why == "" and missing == 0 and Data.roster.size() > 0
	if all_mine:
		text = I18n.t("Bütün hökmdarlar səndədir: sandıqdan yalnız Qut qayıdır, sandığın qiymətindən az.")
	var note := _tc(text, 15.0, RED if why != "" or all_mine else SOFT, true, Tg.BOLD if why != "" or all_mine else Tg.BODY)
	note.name = "ChestNote"
	if why != "" or all_mine:
		_content.add_child(note)
	var starter = Store.wallet.get("starter")
	if starter is Dictionary and bool(starter.get("available", false)):
		_content.add_child(_free_row("tg_chest_standard", I18n.t("Başlanğıc hədiyyəsi"), I18n.t("Pulsuz Standart sandıq"), -1.0, I18n.t("Götür"), true, _claim_starter, "StarterRow"))
	_content.add_child(_weekly_carpet())
	var list := _chests()
	var holder := _grid(4 if _wide else 2)
	_content.add_child(holder)
	for i in mini(4, list.size()):
		holder.add_child(_chest_card(list[i], why, all_mine))
	if why == "" and not all_mine:
		_content.add_child(note)
	var dup := _dup_qut()
	_content.add_child(_foot(I18n.t("Təkrar hökmdar düşsə Qut qaytarılır: {a} / {b} / {c} / {d}", {"a": _num(int(dup.get("standard", 250))), "b": _num(int(dup.get("rare", 600))), "c": _num(int(dup.get("epic", 1500))), "d": _num(int(dup.get("legendary", 3000)))})))
	_content.add_child(_foot(I18n.t("* Hökmdarlar güc baxımından bərabərdir: nadirlik yalnız şöhrətdir, üstünlük vermir.")))


## The week's chest on the red carpet: three of its most famous rulers, the time left, "Bax"
func _weekly_carpet() -> Control:
	var box := Tg.carpet_box(_u, Vector2(20, 10))
	box.name = "WeeklyCarpet"
	var row := _h(12)
	var wk = Store.wallet.get("weekly")
	var pool: Array = (wk.get("pool", []) if wk is Dictionary else []).duplicate()
	pool.sort_custom(func(a, b): return _rar_i(_ruler(String(a))) > _rar_i(_ruler(String(b))))
	pool = pool.filter(func(id): return _portrait(_ruler(String(id))) != null)
	if pool.size() >= 3:
		var faces := _h(2)
		faces.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for k in 3:
			# the ruler alone: the left part of the picture, without the flag
			var at := AtlasTexture.new()
			at.atlas = _portrait(_ruler(String(pool[k])))
			at.region = Rect2(0, 0, 138, 256)
			var t := TextureRect.new()
			t.texture = at
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			t.custom_minimum_size = Vector2(46, 92) * _u
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ground := Tg.plate(Color("1f626a"), Vector2.ZERO)
			ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ground.add_child(t)
			faces.add_child(ground)
		row.add_child(faces)
	else:
		row.add_child(_img("tg_chest_legendary", Vector2(110, 82)))
	var v := _v(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_title(I18n.t("Həftəlik sandıq"), 21.0, 158.0, HORIZONTAL_ALIGNMENT_LEFT))
	_timer_label = _title(_week_left_text(), 16.0, 158.0, HORIZONTAL_ALIGNMENT_LEFT, Tg.HEAVY)
	_timer_label.add_theme_color_override("font_color", LABEL_GOLD)
	v.add_child(_timer_label)
	var b := _gold(I18n.t("Bax"), func(): set_tab("weekly"), 48.0)
	b.name = "SeeWeekly"
	row.add_child(v)
	if _wide:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size.x = 200.0 * _u
		row.add_child(b)
	else:
		v.add_child(b)
	box.add_child(row)
	return box


## One chest: the picture, its name, the odds, the price on its button
func _chest_card(c: Dictionary, why: String, all_mine: bool) -> Control:
	var id := String(c.id)
	var card := _card(10.0)
	card.name = "Chest_" + id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var odds: Array = c.get("odds", [0, 0, 0, 0])
	var v := _v(3)
	v.add_child(_img("tg_chest_" + id, Vector2(90, 66)))
	v.add_child(_title(I18n.t(CHEST_NAMES.get(id, id)), 18.0, 150.0))
	var box := _v(0)
	box.name = "Odds_" + id
	for k in mini(RARITIES.size(), odds.size()):
		if float(odds[k]) <= 0.0:
			continue
		var row := _h(4)
		var a := _t(I18n.t(RARITY_NAMES[k]), 15.0, SOFT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(a)
		row.add_child(_t(_pct(float(odds[k])) + "%", 15.0, CREAM))
		box.add_child(row)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, int(8 * _u))
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_child(box)
	v.add_child(pad)
	var buy: Button
	if all_mine:
		# every ruler is owned: opening could only lose Qut
		buy = _teal(I18n.t("Hamısı səndədir"), func(): pass, 48.0, false)
	elif why != "":
		buy = _teal(I18n.t("Bağlıdır"), func(): _ask_chest(id), 48.0)
		buy.modulate = Color(1, 1, 1, 0.55)
	else:
		buy = _price_button(int(c.cost), func(): _ask_chest(id))
	buy.name = "Open_" + id
	buy.tooltip_text = I18n.t("Aç")
	_shrink(buy, 138.0)
	v.add_child(buy)
	card.add_child(v)
	return card


## A button's words made smaller until they fit a button `w` units wide
func _shrink(b: Button, w: float) -> void:
	var f := b.get_theme_font("font")
	var fs := b.get_theme_font_size("font_size")
	var room := w * _u - (b.get_theme_stylebox("normal").content_margin_left + b.get_theme_stylebox("normal").content_margin_right) - 4.0 * _u
	while fs > 8 and f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	b.add_theme_font_size_override("font_size", fs)


# ---------- Həftəlik ----------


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
	var pool: Array = wk.get("pool", []) if wk is Dictionary else []
	var opened: Array = wk.get("opened", []) if wk is Dictionary else []
	var still: Array = (wk.get("left", []) if wk is Dictionary and wk.get("left") is Array else pool.filter(func(x): return not opened.has(x)))
	# the chest on the carpet
	var card := Tg.carpet_box(_u, Vector2(22, 12))
	card.name = "WeeklyChest"
	var row := _h(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(_img("tg_chest_legendary", Vector2(116, 88)))
	var info := _v(3)
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if _wide else Control.SIZE_EXPAND_FILL
	info.add_child(_title(I18n.t("Bu həftənin sandığı"), 21.0, 176.0, HORIZONTAL_ALIGNMENT_LEFT))
	_timer_label = _title(_week_left_text(), 16.0, 176.0, HORIZONTAL_ALIGNMENT_LEFT, Tg.HEAVY)
	_timer_label.add_theme_color_override("font_color", LABEL_GOLD)
	info.add_child(_timer_label)
	var b := _price_button(cost, _ask_weekly, 52.0, true)
	b.name = "OpenWeekly"
	b.text = I18n.t("Aç") + "  " + _num(cost)
	b.custom_minimum_size.x = 176.0 * _u
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if not pool.is_empty() and still.is_empty():
		b.modulate = Color(1, 1, 1, 0.5)
	info.add_child(b)
	row.add_child(info)
	card.add_child(row)
	_content.add_child(card)
	var odds := _tc(_weekly_odds_line(wk), 15.0, CREAM, true)
	odds.name = "WeeklyOdds"
	_content.add_child(odds)
	# how many are left, and the rule
	var foot := _card(12.0)
	var fv := _v(5)
	var n_left := still.size()
	var lt := _t(I18n.t("Qalan: {a} / {b}", {"a": n_left, "b": pool.size()}), 18.0, CREAM, false, Tg.HEAVY)
	lt.name = "WeeklyLeft"
	fv.add_child(lt)
	fv.add_child(_bar(float(n_left) / maxf(1.0, float(pool.size()))))
	var epics := 0
	for id in pool:
		if _rar_i(_ruler(String(id))) >= 2:
			epics += 1
	fv.add_child(_t(I18n.t("Çıxan hökmdar bir daha düşmür. Hamısını açan {n} Epik və Əfsanəvini mütləq alır.", {"n": epics}), 15.0, SOFT, true, Tg.BODY))
	foot.add_child(fv)
	_content.add_child(foot)
	# the week's 30 rulers by fame, the Legendary first; the opened ones are dark and say "Çıxıb"
	var v := _v(8)
	v.name = "WeeklyRulers"
	if pool.is_empty():
		v.add_child(_tc(I18n.t("Həftəlik sandığı görmək üçün hesaba daxil ol") if not Net.logged_in() else I18n.t("Yüklənir…"), 17.0, SOFT, true))
	else:
		var by := [[], [], [], []]
		for id in pool:
			by[_rar_i(_ruler(String(id)))].append(String(id))
		var cols := 10 if _wide else 5
		var sz := 76.0 if _wide else 66.0
		for k in [3, 2, 1, 0]:
			if (by[k] as Array).is_empty():
				continue
			var head := _h(8)
			head.add_child(_t(I18n.t(RARITY_NAMES[k]), 18.0, CREAM, false, Tg.TITLE))
			head.add_child(Tg.flames(k + 1, _u, 18.0))
			v.add_child(head)
			var g := _grid(cols, 7)
			g.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			for id in by[k]:
				var f := _face(_ruler(id), sz)
				f.name = "Weekly_" + id.replace(".", "_")
				f.tooltip_text = _rname(_ruler(id))
				f.mouse_filter = Control.MOUSE_FILTER_PASS
				if not still.has(id):
					f.get_child(0).modulate = Color(0.32, 0.32, 0.34)
					f.self_modulate = Color(0.4, 0.45, 0.45)
					f.add_child(_tc(I18n.t("Çıxıb"), 15.0, LABEL_GOLD, false, Tg.HEAVY))
				g.add_child(f)
			v.add_child(g)
	_content.add_child(v)


# ---------- Hökmdarlar ----------


func _tab_kings() -> void:
	var modes := [["all", "Hamısı"], ["missing", "Səndə olmayanlar"], ["collections", "Kolleksiyalar"]]
	var chosen := "collections" if kings_mode == "collections" else ("missing" if roster_filter == "missing" else "all")
	var t := Tg.pills(modes, chosen, func(id: String):
		roster_page = 0
		if id == "collections":
			kings_mode = "collections"
			_load_collections()
		else:
			kings_mode = "rulers"
			roster_filter = id
		_build(), _u, "Filter_")
	t.get_node("Filter_collections").name = "Mode_collections"
	_content.add_child(t)
	if kings_mode == "collections":
		_collections_list()
		return
	var ids := _epic_ids()
	var pages := maxi(1, ceili(float(ids.size()) / PAGE))
	roster_page = clampi(roster_page, 0, pages - 1)
	var g := _grid(4 if _wide else 2)
	for k in range(roster_page * PAGE, mini(ids.size(), (roster_page + 1) * PAGE)):
		g.add_child(_king_card(String(ids[k])))
	_content.add_child(g)
	if ids.is_empty():
		_content.add_child(_tc(I18n.t("Hamısı səndədir!"), 18.0, TURQ))
	if pages > 1:
		var nav := _h(14)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		var prev := _teal("‹ " + I18n.t("Geri"), func():
			if roster_page > 0:
				roster_page -= 1
				_build(), 48.0, roster_page > 0)
		prev.name = "PrevPage"
		nav.add_child(prev)
		nav.add_child(_t("%d / %d" % [roster_page + 1, pages], 18.0, CREAM, false, Tg.HEAVY))
		var next := _teal(I18n.t("İrəli") + " ›", func():
			if roster_page < pages - 1:
				roster_page += 1
				_build(), 48.0, roster_page < pages - 1)
		next.name = "NextPage"
		nav.add_child(next)
		_content.add_child(nav)
	_content.add_child(_foot(I18n.t("Burada Epik və Əfsanəvi hökmdarlar satılır")))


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


## One ruler on sale: the picture, the fame in flames, the name, the state, the 11th soldier, the price
func _king_card(id: String) -> Control:
	var r := _ruler(id)
	var card := _card(0.0)
	card.name = "King_" + id.replace(".", "_")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(1)
	var face := Button.new()
	face.flat = true
	face.focus_mode = Control.FOCUS_NONE
	face.mouse_filter = Control.MOUSE_FILTER_PASS
	face.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	face.name = "Portrait_" + id.replace(".", "_")
	face.custom_minimum_size = Vector2(0, 126.0 * _u)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("1f626a")
		face.add_theme_stylebox_override(st, sb)
	face.pressed.connect(func(): _ruler_sheet(id))
	var tex := _portrait(r)
	var pic: Control
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic = tr
	else:
		pic = _tc("?", 64.0, LABEL_GOLD, false, Tg.TITLE)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, int(4 * _u))
	face.add_child(pic)
	Tg.fame_plate(face, _rar_i(r), _u)
	v.add_child(face)
	var in_week := false
	for x in _rot().get("rulers", []):
		if String(x.id) == id:
			in_week = true
	if in_week:
		var ribbon := Tg.plate(Tg.CARPET, Vector2(7, 1) * _u)
		ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ribbon.add_child(_t(I18n.t("Həftənin seçimi"), 14.0, LABEL_GOLD, false, Tg.HEAVY))
		face.add_child(ribbon)
	var fl := Tg.flames(_rar_i(r) + 1, _u, 17.0)
	fl.custom_minimum_size.y = 21.0 * _u
	v.add_child(fl)
	v.add_child(_title(_rname(r), 17.0, 163.0, HORIZONTAL_ALIGNMENT_CENTER, Tg.HEAVY))
	var cv := _title(_civ_name(String(r.civId)), 15.0, 163.0, HORIZONTAL_ALIGNMENT_CENTER, Tg.BODY)
	cv.add_theme_color_override("font_color", SOFT)
	v.add_child(cv)
	var u := _title(I18n.unit_name(String(r.get("unitType", ""))), 15.0, 163.0, HORIZONTAL_ALIGNMENT_CENTER, Tg.BOLD)
	u.add_theme_color_override("font_color", LABEL_GOLD)
	u.tooltip_text = I18n.t("11-ci birlik:")
	v.add_child(u)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, int(14 * _u))
	pad.add_theme_constant_override("margin_top", int(4 * _u))
	pad.add_theme_constant_override("margin_bottom", int(6 * _u))
	var b: Button
	if Store.owns_ruler(id):
		b = Button.new()
		b.set_meta("ts", true)
		b.text = I18n.t("Səndə var")
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.custom_minimum_size = Vector2(0, 48.0 * _u)
		b.add_theme_font_override("font", UiKit.font(Tg.HEAVY))
		b.add_theme_font_size_override("font_size", roundi(17.0 * _u))
		for st in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(st, Tg.ONLINE)
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Tg.TILE
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(UiKit._click)
		b.pressed.connect(func(): _ruler_sheet(id))
	else:
		b = _price_button(_price(id), func(): _ask_ruler(id))
	b.name = "BuyKing_" + id.replace(".", "_")
	pad.add_child(b)
	v.add_child(pad)
	card.add_child(v)
	return card


func _collections_list() -> void:
	_content.add_child(_foot(I18n.t("Bir dövlətin bütün hökmdarlarını topla. Çatmayan Epik və Əfsanəviləri bir düymə ilə al, Standart və Nadirlər sandıqdan çıxır.")))
	if not Net.logged_in():
		_content.add_child(_tc(I18n.t("Kolleksiyanı görmək üçün hesaba daxil ol"), 17.0, LABEL_GOLD, true))
		return
	if _collections.is_empty():
		_content.add_child(_tc(I18n.t("Yüklənir…"), 17.0, SOFT))
		return
	var g := _grid(2 if _wide else 1)
	for c in _collections:
		var civ := String(c.civId)
		var total := int(c.total)
		var have := int(c.owned)
		var cost := int(c.cost)
		var done := have >= total
		var can := not done and cost > 0 and (c.get("buyable", []) as Array).size() > 0
		var label := I18n.t("Tamamdır") if done else (I18n.t("Al") if can else "—")
		var sub := I18n.t("{a} / {b} hökmdar", {"a": have, "b": total}) + ("  ·  " + _num(cost) + " Qut" if can else "")
		g.add_child(_free_row("res://art/flags/%s.webp" % civ, _civ_name(civ), sub, float(have) / maxf(1.0, float(total)), label, can, func(): _ask_collection(c), "Collection_" + civ))
	_content.add_child(g)


# ---------- Qut al ----------


func _tab_qut() -> void:
	var packs: Array = Store.data.get("qut", {}).get("packs", [])
	var g := _grid(3 if _wide else 2)
	for i in packs.size():
		var p: Dictionary = packs[i]
		var card := _card(0.0)
		card.name = "Pack_" + String(p.id)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := _v(2)
		var tag := ""
		if bool(p.get("best", false)):
			tag = I18n.t("Ən sərfəli")
		elif bool(p.get("popular", false)):
			tag = I18n.t("Ən populyar")
		var rib := Tg.plate(Tg.CARPET if tag != "" else Color(0, 0, 0, 0), Vector2(6, 2) * _u)
		rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rib.add_child(_tc(tag if tag != "" else " ", 15.0, LABEL_GOLD, false, Tg.HEAVY))
		if tag != "":
			rib.name = "Popular_" + String(p.id)
		v.add_child(rib)
		v.add_child(_img("tg_pack%d" % mini(i, 5), Vector2(150, 78)))
		v.add_child(_tc(_num(int(p.qut)) + " Qut", 20.0, CREAM, false, Tg.HEAVY))
		if int(p.get("bonus", 0)) > 0:
			v.add_child(_tc(I18n.t("+{n} bonus", {"n": _num(int(p.bonus))}), 15.0, TURQ))
		var pad := MarginContainer.new()
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right"]:
			pad.add_theme_constant_override("margin_" + side, int(16 * _u))
		pad.add_theme_constant_override("margin_bottom", int(6 * _u))
		var b := Tg.button(Store.qut_price_text(p), func(): Store.buy(p), bool(p.get("popular", false)), _u, 48.0, true, "", 19.0)
		b.add_theme_font_override("font", UiKit.font(Tg.HEAVY))
		b.name = "Buy_" + String(p.id)
		_shrink(b, 143.0)
		pad.add_child(b)
		v.add_child(pad)
		card.add_child(v)
		g.add_child(card)
	_content.add_child(g)
	# Google Play's payments policy: the Android app may not point to another way to pay
	_content.add_child(_foot(I18n.t("Ödəniş Google Play vasitəsilə") if OS.get_name() == "Android"
		else I18n.t("Ödəniş Google Play və ya itch.io vasitəsilə")))


# ---------- Pulsuz ----------


## A row: the picture, the title, the line under it, the bar (frac < 0 = none), the button. A button that has
## nothing to give yet is faded; `always` keeps it working
func _free_row(pic: String, title: String, sub: String, frac: float, button: String, can: bool, cb: Callable, id: String, count := "", always := false) -> Control:
	var card := _card(10.0)
	card.name = id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := _h(10)
	var ic := _img("" if pic.begins_with("res://") else pic, Vector2(44, 44))
	if pic.begins_with("res://"):
		ic.texture = load(pic) if ResourceLoader.exists(pic) else null
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var v := _v(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_t(title, 18.0, CREAM, true, Tg.HEAVY))
	if sub != "" or count != "":
		var s := _t(sub + (" · " if sub != "" and count != "" else "") + count, 15.0, SOFT, true, Tg.BODY)
		s.name = "Sub"
		v.add_child(s)
	if frac >= 0.0:
		var gap := Control.new()
		gap.custom_minimum_size.y = 3.0 * _u
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(gap)
		v.add_child(_bar(frac))
	row.add_child(v)
	if button != "":
		var b := _teal(button, cb if can or always else func():
			if not Net.logged_in():
				Store.login_required.emit(), 48.0)
		b.name = "Take"
		b.custom_minimum_size.x = 88.0 * _u
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not can and not always:
			b.modulate = Color(1, 1, 1, 0.5)
			for c in b.mouse_exited.get_connections() + b.button_up.get_connections():
				c.signal.disconnect(c.callable)
		row.add_child(b)
	card.add_child(row)
	return card


## The coupon field: type a code from a post, get its Qut (the server checks it, once per account)
func _promo_card() -> Control:
	var card := _card(12.0)
	card.name = "PromoRow"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(4)
	v.add_child(_t(I18n.t("Kupon kodu"), 19.0, CREAM, false, Tg.TITLE))
	v.add_child(_t(I18n.t("Sosial şəbəkələrdə paylaşılan kodu yaz, Qut qazan"), 15.0, SOFT, true, Tg.BODY))
	var h := _h(8)
	var e := Tg.field(_u, I18n.t("Kodu yaz…"))
	e.name = "PromoEdit"
	e.max_length = 32
	Tg.paste_sign(e, _u)
	e.text_changed.connect(func(t: String):
		var up := _promo_up(t)
		if up != t:
			var col := e.caret_column
			e.text = up
			e.caret_column = col)
	h.add_child(e)
	var b := _teal(I18n.t("Təsdiqlə"), func(): _redeem_promo(e), 50.0)
	b.name = "PromoGo"
	h.add_child(b)
	e.text_submitted.connect(func(_t): _redeem_promo(e))
	v.add_child(h)
	card.add_child(v)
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


## The daily chain on the red carpet: today's gift and the seven days
func _daily_card(sub: String, today: bool) -> Control:
	var box := Tg.carpet_box(_u, Vector2(24, 12))
	box.name = "DailyRow"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(2)
	var row := _h(8)
	var t := _v(1)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(_title(I18n.t("Gündəlik zəncir"), 21.0, 185.0, HORIZONTAL_ALIGNMENT_LEFT))
	var s := _t(sub, 15.0, LABEL_GOLD, true, Tg.HEAVY)
	s.name = "Sub"
	t.add_child(s)
	row.add_child(t)
	var b: Button
	if today:
		b = _gold(I18n.t("Götür"), func(): _claim_daily(true, false), 50.0)
	else:
		b = _teal(I18n.t("Bax"), func(): StreakScreen.return_to_scene = "store"; App.go("streak"), 50.0)
	b.name = "Take"
	b.custom_minimum_size.x = 120.0 * _u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	v.add_child(row)
	var strip := Control.new()
	strip.custom_minimum_size = Vector2(300, 54) * _u
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Tg.chain(strip, Vector2(24, 28) * _u, 258.0 * _u, _u)
	v.add_child(strip)
	box.add_child(v)
	return box


func _tab_free() -> void:
	var w: Dictionary = Store.wallet
	var g := _grid(2 if _wide else 1)
	_content.add_child(g)
	# a video: +10 Qut (phone apps only: the PC and itch.io builds have no ads)
	var v: Dictionary = w.get("video", {}) if w.get("video") is Dictionary else {}
	var vn := int(v.get("n", 0))
	var vmax := int(v.get("perDay", 10))
	if Layout.has_ads():
		g.add_child(_free_row("tg_i_video", I18n.t("Video izlə"), I18n.t("+{q} Qut · Bu gün {a} / {b}", {"q": int(v.get("qut", 10)), "a": vn, "b": vmax}), float(vn) / maxf(1.0, float(vmax)), I18n.t("İzlə"), false, _watch_video, "VideoRow", "%d / %d" % [vn, vmax], true))
	# the starter gift: once per account
	var starter = w.get("starter")
	if starter is Dictionary and bool(starter.get("available", false)):
		g.add_child(_free_row("tg_chest_standard", I18n.t("Başlanğıc hədiyyəsi"), I18n.t("Pulsuz Standart sandıq"), -1.0, I18n.t("Götür"), true, _claim_starter, "StarterFree"))
	# the daily chain: today's gift, the week's seven days
	var st: Dictionary = w.get("streak", {}) if w.get("streak") is Dictionary else {}
	var up: Array = st.get("upcoming", [])
	var today := Net.logged_in() and not st.is_empty() and not bool(st.get("claimedToday", true))
	var day := int(st.get("next", 1))
	var gift := _gift_text(up[0]) if not up.is_empty() else ""
	var in_week := posmod(int(st.get("count", 0)), 7)
	var sub := I18n.t("Bu günün mükafatı: {g} · {n}-ci gün", {"g": gift, "n": day}) if today else I18n.t("Zəncir: {n} gün ard-arda · 365 günə qədər", {"n": int(st.get("count", 0))})
	var daily := _daily_card(sub, today)
	g.add_child(daily)
	g.move_child(daily, 0)
	# a promo code (from Instagram and the like): its Qut, once per account; near the top, so it is found
	var promo := _promo_card()
	g.add_child(promo)
	g.move_child(promo, 1)
	if int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false)):
		var cost := int(st.get("restoreCost", 0))
		var bv := _v(5)
		bv.add_child(_tc(I18n.t("Zəncir qırıldı: {m} gün buraxdın. Bərpa etsən, {n} günlük zəncir davam edir.", {"m": int(st.missed), "n": int(st.count)}), 15.0, RED, true))
		var bh := _h(8)
		bh.alignment = BoxContainer.ALIGNMENT_CENTER
		var keep := _teal(I18n.t("Bərpa et") + " · " + _num(cost) + " Qut", func(): _restore_streak(cost), 48.0)
		keep.name = "RestoreStreak"
		bh.add_child(keep)
		var again := _teal(I18n.t("Yenidən başla"), func(): _claim_daily(true, true), 48.0)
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
	g.add_child(_free_row("tg_i_flag", I18n.t("Onlayn oyna"), onsub, float(onn) / maxf(1.0, float(onmax)) if onmax > 0 else -1.0, I18n.t("Oyna"), true, func(): App.go("online"), "OnlineRow", oncount))
	# the week's leaderboard
	var lb: Dictionary = w.get("leaderboard", {}) if w.get("leaderboard") is Dictionary else {}
	g.add_child(_free_row("tg_i_trophy", I18n.t("Həftəlik liderlik"), I18n.t("{p} xal · {g} oyun", {"p": int(lb.get("pts", 0)), "g": int(lb.get("games", 0))}) + " · " + _week_left_text(), -1.0, I18n.t("Bax"), true, func(): LeaderboardScreen.return_to_scene = "store"; App.go("leaderboard"), "LeaderboardRow"))
	# the level and the day's missions
	var level := int(w.get("level", 1))
	var pending := int(w.get("levelPending", 0))
	var lt := I18n.t("Səviyyə artımı (Lv. {a} → {b}): +{q} Qut", {"a": level, "b": level + 1, "q": int(w.get("levelReward", 50))})
	if pending > 0:
		lt = I18n.t("Səviyyə {n} mükafatı: +{q} Qut", {"n": level - pending + 1, "q": int(w.get("levelReward", 50))})
	g.add_child(_free_row("tg_i_star", I18n.t("Səviyyə {n}", {"n": level}), lt, float(w.get("xpIn", 0)) / maxf(1.0, float(w.get("xpNeed", 100))), I18n.t("Al"), pending > 0, func(): _claim("level", {}), "LevelRow", "XP: %s / %s" % [_num(int(w.get("xpIn", 0))), _num(int(w.get("xpNeed", 100)))]))
	for m in w.get("missions", []):
		var mid := String(m.id)
		var can := not bool(m.claimed) and int(m.progress) >= int(m.target)
		g.add_child(_free_row("tg_i_swords", I18n.t("Günlük tapşırıq"), "%s (+%d Qut)" % [I18n.t(String(m.text)), int(m.qut)], float(m.progress) / maxf(1.0, float(m.target)), I18n.t("Alındı") if bool(m.claimed) else I18n.t("Al"), can, func(): _claim("mission", {"id": mid}), "Mission_" + mid, "%d / %d" % [int(m.progress), int(m.target)]))
	g.add_child(_free_row("tg_i_coin", I18n.t("Qut tarixçəsi"), I18n.t("Qut tarixçəsi: hər qazanc və xərc"), -1.0, I18n.t("Bax"), Net.logged_in(), func(): LedgerScreen.return_to_scene = "store"; App.go("ledger"), "LedgerRow"))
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


## The starter gift stands on the screen at once, on the way to the lesson or not (ui/welcome.gd)
func _welcome() -> void:
	while Store.wallet_loading:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if Welcome.gift_ready():
		_claim_starter()


## The chest first; the tap on it opens the gift on the server
func _claim_starter() -> void:
	_show_drops(I18n.t("İlk hökmdarın!"), [], "starter", func():
		var r: Dictionary = await Store.wallet_act("starter", {})
		if not is_inside_tree():
			return null
		if not r.ok:
			_close_modal()
			if Welcome.active:
				Welcome.lesson()
			else:
				Welcome.gift = false
				_say(r.error)
			return null
		_gift_qut = int(r.result.get("qut", 0))
		return r.result.get("drops", []))


# ---------- Qut al ----------


func _rot() -> Dictionary:
	var r = Store.wallet.get("rotation")
	return r if r is Dictionary else _rotation


## One ruler: the picture, the state, the fame, the 11th soldier, the price
func _ruler_sheet(id: String) -> void:
	var r := _ruler(id)
	if r.is_empty():
		return
	var ri := _rar_i(r)
	var v := Tg.window(_overlay(), _u)
	var top := _h(14)
	top.add_child(_face(r, 132.0))
	var side := _v(3)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_child(_t(_rname(r), 23.0, CREAM, true, Tg.TITLE))
	side.add_child(_t(_civ_name(String(r.civId)), 17.0, SOFT, true))
	var fame := _h(6)
	fame.add_child(Tg.flames(ri + 1, _u, 20.0))
	fame.add_child(_t(I18n.t(RARITY_NAMES[ri]), 17.0, LABEL_GOLD, false, Tg.HEAVY))
	side.add_child(fame)
	top.add_child(side)
	v.add_child(top)
	var u: Dictionary = r.get("unique", {})
	var unit := _card(12.0)
	(unit.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = Tg.TILE
	var uv := _v(3)
	uv.add_child(_t(I18n.t("11-ci birlik:") + " " + I18n.unit_name(String(r.get("unitType", ""))) + (" (" + String(u.get("role", "")) + ")" if I18n.lang == "az" and String(u.get("role", "")) != "" else ""), 17.0, CREAM, true, Tg.HEAVY))
	uv.add_child(_t(_unit_line(r).get_slice(" — ", 1), 16.0, SOFT, true))
	unit.add_child(uv)
	v.add_child(unit)
	var mine := Store.owns_ruler(id)
	var note := I18n.t("Bu hökmdar səndədir: oyuna başlayanda onu seç.") if mine else (I18n.t("Qiymət: {n} Qut", {"n": _num(_price(id))}) if _direct(r) else (I18n.t("Bu hökmdar yalnız sandıqdan çıxır") if _on_sale(r) else I18n.t("Bu hökmdar hələ satışda deyil")))
	v.add_child(_tc(note, 17.0, TURQ if mine else LABEL_GOLD, true, Tg.HEAVY))
	var row := _h(10)
	v.add_child(row)
	var close := _teal(I18n.t("Bağla"), _close_modal, 54.0)
	close.name = "Close"
	close.add_to_group(UiKit.BACK_CLOSES)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(close)
	if not mine and _direct(r):
		var buy := _gold(I18n.t("Al"), func():
			_close_modal()
			_ask_ruler(id), 54.0)
		buy.name = "BuyRuler"
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(buy)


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


## The Qut a place pays at the week's end (wallet.ts leaderboardPrize): the place's prize, else the participation one
func _prize(d: Dictionary, rank: int, games: int) -> int:
	for p in d.get("rewards", []):
		if rank >= int(p.from) and rank <= int(p.to):
			return int(p.qut)
	var part = d.get("participation")
	return int(part.qut) if part is Dictionary and games >= int(part.minGames) else 0


## The account's Qut history, newest first (GET /api/wallet/ledger)
# ---------- dialogs ----------


func _overlay() -> Control:
	var o := Control.new()
	o.name = "Modal"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Tg.VEIL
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


func _confirm(text: String, ok_text: String, cb: Callable) -> void:
	var v := Tg.window(_overlay(), _u)
	v.add_child(_tc(text, 19.0, CREAM, true))
	var row := _h(10)
	v.add_child(row)
	var no := _teal(I18n.t("Ləğv et"), _close_modal, 54.0)
	no.name = "Cancel"
	no.add_to_group(UiKit.BACK_CLOSES)
	var ok := _gold(ok_text, func():
		_close_modal()
		cb.call(), 54.0)
	ok.name = "Confirm"
	for b in [no, ok]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)


## A new account's first rulers: the chest stands on the screen when the store opens and it is still closed
func _offer_starter() -> void:
	if _starter_offered or not is_inside_tree() or (_modal != null and is_instance_valid(_modal)):
		return
	var starter = Store.wallet.get("starter")
	if not (starter is Dictionary and bool(starter.get("available", false))):
		return
	_starter_offered = true
	_claim_starter()


func _say(text: String) -> void:
	if _toast == null or not is_instance_valid(_toast) or text == "":
		return
	var vs := size if size.x > 0.0 else get_viewport_rect().size
	_toast.text = text
	_toast.size = Vector2(_sw - 32.0 * _u, 0)
	_toast.reset_size()
	_toast.size.x = _sw - 32.0 * _u
	_toast.position = Vector2(_sx + 16.0 * _u, vs.y - 96.0 * _u - _toast.get_combined_minimum_size().y)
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


# ---------- a chest opens (mock-up 11) ----------


const OPENING := {"standard": "Standart sandıq açılır…", "rare": "Nadir sandıq açılır…", "epic": "Epik sandıq açılır…", "legendary": "Əfsanəvi sandıq açılır…", "weekly": "Həftəlik sandıq açılır…", "starter": "Başlanğıc sandığı açılır…"}


## The whole screen for an opening: the yurt behind, a column in the middle
func _stage() -> VBoxContainer:
	var o := _overlay()
	var vs := size if size.x > 0.0 else get_viewport_rect().size
	var bg := Yurt.picture(o, "tg_scene_pc" if _wide else "tg_scene", Rect2(Vector2.ZERO, vs))
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.modulate = Color(0.45, 0.5, 0.52)
	var v := _v(10)
	v.name = "Stage"
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 12 * _u
	v.offset_right = -12 * _u
	v.offset_top = 16 * _u
	v.offset_bottom = -16 * _u
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	o.add_child(v)
	return v


## What came out. chest: the kind that was opened ("standard", "weekly", …): first the closed chest
## ("… açılır", tap to open), then the rulers; without it the rulers at once (a ruler bought, a collection)
func _show_drops(title: String, drops: Array, chest := "", fetch := Callable()) -> void:
	if chest == "":
		_reveal(title, drops, chest)
		return
	var v := _stage()
	var show := ChestShow.over(v.get_parent(), _u)
	show.heart = get_viewport_rect().size / 2.0
	v.move_to_front()
	v.add_child(_plank(I18n.t(OPENING.get(chest, "Sandıq açılır…"))))
	var pic: Control = ChestShow.chest(UiKit.art("tg_chest_" + (chest if chest in RARITIES else ("legendary" if chest == "weekly" else "standard"))), Vector2(236, 176) * _u)
	v.add_child(pic)
	var tap := Tg.plate(Tg.PANEL, Vector2(20, 8) * _u)
	tap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tap.add_child(_tc(I18n.t("Açılmaq üçün toxun…"), 19.0, CREAM))
	v.add_child(tap)
	var place := func(): show.heart = pic.get_global_rect().get_center() - show.global_position
	pic.resized.connect(place)
	v.sort_children.connect(place, CONNECT_DEFERRED)
	place.call_deferred()
	var idle: Tween = show.arrive(pic)
	var opened := [false]
	var go := func():
		if opened[0]:
			return
		opened[0] = true
		idle.kill()
		tap.modulate.a = 0.0
		pic.modulate.a = 1.0
		var out := drops
		# the starter gift: the server opens it on the tap
		if fetch.is_valid():
			var got = await fetch.call()
			if not is_instance_valid(v) or not got is Array:
				return
			out = got
		var best := 0
		for d in out:
			best = maxi(best, RARITIES.find(String(d.get("rarity", "standard"))))
		await show.shake(pic, best)
		if not is_instance_valid(v):
			return
		await show.open(pic)
		if is_instance_valid(v):
			_close_modal_now()
			_reveal(title, out, chest)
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


## Once the cards have their places: they turn over in the light
func _deal(show: Control, row: Control, cards: Array, fames: Array, btns: Control) -> void:
	btns.modulate.a = 0.0
	row.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(row) or not is_instance_valid(show) or not show.is_inside_tree():
		return
	row.modulate.a = 1.0
	show.heart = row.get_global_rect().get_center() - show.global_position
	show.power = 0.9
	show.burst(show.heart, 24)
	show.deal(cards, fames, btns)


## "YENİ HÖKMDAR!": each ruler's card (portrait or "?", name, state, rarity); a duplicate says the Qut it paid;
## "Kolleksiyaya bax" and, after a chest, "Yenə aç" at the price of the chest just opened
func _reveal(title: String, drops: Array, chest: String) -> void:
	var v := _stage()
	var show := ChestShow.over(v.get_parent(), _u)
	show.heart = get_viewport_rect().size / 2.0 # until the cards have their places
	v.move_to_front()
	var cards := []
	var fames := []
	var all_dup := not drops.is_empty() and drops.all(func(d): return bool(d.get("duplicate", false)))
	var head := title
	if chest != "" and not drops.is_empty():
		head = I18n.t("Təkrar hökmdar!") if all_dup else (I18n.t("Yeni hökmdar!") if drops.size() == 1 else I18n.t("Yeni hökmdarlar!"))
	v.add_child(_plank(head))
	if drops.is_empty() and chest == "starter" and _gift_qut > 0:
		v.add_child(_tc(I18n.t("+{q} Qut", {"q": _num(_gift_qut)}), 26.0, LABEL_GOLD, false, Tg.HEAVY))
	elif drops.is_empty():
		v.add_child(_tc(I18n.t("Hökmdar qalmadı"), 18.0, TURQ))
	var row := _h(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var big := drops.size() == 1
	for dr in drops:
		var r := _ruler(String(dr.get("rulerId", "")))
		var ri := maxi(0, RARITIES.find(String(dr.get("rarity", r.get("rarity", "standard")))))
		var card := _card(10.0)
		card.name = "Drop_" + String(dr.get("rulerId", "")).replace(".", "_")
		var cv := _v(3)
		# three cards (the starter gift) stand beside each other on a phone
		var sz := 190.0 if big else (132.0 if drops.size() == 2 or _wide else 94.0)
		cv.add_child(_face(r, sz))
		var nm := _tc((_rname(r)) if not r.is_empty() else "?", 21.0 if big else 17.0, CREAM, false, Tg.HEAVY)
		nm.custom_minimum_size.x = sz * _u
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(nm)
		cv.add_child(_tc(_civ_name(String(dr.get("civId", r.get("civId", "")))), 16.0 if big else 15.0, SOFT))
		cv.add_child(Tg.flames(ri + 1, _u, 22.0))
		cv.add_child(_tc(I18n.t(RARITY_NAMES[ri]), 16.0, CREAM))
		if bool(dr.get("duplicate", false)):
			var dup := Tg.plate(Tg.CARPET, Vector2(10, 4) * _u)
			dup.name = "Duplicate"
			dup.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			var dv := _v(2)
			dv.add_child(_tc((I18n.t("Təkrar hökmdar")) + ":", 15.0, CREAM))
			dv.add_child(_tc(I18n.t("+{n} Qut qaytarıldı", {"n": _num(int(dr.get("qut", 0)))}), 16.0, LABEL_GOLD))
			dup.add_child(dv)
			cv.add_child(dup)
		card.add_child(cv)
		row.add_child(card)
		cards.append(card)
		fames.append(ri)
		show.fame = maxi(show.fame, ri)
	var scroll := ScrollContainer.new()
	scroll.clip_contents = drops.size() > 3 # the cards grow a little as they turn over
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(row)
	scroll.add_child(center)
	scroll.custom_minimum_size.y = row.get_combined_minimum_size().y
	v.add_child(scroll)
	var btns := _h(8)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_deal.call_deferred(show, row, cards, fames, btns)
	if Welcome.active and chest == "starter":
		var learn := _gold(I18n.t("Oynamağı öyrən"), Welcome.lesson, 58.0)
		learn.name = "Learn"
		btns.add_child(learn)
		v.add_child(btns)
		return
	if Welcome.gift and chest == "starter":
		Welcome.gift = false
		var home := _gold(I18n.t("Oldu"), func(): App.go("home"), 58.0)
		home.name = "Done"
		btns.add_child(home)
		v.add_child(btns)
		return
	var coll := _teal(I18n.t("Kolleksiyaya bax"), func():
		_close_modal()
		CollectionScreen.return_to_scene = "store"
		App.go("collection"), 54.0)
	coll.name = "ToCollection"
	btns.add_child(coll)
	var cost := 0
	if chest in RARITIES:
		cost = int(_chest(chest).get("cost", 0))
	elif chest == "weekly":
		var wk = Store.wallet.get("weekly")
		cost = int(wk.get("cost", 1000)) if wk is Dictionary else 1000
	if cost > 0:
		var again := _gold(I18n.t("Yenə aç") + " (" + _num(cost) + " Qut)", func():
			_close_modal()
			if chest == "weekly":
				_ask_weekly()
			else:
				_ask_chest(chest), 54.0)
		again.name = "OpenAgain"
		btns.add_child(again)
	else:
		var ok := _gold(I18n.t("Oldu"), _close_modal, 54.0)
		ok.name = "Done"
		btns.add_child(ok)
	v.add_child(btns)
