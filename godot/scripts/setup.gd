class_name Setup
extends Control
## "Oyunu qur": step 1 – map size, map type, victory, rivals, difficulty;
## step 2 – the state (a grid of flags) and one of its three rulers.
## On one phone ("hotseat") the players tap their states in turn (2–8).
## Online: "create" adds the number of people, alliances and the turn time and makes a game on the
## server; "join" (a friend's code) only picks the state and ruler – the host made the settings.

## friends to invite once the room is made (the online screen's "Dəvət et")
static var invite_after: Array = []
static var mode := "ai" ## ai, hotseat, create, join; in a waiting room: seat (my state/ruler), room (host: settings)
static var join_code := ""
static var preselect := "" ## a roster ruler id to start with (the ruler page's "Bu hökmdarla oyna")
static var room := {} ## the waiting room (Lobby's game summary) for the seat / room modes
## what the page held when the player went to the store from it; put back on return (same mode / code)
static var _resume := {}
const RESUME_KEYS := ["step", "size_id", "map_type", "win_mode", "score_limit", "difficulty", "rivals", "sel", "picked", "ruler_pick", "roster_pick", "civ_filter", "humans", "team_size", "dip_mode", "turn_seconds", "visibility", "room_name", "same_civs"]

const SHOWN_UNITS := ["warrior", "spearman", "archer", "rider", "horseArcher", "catapult", "boat", "ship", "bigShip"]
const BRANCH_LIST := ["economy", "riding", "forest", "mining", "navy", "state"]

var step := 0
var size_id := "medium"
var map_type := "pangea"
var win_mode := "score"
var score_limit := 5000
var difficulty := "normal"
var rivals := 3
var sel := "mamluk"
var picked: Array = ["europeanHuns"]
var ruler_pick := {} ## civ -> 0..2
var roster_pick := {} ## civ -> roster ruler id (the 10+1 army)
var civ_filter := "" ## the ruler grid: only this state's rulers ("" = every owned ruler)
var humans := 2 ## online: people in the game
var team_size := 0 ## online: people per alliance, 0 = everyone for themselves
var dip_mode := "simple" ## diplomacy: "simple" / "alliance" (Elçilik, Andlaşma open) / "noAlliance" (war only)
var turn_seconds := 180
var visibility := "public" ## online: "public" = in the games list for anyone, "private" = hidden: a password or the code
var room_name := "" ## online: the room's name in the games list ("" = the host's name)
var same_civs := false ## online: several players may sit with the same state (and ruler)
var room_pass := "" ## online, hidden room: its password (never kept anywhere)
var _room_locked := false ## room mode: the waiting room already has a password
var busy := false
var error := ""
var _body: VBoxContainer
var _bottom: VBoxContainer
var _active_group: VBoxContainer


## the ruler cards' frames by rarity: Standart, Nadir, Epik, Əfsanəvi
const RARITY_FRAME := [Color("a8a39b"), Color("4aa3ff"), Color("b05cff"), Color("ff8c1a")]


func _ready() -> void:
	_seen_bottom = false
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if mode == "hotseat":
		picked = ["aztec", "mamluk"]
		rivals = 1
	if mode == "create":
		rivals = 0
	if mode == "join":
		step = 1
	# against the computer, a new player starts on Asan (or on the difficulty they chose themselves)
	if mode == "ai" and App.is_new_player():
		var mine_d := App.picked_difficulty()
		difficulty = mine_d if mine_d != "" else "easy"
	if mode == "seat" or mode == "room":
		_load_room()
	_restore_resume()
	# only owned states are listed: start on one of them
	var mine := owned_civs()
	if not mine.is_empty() and not mine.has(sel) and mode != "seat":
		sel = String(mine[0])
	if mode == "hotseat":
		picked = picked.filter(func(c): return mine.has(c))
	if preselect != "" and Data.roster.has(preselect) and Store.owns_ruler(preselect):
		var pr: Dictionary = Data.roster[preselect]
		sel = String(pr.civId)
		roster_pick[sel] = preselect
		var leg = pr.get("legacy")
		if leg is String:
			ruler_pick[sel] = int(String(leg).split(":")[1]) - 1
	preselect = ""
	# a purchase (or the account's gifts) arriving redraws the rulers; store messages show under them
	Store.changed.connect(_on_store_changed)
	Store.message.connect(_on_store_message)
	Store.sync_account()
	_build()


static func _icon(name: String, sz := 20.0) -> TextureRect:
	var r := TextureRect.new()
	r.texture = MapArt.icon(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(sz, sz)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _icon_line(icon_name: String, text: String, sz := 16, col := UiKit.TEXT, bold := false) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_icon(icon_name, 19))
	var l := UiKit.label(text, sz, col, bold)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	return h


func _size() -> Dictionary:
	for m in Data.game.mapSizes:
		if m.id == size_id:
			return m
	return Data.game.mapSizes[1]


func _seats() -> int:
	if mode == "hotseat":
		return picked.size()
	return humans if (mode == "create" or mode == "room") else 1


## seat / room: start from what the waiting room has now
func _load_room() -> void:
	var st: Dictionary = room.get("settings", {})
	size_id = String(st.get("sizeId", size_id))
	map_type = String(st.get("mapType", map_type))
	win_mode = String(st.get("winMode", win_mode))
	score_limit = int(st.get("scoreLimit", score_limit))
	difficulty = String(st.get("difficulty", difficulty))
	rivals = int(st.get("aiCount", 0))
	humans = int(st.get("maxHumans", humans))
	team_size = int(st.get("teamSize", 0)) if st.get("teamSize") != null else 0
	dip_mode = String(st.get("diplomacyMode", "simple")) if st.get("diplomacyMode") != null else "simple"
	turn_seconds = int(st.get("turnSeconds", turn_seconds))
	visibility = String(st.get("visibility", visibility))
	room_name = String(st.get("name", "")) if st.get("name") != null else ""
	_room_locked = bool(room.get("locked", false))
	same_civs = st.get("sameCivs", false) == true
	for x in room.get("seats", []):
		if x.get("isYou", false):
			sel = String(x.civId)
			if x.get("ruler") != null:
				ruler_pick[sel] = int(x.ruler)
			if x.get("rulerId") is String:
				roster_pick[sel] = String(x.rulerId)
	step = 1 if mode == "seat" else 0


## The states this player can sit with: any of its three rulers owned (the free ones, purchases,
## gifts; premium owns all). The pick screen lists only these; the rest are in the store.
static func owned_civs() -> Array:
	return Data.civ_ids.filter(func(c): return not Store.owned_rulers(String(c)).is_empty())


func _restore_resume() -> void:
	if _resume.is_empty():
		return
	var saved := _resume
	_resume = {}
	if saved.get("mode") != mode or saved.get("join_code") != join_code:
		return
	for k in RESUME_KEYS:
		if saved.has(k):
			set(k, saved[k])


## "More rulers in the store": remember this page, open the store, come back here
func _open_store() -> void:
	var saved := {"mode": mode, "join_code": join_code}
	for k in RESUME_KEYS:
		var v = get(k)
		saved[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	_resume = saved
	StoreScreen.return_to_scene = "setup"
	StoreScreen.tab = "kings"
	App.go("store")


func _max_ai() -> int:
	return maxi(0, int(_size().maxRivals) + 1 - _seats())


## A state starts with its strongest ruler that this player owns (Store), else the first one
static func default_ruler(id: String) -> int:
	return maxi(0, Store.best_ruler(id))


func _ruler(id: String) -> int:
	var rid := _rid(id)
	if rid != "":
		var leg = Data.roster[rid].get("legacy")
		if leg is String:
			return int(String(leg).split(":")[1]) - 1
	return ruler_pick.get(id, default_ruler(id))


## The roster ruler this state's player leads with: the one picked if still owned, else the owned one that
## matches the old level, else the first owned one; "" = none owned
func _rid(id: String) -> String:
	var mine := Store.owned_rulers(id)
	if mine.is_empty():
		return ""
	var want = roster_pick.get(id)
	if want is String and mine.has(want):
		return want
	var lvl := int(ruler_pick.get(id, default_ruler(id))) + 1
	for x in mine:
		if Data.roster[x].get("legacy") == "%s:%d" % [id, lvl]:
			return x
	return String(mine[0])


## The name of the ruler leading this state for this player
func _king_name(id: String) -> String:
	var rid := _rid(id)
	if rid != "":
		return I18n.ruler_name({"civId": id, "rulerId": rid, "ruler": _ruler(id)})
	var names: Array = Data.rulers[id].get(I18n.lang, Data.rulers[id].az)
	return String(names[_ruler(id)])


## A random roster ruler of this state for the computer (any of them: they are equal in strength)
static func ai_ruler(id: String) -> String:
	var list := []
	for x in Data.roster:
		if Data.roster[x].civId == id and Data.roster[x].has("unitType"):
			list.append(x)
	return String(list[randi() % list.size()]) if not list.is_empty() else ""


func _on_store_changed() -> void:
	if is_inside_tree() and not busy:
		_rebuild_keep_scroll()


## Redraw in place: keep the page where the player scrolled it
func _rebuild_keep_scroll() -> void:
	var psc := find_child("PageScroll", true, false) as ScrollContainer
	var y := psc.scroll_vertical if psc != null else 0
	_build()
	if y > 0:
		_restore_scroll(y)


func _restore_scroll(y: int) -> void:
	# after the new page has its size, or the scroll range would clamp y to 0
	await get_tree().process_frame
	var psc := find_child("PageScroll", true, false) as ScrollContainer
	if psc != null:
		psc.scroll_vertical = y


func _on_store_message(t: String) -> void:
	error = t
	if is_inside_tree():
		_rebuild_keep_scroll()


func _build() -> void:
	var titles := {"ai": "Oyunu qur", "hotseat": Layout.one_device(), "create": "Oyun yarat", "join": "Oyuna qoşul", "seat": "Dövləti dəyiş", "room": "Otaq ayarları"}
	# the yurt frame on a phone and a PC alike
	var parts := UiKit.nav_page(self, UiKit.nav_section(self), I18n.t(titles[mode]), _back, {"qut_pill": mode in ["ai", "hotseat", "create"], "page": "%s:%d" % [mode, step]})
	_body = parts[0]
	_body.mouse_filter = Control.MOUSE_FILTER_PASS
	_bottom = parts[1]
	if step == 0 and mode in ["ai", "hotseat", "create"]:
		# a game here: against the computer or friends on one device (the home screen's "Yeni oyun"
		# opens this screen); what the mode is, in plain words, under the switch
		var about := I18n.t("Başqa oyunçularla internetlə oynayırsan, turları server hesablayır. Əvvəl xəritəni və qaydaları seç, növbəti addımda dövlətini və hökmdarını seçəcəksən.")
		if mode == "ai":
			about = I18n.t("Tək oynayırsan: bütün rəqiblərini kompüter idarə edir. İnternet lazım deyil.")
		elif mode == "hotseat":
			about = I18n.t("2–8 nəfər bir cihazda növbə ilə oynayır: hər kəs öz növbəsində əmrlərini verir və cihazı növbəti oyunçuya ötürür. İstəsəniz, kompüter rəqiblər də əlavə edə bilərsiniz. İnternet lazım deyil.")
		var intro := PanelContainer.new()
		intro.name = "ModeBox"
		intro.add_theme_stylebox_override("panel", Yurt.section_box(18.0))
		var iv := VBoxContainer.new()
		iv.add_theme_constant_override("separation", 8)
		intro.add_child(iv)
		if mode == "create":
			iv.add_child(Yurt.section(I18n.t("Yeni onlayn oyun"), 22.0))
		else:
			var sw := Yurt.tabs([["ai", I18n.t("Kompüterə qarşı")], ["hotseat", I18n.t(Layout.one_device())]], mode, func(id):
				if id != mode:
					mode = id
					step = 0
					App.go("setup"), 50.0)
			sw.name = "ModeSwitch"
			iv.add_child(sw)
		var al := UiKit.label(about, 15, Yurt.SOFT)
		iv.add_child(al)
		_body.add_child(intro)
	if step == 0:
		_settings()
	else:
		_states()


func _back() -> void:
	if mode == "seat" or mode == "room":
		App.go("lobby")
	elif step == 1 and mode != "join":
		step = 0
		_build()
	else:
		App.go("online" if mode == "create" or mode == "join" else "home")


func _section(text: String) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the carved yurt box with its title between two wings, like the mock-ups
	card.add_theme_stylebox_override("panel", Yurt.section_box(20))
	_active_group = VBoxContainer.new()
	_active_group.add_theme_constant_override("separation", 10)
	card.add_child(_active_group)
	_active_group.add_child(Yurt.section(text, 22))
	_body.add_child(card)


func _pills(items: Array, current, cb: Callable) -> void:
	var host: Control = _active_group if _active_group != null else _body
	# up to four short choices: one row of yurt tabs (gold = chosen)
	# equal-width tabs: three of 12 letters ("NO ALLIAN…") and four of 6 ("NORM", "KHAG") did not fit a
	# phone, so the longest one times the count must stay short too
	var longest := 0
	for it in items:
		longest = maxi(longest, String(it[1]).length())
	var short := items.size() <= 4 and longest <= 12 and longest * items.size() <= 22
	if short:
		var row := Yurt.tabs(items.map(func(it): return [str(it[0]), it[1]]), str(current), func(id: String):
			for it in items:
				if str(it[0]) == id:
					cb.call(it[0])
			_build(), 50)
		host.add_child(row)
		return
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	for it in items:
		var b := UiKit.button(it[1], func(): cb.call(it[0]); _build(), "tab_on" if it[0] == current else "second")
		b.custom_minimum_size = Vector2(76, 52)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		f.add_child(b)
	host.add_child(f)


func _note(text: String) -> void:
	var note := UiKit.label(text, 16, UiKit.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _active_group != null:
		_active_group.add_child(note)
	else:
		_body.add_child(note)


func _settings() -> void:
	_section(I18n.t("Xəritə ölçüsü"))
	_pills(Data.game.mapSizes.map(func(m): return [m.id, "%s %d×%d" % [I18n.t(m.name), m.size, m.size]]), size_id, func(id):
		size_id = id
		var sz: int = _size().size
		score_limit = 3000 if sz <= 12 else (5000 if sz <= 16 else (8000 if sz <= 20 else 12000))
		rivals = mini(rivals, _max_ai()))
	_section(I18n.t("Xəritə tipi"))
	_pills(Data.game.mapTypes.map(func(m): return [m.id, I18n.t(m.name)]), map_type, func(id): map_type = id)
	for mt in Data.game.mapTypes:
		if mt.id == map_type:
			_note(I18n.t(mt.text))
	_section(I18n.t("Qələbə"))
	_pills(Data.game.winModes.map(func(m): return [m.id, I18n.t(m.name)]), win_mode, func(id): win_mode = id)
	if win_mode == "score":
		_pills(Data.game.scoreLimits.map(func(n): return [n, str(n)]), score_limit, func(n): score_limit = n)
	for wm in Data.game.winModes:
		if wm.id == win_mode:
			_note(I18n.t(wm.text) + (". " + I18n.t("Müttəfiqlər birlikdə qalib gəlir.") if dip_mode != "noAlliance" else "."))
	_section(I18n.t("Diplomatiya modu"))
	_pills([["simple", I18n.t("Sadə")], ["alliance", I18n.t("İttifaq")], ["noAlliance", I18n.t("İttifaqsız")]], dip_mode, func(id): dip_mode = id)
	_note(_dip_note(dip_mode))
	if mode == "create" or mode == "room":
		_online_settings()
	_section(I18n.t("Rəqiblər") if mode == "ai" else I18n.t("Kompüter rəqiblər"))
	var lo := 1 if mode == "ai" else 0
	rivals = clampi(rivals, lo, _max_ai())
	var nums := []
	for n in range(lo, _max_ai() + 1):
		nums.append([n, str(n)])
	_pills(nums, rivals, func(n): rivals = n)
	if rivals > 0:
		_section(I18n.t("Kompüterin çətinliyi"))
		_pills(Data.game.difficulties.map(func(d): return [d.id, I18n.t(d.name)]), difficulty, func(id):
			difficulty = id
			if mode == "ai" and App.is_new_player():
				App.pick_difficulty(id))
		if mode == "ai" and App.is_new_player():
			for d in Data.game.difficulties:
				if d.id == "easy":
					var rec := UiKit.label(I18n.t(d.name) + ": " + I18n.t("Yeni oyunçu üçün tövsiyə olunur"), 16, UiKit.GOLD, true)
					rec.name = "NewPlayerTip"
					rec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					(_active_group if _active_group != null else _body).add_child(rec)
		for d in Data.game.difficulties:
			if d.id == difficulty:
				_note(I18n.t(d.text))
	if mode == "room":
		if error != "":
			_bottom.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
		_bottom.add_child(UiKit.button(I18n.t("Yadda saxla"), _save_room, "main", not busy))
	else:
		if error != "":
			_bottom.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
		var go := UiKit.button(I18n.t("Davam et"), _continue, "main")
		go.name = "Continue"
		_bottom.add_child(go)
		_scroll_gate.call_deferred(go)


## The settings run past the panel: a fading edge and a bobbing "Aşağı sürüşdür ▼" sit at the
## panel's foot while there is more below (a tap scrolls a screen down), and "Davam et" opens only
## once the player has seen the bottom (or when everything fits). Seen once, it stays open.
static var _seen_bottom := false


func _scroll_gate(go: Button) -> void:
	var sc := find_child("PageScroll", true, false) as ScrollContainer
	if sc == null or not is_instance_valid(go):
		return
	var hint := Control.new()
	hint.name = "ScrollHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# over the scroll's foot (the scroll sits in a VBox, so the hint hangs on the screen itself)
	add_child(hint)
	var fade := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.11, 0.07, 0.04, 0.0))
	gr.set_color(1, Color(0.09, 0.055, 0.03, 0.97))
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 64
	fade.texture = gt
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_child(fade)
	var more := Button.new()
	more.name = "ScrollMore"
	more.focus_mode = Control.FOCUS_NONE
	more.text = "▼  " + I18n.t("Aşağı sürüşdür") + "  ▼"
	more.add_theme_font_size_override("font_size", 17)
	var ms := StyleBoxFlat.new()
	ms.bg_color = Color("2b1a0e")
	ms.border_color = Color("c9963f")
	ms.set_border_width_all(2)
	ms.set_corner_radius_all(18)
	ms.shadow_color = Color(0, 0, 0, 0.5)
	ms.shadow_size = 6
	ms.content_margin_left = 22
	ms.content_margin_right = 22
	ms.content_margin_top = 6
	ms.content_margin_bottom = 7
	for st in ["normal", "hover", "pressed"]:
		more.add_theme_stylebox_override(st, ms)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		more.add_theme_color_override(c, Yurt.LABEL_GOLD)
	more.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	more.add_theme_constant_override("outline_size", 4)
	more.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	more.grow_horizontal = Control.GROW_DIRECTION_BOTH
	more.grow_vertical = Control.GROW_DIRECTION_BEGIN
	more.offset_bottom = -4
	more.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	more.pressed.connect(func():
		var tw := create_tween()
		tw.tween_property(sc, "scroll_vertical", sc.scroll_vertical + int(sc.size.y * 0.8), 0.35).set_trans(Tween.TRANS_SINE))
	hint.add_child(more)
	var bob := more.create_tween().set_loops()
	bob.tween_property(more, "offset_bottom", -12.0, 0.6).set_trans(Tween.TRANS_SINE)
	bob.tween_property(more, "offset_bottom", -4.0, 0.6).set_trans(Tween.TRANS_SINE)
	var bar := sc.get_v_scroll_bar()
	var update := func(_x = 0.0):
		if not is_instance_valid(go) or not is_instance_valid(hint) or not is_instance_valid(sc):
			return
		var r := sc.get_global_rect()
		hint.global_position = Vector2(r.position.x, r.end.y - 86.0)
		hint.size = Vector2(r.size.x, 86.0)
		var left := bar.max_value - bar.page - bar.value
		var at_end := left <= 6.0 or bar.max_value <= bar.page + 1.0
		if at_end:
			_seen_bottom = true
		hint.visible = not at_end
		var shut := not _seen_bottom
		if go.disabled != shut:
			go.disabled = shut
			var plate := go.get_node_or_null("Plate") as CanvasItem
			if plate != null:
				plate.queue_redraw()
	bar.value_changed.connect(update)
	bar.changed.connect(update)
	sc.resized.connect(update)
	sc.item_rect_changed.connect(update)
	update.call()


func _states() -> void:
	# the player picks a ruler; the state comes with the ruler (the 10+1 army)
	_section(I18n.t("Hər oyunçu üçün növbə ilə bir hökmdar seç") if mode == "hotseat" else I18n.t("Hökmdarını seç"))
	var vp := get_viewport().get_visible_rect().size
	var cols := (7 if UiKit.is_wide(self) else 5) if vp.x > vp.y else 3
	var owned_ids := owned_civs()
	if not owned_ids.is_empty() and _rid(sel) == "":
		sel = String(owned_ids[0])
	if not owned_ids.has(civ_filter):
		civ_filter = ""
	# the state is only a filter
	if owned_ids.size() > 1:
		var items := [["", I18n.t("Bütün dövlətlər")]]
		for c in owned_ids:
			items.append([c, I18n.civ_short(c)])
		var frow := HBoxContainer.new()
		frow.add_theme_constant_override("separation", 10)
		var fl := UiKit.label(I18n.t("Dövlət"), 17, UiKit.DIM)
		fl.autowrap_mode = TextServer.AUTOWRAP_OFF
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frow.add_child(fl)
		var ob := OptionButton.new()
		ob.name = "CivFilter"
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.custom_minimum_size.y = 48
		ob.add_theme_font_size_override("font_size", 17)
		Yurt.style_option(ob)
		for i in items.size():
			ob.add_item(items[i][1], i)
			if items[i][0] == civ_filter:
				ob.select(i)
		ob.item_selected.connect(func(i: int):
			civ_filter = String(items[i][0])
			_build())
		frow.add_child(ob)
		_body.add_child(frow)
	var grid := GridContainer.new()
	grid.name = "RulerGrid"
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	for c in owned_ids:
		if civ_filter != "" and c != civ_filter:
			continue
		for rid in Store.owned_rulers(c):
			grid.add_child(_ruler_card(String(c), String(rid)))
	_body.add_child(grid)
	var not_owned := 0
	for id in Data.roster:
		if not Store.owns_ruler(id):
			not_owned += 1
	if not_owned > 0:
		_body.add_child(_store_line(not_owned))
	# the rulers of the last tapped state
	var civ: Dictionary = Data.civs[sel]
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.LINE))
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	box.add_child(bv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	bv.add_child(top)
	var _ptex1 := _roster_portrait(_rid(sel)) if _rid(sel) != "" else _portrait_tex(sel, _ruler(sel))
	if _ptex1 != null:
		var pr := TextureRect.new()
		pr.texture = _ptex1
		pr.custom_minimum_size = Vector2(72, 72)
		pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		top.add_child(pr)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	# the ruler leads; the state comes with him
	tv.add_child(UiKit.title(_king_name(sel), 24, Color(civ.color).lightened(0.3)))
	tv.add_child(UiKit.label(I18n.civ_name(sel) + " · " + " · ".join(PackedStringArray(I18n.civ_strengths(sel))), 16, UiKit.DIM))
	var info_btn := UiKit.button(I18n.t("Özəlliklər"), func(): _show_civ_details(sel), "second")
	info_btn.icon = MapArt.icon("question")
	info_btn.add_theme_constant_override("icon_max_width", 26)
	info_btn.custom_minimum_size = Vector2(142, 48)
	info_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(info_btn)
	var picked_rid := _rid(sel)
	# the chosen ruler's army: the common soldiers and his own 11th
	var lvl := _ruler(sel)
	var royal := String(Data.roster[picked_rid].get("unitType", "")) if picked_rid != "" else ""
	var own: Array = [royal] if royal != "" else Rules.army_of(sel).slice(0, lvl + 1)
	var own_names := PackedStringArray()
	for ut in own:
		own_names.append(I18n.unit_name(String(ut), sel, picked_rid))
	var al := UiKit.label("⚔ " + ArmyView.count_text(sel, lvl, royal) + (" · " + ", ".join(own_names) if own_names.size() else ""), 15, UiKit.GOLD, true)
	al.name = "ArmyLine"
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# beside the short line: the full-screen sheet of this ruler (pictures of every soldier, guard, commander)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 8)
	arow.add_child(al)
	arow.add_child(RulerSheet.more_button(self, sel, lvl, royal, picked_rid))
	bv.add_child(arow)
	# the shop for this state: single levels in order, or the pack (25% off)
	var offers: Array = Store.offers_for(sel)
	if not offers.is_empty():
		var shop := HFlowContainer.new()
		shop.add_theme_constant_override("h_separation", 6)
		shop.add_theme_constant_override("v_separation", 6)
		bv.add_child(shop)
		for p in offers:
			var pp: Dictionary = p
			var why: String = Store.buy_blocker(pp)
			var what: String = I18n.t("{civ} – 3 hökmdar (səviyyə 1, 2, 3) −25%", {"civ": I18n.civ_name(sel)}) if pp.levels.size() == 3 else (I18n.t("{civ} – 2 hökmdar (səviyyə 2, 3) −25%", {"civ": I18n.civ_name(sel)}) if pp.levels.size() == 2 else I18n.t("{n}-ci hökmdar", {"n": pp.levels[0]}))
			# the pack is lit (not gold: gold is the start button); long offers wrap instead of
			# widening the panel past the edge of a phone screen
			var sb := UiKit.button("🛒 %s · %s" % [what, Store.price_text(pp)], func(): Store.buy(pp), "tab_on" if pp.levels.size() > 1 else "second", why == "")
			sb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sb.custom_minimum_size = Vector2(160, 52)
			sb.add_theme_font_size_override("font_size", 18)
			if pp.levels.size() > 1:
				sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			shop.add_child(sb)
	_bottom.add_child(box)
	var ok := (mode != "hotseat" or picked.size() >= 2) and not busy
	# every human player must sit with a ruler they own
	var locked := ""
	for cid in (picked if mode == "hotseat" else [sel]):
		if _rid(cid) == "":
			locked = cid
	if locked != "":
		ok = false
		_bottom.add_child(UiKit.label("🔒 " + I18n.t("{c}: bu hökmdar alınmayıb — mağazadan al və ya başqasını seç", {"c": I18n.civ_short(locked)}), 18, UiKit.GOLD))
	var text := I18n.t("{n} oyunçu ilə başla", {"n": picked.size()}) if mode == "hotseat" else I18n.t("{king} ilə başla", {"king": _king_name(sel)})
	if mode == "create":
		text = I18n.t("Oyun yarat")
	elif mode == "seat":
		text = I18n.t("Yadda saxla")
	elif mode == "join":
		text = I18n.t("Qoşul") + " #" + join_code
	if busy:
		text = I18n.t("Gözlə…")
	if error != "":
		_bottom.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
	_bottom.add_child(UiKit.button(text, _start, "main", ok))


## Under the states: how many more are in the store, and the way there
func _store_line(more: int) -> Control:
	var panel := PanelContainer.new()
	panel.name = "StoreLine"
	panel.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.GOLD, 0.08), 14, Color(UiKit.GOLD, 0.45)))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(row)
	var l := UiKit.label(I18n.t("Mağazada daha {n} hökmdar var", {"n": more}), 17, UiKit.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.custom_minimum_size.x = 200
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	var b := UiKit.button("🛒 " + I18n.t("Daha çox hökmdar"), _open_store, "second")
	b.name = "StoreButton"
	b.custom_minimum_size = Vector2(0, 50)
	b.add_theme_font_size_override("font_size", 17)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b)
	return panel


func _card(id: String) -> Control:
	var c: Dictionary = Data.civs[id]
	var order := picked.find(id)
	var on: bool = order >= 0 if mode == "hotseat" else id == sel
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	# MOUSE_FILTER_PASS lets finger drags scroll the ScrollContainer smoothly on phones!
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(0, 118)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UiKit.box(UiKit.PANEL2 if on else UiKit.PANEL, 16)
	if on:
		sb.border_color = Color(c.color)
		sb.set_border_width_all(3)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(v)
	var f := Home._flag(id, 62)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(f)
	var l := UiKit.label(I18n.civ_short(id), 16, Color(c.color).lightened(0.35) if on else UiKit.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	if mode == "hotseat" and order >= 0:
		var n := UiKit.label(str(order + 1), 18, UiKit.ON_GOLD, true)
		n.add_theme_stylebox_override("normal", UiKit.disc(UiKit.GOLD, 32))
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.position = Vector2(6, 6)
		n.custom_minimum_size = Vector2(32, 32)
		n.size = Vector2(32, 32)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(n)
	# Crisp PNG "?" button neatly tucked inside the top-right corner of the card
	var q := Button.new()
	q.focus_mode = Control.FOCUS_NONE
	q.mouse_filter = Control.MOUSE_FILTER_PASS
	q.icon = MapArt.icon("question")
	q.expand_icon = true
	q.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.anchor_left = 1.0
	q.anchor_right = 1.0
	q.anchor_top = 0.0
	q.anchor_bottom = 0.0
	q.offset_left = -34
	q.offset_right = -4
	q.offset_top = 4
	q.offset_bottom = 34
	for st in ["normal", "hover", "pressed"]:
		q.add_theme_stylebox_override(st, UiKit.disc(Color(0.07, 0.09, 0.2, 0.72) if st != "pressed" else UiKit.PANEL2, 30, UiKit.LINE, 5))
	q.pressed.connect(func(): _show_civ_details(id))
	b.add_child(q)
	b.pressed.connect(func(): _tap(id))
	return b


## A ruler the player holds: the portrait (or "?"), the name, the state's flag and name. Tap = lead with it.
func _ruler_card(civ_id: String, rid: String) -> Control:
	var c: Dictionary = Data.civs[civ_id]
	var r: Dictionary = Data.roster[rid]
	var order := picked.find(civ_id)
	var on: bool = (order >= 0 if mode == "hotseat" else civ_id == sel) and _rid(civ_id) == rid
	var b := Button.new()
	b.name = "Ruler_" + rid.replace(".", "_")
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.custom_minimum_size = Vector2(0, 178)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the frame says the rarity at a glance: grey Standart, blue Nadir, purple Epik, gold Əfsanəvi; the chosen card
	# has a thicker frame that glows in the same colour
	var k := CollectionScreen.rar_i(r)
	var rc: Color = RARITY_FRAME[k]
	var sb := UiKit.box(UiKit.PANEL2 if on else UiKit.PANEL, 16)
	sb.bg_color = (UiKit.PANEL2 if on else UiKit.PANEL).lerp(rc, 0.10 if on else 0.05)
	sb.border_color = rc if k > 0 or on else rc.darkened(0.15)
	sb.set_border_width_all(5 if on else (3 if k > 0 else 2))
	if on or k >= 2:
		sb.shadow_color = Color(rc, 0.75 if on else 0.35)
		sb.shadow_size = 10 if on else 5
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	# a ribbon with the rarity's name in the top corner
	var chip := UiKit.label(I18n.t(CollectionScreen.RARITY_NAMES[k]), 11, Color("1b1006") if k != 1 else Color("0b1a2c"), true)
	chip.name = "Rarity"
	var cs := StyleBoxFlat.new()
	cs.bg_color = rc
	cs.set_corner_radius_all(0)
	cs.corner_radius_top_right = 13
	cs.corner_radius_bottom_left = 10
	cs.content_margin_left = 7
	cs.content_margin_right = 7
	cs.content_margin_top = 1
	cs.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", cs)
	chip.autowrap_mode = TextServer.AUTOWRAP_OFF
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var inset := 5 if on else (3 if k > 0 else 2)
	chip.offset_right = -inset
	chip.offset_top = inset
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	b.add_child(v)
	var pic := RulerSheet.picture(_roster_portrait(rid), 84.0)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pic)
	var leg = r.get("legacy")
	var name := I18n.ruler_name({"civId": civ_id, "rulerId": rid, "ruler": int(String(leg).split(":")[1]) - 1 if leg is String else null})
	var l := UiKit.label(name, 15, Color(c.color).lightened(0.35) if on else UiKit.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_theme_constant_override("separation", 4)
	var f := Home._flag(civ_id, 22)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_child(f)
	var sl := UiKit.label(I18n.civ_short(civ_id), 12, UiKit.DIM)
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sl.autowrap_mode = TextServer.AUTOWRAP_OFF
	srow.add_child(sl)
	v.add_child(srow)
	if mode == "hotseat" and order >= 0 and on:
		var n := UiKit.label(str(order + 1), 18, UiKit.ON_GOLD, true)
		n.add_theme_stylebox_override("normal", UiKit.disc(UiKit.GOLD, 32))
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.position = Vector2(6, 6)
		n.custom_minimum_size = Vector2(32, 32)
		n.size = Vector2(32, 32)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(n)
	# the rarity's own frame art behind the card's content (Əfsanəvi without art: the gold edge); the ribbon on top
	if CollectionScreen.frame_overlay(b, k) == null and k == 3:
		CollectionScreen.legend_edge(b, 1.0, 0.0, 16.0)
	b.add_child(chip)
	b.pressed.connect(func(): _tap_ruler(civ_id, rid))
	return b


## A ruler tapped: lead with it. Hot seat: a state sits once, so another ruler of a seated state swaps in.
func _tap_ruler(civ_id: String, rid: String) -> void:
	var was := _rid(civ_id)
	roster_pick[civ_id] = rid
	if mode == "hotseat" and picked.has(civ_id) and was != rid:
		sel = civ_id
		_build()
		return
	_tap(civ_id)


## Full, wide, detailed CivDetails modal matching the full encyclopedia (army comparison, full tech tree, levels)
func _show_civ_details(id: String) -> void:
	var civ: Dictionary = Data.civs[id]
	var overlay := ColorRect.new()
	overlay.color = Color(0.03, 0.04, 0.1, 0.82)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			overlay.queue_free())
	add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var vp := get_viewport().get_visible_rect().size
	var wide := vp.x > vp.y
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(vp.x - 48.0, 960.0) if wide else vp.x - 20.0, vp.y - (56.0 if wide else 40.0))
	var sb := UiKit.box(UiKit.BG, 20, UiKit.LINE)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)

	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 12)
	panel.add_child(wrap)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 12
	wrap.add_child(sc)

	var bv := VBoxContainer.new()
	bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bv.add_theme_constant_override("separation", 8)
	bv.mouse_filter = Control.MOUSE_FILTER_PASS
	sc.add_child(bv)

	# 1. Hero header: large portrait + civ name + rulers + starting tech
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 16)
	bv.add_child(hero)
	var _ptex2 := _portrait_tex(id, _ruler(id))
	if _ptex2 != null:
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", UiKit.box(Color("fdf6e3"), 16, Color(civ.color)))
		var pr := TextureRect.new()
		pr.texture = _ptex2
		pr.custom_minimum_size = Vector2(116, 116)
		pr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(pr)
		hero.add_child(frame)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 6)
	hero.add_child(hv)
	hv.add_child(UiKit.title(I18n.civ_name(id), 30, Color(civ.color).lightened(0.3)))
	var r_names: Array = Data.rulers[id].get(I18n.lang, Data.rulers[id].az)
	hv.add_child(_icon_line("crown", ", ".join(PackedStringArray(r_names)), 17, UiKit.TEXT, true))
	if civ.has("startTech"):
		var st := Data.civ_tech_id(id, Data.civ_start_tech(id, _ruler(id)))
		hv.add_child(_icon_line("star", I18n.t("Başlanğıc: {tech}", {"tech": I18n.tech_name(st)}), 16, UiKit.TURQ, true))
	# the chosen ruler on one full screen: every soldier, the city guard and the commanders with pictures
	var more_rid := _rid(id)
	var more := RulerSheet.more_button(self, id, _ruler(id), String(Data.roster[more_rid].get("unitType", "")) if more_rid != "" else "", more_rid)
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hv.add_child(more)

	# 2. Strengths & weakness
	bv.add_child(UiKit.title(I18n.t("Güclü tərəflər"), 22, UiKit.GOLD))
	for s in I18n.civ_strengths(id):
		bv.add_child(_icon_line("ok", String(s), 17, UiKit.TEXT))
	var weak := I18n.civ_weakness(id)
	if weak != "":
		bv.add_child(_icon_line("no", weak, 17, Color("ff8a80")))

	# 3. Doctrine
	# (shared/doctrines.json: it was read from a civs.json key that never existed, so it never showed
	# and the weak side's extra price looked unexplained)
	var doc := I18n.civ_doctrine(id)
	if doc.size() >= 2:
		bv.add_child(UiKit.title(I18n.t("Döyüş üslubu"), 22, UiKit.GOLD))
		bv.add_child(_icon_line("ok", String(doc[0]), 17, Color("7ddc7d")))
		bv.add_child(_icon_line("no", String(doc[1]), 17, Color("ff8a80")))

	# 4. The chosen ruler's army (Ordu 10 / 11 / 12): the 9 common soldiers + his own, with numbers and traits
	var tree := Data.tree_for(id)
	bv.add_child(ArmyView.build(id, _ruler(id), 2 if wide else 1, false, {}, "", String(Data.roster[_rid(id)].get("unitType", "")) if _rid(id) != "" else ""))

	# 5. Full Research tree grouped by all 6 branches
	bv.add_child(UiKit.title(I18n.t("Araşdırma ağacı"), 22, UiKit.GOLD))
	for b_id in BRANCH_LIST:
		var b_techs := []
		for x in tree:
			if x.get("branch") == b_id:
				b_techs.append(x)
		if b_techs.is_empty():
			continue
		bv.add_child(UiKit.label(I18n.branch_name(b_id), 17, UiKit.TEXT, true))
		var tgrid := GridContainer.new()
		tgrid.columns = 3 if wide else 2
		tgrid.add_theme_constant_override("h_separation", 6)
		tgrid.add_theme_constant_override("v_separation", 6)
		bv.add_child(tgrid)
		for x in b_techs:
			var is_u: bool = x.get("unique", false)
			var tc := PanelContainer.new()
			tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var tsb := UiKit.box(UiKit.PANEL, 12, UiKit.GOLD if is_u else UiKit.LINE)
			tsb.content_margin_left = 10
			tsb.content_margin_right = 10
			tsb.content_margin_top = 8
			tsb.content_margin_bottom = 8
			tc.add_theme_stylebox_override("panel", tsb)
			var tv2 := VBoxContainer.new()
			tv2.add_theme_constant_override("separation", 3)
			tc.add_child(tv2)
			var th := HBoxContainer.new()
			th.add_theme_constant_override("separation", 5)
			if is_u:
				th.add_child(_icon("star", 16))
			var tn := UiKit.label(I18n.tech_name(String(x.id)), 14, UiKit.GOLD if is_u else UiKit.TEXT, true)
			tn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			th.add_child(tn)
			tv2.add_child(th)
			tv2.add_child(UiKit.label(I18n.tech_text(String(x.id)), 13, UiKit.DIM))
			for cost_line in Screens.tech_drawbacks(id, String(x.id)):
				tv2.add_child(UiKit.label("⚠ " + I18n.t("Bədəli") + ": " + cost_line, 13, Color("ff8a80")))
			tgrid.add_child(tc)

	# 6. Levels (if present on civ data)
	var levels = I18n.civ_levels(id)
	if levels is Array and levels.size() > 0:
		bv.add_child(UiKit.title(I18n.t("Səviyyələr"), 22, UiKit.GOLD))
		for l in levels:
			var lc := PanelContainer.new()
			lc.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 12, UiKit.LINE))
			var lv2 := VBoxContainer.new()
			lv2.add_theme_constant_override("separation", 3)
			lc.add_child(lv2)
			lv2.add_child(UiKit.label("%d. %s" % [int(l.get("level", 1)), String(l.get("title", ""))], 15, UiKit.TEXT, true))
			lv2.add_child(UiKit.label("%s — %s" % [String(l.get("hero", "")), String(l.get("text", ""))], 14, UiKit.DIM))
			bv.add_child(lc)

	# Action buttons
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	wrap.add_child(btns)
	var close_b := UiKit.button(I18n.t("Bağla"), func(): overlay.queue_free(), "second")
	close_b.add_to_group(UiKit.BACK_CLOSES)
	close_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(close_b)
	var pick_b := UiKit.button(I18n.t("Seç"), func(): overlay.queue_free(); _tap(id), "main")
	pick_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(pick_b)


func _tap(id: String) -> void:
	sel = id
	if mode == "hotseat":
		if picked.has(id):
			picked.erase(id)
		elif picked.size() < 8:
			picked.append(id)
		rivals = mini(rivals, _max_ai())
	_build()


## Online game settings: people, alliances, turn time
func _online_settings() -> void:
	_section(I18n.t("Otaq"))
	var nf := Yurt.field(I18n.t("Otaq adı"), I18n.t("İstəyə görə, məsələn: Bozqurdlar"), room_name, "", false, 52)
	var name_edit: LineEdit = nf[1]
	name_edit.name = "RoomName"
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(t: String): room_name = t)
	_active_group.add_child(nf[0])
	_pills([["public", I18n.t("Açıq oyun")], ["private", I18n.t("Gizli otaq")]], visibility, func(v): visibility = v)
	if visibility == "public":
		_note(I18n.t("Otaq oyunlar siyahısında görünür. İstənilən oyunçu oradan qoşula bilər."))
	else:
		var hint := I18n.t("Şifrəni dəyişmək üçün yenisini yaz") if _room_locked else I18n.t("4–32 simvol")
		var pf := Yurt.field(I18n.t("Otaq şifrəsi"), hint, room_pass, "lock", true, 52)
		var pass_edit: LineEdit = pf[1]
		pass_edit.name = "RoomPassword"
		pass_edit.max_length = 32
		pass_edit.text_changed.connect(func(t: String): room_pass = t)
		_active_group.add_child(pf[0])
		_note(I18n.t("Otaq siyahıda kilidlə görünür. Şifrəni bilən və ya 6 rəqəmli otaq kodunu alan dostların qoşula bilər."))
	_section(I18n.t("Eyni hökmdarlarla oynamaq"))
	_pills([["no", I18n.t("Olmaz")], ["yes", I18n.t("Olar")]], "yes" if same_civs else "no", func(v): same_civs = v == "yes")
	_note(I18n.t("Bir neçə oyunçu eyni dövləti və eyni hökmdarı seçə bilər. Ordularının rəngi fərqli olur.") if same_civs else I18n.t("Hər dövləti otaqda yalnız bir oyunçu seçə bilər."))
	_section(I18n.t("Neçə nəfər oynayır"))
	# as many people as the map takes, bots included (small 4 … massive 16), as the server allows
	var cap := int(_size().maxRivals) + 1
	humans = clampi(humans, 2, cap)
	var nums := []
	for n in range(2, cap + 1):
		nums.append([n, str(n)])
	_pills(nums, humans, func(n):
		humans = n
		rivals = mini(rivals, _max_ai()))
	_section(I18n.t("Komandalar"))
	if dip_mode == "noAlliance":
		_note(I18n.t("İttifaqsız modda komanda olmur: hər kəs özü üçün oynayır."))
		_section(I18n.t("Tur vaxtı"))
		_pills(Net.TURN_TIMES.map(func(t): return [t[0], I18n.t(t[1])]), turn_seconds, func(n): turn_seconds = n)
		return
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 8)
	f.mouse_filter = Control.MOUSE_FILTER_PASS
	var cur := team_size if _team_ok(team_size) else 0
	for n in [0, 2, 3, 4]:
		var b := UiKit.button(I18n.t("{n} nəfərlik", {"n": n}) if n else I18n.t("Yox"), func(): team_size = n; _build(), "tab_on" if n == cur else "second", n == 0 or _team_ok(n))
		b.custom_minimum_size = Vector2(64, 56)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		f.add_child(b)
	if _active_group != null:
		_active_group.add_child(f)
	else:
		_body.add_child(f)
	if _team_ok(team_size):
		var k := ceili(float(humans) / team_size)
		_note(I18n.t("{k} ittifaq, hər biri {n} nəfər. Gözləmə otağında hər kəs istədiyi ittifaqa keçir, qalanları oyun təsadüfi bölür. Sonda qalan ittifaq birlikdə qalib olur.", {"k": k, "n": team_size}) if k > 1 else I18n.t("Hamınız bir ittifaqsınız: birlikdə kompüterə qarşı."))
	else:
		_note(I18n.t("Hər kəs özü üçün oynayır."))
	_section(I18n.t("Tur vaxtı"))
	_pills(Net.TURN_TIMES.map(func(t): return [t[0], I18n.t(t[1])]), turn_seconds, func(n): turn_seconds = n)


static func _dip_note(id: String) -> String:
	match id:
		"alliance":
			return I18n.t("Elçilik, Andlaşma və İttifaq ticarəti əvvəldən açıqdır. Casusluq adi qaydada araşdırılır.")
		"noAlliance":
			return I18n.t("Elçilik və ittifaq yoxdur, təklif göndərmək olmur: yalnız müharibə. Casusluq Törədən açılır.")
	return I18n.t("Araşdırma ağacı olduğu kimi: Elçilik və Andlaşma araşdırılır.")


## the mode to send: "simple" is the default and is not sent
func _dip_value():
	return dip_mode if dip_mode == "alliance" or dip_mode == "noAlliance" else null


## an alliance size works if it fits the players, and one single alliance needs computer rivals (none in İttifaqsız mode)
func _team_ok(n: int) -> bool:
	return dip_mode != "noAlliance" and n >= 2 and n <= humans and (ceili(float(humans) / n) > 1 or rivals > 0)


## step 0 → 1: a hidden room needs its password first
func _continue() -> void:
	error = _room_problem() if mode == "create" else ""
	if error == "":
		step = 1
	_build()


## a hidden room needs a password (a waiting room that has one keeps it); "" = fine
func _room_problem() -> String:
	if visibility != "private":
		return ""
	if room_pass == "" and (mode == "room" and _room_locked):
		return ""
	if room_pass.length() < 4 or room_pass.length() > 32:
		return I18n.t("Otaq şifrəsi 4–32 simvol olmalıdır")
	return ""


func _start_online() -> void:
	if mode == "create" and _room_problem() != "":
		error = _room_problem()
		_build()
		return
	busy = true
	error = ""
	_build()
	var r: Dictionary
	if mode == "create":
		r = await Net.call_api("POST", "/api/games", {
			"civId": sel, "ruler": _ruler(sel), "rulerId": _rid(sel), "sizeId": size_id, "aiCount": rivals, "maxHumans": humans,
			"turnSeconds": turn_seconds, "mapType": map_type, "winMode": win_mode, "scoreLimit": score_limit,
			"difficulty": difficulty, "teamSize": team_size if _team_ok(team_size) else null,
			"visibility": visibility, "diplomacyMode": _dip_value(), "name": room_name.strip_edges(),
			"password": room_pass if visibility == "private" else null, "sameCivs": same_civs,
		})
	else:
		r = await Net.call_api("POST", "/api/games/join", {"code": join_code, "civId": sel, "ruler": _ruler(sel), "rulerId": _rid(sel)})
	busy = false
	if not r.ok:
		error = r.error
		_build()
		return
	Lobby.game_id = r.data.id
	if mode == "create":
		for fid in invite_after:
			await Net.call_api("POST", "/api/games/%s/invite" % Lobby.game_id, {"friendId": fid})
	invite_after = []
	App.go("lobby")


## room: the host saves the waiting room's new settings
func _save_room() -> void:
	if _room_problem() != "":
		error = _room_problem()
		_build()
		return
	busy = true
	error = ""
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/settings" % Lobby.game_id, {
		"sizeId": size_id, "aiCount": rivals, "maxHumans": humans, "turnSeconds": turn_seconds, "mapType": map_type,
		"winMode": win_mode, "scoreLimit": score_limit, "difficulty": difficulty,
		"teamSize": team_size if _team_ok(team_size) else null, "visibility": visibility,
		"diplomacyMode": dip_mode, "name": room_name.strip_edges(),
		"password": room_pass if visibility == "private" and room_pass != "" else null, "sameCivs": same_civs,
	})
	busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		error = r.error
		_build()
		return
	App.go("lobby")


## seat: my new state and ruler in the waiting room
func _save_seat() -> void:
	busy = true
	error = ""
	_build()
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/seat" % Lobby.game_id, {"civId": sel, "ruler": _ruler(sel), "rulerId": _rid(sel)})
	busy = false
	if not is_inside_tree():
		return
	if not r.ok:
		error = r.error
		_build()
		return
	App.go("lobby")


func _start() -> void:
	if mode == "seat":
		_save_seat()
		return
	if mode == "create" or mode == "join":
		_start_online()
		return
	var people: Array = picked if mode == "hotseat" else [sel]
	Store.count_offline_game()
	var players := []
	for i in people.size():
		players.append({"civId": people[i], "isAI": false, "ruler": _ruler(people[i]), "rulerId": _rid(people[i]), "name": "Oyunçu %d" % (i + 1) if people.size() > 1 else "Sən"})
	var others: Array = Data.civ_ids.filter(func(c): return not people.has(c))
	others.shuffle()
	for i in rivals:
		# the computer leads with any ruler of its state (all equal in strength: the 10+1 army)
		players.append({"civId": others[i], "isAI": true, "ruler": randi() % 3, "rulerId": ai_ruler(String(others[i]))})
	App.new_game({
		"seed": randi() % 1000000000,
		"size": int(_size().size),
		"mapType": map_type,
		"winMode": win_mode,
		"scoreLimit": score_limit,
		"difficulty": difficulty,
		"diplomacyMode": dip_mode,
		"players": players,
	}, mode)

## A roster ruler's portrait (art/kings), null when the catalogue has none yet
func _roster_portrait(rid: String) -> Texture2D:
	var p = Data.roster.get(rid, {}).get("portrait")
	if p is String and ResourceLoader.exists("res://art/kings/%s.webp" % p):
		return load("res://art/kings/%s.webp" % p)
	return null


func _portrait_tex(cid: String, ridx: int) -> Texture2D:
	for path in [
		"res://art/portraits/%s_%d.webp" % [cid, ridx],
		"res://art/portraits/%s_2.webp" % cid,
	]:
		if ResourceLoader.exists(path):
			return load(path)
	return null
