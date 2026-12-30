extends Node2D
## A game against the computer on the real rules (engine/*.gd, equal to the TS engine).
## The map is drawn as on the phone: diamond tiles seen from an angle, the phone's own art (map2d.gd, map_art.gd, unit2d.gd, map_camera.gd).
## Tap a tile -> the sheet below shows what is there and every order you can give.
## Your unit: lit tiles = where it can go, tap one to walk, tap an enemy to attack.
## Orders are tried on a copy of the state first (like the app); "↩" takes the last one back.
## "Turu bitir": the computer plans and the round is resolved on a worker thread (no freeze),
## then the round is played back: moves, fights and captures you could see.
## Online: the server holds the game. The map is the fogged view it sends; "Turu bitir" sends my
## orders, "↩" takes them back while the others still play; a new round arrives with its replay.

signal ordered(o: Dictionary) ## an order of mine was kept (the tutorial follows these)
signal selected(c: Vector2i)
signal screen_opened(kind: String)
signal screen_closed(kind: String)
signal round_done

## the player whose eyes and orders the screen uses (on one phone it changes hands)
var ME := "p0"
var mode := "ai" ## "ai", "hotseat" or "online"
var pending_orders := {} ## hotseat: orders of the players who already finished this round
var _cover: Control
const STEP := 0.32 ## seconds per replay step

var state: Dictionary ## the true state at the start of this round
var plan: Dictionary ## the state with my orders of this round applied (what I see)
var orders: Array = []
var map: GameMap2D
var rig: MapCamera
var units := {} ## unit id -> UnitView2D
var selected_id := ""
var selected_tile := Vector2i(-1, -1)
var _sheet_tile := Vector2i(-1, -1) ## the tile the sheet showed last (its scroll place is kept)
var unload_pick := {} ## {"shipId": ..., "unitId": ...} when disembarking from a ship
var reach := {} ## "x,y" -> moves left (Rules.reachable)
var busy := false
var _vis := {}
var _mapped := {} ## Böyük xəritə: rival land known without going there
var _intel := {} ## tiles seen only through spies
var _marks: MapOverlay
var _ring: TileRing
var _hover: TileRing ## PC / browser: the tile under the mouse pointer, before the click
var _pointer_seen := false ## a real mouse has moved over the game (touch screens send none)
var _units_layer: Node2D ## units, sorted back to front
var _ui: Control
var _top_res: Label
var _res_labels := {} ## resource -> [value label, income label]
var _meta_round: Label
var _meta_goal: RichTextLabel
var _meta_goal_icon: TextureRect
var _pop_card: PanelContainer
var _pop_sig := "-" ## what the card and the turn-order chip show now
var _rail_sig := "-"
var _unit_bar_sig := "" ## the same for the soldier types of the bottom band
var _rank_card: PanelContainer
var _rank_open := false
var _rank_press_y := 0.0  ## where a finger went down on the ranking: a drag is not a tap
var _rail: PanelContainer
var _rail_ids: Array = [] ## this round's order (ids), as the side list shows it
var _acting := "" ## whose moves the replay shows now
var _king_note: PanelContainer ## "your ruler is dead", at the start of each round without him
var _starter: PanelContainer ## the "who goes first" banner
var _dip_badge: Label
var _hint: Label
var _sheet: PanelContainer
var _sheet_body: Control
var _toast: Label
var _btn_end: Button
var _btn_undo: Button
var _btn_dip: Button
var _btn_tech: Button
var _btn_rank: Button
var _unit_bar: HBoxContainer ## wide screens: the soldier types to train, left of the bottom band
var _quick: HBoxContainer ## wide screens: train a villager or a guard in the capital, with nothing selected
var _idle_pill: PanelContainer ## wide screens: "Boş işçi: N" in the top bar
var _idle_text: RichTextLabel
var _goal_bar: ProgressBar ## wide screens: the score toward the limit, under the round
var _army_mod: PanelContainer ## wide screens: the band's QOŞUN part (soldier types to train)
var _idle_mod: PanelContainer ## wide screens: the capital's part of the band while nothing is chosen
var _idle_head: Label
var _army_page := 0 ## which page of soldier types the QOŞUN part shows
var _army_prev: Button
var _army_next: Button
var _wide := false ## landscape window: classic strategy layout (top bar, bottom strip with mini map)
var _pop_labels := {} ## wide screens: "villager"/"swords"/"ship" -> [chip, RichTextLabel] in the top bar
var _res_chips := {} ## resource -> its chip in the top bar (for the tooltip)
var _todo: RichTextLabel ## wide screens: what is still open this round, under the hint
var _rank_place: Label
var _rank_score: Label
var _screen: Control
var _screen_kind := ""
var _thread: Thread
var _leaving := false # the menu asked to leave while the computers think
var _replay: Array = [] ## frames still to show
var _replay_phase_events: Array = [] ## non-movement events collected inside each ruler's movement/combat/capture sequence
var _replay_idx := 0 ## next replay frame; avoid O(n) pop_front shifts
var _replay_t := 0.0
var _replay_final: Dictionary
## the round just played, until its replay ends: a save made meanwhile keeps this (the new round, no orders)
var _played := {}
var _skip: Button
# online
var game_id := ""
var net := {"submitted": false, "waitingFor": [], "deadline": null, "away": [], "host": false, "error": ""}
var _seen_round := 0
var _view_sig := ""
var _poll := 0.0
var _loading := false
var _away_closed: Array = []
var _net_label: Label
var _net_slot := -1 ## wide: where the round clock goes in the top bar, after the counts
var _banner: PanelContainer
var _banner_sig := "-" ## what the banner shows now (it is built again only when this changes)
var _wait: Label
var _wait_layer: CanvasLayer
var _shown_over := false
## how this game against the computer was set up: "Yenidən oyna" starts another like it
var _again := {}
## every person at this phone lost all cities: shown once; _watching = the rounds go on by themselves
var _shown_out := false
var _watching := false
var _server_rev := -1
var _draft_sync_running := false
var _draft_sync_pending := false
var _server_rev_game_id := ""
var _save_timer: Timer
var _failed := {} ## unit id -> why its order of the last round was not carried out (shown when it is tapped)
## A game against the computer, for the achievements: {opts, orders: [my orders of each round]}. The server
## replays it from this and decides (Awards.submit). Empty for one phone, the lesson and online games.
var record := {}
## the lesson's game ("Təlim" on the home screen): its fight steps may set the board up (Tutorial)
var tutorial_game := false
## while the lesson's fight steps run: what the computer may not touch ({"me", "units", "tiles", "cities"})
var tutorial_guard := {}
## a game against the computer that counts toward the new player's first games (App.ai_games_done), once
var _counts_as_ai_game := false
## for the admin's «Davranış» page: what this game is ("ai", "hotseat", "online", "tutorial") and whether its end was sent
var _track_mode := ""
var _track_ended := false


func _ready() -> void:
	_server_rev = -1
	_server_rev_game_id = ""
	Data.ensure()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 1.5
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	_world()
	map = GameMap2D.new()
	add_child(map)
	var p: Dictionary = App.pending
	App.pending = {}
	if p.has("online"):
		mode = "online"
		game_id = p.online
		_server_rev = -1
		_server_rev_game_id = game_id
		_wait_screen(I18n.t("Yüklənir..."))
		_track_start("online", true)
		Net.game_changed.connect(func(id): if id == game_id: load_online())
		Net.bot_note.connect(_on_bot_note)
		load_online()
		return
	if p.has("save"):
		var sv: Dictionary = p.save
		mode = sv.get("mode", "ai")
		ME = sv.get("me", "p0")
		pending_orders = sv.get("pending", {})
		record = sv.get("record", {}) if mode == "ai" and typeof(sv.get("record")) == TYPE_DICTIONARY else {}
		_counts_as_ai_game = not record.is_empty()
		_again = (record.get("opts", {}) as Dictionary).duplicate(true) if not record.is_empty() else {}
		start(sv.state)
		_track_start(mode, true)
		_restore_orders(sv.get("orders", []))
		if mode == "hotseat":
			_show_cover()
		return
	if p.has("opts"):
		mode = p.mode
		var opts: Dictionary = p.opts.duplicate(true)
		var st := MapGen.new_game(p.opts)
		ME = _humans(st)[0]
		tutorial_game = p.get("tutorial", false)
		if mode == "ai" and not p.get("tutorial", false):
			opts["seed"] = int(st.get("seed", opts.get("seed", 0)))
			record = {"v": 1, "opts": opts, "orders": []}
			_again = opts.duplicate(true)
			_counts_as_ai_game = true
		start(st)
		_track_start("tutorial" if p.get("tutorial", false) else mode, false)
		_save()
		# who starts is drawn by lot: shown once, with how the order turns every round
		if mode == "hotseat":
			_show_draw("", func(): _show_cover())
		else:
			# the lesson: asked for ("Təlim" on the home screen) or the very first game against the computer
			var teach: bool = p.get("tutorial", false) or not App.seen_once("first_ai_game")
			_show_draw(ME, start_tutorial if teach else Callable())
		return
	var opts := {
		"seed": randi() % 100000000,
		"size": 16,
		"mapType": "pangea",
		"difficulty": "normal",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}],
	}
	var others := Data.civ_ids.duplicate()
	others.erase("ottoman")
	others.shuffle()
	for i in 3:
		opts.players.append({"civId": others[i], "isAI": true, "ruler": randi() % 3})
	start(MapGen.new_game(opts))


## Begin with a state (a new game or a loaded one)
func start(s: Dictionary) -> void:
	state = s
	_markers()
	_hud()
	_new_round()
	rig = MapCamera.new()
	add_child(rig)
	rig.map_rect = map.world_rect()
	rig.bounds = rig.map_rect.grow_individual(140, 140, 140, 440)
	# close enough that the map fills the screen in both directions (MapCamera.start_level)
	rig.level = MapCamera.start_level(get_viewport_rect().size, rig.map_rect)
	rig.tapped.connect(_on_tap)
	rig.blocks = _ui_covers
	for c in Rules.cities_of(state, ME):
		if c.isCapital:
			rig.focus_on(map.to_px(Vector2i(c.x, c.y)))


## The people at this phone, in turn order
func _humans(s: Dictionary) -> Array:
	var out := []
	for p in TurnOrder.turn_order(s):
		if not p.isAI and p.alive:
			out.append(p.id)
	return out


func _save() -> void:
	if mode == "online":
		return # the server keeps online games
	if _thread != null:
		return # the round is being played: the save made at "Turu bitir" (with this round's orders) stands
	if _save_timer != null:
		_save_timer.stop()
	var data := {"mode": mode, "state": state, "orders": orders, "me": ME, "pending": pending_orders}
	if not _played.is_empty():
		# played but its replay not over yet: the next round is saved, so the orders are not played twice
		var hs := _humans(_played)
		data = {"mode": mode, "state": _played, "orders": [], "me": hs[0] if mode == "hotseat" and hs.size() else ME, "pending": {}}
	if data.state.over:
		App.clear_save()
		return
	if not record.is_empty():
		data["record"] = record
	App.save_game(data)


## Write the save now if an order is still waiting for the timer (the app goes to the background or closes)
func _flush_save() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		_save()


func _notification(what: int) -> void:
	# a phone may close a game in the background without a word: the orders of this round are kept first
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		_flush_save()


## Orders kept from before (a save, the server's draft) are put on the fresh plan again, quietly;
## one that no longer works is dropped
func _restore_orders(list) -> void:
	if not (list is Array) or (list as Array).is_empty():
		return
	for o in list:
		if typeof(o) != TYPE_DICTIONARY:
			continue
		var ev := []
		var before := Turn.clone(plan)
		Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
		if ev.any(func(e): return e.get("kind") == "fail"):
			plan = before
			continue
		orders.append(o)
	_redraw()
	if orders.size():
		say(I18n.t("Bu turun əmrləri bərpa olundu: {n}", {"n": orders.size()}))


func _world() -> void:
	# the sea around the map
	RenderingServer.set_default_clear_color(GameMap2D.SEA)


func _enter_tree() -> void:
	Awards.hold_popups(true) # no achievement popup over the map; they come at the end


func _exit_tree() -> void:
	UiKit.small_k = 1.0
	UiKit.retheme()
	# left before the end (home, the back button, the app closed): the round it was left at. An online game is
	# left and opened again all the time, so only its end is sent
	if _track_mode not in ["", "online"] and not _track_ended and not bool(state.get("over", false)):
		Net.track("game_leave", {"mode": _track_mode, "rounds": int(state.get("round", 0))})
	_flush_save()
	RenderingServer.set_default_clear_color(UiKit.BG)
	Awards.hold_popups(false)
	# the computers may still be thinking: a thread freed while it runs crashes the game
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


## Leave the game screen. While the computers think, wait for them first (the screen stays alive),
## so the worker thread is never freed mid-run; the round they were playing is dropped and replayed on return.
func _leave(scene: String) -> void:
	if _leaving:
		return # a second press while waiting
	_save()
	if _thread != null:
		_leaving = true
		say(I18n.t("Rəqiblər düşünür…"))
		while _thread.is_alive():
			await get_tree().process_frame
		_thread.wait_to_finish()
		_thread = null
	App.go(scene)


# ---------- the plan of this round ----------


func _fresh_plan() -> Dictionary:
	var p := Turn.clone(state)
	for id in p.units:
		var u: Dictionary = p.units[id]
		u.startX = u.x
		u.startY = u.y
		u.moved = false
		u.attacked = false
	return p


func _new_round() -> void:
	plan = _fresh_plan()
	orders = []
	selected_id = ""
	selected_tile = Vector2i(-1, -1)
	unload_pick = {}
	_redraw()


## Try an order on my plan; keep it only if it works. Returns true when it was kept.
func _schedule_save() -> void:
	if mode != "online" and _save_timer != null:
		_save_timer.start(1.5)


func order(o: Dictionary) -> bool:
	if busy:
		return false
	if mode == "online" and (net.submitted or _bot_me()):
		say(I18n.t("Dövlətini indi kompüter idarə edir.") if _bot_me() else I18n.t("Əmrlər göndərilib. Dəyişmək üçün ↩ ilə geri al."))
		return false
	var ev := []
	var before := Turn.clone(plan)
	Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
	for e in ev:
		if e.kind == "fail":
			say(I18n.t(e.text, e.get("params", {})))
			plan = before
			_refresh()
			return false
	orders.append(o)
	var oid: String = str(o.get("unitId", ""))
	_failed.erase(oid)
	_schedule_save()
	if mode == "online":
		_sync_draft()
	for e in ev:
		Sfx.event(e, plan)
		if e.kind == "attack" and e.get("playerId") == ME:
			# only a plan: the round is played at "Turu bitir", where an enemy that moves first may leave the target tile
			# the blow back can kill my own unit: say so plainly, the plan already shows it gone
			var back := ""
			if e.get("attackerDied", false):
				back = " · ⚠ " + I18n.t("cavab zərbəsindən sənin əsgərin həlak olacaq (↩ ilə geri al)")
			elif int(e.get("retaliation", 0)) > 0:
				back = " · " + I18n.t("cavab zərbəsi: {r}", {"r": e.retaliation})
			say(I18n.t("Plan: təxminən {d} zərər", {"d": e.damage}) + (" · " + I18n.t("düşmən həlak ola bilər") if e.killed else "")
				+ back + ". " + I18n.t("Düşmən tur sonunda əvvəl yeriyib uzaqlaşsa, zərbə boşa gedə bilər."))
		else:
			say(_event_line([e]))
	if o.kind == "move":
		var foe = Rules.unit_at(state, int(o.x), int(o.y))
		if foe != null and foe.owner != ME and Diplomacy.hostile(state, ME, foe.owner):
			# the plan shows the tile empty because an attack of mine killed the enemy there, but
			# at the end of the round every army moves first and attacks come after
			say(I18n.t("Diqqət: tur sonunda əvvəl hərəkət, sonra hücum olur. Bu xanadakı düşmən o vaxt hələ yerində olacaq."))
	ordered.emit(o)
	_redraw()
	if o.kind == "move" or o.kind == "attack":
		_animate_events(ev, before)
	_float_losses(ev, plan)
	return true


## "Dağıt" asks first: the building is gone and its city loses growth (1 per level)
func ask_demolish(t: Dictionary) -> void:
	var b: Dictionary = t.building
	var lvl: int = int(b.get("level", 1))
	var c = plan.cities.get(t.ownerCity) if t.get("ownerCity") != null else null
	var body := I18n.t("{b} dağıdılacaq.", {"b": I18n.building_name(b.type)})
	if t.get("resource") != null and not Rules.kept_on_demolish(t.get("resource")):
		body += " " + I18n.t("Yer boş qalacaq.")
	if c != null and c.owner == ME:
		body += "\n" + I18n.t("{city} şəhəri -{n} inkişaf itirəcək.", {"city": c.name, "n": lvl})
	confirm(I18n.t("Əminsən?"), body, "🔨 " + I18n.t("Bəli, dağıt"), func(): order({"kind": "demolish", "x": t.x, "y": t.y}))


## "Meşəni qır" asks first too: the forest becomes open field for good (its game goes with it)
func ask_clear_forest(t: Dictionary) -> void:
	var body := I18n.t("Meşə qırılacaq, yer açıq çölə çevriləcək.")
	if t.get("resource") == "animal":
		body += " " + I18n.t("Heyvanlar da gedəcək.")
	confirm(I18n.t("Əminsən?"), body, "🪓 " + I18n.t("Bəli, qır"), func(): order({"kind": "clearForest", "x": t.x, "y": t.y}))


## A yes / no question over the map
func confirm(title: String, body: String, yes: String, cb: Callable) -> void:
	var bg := ColorRect.new()
	bg.color = UiKit.Tg.VEIL
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, UiKit.Tg.GOLD))
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(560, 0)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	bg.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	box.add_child(v)
	v.add_child(UiKit.title(title, 32, Color("ff8a80")))
	v.add_child(UiKit.label(body, 21, UiKit.TEXT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var no := UiKit.button(I18n.t("Ləğv et"), func(): bg.queue_free())
	no.add_to_group(UiKit.BACK_CLOSES)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(no)
	var ok := UiKit.button(yes, func(): bg.queue_free(); cb.call(), "danger")
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ok)
	_ui.add_child(bg)


## A red "-N" rises over a city that lost growth (a building of it was torn down or burned)
func _float_losses(ev: Array, s: Dictionary) -> void:
	for e in ev:
		if not (e.kind == "demolish" or (e.kind == "raid" and e.get("destroyed"))) or not e.get("cityId") or not e.get("growthLost"):
			continue
		var c = s.cities.get(e.cityId)
		if c == null or not sees(Vector2i(c.x, c.y)):
			continue
		var l := Label.new()
		l.text = "-%d" % int(e.growthLost)
		l.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
		l.add_theme_font_size_override("font_size", 40)
		l.add_theme_constant_override("outline_size", 10)
		l.add_theme_color_override("font_outline_color", Color("3b1a16"))
		l.add_theme_color_override("font_color", Color("ff5a4e"))
		l.z_index = 5
		add_child(l)
		var at := map.to_px(Vector2i(c.x, c.y)) + Vector2(-20, -GameMap2D.T)
		l.position = at
		var tw := create_tween()
		tw.tween_property(l, "position", at + Vector2(0, -40), 1.4)
		tw.parallel().tween_property(l, "modulate:a", 0.0, 1.4).set_delay(0.6)
		tw.tween_callback(l.queue_free)


## Take the last order back: the plan is made again from the round's start
func undo() -> void:
	unload_pick = {}
	if mode == "online" and net.submitted:
		_withdraw()
		return
	if busy or orders.is_empty():
		return
	orders.pop_back()
	var keep := orders.duplicate()
	plan = _fresh_plan()
	orders = []
	for o in keep:
		var ev := []
		Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
		orders.append(o)
	selected_id = ""
	say(I18n.t("Geri alındı"))
	_redraw()
	if mode == "online":
		_sync_draft()
	else:
		_schedule_save()


func train_villager(city_id: String) -> void:
	order({"kind": "trainVillager", "cityId": city_id})


## The guard (militia) comes out on the town's own tile. With a soldier of mine standing there, his
## button chooses that soldier and says to walk him off (the white dots show where he can go).
func guard_blocked(city: Dictionary) -> void:
	var c := Vector2i(int(city.x), int(city.y))
	var u = Rules.unit_at(plan, c.x, c.y)
	select_tile(c)
	if u != null and u.owner == ME and not u.moved and not u.get("fresh", false):
		say(I18n.t("Mühafizəçi şəhərin öz xanasında çıxır. Oradakı əsgəri seçdim: onu ağ nöqtəli xanaya apar."))
	elif u != null and u.owner == ME:
		say(I18n.t("Mühafizəçi şəhərin öz xanasında çıxır. Oradakı əsgər bu tur yeriyə bilmir: növbəti turda onu çıxar."))
	else:
		say(I18n.t("Şəhər xanası doludur – mühafizəçi üçün oranı boşalt"))


## Why this order cannot be given now (the rules' own words), or "" when it can
func why_not(o: Dictionary) -> String:
	if busy or plan.is_empty():
		return ""
	var trial := Turn.clone(plan)
	var ev := []
	Turn.apply_order(trial, Rules.player(trial, ME), o, ev)
	for e in ev:
		if e.kind == "fail":
			return I18n.t(e.text, e.get("params", {}))
	return ""


## A greyed order button still answers a click: it says why (no money, no free barracks, the limit
## is full...). A grey button that did nothing read as a click that got lost.
func explain_when_disabled(b: BaseButton, o: Dictionary) -> void:
	b.gui_input.connect(func(e: InputEvent):
		if not b.disabled or not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
			return
		var why := why_not(o)
		if why == "" and b.tooltip_text != "":
			why = b.tooltip_text.get_slice("\n", 0)
		if why != "":
			say(why))


func sees(c: Vector2i) -> bool:
	return _vis.has(c.y * int(plan.width) + c.x)


func explored(c: Vector2i) -> bool:
	var e: Array = Rules.player(plan, ME).explored
	var i := c.y * int(plan.width) + c.x
	return (i < e.size() and e[i] == 1) or _mapped.has(i) or _vis.has(i)


## seen only through spies (Kəşfiyyat): the panel says so
func spied(c: Vector2i) -> bool:
	return _intel.has(c.y * int(plan.width) + c.x)


# ---------- drawing ----------


func _redraw() -> void:
	_vis = Rules.visible_tiles(plan, ME)
	_mapped = Rules.mapped_tiles(plan, ME)
	_intel = Rules.intel_tiles(plan, ME)
	map.viewer_id = ME
	map.load_data(StateView.to_map(plan, ME))
	_sync_units(plan)
	_refresh()


func _refresh() -> void:
	_refresh_hud()
	_refresh_sheet(false)
	if _screen != null and _screen_kind != "over":
		open_screen(_screen_kind)
	if not unload_pick.is_empty():
		_show_unload_tiles()
		return
	if selected_id != "" and plan.units.has(selected_id):
		var u: Dictionary = plan.units[selected_id]
		_show_reach({} if u.moved or u.fresh else Rules.reachable(plan, u))
	else:
		selected_id = ""
		_show_reach({})


func _sync_units(s: Dictionary, vis := _vis) -> void:
	# Only my units that can still get an order this round and have none carry the yellow line.
	var ordered_ids := {}
	for o in orders:
		var ordered_id := str(o.get("unitId", ""))
		if ordered_id != "":
			ordered_ids[ordered_id] = true
	for id in units.keys():
		# a sprite whose id now names another unit goes too: a soldier trained in my plan gets the next
		# free id, but when the round is played the computers (or earlier rulers) may train first, so the
		# same id belongs to someone else. The old picture stayed and was moved to the other unit's tile:
		# ships and soldiers seemed to swap places after "Turu bitir".
		var now = s.units.get(id)
		if now == null or units[id].unit_type != String(now.type) or units[id].owner_id != String(now.owner):
			units[id].queue_free()
			units.erase(id)
	for id in s.units:
		var u: Dictionary = s.units[id]
		var at := Vector2i(u.x, u.y)
		var v: UnitView2D
		if not units.has(id):
			v = UnitView2D.new()
			_units_layer.add_child(v)
			var p := Rules.player(s, u.owner)
			v.set_meta("ruler", int(p.get("ruler", 2)))
			v.set_meta("rid", SoldierArt.ruler_of(p))
			v.setup(id, u.type, u.owner, Color(p.color), at, map, p.civId)
			v.position = _stand(s, at)
			units[id] = v
		else:
			v = units[id]
			if not v.is_walking():
				v.tile = at
				v.position = _stand(s, at)
		v.visible = u.owner == ME or vis.has(at.y * int(s.width) + at.x)
		v.set_side("me" if u.owner == ME else ("foe" if Diplomacy.relation(s, ME, u.owner) == "war" else "neutral"))
		v.set_waiting_for_order(u.owner == ME and not busy and not u.get("fresh", false) and not ordered_ids.has(id))
		_hp_label(v, u, Rules.unit_stats(s, u).hp)


func _hp_label(v: UnitView2D, u: Dictionary, max_hp: int) -> void:
	v.set_health(int(u.hp), max_hp, u.get("cargo", []).size())


## Where a unit stands on a tile: its centre (as on the phone, units are drawn over the towns)
func _stand(_s: Dictionary, at: Vector2i) -> Vector2:
	return map.to_px(at)


# ---------- disembark from ship ----------


func start_unload(ship_id: String, unit_id: String) -> void:
	unload_pick = {"shipId": ship_id, "unitId": unit_id}
	_show_unload_tiles()
	say(I18n.t("Əsgəri endirmək üçün sahildə yaşıl xanaya toxun"))


func _show_unload_tiles() -> void:
	var ship = plan.units.get(unload_pick.get("shipId", ""))
	var lit: Array[Vector2i] = []
	if ship != null:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var t = Rules.tile_at(plan, ship.x + dx, ship.y + dy)
				if t != null and (Rules.is_land(t) or t.get("road", false)) and Rules.unit_at(plan, t.x, t.y) == null:
					lit.append(Vector2i(t.x, t.y))
	_marks.show_tiles(lit, [])


# ---------- taps ----------


## Is there a control of the interface (panel, button, open screen, pop-up) at this screen point?
func _ui_covers(p: Vector2) -> bool:
	return _ui != null and _covers(_ui, p)


func _covers(n: Node, p: Vector2) -> bool:
	for c in n.get_children():
		if c is Control and c.visible:
			if c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(p):
				return true
			if _covers(c, p):
				return true
		elif c is CanvasLayer and c.visible and _covers(c, p):
			return true
	return false


func _on_tap(world: Vector2) -> void:
	if busy or _screen != null:
		return
	# the score list stayed open over the map whatever was tapped: a tap on the map closes it
	if _rank_open:
		_rank_open = false
		_refresh_cards()
	var c := pick_tile(world)
	if not map.grid.in_bounds(c):
		unload_pick = {}
		select_tile(Vector2i(-1, -1))
		return
	tap_tile(c)


## The tile under a click or a tap. Soldiers and towns are drawn taller than their tile: a soldier
## stands up over the tile behind him and a town's roofs reach two tiles back. Only the flat diamond
## used to count, so a click on a soldier's head or on a town's roofs fell on the tile behind: it
## chose that tile instead ("this land is not yours"), or sent the chosen soldier there.
## Now what is drawn in front wins: a soldier first, then a town, else the diamond under the point.
func pick_tile(world: Vector2) -> Vector2i:
	var base := map.tile_at(world)
	if map.grid == null:
		return base
	var best := Vector2i(-1, -1)
	var best_y := -INF
	for id in units:
		var v: UnitView2D = units[id]
		if not v.visible or not map.grid.in_bounds(v.tile):
			continue
		if unit_rect(v).has_point(world) and v.position.y > best_y:
			best_y = v.position.y
			best = v.tile
	if best.x >= 0:
		return best
	# a town reaches up to two tiles back: look at the tiles in front of the point
	for dy in range(0, 4):
		for dx in range(0, 4):
			var c := base + Vector2i(dx, dy)
			if not map.grid.in_bounds(c):
				continue
			var r := map.town_rect(c)
			if r.has_area() and r.has_point(world) and map.to_px(c).y > best_y:
				best_y = map.to_px(c).y
				best = c
	return best if best.x >= 0 else base


## Can this soldier hit tile c this round? "here": from where he stands; "walk": after walking
## (the round walks him up to it first, as Turn._approach does); "far": not this round, he only walks
## towards it; "stuck": he has already walked this round, so the blow will not land.
func attack_reach(u: Dictionary, c: Vector2i) -> String:
	var rng := int(Rules.unit_stats(plan, u).get("range", 1))
	if Rules.idist(u.x, u.y, c.x, c.y) <= rng:
		return "here"
	if u.moved:
		return "stuck" # he has walked this round: the blow will not land (Turn: "Hədəf uzaqdadır")
	for k in Rules.reachable(plan, u):
		var xy := Turn._xy(k)
		if Rules.idist(xy[0], xy[1], c.x, c.y) <= rng:
			return "walk"
	return "far"


## Where a soldier's figure is drawn on the board (its body, not the clear room round the picture)
static func unit_rect(v: UnitView2D) -> Rect2:
	var h := UnitView2D.KING_ART_H if v.unit_type == "king" else UnitView2D.SOLDIER_ART_H * UnitView2D.art_scale(v.unit_type)
	h *= v.scale.y
	var half := maxf(h * 0.32, 12.0)
	return Rect2(v.position + Vector2(-half, 6.0 - h), Vector2(half * 2.0, h))


## A tap on a tile (also used by tests)
func tap_tile(c: Vector2i) -> void:
	if not unload_pick.is_empty():
		var ship = plan.units.get(unload_pick.shipId)
		var u_id: String = unload_pick.unitId
		unload_pick = {}
		if ship != null and Rules.idist(ship.x, ship.y, c.x, c.y) == 1:
			var t = Rules.tile_at(plan, c.x, c.y)
			if t != null and (Rules.is_land(t) or t.get("road", false)) and Rules.unit_at(plan, c.x, c.y) == null:
				if order({"kind": "disembark", "shipId": ship.id, "unitId": u_id, "x": c.x, "y": c.y}):
					select_tile(c)
				return
		say(I18n.t("Endirmə ləğv olundu"))
		_refresh()
		return
	var key := "%d,%d" % [c.x, c.y]
	var here = Rules.unit_at(plan, c.x, c.y)
	var sel = plan.units.get(selected_id)
	if sel != null and sel.owner == ME:
		if here != null and here.owner == ME and Rules.is_naval(here.type) and not Rules.is_naval(sel.type) and not sel.moved and not sel.fresh and Rules.cargo_room(here) > 0 and Rules.idist(sel.x, sel.y, here.x, here.y) <= 1:
			if order({"kind": "embark", "unitId": sel.id, "shipId": here.id}):
				select_tile(c)
			return
		if here != null and here.owner != ME and sees(c) and Diplomacy.hostile(plan, ME, here.owner) and not sel.attacked:
			# the blow is aimed at the tile: whoever stands there when my turn comes is hit
			var reach_now := attack_reach(sel, c)
			var att_id: String = sel.id
			if order({"kind": "attack", "unitId": sel.id, "targetId": here.id, "x": c.x, "y": c.y}):
				# the panel follows the attacker (a kill moves it onto the target's tile in the plan); it used
				# to keep showing the empty tile it left
				var au = plan.units.get(att_id)
				var at := Vector2i(int(au.x), int(au.y)) if au != null else c
				if at != selected_tile:
					select_tile(at)
				# say at once whether the blow can land this round: a far target used to be ordered
				# silently and the round ended with "Hədəfə çatmadı"
				if reach_now == "walk":
					say(I18n.t("Hədəf uzaqdadır: əsgər əvvəl ona yaxınlaşacaq, sonra vuracaq."))
				elif reach_now == "far":
					say(I18n.t("Hədəf bu tur çatmır: əsgər ona doğru gedəcək, amma vura bilməyəcək."))
				elif reach_now == "stuck":
					say(I18n.t("Hədəf uzaqdadır"))
				elif not App.seen_once("tile_attack"):
					say(I18n.t("Hücum xanaya edilir: sıran çatanda orada hansı düşmən varsa, o vurulur."))
			return
		# Tapping an adjacent empty shore tile while a loaded ship is selected disembarks the first soldier
		if here == null and Rules.is_naval(sel.type) and sel.get("cargo", []).size() > 0:
			var t = Rules.tile_at(plan, c.x, c.y)
			if t != null and Rules.idist(sel.x, sel.y, c.x, c.y) == 1 and (Rules.is_land(t) or t.get("road", false)):
				if order({"kind": "disembark", "shipId": sel.id, "unitId": sel.cargo[0].id, "x": c.x, "y": c.y}):
					select_tile(c)
				return
		if reach.has(key) and here == null:
			var id: String = sel.id
			if order({"kind": "move", "unitId": id, "x": c.x, "y": c.y}) and plan.units.has(id):
				select_tile(Vector2i(plan.units[id].x, plan.units[id].y))
			return
	select_tile(c)


func select_tile(c: Vector2i) -> void:
	selected_tile = c
	var u = Rules.unit_at(plan, c.x, c.y) if map.grid.in_bounds(c) and sees(c) else null
	var was := selected_id
	selected_id = u.id if u != null and u.owner == ME else ""
	# "Ready for orders!" is the soldiers' line (plural): not the ruler or a commander, and only while the soldier can act
	if selected_id != "" and selected_id != was and not busy and u.type != "king" and u.type != "commander" \
			and not u.get("moved", false) and not u.get("attacked", false) and not u.get("fresh", false):
		Sfx.say_ready()
	if map.grid.in_bounds(c):
		selected.emit(c)
	_refresh()
	if selected_id != "" and _failed.has(selected_id):
		say(I18n.t("Keçən turun əmri icra olunmadı: {why}", {"why": _failed[selected_id]}))
	_ring.visible = map.grid.in_bounds(c)
	if _ring.visible:
		_ring.position = map.to_px(c)


func _show_reach(r: Dictionary) -> void:
	reach = r
	var lit: Array[Vector2i] = []
	for k in r:
		var xy := Turn._xy(k)
		lit.append(Vector2i(xy[0], xy[1]))
	# enemies the selected unit can attack (red diamonds)
	var foes: Array[Vector2i] = []
	var sel = plan.units.get(selected_id) if not plan.is_empty() else null
	if sel != null and sel.owner == ME and not Rules.is_naval(sel.type) and not sel.moved and not sel.get("fresh", false):
		for id in plan.units:
			var sh: Dictionary = plan.units[id]
			if sh.owner == ME and Rules.is_naval(sh.type) and Rules.cargo_room(sh) > 0 and Rules.idist(sel.x, sel.y, sh.x, sh.y) <= 1:
				var at_sh := Vector2i(sh.x, sh.y)
				if not lit.has(at_sh):
					lit.append(at_sh)
	if sel != null and sel.owner == ME and not sel.attacked and not sel.get("fresh", false):
		var rng: float = Rules.unit_stats(plan, sel).get("range", 1)
		for id in plan.units:
			var e: Dictionary = plan.units[id]
			var at := Vector2i(e.x, e.y)
			if e.owner != ME and sees(at) and Diplomacy.hostile(plan, ME, e.owner) and Rules.dist(e.x, e.y, sel.x, sel.y) <= rng:
				foes.append(at)
	_marks.show_tiles(lit, foes, _planned_aims())


## This round's attack orders as [from, to] tiles (the soldier where my plan has him, the tile aimed at)
func _planned_aims() -> Array:
	var out := []
	for o in orders:
		if o.get("kind") != "attack" or o.get("x") == null:
			continue
		var u = plan.units.get(str(o.get("unitId", "")))
		if u == null or u.owner != ME:
			continue
		out.append([Vector2i(u.x, u.y), Vector2i(int(o.x), int(o.y))])
	return out


# ---------- end of round and replay ----------


func end_turn() -> void:
	unload_pick = {}
	if busy or state.over:
		return
	if _rank_open:
		_rank_open = false
		_refresh_cards()
	if mode != "online":
		_save()
	if mode == "online":
		_show_starter()
		_send_orders()
		return
	# one phone: the next person plans the same round before it is played
	if mode == "hotseat":
		pending_orders[ME] = orders.duplicate(true)
		var hs := _humans(state)
		var i := hs.find(ME)
		if i >= 0 and i + 1 < hs.size():
			ME = hs[i + 1]
			_new_round()
			_save()
			_show_cover()
			return
	busy = true
	select_tile(Vector2i(-1, -1))
	close_screen()
	_show_starter()
	say(I18n.t("Rəqiblər düşünür…"))
	_refresh_hud()
	for p in state.players:
		Data.tree_for(p.civId, state.get("diplomacyMode", "")) # filled here: the cache is not written from the worker thread
	var mine := pending_orders.duplicate(true)
	mine[ME] = orders.duplicate(true)
	pending_orders = {}
	if mode == "ai" and not record.is_empty():
		record.orders.append(orders.duplicate(true))
	var start_state := Turn.clone(state)
	var guard := tutorial_guard.duplicate(true) if tutorial_game else {}
	if mode == "hotseat" and _humans(state).size():
		ME = _humans(state)[0] # the replay is shown to the first person
	var work := func() -> Array:
		var all := mine
		for p in start_state.players:
			if p.alive and p.isAI:
				all[p.id] = AI.plan(start_state, p.id)
				if not guard.is_empty():
					all[p.id] = guard_orders(all[p.id], guard, start_state)
		# Seed replay frames with the immutable pre-round state; an empty array disables snapshots.
		var frames := [{"state": start_state, "events": 0}]
		var next := Turn.resolve_round(start_state, all, frames)
		return [next, frames]
	if OS.has_feature("web"):
		# web builds have no threads: show "thinking" for a frame, then work on the main thread
		await get_tree().process_frame
		await get_tree().process_frame
		var res: Array = work.call()
		_after_round(res)
		return
	_thread = Thread.new()
	_thread.start(work)


func _process(delta: float) -> void:
	if mode == "online" and game_id != "":
		_poll -= delta
		if _poll <= 0.0:
			_poll = 15.0
			load_online()
		if _net_label != null and net.deadline != null and Engine.get_process_frames() % 30 == 0:
			_refresh_net()
	if _thread != null and not _leaving and not _thread.is_alive():
		var res: Array = _thread.wait_to_finish()
		_thread = null
		_after_round(res)
	if _replay_final.size():
		_replay_t -= delta
		if _replay_t <= 0.0:
			_replay_step()
	if selected_id != "" and _ring.visible and units.has(selected_id) and units[selected_id].is_walking():
		_ring.position = units[selected_id].position
	_update_hover()


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		_pointer_seen = true


## PC and browser: outline the tile a click would choose (pick_tile), green on my own land, so the
## player sees before clicking which tile it is and whether it is theirs to build on. Hidden over the
## interface, while the round is played and on touch screens (no pointer to follow).
func _update_hover(at := Vector2(-1, -1)) -> void:
	if _hover == null or rig == null or map == null or map.grid == null:
		return
	if DisplayServer.is_touchscreen_available() and not Layout.is_pc():
		_hover.visible = false
		return
	if at.x < 0 and not _pointer_seen:
		_hover.visible = false
		return
	var vp := get_viewport()
	var sp := vp.get_mouse_position() if at.x < 0 else at
	var world := rig.get_canvas_transform().affine_inverse() * sp
	var over_ui := _ui_covers(sp) or vp.gui_get_hovered_control() != null
	if busy or _screen != null or over_ui or plan.is_empty() or not vp.get_visible_rect().has_point(sp):
		_hover.visible = false
		return
	var c := pick_tile(world)
	if not map.grid.in_bounds(c) or not explored(c):
		_hover.visible = false
		return
	var t = Rules.tile_at(plan, c.x, c.y)
	_hover.own = t != null and t.get("owner") == ME
	_hover.position = map.to_px(c)
	_hover.visible = true


## The first finished game: ask once whether phone notifications may come (Android; scripts/reminders.gd)
func _ask_notifications() -> void:
	if App.reminders == null or mode == "hotseat":
		return
	get_tree().create_timer(1.2).timeout.connect(func():
		if is_instance_valid(self) and is_inside_tree():
			App.reminders.after_game(_ui))


func start_tutorial() -> void:
	_ui.add_child(Tutorial.make(self))


## The lesson sets the board up for its fight steps (only in the lesson's own game): the same change on the
## round's true state and on my plan, so the orders already given this round stay
func patch_state(edit: Callable) -> void:
	edit.call(state)
	edit.call(plan)
	_redraw()
	_save()


## While the lesson's fights run, the computer leaves the lesson's soldiers, tiles and town alone and
## does not strike my soldiers (the first fight must not be lost)
static func guard_orders(list: Array, guard: Dictionary, s: Dictionary) -> Array:
	var units: Array = guard.get("units", [])
	var tiles: Array = guard.get("tiles", [])
	var cities: Array = guard.get("cities", [])
	var me: String = guard.get("me", "")
	var out := []
	for o in list:
		if units.has(str(o.get("unitId", ""))) or cities.has(str(o.get("cityId", ""))):
			continue
		if o.kind == "attack":
			var t = s.units.get(o.get("targetId"))
			if t != null and t.owner == me:
				continue
		if o.kind in ["move", "disembark"] and o.has("x") and tiles.has("%d,%d" % [int(o.x), int(o.y)]):
			continue
		out.append(o)
	return out


## The opening draw for the turn order (then = what comes after, e.g. the one-phone cover)
func _show_draw(viewer: String, then := Callable()) -> void:
	if state.get("turnDraw") == null:
		if then.is_valid():
			then.call()
		return
	var d := OrderDraw.make(state, viewer)
	if then.is_valid():
		d.done.connect(then)
	_ui.add_child(d)


## One phone: hide the map until the next person has the phone
func _show_cover(then := Callable()) -> void:
	if _cover != null:
		_cover.queue_free()
	var p := Rules.player(plan, ME)
	var bg := PanelContainer.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 0))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	bg.add_child(v)
	var f := Home._flag(p.civId, 160)
	f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(f)
	for l in [UiKit.title(I18n.player_name(p), 40, Color(p.color).lightened(0.3)), UiKit.label("%s · %s" % [I18n.civ_short(p.civId), I18n.ruler_name(p)], 24, UiKit.DIM)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	v.add_child(UiKit.button(I18n.t("Hazıram"), func():
		_cover.queue_free()
		_cover = null
		if then.is_valid():
			then.call(), "main"))
	_cover = bg
	_ui.add_child(bg)


## A game against the computer reached its end (won, or every person here lost): one more for App.ai_games_done
func _count_ai_end() -> void:
	if _counts_as_ai_game:
		_counts_as_ai_game = false
		App.count_ai_game_done()


## A game opened (new, or a save / an online game opened again) and how it ended: Net.track sends nothing unless the server collects
func _track_start(m: String, resumed: bool) -> void:
	_track_mode = m
	Net.track("game_start", {"mode": m, "resumed": 1 if resumed else 0})


func _track_end(won: bool) -> void:
	if _track_ended or _track_mode == "":
		return
	_track_ended = true
	Net.track("game_end", {"mode": _track_mode, "result": "won" if won else "lost", "rounds": int(state.get("round", 0))})


func _game_over() -> void:
	_count_ai_end()
	_ask_notifications()
	var w = state.get("winner")
	var won: bool = state.get("winners", []).has(ME)
	_track_end(won)
	Sfx.play("victory" if won else "defeat")
	var parts := Screens.sheet(self, I18n.t("Qələbə!") if won else I18n.t("Oyun bitdi"), Rules.player(state, ME))
	# the statistics tabs take the whole sheet and scroll by themselves; the button stays at the bottom
	var body := Screens.unscroll(parts[1])
	if w != null and not won:
		var wp := Rules.player(state, w)
		body.add_child(UiKit.label(I18n.t("Oyun bitdi: {p} qalib gəldi", {"p": I18n.player_name(wp)}), 26, UiKit.GOLD, true))
	body.add_child(_my_result(won))
	body.add_child(Screens.game_statistics(state))
	_end_buttons(body, won, func(): App.go("home"))
	_screen = parts[0]
	_screen_kind = "over"
	_ui.add_child(_screen)
	Awards.hold_popups(false) # the game is over: what was earned is shown now


## What I did in this game, before the tables of all the peoples: my place, my deeds, and how near a lost
## game on points was
func _my_result(won: bool) -> Control:
	var v := VBoxContainer.new()
	v.name = "MyResult"
	v.add_theme_constant_override("separation", 4)
	var me := Rules.player(state, ME)
	var mine := Rules.score(state, ME)
	var place := 1
	for p in state.players:
		if p.id != ME and Rules.score(state, p.id) > mine:
			place += 1
	var st: Dictionary = me.get("stats", {})
	var head := I18n.t("Qalib gəldin!") if won else I18n.t("Yerin: {a} / {b}", {"a": place, "b": state.players.size()})
	v.add_child(UiKit.label(head, 26 if won else 22, UiKit.GOLD, true))
	# my deeds on the red carpet
	var u: float = UiKit.Tg.unit(get_viewport_rect().size)
	var carpet: PanelContainer = UiKit.Tg.carpet_box(u, Vector2(22, 9))
	v.add_child(carpet)
	var deeds := HBoxContainer.new()
	carpet.add_child(deeds)
	for d in [["unitsKilled", "Məhv edilən əsgər"], ["citiesCaptured", "Tutulan şəhər"], ["buildingsBuilt", "Tikilən bina"]]:
		var dv := VBoxContainer.new()
		dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dv.add_theme_constant_override("separation", 0)
		deeds.add_child(dv)
		dv.add_child(UiKit.Tg.words(str(int(st.get(d[0], 0))), 27.0 * u, UiKit.GOLD, false, UiKit.Tg.HEAVY, HORIZONTAL_ALIGNMENT_CENTER))
		dv.add_child(UiKit.Tg.words(I18n.t(d[1]), 14.0 * u, UiKit.TEXT, true, UiKit.Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER))
	var limit := int(state.get("scoreLimit", 0))
	if not won and me.alive and state.get("winMode", "") == "score" and limit > 0 and mine < limit and mine >= limit * 0.6:
		v.add_child(UiKit.label(I18n.t("Qələbəyə {n} xal qalmışdı", {"n": limit - mine}), 19, UiKit.GOLD))
	return v


## Another game with the same peoples on a new map, or home. After a loss an easier rival is offered, after a
## win a harder one (one step). Without the game's settings (the lesson, one phone, online) only home.
func _end_buttons(body: Control, won: bool, home: Callable) -> void:
	if _again.is_empty():
		body.add_child(UiKit.button(I18n.t("Ana ekran"), home, "main"))
		return
	var again := UiKit.button(I18n.t("Yenidən oyna"), func(): _play_again(""), "main")
	again.name = "PlayAgain"
	body.add_child(again)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var ids: Array = Data.game.difficulties.map(func(d): return d.id)
	var at := ids.find(_again.get("difficulty", "normal")) + (1 if won else -1)
	if at >= 0 and at < ids.size():
		var other: String = ids[at]
		var step := UiKit.button(I18n.t("Çətinlik: {d}", {"d": I18n.t(Data.game.difficulties[at].name)}), func(): _play_again(other))
		step.name = "PlayOther"
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(step)
	var hb := UiKit.button(I18n.t("Ana ekran"), home)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hb)


func _play_again(difficulty: String) -> void:
	var opts := _again.duplicate(true)
	opts["seed"] = randi() % 1000000000
	if difficulty != "":
		opts["difficulty"] = difficulty
		if App.is_new_player():
			App.pick_difficulty(difficulty)
		var kept := App.last_setup()
		if not kept.is_empty():
			kept["difficulty"] = difficulty
			App.keep_setup(kept)
	Store.count_offline_game()
	App.new_game(opts, "ai")


## Every person here lost: the statistics, then home or watch the computers play to the end
func _defeated() -> void:
	_count_ai_end()
	_track_end(false)
	_ask_notifications()
	Sfx.play("defeat")
	close_screen()
	var parts := Screens.sheet(self, I18n.t("Məğlub oldun"), Rules.player(state, ME))
	var body := Screens.unscroll(parts[1])
	var lost := Rules.player(state, ME)
	var by = lost.get("eliminatedBy")
	var line := I18n.t("Bütün şəhərlərini itirdin.")
	if by != null and Rules.find_player(state, str(by)) != null:
		line = I18n.t("{p} son şəhərini aldı.", {"p": I18n.player_name(Rules.player(state, str(by)))})
	body.add_child(UiKit.label(line + " " + I18n.t("Oyunun qalanını izləyə və ya ana ekrana qayıda bilərsən."), 22, UiKit.TEXT, true))
	body.add_child(_my_result(false))
	body.add_child(Screens.game_statistics(state))
	var watch := UiKit.button(I18n.t("Sona qədər izlə"), func():
		_watching = true
		close_screen()
		end_turn())
	body.add_child(watch)
	_end_buttons(body, false, func():
		App.send_left_game() # what was done in the lost game still counts for the achievements
		App.clear_save()
		App.go("home"))
	_screen = parts[0]
	_screen_kind = "over"
	_ui.add_child(_screen)
	Awards.hold_popups(false) # out of the game: what was earned is shown now


func _after_round(res: Array) -> void:
	_played = res[0]
	if mode == "hotseat":
		_show_cover(func(): _start_replay(res[0], res[1]))
	else:
		_start_replay(res[0], res[1])


func _start_replay(next: Dictionary, frames: Array) -> void:
	_replay_final = next
	_replay = frames
	_replay_phase_events.clear()
	_replay_idx = 0
	if frames.is_empty():
		_finish_replay()
		return
	_replay_t = 0.0
	_skip.visible = true
	Sfx.play("turn", 0.8)
	say(I18n.t("Tur oynanır…"))


## One step of the round's replay: only steps something of ours could see are shown
func _replay_step() -> void:
	if not _replay_phase_events.is_empty():
		_replay_phase_event_step()
		return

	var evs: Array = _replay_final.lastEvents
	while _replay_idx < _replay.size():
		var f: Dictionary = _replay[_replay_idx]
		_replay_idx += 1
		var fs: Dictionary = f.state
		var e = evs[f.events - 1] if f.events > 0 and f.events <= evs.size() else null
		if e == null:
			continue

		# Each ruler's phase marker spans that ruler's movement/combat/capture sequence.
		# Combat and failure events can be interleaved between successful move events.
		if e.kind == "movementBoundary":
			if e.get("boundary", "") != "start":
				continue
			var phase_start: Dictionary = fs
			var phase_end: Dictionary = fs
			var phase_moves: Array = []
			var phase_previous: Dictionary = phase_start
			var found_end := false
			while _replay_idx < _replay.size():
				var phase_frame: Dictionary = _replay[_replay_idx]
				_replay_idx += 1
				var phase_index: int = int(phase_frame.events) - 1
				var phase_event = evs[phase_index] if phase_index >= 0 and phase_index < evs.size() else null
				if phase_event == null:
					continue
				phase_end = phase_frame.state
				if phase_event.kind == "movementBoundary" and phase_event.get("boundary", "") == "end":
					found_end = true
					break
				if phase_event.kind == "move":
					phase_moves.append(phase_event)
				elif phase_event.kind != "movementBoundary":
					_replay_phase_events.append({"event": phase_event, "state": phase_frame.state, "before": phase_previous})
				phase_previous = phase_frame.state

			if not found_end:
				_replay_phase_events.clear()
				continue

			_acting = ""
			for x in phase_moves + _replay_phase_events.map(func(it): return it.event):
				if str(x.get("playerId", "")) != "":
					_acting = x.playerId
					break
			_refresh_rail()
			var phase_vis := Rules.visible_tiles(phase_end, ME)
			var start_vis := Rules.visible_tiles(phase_start, ME)
			for tile_id in start_vis:
				phase_vis[tile_id] = true
			var visible_moves: Array = []
			for move_event in phase_moves:
				if _event_seen(phase_end, move_event, phase_vis):
					visible_moves.append(move_event)

			if not visible_moves.is_empty():
				_vis = phase_vis
				plan = phase_end
				_sync_units(phase_end, phase_vis)
				_animate_events(visible_moves, phase_start)
				say("%s: %s" % [I18n.t("Sən") if _acting == ME else I18n.civ_short(Rules.player(phase_end, _acting).civId), I18n.t("Hərəkət")])
				_replay_t = STEP
				return
			if not _replay_phase_events.is_empty():
				_replay_phase_event_step()
				return
			continue

		var previous_state: Dictionary = plan
		var vis := Rules.visible_tiles(fs, ME)
		if not _event_seen(fs, e, vis):
			continue
		_vis = vis
		plan = fs
		if Turn.TILE_EVENTS.has(e.kind):
			map.viewer_id = ME
			map.load_data(StateView.to_map(fs, ME))
		_sync_units(fs, vis)
		Sfx.event(e, previous_state if e.kind == "attack" else fs, 0.9)
		say(_event_line([e], fs))
		_float_losses([e], fs)
		_replay_t = STEP
		return
	_finish_replay()


## Show interleaved combat/other events after a ruler's movement, without resetting units
## to intermediate snapshots or interrupting the existing movement animations.
func _replay_phase_event_step() -> void:
	while not _replay_phase_events.is_empty():
		var item: Dictionary = _replay_phase_events.pop_front()
		var e: Dictionary = item.event
		var fs: Dictionary = item.state
		var before: Dictionary = item.get("before", fs)
		var vis := Rules.visible_tiles(fs, ME)
		if not _event_seen(fs, e, vis):
			continue
		_vis = vis
		if Turn.TILE_EVENTS.has(e.kind):
			map.viewer_id = ME
			map.load_data(StateView.to_map(fs, ME))
		Sfx.event(e, before if e.kind == "attack" else fs, 0.9)
		say(_event_line([e], fs))
		_float_losses([e], fs)
		_replay_t = STEP
		return

func _event_seen(fs: Dictionary, e: Dictionary, vis: Dictionary) -> bool:
	if e.kind == "movementBoundary" or e.kind == "phase" or e.kind == "fail":
		return false
	if e.get("playerId") == ME:
		return true
	var w: int = fs.width
	for k in ["from", "to"]:
		var p = e.get(k)
		if p is Array and vis.has(int(p[1]) * w + int(p[0])):
			return true
	if e.has("x") and vis.has(int(e.y) * w + int(e.x)):
		return true
	if e.get("cityId") and fs.cities.has(e.cityId):
		var c: Dictionary = fs.cities[e.cityId]
		return vis.has(int(c.y) * w + int(c.x))
	if e.kind == "attack":
		return e.targetOwner == ME
	return e.kind in ["kingDied", "eliminated", "deal", "war", "offer", "gift"]


func skip_replay() -> void:
	_replay_idx = _replay.size()
	_replay_phase_events.clear()
	_finish_replay()


func _finish_replay() -> void:
	if _replay_final.is_empty():
		return
	state = _replay_final
	_played = {}
	_replay.clear()
	_replay_phase_events.clear()
	_replay_idx = 0
	_replay_final = {}
	_acting = ""
	if is_instance_valid(_starter):
		_starter.queue_free()
	_skip.visible = false
	busy = false
	if mode == "online":
		net.submitted = false
	if mode == "hotseat":
		var hs := _humans(state)
		if hs.size():
			ME = hs[0]
	_new_round()
	_save()
	_announce_round()
	_show_failed_orders()
	round_done.emit()
	if state.over and mode == "ai" and not record.is_empty():
		Awards.submit(record)
		record = {}
	if state.over and not _shown_over:
		_shown_over = true
		_game_over()
	elif not state.over and mode in ["ai", "hotseat"] and _humans(state).is_empty():
		# no person is left at this phone: say so (the bots would otherwise go on with a silent empty map)
		if not _shown_out:
			_shown_out = true
			_defeated()
		elif _watching:
			get_tree().create_timer(0.8).timeout.connect(func():
				if is_instance_valid(self) and _watching and not busy and not state.over:
					end_turn())


## After the round: which of my orders were not carried out (tapping such a soldier says why; no marks on the map)
## A move that stopped on the way (move event "short")
const SHORT_WHY := {
	"blocked": "Yol bağlı idi: əsgər mümkün qədər yaxına getdi",
	"far": "Hədəfə çatmadı: əsgər ona doğru getdi",
}


func _show_failed_orders() -> void:
	_failed = {}
	var fails: Array = []
	for e in state.get("lastEvents", []):
		if e.kind == "fail" and e.get("playerId") == ME:
			fails.append(e)
		elif e.kind == "move" and e.get("short", "") != "" and e.get("playerId") == ME:
			# stopped on the way (turn.gd _mark_short): tell the player why
			fails.append({"unitId": e.unitId, "text": SHORT_WHY.get(e.short, SHORT_WHY.blocked)})
	if fails.is_empty():
		return
	for e in fails:
		var id: String = str(e.get("unitId", ""))
		if id == "" or not units.has(id) or _failed.has(id):
			continue
		_failed[id] = I18n.t(e.text, e.get("params", {}))
	var first := I18n.t(fails[0].text, fails[0].get("params", {}))
	if fails.size() == 1:
		say(I18n.t("1 əmr icra olunmadı: {why}", {"why": first}))
	else:
		say(I18n.t("{n} əmr icra olunmadı. Əsgərə toxun, səbəbini görərsən.", {"n": fails.size()}))


## Walk the units of these move events (start excluded); s = the state before the moves
func _animate_events(ev: Array, s: Dictionary) -> void:
	for e in ev:
		if e.kind != "move" or not units.has(e.unitId):
			continue
		var v: UnitView2D = units[e.unitId]
		var from := Vector2i(e.from[0], e.from[1])
		var to := Vector2i(e.to[0], e.to[1])
		var path: Array[Vector2i] = []
		var c := from
		while c != to:
			c += Vector2i(signi(to.x - c.x), signi(to.y - c.y))
			path.append(c)
		v.position = _stand(s, from)
		v.tile = from
		v.walk(path)


func _event_line(ev: Array, s := {}) -> String:
	if s.is_empty():
		s = plan
	for i in range(ev.size() - 1, -1, -1):
		var e: Dictionary = ev[i]
		var pl = Rules.find_player(s, e.get("playerId", ""))
		var who := I18n.player_name(pl) if pl != null else ""
		match e.kind:
			"attack":
				return I18n.t("{p}: hücum – {d} zərər", {"p": who, "d": e.damage}) + (" · " + I18n.t("düşmən həlak oldu") if e.killed else "")
			"miss":
				return I18n.t("{p}: zərbə boş xanaya düşdü", {"p": who})
			"capture":
				return I18n.t("{p} {c} şəhərini tutdu", {"p": who, "c": s.cities[e.cityId].name})
			"train":
				return I18n.t("{p}: yeni əsgər", {"p": who})
			"trainVillager":
				return I18n.t("{p}: yeni kəndli", {"p": who})
			"build":
				return I18n.t("{p}: {b} tikildi", {"p": who, "b": I18n.building_name(e.building)})
			"research":
				return I18n.t("{p}: {t} araşdırıldı", {"p": who, "t": I18n.tech_name(e.techId)})
			"levelUp":
				return I18n.t("{c} böyüdü: səviyyə {n}", {"c": s.cities[e.cityId].name, "n": e.level})
			"raid":
				if e.get("target") == "road":
					if e.get("destroyed"):
						return I18n.t("{p}: körpü yandırıldı", {"p": who}) if e.get("bridge") else I18n.t("{p}: yol dağıdıldı", {"p": who})
					return I18n.t("{p}: körpü vuruldu (−{n})", {"p": who, "n": e.damage}) if e.get("bridge") else I18n.t("{p}: yol vuruldu (−{n})", {"p": who, "n": e.damage})
				return I18n.t("{p}: basqın", {"p": who})
			"demolish":
				var line := I18n.t("{p}: {b} dağıdıldı", {"p": who, "b": I18n.building_name(e.building)})
				if e.get("cityId") and s.cities.has(e.cityId):
					line += " · " + I18n.t("{city}: inkişaf -{n}", {"city": s.cities[e.cityId].name, "n": e.growthLost})
				return line
			"clearForest":
				return I18n.t("{p}: meşə qırıldı", {"p": who})
			"kingDied":
				var killer = Rules.find_player(s, e.get("by", ""))
				var by_name := I18n.player_name(killer) if killer != null else ""
				if e.get("playerId", "") == ME:
					if by_name != "":
						return I18n.t("Hökmdarın {k} tərəfindən öldürüldü! Qayıdanadək gəlir yoxdur, amma ordun əmrinə tabedir.", {"k": by_name})
					return I18n.t("Hökmdarın həlak oldu! Qayıdanadək gəlir yoxdur, amma ordun əmrinə tabedir.")
				if e.get("by", "") == ME:
					return I18n.t("{p} hökmdarını öldürdün!", {"p": who})
				if by_name != "":
					return I18n.t("{p} hökmdarı {k} tərəfindən öldürüldü!", {"p": who, "k": by_name})
				return I18n.t("{p} hökmdarını itirdi!", {"p": who})
			"war":
				return I18n.t("{p} müharibə elan etdi", {"p": who})
			"offer":
				return I18n.t("{p}: təklif göndərildi", {"p": who})
			"deal":
				if e.get("demand", false):
					return I18n.t("Tələb qəbul edildi: {t}", {"t": e.text}) if e.accepted else I18n.t("Tələb rədd edildi — müharibə!")
				return I18n.t("Razılaşma: {t}", {"t": e.text}) if e.accepted else I18n.t("Təklif rədd edildi")
			"gift":
				return I18n.t("🎁 {p}: hədiyyə — {t}", {"p": who, "t": e.text})
			"commander":
				return I18n.t("Yeni sərkərdə: {n}", {"n": I18n.unit_name("commander", pl.civId if pl != null else "")})
	return ""


## A new round begins: its line, and while my ruler is dead how long until he is back
func _announce_round() -> void:
	say(_round_summary())
	if is_instance_valid(_king_note):
		_king_note.queue_free()
	var left := int(Rules.player(state, ME).get("rebellion", 0))
	if state.over or left <= 0 or not Rules.player(state, ME).alive:
		return
	_king_note = PanelContainer.new()
	_king_note.name = "KingNote"
	var sb := UiKit.box(Color(UiKit.PANEL, 0.97), 20, UiKit.DANGER)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(18)
	_king_note.add_theme_stylebox_override("panel", sb)
	_king_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_king_note.add_child(v)
	for l in [_rail_label("☠️ " + I18n.t("Hökmdarın ölüb!"), 26, UiKit.DANGER, true), _rail_label(I18n.t("{n} tur sonra sağalacaq", {"n": left}), 22, UiKit.GOLD, true), UiKit.label(I18n.t("O vaxta qədər ordun yalnız hərəkət və hücum edə bilər"), 16, UiKit.TEXT, true)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.custom_minimum_size.x = 380
		v.add_child(l)
	_ui.add_child(_king_note)
	_king_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_king_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_king_note.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tw := _king_note.create_tween()
	tw.tween_interval(7.0) # it lets taps through, so the player can play on under it
	tw.tween_property(_king_note, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_king_note.queue_free)


func _round_summary() -> String:
	if state.over:
		var w = state.get("winner")
		var name := I18n.player_name(Rules.player(state, w)) if w != null else "—"
		return I18n.t("Oyun bitdi: {p} qalib gəldi", {"p": name})
	if _rail_ids.size() > 1:
		return I18n.t("Tur {n} · birinci: {p}", {"n": state.round, "p": _starter_name()})
	return I18n.t("Tur {n}", {"n": state.round})


# ---------- screens ----------


func open_screen(kind: String) -> void:
	# the open screen redrawn after an order: the same tab, scrolled to the same place
	var tab := 0
	var at := 0
	if _screen != null:
		if kind == _screen_kind:
			var old := _screen_tabs(_screen)
			if old != null:
				tab = old.current_tab
				at = _tab_scroll(old).scroll_vertical if _tab_scroll(old) != null else 0
		_screen.queue_free()
	_screen_kind = kind
	match kind:
		"research": _screen = Screens.research(self)
		"diplomacy": _screen = Screens.diplomacy(self)
		"army": _screen = Screens.army(self)
		"soldiers": _screen = Screens.soldiers(self)
		_: _screen = Screens.diplomacy(self)
	_ui.add_child(_screen)
	var tabs := _screen_tabs(_screen)
	if tabs != null and (tab > 0 or at > 0):
		tabs.current_tab = mini(tab, tabs.get_tab_count() - 1)
		var list := _tab_scroll(tabs)
		if list != null:
			UiKit._restore_scroll(list, at)
	screen_opened.emit(kind)


func _screen_tabs(screen: Node) -> TabContainer:
	var found := screen.find_children("*", "TabContainer", true, false)
	return found[0] if found.size() else null


func _tab_scroll(tabs: TabContainer) -> ScrollContainer:
	var page := tabs.get_current_tab_control()
	if page is ScrollContainer:
		return page
	var found := page.find_children("*", "ScrollContainer", true, false) if page != null else []
	return found[0] if found.size() else null


func close_screen() -> void:
	var was := _screen_kind
	if _screen != null:
		_screen.queue_free()
	_screen = null
	_screen_kind = ""
	if was != "":
		screen_closed.emit(was)


## Popup modal showing the full turn order when clicking the right-side "Sıran X/Y" panel
func _open_turn_order() -> void:
	if plan.is_empty():
		return
	var overlay := ColorRect.new()
	overlay.color = UiKit.Tg.VEIL
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			overlay.queue_free())
	_ui.add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(500 if _wide else 660, 0)
	var sb := UiKit.box(UiKit.PANEL, 18, UiKit.LINE)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var tl := UiKit.title(I18n.t("Oyun sırası"), 26)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	var close_b: Button = UiKit.Tg.cross(1.0 if _wide else 1.8, func(): overlay.queue_free(), I18n.t("Bağla"), UiKit.TEXT)
	close_b.add_to_group(UiKit.BACK_CLOSES)
	head.add_child(close_b)
	v.add_child(OrderDraw.rounds_box(plan, int(plan.round), 3))
	v.add_child(UiKit.label(I18n.t("Hər tur sıra bir addım dəyişir: birinci olan axıra keçir. Hərəkət, hücum və zəbt bu sıra ilə baş verir."), 15, UiKit.DIM))
	var order_ids: Array = []
	for pl in TurnOrder.turn_order(plan):
		order_ids.append(pl.id)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(420, minf(order_ids.size() * 44.0 + 12.0, 420.0))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 6)
	sc.add_child(lv)
	var place := 0
	for id in order_ids:
		var pl := Rules.player(plan, id)
		if pl.alive:
			place += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.modulate.a = 1.0 if pl.alive else 0.55
		var p_lbl := UiKit.label("%d." % place if pl.alive else "-", 16, UiKit.GOLD, true)
		p_lbl.custom_minimum_size.x = 26
		p_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(p_lbl)
		var dot := ColorRect.new()
		dot.color = Color(pl.color)
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var nm_text := I18n.civ_short(pl.civId) + (" · " + I18n.t("Sən") if pl.id == ME else "")
		var nm := UiKit.label(nm_text, 16, UiKit.GOLD if pl.id == ME else UiKit.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.clip_text = true
		row.add_child(nm)
		var st_text := ("☠️ " + I18n.t("məğlub")) if not pl.alive else ("🏳 " + I18n.t("təslim olub")) if pl.get("surrendered", false) else (("🤖 " + I18n.t("kompüter oynayır")) if pl.get("controlledBy") == "bot" else (I18n.t("üsyanda") if int(pl.get("rebellion", 0)) > 0 else I18n.t("oynayır")))
		var st := UiKit.label(st_text, 14, UiKit.DIM)
		st.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(st)
		lv.add_child(row)


# ---------- HUD ----------


func _hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	# Desktop / landscape tablet: a classic strategy layout (resources and population across the top,
	# mini map, selection and commands along the bottom). Portrait phones keep their own layout.
	_wide = get_viewport_rect().size.x > get_viewport_rect().size.y
	UiKit.small_k = 1.1 if _wide else 1.4
	UiKit.retheme()
	_ui.theme = UiKit.theme()

	# --- top bar (home-screen mock-up): the four resources with their income, the round and the goal,
	# the ranking badge; a gold rule with small diamonds underneath ---
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	# the carved low-poly frame of the menus, its corners drawn small to fit the bar
	var tb := UiKit.box(UiKit.Tg.MENU, 0)
	tb.content_margin_left = 14
	tb.content_margin_right = 8
	tb.content_margin_top = 6 if _wide else 8
	tb.content_margin_bottom = 12 if _wide else 14
	top.add_theme_stylebox_override("panel", tb)
	top.draw.connect(func(): UiKit.Tg.gold_line(top, top.size.x, top.size.y - 7.0, 1.6))
	_ui.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2 if _wide else 6)
	top.add_child(tv)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	tv.add_child(chips)
	if _wide:
		chips.add_theme_constant_override("separation", 10)
		chips.add_child(_brand())
		chips.add_child(_bar_sep())
	for k in ["food", "wood", "stone", "gold"]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		if _wide:
			# a dark pill with a thin gold edge: the picture, the amount and the income
			var pill := PanelContainer.new()
			var pb := StyleBoxEmpty.new()
			pill.add_theme_stylebox_override("panel", pb)
			pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pill.mouse_filter = Control.MOUSE_FILTER_PASS
			chips.add_child(pill)
			pill.add_child(h)
			_res_chips[k] = pill
		else:
			chips.add_child(h)
			_res_chips[k] = h
		if _wide:
			# value and income side by side, close together; a pointer resting on it explains it
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.custom_minimum_size.x = 96
			h.add_child(_art_rect("r_" + k, 28))
			var val := UiKit.label("", 22, UiKit.TEXT, true)
			val.autowrap_mode = TextServer.AUTOWRAP_OFF
			val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(val)
			var inc := UiKit.label("", 17, UiKit.OK, true)
			inc.autowrap_mode = TextServer.AUTOWRAP_OFF
			inc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(inc)
			_res_labels[k] = [val, inc]
			continue
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(_art_rect("r_" + k, 42))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", -9)
		cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cv)
		var inc := UiKit.label("", 15, UiKit.OK, true)
		inc.autowrap_mode = TextServer.AUTOWRAP_OFF
		var val := UiKit.label("", 30, UiKit.TEXT, true)
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		cv.add_child(val)
		cv.add_child(inc)
		_res_labels[k] = [val, inc]
	if not _wide:
		chips.add_child(_bar_sep())
	if _wide:
		# idle villagers, right after the resources: a click goes to the next building without one
		chips.add_child(_bar_sep())
		_idle_pill = _idle_chip()
		chips.add_child(_idle_pill)
		# villagers, soldiers and ships against their room; a click goes to the next of them
		for spec in [["villager", "l_villager", next_free_workplace], ["swords", "l_swords", func(): _next_of(false)], ["ship", "l_ship", func(): _next_of(true)]]:
			chips.add_child(_count_chip(spec[0], spec[1], spec[2]))
		_net_slot = chips.get_child_count()
		var push := Control.new()
		push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		push.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(push)
		chips.add_child(_bar_sep())
	# the round and the goal (score limit or conquest)
	var meta := VBoxContainer.new()
	meta.add_theme_constant_override("separation", -2)
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.add_child(meta)
	_meta_round = UiKit.label("", 20 if _wide else 27, UiKit.TEXT, true)
	_meta_round.autowrap_mode = TextServer.AUTOWRAP_OFF
	_meta_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta.add_child(_meta_round)
	var goal := HBoxContainer.new()
	goal.add_theme_constant_override("separation", 4)
	goal.alignment = BoxContainer.ALIGNMENT_CENTER
	meta.add_child(goal)
	if _wide:
		# how far the score is toward the limit, as a thin gold bar under the round
		_goal_bar = UiKit.thin_bar(1.0, Color(1, 1, 1, 0.14))
		_goal_bar.custom_minimum_size = Vector2(120, 4)
		_goal_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var gf := UiKit.box(UiKit.GOLD, 2)
		gf.set_content_margin_all(0)
		_goal_bar.add_theme_stylebox_override("fill", gf)
		meta.add_child(_goal_bar)
		meta.move_child(_goal_bar, 1)
	_meta_goal_icon = _icon_rect("castle", 18 if _wide else 24)
	goal.add_child(_meta_goal_icon)
	_meta_goal = RichTextLabel.new()
	_meta_goal.bbcode_enabled = true
	_meta_goal.fit_content = true
	_meta_goal.autowrap_mode = TextServer.AUTOWRAP_OFF
	_meta_goal.scroll_active = false
	_meta_goal.custom_minimum_size.x = 10
	_meta_goal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meta_goal.add_theme_font_override("normal_font", UiKit.font("Commissioner_500Medium"))
	_meta_goal.add_theme_font_size_override("normal_font_size", 16 if _wide else 21)
	_meta_goal.add_theme_color_override("default_color", UiKit.GOLD)
	goal.add_child(_meta_goal)
	chips.add_child(_bar_sep())
	# the ranking badge: your place in a gold ring; tap for the list
	_btn_rank = _rank_chip()
	if _wide:
		_btn_rank.custom_minimum_size = Vector2(60, 46)
	chips.add_child(_btn_rank)
	if true:
		# the gear sits in the bar on every layout, at the very top right
		var gear_bar: Button
		if _wide:
			gear_bar = UiKit.picture_button("yt_gear_cap", _open_menu, Vector2(44, 44), 34.0)
			gear_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			# phone: a 46 px gear in a touch area as tall as the row and 64 px wide, which reaches on
			# up to the screen's top edge, right to its side and down over the runic band (about
			# 80 × 95 px, so at least 48 dp on a phone); a thumb no longer misses it
			gear_bar = UiKit.picture_button("yt_gear_cap", _open_menu, Vector2(64, 0), 46.0)
			gear_bar.size_flags_vertical = Control.SIZE_FILL
			gear_bar.touch_pad = PackedFloat32Array([3, tb.content_margin_top, tb.content_margin_right, 6 + 20])
		gear_bar.tooltip_text = I18n.t("Ayarlar")
		chips.add_child(gear_bar)
	_net_label = UiKit.label("", 15 if _wide else 17, UiKit.TURQ, true)
	_net_label.visible = false
	if _wide:
		# computer: the round's clock sits in the bar itself, so the bar never grows a second row
		_net_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_net_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# a long list of who is still playing is cut at the bar's free room; the full line is the tooltip
		_net_label.clip_text = true
		_net_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_net_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_net_label.mouse_filter = Control.MOUSE_FILTER_PASS
		chips.add_child(_net_label)
		chips.move_child(_net_label, _net_slot)
	else:
		tv.add_child(_net_label)
	# kept for the tests' log line
	_top_res = Label.new()
	_top_res.visible = false
	tv.add_child(_top_res)
	# the runic band of the mock-up along the bottom edge of the bar
	var band := TextureRect.new()
	band.texture = UiKit.art("rune_band")
	band.stretch_mode = TextureRect.STRETCH_TILE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.custom_minimum_size.y = 12 if _wide else 20
	band.visible = false
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(band)
	top.resized.connect(func():
		band.offset_left = -12
		band.offset_right = 12)

	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(bottom)
	_toast = UiKit.label("", 18 if _wide else 26, UiKit.TEXT, true)
	var toast_box := UiKit.box(UiKit.PANEL, 0, UiKit.Tg.GOLD)
	toast_box.content_margin_top = 8
	toast_box.content_margin_bottom = 8
	_toast.add_theme_stylebox_override("normal", toast_box)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	bottom.add_child(_toast)
	_banner = PanelContainer.new()
	_banner_sig = "-"
	_banner.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 16, UiKit.GOLD))
	_banner.visible = false
	bottom.add_child(_banner)
	_skip = UiKit.button(I18n.t("Keç"), skip_replay)
	_skip.visible = false
	bottom.add_child(_skip)
	var wide_layout := _wide
	if _wide:
		# messages float in the middle above the strip instead of running across the whole screen
		for n in [_toast, _banner, _skip]:
			n.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_toast.autowrap_mode = TextServer.AUTOWRAP_OFF
	var dock := PanelContainer.new()
	# wide screens: one low band along the bottom edge, as in classic strategy games (mini map on
	# the left, the selection in the middle, commands and End turn on the right); it never grows
	var band_h := 106.0
	if wide_layout:
		var bk := UiKit.box(UiKit.Tg.MENU, 0)
		bk.set_content_margin_all(8)
		bk.content_margin_top = 12
		dock.add_theme_stylebox_override("panel", bk)
		dock.mouse_filter = Control.MOUSE_FILTER_STOP
		bottom.offset_left = 0
		bottom.offset_right = 0
		bottom.offset_bottom = 0
	else:
		var dk := UiKit.box(UiKit.PANEL, 0)
		dk.content_margin_left = 14
		dk.content_margin_right = 14
		dk.content_margin_top = 20
		dk.content_margin_bottom = 8
		dock.add_theme_stylebox_override("panel", dk)
	bottom.add_child(dock)
	# the gold line along its top edge, on a phone with the small roof of the panels
	dock.draw.connect(func(): UiKit.Tg.gold_line(dock, dock.size.x, 2.0, 1.6, -1.0 if _wide else dock.size.x / 2.0))
	var dv: BoxContainer
	var content_host: VBoxContainer
	var action_host: Control
	if wide_layout:
		var band_v := VBoxContainer.new()
		band_v.add_theme_constant_override("separation", 8)
		dock.add_child(band_v)
		# the runic band of the top bar, again along the top edge of the bottom band
		var rune := TextureRect.new()
		rune.texture = UiKit.art("rune_band")
		rune.stretch_mode = TextureRect.STRETCH_TILE
		rune.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rune.custom_minimum_size.y = 12
		rune.visible = false
		rune.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band_v.add_child(rune)
		dock.resized.connect(func():
			rune.offset_left = -8
			rune.offset_right = 8)
		dv = HBoxContainer.new()
		dv.add_theme_constant_override("separation", 6)
		dv.custom_minimum_size.y = band_h
		band_v.add_child(dv)
		# left: QOŞUN, the soldier types this city can train, a page at a time with < and >
		_army_mod = TilePanel.module(I18n.upper(I18n.t("Qoşun")))
		dv.add_child(_army_mod)
		var left := HBoxContainer.new()
		left.add_theme_constant_override("separation", 4)
		_army_mod.add_child(left)
		# a small "?" beside the soldiers: my army's health, prices and traits
		var help_col := VBoxContainer.new()
		help_col.alignment = BoxContainer.ALIGNMENT_CENTER
		left.add_child(help_col)
		help_col.add_child(_help_btn())
		_army_prev = _page_btn("‹", -1)
		left.add_child(_army_prev)
		_unit_bar = HBoxContainer.new()
		_unit_bar.add_theme_constant_override("separation", 5)
		left.add_child(_unit_bar)
		_army_next = _page_btn("›", 1)
		left.add_child(_army_next)
		# middle: what is chosen (a unit, a city, a building), each in its own captioned part
		var info_panel := PanelContainer.new()
		info_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dv.add_child(info_panel)
		content_host = VBoxContainer.new()
		content_host.add_theme_constant_override("separation", 3)
		info_panel.add_child(content_host)
		# right: the commands and the gold End turn
		var actions_panel := HBoxContainer.new()
		actions_panel.add_theme_constant_override("separation", 6)
		dv.add_child(actions_panel)
		action_host = actions_panel
	else:
		dv = VBoxContainer.new()
		dv.add_theme_constant_override("separation", 6)
		dock.add_child(dv)
		content_host = dv
		action_host = dv
	_hint = UiKit.label(I18n.t("Vahidə və ya şəhərə kliklə. Xəritəni siçanla sürüşdür.") if Layout.is_pc() else I18n.t("Vahidə və ya şəhərə toxun. Xəritəni barmaqla sürüşdür."), 17 if _wide else 26, UiKit.TEXT)
	content_host.add_child(_hint)
	_hint.visible = not wide_layout
	# wide screens: the line of what is still open this round says more than the general hint
	if wide_layout:
		# with nothing chosen, the capital's part: its name, what is still open, villager and guard
		_idle_mod = TilePanel.module(I18n.upper(I18n.t("Şəhər")))
		_idle_mod.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content_host.add_child(_idle_mod)
		var idle_v := VBoxContainer.new()
		idle_v.add_theme_constant_override("separation", 2)
		_idle_mod.add_child(idle_v)
		var idle_top := HBoxContainer.new()
		idle_top.add_theme_constant_override("separation", 12)
		idle_v.add_child(idle_top)
		_idle_head = UiKit.title("", 20, UiKit.GOLD)
		_idle_head.autowrap_mode = TextServer.AUTOWRAP_OFF
		idle_top.add_child(_idle_head)
		_todo = RichTextLabel.new()
		_todo.bbcode_enabled = true
		_todo.fit_content = true
		_todo.scroll_active = false
		_todo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_todo.add_theme_font_override("normal_font", UiKit.font("Commissioner_500Medium"))
		_todo.add_theme_font_override("bold_font", UiKit.font("Commissioner_700Bold"))
		_todo.add_theme_font_size_override("normal_font_size", 17)
		_todo.add_theme_font_size_override("bold_font_size", 17)
		_todo.add_theme_color_override("default_color", UiKit.TEXT)
		_todo.autowrap_mode = TextServer.AUTOWRAP_OFF
		_todo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_todo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_todo.add_theme_font_size_override("normal_font_size", 15)
		_todo.add_theme_font_size_override("bold_font_size", 15)
		idle_top.add_child(_todo)
		# and the two things a capital trains most: a villager and a guard
		_quick = HBoxContainer.new()
		_quick.add_theme_constant_override("separation", 10)
		idle_v.add_child(_quick)
	_sheet = PanelContainer.new()
	_sheet.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_sheet.visible = false
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wide_layout:
		# the selection fills the column's middle and scrolls inside it
		content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_host.add_child(_sheet)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.add_child(sc)
	if wide_layout:
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		# the column keeps its width: what is too wide wraps (or is cut), never pushes it off screen
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_sheet_body = MarginContainer.new()
	_sheet_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sc.add_child(_sheet_body)

	# ---- actions: research, diplomacy, undo and the gold end-turn button ----
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END if wide_layout else BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	action_host.add_child(row)
	if wide_layout:
		row.add_theme_constant_override("separation", 6)
		_btn_tech = _cmd_btn("book", I18n.t("Araşdırma"), func(): open_screen("research"), I18n.t("Araşdırmalar: yeni binalar, əsgərlər və güclər"))
		_btn_dip = _cmd_btn("alliance", I18n.t("Diplomatiya"), func(): open_screen("diplomacy"), I18n.t("Sülh, ittifaq, ticarət və müharibə"))
		_btn_undo = _cmd_btn("g-undo", I18n.t("Geri"), undo, I18n.t("Son əmri geri al"))
		for c in [_btn_tech, _btn_dip, _btn_undo]:
			row.add_child(c)
		_btn_end = _end_btn(I18n.t("Turu bitir"), end_turn)
		_btn_end.tooltip_text = I18n.t("Əmrləri təsdiqlə və turu bitir")
		_btn_end.custom_minimum_size = Vector2(230, band_h - 8.0)
		(_btn_end.get_node("Text") as Label).add_theme_font_size_override("font_size", 28)
		row.add_child(_btn_end)
	else:
		_btn_tech = _ring_btn("b_book", I18n.t("Araşdırma"), func(): open_screen("research"))
		_btn_dip = _ring_btn("b_scroll", I18n.t("Diplomatiya"), func(): open_screen("diplomacy"))
		_btn_undo = _ring_btn("g-undo", I18n.t("Geri"), undo)
		_btn_end = _end_btn(I18n.t("Turu bitir"), end_turn)
		for c in [_btn_tech, _btn_dip, _btn_undo, _btn_end]:
			row.add_child(c)
	_dip_badge = Label.new()
	_dip_badge.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	_dip_badge.add_theme_font_size_override("font_size", 14)
	_dip_badge.add_theme_color_override("font_color", Color.WHITE)
	_dip_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dip_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var db := UiKit.disc(Color("b3342a"), 26, UiKit.PANEL)
	db.set_border_width_all(2)
	db.content_margin_left = 6
	db.content_margin_right = 6
	_dip_badge.add_theme_stylebox_override("normal", db)
	_dip_badge.custom_minimum_size = Vector2(26, 26)
	_dip_badge.position = Vector2(66, -2) if not wide_layout else Vector2(_btn_dip.custom_minimum_size.x - 28, 4)
	_dip_badge.visible = false
	_btn_dip.add_child(_dip_badge)

	# ---- on the map (added after bottom so expanded rank & turn order cards are never hidden behind the dock) ----
	var over := Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(over)
	top.resized.connect(func(): over.offset_top = top.size.y)
	# top left: the small logo; top right: the gear (sound, back to the menu) and, lower, zoom and centre
	# (wide screens: no logo over the map, and the gear lives in the top bar)
	if false:
		var logo := TextureRect.new()
		logo.texture = UiKit.art("logo")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.custom_minimum_size = Vector2(118, 118)
		over.add_child(logo)
		logo.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 10)
	if false:
		var gear := UiKit.picture_button("yt_gear_round", _open_menu, Vector2(62, 62))
		over.add_child(gear)
		gear.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		gear.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# zoom (one pill: + on top, − below) and centre, at the top right under the gear
	var zoom := VBoxContainer.new()
	zoom.add_theme_constant_override("separation", 8)
	zoom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(zoom)
	var pill := TextureRect.new()
	pill.texture = UiKit.art("zoom_pill")
	pill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pill.stretch_mode = TextureRect.STRETCH_SCALE
	pill.custom_minimum_size = Vector2(58, 118)
	zoom.add_child(pill)
	pill.visible = not wide_layout
	var halves := VBoxContainer.new()
	halves.set_anchors_preset(Control.PRESET_FULL_RECT)
	halves.add_theme_constant_override("separation", 0)
	pill.add_child(halves)
	for z in [1.25, 0.8]:
		var hb := Button.new()
		hb.flat = true
		hb.focus_mode = Control.FOCUS_NONE
		hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for st in ["normal", "hover", "pressed", "focus"]:
			hb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		hb.pressed.connect(UiKit._click)
		hb.pressed.connect(func(): _zoom(z))
		halves.add_child(hb)
	zoom.add_child(UiKit.picture_button("center", _center_view, Vector2(58, 64)))
	zoom.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	zoom.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# wide screens: the mouse wheel zooms and the centre button sits beside the mini map
	zoom.visible = false
	zoom.offset_top = 12 if wide_layout else 12 + 62 + 12
	zoom.offset_bottom = zoom.offset_top + zoom.get_combined_minimum_size().y
	# at the bottom right just above the dock: villagers (with how many stand idle), soldiers and
	# ships against their limits
	_pop_card = _glass_card()
	_pop_card.custom_minimum_size.x = 150
	over.add_child(_pop_card)
	_pop_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_pop_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pop_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var lift := func():
		if true:
			return
		_pop_card.offset_bottom = -bottom.size.y - 12.0
		_pop_card.offset_top = _pop_card.offset_bottom - _pop_card.get_combined_minimum_size().y
	bottom.resized.connect(lift)
	top.resized.connect(lift)
	_pop_card.minimum_size_changed.connect(lift)
	if true:
		# a small card at the top right of the map, so the bottom of the map stays clear
		_pop_card.custom_minimum_size.x = 292
		# phone: at the top right of the map (the gear moved up into the bar), across from the order
		_pop_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
		_pop_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_pop_card.grow_vertical = Control.GROW_DIRECTION_END
		var sb: StyleBox = _pop_card.get_theme_stylebox("panel").duplicate()
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		_pop_card.add_theme_stylebox_override("panel", sb)
	# the ranking list opens under the top bar, left of the gear
	_rank_card = _glass_card()
	_rank_card.custom_minimum_size.x = 250
	_rank_card.visible = false
	_rank_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_rank_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rank_card.gui_input.connect(func(e):
		# a tap closes the list; a finger that scrolled it does not
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_rank_press_y = e.position.y
			elif absf(e.position.y - _rank_press_y) < 12.0:
				_rank_open = false
				_refresh_cards())
	over.add_child(_rank_card)
	_rank_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_rank_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_rank_card.offset_right = -12
	# under the logo: this round's order ("Sıran")
	_rail = _glass_card()
	var rail_sb: StyleBox = _rail.get_theme_stylebox("panel")
	rail_sb.content_margin_left = 8
	rail_sb.content_margin_right = 8
	_rail.visible = false
	_rail.mouse_filter = Control.MOUSE_FILTER_STOP
	_rail.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rail.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			_open_turn_order())
	over.add_child(_rail)
	_rail.position = Vector2(10, 10)


## Wide screens: tooltips of the resources, the command badges, the "still open" line and the mini map
func _refresh_wide() -> void:
	var p := Rules.player(plan, ME)
	var inc := Rules.player_income(plan, p)
	var names := {"food": I18n.t("Ət"), "wood": I18n.t("Taxta"), "stone": I18n.t("Daş"), "gold": I18n.t("Qızıl")}
	for k in _res_chips:
		_res_chips[k].tooltip_text = I18n.t("{r}: {n} · hər tur +{i}", {"r": names[k], "n": int(p.resources[k]), "i": int(inc[k])})
	var ready := _ready_units().size()
	var free := Rules.free_villagers(plan, ME)
	var waiting := _free_workplaces().size()
	_refresh_quick()
	_refresh_unit_bar()
	_btn_tech.disabled = busy
	_btn_dip.disabled = busy
	for b in [_btn_tech, _btn_dip]:
		_act_text(b, b.find_child("Text", true, false).text)
	var parts := PackedStringArray()
	if ready > 0:
		parts.append(I18n.t("[b]{n}[/b] əsgər hələ yeriməyib", {"n": ready}))
	if free > 0:
		parts.append(I18n.t("[b]{n}[/b] boş kəndli", {"n": free}))
	if _todo != null:
		_todo.text = ("[color=#e9b949]•[/color] " + "   [color=#e9b949]•[/color] ".join(parts)) if parts.size() else "[color=#57a85a]✓[/color] " + I18n.t("Bu tur üçün hər şey hazırdır")


## Wide screens: Villager and Guard from the capital, shown while nothing is selected
func _refresh_quick() -> void:
	if _quick == null:
		return
	UiKit.clear(_quick)
	var me := Rules.player(plan, ME)
	var cities := Rules.cities_of(plan, ME)
	if busy or cities.is_empty():
		return
	var city: Dictionary = cities[0]
	for c in cities:
		if c.get("isCapital", false):
			city = c
	if _idle_head != null:
		_idle_head.text = I18n.city_name(String(city.name)) + " – " + I18n.t("Səviyyə {n}", {"n": city.level})
	TilePanel.btn_h = 44
	var cid: String = city.id
	var vc: Dictionary = Data.units.villagerCost
	var vb := TilePanel._action_btn("villager", I18n.t("Kəndli"), vc, func(): train_villager(cid), "second", me.rebellion == 0 and Rules.can_train_villager(plan, ME) and Rules.can_afford(me.resources, vc), me.resources)
	explain_when_disabled(vb, {"kind": "trainVillager", "cityId": cid})
	_quick.add_child(vb)
	var mc: Dictionary = Rules.unit_cost(me, "militia")
	var free_tile: bool = Rules.unit_at(plan, city.x, city.y) == null
	var guard_order := {"kind": "train", "cityId": cid, "unitType": "militia"}
	# a soldier on the town's tile does not grey the guard out: the button then chooses that soldier
	# and says to walk him off (it used to be grey with the reason only in a tooltip)
	var guard := TilePanel._action_btn(TilePanel._unit_icon_name("militia"), I18n.unit_name("militia", me.civId), mc, func():
		var town = plan.cities.get(cid)
		if town != null and Rules.unit_at(plan, town.x, town.y) != null:
			guard_blocked(town)
		else:
			order(guard_order), "second", me.rebellion == 0 and Rules.can_train_soldier(plan, ME) and Rules.can_afford(me.resources, mc), me.resources)
	if not free_tile:
		guard.tooltip_text = I18n.t("Mühafizəçi şəhərin öz torpağında çıxır: əvvəlcə oradakı əsgəri çək")
	explain_when_disabled(guard, guard_order)
	_quick.add_child(guard)


## Wide screens: the city whose orders the band shows: the chosen city of mine, else the capital
func _band_city():
	var cities := Rules.cities_of(plan, ME)
	if cities.is_empty():
		return null
	var c = Rules.city_at(plan, selected_tile.x, selected_tile.y) if map.grid.in_bounds(selected_tile) else null
	if c != null and c.get("owner") == ME:
		return c
	for cc in cities:
		if cc.get("isCapital", false):
			return cc
	return cities[0]


## the barracks or port tile the QOŞUN part trains on ({} = any free one of the city)
var _band_spot := {}


## Wide screens: the QOŞUN part, one button per soldier type the city can train (the guard has its
## own button in the city's part), a page at a time; it shows for my city or with nothing chosen, and
## steps aside for a field or a unit away from my cities, so the map keeps its room
func _refresh_unit_bar() -> void:
	if _unit_bar == null:
		return
	var city = _band_city()
	var chosen := map.grid.in_bounds(selected_tile)
	var on_city = Rules.city_at(plan, selected_tile.x, selected_tile.y) if chosen else null
	var me := Rules.player(plan, ME)
	# my own barracks or port chosen: its soldiers or ships, and they come out right there
	_band_spot = {}
	var here := []
	if chosen and on_city == null:
		var ct: Dictionary = Rules.tile_at(plan, selected_tile.x, selected_tile.y)
		here = TilePanel.trainable_here(plan, me, ct)
		if not here.is_empty():
			_band_spot = {"x": selected_tile.x, "y": selected_tile.y}
			city = plan.cities[ct.ownerCity]
	var show: bool = city != null and not busy and (not chosen or not here.is_empty() or (on_city != null and on_city.get("owner") == ME))
	if _army_mod != null:
		_army_mod.visible = show
	if not show:
		UiKit.clear(_unit_bar)
		_unit_bar_sig = ""
		return
	var types := here
	if here.is_empty():
		for ut in Rules.trainable_units(plan, me, city):
			if String(ut) != "militia":
				types.append(String(ut))
	# after most taps the bar says the same: then it stays. What its buttons show and allow: the prices, my
	# resources, the room for soldiers and ships and the free barracks.
	var sig := str([city.id, _band_spot, me.rebellion, _army_page, int(plan.round), get_viewport_rect().size.x >= 1500, me.resources, me.techs.size(), Rules.can_train_soldier(plan, ME), Rules.can_train_ship(plan, ME),
		types.map(func(ut): return [ut, Rules.unit_cost(me, ut), Rules.free_barracks(plan, city, Rules.unit_barracks_level(ut, String(me.civId), me.get("ruler"))) != null])])
	if sig == _unit_bar_sig:
		return
	_unit_bar_sig = sig
	UiKit.clear(_unit_bar)
	_army_prev.visible = false
	_army_next.visible = false
	if types.is_empty():
		# no barracks yet: the first soldier stands there greyed, and says what opens it
		var locked := _unit_type_btn(me, city, "warrior")
		locked.disabled = true
		_act_text(locked, I18n.unit_name("warrior", me.civId, SoldierArt.ruler_of(me)))
		locked.tooltip_text = I18n.t("Ordu üçün şəhər torpağında Qışla tik")
		var lock := _icon_rect("lock", 18, UiKit.TEXT)
		lock.position = Vector2(locked.custom_minimum_size.x - 24, 6)
		locked.add_child(lock)
		_unit_bar.add_child(locked)
		return
	# as many as fit beside the city's part; the rest behind < and >
	var per := 5 if get_viewport_rect().size.x >= 1500 else 4
	if types.size() > per:
		var pages := ceili(types.size() / float(per))
		_army_page = clampi(_army_page, 0, pages - 1)
		_army_prev.visible = true
		_army_next.visible = true
		_army_prev.disabled = _army_page == 0
		_army_next.disabled = _army_page >= pages - 1
	else:
		_army_page = 0
	for i in range(_army_page * per, mini(types.size(), (_army_page + 1) * per)):
		_unit_bar.add_child(_unit_type_btn(me, city, types[i], true))


## Wide screens: < or > beside the soldier types
func _page_btn(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(22, 62)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", UiKit.GOLD)
	b.add_theme_color_override("font_disabled_color", Color(UiKit.GOLD, 0.25))
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := UiKit.box(UiKit.PANEL2 if st == "hover" else UiKit.PANEL, 8, Color(UiKit.GOLD, 0.3 if st != "disabled" else 0.1))
		sb.set_border_width_all(1)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(func():
		_army_page += step
		_refresh_unit_bar())
	b.visible = false
	return b


## Wide screens: the game's mark at the far left of the top bar: the wolf of the logo and the name
func _brand() -> Control:
	# the player's ruler, as in the mock-up: the face in a carved frame, the name and the state
	var h := HBoxContainer.new()
	h.name = "Brand"
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p: Dictionary = Rules.player(state, ME) if not state.is_empty() else {}
	if p.is_empty():
		return h
	# a tap on the ruler opens its sheet (mock-up 27): the ten shared soldiers and its own 11th
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	h.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	h.tooltip_text = I18n.t("Hökmdar məlumatı")
	h.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed):
			_open_ruler_sheet())
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Yurt.small_box("lp_tile", 17, 0.6, Vector4(3, 3, 3, 3)))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(frame)
	frame.add_child(TilePanel._portrait(p, 42.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := UiKit.label(I18n.upper(I18n.ruler_name(p)), 18, UiKit.GOLD)
	t.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(t)
	var w := UiKit.label(I18n.civ_name(String(p.civId)), 13, UiKit.TEXT, true)
	w.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(w)
	return h


func _open_ruler_sheet() -> void:
	var p: Dictionary = Rules.player(state, ME)
	var rid := String(p.get("rulerId", "")) if p.get("rulerId") is String else ""
	var royal := String(Data.roster.get(rid, {}).get("unitType", "")) if rid != "" else ""
	RulerSheet.open(_ui, String(p.civId), Rules.ruler_level(p), royal, rid)


## Wide screens: a count in the top bar ("3/3" villagers, soldiers or ships), its picture, its words
## in the tip; a click goes to the next of them
func _count_chip(key: String, art: String, cb: Callable) -> PanelContainer:
	var pill := PanelContainer.new()
	var pb := UiKit.box(UiKit.PANEL, 0, UiKit.LINE)
	pb.set_border_width_all(1)
	pb.content_margin_left = 6
	pb.content_margin_right = 10
	pb.content_margin_top = 3
	pb.content_margin_bottom = 3
	pill.add_theme_stylebox_override("panel", pb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pill.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			UiKit._click()
			cb.call())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)
	var pic := _art_rect(art, 26) if UiKit.art(art) != null else _icon_rect(key, 22)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pic)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.add_theme_font_override("normal_font", UiKit.font("Commissioner_700Bold"))
	t.add_theme_font_size_override("normal_font_size", 17)
	t.add_theme_color_override("default_color", UiKit.TEXT)
	h.add_child(t)
	_pop_labels[key] = [pill, t]
	return pill


## Wide screens: "Boş işçi: 2" in the top bar; a click goes to the next building with no villager
func _idle_chip() -> PanelContainer:
	var pill := PanelContainer.new()
	var pb := UiKit.box(UiKit.PANEL, 0, UiKit.LINE)
	pb.set_border_width_all(1)
	pb.content_margin_left = 8
	pb.content_margin_right = 12
	pb.content_margin_top = 4
	pb.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", pb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pill.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			UiKit._click()
			next_free_workplace())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(h)
	h.add_child(_icon_rect("hammer", 22))
	_idle_text = RichTextLabel.new()
	_idle_text.bbcode_enabled = true
	_idle_text.fit_content = true
	_idle_text.scroll_active = false
	_idle_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_idle_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_idle_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_idle_text.add_theme_font_override("normal_font", UiKit.font("Commissioner_700Bold"))
	_idle_text.add_theme_font_size_override("normal_font_size", 16)
	_idle_text.add_theme_color_override("default_color", UiKit.TEXT)
	h.add_child(_idle_text)
	return pill


## A soldier type to train: its picture, its name and its price; dim when it cannot be trained now
func _unit_type_btn(me: Dictionary, city: Dictionary, ut: String, small := false) -> Button:
	var cost: Dictionary = Rules.unit_cost(me, ut)
	var naval := Rules.is_naval(ut)
	var spot = Rules.free_barracks(plan, city, Rules.unit_barracks_level(ut, String(me.civId), me.get("ruler")))
	var ok: bool = not busy and me.rebellion == 0 and Rules.can_afford(me.resources, cost) and (Rules.can_train_ship(plan, ME) if naval else (Rules.can_train_soldier(plan, ME) and spot != null))
	var what := {"kind": "train", "cityId": String(city.id), "unitType": ut}
	what.merge(_band_spot)
	var name := I18n.unit_name(ut, me.civId, SoldierArt.ruler_of(me))
	var tip := name + " · " + UiKit.cost_text(cost)
	for line in ArmyView.price_reasons(me, ut, Rules.unit_cost_parts(me, ut).parts):
		tip += "\n" + String(line[0])
	var b := _cmd_btn("swords", name, func(): order(what), tip)
	b.disabled = not ok
	explain_when_disabled(b, what)
	var pic: Texture2D = UnitView2D.soldier_art(String(me.civId), ut, int(me.get("ruler", 2)) + 1, SoldierArt.ruler_of(me))
	var face := TextureRect.new()
	face.name = "Pic"
	face.texture = pic if pic != null else MapArt.icon(TilePanel._unit_icon_name(ut))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(44, 44) if small else Vector2(42, 42)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var old: Control = b.find_child("Pic", true, false)
	var v := old.get_parent()
	var at := old.get_index()
	v.remove_child(old)
	old.queue_free()
	v.add_child(face)
	v.move_child(face, at)
	face.name = "Pic"
	v.add_theme_constant_override("separation", 0)
	# the price, small, under the name; red when it cannot be paid
	if small:
		b.custom_minimum_size = Vector2(62, 74)
		v.find_child("Text", true, false).visible = false
	var price := UiKit.label(UiKit.cost_text(cost), 10 if small else 11, UiKit.TEXT if Rules.can_afford(me.resources, cost) else UiKit.DANGER, true)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(price)
	_act_text(b, name)
	if small:
		v.find_child("Text", true, false).visible = false
	return b


## The small round "?" over the soldier types: opens my army with its health, prices and traits
func _help_btn() -> Button:
	var q := Button.new()
	q.text = "?"
	q.focus_mode = Control.FOCUS_NONE
	q.custom_minimum_size = Vector2(26, 26)
	q.tooltip_text = I18n.t("Əsgərlərin canı, qiyməti və özəllikləri")
	q.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	q.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	q.add_theme_font_size_override("font_size", 15)
	q.add_theme_color_override("font_color", UiKit.GOLD)
	q.add_theme_color_override("font_hover_color", UiKit.ON_GOLD)
	for st in ["normal", "hover", "pressed"]:
		var sb := UiKit.box(UiKit.GOLD if st != "normal" else UiKit.PANEL, 0, UiKit.GOLD)
		sb.set_border_width_all(1)
		q.add_theme_stylebox_override(st, sb)
	q.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	q.pressed.connect(UiKit._click)
	q.pressed.connect(func(): open_screen("soldiers"))
	return q


## Wide screens: select my next soldier (or ship), the ones that can still move first, and look at it
func _next_of(naval: bool) -> void:
	if busy or _screen != null:
		return
	var list := []
	for u in Rules.units_of(plan, ME):
		if Rules.is_naval(String(u.type)) == naval:
			list.append(u)
	if list.is_empty():
		# a tap on "0/0 Gəmi" used to do nothing at all
		say(I18n.t("Gəmin yoxdur: sahildə {b} tik, sonra şəhərdə gəmi hazırla.", {"b": I18n.building_name("port")}) if naval else I18n.t("Əsgərin yoxdur: şəhərdə əsgər hazırla."))
		return
	list.sort_custom(func(a, b):
		var ra: bool = not a.moved
		var rb: bool = not b.moved
		return ra if ra != rb else String(a.id) < String(b.id))
	var at := 0
	for i in list.size():
		if list[i].id == selected_id:
			at = (i + 1) % list.size()
	var u: Dictionary = list[at]
	select_tile(Vector2i(u.x, u.y))
	rig.focus_on(map.to_px(Vector2i(u.x, u.y)))


## My soldiers and ships that can still move this round
func _ready_units() -> Array:
	var out := []
	for u in Rules.units_of(plan, ME):
		if not u.moved and not u.fresh and not Rules.reachable(plan, u).is_empty():
			out.append(u)
	out.sort_custom(func(a, b): return String(a.id) < String(b.id))
	return out


## My workplaces with no villager in them
func _free_workplaces() -> Array:
	var out := []
	for t in plan.tiles:
		var b = t.get("building")
		if t.get("owner") == ME and b != null and Rules.is_workplace(b.type) and not b.get("worked", false):
			out.append(t)
	return out


## The next soldier that has not moved yet: select it and bring it into view (button and Tab)
func next_ready_unit() -> void:
	if busy or _screen != null:
		return
	var list := _ready_units()
	if list.is_empty():
		say(I18n.t("Bütün əsgərlər bu tur yeriyib"))
		return
	var at := 0
	for i in list.size():
		if list[i].id == selected_id:
			at = (i + 1) % list.size()
	var u: Dictionary = list[at]
	select_tile(Vector2i(u.x, u.y))
	rig.focus_on(map.to_px(Vector2i(u.x, u.y)))


## The next building that waits for a villager: select it so the "send a villager" order is at hand
func next_free_workplace() -> void:
	if busy or _screen != null:
		return
	var list := _free_workplaces()
	# a tap that did nothing looked broken: say why
	if Rules.free_villagers(plan, ME) == 0:
		say(I18n.t("Boş kəndli yoxdur: hamısı işləyir. Şəhərdə yeni kəndli hazırla."))
		return
	if list.is_empty():
		say(I18n.t("Kəndlilər üçün boş bina yoxdur: şəhər torpağında yeni bina tik."))
		return
	var at := 0
	for i in list.size():
		if Vector2i(list[i].x, list[i].y) == selected_tile:
			at = (i + 1) % list.size()
	var t: Dictionary = list[at]
	select_tile(Vector2i(t.x, t.y))
	rig.focus_on(map.to_px(Vector2i(t.x, t.y)))


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_TAB:
		next_ready_unit()
		get_viewport().set_input_as_handled()


## The pictures of the command buttons in one colour, keeping their shading, so the row reads as one set
static var _mono_mat: ShaderMaterial


static func _mono() -> ShaderMaterial:
	if _mono_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = dot(t.rgb, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(vec3(mix(0.5, 1.0, smoothstep(0.15, 0.75, l))) * tint.rgb, t.a * tint.a);
}"""
		_mono_mat = ShaderMaterial.new()
		_mono_mat.shader = sh
	return _mono_mat


## Wide screens: a command button of the bottom band (one-colour picture over a short label, a
## tooltip under the pointer); every button of the band looks the same
func _cmd_btn(icon: String, text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(88, 88)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = tip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# the bronze plate of the menus (yurt look): brighter under the pointer, dim when it can't be used
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := UiKit.box({"normal": UiKit.PANEL, "hover": UiKit.PANEL2, "pressed": UiKit.BG, "disabled": UiKit.PANEL}[st], 0)
		sb.set_content_margin_all(6)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic: TextureRect = _icon_rect(icon, 38)
	ic.name = "Pic"
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var l := UiKit.label(text, 15, UiKit.TEXT, true)
	l.name = "Text"
	l.visible = text != ""
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	return b


## A picture from the phone's icon set, `size` pixels square
func _icon_rect(name: String, size: float, tint := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = MapArt.icon(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate = tint
	return r


## A picture from res://art/ui (cut from the mock-ups), `size` pixels on its longer side
func _art_rect(name: String, size: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiKit.art(name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A thin gold upright line between the groups of the top bar
func _bar_sep() -> ColorRect:
	var r := ColorRect.new()
	r.color = UiKit.GOLD_DEEP
	r.custom_minimum_size = Vector2(2, 40 if _wide else 56)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A round button with a gold rim and the label under it (research, diplomacy, undo)
func _ring_btn(icon: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.custom_minimum_size = Vector2(116, 104)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var r := 34.0
	var ic: TextureRect = _icon_rect(icon, 54) if UiKit.art(icon) == null else _art_rect(icon, 54)
	ic.name = "Pic"
	b.add_child(ic)
	var place := func(dy: float): ic.position = Vector2(b.size.x / 2.0 - ic.custom_minimum_size.x / 2.0, r + 3.0 - ic.custom_minimum_size.y / 2.0 + dy)
	b.resized.connect(func(): place.call(0.0))
	b.button_down.connect(func(): place.call(2.0))
	b.button_up.connect(func(): place.call(0.0))
	var l := UiKit.label(text, 16, UiKit.TEXT)
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -34
	l.offset_left = -6
	l.offset_right = 6
	b.add_child(l)
	return b


## The gold "end turn" plate (its label is the child "Text", like the round buttons)
func _end_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(300, 104)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not _wide else Control.SIZE_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.draw.connect(func():
		Yurt.cut_plate(b, Rect2(Vector2.ZERO, b.size), true)
		var mode := b.get_draw_mode()
		b.self_modulate = Color(0.55, 0.55, 0.55) if b.disabled else (Color(0.84, 0.82, 0.8) if mode in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED] else (Color(1.08, 1.07, 1.04) if mode == BaseButton.DRAW_HOVER else Color.WHITE)))
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var l := UiKit.label(text, 42, UiKit.ON_GOLD)
	l.name = "Text"
	l.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 16
	l.offset_right = -16
	l.offset_bottom = -6
	b.add_child(l)
	return b


## The gear in the top bar: one window with the settings (sound, text size, language) and, under
## them, back to the menu and (online) surrender
func _open_menu() -> void:
	var actions := [[I18n.t("Əsas menyu"), "tg_i_exit", func(): _leave("online" if mode == "online" else "home")]]
	# online: give up. The computer plays my empire from now on; if one person is left, they win
	if _can_surrender():
		actions.append([I18n.t("Təslim ol"), "tg_i_flag", func():
			for c in _ui.get_children():
				if c.has_meta("settings"):
					c.queue_free()
			_ask_surrender()])
	# a complaint: the game is saved, the page opens; «Davam et» brings the player back
	var complain := func():
		load("res://scripts/complaints.gd").return_to = "online" if mode == "online" else "home"
		_leave("complaints" if Net.logged_in() else "account")
	UiKit.open_settings(_ui, _reopen, actions, complain)


## Open this game again (after a new text size, so the whole screen is built with it)
func _reopen() -> void:
	if mode == "online" and game_id != "":
		App.open_online(game_id)
		return
	_save()
	if App.load_save() != null:
		App.continue_game()


func _zoom(f: float) -> void:
	if rig != null:
		rig._zoom_at(f, get_viewport_rect().size / 2.0)


## Back to the capital (or the king if the capital is lost)
func _center_view() -> void:
	if rig == null:
		return
	for c in Rules.cities_of(plan, ME):
		if c.isCapital:
			rig.focus_on(map.to_px(Vector2i(c.x, c.y)))
			return
	for u in Rules.units_of(plan, ME):
		if u.type == "king":
			rig.focus_on(map.to_px(Vector2i(u.x, u.y)))
			return


## The ranking badge in the top bar: your place in a gold ring, "/ players" under it; tap to open the list
func _rank_chip() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.custom_minimum_size = Vector2(88, 80)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(func():
		_rank_open = not _rank_open
		_refresh_cards())
	var badge := UiKit.art("rank_badge")
	b.draw.connect(func():
		if badge != null:
			var side := minf(b.size.x, b.size.y * 1.12)
			b.draw_texture_rect(badge, Rect2((b.size.x - side) / 2.0, (b.size.y - side) / 2.0 + 2.0, side, side), false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -9 if _wide else -17)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_bottom = -9 if _wide else -14
	b.add_child(v)
	_rank_place = UiKit.label("", 20 if _wide else 32, UiKit.GOLD, true)
	_rank_place.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rank_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rank_place)
	_rank_score = UiKit.label("", 11 if _wide else 14, UiKit.TEXT, true)
	_rank_score.add_theme_constant_override("line_spacing", 0)
	_rank_score.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rank_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rank_score)
	return b


func _act_text(b: Button, text: String) -> void:
	var l: Label = b.find_child("Text", true, false)
	if l != null:
		l.text = text
		l.modulate.a = 0.5 if b.disabled else 1.0
	var pic: Control = b.find_child("Pic", true, false)
	if pic != null:
		pic.modulate.a = 0.4 if b.disabled else 1.0
	var num: Control = b.find_child("Num", true, false)
	if num != null:
		num.modulate.a = 0.5 if b.disabled else 1.0
	b.queue_redraw()


## A dark see-through card on the map
func _glass_card() -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Yurt.small_box("yt_plate", 17, 0.9, Vector4(13, 10, 13, 10)))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _refresh_hud() -> void:
	if _top_res == null:
		return
	var p := Rules.player(plan, ME)
	var inc := Rules.player_income(plan, p)
	var r: Dictionary = p.resources
	for k in _res_labels:
		_res_labels[k][0].text = str(int(r[k]))
		_res_labels[k][1].text = "+%d" % int(inc[k])
	_top_res.text = "🍖%d +%d   🪵%d +%d   🪨%d +%d   🪙%d +%d" % [r.food, inc.food, r.wood, inc.wood, r.stone, inc.stone, r.gold, inc.gold]
	var wm = plan.get("winMode")
	if wm != null and wm != "rounds":
		_meta_round.text = I18n.t("Tur {n}", {"n": plan.round})
	else:
		_meta_round.text = I18n.t("Tur {n}", {"n": "%d/%d" % [mini(int(plan.round), int(plan.get("maxRounds", plan.round))), int(plan.get("maxRounds", plan.round))]})
	if _goal_bar != null:
		_goal_bar.visible = wm == "score" and plan.get("scoreLimit") != null
		if _goal_bar.visible:
			_goal_bar.max_value = maxf(1.0, float(plan.scoreLimit))
			_goal_bar.value = float(Rules.score(plan, ME))
	if _idle_text != null:
		var fr := Rules.free_villagers(plan, ME)
		_idle_text.text = I18n.t("Boş işçi") + ": [color=#%s]%d[/color]" % [(UiKit.GOLD if fr > 0 else UiKit.DIM).to_html(false), fr]
		_idle_pill.tooltip_text = I18n.t("Boş kəndlilər: binaya göndər")
	if wm == "score" and plan.get("scoreLimit"):
		_meta_goal_icon.texture = MapArt.icon("trophy")
		_meta_goal.text = "%d[color=#a3a8c6]/%d[/color]" % [Rules.score(plan, ME), int(plan.scoreLimit)]
		_meta_goal_icon.visible = true
	elif wm == "conquest":
		_meta_goal_icon.texture = MapArt.icon("castle")
		_meta_goal.text = I18n.t("fəth")
		_meta_goal_icon.visible = true
	else:
		_meta_goal_icon.visible = false
		_meta_goal.text = ""
	_refresh_cards()
	_act_text(_btn_end, I18n.t("Gözlə...") if busy else I18n.t("Turu bitir"))
	_btn_end.disabled = busy or state.over
	_btn_undo.disabled = busy or orders.is_empty()
	if mode == "online":
		_act_text(_btn_end, I18n.t("Tur bitdi") if net.submitted else (I18n.t("Gözlə...") if busy else I18n.t("Turu bitir")))
		_btn_end.disabled = busy or state.over or net.submitted or _bot_me()
		_btn_undo.disabled = busy or (orders.is_empty() and not net.submitted)
		_refresh_net()
	_act_text(_btn_undo, I18n.t("Geri") + (" · %d" % orders.size() if orders.size() else ""))
	_act_text(_btn_tech, I18n.t("Araşdırma"))
	_act_text(_btn_dip, I18n.t("Diplomatiya"))
	var offers := 0
	var d = plan.get("diplomacy")
	if d != null:
		for o in d.offers:
			if o.to == ME:
				offers += 1
	_dip_badge.text = str(offers)
	_dip_badge.visible = offers > 0
	if _wide:
		_refresh_wide()


## The cards on the map: villagers and soldiers out of the room, the ranking, your place in the order
func _refresh_cards() -> void:
	if _pop_card == null or plan.is_empty():
		return
	var p := Rules.player(plan, ME)
	var vil: int = int(p.villagers)
	var free := Rules.free_villagers(plan, ME)
	var cap := Rules.villager_cap(plan, ME)
	var army := Rules.army_count(plan, ME)
	var acap := Rules.army_cap(plan, ME)
	var ships := 0
	for u in Rules.units_of(plan, ME):
		if Rules.is_naval(u.type):
			ships += 1
	var scap := 0
	for t in plan.tiles:
		if t.get("owner") != ME:
			continue
		var b = t.get("building")
		if b != null and b.type == "port":
			scap += Rules.port_level(t)
	if not _pop_labels.is_empty():
		# the idle ones have their own pill beside it on wide screens
		var fs := ("[color=#a3a8c6][font_size=12] · [/font_size][/color][color=#e9b949][font_size=12]" + I18n.t("{n} boş", {"n": free}) + "[/font_size][/color]") if free > 0 and not _wide else ""
		_pop_labels.villager[1].text = "%d[color=#a3a8c6][font_size=12]/%d[/font_size][/color]%s" % [vil, cap, fs]
		_pop_labels.villager[0].tooltip_text = I18n.t("Kəndlilər: {w} işləyir · {f} boş", {"w": vil - free, "f": free})
		_pop_labels.swords[1].text = "%d[color=#a3a8c6][font_size=12]/%d[/font_size][/color]" % [army, acap]
		_pop_labels.swords[0].tooltip_text = I18n.t("Ordu: {n} / {c}", {"n": army, "c": acap})
		_pop_labels.ship[1].text = "%d[color=#a3a8c6][font_size=12]/%d[/font_size][/color]" % [ships, scap]
		_pop_labels.ship[0].tooltip_text = I18n.t("Gəmilər: {n} / {c}", {"n": ships, "c": scap})
	# wide screens: the counts are in the top bar, the map's corner stays clear
	_pop_card.visible = not _wide
	# this runs after every tap: the card is built again only when what it says changes
	var sig := "" if _wide else str([vil, cap, free, army, acap, ships, scap])
	if sig != _pop_sig:
		_pop_sig = sig
		UiKit.clear(_pop_card)
		if sig != "":
			_pop_card.add_child(_pop_card_body(vil, cap, free, army, acap, ships, scap))
	_refresh_rank()


## Small: one line each, a click goes to the next idle workplace, soldier or ship
func _pop_card_body(vil: int, cap: int, free: int, army: int, acap: int, ships: int, scap: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	var fsw := "  [bgcolor=#e5ae48][color=#2b1608][font_size=22] " + I18n.t("{n} boş", {"n": free}) + " [/font_size][/color][/bgcolor]" if free > 0 else ""
	var lines := [["villager", vil, cap, " [color=#b9cfcb][font_size=22]" + I18n.t("Kəndli") + "[/font_size][/color]" + fsw, next_free_workplace, I18n.t("Kəndlilər: {w} işləyir · {f} boş", {"w": vil - free, "f": free})],
		["swords", army, acap, " [color=#b9cfcb][font_size=22]" + I18n.t("Qoşun") + "[/font_size][/color]", func(): _next_of(false), I18n.t("Ordu: {n} / {c}", {"n": army, "c": acap})],
		["ship", ships, scap, " [color=#b9cfcb][font_size=22]" + I18n.t("Gəmi") + "[/font_size][/color]", func(): _next_of(true), I18n.t("Gəmilər: {n} / {c}", {"n": ships, "c": scap})]]
	for ln in lines:
		var row := _card_line(ln[0], ln[1], ln[2], true)
		var rt: RichTextLabel = row.get_child(1)
		rt.text += ln[3]
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.tooltip_text = ln[5]
		var cb: Callable = ln[4]
		row.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				cb.call())
		v.add_child(row)
		var bar := _card_bar(ln[1], ln[2])
		bar.custom_minimum_size.y = 7
		v.add_child(bar)
	# the phone has no "?" over the soldiers: the army's details open from here
	var army_info := UiKit.button(I18n.t("Ordu məlumatı"), func(): open_screen("army"), "second")
	army_info.custom_minimum_size = Vector2(0, 80)
	army_info.add_theme_font_size_override("font_size", 28)
	v.add_child(army_info)
	return v


## The ranking: everyone's place and score; rivals not met yet stay unnamed
func _refresh_rank() -> void:
	var rows := []
	for pl in plan.players:
		rows.append({"id": pl.id, "score": Rules.score(plan, pl.id) if pl.alive else 0, "p": pl})
	rows.sort_custom(func(a, b): return a.score > b.score)
	var mine := 0
	for i in rows.size():
		if rows[i].id == ME:
			mine = i + 1
	if _rank_place != null:
		_rank_place.text = str(mine)
		_rank_score.text = "/%d" % rows.size()
		_btn_rank.tooltip_text = I18n.t("{n} xal", {"n": Rules.score(plan, ME)})
	_rank_card.visible = _rank_open
	UiKit.clear(_rank_card)
	if not _rank_open:
		_refresh_rail()
		return
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_card.add_child(rv)
	_rank_card.custom_minimum_size.x = 250
	if _rank_open:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.mouse_filter = Control.MOUSE_FILTER_PASS
		rv.add_child(sc)
		var list_v := VBoxContainer.new()
		list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_v.add_theme_constant_override("separation", 4)
		list_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sc.add_child(list_v)
		for i in rows.size():
			var pl: Dictionary = rows[i].p
			var known: bool = pl.id == ME or pl.get("met", []).has(ME) or Rules.player(plan, ME).get("met", []).has(pl.id) or not pl.alive
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.modulate.a = 1.0 if pl.alive else 0.55
			var place := UiKit.label("%d." % (i + 1), 14, UiKit.DIM)
			place.custom_minimum_size.x = 22
			place.autowrap_mode = TextServer.AUTOWRAP_OFF
			place.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(place)
			var dot := ColorRect.new()
			dot.color = Color(pl.color) if known else UiKit.Tg.LINE
			dot.custom_minimum_size = Vector2(10, 10)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(dot)
			var nm := UiKit.label(I18n.t("Sən") if pl.id == ME else (I18n.civ_short(pl.civId) if known else I18n.t("❓ Naməlum")), 15, UiKit.GOLD if pl.id == ME else UiKit.TEXT)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			nm.autowrap_mode = TextServer.AUTOWRAP_OFF
			nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(nm)
			var inf := UiKit.label("🏘️%d · %d" % [Rules.cities_of(plan, pl.id).size(), rows[i].score] if pl.alive else I18n.t("məğlub"), 14, UiKit.DIM)
			inf.autowrap_mode = TextServer.AUTOWRAP_OFF
			inf.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(inf)
			list_v.add_child(h)
		# every row is shown; the list scrolls only when it would run past the map's free space
		var rank_max_h := maxf(240.0, get_viewport_rect().size.y - 560.0)
		sc.custom_minimum_size = Vector2(236, minf(list_v.get_combined_minimum_size().y + 4.0, rank_max_h))
	_refresh_rail()


## "Sıran" under the logo: who acts 1st, 2nd, 3rd… this round. The first one is gold; while the round is
## played back the ruler acting now has a frame. A tap opens the full list with the next rounds.
func _refresh_rail() -> void:
	if _rail == null or plan.is_empty():
		return
	if _replay_final.is_empty():
		# during the replay the list stays the one of the round being shown
		_rail_ids = []
		for pl in TurnOrder.turn_order(plan):
			_rail_ids.append(pl.id)
	_rail.visible = _rail_ids.size() > 1 and not state.get("over", false)
	var sig := "%d/%d" % [_rail_ids.find(ME), _rail_ids.size()]
	if sig == _rail_sig:
		return
	_rail_sig = sig
	UiKit.clear(_rail)
	# Small on the map: my place, then the flags of the first four who act. A tap opens the full order with
	# the round rotation explained.
	var k := 0.62 if _wide else 1.0
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(6 * k))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.add_child(col)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(18 * k))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(h)
	var mine := _rail_ids.find(ME)
	var label := _rail_label(I18n.t("Tur sırası"), 16 if _wide else 26, UiKit.TEXT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(label)
	h.add_child(_rail_label("%s/%d" % [str(mine + 1) if mine >= 0 else "-", _rail_ids.size()], 16 if _wide else 26, UiKit.GOLD, true))
	var flags := HBoxContainer.new()
	flags.add_theme_constant_override("separation", roundi(9 * k))
	flags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(flags)
	for i in mini(4, _rail_ids.size()):
		# mine stands in a gold edge
		var edge := PanelContainer.new()
		var eb := UiKit.box(UiKit.GOLD if _rail_ids[i] == ME else Color(0, 0, 0, 0), 0)
		eb.set_content_margin_all(roundi(3 * k))
		edge.add_theme_stylebox_override("panel", eb)
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var f := Home._flag(String(Rules.player(plan, _rail_ids[i]).civId), 42.0 * k)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.add_child(f)
		flags.add_child(edge)
	if _rail_ids.size() > 4:
		flags.add_child(_rail_label("+%d" % (_rail_ids.size() - 4), 14 if _wide else 25, UiKit.DIM, true))
	_rail.reset_size()


func _rail_label(text: String, size: int, color: Color, bold := false) -> Label:
	var l := UiKit.label(text, size, color, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _starter_name() -> String:
	if _rail_ids.is_empty():
		return ""
	return I18n.t("Sən") if _rail_ids[0] == ME and mode != "hotseat" else I18n.civ_short(Rules.player(plan, _rail_ids[0]).civId)


## "Turu bitir" was pressed: a short banner says who goes first in this round
func _show_starter() -> void:
	if is_instance_valid(_king_note):
		_king_note.queue_free()
	_refresh_rail()
	if _rail_ids.size() < 2:
		return
	if is_instance_valid(_starter):
		_starter.queue_free()
	_starter = PanelContainer.new()
	var sb := UiKit.box(Color(UiKit.PANEL, 0.96), 20, UiKit.GOLD)
	sb.set_border_width_all(2)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_starter.add_theme_stylebox_override("panel", sb)
	_starter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_starter.add_child(h)
	var flag := Home._flag(Rules.player(plan, _rail_ids[0]).civId, 54)
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(flag)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(_rail_label(I18n.t("Tur {n} · birinci başlayır", {"n": int(plan.round)}), 17, UiKit.DIM))
	v.add_child(_rail_label(_starter_name(), 26, UiKit.GOLD, true))
	_ui.add_child(_starter)
	_starter.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_starter.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_starter.grow_vertical = Control.GROW_DIRECTION_BOTH
	var tw := _starter.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_starter, "modulate:a", 0.0, 0.35)
	tw.tween_callback(_starter.queue_free)


func _card_line(icon: String, n: int, cap: int, small := false) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_icon_rect(icon, 34 if small else 24))
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.scroll_active = false
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.add_theme_font_override("normal_font", UiKit.font("Commissioner_700Bold"))
	t.add_theme_font_size_override("normal_font_size", 28 if small else 20)
	t.add_theme_color_override("default_color", UiKit.TEXT)
	t.text = "%d[color=#b9cfcb][font_size=%d]/%d[/font_size][/color]" % [n, 22 if small else 16, cap]
	h.add_child(t)
	return h


func _card_bar(n: int, cap: int) -> Control:
	var bg := Panel.new()
	bg.custom_minimum_size = Vector2(0, 5)
	bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 0))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := Panel.new()
	f.add_theme_stylebox_override("panel", UiKit.box(UiKit.DANGER if n >= cap and cap > 0 else UiKit.Tg.RIM, 0))
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.anchor_bottom = 1.0
	f.anchor_right = clampf(float(n) / cap, 0.0, 1.0) if cap > 0 else 0.0
	bg.add_child(f)
	return bg


## bar = false: the soldier types were just drawn by _refresh_hud
func _refresh_sheet(bar := true) -> void:
	if _sheet == null:
		return
	UiKit.clear(_sheet_body)
	if _wide and bar:
		_refresh_unit_bar()
	if busy or not map.grid.in_bounds(selected_tile):
		_sheet.visible = false
		_hint.visible = not busy and not _wide # wide: the "still open" line and the train buttons say more
		if _idle_mod != null:
			_idle_mod.visible = not busy
		return
	_sheet.visible = true
	_hint.visible = false
	if _idle_mod != null:
		_idle_mod.visible = false
	var content := TilePanel.build(self, selected_tile)
	_sheet_body.add_child(content)
	# Compact on PC/landscape so the map stays spacious and bottom tiles remain clickable
	var sc: ScrollContainer = _sheet.get_child(0)
	var vp := get_viewport().get_visible_rect().size
	var wide := vp.x > vp.y
	# The map stays the main surface, but a city's cards must fit without scrolling a tiny strip
	# (128 px on a PC showed one row of orders at a time). Short sheets stay short.
	if _wide:
		# the column's middle panel gives the sheet its height; it scrolls inside
		if selected_tile != _sheet_tile:
			sc.scroll_vertical = 0
		_sheet_tile = selected_tile
		return
	var most := minf(vp.y * 0.36, 380.0) if wide else vp.y * 0.46
	# an order given from a long list must not throw the list back to its top
	var keep := sc.scroll_vertical if selected_tile == _sheet_tile else 0
	_sheet_tile = selected_tile
	sc.scroll_vertical = 0
	await get_tree().process_frame
	if is_instance_valid(content) and content.get_parent() == _sheet_body:
		sc.custom_minimum_size.y = minf(content.get_combined_minimum_size().y + 12.0, most)
		await get_tree().process_frame
		if is_instance_valid(content) and content.get_parent() == _sheet_body:
			sc.custom_minimum_size.y = minf(content.get_combined_minimum_size().y + 12.0, most)
			if keep > 0:
				await get_tree().process_frame
				if is_instance_valid(sc):
					sc.scroll_vertical = keep


func say(text: String) -> void:
	if _toast:
		_toast.text = text
		_toast.visible = text != ""


func _markers() -> void:
	_marks = MapOverlay.new(map)
	add_child(_marks)
	_ring = TileRing.new()
	add_child(_ring)
	_hover = TileRing.new()
	_hover.hover = true
	add_child(_hover)
	_units_layer = Node2D.new()
	_units_layer.y_sort_enabled = true
	_units_layer.z_index = 2
	add_child(_units_layer)


# ---------- online ----------


func _bot_me() -> bool:
	return mode == "online" and not plan.is_empty() and Rules.player(plan, ME).get("controlledBy") == "bot"


## I gave up ("Təslim ol"): the computer plays my empire for good
func _surrendered_me() -> bool:
	return mode == "online" and not plan.is_empty() and bool(Rules.player(plan, ME).get("surrendered", false))


func _can_surrender() -> bool:
	return mode == "online" and game_id != "" and not plan.is_empty() and not state.get("over", false) and bool(Rules.player(plan, ME).get("alive", false)) and not _surrendered_me()


## Ask before giving up, and say what it pays: after 15 minutes of the game it counts as a loss
## (the server decides); before that, leaving earns no Qut
func _ask_surrender() -> void:
	var body := I18n.t("Dövlətini kompüter idarə edəcək və onu geri ala bilməyəcəksən. Hamı təslim olsa, sonda qalan oyunçu qalib olur.")
	var r: Dictionary = await Net.call_api("GET", "/api/games/%s/surrender" % game_id)
	if r.ok and r.data is Dictionary:
		var c: Dictionary = r.data
		if bool(c.get("counts", false)):
			body += "\n\n" + I18n.t("Məğlubiyyət kimi sayılacaq: +{q} Qut.", {"q": int(c.get("lossQut", 5))})
		else:
			body += "\n\n⚠ " + I18n.t("İndi çıxsanız Qut qazanmayacaqsınız. Təslim olmaq {m} dəqiqədən sonra məğlubiyyət kimi sayılır (daha {n} dəqiqə).", {"m": int(c.get("minMinutes", 15)), "n": int(c.get("minutesLeft", 0))})
	if not is_inside_tree() or not _can_surrender():
		return
	confirm(I18n.t("Təslim olursan?"), body, I18n.t("Bəli, təslim ol"), _surrender)


func _surrender() -> void:
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/surrender" % game_id)
	if not r.ok:
		say(r.error)
	load_online()


## A plain screen while the game loads from the server (or cannot)
func _wait_screen(text: String) -> void:
	if _wait == null:
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		_wait_layer = layer
		var bg := PanelContainer.new()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.BG, 0))
		bg.theme = UiKit.theme()
		layer.add_child(bg)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 16)
		bg.add_child(v)
		_wait = UiKit.label(text, 24, UiKit.TEXT)
		_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_wait)
		v.add_child(UiKit.button(I18n.t("Geri"), func(): App.go("online")))
	_wait.text = text


## Ask the server for the game. A new round brings the replay of the one just played.
func load_online() -> void:
	if _loading:
		return
	if _server_rev_game_id != game_id:
		_server_rev = -1
		_server_rev_game_id = game_id
	_loading = true
	_poll = 15.0
	var query := "since=%d&rev=%d" % [_seen_round, _server_rev]
	var r: Dictionary = await Net.call_api("GET", "/api/games/%s/state?%s" % [game_id, query])
	_loading = false
	if not is_inside_tree():
		return
	if not r.ok:
		# A failed request may mean the socket/network reconnected or the server restarted.
		# Force a full state fetch next time instead of trusting a stale revision.
		_server_rev = -1
		# only when the sign-in is really gone (Net.ends_session): a 401 page of a proxy or a hotel Wi-Fi must not
		# throw the player out of a running game
		if r.status == 401 and not Net.logged_in():
			App.go("account")
			return
		net.error = r.error
		if state.is_empty():
			_wait_screen(r.error)
		else:
			say(r.error)
		return
	var d: Dictionary = r.data
	if d.get("unchanged", false):
		_server_rev = int(d.get("rev", _server_rev))
		_refresh_hud()
		return
	_server_rev = int(d.get("rev", _server_rev))
	var view: Dictionary = d.view
	net.error = ""
	net.submitted = d.get("submitted", false)
	net.waitingFor = d.get("waitingFor", [])
	net.deadline = d.get("deadline")
	net.away = d.get("away", [])
	net.host = bool(d.get("host", false))
	var sig := JSON.stringify(view)
	if state.is_empty():
		ME = d.me
		_seen_round = int(view.round) - 1
		_view_sig = sig
		if _wait != null:
			_wait_layer.queue_free()
			_wait = null
		start(view)
		_announce_round()
		if not net.submitted and not _bot_me():
			_restore_orders(d.get("draftOrders"))
		# the opening draw: once per online game, in its first round
		if int(view.round) == 1 and not view.over and view.get("turnDraw") != null and not App.seen_once("lot_" + game_id):
			_show_draw(ME)
		if view.over and not _shown_over:
			_shown_over = true
			_game_over()
		return
	if _replay_final.size():
		_refresh_hud()
		return # the round's replay is still playing; the next poll catches up
	if sig == _view_sig:
		_refresh_hud()
		return
	_view_sig = sig
	if int(view.round) > int(state.round):
		var rp = d.get("replay")
		if rp is Dictionary and int(rp.round) > _seen_round:
			_seen_round = int(rp.round)
			_play_online_replay(rp, view)
			return
		_seen_round = int(view.round) - 1
		state = view
		_new_round()
		if not net.submitted and d.get("draftOrders") is Array and (d.get("draftOrders") as Array).size() > 0:
			for o in d.get("draftOrders"):
				var ev := []
				Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
				orders.append(o)
			_redraw()
		_announce_round()
		if state.over and not _shown_over:
			_shown_over = true
			_game_over()
		return
	# the same round: something changed for me (an offer, the computer took a seat...).
	# My planned orders are tried again on top of the new view.
	var keep := orders.duplicate()
	if keep.is_empty() and not net.submitted and d.get("draftOrders") is Array and (d.get("draftOrders") as Array).size() > 0:
		keep = (d.get("draftOrders") as Array).duplicate(true)
	var _keep_tile := selected_tile
	var _keep_id := selected_id
	state = view
	_new_round()
	selected_tile = _keep_tile
	selected_id = _keep_id
	for o in keep:
		var ev := []
		Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
		orders.append(o)
	_redraw()


## The server's replay: frames carry only what I could see; the rest of the state is the final view
func _play_online_replay(rp: Dictionary, view: Dictionary) -> void:
	busy = true
	select_tile(Vector2i(-1, -1))
	close_screen()
	var frames := []
	for c in rp.frames:
		var fs := view.duplicate()
		fs.units = c.units
		fs.cities = c.cities
		frames.append({"state": fs, "events": int(c.events)})
	plan = rp.before
	orders = []
	_redraw()
	_start_replay(view, frames)


func withdraw_trade_offer(offer_id: String) -> void:
	if mode != "online" or game_id == "" or busy:
		return
	busy = true
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/offers/withdraw" % game_id, {"offerId": offer_id})
	busy = false
	if r.ok:
		say(I18n.t("Təklif geri götürüldü"))
	else:
		say(r.error)
	load_online()


func _sync_draft() -> void:
	if mode != "online" or game_id == "" or net.submitted or _bot_me() or state.is_empty():
		return
	# Never send overlapping draft snapshots: a slower, older HTTP request must
	# not overwrite a newer order list on the server.
	_draft_sync_pending = true
	if not _draft_sync_running:
		_flush_draft_sync()


func _flush_draft_sync() -> void:
	_draft_sync_running = true
	while _draft_sync_pending:
		_draft_sync_pending = false
		if mode != "online" or game_id == "" or net.submitted or state.is_empty():
			break
		var round_no: int = int(state.round)
		var snapshot: Array = orders.duplicate(true)
		await Net.call_api("POST", "/api/games/%s/orders/draft" % game_id, {"round": round_no, "orders": snapshot})
	_draft_sync_running = false
	if _draft_sync_pending:
		_flush_draft_sync()


func _send_orders() -> void:
	unload_pick = {}
	if net.submitted or _bot_me():
		return
	busy = true
	select_tile(Vector2i(-1, -1))
	close_screen()
	_refresh_hud()
	# a ruler's death stops income only: the army still takes orders
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/orders" % game_id, {"round": state.round, "orders": orders})
	busy = false
	if r.ok:
		net.submitted = true
		say(I18n.t("Göndərildi"))
	else:
		say(r.error)
	_refresh_hud()
	load_online()


## Pressed "Göndər" by mistake: take the orders back while the round is not played yet
func _withdraw() -> void:
	busy = true
	_refresh_hud()
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/orders/withdraw" % game_id, {"round": state.round})
	busy = false
	if r.ok:
		net.submitted = false
		var back: Array = r.data.get("orders", [])
		plan = _fresh_plan()
		orders = []
		for o in back:
			var ev := []
			Turn.apply_order(plan, Rules.player(plan, ME), o, ev)
			orders.append(o)
		_redraw()
		say(I18n.t("Əmrlər geri alındı – dəyişib yenidən göndər"))
	else:
		say(r.error)
		_refresh_hud()
	load_online()


func _on_bot_note(n: Dictionary) -> void:
	if n.get("id") != game_id:
		return
	if n.get("surrender", false):
		say("🏳 " + I18n.t("{name} təslim oldu — dövlətini kompüter idarə edir", {"name": n.name}))
	else:
		say(I18n.t("{name} oyundan çıxdı, onun yerinə kompüter oynayır", {"name": n.name}) if n.get("bot") else I18n.t("{name} idarəni geri aldı", {"name": n.name}))
	load_online()


## The line under the top bar (waiting for whom, time left) and the banner above the buttons
func _refresh_net() -> void:
	if _net_label == null:
		return
	var line := ""
	if net.submitted and not busy and not state.over:
		var who: String = ", ".join(PackedStringArray(net.waitingFor)) if net.waitingFor.size() else I18n.t("tur həll olunur...")
		line = "⏳ " + I18n.t("Gözlənilir:") + " " + who
	if net.deadline != null and not state.over and _replay_final.is_empty():
		var left := int((float(net.deadline) - Time.get_unix_time_from_system() * 1000.0) / 1000.0)
		if left >= 0:
			var clock := "⏱ %d:%02d" % [left / 60, left % 60] if left < 3600 else "⏱ %d %s" % [left / 3600, I18n.t("saat")]
			# the clock first, so a long list of who is still playing never hides it
			line = clock if line == "" else clock + "  ·  " + line
	_net_label.text = line
	_net_label.tooltip_text = line
	_net_label.visible = line != ""
	# the computer plays my empire / someone seems to have left. This runs twice a second while a
	# round has a clock: the banner is built again only when what it says changes, or a finger
	# going down on its button would lose the button before it is lifted.
	var away_open := []
	for pid in net.away:
		var ap = Rules.find_player(plan, pid)
		if not _away_closed.has(pid) and ap != null and ap.alive:
			away_open.append(pid)
	var sig := "" if busy or state.over or _replay_final.size() else ("surrendered" if _surrendered_me() else ("bot" if _bot_me() else ",".join(PackedStringArray(away_open.slice(0, 1)))))
	if sig == _banner_sig:
		return
	_banner_sig = sig
	UiKit.clear(_banner)
	_banner.visible = false
	if sig == "":
		return
	var v := VBoxContainer.new()
	_banner.add_child(v)
	if _surrendered_me():
		v.add_child(UiKit.label("🏳 " + I18n.t("Təslim oldun. Dövlətini kompüter idarə edir."), 20, UiKit.TEXT, true))
		_banner.visible = true
		return
	if _bot_me():
		v.add_child(UiKit.label("🤖 " + I18n.t("Dövlətini indi kompüter idarə edir."), 20, UiKit.TEXT, true))
		v.add_child(UiKit.button(I18n.t("İdarəni geri al"), _take_back, "main"))
		_banner.visible = true
		return
	for pid in away_open.slice(0, 1):
		var p = Rules.find_player(plan, pid)
		var h := HBoxContainer.new()
		var l := UiKit.label("🚪 " + I18n.t("{name} oyundan çıxıb", {"name": I18n.player_name(p)}), 20, UiKit.TEXT, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var x := UiKit.button("▫", func(): _away_closed.append(pid); _refresh_net())
		x.custom_minimum_size = Vector2(56, 52)
		h.add_child(x)
		v.add_child(h)
		v.add_child(UiKit.label(I18n.t("5 dəqiqəyə qayıtmasa, onun yerinə kompüter oynayacaq."), 16, UiKit.GOLD))
		# only the room's owner may hand a seat to the computer (the server says the same)
		if net.host:
			v.add_child(UiKit.button(I18n.t("Kompüterə ver"), func(): _hand_to_bot(pid), "main"))
		_banner.visible = true
		return


func _hand_to_bot(pid: String) -> void:
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/replace-with-bot" % game_id, {"playerId": pid})
	if not r.ok:
		say(r.error)
	_away_closed.append(pid)
	load_online()


func _take_back() -> void:
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/take-back" % game_id)
	if not r.ok:
		say(r.error)
	load_online()