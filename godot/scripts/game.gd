extends Node2D
## A game against the computer on the real rules (engine/*.gd, equal to the TS engine).
## The map is drawn as on the phone: diamond tiles seen from an angle, the phone's own art (map2d.gd, map_art.gd, unit2d.gd, map_camera.gd).
## Tap a tile -> the sheet below shows what is there and every order you can give.
## Your unit: lit tiles = where it can go, tap one to walk, tap an enemy to attack.
## Orders are tried on a copy of the state first (like the app); "↩" takes the last one back.
## "Turu bitir": the computer plans and the round is resolved on a worker thread (no freeze),
## then the round is played back: moves, fights and captures you could see.
## Online: the server holds the game. The map is the fogged view it sends; "Göndər" sends my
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
var _units_layer: Node2D ## units, sorted back to front
var _ui: Control
var _top_res: Label
var _res_labels := {} ## resource -> [value label, income label]
var _meta_round: Label
var _meta_goal: RichTextLabel
var _meta_goal_icon: TextureRect
var _pop_card: PanelContainer
var _rank_card: PanelContainer
var _rank_open := false
var _rank_press_y := 0.0  ## where a finger went down on the ranking: a drag is not a tap
var _rail: PanelContainer
var _rail_ids: Array = [] ## this round's order (ids), as the side list shows it
var _acting := "" ## whose moves the replay shows now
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
var _btn_army: Button ## wide screens: the command grid has its own army button
var _btn_next: Button ## wide screens: jump to the next soldier that has not moved yet (Tab)
var _btn_idle: Button ## wide screens: jump to a workplace that waits for a villager
var _next_badge: Label
var _idle_badge: Label
var _wide := false ## landscape window: classic strategy layout (top bar, bottom strip with mini map)
var _wide_dock: Panel ## bottom command dock; grows when a tile's construction options are open
var _pop_labels := {} ## compact top-right army / ship counts
var _wide_villager_label: Label ## villagers stay in the top resource bar
var _res_chips := {} ## resource -> its chip in the top bar (for the tooltip)
var _minimap: MiniMap
var _wide_unit_strip: HBoxContainer
var _wide_commander_panel: PanelContainer
var _wide_city_panel: PanelContainer
var _wide_commander_name: Label
var _wide_commander_hp: Label
var _wide_stat_values: Array[Label] = []
var _wide_city_name: Label
var _wide_city_people: Label
var _wide_city_guard: Label
var _wide_selection_panel: PanelContainer
var _todo: RichTextLabel ## wide screens: what is still open this round, under the hint
var _rank_place: Label
var _rank_score: Label
var _screen: Control
var _screen_layer: CanvasLayer
var _screen_kind := ""
var _thread: Thread
var _replay: Array = [] ## frames still to show
var _replay_phase_events: Array = [] ## non-movement events collected inside each ruler's movement/combat/capture sequence
var _replay_idx := 0 ## next replay frame; avoid O(n) pop_front shifts
var _replay_t := 0.0
var _replay_final: Dictionary
var _skip: Button
# online
var game_id := ""
var net := {"submitted": false, "waitingFor": [], "deadline": null, "away": [], "error": ""}
var _seen_round := 0
var _view_sig := ""
var _poll := 0.0
var _loading := false
var _away_closed: Array = []
var _net_label: Label
var _banner: PanelContainer
var _banner_sig := "-" ## what the banner shows now (it is built again only when this changes)
var _wait: Label
var _wait_layer: CanvasLayer
var _shown_over := false
var _server_rev := -1
var _draft_sync_running := false
var _draft_sync_pending := false
var _server_rev_game_id := ""
var _save_timer: Timer
var _failed := {} ## unit id -> why its order of the last round was not carried out (shown when it is tapped)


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
		Net.game_changed.connect(func(id): if id == game_id: load_online())
		Net.bot_note.connect(_on_bot_note)
		load_online()
		return
	if p.has("save"):
		var sv: Dictionary = p.save
		mode = sv.get("mode", "ai")
		ME = sv.get("me", "p0")
		pending_orders = sv.get("pending", {})
		start(sv.state)
		for o in sv.get("orders", []):
			order(o)
		if mode == "hotseat":
			_show_cover()
		return
	if p.has("opts"):
		mode = p.mode
		var st := MapGen.new_game(p.opts)
		ME = _humans(st)[0]
		start(st)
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
	rig.bounds = map.world_rect().grow_individual(140, 140, 140, 440)
	# about as close as the phone starts (a tile a quarter of a phone's width)
	rig.level = 1.0 if _wide else clampf(get_viewport().get_visible_rect().size.x / 330.0, 1.0, 1.7)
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
	if state.over:
		App.clear_save()
		return
	if _save_timer != null:
		_save_timer.stop()
	App.save_game({"mode": mode, "state": state, "orders": orders, "me": ME, "pending": pending_orders})


func _world() -> void:
	# the sea around the map
	RenderingServer.set_default_clear_color(GameMap2D.SEA)


func _exit_tree() -> void:
	RenderingServer.set_default_clear_color(UiKit.BG)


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
		say(I18n.t("Xalqını indi kompüter idarə edir.") if _bot_me() else I18n.t("Əmrlər göndərilib. Dəyişmək üçün ↩ ilə geri al."))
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
	if t.get("resource") != null:
		body += " " + I18n.t("Yer boş qalacaq.")
	if c != null and c.owner == ME:
		body += "\n" + I18n.t("{city} şəhəri -{n} inkişaf itirəcək.", {"city": c.name, "n": lvl})
	confirm(I18n.t("Əminsən?"), body, "🔨 " + I18n.t("Bəli, dağıt"), func(): order({"kind": "demolish", "x": t.x, "y": t.y}))


## A yes / no question over the map
func confirm(title: String, body: String, yes: String, cb: Callable) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, UiKit.DANGER))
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


func train_villager(city_id: String) -> void:
	order({"kind": "trainVillager", "cityId": city_id})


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
	_refresh_sheet()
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
		if not s.units.has(id):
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
	var c := map.tile_at(world)
	if not map.grid.in_bounds(c):
		unload_pick = {}
		select_tile(Vector2i(-1, -1))
		return
	tap_tile(c)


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
			if order({"kind": "attack", "unitId": sel.id, "targetId": here.id, "x": c.x, "y": c.y}) and not App.seen_once("tile_attack"):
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
	if selected_id != "" and selected_id != was and not busy:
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
	_marks.show_tiles(lit, foes)


# ---------- end of round and replay ----------


func end_turn() -> void:
	unload_pick = {}
	if busy or state.over:
		return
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
	var start_state := Turn.clone(state)
	if mode == "hotseat":
		ME = _humans(state)[0] # the replay is shown to the first person
	var work := func() -> Array:
		var all := mine
		for p in start_state.players:
			if p.alive and p.isAI:
				all[p.id] = AI.plan(start_state, p.id)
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
	if _thread != null and not _thread.is_alive():
		var res: Array = _thread.wait_to_finish()
		_thread = null
		_after_round(res)
	if _replay_final.size():
		_replay_t -= delta
		if _replay_t <= 0.0:
			_replay_step()
	if selected_id != "" and _ring.visible and units.has(selected_id) and units[selected_id].is_walking():
		_ring.position = units[selected_id].position


func start_tutorial() -> void:
	_ui.add_child(Tutorial.make(self))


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


func _game_over() -> void:
	var w = state.get("winner")
	var won: bool = state.get("winners", []).has(ME)
	Sfx.play("victory" if won else "defeat")
	var parts := Screens.sheet(self, I18n.t("Qələbə!") if won else I18n.t("Oyun bitdi"))
	# the statistics tabs take the whole sheet and scroll by themselves; the button stays at the bottom
	var body := Screens.unscroll(parts[1])
	if w != null:
		var wp := Rules.player(state, w)
		body.add_child(UiKit.label(I18n.t("Oyun bitdi: {p} qalib gəldi", {"p": I18n.player_name(wp)}), 26, UiKit.GOLD, true))
	body.add_child(Screens.game_statistics(state))
	body.add_child(UiKit.button(I18n.t("Ana ekran"), func(): App.go("home"), "main"))
	_screen = parts[0]
	_screen_kind = "over"
	_ui.add_child(_screen)


func _after_round(res: Array) -> void:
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
	say(_round_summary())
	_show_failed_orders()
	round_done.emit()
	if state.over and not _shown_over:
		_shown_over = true
		_game_over()


## After the round: which of my orders were not carried out (tapping such a soldier says why; no marks on the map)
func _show_failed_orders() -> void:
	_failed = {}
	var fails: Array = []
	for e in state.get("lastEvents", []):
		if e.kind == "fail" and e.get("playerId") == ME:
			fails.append(e)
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
				return I18n.t("{p}: basqın", {"p": who})
			"demolish":
				var line := I18n.t("{p}: {b} dağıdıldı", {"p": who, "b": I18n.building_name(e.building)})
				if e.get("cityId") and s.cities.has(e.cityId):
					line += " · " + I18n.t("{city}: inkişaf -{n}", {"city": s.cities[e.cityId].name, "n": e.growthLost})
				return line
			"kingDied":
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
		_: _screen = Screens.diplomacy(self)
	if _screen_layer == null:
		_screen_layer = CanvasLayer.new()
		_screen_layer.layer = 10
		add_child(_screen_layer)
	_screen_layer.add_child(_screen)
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
	overlay.color = Color(0.03, 0.04, 0.1, 0.72)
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
	panel.custom_minimum_size = Vector2(460, 0)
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
	var close_b := UiKit.button("✕", func(): overlay.queue_free(), "second")
	close_b.custom_minimum_size = Vector2(44, 44)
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
		var st_text := ("☠️ " + I18n.t("məğlub")) if not pl.alive else (("🤖 " + I18n.t("bot idarə edir")) if pl.get("controlledBy") == "bot" else (I18n.t("üsyanda") if int(pl.get("rebellion", 0)) > 0 else I18n.t("oynayır")))
		var st := UiKit.label(st_text, 14, UiKit.DIM)
		st.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(st)
		lv.add_child(row)


# ---------- HUD ----------


func _hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	_screen_layer = CanvasLayer.new()
	_screen_layer.layer = 10
	add_child(_screen_layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = UiKit.theme()
	layer.add_child(_ui)
	# Desktop / landscape tablet: a classic strategy layout (resources and population across the top,
	# mini map, selection and commands along the bottom). Portrait phones keep their own layout.
	var view_size := get_viewport().get_visible_rect().size
	_wide = view_size.x > view_size.y

	# --- top bar (home-screen mock-up): the four resources with their income, the round and the goal,
	# the ranking badge; a gold rule with small diamonds underneath ---
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	if _wide:
		top.custom_minimum_size.y = 50
	var tb := UiKit.hud_panel(0) if _wide else UiKit.box(Color("081725"), 0)
	tb.border_width_bottom = 1 if _wide else 0
	tb.content_margin_left = 108 if _wide else 12
	tb.content_margin_right = 12
	tb.content_margin_top = 4 if _wide else 8
	tb.content_margin_bottom = 0
	top.add_theme_stylebox_override("panel", tb)
	_ui.add_child(top)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2 if _wide else 6)
	top.add_child(tv)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	tv.add_child(chips)
	if _wide:
		chips.add_theme_constant_override("separation", 12)
		var resource_lead := Control.new()
		resource_lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resource_lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(resource_lead)
	for k in ["food", "wood", "stone", "gold"]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		if _wide:
			var resource_pill := PanelContainer.new()
			resource_pill.name = "ResourcePill_" + k
			resource_pill.custom_minimum_size = Vector2(104, 32)
			resource_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var resource_style := StyleBoxFlat.new()
			resource_style.bg_color = Color(0.06, 0.09, 0.15, 0.92)
			resource_style.border_color = Color("#9c7e3b")
			resource_style.set_border_width_all(1)
			resource_style.set_corner_radius_all(16)
			resource_style.content_margin_left = 8
			resource_style.content_margin_right = 8
			resource_style.content_margin_top = 3
			resource_style.content_margin_bottom = 3
			resource_pill.add_theme_stylebox_override("panel", resource_style)
			resource_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			resource_pill.add_child(h)
			chips.add_child(resource_pill)
			_res_chips[k] = resource_pill
			# Resource value and income remain live labels; only their presentation changes.
			h.mouse_filter = Control.MOUSE_FILTER_PASS
			h.custom_minimum_size.x = 104
			h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(_icon_rect(k, 18))
			var val := UiKit.label("", 20, UiKit.TEXT, true)
			val.autowrap_mode = TextServer.AUTOWRAP_OFF
			val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(val)
			var inc := UiKit.label("", 15, UiKit.TURQ, true)
			inc.autowrap_mode = TextServer.AUTOWRAP_OFF
			inc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(inc)
			_res_labels[k] = [val, inc]
			continue
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(_art_rect("r_" + k, 38))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", -4)
		cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cv)
		var inc := UiKit.label("", 14, UiKit.TURQ, true)
		inc.autowrap_mode = TextServer.AUTOWRAP_OFF
		cv.add_child(inc)
		var val := UiKit.label("", 21, UiKit.TEXT, true)
		val.autowrap_mode = TextServer.AUTOWRAP_OFF
		cv.add_child(val)
		_res_labels[k] = [val, inc]
	if _wide:
		# Keep the four resources grouped in the open centre of the bar.
		# The flexible spacer separates them from the right-side status cluster.
		# Idle workers follow the four resource pills in the centre cluster.
		chips.add_child(_bar_sep())
		var villagers := Button.new()
		villagers.name = "IdleWorkersPill"
		villagers.custom_minimum_size.y = 32
		villagers.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		villagers.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		villagers.focus_mode = Control.FOCUS_NONE
		villagers.tooltip_text = I18n.t("Boş işçiləri olan iş yerinə keç")
		for st in ["normal", "hover", "pressed", "disabled"]:
			var pill_style := StyleBoxFlat.new()
			pill_style.bg_color = Color(0.06, 0.09, 0.15, 0.92)
			pill_style.border_color = Color("#9c7e3b")
			pill_style.set_border_width_all(1)
			pill_style.set_corner_radius_all(16)
			pill_style.content_margin_left = 10
			pill_style.content_margin_right = 12
			pill_style.content_margin_top = 4
			pill_style.content_margin_bottom = 4
			if st == "hover": pill_style.bg_color = Color("#182b40")
			if st == "pressed": pill_style.bg_color = Color("#0b1726")
			villagers.add_theme_stylebox_override(st, pill_style)
		var worker_row := HBoxContainer.new()
		worker_row.alignment = BoxContainer.ALIGNMENT_CENTER
		worker_row.add_theme_constant_override("separation", 6)
		worker_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		worker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		worker_row.add_child(_icon_rect("villager", 18))
		_wide_villager_label = UiKit.label(I18n.t("Boş işçi: {n}", {"n": 0}), 14, Color("#f5b942"), true)
		_wide_villager_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_wide_villager_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_wide_villager_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_wide_villager_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		worker_row.add_child(_wide_villager_label)
		villagers.add_child(worker_row)
		villagers.pressed.connect(next_free_workplace)
		villagers.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		chips.add_child(villagers)
		var right_spacer := Control.new()
		right_spacer.name = "ResourceGroupSpacer"
		right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(right_spacer)
	chips.add_child(_bar_sep())

	# the round and the goal (score limit or conquest)
	var meta := VBoxContainer.new()
	meta.name = "RoundMeta"
	meta.add_theme_constant_override("separation", -2)
	meta.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.add_child(meta)
	_meta_round = UiKit.label("", 19, UiKit.TEXT, true)
	_meta_round.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	_meta_round.autowrap_mode = TextServer.AUTOWRAP_OFF
	_meta_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meta.add_child(_meta_round)
	var goal := HBoxContainer.new()
	goal.add_theme_constant_override("separation", 4)
	goal.alignment = BoxContainer.ALIGNMENT_CENTER
	meta.add_child(goal)
	_meta_goal_icon = _icon_rect("castle", 16)
	goal.add_child(_meta_goal_icon)
	_meta_goal = RichTextLabel.new()
	_meta_goal.bbcode_enabled = true
	_meta_goal.fit_content = true
	_meta_goal.autowrap_mode = TextServer.AUTOWRAP_OFF
	_meta_goal.scroll_active = false
	_meta_goal.custom_minimum_size.x = 10
	_meta_goal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meta_goal.add_theme_font_override("normal_font", UiKit.font("Commissioner_500Medium"))
	_meta_goal.add_theme_font_size_override("normal_font_size", 14)
	_meta_goal.add_theme_color_override("default_color", UiKit.TEXT)
	goal.add_child(_meta_goal)
	chips.add_child(_bar_sep())
	# the ranking badge: your place in a gold ring; tap for the list
	_btn_rank = _rank_chip()
	if _wide:
		_btn_rank.custom_minimum_size = Vector2(60, 46)
	chips.add_child(_btn_rank)
	if _wide:
		# the gear sits in the bar, so nothing but the zoom floats over the map's top right
		var gear_bar := _top_icon_button("g-gear", _open_menu, 36)
		gear_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		gear_bar.tooltip_text = I18n.t("Ayarlar")
		chips.add_child(gear_bar)
	_net_label = UiKit.label("", 17, UiKit.TURQ, true)
	_net_label.visible = false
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
	band.custom_minimum_size.y = 4 if _wide else 20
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
	_toast = UiKit.label("", 16, UiKit.TEXT, true)
	var toast_box := UiKit.box(Color(0.035, 0.075, 0.115, 0.94), 12, UiKit.GOLD)
	toast_box.content_margin_left = 12
	toast_box.content_margin_right = 12
	toast_box.content_margin_top = 5
	toast_box.content_margin_bottom = 5
	_toast.add_theme_stylebox_override("normal", toast_box)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.visible = false
	bottom.add_child(_toast)
	_banner = PanelContainer.new()
	_banner_sig = "-"
	_banner.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 16, UiKit.GOLD))
	_banner.visible = false
	bottom.add_child(_banner)
	_skip = UiKit.button(I18n.t("Keç") + " ⏩", skip_replay)
	_skip.visible = false
	bottom.add_child(_skip)
	var wide_layout := _wide
	if _wide:
		# messages float in the middle above the strip instead of running across the whole screen
		for n in [_toast, _banner, _skip]:
			n.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_toast.autowrap_mode = TextServer.AUTOWRAP_OFF
	var dock := PanelContainer.new()
	var side_w := clampf(get_viewport_rect().size.x * 0.25, 300.0, 360.0)
	if wide_layout:
		dock.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		# messages float over the map, left of the side column
		bottom.offset_left = 12
		bottom.offset_right = -side_w - 18.0
		bottom.offset_bottom = -12
	else:
		var dk := UiKit.box(Color("081725"), 0)
		dk.border_color = UiKit.GOLD
		dk.border_width_top = 2
		dk.border_width_left = 2
		dk.border_width_right = 2
		dk.corner_radius_top_left = 18
		dk.corner_radius_top_right = 18
		dk.content_margin_left = 22
		dk.content_margin_right = 22
		dk.content_margin_top = 16
		dk.content_margin_bottom = 12
		dock.add_theme_stylebox_override("panel", dk)
	if not wide_layout:
		bottom.add_child(dock)
	if not wide_layout:
		# The original full-width gold frame is retained for phone portrait.
		dock.draw.connect(func():
			var w := dock.size.x
			var hh := dock.size.y
			var inner := Rect2(Vector2(7, 7), Vector2(w - 14, hh - 7))
			dock.draw_rect(inner, Color(UiKit.GOLD, 0.28), false, 1.0)
			for side in [1.0, -1.0]:
				var x0 := 4.0 if side > 0 else w - 4.0
				var tip := Vector2(x0 + side * 46.0, 8.0)
				dock.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -3), tip + Vector2(4, 0), tip + Vector2(0, 3), tip + Vector2(-4, 0)]), UiKit.GOLD))
	var dv: BoxContainer
	var content_host: VBoxContainer
	var action_host: Control
	if wide_layout:
		# one column down the right edge, under the top bar: the map keeps the whole height
		dv = VBoxContainer.new()
		dv.add_theme_constant_override("separation", 6)
		dv.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		dv.offset_left = -side_w - 6.0
		dv.offset_right = -6
		dv.offset_bottom = -6
		_ui.add_child(dv)
		top.resized.connect(func(): dv.offset_top = top.size.y + 6.0)
		# bottom left: the mini map of the whole land; a click moves the camera there
		var mm_panel := PanelContainer.new()
		var mm_style := UiKit.hud_panel(2)
		mm_style.set_content_margin_all(6)
		mm_style.shadow_color = Color(0, 0, 0, 0.45)
		mm_style.shadow_size = 10
		mm_panel.add_theme_stylebox_override("panel", mm_style)
		dv.add_child(mm_panel)
		_minimap = MiniMap.new()
		_minimap.custom_minimum_size = Vector2(side_w - 12.0, roundf((side_w - 12.0) * 0.5))
		_minimap.tooltip_text = I18n.t("Bütün xəritə: kliklə, kamera ora getsin")
		_minimap.setup(self)
		mm_panel.add_child(_minimap)
		var info_panel := PanelContainer.new()
		var info_style := UiKit.hud_panel(2)
		info_style.content_margin_left = 10
		info_style.content_margin_right = 10
		info_style.content_margin_top = 10
		info_style.content_margin_bottom = 10
		info_style.shadow_color = Color(0, 0, 0, 0.45)
		info_style.shadow_size = 10
		info_panel.add_theme_stylebox_override("panel", info_style)
		info_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		info_panel.clip_contents = true
		dv.add_child(info_panel)
		content_host = VBoxContainer.new()
		content_host.add_theme_constant_override("separation", 3)
		info_panel.add_child(content_host)
		var actions_panel := PanelContainer.new()
		actions_panel.name = "WideActionsPanel"
		var actions_style := _dock_section_style()
		actions_style.shadow_color = Color(0, 0, 0, 0.45)
		actions_style.shadow_size = 10
		actions_style.content_margin_left = 6
		actions_style.content_margin_right = 6
		actions_style.content_margin_top = 6
		actions_style.content_margin_bottom = 6
		actions_panel.add_theme_stylebox_override("panel", actions_style)
		# a tall city sheet must not stretch the round buttons and "Turu bitir" apart
		actions_panel.size_flags_vertical = Control.SIZE_SHRINK_END
		dv.add_child(actions_panel)
		action_host = actions_panel
		# Replace the old right-side minimap/sidebar with the reference image's full-width command dock.
		dv.visible = false
		var command_dock := Panel.new()
		_wide_dock = command_dock
		command_dock.name = "WideCommandDock"
		# Keep every anchor at the top-left. Explicit viewport pixel offsets avoid
		# container growth turning this bottom strip into a full-height overlay.
		command_dock.anchor_left = 0.0
		command_dock.anchor_top = 0.0
		command_dock.anchor_right = 0.0
		command_dock.anchor_bottom = 0.0
		command_dock.offset_left = 0.0
		command_dock.offset_top = get_viewport_rect().size.y - 100.0
		command_dock.offset_right = get_viewport_rect().size.x
		command_dock.offset_bottom = get_viewport_rect().size.y
		command_dock.custom_minimum_size = Vector2(0, 100)
		command_dock.size_flags_vertical = Control.SIZE_SHRINK_END
		command_dock.clip_contents = true
		_ui.resized.connect(_layout_wide_dock)
		_layout_wide_dock.call_deferred()
		var dock_style := StyleBoxFlat.new()
		dock_style.bg_color = Color(0.04, 0.065, 0.11, 0.95)
		dock_style.border_color = Color("#b8943a")
		dock_style.border_width_top = 1
		dock_style.content_margin_left = 7
		dock_style.content_margin_right = 7
		dock_style.content_margin_top = 5
		dock_style.content_margin_bottom = 5
		command_dock.add_theme_stylebox_override("panel", dock_style)
		_ui.add_child(command_dock)
		var dock_row := HBoxContainer.new()
		dock_row.name = "WideDockRow"
		dock_row.set_anchors_preset(Control.PRESET_FULL_RECT)
		dock_row.offset_left = 8
		dock_row.offset_top = 5
		dock_row.offset_right = -8
		dock_row.offset_bottom = -5
		dock_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dock_row.add_theme_constant_override("separation", 7)
		command_dock.add_child(dock_row)
		# Left: recruitable military units only. No permanent army-information panel.
		var army_panel := PanelContainer.new()
		army_panel.name = "WideRecruitPanel"
		army_panel.custom_minimum_size.x = 270
		army_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		army_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		army_panel.add_theme_stylebox_override("panel", _dock_section_style())
		dock_row.add_child(army_panel)
		var army_info := VBoxContainer.new()
		army_info.add_theme_constant_override("separation", 2)
		army_panel.add_child(army_info)
		army_info.add_child(_dashboard_section_title("Qoşun"))
		_wide_unit_strip = HBoxContainer.new()
		_wide_unit_strip.add_theme_constant_override("separation", 5)
		_wide_unit_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var unit_row := HBoxContainer.new()
		unit_row.add_theme_constant_override("separation", 4)
		army_info.add_child(unit_row)
		var unit_scroll := ScrollContainer.new()
		unit_scroll.name = "RecruitScroll"
		unit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		unit_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		unit_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		unit_scroll.custom_minimum_size.y = 58
		var prev_units := UiKit.button("‹", func(): unit_scroll.scroll_horizontal = maxi(0, unit_scroll.scroll_horizontal - 150), "second")
		prev_units.custom_minimum_size = Vector2(22, 44)
		prev_units.name = "RecruitPrevious"
		unit_row.add_child(prev_units)
		unit_row.add_child(unit_scroll)
		var next_units := UiKit.button("›", func(): unit_scroll.scroll_horizontal = mini(int(unit_scroll.get_h_scroll_bar().max_value), unit_scroll.scroll_horizontal + 150), "second")
		next_units.custom_minimum_size = Vector2(22, 44)
		next_units.name = "RecruitNext"
		unit_row.add_child(next_units)
		unit_scroll.add_child(_wide_unit_strip)

		# Permanent commander and city modules; tile actions are a temporary floating sheet.
		_wide_commander_panel = _build_wide_commander_panel()
		_wide_commander_panel.custom_minimum_size.x = 320
		_wide_commander_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wide_commander_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dock_row.add_child(_dock_divider())
		dock_row.add_child(_wide_commander_panel)
		dock_row.add_child(_dock_divider())
		_wide_city_panel = _build_wide_city_panel()
		_wide_city_panel.custom_minimum_size.x = 190
		_wide_city_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wide_city_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dock_row.add_child(_wide_city_panel)
		if content_host.get_parent() != null:
			content_host.get_parent().remove_child(content_host)
		_wide_selection_panel = PanelContainer.new()
		_wide_selection_panel.name = "WideContextPanel"
		_wide_selection_panel.visible = false
		_wide_selection_panel.custom_minimum_size.x = 420
		_wide_selection_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wide_selection_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_wide_selection_panel.add_theme_stylebox_override("panel", _dock_section_style())
		_wide_selection_panel.add_child(content_host)
		content_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content_host.add_theme_constant_override("separation", 2)
		content_host.mouse_filter = Control.MOUSE_FILTER_PASS
		dock_row.add_child(_dock_divider())
		dock_row.add_child(_wide_selection_panel)
		# Right: undo, research, diplomacy and end-turn controls.
		action_host.custom_minimum_size.x = 315
		action_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		action_host.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if action_host.get_parent() != null:
			action_host.get_parent().remove_child(action_host)
		dock_row.add_child(_dock_divider())
		dock_row.add_child(action_host)
		bottom.offset_left = 12
		bottom.offset_right = -12
		bottom.offset_bottom = -100
	else:
		dv = VBoxContainer.new()
		dv.add_theme_constant_override("separation", 6)
		dock.add_child(dv)
		content_host = dv
		action_host = dv
	_hint = UiKit.label(I18n.t("Vahidə və ya şəhərə kliklə. Xəritəni siçanla sürüşdür.") if Layout.is_pc() else I18n.t("Vahidə və ya şəhərə toxun. Xəritəni barmaqla sürüşdür."), 17, UiKit.DIM)
	content_host.add_child(_hint)
	# wide screens: the line of what is still open this round says more than the general hint
	_hint.visible = not wide_layout
	if wide_layout:
		# with nothing chosen, the panel says what is still open this round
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
		content_host.add_child(_todo)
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
	var row: BoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	if wide_layout:
		# The rightmost command area intentionally has no section header.
		action_host.add_child(row)
	else:
		action_host.add_child(row)
	if wide_layout:
		# bottom right: a grid of command buttons (each explains itself under the pointer) and the
		# gold end-turn plate
		row.add_theme_constant_override("separation", 5)
		_btn_tech = _cmd_btn("book", I18n.t("Araşdırma"), func(): open_screen("research"), I18n.t("Araşdırmalar: yeni binalar, əsgərlər və güclər"))
		_btn_dip = _cmd_btn("alliance", I18n.t("Diplomatiya"), func(): open_screen("diplomacy"), I18n.t("Sülh, ittifaq, ticarət və müharibə"))
		_btn_undo = _cmd_btn("g-undo", I18n.t("Geri"), undo, I18n.t("Son əmri ləğv et"))
		_btn_undo.custom_minimum_size = Vector2(44, 44)
		_btn_end = _end_btn(I18n.t("Turu bitir"), end_turn)
		_btn_end.tooltip_text = I18n.t("Əmrləri təsdiqlə və turu bitir")
		_btn_end.custom_minimum_size = Vector2(130, 44)
		_btn_tech.custom_minimum_size = Vector2(44, 44)
		_btn_dip.custom_minimum_size = Vector2(44, 44)
		for command in [_btn_undo, _btn_tech, _btn_dip]:
			command.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_btn_undo)
		row.add_child(_btn_tech)
		row.add_child(_btn_dip)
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
	var db := UiKit.box(UiKit.DANGER, 13, UiKit.PANEL)
	db.set_border_width_all(2)
	db.content_margin_left = 6
	db.content_margin_right = 6
	_dip_badge.add_theme_stylebox_override("normal", db)
	_dip_badge.custom_minimum_size = Vector2(26, 26)
	_dip_badge.position = Vector2(66, -2) if not wide_layout else Vector2(_btn_dip.custom_minimum_size.x - 20, -8)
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
	if not wide_layout:
		var logo := TextureRect.new()
		logo.texture = UiKit.art("logo")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		logo.custom_minimum_size = Vector2(118, 118)
		over.add_child(logo)
		logo.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 10)
		var gear := UiKit.picture_button("gear", _open_menu, Vector2(62, 62))
		over.add_child(gear)
		gear.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		gear.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# zoom (one pill: + on top, − below) and centre, at the top right under the gear
	var zoom := VBoxContainer.new()
	zoom.add_theme_constant_override("separation", 8)
	zoom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not wide_layout:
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
	if not wide_layout:
		zoom.add_child(UiKit.picture_button("center", _center_view, Vector2(58, 64)))
		zoom.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		zoom.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		zoom.offset_top = 12 + 62 + 12
		zoom.offset_bottom = zoom.offset_top + zoom.get_combined_minimum_size().y
	# at the bottom right just above the dock: villagers (with how many stand idle), soldiers and
	# ships against their limits
	_pop_card = _glass_card()
	_pop_card.custom_minimum_size.x = 184 if wide_layout else 132
	over.add_child(_pop_card)
	if wide_layout:
		_pop_card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		_pop_card.offset_top = top.size.y + 8.0
		_pop_card.offset_bottom = _pop_card.offset_top + _pop_card.get_combined_minimum_size().y
	else:
		_pop_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		_pop_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var lift := func():
			_pop_card.offset_bottom = -bottom.size.y - 12.0
			_pop_card.offset_top = _pop_card.offset_bottom - _pop_card.get_combined_minimum_size().y
		bottom.resized.connect(lift)
		top.resized.connect(lift)
	_pop_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pop_card.minimum_size_changed.connect(func():
		if wide_layout:
			_pop_card.offset_bottom = _pop_card.offset_top + _pop_card.get_combined_minimum_size().y)
	_pop_card.visible = true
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
	_rank_card.offset_right = -side_w - 18.0 if wide_layout else -84
	# under the logo: this round's order ("Sıran")
	_rail = _glass_card()
	var rail_sb := UiKit.hud_pill()
	_rail.add_theme_stylebox_override("panel", rail_sb)
	_rail.visible = false
	_rail.mouse_filter = Control.MOUSE_FILTER_STOP
	_rail.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rail.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			_open_turn_order())
	over.add_child(_rail)
	_rail.position = Vector2(12, 34) if wide_layout else Vector2(10, 10 + 118 + 8)
	if wide_layout:
		var emblem := TextureRect.new()
		emblem.name = "WideRoundEmblem"
		emblem.texture = UiKit.art("logo")
		emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		emblem.custom_minimum_size = Vector2(72, 72)
		emblem.size = Vector2(72, 72)
		emblem.position = Vector2(32, -42)
		emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		over.add_child(emblem)



## Reusable obsidian / antique-brass panels for the wide strategy dashboard.

func _dashboard_section_title(text: String) -> Control:
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tab := PanelContainer.new()
	tab.custom_minimum_size = Vector2(104, 20)
	var tab_style := StyleBoxFlat.new()
	tab_style.bg_color = Color("#172638")
	tab_style.border_color = Color("#5c4a24")
	tab_style.set_border_width_all(1)
	tab_style.set_corner_radius_all(7)
	tab_style.content_margin_left = 10
	tab_style.content_margin_right = 10
	tab_style.content_margin_top = 1
	tab_style.content_margin_bottom = 1
	tab.add_theme_stylebox_override("panel", tab_style)
	var title := UiKit.label(I18n.upper(I18n.t(text)), 10, Color("#e2c98b"), true)
	title.name = "DashboardSectionTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tab.add_child(title)
	center.add_child(tab)
	return center


func _dock_section_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.15, 0.7)
	style.border_color = Color("#5c4a24")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style


func _dock_divider() -> VSeparator:
	var divider := VSeparator.new()
	divider.custom_minimum_size.x = 1
	divider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var line := StyleBoxFlat.new()
	line.bg_color = Color("#5c4a24", 0.62)
	divider.add_theme_stylebox_override("separator", line)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider

func _top_icon_button(icon_name: String, callback: Callable, side: float) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(side, side)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = I18n.t("Ayarlar")
	for state_name in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state_name, UiKit.hud_pill())
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var icon := _icon_rect(icon_name, side - 12, Color("#f5d98a"))
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 6
	icon.offset_top = 6
	icon.offset_right = -6
	icon.offset_bottom = -6
	button.add_child(icon)
	button.pressed.connect(UiKit._click)
	button.pressed.connect(callback)
	return button


func _task_line(icon_name: String, title: String, amount: int, target: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Task_" + icon_name
	line.add_theme_constant_override("separation", 7)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(_icon_rect(icon_name, 17, Color("#e7c46a")))
	var label := UiKit.label(title, 12, UiKit.TEXT, true)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(label)
	var value := UiKit.label("%d/%d" % [amount, target], 12, Color("#f5b942"), true)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(value)
	return line


func _wide_panel(min_width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = min_width
	panel.add_theme_stylebox_override("panel", _dock_section_style())
	return panel


func _build_wide_commander_panel() -> PanelContainer:
	var panel := _wide_panel(320)
	panel.name = "WideCommanderPanel"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 2)
	panel.add_child(root)
	root.add_child(_dashboard_section_title("Komandan / seçili vahid"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 7)
	head.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(head)
	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(56, 56)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var portrait_style := StyleBoxFlat.new()
	portrait_style.bg_color = Color("#172638")
	portrait_style.border_color = Color("#9c7e3b")
	portrait_style.set_border_width_all(1)
	portrait_style.set_corner_radius_all(28)
	portrait_style.set_content_margin_all(1)
	portrait_frame.add_theme_stylebox_override("panel", portrait_style)
	var portrait := TextureRect.new()
	portrait.name = "CommanderPortrait"
	portrait.custom_minimum_size = Vector2(54, 54)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_frame.add_child(portrait)
	head.add_child(portrait_frame)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	details.add_theme_constant_override("separation", 5)
	head.add_child(details)
	_wide_commander_name = UiKit.label("", 14, Color("#f5d98a"), true)
	_wide_commander_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	_wide_commander_name.clip_text = true
	_wide_commander_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(_wide_commander_name)
	var status_row := HBoxContainer.new()
	status_row.name = "CommanderStatusRow"
	status_row.add_theme_constant_override("separation", 6)
	status_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(status_row)
	_wide_commander_hp = UiKit.label("♥ 0/0", 11, Color("#e56b62"), true)
	_wide_commander_hp.name = "CommanderHP"
	_wide_commander_hp.autowrap_mode = TextServer.AUTOWRAP_OFF
	_wide_commander_hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_wide_commander_hp)
	var stat_row := HBoxContainer.new()
	stat_row.name = "CommanderStats"
	stat_row.add_theme_constant_override("separation", 5)
	stat_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stat_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(stat_row)
	_wide_stat_values.clear()
	for spec in [["swords", "Hücum"], ["shield", "Müdafiə"], ["move", "Hərəkət"], ["bow", "Atış məsafəsi"]]:
		var cell := HBoxContainer.new()
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_theme_constant_override("separation", 2)
		cell.add_child(_icon_rect(String(spec[0]), 12, Color("#e6c36b")))
		cell.tooltip_text = I18n.t(String(spec[1]))
		var value := UiKit.label("0", 11, UiKit.TEXT, true)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(value)
		stat_row.add_child(cell)
		_wide_stat_values.append(value)
	return panel

func _build_wide_city_panel() -> PanelContainer:
	var panel := _wide_panel(190)
	panel.name = "WideCityPanel"
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	panel.add_child(root)
	root.add_child(_dashboard_section_title("Şəhər / xana"))
	_wide_city_name = UiKit.label("", 14, Color("#f5d98a"), true)
	_wide_city_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_wide_city_name)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 5)
	root.add_child(stats)
	var people_cell := HBoxContainer.new()
	people_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	people_cell.add_theme_constant_override("separation", 3)
	people_cell.add_child(_icon_rect("villager", 15))
	_wide_city_people = UiKit.label("", 10, UiKit.TEXT, true)
	_wide_city_people.autowrap_mode = TextServer.AUTOWRAP_OFF
	people_cell.add_child(_wide_city_people)
	stats.add_child(people_cell)
	var guard_cell := HBoxContainer.new()
	guard_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guard_cell.add_theme_constant_override("separation", 3)
	guard_cell.add_child(_icon_rect("shield", 15))
	_wide_city_guard = UiKit.label("", 10, UiKit.TEXT, true)
	_wide_city_guard.autowrap_mode = TextServer.AUTOWRAP_OFF
	guard_cell.add_child(_wide_city_guard)
	stats.add_child(guard_cell)
	return panel


func _refresh_wide_dashboard() -> void:
	if not _wide or plan.is_empty():
		return
	var p := Rules.player(plan, ME)
	var displayed: Dictionary = {}
	if selected_id != "" and plan.get("units", {}).has(selected_id):
		var candidate: Dictionary = plan.units[selected_id]
		if String(candidate.get("owner", "")) == String(ME) and Vector2i(int(candidate.x), int(candidate.y)) == selected_tile:
			displayed = candidate
	var has_unit := not displayed.is_empty()
	if _wide_commander_panel != null:
		_wide_commander_panel.visible = has_unit
	if has_unit:
		var unit_type := String(displayed.get("type", "king"))
		_wide_commander_name.text = I18n.ruler_name(p) if unit_type == "king" else I18n.unit_name(unit_type, p.civId)
		var portrait := _wide_commander_panel.find_child("CommanderPortrait", true, false) as TextureRect
		if portrait != null:
			var face: Texture2D = UnitView2D.king_art(String(p.civId)) if unit_type == "king" else UnitView2D.soldier_art(String(p.civId), unit_type, int(p.get("ruler", 2)) + 1)
			if face == null:
				face = MapArt.portrait(String(p.civId))
			portrait.texture = face
		var stats: Dictionary = Rules.unit_stats(plan, displayed)
		var hp_max := maxi(1, int(stats.get("hp", 1)))
		_wide_commander_hp.text = "♥ %d/%d" % [int(displayed.get("hp", hp_max)), hp_max]
		var values := [int(stats.get("attack", 0)), int(stats.get("defense", 0)), int(stats.get("move", 0)), int(stats.get("range", 0))]
		for i in mini(values.size(), _wide_stat_values.size()):
			_wide_stat_values[i].text = str(values[i])
	else:
		_wide_commander_name.text = ""
		_wide_commander_hp.text = ""
		for value in _wide_stat_values:
			value.text = ""
	var city: Dictionary = {}
	if map.grid.in_bounds(selected_tile):
		var selected_city = Rules.city_at(plan, selected_tile.x, selected_tile.y)
		if selected_city != null and selected_city.get("owner") == ME:
			city = selected_city
	if _wide_city_panel != null:
		_wide_city_panel.visible = not city.is_empty()
	if city.is_empty():
		_wide_city_name.text = ""
		_wide_city_people.text = ""
		_wide_city_guard.text = ""
	else:
		_wide_city_name.text = "%s · %s %d" % [I18n.city_name(String(city.get("name", I18n.t("Şəhər")))), I18n.t("Səviyyə"), int(city.get("level", 1))]
		var guards := 0
		for unit in Rules.units_of(plan, ME):
			if int(unit.x) == int(city.x) and int(unit.y) == int(city.y) and unit.type != "king":
				guards += 1
		_wide_city_people.text = I18n.t("Kəndli {n}", {"n": int(p.villagers)})
		_wide_city_guard.text = I18n.t("Mühafizəçi {n}", {"n": guards})


func _refresh_wide_selection_content() -> void:
	if not _wide or _wide_selection_panel == null or _sheet == null or _sheet_body == null:
		return
	var in_bounds := map.grid.in_bounds(selected_tile)
	var selected_city: Dictionary = {}
	var selected_unit: Dictionary = {}
	var tile: Dictionary = {}
	if in_bounds:
		tile = Rules.tile_at(plan, selected_tile.x, selected_tile.y)
		var city_result = Rules.city_at(plan, selected_tile.x, selected_tile.y)
		if city_result != null and city_result.get("owner") == ME:
			selected_city = city_result
		if selected_id != "" and plan.get("units", {}).has(selected_id):
			var candidate: Dictionary = plan.units[selected_id]
			if String(candidate.get("owner", "")) == String(ME) and Vector2i(int(candidate.x), int(candidate.y)) == selected_tile:
				selected_unit = candidate
	var is_city := not selected_city.is_empty()
	var has_unit := not selected_unit.is_empty()
	var occupant = Rules.unit_at(plan, selected_tile.x, selected_tile.y) if in_bounds else null
	var own_land: bool = in_bounds and not is_city and not has_unit and occupant == null and tile.get("owner") == ME and String(tile.get("terrain", "")) not in ["water", "ocean"]
	var unit_mode: bool = has_unit and not is_city
	var show_context: bool = unit_mode or own_land
	var context_content: Control
	if show_context:
		context_content = TilePanel.build_dock(self, selected_tile, unit_mode)
		if unit_mode and context_content.get_child_count() == 0:
			show_context = false
	var recruit_panel := _wide_dock.find_child("WideRecruitPanel", true, false) as Control if _wide_dock != null else null
	if recruit_panel != null:
		recruit_panel.visible = is_city
	if _wide_city_panel != null:
		_wide_city_panel.visible = is_city
	if _wide_commander_panel != null:
		_wide_commander_panel.visible = has_unit
	_wide_selection_panel.visible = show_context
	_sheet.visible = show_context
	var dock_row := _wide_dock.get_child(0) as HBoxContainer if _wide_dock != null and _wide_dock.get_child_count() > 0 else null
	if dock_row != null:
		var last_divider_pair := ""
		for child_index in dock_row.get_child_count():
			var divider := dock_row.get_child(child_index)
			if divider is VSeparator:
				var previous_module: Control
				var next_module: Control
				for left_index in range(child_index - 1, -1, -1):
					var left_control := dock_row.get_child(left_index) as Control
					if left_control is VSeparator or not left_control.visible:
						continue
					previous_module = left_control
					break
				for right_index in range(child_index + 1, dock_row.get_child_count()):
					var right_control := dock_row.get_child(right_index) as Control
					if right_control is VSeparator or not right_control.visible:
						continue
					next_module = right_control
					break
				var pair_key := str(previous_module.get_instance_id()) + ":" + str(next_module.get_instance_id()) if previous_module != null and next_module != null else ""
				divider.visible = pair_key != "" and pair_key != last_divider_pair
				if divider.visible:
					last_divider_pair = pair_key
	UiKit.clear(_sheet_body)
	if show_context and context_content != null:
		_sheet_body.add_child(context_content)
	_hint.visible = false
	if _todo != null:
		_todo.visible = false

func _refresh_wide() -> void:
	var p := Rules.player(plan, ME)
	var inc := Rules.player_income(plan, p)
	var names := {"food": I18n.t("Ət"), "wood": I18n.t("Taxta"), "stone": I18n.t("Daş"), "gold": I18n.t("Qızıl")}
	for k in _res_chips:
		_res_chips[k].tooltip_text = I18n.t("{r}: {n} · hər tur +{i}", {"r": names[k], "n": int(p.resources[k]), "i": int(inc[k])})
	_btn_tech.disabled = busy
	_btn_dip.disabled = busy
	# Desktop command buttons are icon-only; their tooltip carries the translated action name.
	_refresh_wide_unit_strip()
	_refresh_wide_dashboard()
	if _minimap != null:
		_minimap.queue_redraw()


## Reference-style recruit strip: compact soldier cards in the bottom-left dock.
func _refresh_wide_unit_strip() -> void:
	if _wide_unit_strip == null:
		return
	UiKit.clear(_wide_unit_strip)
	var recruit_previous := _wide_dock.find_child("RecruitPrevious", true, false) if _wide_dock != null else null
	var recruit_next := _wide_dock.find_child("RecruitNext", true, false) if _wide_dock != null else null
	if recruit_previous != null:
		recruit_previous.visible = false
	if recruit_next != null:
		recruit_next.visible = false
	var city: Dictionary = {}
	for c in Rules.cities_of(plan, ME):
		if int(c.x) == selected_tile.x and int(c.y) == selected_tile.y:
			city = c
			break
	if city.is_empty() or city.get("owner") != ME:
		return
	var me := Rules.player(plan, ME)
	var free_tile: bool = Rules.unit_at(plan, city.x, city.y) == null
	var options: Array = []
	for ut in Rules.trainable_units(plan, me, city):
		if String(ut) == "militia" and not free_tile:
			continue
		var cost: Dictionary = Rules.unit_cost(me, ut)
		var naval := Rules.is_naval(ut)
		var has_spot: bool = free_tile if String(ut) == "militia" else (Rules.free_barracks(plan, city, Rules.unit_barracks_level(String(ut), String(me.civId))) != null)
		var can_train: bool = Rules.can_afford(me.resources, cost) and (Rules.can_train_ship(plan, ME) if naval else (Rules.can_train_soldier(plan, ME) and has_spot))
		options.append({"type": String(ut), "cost": cost, "ok": can_train})
	if recruit_previous != null:
		recruit_previous.visible = not options.is_empty()
	if recruit_next != null:
		recruit_next.visible = not options.is_empty()
	for option in options:
		var ut := String(option.type)
		var card := Button.new()
		card.custom_minimum_size = Vector2(52, 58)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE
		card.tooltip_text = I18n.unit_name(ut, me.civId)
		var rim := UiKit.GOLD if option.ok else Color(UiKit.GOLD, 0.22)
		for state_name in ["normal", "hover", "pressed", "disabled"]:
			var sb := UiKit.box(Color("102638") if state_name != "pressed" else Color("18364a"), 7, rim)
			sb.set_border_width_all(1)
			if state_name == "hover":
				sb.bg_color = Color("19364a")
			elif state_name == "disabled":
				sb.bg_color = Color("0b1925")
			card.add_theme_stylebox_override(state_name, sb)
		card.disabled = not option.ok
		card.pressed.connect(UiKit._click)
		var unit_type := ut
		card.pressed.connect(func(): order({"kind": "train", "cityId": city.id, "unitType": unit_type}))
		var owned_count := 0
		for owned in Rules.units_of(plan, ME):
			if String(owned.type) == ut:
				owned_count += 1
		var count_badge := UiKit.label("x%d" % owned_count, 10, UiKit.ON_GOLD, true)
		count_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		count_badge.custom_minimum_size = Vector2(20, 15)
		count_badge.position = Vector2(29, 1)
		count_badge.add_theme_stylebox_override("normal", UiKit.box(UiKit.GOLD, 5))
		count_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count_badge.z_index = 2
		card.add_child(count_badge)
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 1)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(col)
		var art: Texture2D = UnitView2D.soldier_art(String(me.civId), ut, int(me.get("ruler", 2)) + 1)
		if art != null:
			var portrait := TextureRect.new()
			portrait.texture = art
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.custom_minimum_size = Vector2(29, 30)
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(portrait)
		else:
			col.add_child(_icon_rect("villager" if ut == "villager" else TilePanel._unit_icon_name(ut), 28))
		var price := PackedStringArray()
		for resource in ["food", "wood", "stone", "gold"]:
			var amount := int(option.cost.get(resource, 0))
			if amount > 0:
				price.append("%s%d" % [{"food": "🍖", "wood": "🪵", "stone": "🪨", "gold": "🪙"}.get(resource, ""), amount])
		var price_label := UiKit.label(" ".join(price) if price.size() else I18n.t("pulsuz"), 10, UiKit.TEXT, true)
		price_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		price_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		col.add_child(price_label)
		_wide_unit_strip.add_child(card)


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
	if list.is_empty() or Rules.free_villagers(plan, ME) == 0:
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


## Wide screens: a square command button (picture over a short label) with a tooltip
func _cmd_btn(icon: String, text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = tip
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#102338")
		style.border_color = Color("#9c7e3b")
		style.set_border_width_all(1)
		style.set_corner_radius_all(7)
		style.set_content_margin_all(2)
		if state_name == "hover":
			style.bg_color = Color("#1a344b")
		elif state_name == "pressed":
			style.bg_color = Color("#0b1726")
		elif state_name == "disabled":
			style.bg_color = Color("#0b1726")
			style.border_color = Color("#5c4a24")
		b.add_theme_stylebox_override(state_name, style)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var icon_rect := _icon_rect(icon, 22, Color("#f3d88d"))
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 10
	icon_rect.offset_top = 10
	icon_rect.offset_right = -10
	icon_rect.offset_bottom = -10
	b.add_child(icon_rect)
	return b

func _count_badge(b: Button, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", UiKit.font("Commissioner_700Bold"))
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sb := UiKit.box(col, 12, UiKit.PANEL)
	sb.set_border_width_all(2)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	l.add_theme_stylebox_override("normal", sb)
	l.custom_minimum_size = Vector2(24, 24)
	l.position = Vector2(b.custom_minimum_size.x - 20, -8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	b.add_child(l)
	return l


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


## A small round button in the top bar (sound, menu)
func _round_btn(text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, cb)
	b.custom_minimum_size = Vector2(44, 34)
	b.add_theme_font_size_override("font_size", 17)
	for st in ["normal", "hover", "pressed"]:
		var sb := UiKit.box(UiKit.BG if st != "pressed" else UiKit.PANEL2, 17, Color(0.953, 0.914, 0.824, 0.1))
		sb.set_border_width_all(1)
		b.add_theme_stylebox_override(st, sb)
	return b


## A thin gold upright line between the groups of the top bar
func _bar_sep() -> VSeparator:
	var r := VSeparator.new()
	r.custom_minimum_size = Vector2(1, 28)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := StyleBoxFlat.new()
	line.bg_color = Color(UiKit.GOLD, 0.48)
	line.content_margin_left = 0
	line.content_margin_right = 0
	line.content_margin_top = 0
	line.content_margin_bottom = 0
	r.add_theme_stylebox_override("separator", line)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A round button with a gold rim and the label under it (research, diplomacy, undo)
func _ring_btn(icon: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.custom_minimum_size = Vector2(108, 120)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var r := 40.0
	b.draw.connect(func():
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var c := Vector2(b.size.x / 2.0, r + 3.0 + (2.0 if down else 0.0))
		b.draw_circle(c + Vector2(0, 3), r + 1.0, Color(0, 0, 0, 0.35))
		var fill := Color("162043") if mode != BaseButton.DRAW_HOVER else Color("1f2c58")
		if b.disabled:
			fill = Color("141a30")
		b.draw_circle(c, r, fill)
		# an open gold arc, as in the mock-up: the label sits in the gap at the bottom
		b.draw_arc(c, r, deg_to_rad(140.0), deg_to_rad(400.0), 48, UiKit.GOLD if not b.disabled else Color(UiKit.GOLD, 0.35), 2.5, true))
	var pic := UiKit.art(icon)
	var ic: TextureRect = _icon_rect(icon, 40, UiKit.TEXT if icon.begins_with("g-") else Color.WHITE) if pic == null else _art_rect(icon, 52)
	b.add_child(ic)
	var place := func(dy: float): ic.position = Vector2(b.size.x / 2.0 - ic.custom_minimum_size.x / 2.0, r + 3.0 - ic.custom_minimum_size.y / 2.0 + dy)
	b.resized.connect(func(): place.call(0.0))
	b.button_down.connect(func(): place.call(2.0))
	b.button_up.connect(func(): place.call(0.0))
	var l := UiKit.label(text, 14, UiKit.TEXT, true)
	l.name = "Text"
	l.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	l.add_theme_font_size_override("font_size", 18)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color("0b1222"))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -28
	l.offset_left = -6
	l.offset_right = 6
	b.add_child(l)
	return b


## The gold "end turn" plate (its label is the child "Text", like the round buttons)
func _end_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 48) if _wide else Vector2(204, 88)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var parts := UiKit.plate_parts("plate_end")
	b.draw.connect(func():
		var mode := b.get_draw_mode()
		var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
		var tint := Color(0.45, 0.42, 0.4) if b.disabled else (Color(1.08, 1.08, 1.08) if mode == BaseButton.DRAW_HOVER else Color.WHITE)
		UiKit.draw_plate(b, parts, Rect2(Vector2(0, 2.0 if down else 0.0), b.size), tint))
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var l := UiKit.label(text, 18 if _wide else 32, UiKit.ON_GOLD)
	l.name = "Text"
	l.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.offset_left = 10
	l.offset_right = -10
	b.add_child(l)
	return b


## The gear on the map: sound on/off and back to the menu
func _open_menu() -> void:
	var cover := ColorRect.new()
	cover.color = Color(0, 0, 0, 0.55)
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.gui_input.connect(func(e: InputEvent):
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			cover.queue_free())
	_ui.add_child(cover)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, UiKit.GOLD))
	center.add_child(panel)
	var m := MarginContainer.new()
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 18)
	panel.add_child(m)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	m.add_child(list)
	list.add_child(UiKit.title(I18n.t("Ayarlar"), 28))
	var snd := UiKit.button(("🔊 " if Sfx.all_on() else "🔇 ") + I18n.t("Səs"), func(): pass, "main" if Sfx.all_on() else "second")
	snd.pressed.connect(func():
		Sfx.set_all(not Sfx.all_on())
		cover.queue_free()
		_open_menu())
	snd.custom_minimum_size = Vector2(300, 60)
	list.add_child(snd)
	var sets := UiKit.button("⚙ " + I18n.t("Ayarlar"), func():
		cover.queue_free()
		UiKit.open_settings(_ui, _reopen))
	sets.custom_minimum_size = Vector2(300, 60)
	list.add_child(sets)
	var home := UiKit.button("⌂ " + I18n.t("Əsas menyu"), func(): _save(); App.go("online" if mode == "online" else "home"))
	home.custom_minimum_size = Vector2(300, 60)
	list.add_child(home)
	var back := UiKit.button(I18n.t("Bağla"), func(): cover.queue_free())
	back.custom_minimum_size = Vector2(300, 60)
	list.add_child(back)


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
	b.custom_minimum_size = Vector2(78, 61)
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
			b.draw_texture_rect(badge, Rect2(Vector2.ZERO, b.size), false))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -9)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_bottom = -14
	b.add_child(v)
	_rank_place = UiKit.label("", 22, UiKit.GOLD)
	_rank_place.add_theme_font_override("font", UiKit.font("Alegreya_800ExtraBold"))
	_rank_place.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rank_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rank_place)
	_rank_score = UiKit.label("", 10, UiKit.DIM, true)
	_rank_score.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rank_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rank_score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rank_score)
	return b


## The phone's secondary action: an icon over a short label, all the same width
func _act_btn(icon: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(72, 62)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		if st == "hover":
			sb.bg_color = Color("1f355c")
		elif st == "pressed":
			sb.bg_color = Color("101d34")
		elif st == "disabled":
			sb.bg_color = Color("141c2c")
		else:
			sb.bg_color = Color("162642")
		sb.set_corner_radius_all(14)
		sb.border_width_left = 2
		sb.border_width_right = 2
		sb.border_width_top = 2
		sb.border_width_bottom = 5 if st != "pressed" else 2
		sb.border_color = Color("d8b45c") if st != "disabled" else Color(0.5, 0.5, 0.55, 0.35)
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(0, 2)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic := _icon_rect(icon, 22, UiKit.TEXT if icon.begins_with("g-") else Color.WHITE)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var l := UiKit.label(text, 13, UiKit.DIM, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.name = "Text"
	v.add_child(l)
	return b


func _act_text(b: Button, text: String) -> void:
	var l: Label = b.find_child("Text", true, false)
	if l != null:
		l.text = text
		l.modulate.a = 0.5 if b.disabled else 1.0
	b.queue_redraw()


## A dark see-through card on the map
func _glass_card() -> PanelContainer:
	var c := PanelContainer.new()
	var sb := UiKit.hud_panel(2) if _wide else UiKit.box(Color(0.035, 0.075, 0.115, 0.94), 14, UiKit.LINE)
	if not _wide:
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
	c.add_theme_stylebox_override("panel", sb)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _refresh_hud() -> void:
	if _top_res == null:
		return
	var p := Rules.player(plan, ME)
	var inc := Rules.player_income(plan, p)
	var r: Dictionary = p.resources
	if _wide and _wide_villager_label != null:
		_wide_villager_label.text = I18n.t("Boş işçi: {n}", {"n": Rules.free_villagers(plan, ME)})
	for k in _res_labels:
		_res_labels[k][0].text = str(int(r[k]))
		_res_labels[k][1].text = "+%d" % int(inc[k])
	_top_res.text = "🍖%d +%d   🪵%d +%d   🪨%d +%d   🪙%d +%d" % [r.food, inc.food, r.wood, inc.wood, r.stone, inc.stone, r.gold, inc.gold]
	var wm = plan.get("winMode")
	if wm != null and wm != "rounds":
		_meta_round.text = I18n.t("Tur {n}", {"n": plan.round}).to_upper()
	else:
		_meta_round.text = I18n.t("Tur {n}", {"n": "%d/%d" % [mini(int(plan.round), int(plan.get("maxRounds", plan.round))), int(plan.get("maxRounds", plan.round))]}).to_upper()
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
		_act_text(_btn_end, I18n.t("Göndərildi") if net.submitted else (I18n.t("Gözlə...") if busy else I18n.t("Göndər")))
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
	var beys := 0
	for u in Rules.units_of(plan, ME):
		if String(u.get("type", "")).to_lower().contains("bey"):
			beys += 1
	var army := Rules.army_count(plan, ME)
	var ports := 0
	for t in plan.tiles:
		var building = t.get("building")
		if t.get("owner") == ME and building != null and building.type == "port":
			ports += 1
	UiKit.clear(_pop_card)
	var tasks := VBoxContainer.new()
	tasks.name = "TaskList"
	tasks.add_theme_constant_override("separation", 5)
	tasks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop_card.add_child(tasks)
	tasks.add_child(_dashboard_section_title("Vəzifələr"))
	tasks.add_child(_task_line("person", I18n.t("Bəy"), beys, 3))
	tasks.add_child(_task_line("swords", I18n.t("Qoşun"), army, 4))
	tasks.add_child(_task_line("anchor", I18n.t("Liman"), ports, 3))
	# ranking: everyone's place and score; rivals not met yet stay unnamed
	var rows := []
	for pl in plan.players:
		rows.append({"id": pl.id, "score": Rules.score(plan, pl.id) if pl.alive else 0, "p": pl})
	rows.sort_custom(func(a, b): return a.score > b.score)
	var mine := 0
	for i in rows.size():
		if rows[i].id == ME:
			mine = i + 1
	UiKit.clear(_rank_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rank_card.add_child(rv)
	if _rank_place != null:
		_rank_place.text = str(mine)
		_rank_score.text = "/ %d" % rows.size()
		_btn_rank.tooltip_text = I18n.t("{n} xal", {"n": Rules.score(plan, ME)})
	_rank_card.visible = _rank_open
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
			dot.color = Color(pl.color) if known else Color("5a6088")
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
	UiKit.clear(_rail)
	# Keep the turn order unobtrusive on the map. Tapping this compact chip opens
	# the full order, including the round rotation explanation.
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.add_child(h)
	var mine := _rail_ids.find(ME)
	var icon := _rail_label("☷", 17, UiKit.GOLD, true)
	h.add_child(icon)
	var label := _rail_label("%s %s/%d" % [I18n.t("Sıra"), str(mine + 1) if mine >= 0 else "-", _rail_ids.size()], 13, UiKit.TEXT, true)
	h.add_child(label)
	var arrow := _rail_label("⌄", 16, UiKit.DIM, true)
	h.add_child(arrow)
	_rail.custom_minimum_size = Vector2(112, 34)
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


func _card_line(icon: String, n: int, cap: int) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_icon_rect(icon, 19))
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.autowrap_mode = TextServer.AUTOWRAP_OFF
	t.scroll_active = false
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.add_theme_font_override("normal_font", UiKit.font("Commissioner_700Bold"))
	t.add_theme_font_size_override("normal_font_size", 16)
	t.add_theme_color_override("default_color", UiKit.TEXT)
	t.text = "%d[color=#a3a8c6][font_size=13]/%d[/font_size][/color]" % [n, cap]
	h.add_child(t)
	return h


func _card_bar(n: int, cap: int) -> Control:
	var bg := Panel.new()
	bg.custom_minimum_size = Vector2(0, 5)
	bg.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2, 3))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := Panel.new()
	f.add_theme_stylebox_override("panel", UiKit.box(UiKit.DANGER if n >= cap else UiKit.OK, 3))
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.anchor_bottom = 1.0
	f.anchor_right = clampf(float(n) / cap, 0.0, 1.0) if cap > 0 else 0.0
	bg.add_child(f)
	return bg


func _layout_wide_dock() -> void:
	if not is_instance_valid(_wide_dock) or _ui == null:
		return
	# The idle command bar is compact; selecting a tile gives construction actions
	# enough vertical space. Anchor to the actual viewport, not the expanding UI root.
	var has_context_selection := false
	if map != null and map.grid != null and map.grid.in_bounds(selected_tile) and not busy:
		var selected_tile_data: Dictionary = Rules.tile_at(plan, selected_tile.x, selected_tile.y)
		var selected_city_data = Rules.city_at(plan, selected_tile.x, selected_tile.y)
		var selected_unit_data: Dictionary = plan.units.get(selected_id, {}) if selected_id != "" else {}
		var owns_selected_city: bool = selected_city_data != null and selected_city_data.get("owner") == ME
		var owns_selected_unit: bool = not selected_unit_data.is_empty() and String(selected_unit_data.get("owner", "")) == String(ME)
		var owns_selected_land: bool = selected_tile_data.get("owner") == ME and Rules.unit_at(plan, selected_tile.x, selected_tile.y) == null and String(selected_tile_data.get("terrain", "")) not in ["water", "ocean"]
		has_context_selection = owns_selected_city or owns_selected_unit or owns_selected_land
	var dock_h := 260.0 if has_context_selection else 100.0
	var viewport_size := get_viewport().get_visible_rect().size
	_wide_dock.anchor_left = 0.0
	_wide_dock.anchor_top = 0.0
	_wide_dock.anchor_right = 0.0
	_wide_dock.anchor_bottom = 0.0
	_wide_dock.offset_left = 0.0
	_wide_dock.offset_top = viewport_size.y - dock_h
	_wide_dock.offset_right = viewport_size.x
	_wide_dock.offset_bottom = viewport_size.y
	_wide_dock.custom_minimum_size = Vector2(0, dock_h)
	# Context content is a child of the dock, never a floating map popup.


func _refresh_sheet() -> void:
	if _sheet == null:
		return
	_layout_wide_dock()
	if _wide:
		_refresh_wide_selection_content()
		return
	UiKit.clear(_sheet_body)
	if busy or not map.grid.in_bounds(selected_tile):
		_sheet.visible = false
		if _wide_selection_panel != null:
			_wide_selection_panel.visible = false
		_hint.visible = not busy and not _wide
		if _todo != null:
			_todo.visible = not busy and not _wide
		return
	_sheet.visible = true
	if _wide_selection_panel != null:
		_wide_selection_panel.visible = true
	_hint.visible = false
	if _todo != null:
		_todo.visible = false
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
	_units_layer = Node2D.new()
	_units_layer.y_sort_enabled = true
	_units_layer.z_index = 2
	add_child(_units_layer)


# ---------- online ----------


func _bot_me() -> bool:
	return mode == "online" and not plan.is_empty() and Rules.player(plan, ME).get("controlledBy") == "bot"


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
		if r.status == 401:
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
	var sig := JSON.stringify(view)
	if state.is_empty():
		ME = d.me
		_seen_round = int(view.round) - 1
		_view_sig = sig
		if _wait != null:
			_wait_layer.queue_free()
			_wait = null
		start(view)
		say(_round_summary())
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
		say(_round_summary())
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
	var me := Rules.player(state, ME)
	if int(me.get("rebellion", 0)) > 0:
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
	var me := Rules.player(state, ME)
	var send: Array = [] if int(me.get("rebellion", 0)) > 0 else orders
	var r: Dictionary = await Net.call_api("POST", "/api/games/%s/orders" % game_id, {"round": state.round, "orders": send})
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
	say(I18n.t("{name} oyunçusunun yeri bota verildi", {"name": n.name}) if n.get("bot") else I18n.t("{name} idarəni geri aldı", {"name": n.name}))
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
			line = clock if line == "" else line + "  ·  " + clock
	_net_label.text = line
	_net_label.visible = line != ""
	# the computer plays my empire / someone seems to have left. This runs twice a second while a
	# round has a clock: the banner is built again only when what it says changes, or a finger
	# going down on its button would lose the button before it is lifted.
	var away_open := []
	for pid in net.away:
		var ap = Rules.find_player(plan, pid)
		if not _away_closed.has(pid) and ap != null and ap.alive:
			away_open.append(pid)
	var sig := "" if busy or state.over or _replay_final.size() else ("bot" if _bot_me() else ",".join(PackedStringArray(away_open.slice(0, 1))))
	if sig == _banner_sig:
		return
	_banner_sig = sig
	UiKit.clear(_banner)
	_banner.visible = false
	if sig == "":
		return
	var v := VBoxContainer.new()
	_banner.add_child(v)
	if _bot_me():
		v.add_child(UiKit.label("🤖 " + I18n.t("Xalqını indi kompüter idarə edir."), 20, UiKit.TEXT, true))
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
		v.add_child(UiKit.label(I18n.t("5 dəqiqə ərzində qayıtmasa, yerini bot avtomatik idarə edəcək."), 16, UiKit.GOLD))
		v.add_child(UiKit.button(I18n.t("Yerini kompüterə ver"), func(): _hand_to_bot(pid), "main"))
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