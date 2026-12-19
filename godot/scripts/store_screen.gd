class_name StoreScreen
extends Control
## The store, drawn like Ramil's four pictures (756×1344): the yurt, "‹ MAĞAZA", the Qut pill and the
## daily badge, four tabs, the band with the sound switches at the bottom.
##   Sandıqlar: three royal chests for Qut (random rulers the player does not hold; Sıradan / Nadir / Epik =
##              the 1st / 2nd / 3rd ruler), the odds of the chosen chest under the three rarity cards
##   Qut al:    eight Qut packs (Google Play consumables, itch.io sub-products)
##   Krallar:   the week's three rulers for Qut, and the way to every ruler for real money (RulerStore)
##   Pulsuz:    the 7-day login calendar, the level reward and the day's missions
## The rules and the balance are on the server (src/game/wallet.ts); this screen shows Store.wallet and
## asks the server (Store.wallet_act). The pictures (art/ui/st_*.webp) are cut from the pictures and laid
## out in their own pixels; a wide window shows the same tall screen in the middle.

static var return_to_scene := "home"
static var tab := "chests"
static var chosen_chest := "khan"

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
	_content.name = "Tab_" + tab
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
	var d: Dictionary = Store.wallet.get("daily", {})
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


const CHEST_NAMES := {"small": "Kiçik sandıq", "khan": "Xanlar sandığı", "legend": "Əfsanəvi sandıq"}


func _tab_chests() -> float:
	_plaque("st_plaque_brown", Rect2(203, 261, 351, 60), I18n.t("Kral sandıqları"))
	var why := _chest_blocker()
	var sub := why if why != "" else I18n.t("Sandıqdan səndə olmayan hökmdarlar çıxır!")
	var sl := _text(sub, Vector2(378, 341), 19, RED if why != "" else CREAM, 620, 2)
	sl.name = "ChestNote"
	var specs := [["st_cc_blue", Rect2(24, 399, 224, 360), Rect2(44, 689, 186, 51)],
		["st_cc_red", Rect2(262, 383, 232, 381), Rect2(283, 690, 190, 52)],
		["st_cc_brown", Rect2(504, 391, 230, 371), Rect2(524, 690, 190, 52)]]
	var list := _chests()
	var small_cost := float(list[0].cost) if not list.is_empty() else 500.0
	for i in mini(3, list.size()):
		var c: Dictionary = list[i]
		var id := String(c.id)
		var r: Rect2 = specs[i][1]
		var cx := r.position.x + r.size.x / 2.0
		var card := _picture_button(_content, specs[i][0], _c(r), func(): chosen_chest = id; _build())
		card.name = "Chest_" + id
		if id == chosen_chest:
			_glow(_c(Rect2(r.position + Vector2(4, 16), r.size - Vector2(8, 20))))
		_text(I18n.upper(I18n.t(CHEST_NAMES.get(id, id))), Vector2(cx, 447), 23, CREAM, 192)
		_text(I18n.upper(I18n.t("{n} hökmdar", {"n": int(c.rulers)})), Vector2(cx, 479), 17, CREAM, 112)
		_text(I18n.t("{n} hökmdar zəmanətli", {"n": int(c.rulers)}), Vector2(cx, 669), 17, CREAM, 196)
		if i == 1:
			var off := roundi((1.0 - float(c.cost) / (float(c.rulers) * small_cost)) * 100.0)
			_text(I18n.upper(I18n.t("{p}% endirim", {"p": off})), Vector2(cx, 403), 15, CREAM, 136)
		elif i == 2 and int(c.get("epicAtLeast", 0)) > 0:
			_text(I18n.upper(I18n.t("{n} Epik zəmanətli", {"n": int(c.epicAtLeast)})), Vector2(cx, 408), 12, CREAM, 96)
		var buy := _bare(_content, _c(specs[i][2]), func(): _ask_chest(id))
		buy.name = "Open_" + id
		_label_on(buy, I18n.upper(_num(int(c.cost)) + " Qut") if why == "" else I18n.upper(I18n.t("Bağlıdır")), buy.size / 2.0 / _u, 21, CREAM, specs[i][2].size.x * 0.8)
		if why != "":
			buy.modulate = Color(0.6, 0.58, 0.55)

	# the odds of the chosen chest
	var ch := _chest(chosen_chest)
	_picture(_content, "st_levels", _c(Rect2(22, 797, 712, 496)))
	_text(I18n.upper(I18n.t("Nadirlik və ehtimal")), Vector2(378, 825), 22, LABEL_GOLD, 330)
	_text(I18n.t("{chest}: hər hökmdar bu ehtimalla çıxır", {"chest": I18n.t(CHEST_NAMES.get(String(ch.get("id", "")), ""))}), Vector2(378, 877), 17, CREAM, 620)
	var odds: Array = ch.get("odds", [0, 0, 0])
	var names := ["Sıradan", "Nadir", "Epik"]
	for k in 3:
		var x := 192.0 + 186.0 * k
		_text(I18n.t("{n}-ci hökmdar", {"n": k + 1}) if k != 1 else I18n.t("{n}-ci hökmdar", {"n": 2}), Vector2(x, 948), 13, SOFT, 140)
		_text(I18n.upper(I18n.t(names[k])), Vector2(x, 1086), 19, RARITY_COLORS[k], 140)
		var pct := _text("%d%%" % int(odds[k]), Vector2(x, 1114), 24, CREAM, 120)
		pct.name = "Odds%d" % k
	var main := _bare(_content, _c(Rect2(219, 1178, 323, 56)), func(): _ask_chest(String(ch.get("id", ""))))
	main.name = "OpenChosen"
	_label_on(main, I18n.upper(I18n.t("Sandıq aç")) + " · " + _num(int(ch.get("cost", 0))) + " QUT", main.size / 2.0 / _u, 20, CREAM, 290)
	if why != "":
		main.modulate = Color(0.6, 0.58, 0.55)
	var guarantee := int(ch.get("epicAtLeast", 0))
	var foot := I18n.t("* Səndə olan hökmdar çıxmır. Hamısı səndədirsə, Qut geri qaytarılır.")
	if guarantee > 0:
		foot = I18n.t("* {n} Epik zəmanətlidir.", {"n": guarantee}) + " " + foot
	_text(foot, Vector2(378, 1259), 14, SOFT, 640, 2)
	return 1300.0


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
		var r: Dictionary = await Store.wallet_act("chest", {"id": id})
		if not r.ok:
			_say(r.error)
			return
		_show_drops(I18n.t("Sandıq açıldı!"), r.result.get("drops", []), int(r.result.get("refund", 0))))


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
		var strip := I18n.t("+{n} bonus", {"n": _num(int(p.bonus))}) if int(p.get("bonus", 0)) > 0 else I18n.t("= {n} kiçik sandıq", {"n": int(total / small)})
		var st := Home.outlined(I18n.upper(strip), 15.0 * _u, SOFT, 170.0 * _u)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		st.position = _c(Rect2(x + 28, y + 80, 0, 0)).position - Vector2(0, st.size.y / 2.0)
		_content.add_child(st)
		if best:
			_text(I18n.upper(I18n.t("Ən sərfəli")), Vector2(x + 166, y + 6), 14, CREAM, 112)
		var b := _bare(_content, _c(Rect2(x + 64, y + 141, 218, 48)), func(): Store.buy(p))
		b.name = "Buy_" + String(p.id)
		_label_on(b, Store.qut_price_text(p), b.size / 2.0 / _u, 22, CREAM, 180)
	_text("✓ " + I18n.t("Təhlükəsiz ödəniş: Google Play və ya itch.io · Qut hesabına dərhal əlavə olunur"), Vector2(378, 1262), 14, SOFT, 680, 2)
	return 1290.0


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
	_text(I18n.t("Bu həftənin hökmdarlarını Qut ilə birbaşa al! Hər həftə yeni üçlük."), Vector2(378, 345), 19, CREAM, 600, 2)
	var rot := _rot()
	var timer := _picture(_content, "st_timer", _c(Rect2(268, 388, 226, 40)))
	_timer_label = Home.outlined(_time_left_text() if not rot.is_empty() else "…", 16.0 * _u, CREAM, 180.0 * _u)
	_timer_label.position = Vector2(34 * _u, 20 * _u - _timer_label.size.y / 2.0)
	timer.add_child(_timer_label)
	var civs: Array = rot.get("civs", [])
	var level := int(rot.get("level", 3))
	var price := int(rot.get("price", 0))
	# card: picture, rect, badge centre, portrait box, name centre, medallion centre, unit text x, button
	var slots := [
		["st_kcard", Rect2(25, 503, 226, 565), Vector2(111, 21), Rect2(4, 36, 218, 304), 366.0, Vector2(42, 447), 80.0, Rect2(14, 494, 196, 51)],
		["st_kcard_hot", Rect2(258, 464, 241, 604), Vector2(119, 59), Rect2(10, 76, 222, 304), 404.0, Vector2(51, 480), 88.0, Rect2(22, 528, 195, 48)],
		["st_kcard", Rect2(505, 503, 226, 565), Vector2(111, 21), Rect2(4, 36, 218, 304), 366.0, Vector2(42, 447), 80.0, Rect2(14, 494, 196, 51)]]
	for i in mini(3, civs.size()):
		var civ := String(civs[i])
		var s: Array = slots[i]
		var r: Rect2 = s[1]
		var o := r.position
		var card := _picture(_content, s[0], _c(r))
		card.name = "King_" + civ
		var badge_c: Vector2 = s[2]
		_text(I18n.upper(I18n.t("Epik")), o + badge_c, 17, CREAM, 70)
		var pr: Rect2 = s[3]
		var pic_b := _picture_button(_content, "", _c(Rect2(o + pr.position, pr.size)), func(): RulerSheet.open(self, civ, level - 1))
		pic_b.name = "Portrait_" + civ
		var kp := "res://art/kings/%s_%d.webp" % [civ, level - 1]
		pic_b.texture_normal = load(kp) if ResourceLoader.exists(kp) else MapArt.portrait(civ)
		pic_b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		var names: Array = Data.rulers[civ].get(I18n.lang, Data.rulers[civ].az)
		_text(I18n.upper(String(names[level - 1])), Vector2(o.x + r.size.x / 2.0, o.y + float(s[4]) - 6.0), 22, CREAM, r.size.x - 30.0, 2)
		_text(I18n.civ_short(civ), Vector2(o.x + r.size.x / 2.0, o.y + float(s[4]) + 30.0), 13, SOFT, r.size.x - 30.0)
		var army: Array = Rules.army_of(civ)
		var unit := String(army[mini(level - 1, army.size() - 1)]) if not army.is_empty() else ""
		var mc: Vector2 = s[5]
		var art := RulerSheet.art(civ, unit, level) if unit != "" else null
		if art != null:
			_picture_tex(art, _c(Rect2(o + mc - Vector2(21, 21), Vector2(42, 42))))
		var ux: float = s[6]
		var l1 := Home.outlined(I18n.t("{n}-ci birlik:", {"n": 9 + level}), 14.0 * _u, SOFT, 130.0 * _u)
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l1.position = _c(Rect2(o.x + ux, o.y + mc.y - 11, 0, 0)).position - Vector2(0, l1.size.y / 2.0)
		_content.add_child(l1)
		var l2 := Home.outlined(I18n.unit_name(unit, civ) if unit != "" else "", 16.0 * _u, CREAM, (r.size.x - ux - 12.0) * _u)
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l2.position = _c(Rect2(o.x + ux, o.y + mc.y + 11, 0, 0)).position - Vector2(0, l2.size.y / 2.0)
		_content.add_child(l2)
		var br: Rect2 = s[7]
		var mine := Store.owns(civ, level)
		var b := _bare(_content, _c(Rect2(o + br.position, br.size)), func(): _ask_rotation(civ, level, price))
		b.name = "BuyKing_" + civ
		_label_on(b, I18n.upper(I18n.t("Səndə")) if mine else _num(price) + " QUT", b.size / 2.0 / _u, 21, TURQ if mine else CREAM, br.size.x * 0.8)
		if mine:
			b.modulate = Color(0.7, 0.7, 0.7)
	if civs.size() >= 3:
		_text(I18n.upper(I18n.t("Həftənin seçimi")), Vector2(378, 487), 15, Color("3a2408"), 140)
	if civs.is_empty():
		_text("⟳  " + I18n.t("Yüklənir…"), Vector2(378, 760), 19, SOFT, 600)

	# every ruler for real money
	var row := _picture(_content, "st_row_plain", _c(Rect2(41, 1090, 673, 67)))
	row.name = "AllRulersRow"
	var t1 := Home.outlined(I18n.t("Bütün hökmdarlar"), 18.0 * _u, LABEL_GOLD, 480.0 * _u)
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t1.position = Vector2(24 * _u, 22 * _u - t1.size.y / 2.0)
	row.add_child(t1)
	var t2 := Home.outlined(I18n.t("İstənilən dövlətin hökmdarını birbaşa al"), 14.0 * _u, SOFT, 500.0 * _u)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t2.position = Vector2(24 * _u, 46 * _u - t2.size.y / 2.0)
	row.add_child(t2)
	var go := _picture_button(_content, "st_btn_gold", _c(Rect2(41 + 577, 1090 + 12, 87, 43)), _to_rulers)
	go.name = "ToRulers"
	_label_on(go, I18n.upper(I18n.t("Bax")), Vector2(43.5, 21.5), 18, CREAM, 70)
	_text("✓ " + I18n.t("Alınan hökmdar dərhal kolleksiyana əlavə olunur və öz xüsusi birliyini açır."), Vector2(378, 1196), 15, SOFT, 660, 2)
	return 1230.0


func _ask_rotation(civ: String, level: int, price: int) -> void:
	if Store.owns(civ, level):
		RulerSheet.open(self, civ, level - 1)
		return
	if not Net.logged_in():
		Store.login_required.emit()
		return
	if Store.qut() < price:
		_say(I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": _num(price)}))
		set_tab("qut")
		return
	var names: Array = Data.rulers[civ].get(I18n.lang, Data.rulers[civ].az)
	_confirm(I18n.t("{name} ({civ}) alınsın? {n} Qut xərclənəcək.", {"name": String(names[level - 1]), "civ": I18n.civ_short(civ), "n": _num(price)}), I18n.t("Al"), func():
		var r: Dictionary = await Store.wallet_act("rotation", {"civId": civ})
		if not r.ok:
			_say(r.error)
			return
		_show_drops(I18n.t("Hökmdar səndədir!"), [{"civId": civ, "level": level}], 0))


func _to_rulers() -> void:
	RulerStore.return_to_scene = "store"
	App.go("rulers")


# ---------- Pulsuz ----------


func _tab_free() -> float:
	_plaque("st_plaque_navy", Rect2(218, 262, 318, 60), I18n.t("Pulsuz mükafatlar"))
	_text(I18n.t("Hər gün daxil ol, oyna və səviyyə keçərək Qut qazan!"), Vector2(378, 341), 19, CREAM, 640, 2)
	var w: Dictionary = Store.wallet
	var y := 392.0
	# the login calendar
	_panel(Rect2(24, y + 20, 708, 280))
	_wing(Rect2(216, y, 329, 54), I18n.t("Günlük giriş"))
	_text(I18n.t("7 günlük mükafatlar"), Vector2(378, y + 66), 17, SOFT, 400)
	var d: Dictionary = w.get("daily", {})
	var rewards: Array = d.get("rewards", Store.data.get("qut", {}).get("daily", [10, 15, 20, 25, 35, 50, 100]))
	var next := int(d.get("next", 1))
	var claimed_today := bool(d.get("claimedToday", false))
	var y0 := y + 104.0
	for i in 7:
		var day := i + 1
		var done := day < next or (claimed_today and next == 1)
		var today := not claimed_today and day == next and Net.logged_in() and not d.is_empty()
		var cx := 87.0 + 96.5 * i
		var pic := "st_tile_7" if day == 7 else ("st_tile_today" if today else ("st_tile_done" if done else "st_tile_next"))
		var r := Rect2(cx - 44, y0, 88, 171)
		if day == 7:
			r = Rect2(cx - 50, y0 - 8, 104, 189)
		elif today:
			r = Rect2(cx - 45, y0 - 16, 90, 196)
		var tile := _picture_button(_content, pic, _c(r), func(): _claim_daily(today))
		tile.name = "Day%d" % day
		if day == 7 and done:
			tile.modulate = Color(0.62, 0.6, 0.58)
		_text(I18n.t("Gün {n}", {"n": day}), Vector2(cx, y0 + 21), 17, LABEL_GOLD if today else CREAM, 80)
		_text("+%d Qut" % int(rewards[i]), Vector2(cx, y0 + (120 if day == 7 else 118)), 17, CREAM, 84)
		if day == 7:
			_text(I18n.upper(I18n.t(CHEST_NAMES.get(String(d.get("chest", "small")), "Kiçik sandıq"))), Vector2(cx, y0 + 140), 10, SOFT, 92)
			_text(I18n.upper(I18n.t("{n}-ci gün", {"n": 7})), Vector2(cx, y0 + 168), 12, CREAM, 76)
		if today:
			_text(I18n.upper(I18n.t("Bu gün")), Vector2(cx, y0 - 7), 13, Color("3a2408"), 72)
			_text(I18n.upper(I18n.t("Al")), Vector2(cx, y0 + 149), 18, CREAM, 70)
		elif done:
			_text(I18n.upper(I18n.t("Alındı")), Vector2(cx, y0 + 150), 13, SOFT, 80)

	# the level and the day's missions
	var y2 := y + 330.0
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
	if not Net.logged_in():
		_text(I18n.t("Mükafatları almaq üçün hesaba daxil ol"), Vector2(378, ry + 20), 17, LABEL_GOLD, 600)
		ry += 30.0
	_text("✓ " + I18n.t("Pulsuz mükafatlar hər gün Bakı vaxtı ilə 00:00-da yenilənir"), Vector2(378, ry + 34), 14, SOFT, 660, 2)
	return ry + 60.0


## A row: the badge or icon, the text, the count on the right, the bar, AL (gold when it can be taken)
func _row(y: float, icon: String, badge_text: String, text: String, count: String, frac: float, can: bool, cb: Callable, id: String) -> void:
	var row := _picture(_content, "st_row", _c(Rect2(41, y, 673, 67)))
	row.name = id
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var ic := _picture(row, icon, Rect2(Vector2(11, 7) * _u, Vector2(54, 54) * _u))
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
		if can:
			cb.call()
		elif not Net.logged_in():
			Store.login_required.emit())
	b.name = "Take"
	_label_on(b, I18n.upper(I18n.t("Al")), Vector2(43.5, 21.5), 18, CREAM if can else Color("d8d8d8"), 70)


func _claim_daily(today: bool) -> void:
	if not Net.logged_in():
		Store.login_required.emit()
		return
	if not today:
		return
	var r: Dictionary = await Store.wallet_act("daily")
	if not r.ok:
		_say(r.error)
		return
	var drops: Array = r.result.get("drops", [])
	if not drops.is_empty():
		_show_drops(I18n.t("Gün {n}: +{q} Qut və pulsuz sandıq!", {"n": int(r.result.day), "q": int(r.result.qut)}), drops, 0)
	else:
		_say(I18n.t("+{q} Qut", {"q": int(r.result.get("qut", 0))}))


func _claim(path: String, body: Dictionary) -> void:
	var r: Dictionary = await Store.wallet_act(path, body)
	if not r.ok:
		_say(r.error)
		return
	_say(I18n.t("+{q} Qut", {"q": int(r.result.get("qut", 0))}))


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


## What came out: each ruler with its picture, rarity and state; Qut given back for what was left out
func _show_drops(title: String, drops: Array, refund: int) -> void:
	var o := _overlay()
	var cols := clampi(drops.size(), 1, 5)
	var h := 330.0 if not drops.is_empty() else 220.0
	var at := _modal_panel(o, h)
	var t := Home.outlined(I18n.upper(title), 26.0 * _u, LABEL_GOLD, 600.0 * _u)
	t.position = at + Vector2(338 * _u - t.size.x / 2.0, 46 * _u - t.size.y / 2.0)
	o.add_child(t)
	var cw := minf(120.0, 600.0 / cols)
	var x0 := 338.0 - cw * cols / 2.0
	for i in drops.size():
		var dr: Dictionary = drops[i]
		var civ := String(dr.get("civId", ""))
		var lvl := int(dr.get("level", 1))
		var cx := x0 + cw * (i + 0.5)
		var kp := "res://art/kings/%s_%d.webp" % [civ, lvl - 1]
		var tex: Texture2D = load(kp) if ResourceLoader.exists(kp) else MapArt.portrait(civ)
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.position = at + Vector2(cx - cw / 2.0 + 4, 76) * _u
		pic.size = Vector2(cw - 8, cw - 8) * _u
		o.add_child(pic)
		var rn := Home.outlined(I18n.upper(I18n.t(["Sıradan", "Nadir", "Epik"][clampi(lvl - 1, 0, 2)])), 13.0 * _u, RARITY_COLORS[clampi(lvl - 1, 0, 2)], (cw - 6) * _u)
		rn.position = at + Vector2(cx * _u - rn.size.x / 2.0, (76 + cw + 4) * _u)
		o.add_child(rn)
		var cn := Home.outlined(I18n.civ_short(civ), 13.0 * _u, CREAM, (cw - 6) * _u)
		cn.position = at + Vector2(cx * _u - cn.size.x / 2.0, (76 + cw + 24) * _u)
		o.add_child(cn)
	var note := ""
	if refund > 0:
		note = I18n.t("Hökmdar qalmadı: {n} Qut geri qaytarıldı", {"n": _num(refund)})
	elif drops.is_empty():
		note = I18n.t("Hökmdar qalmadı")
	if note != "":
		var nl := Home.outlined(note, 16.0 * _u, TURQ, 600.0 * _u)
		nl.position = at + Vector2(338 * _u - nl.size.x / 2.0, (h - 100) * _u)
		o.add_child(nl)
	var ok := _picture_button(o, "on_gold", Rect2(at + Vector2(233, h - 78) * _u, Vector2(210, 64) * _u), _close_modal)
	ok.name = "Done"
	_label_on(ok, I18n.upper(I18n.t("Oldu")), Vector2(105, 32), 23, CREAM, 160)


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
