class_name Setup
extends Control
## "Oyunu qur": step 1 – map size, map type, victory, rivals, difficulty;
## step 2 – the state (a grid of flags) and one of its three rulers.
## On one phone ("hotseat") the players tap their states in turn (2–8).
## Online: "create" adds the number of people, alliances and the turn time and makes a game on the
## server; "join" (a friend's code) only picks the state and ruler – the host made the settings.

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

## friends to invite once the room is made (the online screen's "Dəvət et")
static var invite_after: Array = []
static var mode := "ai" ## ai, hotseat, create, join; in a waiting room: seat (my state/ruler), room (host: settings)
static var join_code := ""
static var preselect := "" ## a roster ruler id to start with (the ruler page's "Bu hökmdarla oyna")
static var room := {} ## the waiting room (Lobby's game summary) for the seat / room modes
## what the page held when the player went to the store from it; put back on return (same mode / code)
static var _resume := {}
const RESUME_KEYS := ["step", "size_id", "map_type", "win_mode", "score_limit", "difficulty", "rivals", "sel", "picked", "ruler_pick", "roster_pick", "civ_filter", "humans", "team_size", "dip_mode", "turn_seconds", "visibility", "room_name", "same_civs"]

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
var _u := 1.0
var _wide := false
var _cols: Array = [] ## a PC window: the settings in two columns



func _ready() -> void:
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
	if mode == "ai":
		_restore_last()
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


## The last game's choices, each only while it is still a possible one
func _restore_last() -> void:
	var d := App.last_setup()
	var ids := func(list: Array) -> Array: return list.map(func(x): return x.id)
	if ids.call(Data.game.mapSizes).has(d.get("size_id")):
		size_id = d.size_id
	if ids.call(Data.game.mapTypes).has(d.get("map_type")):
		map_type = d.map_type
	if ids.call(Data.game.winModes).has(d.get("win_mode")):
		win_mode = d.win_mode
	if ids.call(Data.game.difficulties).has(d.get("difficulty")):
		difficulty = d.difficulty
	if d.get("dip_mode") in ["simple", "alliance", "noAlliance"]:
		dip_mode = d.dip_mode
	for n in Data.game.scoreLimits:
		if int(n) == int(d.get("score_limit", 0)):
			score_limit = int(n)
	if d.has("rivals"):
		rivals = clampi(int(d.rivals), 1, _max_ai())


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


func _t(text: String, px: float, color := Tg.TEXT, wrap := true, font := Tg.BOLD) -> Label:
	var l := Tg.words(text, px * _u, color, wrap, font)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _vb(sep := 4.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v


func _hb(sep := 10.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


func _build() -> void:
	var titles := {"ai": "Oyunu qur", "hotseat": Layout.one_device(), "create": "Oyun yarat", "join": "Oyuna qoşul", "seat": "Dövləti dəyiş", "room": "Otaq ayarları"}
	var opts := {"bar": false, "qut": mode in ["ai", "hotseat", "create"], "page": "%s:%d" % [mode, step]}
	if step == 0 and mode in ["ai", "hotseat"]:
		opts.merge({"tabs": [["ai", "Kompüterə qarşı"], ["hotseat", Layout.one_device()]], "tab": mode, "on_tab": func(id):
			if id != mode:
				mode = id
				step = 0
				App.go("setup")})
	var parts := Tg.page(self, I18n.t(titles[mode]), _back, opts)
	_u = parts.u
	_wide = parts.wide
	_body = parts.body
	_active_group = null
	_cols = []
	_body.add_theme_constant_override("separation", int((12.0 if step == 0 else 8.0) * _u))
	_bottom = Tg.footer(self, Tg.MENU if step == 0 else Tg.PANEL, _u, _wide, false)
	if step == 0 and mode in ["ai", "hotseat", "create"]:
		# what the mode is, in plain words
		var about := I18n.t("Başqa oyunçularla internetlə oynayırsan, turları server hesablayır. Əvvəl xəritəni və qaydaları seç, növbəti addımda dövlətini və hökmdarını seçəcəksən.")
		if mode == "ai":
			about = I18n.t("Tək oynayırsan: bütün rəqiblərini kompüter idarə edir. İnternet lazım deyil.")
		elif mode == "hotseat":
			about = I18n.t("2–8 nəfər bir cihazda növbə ilə oynayır: hər kəs öz növbəsində əmrlərini verir və cihazı növbəti oyunçuya ötürür. İstəsəniz, kompüter rəqiblər də əlavə edə bilərsiniz. İnternet lazım deyil.")
		_body.add_child(_t(about, 15, Tg.MUTED, true, Tg.BODY))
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


## A group of the settings under its name; in a PC window they fill two columns
func _section(text: String) -> void:
	_active_group = _vb(5)
	_active_group.add_child(_t(text, 19, Tg.TEXT, true, Tg.TITLE))
	if step == 0 and _wide:
		if _cols.is_empty():
			var two := _hb(20)
			_body.add_child(two)
			for i in 2:
				var c := _vb(12)
				two.add_child(c)
				_cols.append(c)
		var n: int = _cols[0].get_child_count() + _cols[1].get_child_count()
		_cols[n % 2].add_child(_active_group)
	else:
		_body.add_child(_active_group)


func _pills(items: Array, current, cb: Callable, off: Array = []) -> void:
	(_active_group if _active_group != null else _body).add_child(Tg.choices(items, current, func(id):
		cb.call(id)
		_build(), _u, 414.0 if _wide else 358.0, off))


func _note(text: String) -> void:
	(_active_group if _active_group != null else _body).add_child(_t(text, 15, Tg.MUTED, true, Tg.BODY))


## What went wrong, over the main button
func _error_line() -> void:
	if error != "":
		var l := _t(error, 17, RED)
		l.name = "Error"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_bottom.add_child(l)


## The one gold button of the page
func _main(text: String, cb: Callable, ok := true, host: Control = null) -> Button:
	var f := UiKit.font(Tg.TITLE)
	var px := 25.0
	# a long name keeps the button within the page
	while px > 15.0 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0 * px > 285.0:
		px -= 1.0
	var b := Tg.button(text, cb, true, _u, 60.0, ok, "", px)
	b.custom_minimum_size.x = 340.0 * _u
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(host if host != null else _bottom).add_child(b)
	return b


func _settings() -> void:
	_section(I18n.t("Xəritə ölçüsü"))
	_pills(Data.game.mapSizes.map(func(m): return [m.id, "%s\n%d×%d" % [I18n.t(m.name), m.size, m.size]]), size_id, func(id):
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
					var rec := _t(I18n.t(d.name) + ": " + I18n.t("Yeni oyunçu üçün tövsiyə olunur"), 16, Tg.LIGHT_GOLD)
					rec.name = "NewPlayerTip"
					(_active_group if _active_group != null else _body).add_child(rec)
		for d in Data.game.difficulties:
			if d.id == difficulty:
				_note(I18n.t(d.text))
	_error_line()
	if mode == "room":
		_main(I18n.t("Yadda saxla"), _save_room, not busy)
	else:
		_main(I18n.t("Davam et"), _continue).name = "Continue"
	_scroll_hint.call_deferred()


## The settings run past the page: a fading edge and a "∨" stand at its foot while there is more below (a tap
## scrolls a screen down). "Davam et" is always open: every setting already has a good value, so nobody has to
## read them all before each game.
func _scroll_hint() -> void:
	var sc := find_child("PageScroll", true, false) as ScrollContainer
	if sc == null:
		return
	var u := _u
	var hint := Control.new()
	hint.name = "ScrollHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	var clear := Color(Tg.TILE, 0.0)
	Tg.canvas(hint, Rect2(), func(c: Control):
		c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(c.size.x, 0), c.size, Vector2(0, c.size.y)]), PackedColorArray([clear, clear, Tg.TILE, Tg.TILE]))).set_anchors_preset(Control.PRESET_FULL_RECT)
	var more := Tg.tap(hint, Rect2(), func():
		var tw := create_tween()
		tw.tween_property(sc, "scroll_vertical", sc.scroll_vertical + int(sc.size.y * 0.8), 0.35).set_trans(Tween.TRANS_SINE))
	more.name = "ScrollMore"
	more.tooltip_text = I18n.t("Aşağı sürüşdür")
	# a finger that starts on the arrow still drags the page
	more.gui_input.connect(func(e: InputEvent):
		if e is InputEventScreenDrag and is_instance_valid(sc):
			sc.scroll_vertical -= roundi(e.relative.y))
	more.draw.connect(func():
		var m := more.size / 2.0
		Tg.poly(more, Tg.diamond(m, 19.0 * u), Tg.GOLD_LOW)
		Tg.poly(more, Tg.diamond(m, 16.5 * u), Tg.GOLD_HI)
		more.draw_polyline(PackedVector2Array([m + Vector2(-6, -3) * u, m + Vector2(0, 3.5) * u, m + Vector2(6, -3) * u]), Tg.INK, 2.8 * u, true))
	var bar := sc.get_v_scroll_bar()
	var update := func(_x = 0.0):
		if not is_instance_valid(hint) or not is_instance_valid(sc):
			return
		hint.position = Vector2(sc.position.x, sc.position.y + sc.size.y - 58.0 * u)
		hint.size = Vector2(sc.size.x, 58.0 * u)
		more.position = Vector2((hint.size.x - 44.0 * u) / 2.0, 12.0 * u)
		more.size = Vector2(44, 44) * u
		hint.visible = bar.max_value > bar.page + 1.0 and bar.max_value - bar.page - bar.value > 6.0 * u
	bar.value_changed.connect(update)
	bar.changed.connect(update)
	sc.resized.connect(update)
	update.call()


func _states() -> void:
	# the player picks a ruler; the state comes with the ruler (the 10+1 army)
	_body.add_child(_t(I18n.t("Hər oyunçu üçün növbə ilə bir hökmdar seç") if mode == "hotseat" else I18n.t("Hökmdarını seç"), 21, Tg.TEXT, true, Tg.TITLE))
	var owned_ids := owned_civs()
	if not owned_ids.is_empty() and _rid(sel) == "":
		sel = String(owned_ids[0])
	if not owned_ids.has(civ_filter):
		civ_filter = ""
	# the state is only a filter
	if owned_ids.size() > 1:
		var items := [["", I18n.t("Dövlət") + ": " + I18n.t("Bütün dövlətlər")]]
		for c in owned_ids:
			items.append([c, I18n.civ_short(c)])
		var ob := OptionButton.new()
		ob.name = "CivFilter"
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in items.size():
			ob.add_item(items[i][1], i)
			if items[i][0] == civ_filter:
				ob.select(i)
		ob.item_selected.connect(func(i: int):
			civ_filter = String(items[i][0])
			_build())
		_body.add_child(ob)
		Tg.option(ob, _u)
	var grid := GridContainer.new()
	grid.name = "RulerGrid"
	grid.columns = 7 if _wide else 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", int(5 * _u))
	grid.add_theme_constant_override("v_separation", int(8 * _u))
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
	# the chosen ruler in the footer: the ruler leads, the state comes with him
	var row := _hb(12)
	_bottom.add_child(row)
	var picked_rid := _rid(sel)
	var tex := _roster_portrait(picked_rid) if picked_rid != "" else _portrait_tex(sel, _ruler(sel))
	if tex != null:
		var face := Tg.plate(Color("1f626a"), Vector2.ONE * _u)
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		face.add_child(Tg.pic(tex, Vector2(74, 74) * _u))
		row.add_child(face)
	var tv := _vb(2)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tv)
	tv.add_child(_t(_king_name(sel), 23, Tg.TEXT, true, Tg.TITLE))
	var cr := _hb(7)
	var fp := "res://art/flags/%s.webp" % sel
	if ResourceLoader.exists(fp):
		var fl := Tg.pic(load(fp), Vector2(26, 17) * _u)
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cr.add_child(fl)
	cr.add_child(_t(I18n.civ_name(sel), 16, Tg.MUTED))
	tv.add_child(cr)
	# his army: the common soldiers and his own 11th
	var lvl := _ruler(sel)
	var royal := String(Data.roster[picked_rid].get("unitType", "")) if picked_rid != "" else ""
	var own: Array = [royal] if royal != "" else Rules.army_of(sel).slice(0, lvl + 1)
	var own_names := PackedStringArray()
	for ut in own:
		own_names.append(I18n.unit_name(String(ut), sel, picked_rid))
	var al := _t(ArmyView.count_text(sel, lvl, royal) + (" · " + ", ".join(own_names) if own_names.size() else ""), 16, Tg.LIGHT_GOLD)
	al.name = "ArmyLine"
	tv.add_child(al)
	var two := _hb(8)
	(row if _wide else _bottom).add_child(two)
	two.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for x in [["Details", "Özəlliklər", func(): _show_civ_details(sel)], ["AllArmy", "Hamısına bax", func(): RulerSheet.open(self, sel, lvl, royal, picked_rid)]]:
		var b := Tg.button(I18n.t(x[1]), x[2], false, _u, 46.0, true, "", 17.0)
		b.name = x[0]
		if not _wide:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		two.add_child(b)
	var ok := (mode != "hotseat" or picked.size() >= 2) and not busy
	# every human player must sit with a ruler they own
	var locked := ""
	for cid in (picked if mode == "hotseat" else [sel]):
		if _rid(cid) == "":
			locked = cid
	if locked != "":
		ok = false
		_bottom.add_child(_t(I18n.t("{c}: bu hökmdar alınmayıb — mağazadan al və ya başqasını seç", {"c": I18n.civ_short(locked)}), 16, Tg.LIGHT_GOLD))
	var text := I18n.t("{n} oyunçu ilə başla", {"n": picked.size()}) if mode == "hotseat" else I18n.t("{king} ilə başla", {"king": _king_name(sel)})
	if mode == "create":
		text = I18n.t("Oyun yarat")
	elif mode == "seat":
		text = I18n.t("Yadda saxla")
	elif mode == "join":
		text = I18n.t("Qoşul") + " #" + join_code
	if busy:
		text = I18n.t("Gözlə…")
	_error_line()
	_main(text, _start, ok).name = "Start"


## Under the rulers: how many more are in the store, and the way there
func _store_line(more: int) -> Control:
	var panel := Tg.plate(Tg.PANEL, Vector2(12, 6) * _u)
	panel.name = "StoreLine"
	var row := _hb(8)
	panel.add_child(row)
	row.add_child(_t(I18n.t("Mağazada daha {n} hökmdar var", {"n": more}), 16, Tg.MUTED, true, Tg.BODY))
	var b := Tg.button(I18n.t("Daha çox hökmdar"), _open_store, false, _u, 46.0, true, "", 16.0)
	b.name = "StoreButton"
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	return panel


## A ruler the player holds, the card of the collection; the chosen one in a gold frame with a tick (on one device:
## with the player's number). Tap = lead with it.
func _ruler_card(civ_id: String, rid: String) -> Control:
	var order := picked.find(civ_id)
	var on: bool = (order >= 0 if mode == "hotseat" else civ_id == sel) and _rid(civ_id) == rid
	var b := CollectionScreen.king_card(rid, _u, true, func(): _tap_ruler(civ_id, rid))
	b.name = "Ruler_" + rid.replace(".", "_")
	if on:
		var u := _u
		var at := Vector2(20, 90) * u
		Tg.canvas(b, Rect2(Vector2.ZERO, b.custom_minimum_size), func(c: Control):
			var ring := Tg.cut_rect(Rect2(Vector2.ZERO, c.size).grow(2.0 * u), 9.0 * u)
			ring.append(ring[0])
			c.draw_polyline(ring, Tg.TEXT, 3.4 * u, true)
			Tg.poly(c, Tg.diamond(at, 16.0 * u), Tg.GOLD_LOW)
			Tg.poly(c, Tg.diamond(at, 13.5 * u), Tg.GOLD_HI)
			if mode != "hotseat":
				c.draw_polyline(PackedVector2Array([at + Vector2(-6, 0) * u, at + Vector2(-1.5, 4.5) * u, at + Vector2(6.5, -4.5) * u]), Tg.INK, 3.0 * u, true))
		if mode == "hotseat":
			var n := Tg.label(str(order + 1), 16.0 * u, Tg.INK, 32.0 * u, Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
			n.position = at - Vector2(16.0 * u, n.size.y / 2.0)
			b.add_child(n)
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


## A strong side (gold diamond) or a weak one (red)
func _point(host: Control, text: String, good: bool) -> void:
	var h := _hb(9)
	var d := Control.new()
	var u := _u
	d.custom_minimum_size = Vector2(12, 21) * u
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.draw.connect(func(): Tg.poly(d, Tg.diamond(d.size / 2.0, 6.0 * u), Tg.RIM if good else Color("d2553f")))
	h.add_child(d)
	h.add_child(_t(text, 16, Tg.TEXT, true, Tg.BODY))
	host.add_child(h)


## "Özəlliklər": the state and its rulers, strong and weak sides, the army with numbers and prices, the whole
## research tree, the levels
func _show_civ_details(id: String) -> void:
	var civ: Dictionary = Data.civs[id]
	var overlay := Tg.veil(self)
	overlay.name = "CivDetails"
	var bv := Tg.sheet(overlay, I18n.civ_name(id), _u, 800.0 if _wide else 390.0)
	var rid := _rid(id)
	var lvl := _ruler(id)
	var royal := String(Data.roster[rid].get("unitType", "")) if rid != "" else ""
	# 1. the portrait, the rulers, the first research
	var hero := _hb(14)
	bv.add_child(hero)
	var tex := _roster_portrait(rid) if rid != "" else _portrait_tex(id, lvl)
	if tex != null:
		var face := Tg.plate(Color("1f626a"), Vector2(3, 3) * _u)
		face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		face.add_child(Tg.pic(tex, Vector2(116, 116) * _u))
		hero.add_child(face)
	var hv := _vb(6)
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero.add_child(hv)
	var names: Array = Data.rulers[id].get(I18n.lang, Data.rulers[id].az)
	hv.add_child(_t(", ".join(PackedStringArray(names)), 17, Tg.TEXT, true, Tg.HEAVY))
	if civ.has("startTech"):
		var st := Data.civ_tech_id(id, Data.civ_start_tech(id, lvl))
		hv.add_child(_t(I18n.t("Başlanğıc: {tech}", {"tech": I18n.tech_name(st)}), 16, Tg.LIGHT_GOLD))
	var more := Tg.button(I18n.t("Hamısına bax"), func(): RulerSheet.open(self, id, lvl, royal, rid), false, _u, 46.0, true, "", 17.0)
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hv.add_child(more)
	var pick := _main(I18n.t("Seç"), func():
		overlay.queue_free()
		_tap(id), true, bv)
	pick.name = "Pick"
	# 2. strong and weak sides, the way of war
	bv.add_child(_t(I18n.t("Güclü tərəflər"), 20, Tg.TEXT, true, Tg.TITLE))
	for x in I18n.civ_strengths(id):
		_point(bv, String(x), true)
	var weak := I18n.civ_weakness(id)
	if weak != "":
		_point(bv, weak, false)
	var doc := I18n.civ_doctrine(id)
	if doc.size() >= 2:
		bv.add_child(_t(I18n.t("Döyüş üslubu"), 20, Tg.TEXT, true, Tg.TITLE))
		_point(bv, String(doc[0]), true)
		_point(bv, String(doc[1]), false)
	# 3. the chosen ruler's army: his own soldiers first, then the common ones
	bv.add_child(_t(ArmyView.count_text(id, lvl, royal), 20, Tg.TEXT, true, Tg.TITLE))
	var ag := _grid(bv, 2 if _wide else 1)
	var own: Array = [royal] if royal != "" else Rules.army_of(id).slice(0, lvl + 1)
	own.reverse()
	for ut in own:
		ag.add_child(RulerSheet.detail_card(id, String(ut), lvl, _u, true, SoldierArt.ruler_of_royal(royal)))
	for ut in ArmyView.COMMON + (["militia"] if royal != "" else []):
		ag.add_child(RulerSheet.detail_card(id, String(ut), lvl, _u, false, SoldierArt.ruler_of_royal(royal)))
	# 4. the research tree by its six branches
	bv.add_child(_t(I18n.t("Araşdırma ağacı"), 20, Tg.TEXT, true, Tg.TITLE))
	var tree := Data.tree_for(id)
	for b_id in BRANCH_LIST:
		var techs: Array = tree.filter(func(x): return x.get("branch") == b_id)
		if techs.is_empty():
			continue
		bv.add_child(_t(I18n.branch_name(b_id), 17, Tg.LIGHT_GOLD, true, Tg.HEAVY))
		var tg := _grid(bv, 3 if _wide else 2)
		for x in techs:
			var tc := Tg.plate(Tg.TILE, Vector2(10, 7) * _u)
			tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var tv := _vb(2)
			tc.add_child(tv)
			# the state's own research in gold
			tv.add_child(_t(I18n.tech_name(String(x.id)), 16, Tg.LIGHT_GOLD if x.get("unique", false) else Tg.TEXT, true, Tg.HEAVY))
			tv.add_child(_t(I18n.tech_text(String(x.id)), 14, Tg.MUTED, true, Tg.BODY))
			for cost_line in Screens.tech_drawbacks(id, String(x.id)):
				tv.add_child(_t(I18n.t("Bədəli") + ": " + cost_line, 14, RED, true, Tg.BODY))
			tg.add_child(tc)
	# 5. the levels
	var levels = I18n.civ_levels(id)
	if levels is Array and levels.size() > 0:
		bv.add_child(_t(I18n.t("Səviyyələr"), 20, Tg.TEXT, true, Tg.TITLE))
		for l in levels:
			var lc := Tg.plate(Tg.TILE, Vector2(12, 8) * _u)
			var lv := _vb(2)
			lc.add_child(lv)
			lv.add_child(_t("%d. %s" % [int(l.get("level", 1)), String(l.get("title", ""))], 16, Tg.TEXT, true, Tg.HEAVY))
			lv.add_child(_t("%s — %s" % [String(l.get("hero", "")), String(l.get("text", ""))], 15, Tg.MUTED, true, Tg.BODY))
			bv.add_child(lc)


func _grid(host: Control, cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", int(6 * _u))
	g.add_theme_constant_override("v_separation", int(6 * _u))
	host.add_child(g)
	return g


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
	var nf := Tg.named_field(I18n.t("Otaq adı"), I18n.t("İstəyə görə, məsələn: Bozqurdlar"), room_name, _u)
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
		var pf := Tg.named_field(I18n.t("Otaq şifrəsi"), hint, room_pass, _u, true)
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
	_pills([0, 2, 3, 4].map(func(n): return [n, I18n.t("{n} nəfərlik", {"n": n}) if n else I18n.t("Yox")]), team_size if _team_ok(team_size) else 0,
		func(n): team_size = n, [2, 3, 4].filter(func(n): return not _team_ok(n)))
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
	App.ask_new_game(self, _start_here)


## A game on this device: against the computer or on one phone
func _start_here() -> void:
	if mode == "ai":
		App.keep_setup({"size_id": size_id, "map_type": map_type, "win_mode": win_mode, "score_limit": score_limit, "difficulty": difficulty, "dip_mode": dip_mode, "rivals": rivals})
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
