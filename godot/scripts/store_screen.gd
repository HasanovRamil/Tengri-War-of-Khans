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
const PAGE := 10

const REF := Vector2(756.0, 1344.0)
const CREAM := Color("f6ead0")
const LABEL_GOLD := Color("f7d78b")
const SOFT := Color("cfc3a6")
const TURQ := Color("8fe6dc")
const RED := Color("ff8a80")
## the scrolling part starts under the tabs
const TOP_Y := 246.0
const TABS := [["chests", "Sandıqlar", "st_ti_chest"], ["qut", "Qut al", "st_ti_coins"], ["kings", "Krallar", "st_ti_crown"], ["free", "Pulsuz", "st_ti_gift"]]
const RARITY_COLORS := [Color("e2b48a"), Color("9fd0ff"), Color("e3b3ff")]

var _built_for := Vector2.ZERO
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
		_timer_label.text = _time_left_text()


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


func _build() -> void:
	var keep := UiKit._scroll_of(self) if _built_tab == tab else 0
	UiKit.clear(self)
	_timer_label = null
	_modal = null
	var vs := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	_built_for = size
	_built_tab = tab
	_sw = vs.x if vs.x <= vs.y * REF.x / REF.y * 1.02 else vs.y * REF.x / REF.y
	_sx = (vs.x - _sw) / 2.0
	_u = _sw / REF.x
	var dark := ColorRect.new()
	dark.color = Color8(16, 10, 6)
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	if _sx > 1.0:
		var ss := maxf(vs.x / REF.x, vs.y / REF.y)
		var side := _picture(self, "hm_bg_blur", Rect2(vs / 2.0 - REF * ss / 2.0, REF * ss))
		side.modulate = Color(0.55, 0.5, 0.46)
	# the yurt keeps to the top edge; a taller screen shows more of the dark floor
	var bg_s := maxf(_sw / REF.x, vs.y / REF.y) if vs.y > REF.y * _u else _u
	_picture(self, "st_bg", Rect2(Vector2(_sx + _sw / 2.0 - REF.x * bg_s / 2.0, 0), REF * bg_s))

	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var top := TOP_Y * _u
	sc.position = Vector2(_sx, top)
	sc.size = Vector2(_sw, _bottom(1234.0, vs) - top)
	add_child(sc)
	_content = Control.new()
	_content.name = "Page_" + tab
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(_content)
	var h := 0.0
	match tab:
		"qut":
			h = _tab_qut()
		"kings":
			h = _tab_kings()
		"free":
			h = _tab_free()
		_:
			h = _tab_chests()
	_content.custom_minimum_size = Vector2(_sw, (h + 16.0 - TOP_Y) * _u)
	if keep > 0:
		UiKit._restore_scroll(sc, keep)

	if _sx > 1.0:
		_edge_shade(vs)
	_top_row()
	_tabs()
	_band(vs)
	_toast = Home.outlined("", 17.0 * _u, CREAM, _sw - 40.0 * _u, 2)
	_toast.name = "Toast"
	_toast.visible = false
	add_child(_toast)


func _top_row() -> void:
	var back := _picture_button(self, "on_back", Rect2(_sx, 80 * _u, 90 * _u, 69 * _u), _back)
	back.name = "Back"
	back.tooltip_text = I18n.t("Geri")
	_picture(self, "st_icon", Rect2(_sx + 86 * _u, 92 * _u, 44 * _u, 42 * _u))
	var title := Home.outlined(I18n.upper(I18n.t("Mağaza")), 34.0 * _u, LABEL_GOLD, 230.0 * _u)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.position = Vector2(_sx + 136 * _u, 114 * _u - title.size.y / 2.0)
	add_child(title)

	# Qut: the coin, the balance, + (the Qut tab)
	var pill := _picture_button(self, "hm_pill", Rect2(_sx + 384 * _u, 89 * _u, 204 * _u, 53 * _u), func(): set_tab("qut"))
	pill.name = "QutPill"
	pill.tooltip_text = I18n.t("Qut al")
	_icon_in(pill, UiKit.art("st_coin"), 0.0, Rect2(Vector2(5, 4) * _u, Vector2(45, 45) * _u))
	var bal := _num(Store.qut()) + " Qut" if Net.logged_in() else I18n.t("Daxil ol")
	if Net.logged_in() and Store.wallet.is_empty():
		bal = "…"
	var bl := Home.outlined(bal, 18.0 * _u, CREAM, 104.0 * _u)
	bl.name = "Balance"
	bl.position = Vector2(50 * _u, 26.5 * _u - bl.size.y / 2.0)
	pill.add_child(bl)
	var plus := Control.new()
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus.position = Vector2(159, 9) * _u
	plus.size = Vector2(36, 36) * _u
	plus.draw.connect(func():
		var c := plus.size / 2.0
		var w := plus.size.x * 0.24
		var th := maxf(2.0, plus.size.x * 0.12)
		plus.draw_line(c - Vector2(w, 0), c + Vector2(w, 0), Color("4a2a08"), th, true)
		plus.draw_line(c - Vector2(0, w), c + Vector2(0, w), Color("4a2a08"), th, true))
	pill.add_child(plus)

	# the daily badge: where the login calendar stands (the Pulsuz tab)
	var badge := _picture_button(self, "st_badge_r", Rect2(_sx + 589 * _u, 89 * _u, 149 * _u, 51 * _u), func(): set_tab("free"))
	badge.name = "DailyBadge"
	_icon_in(badge, UiKit.art("st_ti_gift"), 0.0, Rect2(Vector2(10, 9) * _u, Vector2(30, 34) * _u))
	var d: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	var line1 := Home.outlined(I18n.upper(I18n.t("Günlük giriş")), 11.0 * _u, SOFT, 92.0 * _u)
	line1.position = Vector2(46 * _u, 15 * _u - line1.size.y / 2.0)
	badge.add_child(line1)
	var ready := not d.is_empty() and not bool(d.get("claimedToday", true))
	var t2 := I18n.t("Hədiyyə: al") if ready else (I18n.t("Gün {n}", {"n": int(d.get("next", 1))}) if not d.is_empty() else "—")
	var line2 := Home.outlined(I18n.upper(t2), 16.0 * _u, LABEL_GOLD if ready else CREAM, 92.0 * _u)
	line2.position = Vector2(46 * _u, 33 * _u - line2.size.y / 2.0)
	badge.add_child(line2)


func _tabs() -> void:
	_picture(self, "st_tabs", Rect2(_sx + 18 * _u, 176 * _u, 722 * _u, 66 * _u))
	var lit := [["st_tab_l", 34.0, 180.0], ["st_tab_m", 204.0, 178.0], ["st_tab_m", 374.0, 178.0], ["st_tab_r", 543.0, 181.0]]
	var hits := [[38.0, 170.0], [208.0, 170.0], [378.0, 170.0], [548.0, 172.0]]
	for i in TABS.size():
		var id: String = TABS[i][0]
		var on := id == tab
		if on:
			_picture(self, lit[i][0], Rect2(_sx + float(lit[i][1]) * _u, 178 * _u, float(lit[i][2]) * _u, 62 * _u))
		var x0: float = hits[i][0]
		var w: float = hits[i][1]
		var b := _bare(self, Rect2(_sx + x0 * _u, 182 * _u, w * _u, 54 * _u), func(): set_tab(id))
		b.name = "Tab_" + id
		var label := Home.outlined(I18n.upper(I18n.t(TABS[i][1])), 18.0 * _u, CREAM if on else Color("e8d8b4"), (w - 52.0) * _u)
		var tw := UiKit.font("Commissioner_700Bold").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
		var icon_w := 28.0 * _u
		var total := icon_w + 8.0 * _u + tw
		var left := (w * _u - total) / 2.0
		var ic := TextureRect.new()
		ic.texture = UiKit.art(TABS[i][2])
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.position = Vector2(left, 10 * _u)
		ic.size = Vector2(icon_w, 34 * _u)
		b.add_child(ic)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.position = Vector2(left + icon_w + 8.0 * _u, 27 * _u - label.size.y / 2.0)
		b.add_child(label)


func _band(vs: Vector2) -> void:
	var band := NinePatchRect.new()
	band.texture = UiKit.art("hm_band")
	band.patch_margin_left = 110
	band.patch_margin_right = 104
	band.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = Vector2(_sx, _bottom(1238.0, vs))
	band.size = Vector2(REF.x, 74.0)
	band.scale = Vector2(_u, _u)
	add_child(band)
	var specs: Array = []
	for o in [["sfx", "speaker", "Effektlər"], ["music", "note", "Musiqi"]]:
		specs.append([o[1], o[2], func(): Sfx.set_option(o[0], not Sfx.get(o[0])); _build(), not Sfx.get(o[0]), ""])
	specs.append(["m_crown", "Bütün hökmdarlar", func(): _to_rulers(), false, "AllRulers"])
	specs.append(["m_home", "Ana menyu", func(): App.go("home"), false, "Home"])
	var gap := 90.0 * _u
	var d := 66.0 * _u
	var cy := band.position.y + 37.0 * _u
	var x0 := _sx + _sw / 2.0 - gap * (specs.size() - 1) / 2.0
	for i in specs.size():
		var s: Array = specs[i]
		var b := _picture_button(self, "hm_round", Rect2(x0 + gap * i - d / 2.0, cy - d / 2.0, d, d), s[2])
		b.tooltip_text = I18n.t(s[1])
		if s[4] != "":
			b.name = s[4]
		_icon_in(b, UiKit.art(s[0]), 0.56)
		if s[3]:
			for c in b.get_children():
				c.modulate = Color(1, 1, 1, 0.4)
			var slash := Control.new()
			slash.set_anchors_preset(Control.PRESET_FULL_RECT)
			slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slash.draw.connect(func(): slash.draw_line(slash.size * 0.28, slash.size * 0.72, UiKit.DANGER, maxf(2.0, 3.0 * _u), true))
			b.add_child(slash)
	var note_text := "{n} dövlət · kompüterə qarşı, dostlarla bir kompüterdə və ya onlayn" if Layout.is_pc() else "{n} dövlət · kompüterə qarşı, dostlarla bir telefonda və ya onlayn"
	var note_line := I18n.t(note_text, {"n": Data.civ_ids.size()})
	var boot := get_node_or_null("/root/Boot")
	if boot != null and int(boot.build) > 0:
		note_line = "v1.0.%d · " % int(boot.build) + note_line
	var note := Home.outlined(note_line, 14.0 * _u, Color(CREAM, 0.9), _sw - 24.0 * _u)
	note.add_theme_constant_override("outline_size", maxi(2, roundi(3.0 * _u)))
	note.position = Vector2(_sx + 12.0 * _u, _bottom(1328.0, vs) - note.size.y / 2.0)
	add_child(note)


# ---------- the roster (shared/roster.json) ----------


const RARITIES := ["standard", "rare", "epic"]
const RARITY_NAMES := ["Standart", "Nadir", "Epik"]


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


## Sold on its own for Qut: only the rarities in shop.directSale (Epic); Standard and Rare come from crates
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
	if rar != "epic":
		return int(rp.get(rar, 0))
	var tier := str(int(shop.get("epicTiers", {}).get(id, 3)))
	return int(rp.get("epic", {}).get(tier, rp.get("epic", {}).get("3", 0)))


func _dup_qut() -> Dictionary:
	var c = Store.wallet.get("chests")
	if c is Dictionary and c.get("duplicateQut") is Dictionary:
		return c.duplicateQut
	return Store.data.get("shop", {}).get("duplicateQut", {"standard": 250, "rare": 600, "epic": 1500})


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


const CHEST_NAMES := {"standard": "Standart sandıq", "rare": "Nadir sandıq", "epic": "Epik sandıq"}


func _tab_chests() -> float:
	_plaque("st_plaque_brown", Rect2(203, 261, 351, 60), I18n.t("Kral sandıqları"))
	var why := _chest_blocker()
	var sub := why if why != "" else I18n.t("Hər sandıqdan bir hökmdar çıxır. Səndə olan çıxsa, onun yerinə Qut alırsan.")
	var sl := _text(sub, Vector2(378, 341), 19, RED if why != "" else CREAM, 620, 2)
	sl.name = "ChestNote"
	var specs := [["st_cc_blue", Rect2(24, 399, 224, 360), Rect2(44, 689, 186, 51)],
		["st_cc_red", Rect2(262, 383, 232, 381), Rect2(283, 690, 190, 52)],
		["st_cc_brown", Rect2(504, 391, 230, 371), Rect2(524, 690, 190, 52)]]
	var list := _chests()
	var dup := _dup_qut()
	for i in mini(3, list.size()):
		var c: Dictionary = list[i]
		var id := String(c.id)
		var r: Rect2 = specs[i][1]
		var cx := r.position.x + r.size.x / 2.0
		var card := _picture_button(_content, specs[i][0], _c(r), func(): chosen_chest = id; _build())
		card.name = "Chest_" + id
		if id == chosen_chest:
			_glow(_c(Rect2(r.position + Vector2(4, 16), r.size - Vector2(8, 20))))
		var odds: Array = c.get("odds", [0, 0, 0])
		_text(I18n.upper(I18n.t(CHEST_NAMES.get(id, id))), Vector2(cx, 447), 23, CREAM, 192)
		_text(I18n.upper(I18n.t("Epik şansı: {p}%", {"p": int(odds[2])})), Vector2(cx, 479), 15, RARITY_COLORS[2], 150)
		_text(I18n.t("Dublikat: +{n} Qut", {"n": _num(int(dup.get(RARITIES[i], 0)))}), Vector2(cx, 669), 15, CREAM, 196)
		var buy := _bare(_content, _c(specs[i][2]), func(): _ask_chest(id))
		buy.name = "Open_" + id
		_label_on(buy, I18n.upper(_num(int(c.cost)) + " Qut") if why == "" else I18n.upper(I18n.t("Bağlıdır")), buy.size / 2.0 / _u, 21, CREAM, specs[i][2].size.x * 0.8)
		if why != "":
			buy.modulate = Color(0.6, 0.58, 0.55)

	# the odds of the chosen chest
	var ch := _chest(chosen_chest)
	_picture(_content, "st_levels", _c(Rect2(22, 797, 712, 496)))
	_text(I18n.upper(I18n.t("Nadirlik və ehtimal")), Vector2(378, 825), 22, LABEL_GOLD, 330)
	_text(I18n.t("{chest}: hökmdar bu ehtimalla çıxır", {"chest": I18n.t(CHEST_NAMES.get(String(ch.get("id", "")), ""))}), Vector2(378, 877), 17, CREAM, 620)
	var odds2: Array = ch.get("odds", [0, 0, 0])
	for k in 3:
		var x := 192.0 + 186.0 * k
		_text(I18n.upper(I18n.t(RARITY_NAMES[k])), Vector2(x, 1086), 19, RARITY_COLORS[k], 140)
		var pct := _text("%d%%" % int(odds2[k]), Vector2(x, 1114), 24, CREAM, 120)
		pct.name = "Odds%d" % k
	var main := _bare(_content, _c(Rect2(219, 1178, 323, 56)), func(): _ask_chest(String(ch.get("id", ""))))
	main.name = "OpenChosen"
	_label_on(main, I18n.upper(I18n.t("Sandıq aç")) + " · " + _num(int(ch.get("cost", 0))) + " QUT", main.size / 2.0 / _u, 20, CREAM, 290)
	if why != "":
		main.modulate = Color(0.6, 0.58, 0.55)
	_text(I18n.t("* Hökmdarlar güc baxımından bərabərdir: nadirlik yalnız şöhrətdir, üstünlük vermir."), Vector2(378, 1259), 14, SOFT, 640, 2)

	var y := 1310.0
	# the starter chest: once per account
	var starter = Store.wallet.get("starter")
	if starter is Dictionary and bool(starter.get("available", false)):
		_row(y, "st_ti_chest", "", I18n.t("Başlanğıc sandığı: ilk hökmdarın pulsuzdur!"), "", 0.0, true, _claim_starter, "StarterRow", I18n.upper(I18n.t("Aç")))
		y += 86.0
	return _weekly_chest(y)


func _weekly_chest(y: float) -> float:
	var wk = Store.wallet.get("weekly")
	var cfg: Dictionary = Store.data.get("qut", {}).get("weeklyChest", {})
	var cost := int(wk.get("cost", cfg.get("cost", 1000))) if wk is Dictionary else int(cfg.get("cost", 1000))
	_panel(Rect2(24, y + 20, 708, 330))
	_wing(Rect2(216, y, 329, 54), I18n.t("Həftəlik sandıq"))
	var pool: Array = wk.get("pool", []) if wk is Dictionary else []
	var opened: Array = wk.get("opened", []) if wk is Dictionary else []
	if pool.is_empty():
		_text(I18n.t("Həftəlik sandığı görmək üçün hesaba daxil ol") if not Net.logged_in() else "⟳  " + I18n.t("Yüklənir…"), Vector2(378, y + 150), 17, SOFT, 600)
		return y + 370.0
	# what is still in this player's chest: not opened this week (one already held still comes out, as Qut)
	var still: Array = wk.get("left", []) if wk.get("left") is Array else pool.filter(func(x): return not opened.has(x))
	var left := [0, 0, 0]
	var epics := []
	for id in pool:
		var r := _ruler(String(id))
		if still.has(id):
			left[_rar_i(r)] += 1
		if _rar_i(r) == 2:
			epics.append(String(id))
	var n_left: int = left[0] + left[1] + left[2]
	_text(I18n.t("Bu həftə {n} hökmdardan {left} qalıb: Standart {s} · Nadir {r} · Epik {e}", {"n": pool.size(), "left": n_left, "s": left[0], "r": left[1], "e": left[2]}), Vector2(378, y + 72), 16, CREAM, 640, 2)
	# the week's Epic rulers in the chest (faded once they came out for this player)
	for i in mini(3, epics.size()):
		var r := _ruler(epics[i])
		var cx := 200.0 + 178.0 * i
		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.position = _c(Rect2(cx - 48, y + 100, 96, 96)).position
		box.size = Vector2(96, 96) * _u
		_content.add_child(box)
		_portrait_at(box, r, Rect2(Vector2.ZERO, box.size))
		if not still.has(epics[i]):
			box.modulate = Color(1, 1, 1, 0.35)
		_text(_rname(r), Vector2(cx, y + 212), 14, RARITY_COLORS[2], 170)
	var odds := _text(_weekly_odds_line(wk), Vector2(378, y + 234), 14, CREAM, 640)
	odds.name = "WeeklyOdds"
	_text(I18n.t("Açılan hökmdar bu həftə sandığından bir daha çıxmır."), Vector2(378, y + 254), 13, SOFT, 640)
	var b := _picture_button(_content, "on_gold", _c(Rect2(273, y + 268, 210, 64)), _ask_weekly)
	b.name = "OpenWeekly"
	_label_on(b, I18n.upper(I18n.t("Aç")) + " · " + _num(cost) + " QUT", Vector2(105, 32), 19, CREAM, 180)
	if n_left == 0:
		b.modulate = Color(0.6, 0.58, 0.55)
	return y + 370.0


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
		_show_drops(I18n.t("Sandıq açıldı!"), r.result.get("drops", [])))


## This opening's chances: they change with every opening, so they are shown before each one
func _weekly_odds_line(wk) -> String:
	var o = wk.get("odds") if wk is Dictionary else null
	if not o is Dictionary:
		return I18n.t("Epik şansı: {p}%", {"p": "%.1f" % (float(wk.get("epicChance", 0.0)) * 100.0 if wk is Dictionary else 0.0)})
	return I18n.t("Bu açılışda: Standart {s}% · Nadir {r}% · Epik {e}%", {"s": "%.1f" % (float(o.get("standard", 0)) * 100.0), "r": "%.1f" % (float(o.get("rare", 0)) * 100.0), "e": "%.1f" % (float(o.get("epic", 0)) * 100.0)})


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
		_show_drops(I18n.t("Sandıq açıldı!"), [drop] if drop is Dictionary else []))


func _claim_starter() -> void:
	var r: Dictionary = await Store.wallet_act("starter", {})
	if not r.ok:
		_say(r.error)
		return
	_show_drops(I18n.t("İlk hökmdarın!"), r.result.get("drops", []))


# ---------- Qut al ----------


func _tab_qut() -> float:
	_plaque("st_plaque_navy", Rect2(218, 262, 318, 60), I18n.t("Qut mağazası"))
	_text(I18n.t("Sandıqları açmaq və həftənin hökmdarlarını almaq üçün Qut al!"), Vector2(378, 341), 19, CREAM, 640, 2)
	var packs: Array = Store.data.get("qut", {}).get("packs", [])
	var small := float(_chests()[0].cost) if not _chests().is_empty() else 500.0
	for i in packs.size():
		var p: Dictionary = packs[i]
		var x := 23.0 if i % 2 == 0 else 385.0
		var y := 380.0 + float(i / 2) * 218.0
		var best := bool(p.get("best", false))
		var card := _picture(_content, "st_scard_red" if best else "st_scard", _c(Rect2(x, y - 13.0, 348, 216) if best else Rect2(x, y - 4.0, 348, 203)))
		card.name = "Pack_" + String(p.id)
		_picture(_content, "st_pack%d" % mini(i, 7), _c(Rect2(x + 182, y + 16, 152, 124)))
		var amount := Home.outlined(_num(int(p.qut)) + " QUT", 26.0 * _u, CREAM, 190.0 * _u)
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		amount.position = _c(Rect2(x + 26, y + 46, 0, 0)).position - Vector2(0, amount.size.y / 2.0)
		_content.add_child(amount)
		var total := int(p.qut) + int(p.get("bonus", 0))
		var strip := I18n.t("+{n} bonus", {"n": _num(int(p.bonus))}) if int(p.get("bonus", 0)) > 0 else I18n.t("= {n} Standart sandıq", {"n": int(total / small)})
		var st := Home.outlined(I18n.upper(strip), 15.0 * _u, SOFT, 170.0 * _u)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		st.position = _c(Rect2(x + 28, y + 80, 0, 0)).position - Vector2(0, st.size.y / 2.0)
		_content.add_child(st)
		if best:
			_text(I18n.upper(I18n.t("Ən sərfəli")), Vector2(x + 166, y + 6), 14, CREAM, 112)
		elif bool(p.get("popular", false)):
			var rib := Panel.new()
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.62, 0.12, 0.1)
			sb.border_color = Color(0.86, 0.68, 0.36)
			sb.set_border_width_all(maxi(1, int(2.0 * _u)))
			sb.set_corner_radius_all(int(4.0 * _u))
			rib.add_theme_stylebox_override("panel", sb)
			var rr := _c(Rect2(x + 84, y - 12, 180, 30))
			rib.position = rr.position
			rib.size = rr.size
			rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_content.add_child(rib)
			rib.name = "Popular_" + String(p.id)
			_label_on(rib, I18n.upper(I18n.t("Ən populyar")), Vector2(90, 15), 14, CREAM, 166)
		var b := _bare(_content, _c(Rect2(x + 64, y + 141, 218, 48)), func(): Store.buy(p))
		b.name = "Buy_" + String(p.id)
		_label_on(b, Store.qut_price_text(p), b.size / 2.0 / _u, 22, CREAM, 180)
	var foot := 380.0 + float((packs.size() + 1) / 2) * 218.0 + 10.0
	_text("✓ " + I18n.t("Təhlükəsiz ödəniş: Google Play və ya itch.io · Qut hesabına dərhal əlavə olunur"), Vector2(378, foot), 14, SOFT, 680, 2)
	return foot + 30.0


# ---------- Krallar ----------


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


func _tab_kings() -> float:
	_plaque("st_plaque_red", Rect2(186, 261, 384, 60), I18n.t("Həftənin hökmdarları"))
	_text(I18n.t("Bu həftənin Epik hökmdarlarını Qut ilə birbaşa al! Hər həftə yeni üçlük."), Vector2(378, 345), 19, CREAM, 600, 2)
	var rot := _rot()
	var timer := _picture(_content, "st_timer", _c(Rect2(268, 388, 226, 40)))
	_timer_label = Home.outlined(_time_left_text() if not rot.is_empty() else "…", 16.0 * _u, CREAM, 180.0 * _u)
	_timer_label.position = Vector2(34 * _u, 20 * _u - _timer_label.size.y / 2.0)
	timer.add_child(_timer_label)
	var rulers: Array = rot.get("rulers", [])
	# card: picture, rect, badge centre, portrait box, name centre, unit text y, button
	var slots := [
		["st_kcard", Rect2(25, 503, 226, 565), Vector2(111, 21), Rect2(4, 36, 218, 304), 366.0, 447.0, Rect2(14, 494, 196, 51)],
		["st_kcard_hot", Rect2(258, 464, 241, 604), Vector2(119, 59), Rect2(10, 76, 222, 304), 404.0, 480.0, Rect2(22, 528, 195, 48)],
		["st_kcard", Rect2(505, 503, 226, 565), Vector2(111, 21), Rect2(4, 36, 218, 304), 366.0, 447.0, Rect2(14, 494, 196, 51)]]
	for i in mini(3, rulers.size()):
		var id := String(rulers[i].id)
		var price := int(rulers[i].price)
		var rr := _ruler(id)
		var s: Array = slots[i]
		var r: Rect2 = s[1]
		var o := r.position
		var card := _picture(_content, s[0], _c(r))
		card.name = "King_" + id.replace(".", "_")
		_text(I18n.upper(I18n.t(RARITY_NAMES[_rar_i(rr)])), o + s[2], 17, CREAM, 70)
		var pr: Rect2 = s[3]
		var pic_b := _bare(_content, _c(Rect2(o + pr.position, pr.size)), func(): _ruler_sheet(id))
		pic_b.name = "Portrait_" + id.replace(".", "_")
		_portrait_at(pic_b, rr, Rect2(Vector2.ZERO, pic_b.size))
		_text(I18n.upper(_rname(rr)), Vector2(o.x + r.size.x / 2.0, o.y + float(s[4]) - 6.0), 20, CREAM, r.size.x - 30.0, 2)
		_text(_civ_name(String(rr.civId)), Vector2(o.x + r.size.x / 2.0, o.y + float(s[4]) + 30.0), 13, SOFT, r.size.x - 30.0)
		_text(I18n.t("11-ci birlik:"), Vector2(o.x + r.size.x / 2.0, o.y + float(s[5]) - 11.0), 13, SOFT, r.size.x - 24.0)
		_text(I18n.unit_name(String(rr.get("unitType", ""))), Vector2(o.x + r.size.x / 2.0, o.y + float(s[5]) + 11.0), 15, CREAM, r.size.x - 24.0)
		var br: Rect2 = s[6]
		var mine := Store.owns_ruler(id)
		var b := _bare(_content, _c(Rect2(o + br.position, br.size)), func(): _ask_ruler(id))
		b.name = "BuyKing_" + id.replace(".", "_")
		_label_on(b, I18n.upper(I18n.t("Səndə")) if mine else _num(price) + " QUT", b.size / 2.0 / _u, 21, TURQ if mine else CREAM, br.size.x * 0.8)
		if mine:
			b.modulate = Color(0.7, 0.7, 0.7)
	if rulers.size() >= 3:
		_text(I18n.upper(I18n.t("Həftənin seçimi")), Vector2(378, 487), 15, Color("3a2408"), 140)
	if rulers.is_empty():
		_text("⟳  " + I18n.t("Yüklənir…"), Vector2(378, 760), 19, SOFT, 600)

	# every ruler, or every state's collection
	var y := 1090.0
	var modes := [["rulers", "Bütün hökmdarlar"], ["collections", "Kolleksiyalar"]]
	for i in modes.size():
		var m: String = modes[i][0]
		var on := kings_mode == m
		var b := _wide_button(_content, "st_btn_gold" if on else "st_btn_gray", _c(Rect2(41 + 340 * i, y, 333, 52)), I18n.upper(I18n.t(modes[i][1])), 17, func():
			kings_mode = m
			roster_page = 0
			_build()
			if m == "collections":
				_load_collections(), CREAM if on else Color("d8d8d8"))
		b.name = "Mode_" + m
	y += 70.0
	if kings_mode == "collections":
		return _collections_list(y)
	return _roster_list(y)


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
			"standard", "rare", "epic":
				if String(r.rarity) != roster_filter:
					continue
		out.append(id)
	return out


func _roster_list(y: float) -> float:
	var filters := [["all", "Hamısı"], ["standard", "Standart"], ["rare", "Nadir"], ["epic", "Epik"], ["mine", "Səndə olanlar"]]
	for i in filters.size():
		var f: String = filters[i][0]
		var on := roster_filter == f
		var ws := [104.0, 132.0, 104.0, 104.0, 205.0]
		var x := 41.0
		for k in i:
			x += float(ws[k]) + 6.0
		var b := _wide_button(_content, "st_btn_gold" if on else "st_btn_gray", _c(Rect2(x, y, float(ws[i]), 44)), I18n.upper(I18n.t(filters[i][1])), 13, func():
			roster_filter = f
			roster_page = 0
			_build(), CREAM if on else Color("d8d8d8"))
		b.name = "Filter_" + f
	y += 60.0
	var ids := _roster_ids()
	var pages := maxi(1, ceili(float(ids.size()) / PAGE))
	roster_page = clampi(roster_page, 0, pages - 1)
	_text(I18n.t("{n} hökmdar · səhifə {a} / {b}", {"n": ids.size(), "a": roster_page + 1, "b": pages}), Vector2(378, y + 10), 15, SOFT, 600)
	y += 34.0
	for k in range(roster_page * PAGE, mini(ids.size(), (roster_page + 1) * PAGE)):
		_roster_row(y, String(ids[k]))
		y += 104.0
	if pages > 1:
		var prev := _wide_button(_content, "st_btn_gold" if roster_page > 0 else "st_btn_gray", _c(Rect2(160, y + 6, 150, 48)), "‹ " + I18n.upper(I18n.t("Geri")), 16, func():
			if roster_page > 0:
				roster_page -= 1
				_build())
		prev.name = "PrevPage"
		var next := _wide_button(_content, "st_btn_gold" if roster_page < pages - 1 else "st_btn_gray", _c(Rect2(446, y + 6, 150, 48)), I18n.upper(I18n.t("İrəli")) + " ›", 16, func():
			if roster_page < pages - 1:
				roster_page += 1
				_build())
		next.name = "NextPage"
		y += 70.0
	# the old way: every ruler level for real money (Google Play / itch.io)
	var go := _wide_button(_content, "st_row_plain", _c(Rect2(41, y + 10, 673, 67)), I18n.t("Hökmdarları real pulla almaq"), 17, _to_rulers, LABEL_GOLD)
	go.name = "ToRulers"
	return y + 100.0


func _roster_row(y: float, id: String) -> void:
	var r := _ruler(id)
	var ri := _rar_i(r)
	var mine := Store.owns_ruler(id)
	var row := _bare(_content, _c(Rect2(41, y, 673, 96)), func(): _ruler_sheet(id))
	row.name = "Ruler_" + id.replace(".", "_")
	var bg := _picture(row, "st_row_plain", Rect2(Vector2.ZERO, row.size))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_at(row, r, Rect2(Vector2(10, 8) * _u, Vector2(80, 80) * _u))
	var name := Home.outlined(_rname(r) + "  ·  " + _civ_name(String(r.civId)), 17.0 * _u, LABEL_GOLD, 420.0 * _u)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name.position = Vector2(102 * _u, 22 * _u - name.size.y / 2.0)
	row.add_child(name)
	var rar := Home.outlined(I18n.upper(I18n.t(RARITY_NAMES[ri])), 13.0 * _u, RARITY_COLORS[ri], 420.0 * _u)
	rar.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rar.position = Vector2(102 * _u, 46 * _u - rar.size.y / 2.0)
	row.add_child(rar)
	var unit := Home.outlined(_unit_line(r), 12.0 * _u, CREAM, 440.0 * _u, 2)
	unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	unit.position = Vector2(102 * _u, 74 * _u - unit.size.y / 2.0)
	row.add_child(unit)
	var label := I18n.upper(I18n.t("Səndə")) if mine else (_num(_price(id)) + " QUT" if _direct(r) else I18n.upper(I18n.t("Sandıqdan")))
	var b := _wide_button(row, "st_btn_gold" if not mine and _direct(r) else "st_btn_gray", Rect2(Vector2(538, 24) * _u, Vector2(126, 48) * _u), label, 14, func(): _ask_ruler(id), TURQ if mine else CREAM)
	b.name = "Buy"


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


func _collections_list(y: float) -> float:
	_text(I18n.t("Bir dövlətin bütün hökmdarlarını topla. Çatmayan Epikləri bir düymə ilə al, Standart və Nadirlər sandıqdan çıxır."), Vector2(378, y + 10), 16, CREAM, 640, 2)
	y += 50.0
	if not Net.logged_in():
		_text(I18n.t("Kolleksiyanı görmək üçün hesaba daxil ol"), Vector2(378, y + 30), 17, LABEL_GOLD, 600)
		return y + 80.0
	if _collections.is_empty():
		_text("⟳  " + I18n.t("Yüklənir…"), Vector2(378, y + 30), 17, SOFT, 600)
		return y + 80.0
	for c in _collections:
		var civ := String(c.civId)
		var total := int(c.total)
		var have := int(c.owned)
		var cost := int(c.cost)
		var done := have >= total
		var can := not done and cost > 0 and (c.get("buyable", []) as Array).size() > 0
		var label := I18n.upper(I18n.t("Tamamdır")) if done else (_num(cost) + " QUT" if can else "—")
		_row(y, "st_ti_crown", "", _civ_name(civ), I18n.t("{a} / {b} hökmdar", {"a": have, "b": total}), float(have) / maxf(1.0, float(total)), can, func(): _ask_collection(c), "Collection_" + civ, label)
		y += 76.0
	return y + 20.0


func _ask_collection(c: Dictionary) -> void:
	var cost := int(c.cost)
	if Store.qut() < cost:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(cost)}))
		set_tab("qut")
		return
	var n := (c.get("buyable", []) as Array).size()
	_confirm(I18n.t("{civ}: çatmayan {k} Epik hökmdar alınsın? {n} Qut.", {"civ": _civ_name(String(c.civId)), "k": n, "n": _num(cost)}), I18n.t("Al"), func():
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


func _tab_free() -> float:
	_plaque("st_plaque_navy", Rect2(218, 262, 318, 60), I18n.t("Pulsuz mükafatlar"))
	_text(I18n.t("Hər gün daxil ol, oyna və səviyyə keçərək Qut qazan!"), Vector2(378, 341), 19, CREAM, 640, 2)
	var w: Dictionary = Store.wallet
	var y := 392.0
	# the login chain: the next seven days of it
	var st: Dictionary = w.get("streak", {}) if w.get("streak") is Dictionary else {}
	var broken := int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false))
	_panel(Rect2(24, y + 20, 708, 300 + (70 if broken else 0)))
	_wing(Rect2(216, y, 329, 54), I18n.t("Günlük giriş"))
	_text(I18n.t("Zəncir: {n} gün ard-arda · 365 günə qədər", {"n": int(st.get("count", 0))}), Vector2(378, y + 66), 17, SOFT, 600)
	var upcoming: Array = st.get("upcoming", [])
	if upcoming.is_empty():
		var days: Array = Store.data.get("qut", {}).get("streak", {}).get("days", [])
		for i in mini(7, days.size()):
			upcoming.append((days[i] as Dictionary).merged({"day": i + 1}))
	var claimed_today := bool(st.get("claimedToday", false))
	var y0 := y + 104.0
	for i in mini(7, upcoming.size()):
		var g: Dictionary = upcoming[i]
		var day := int(g.get("day", i + 1))
		var today := i == 0 and not claimed_today and Net.logged_in() and not st.is_empty()
		var chest := g.has("chest")
		var cx := 87.0 + 96.5 * i
		var pic := "st_tile_7" if chest else ("st_tile_today" if today else "st_tile_next")
		var r := Rect2(cx - 44, y0, 88, 171)
		if chest:
			r = Rect2(cx - 50, y0 - 8, 104, 189)
		elif today:
			r = Rect2(cx - 45, y0 - 16, 90, 196)
		var tile := _picture_button(_content, pic, _c(r), func(): _claim_daily(today, false))
		tile.name = "Day%d" % day
		_text(I18n.t("Gün {n}", {"n": day}), Vector2(cx, y0 + 21), 17, LABEL_GOLD if today else CREAM, 80)
		_text(_gift_text(g), Vector2(cx, y0 + (128 if chest else 118)), 15 if chest else 17, CREAM, 90, 2)
		if today:
			_text(I18n.upper(I18n.t("Bu gün")), Vector2(cx, y0 - 7), 13, Color("3a2408"), 72)
			_text(I18n.upper(I18n.t("Al")), Vector2(cx, y0 + 149), 18, CREAM, 70)
		elif i == 0 and claimed_today:
			_text(I18n.upper(I18n.t("Sabah")), Vector2(cx, y0 + 150), 13, SOFT, 80)
	var y1 := y0 + 196.0
	if broken:
		var cost := int(st.get("restoreCost", 0))
		_text(I18n.t("Zəncir qırıldı: {m} gün buraxdın. Bərpa etsən, {n} günlük zəncir davam edir.", {"m": int(st.missed), "n": int(st.count)}), Vector2(378, y1 + 6), 15, RED, 640, 2)
		var keep := _wide_button(_content, "st_btn_gold", _c(Rect2(120, y1 + 30, 250, 46)), I18n.upper(I18n.t("Bərpa et")) + " · " + _num(cost) + " QUT", 15, func(): _restore_streak(cost))
		keep.name = "RestoreStreak"
		var again := _wide_button(_content, "st_btn_gray", _c(Rect2(386, y1 + 30, 250, 46)), I18n.upper(I18n.t("Yenidən başla")), 15, func(): _claim_daily(true, true))
		again.name = "RestartStreak"
		y1 += 70.0

	# the level and the day's missions
	var y2 := y1 + 30.0
	var missions: Array = w.get("missions", [])
	var rows := 1 + missions.size()
	_panel(Rect2(24, y2 + 20, 708, 52 + rows * 76))
	_wing(Rect2(158, y2, 440, 54), I18n.t("Səviyyə və tapşırıqlar"))
	var ry := y2 + 58.0
	var level := int(w.get("level", 1))
	var pending := int(w.get("levelPending", 0))
	var lt := I18n.t("Səviyyə artımı (Lv. {a} → {b}): +{q} Qut", {"a": level, "b": level + 1, "q": int(w.get("levelReward", 50))})
	if pending > 0:
		lt = I18n.t("Səviyyə {n} mükafatı: +{q} Qut", {"n": level - pending + 1, "q": int(w.get("levelReward", 50))})
	_row(ry, "st_badge", str(level), lt, "XP: %s / %s" % [_num(int(w.get("xpIn", 0))), _num(int(w.get("xpNeed", 100)))],
		float(w.get("xpIn", 0)) / maxf(1.0, float(w.get("xpNeed", 100))), pending > 0, func(): _claim("level", {}), "LevelRow")
	ry += 76.0
	for m in missions:
		var mid := String(m.id)
		var txt := I18n.t("Günlük tapşırıq: {m} (+{q} Qut)", {"m": I18n.t(String(m.text)), "q": int(m.qut)})
		var can := not bool(m.claimed) and int(m.progress) >= int(m.target)
		_row(ry, "st_swords", "", txt, I18n.upper(I18n.t("Alındı")) if bool(m.claimed) else "%d / %d" % [int(m.progress), int(m.target)],
			float(m.progress) / maxf(1.0, float(m.target)), can, func(): _claim("mission", {"id": mid}), "Mission_" + mid)
		ry += 76.0

	# more ways to Qut: videos, online games, the week's leaderboard, the history
	var y3 := ry + 40.0
	var more := 4
	var starter = w.get("starter")
	var has_starter: bool = starter is Dictionary and bool(starter.get("available", false))
	if has_starter:
		more += 1
	_panel(Rect2(24, y3 + 20, 708, 52 + more * 76))
	_wing(Rect2(158, y3, 440, 54), I18n.t("Qut qazanmaq"))
	var qy := y3 + 58.0
	if has_starter:
		_row(qy, "st_ti_chest", "", I18n.t("Başlanğıc sandığı: ilk hökmdarın pulsuzdur!"), "", 0.0, true, _claim_starter, "StarterFree", I18n.upper(I18n.t("Aç")))
		qy += 76.0
	var v: Dictionary = w.get("video", {}) if w.get("video") is Dictionary else {}
	var vq := int(v.get("qut", 10))
	var vn := int(v.get("n", 0))
	var vmax := int(v.get("perDay", 10))
	_row(qy, "st_coin", "", I18n.t("Video izlə: +{q} Qut (sonuna qədər)", {"q": vq}), "%d / %d" % [vn, vmax], float(vn) / maxf(1.0, float(vmax)), false, _watch_video, "VideoRow", I18n.upper(I18n.t("Bax")), true)
	qy += 76.0
	var on: Dictionary = w.get("online", {}) if w.get("online") is Dictionary else {}
	var onn := int(on.get("n", 0))
	var onmax := int(on.get("perDay", 0))
	var oncount := ("%d / %d" % [onn, onmax]) if onmax > 0 else I18n.t("Bu gün: {n} oyun", {"n": onn})
	_row(qy, "st_swords", "", I18n.t("Onlayn oyun: qələbə +{w}, məğlubiyyət +{l} Qut", {"w": int(on.get("win", 25)), "l": int(on.get("loss", 5))}), oncount, float(onn) / maxf(1.0, float(onmax)) if onmax > 0 else 0.0, true, func(): App.go("online"), "OnlineRow", I18n.upper(I18n.t("Oyna")))
	qy += 76.0
	var lb: Dictionary = w.get("leaderboard", {}) if w.get("leaderboard") is Dictionary else {}
	_row(qy, "st_ti_crown", "", I18n.t("Həftənin liderləri: {p} xal · {g} oyun", {"p": int(lb.get("pts", 0)), "g": int(lb.get("games", 0))}), "", 0.0, true, _leaderboard, "LeaderboardRow", I18n.upper(I18n.t("Bax")))
	qy += 76.0
	_row(qy, "st_coin", "", I18n.t("Qut tarixçəsi: hər qazanc və xərc"), "", 0.0, Net.logged_in(), _ledger, "LedgerRow", I18n.upper(I18n.t("Bax")))
	qy += 76.0
	if not Net.logged_in():
		_text(I18n.t("Mükafatları almaq üçün hesaba daxil ol"), Vector2(378, qy + 20), 17, LABEL_GOLD, 600)
		qy += 30.0
	_text("✓ " + I18n.t("Pulsuz mükafatlar hər gün Bakı vaxtı ilə 00:00-da yenilənir"), Vector2(378, qy + 34), 14, SOFT, 660, 2)
	return qy + 60.0


## A row: the badge or icon, the text, the count on the right, the bar, the button (gold when it can be used)
func _row(y: float, icon: String, badge_text: String, text: String, count: String, frac: float, can: bool, cb: Callable, id: String, button := "", always := false) -> void:
	var row := _picture(_content, "st_row", _c(Rect2(41, y, 673, 67)))
	row.name = id
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var ic := _picture(row, icon, Rect2(Vector2(11, 7) * _u, Vector2(54, 54) * _u))
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if badge_text != "":
		var bt := Home.outlined(badge_text, 17.0 * _u, CREAM, 40.0 * _u)
		bt.position = ic.size / 2.0 - bt.size / 2.0
		ic.add_child(bt)
	var t := Home.outlined(text, 15.0 * _u, CREAM, 380.0 * _u)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.position = Vector2(72 * _u, 22 * _u - t.size.y / 2.0)
	row.add_child(t)
	var c := Home.outlined(count, 13.0 * _u, SOFT, 120.0 * _u)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	c.position = Vector2(565 * _u - c.size.x, 22 * _u - c.size.y / 2.0)
	row.add_child(c)
	var fill := ColorRect.new()
	fill.color = Color("e8b64c")
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.position = Vector2(74, 42) * _u
	fill.size = Vector2(488.0 * clampf(frac, 0.0, 1.0), 8.0) * _u
	row.add_child(fill)
	var b := _picture_button(row, "st_btn_gold" if can else "st_btn_gray", Rect2(Vector2(577, 12) * _u, Vector2(87, 43) * _u), func():
		if can or always:
			cb.call()
		elif not Net.logged_in():
			Store.login_required.emit())
	b.name = "Take"
	var label := button if button != "" else I18n.upper(I18n.t("Al"))
	_label_on(b, label, Vector2(43.5, 21.5), 14 if label.length() > 6 else 18, CREAM if can else Color("d8d8d8"), 80)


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
## (/api/ads/ssv). This build has no ad player yet, so it says so instead of pretending.
func _watch_video() -> void:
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
	_label_on(no, I18n.upper(I18n.t("Ləğv et")), Vector2(no.get_meta("tex_w", 140.0) / 2.0, no.get_meta("tex_h", 56.0) / 2.0), 18, CREAM, 120)


## What came out: each ruler with its portrait (or "?"), name, rarity and state; a duplicate shows its Qut
func _show_drops(title: String, drops: Array) -> void:
	var o := _overlay()
	var cols := clampi(drops.size(), 1, 5)
	var h := 380.0 if not drops.is_empty() else 220.0
	var at := _modal_panel(o, h)
	var t := Home.outlined(I18n.upper(title), 26.0 * _u, LABEL_GOLD, 600.0 * _u)
	t.position = at + Vector2(338 * _u - t.size.x / 2.0, 46 * _u - t.size.y / 2.0)
	o.add_child(t)
	var cw := minf(150.0, 600.0 / cols)
	var x0 := 338.0 - cw * cols / 2.0
	for i in drops.size():
		var dr: Dictionary = drops[i]
		var r := _ruler(String(dr.get("rulerId", "")))
		var ri := maxi(0, RARITIES.find(String(dr.get("rarity", r.get("rarity", "standard")))))
		var cx := x0 + cw * (i + 0.5)
		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.position = at + Vector2(cx - cw / 2.0 + 8, 76) * _u
		box.size = Vector2(cw - 16, cw - 16) * _u
		o.add_child(box)
		_portrait_at(box, r, Rect2(Vector2.ZERO, box.size))
		var nm := Home.outlined(_rname(r) if not r.is_empty() else "?", 14.0 * _u, CREAM, (cw - 6) * _u, 2)
		nm.position = at + Vector2(cx * _u - nm.size.x / 2.0, (76 + cw - 8) * _u)
		o.add_child(nm)
		var rn := Home.outlined(I18n.upper(I18n.t(RARITY_NAMES[ri])), 13.0 * _u, RARITY_COLORS[ri], (cw - 6) * _u)
		rn.position = at + Vector2(cx * _u - rn.size.x / 2.0, (76 + cw + 30) * _u)
		o.add_child(rn)
		var sub := _civ_name(String(dr.get("civId", r.get("civId", ""))))
		if bool(dr.get("duplicate", false)):
			sub = I18n.t("Dublikat: +{n} Qut", {"n": _num(int(dr.get("qut", 0)))})
		var cn := Home.outlined(sub, 13.0 * _u, TURQ if bool(dr.get("duplicate", false)) else SOFT, (cw - 6) * _u, 2)
		cn.position = at + Vector2(cx * _u - cn.size.x / 2.0, (76 + cw + 50) * _u)
		o.add_child(cn)
	if drops.is_empty():
		var nl := Home.outlined(I18n.t("Hökmdar qalmadı"), 16.0 * _u, TURQ, 600.0 * _u)
		nl.position = at + Vector2(338 * _u - nl.size.x / 2.0, (h - 120) * _u)
		o.add_child(nl)
	var ok := _picture_button(o, "on_gold", Rect2(at + Vector2(233, h - 78) * _u, Vector2(210, 64) * _u), _close_modal)
	ok.name = "Done"
	_label_on(ok, I18n.upper(I18n.t("Oldu")), Vector2(105, 32), 23, CREAM, 160)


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
	_toast.position = Vector2(_sx + 20 * _u, _bottom(1210.0, vs) - _toast.size.y / 2.0)
	_toast.visible = true
	_toast_left = 3.5
	move_child(_toast, get_child_count() - 1)


# ---------- helpers ----------


func _plaque(pic: String, r: Rect2, text: String) -> void:
	_picture(_content, pic, _c(r))
	_text(I18n.upper(text), r.position + r.size / 2.0, 25, LABEL_GOLD, r.size.x - 110.0)


func _panel(r: Rect2) -> void:
	var p := NinePatchRect.new()
	p.texture = UiKit.art("st_panel")
	for k in ["left", "right", "top", "bottom"]:
		p.set("patch_margin_" + k, 40)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = _c(r).position
	p.size = r.size
	p.scale = Vector2(_u, _u)
	_content.add_child(p)


func _wing(r: Rect2, text: String) -> void:
	var p := NinePatchRect.new()
	p.texture = UiKit.art("st_wing")
	p.patch_margin_left = 92
	p.patch_margin_right = 92
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = _c(r).position
	p.size = r.size
	p.scale = Vector2(_u, _u)
	_content.add_child(p)
	_text(I18n.upper(text), r.position + r.size / 2.0 + Vector2(0, 1), 21, LABEL_GOLD, r.size.x - 176.0)


## A soft gold light around the chosen chest
func _glow(r: Rect2) -> void:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(1.0, 0.85, 0.45, 0.9)
	sb.set_border_width_all(maxi(2, roundi(3.0 * _u)))
	sb.set_corner_radius_all(roundi(8.0 * _u))
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.position = r.position
	p.size = r.size
	_content.add_child(p)


## 1250 -> "1,250"
static func _num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _bottom(ref_y: float, vs: Vector2) -> float:
	return vs.y - (REF.y - ref_y) * _u


## A rect in the pictures' pixels → in the scrolling part
func _c(r: Rect2) -> Rect2:
	return Rect2(Vector2(r.position.x, r.position.y - TOP_Y) * _u, r.size * _u)


## A label centred on `at` (the pictures' pixels) in the scrolling part
func _text(text: String, at: Vector2, size_px: float, color: Color, width: float, lines := 1) -> Label:
	var l := Home.outlined(text, size_px * _u, color, width * _u, lines)
	l.position = _c(Rect2(at, Vector2.ZERO)).position - l.size / 2.0
	_content.add_child(l)
	return l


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


## A wide window: the tall screen's edges fade into the dim sides
func _edge_shade(vs: Vector2) -> void:
	for k in [0, 1]:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.6) if k == 0 else Color(0, 0, 0, 0))
		g.set_color(1, Color(0, 0, 0, 0) if k == 0 else Color(0, 0, 0, 0.6))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 64
		gt.height = 4
		var w := 40.0 * _u
		var r := TextureRect.new()
		r.texture = gt
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.position = Vector2(_sx + (0.0 if k == 0 else _sw - w), 0)
		r.size = Vector2(w, vs.y)
		add_child(r)
