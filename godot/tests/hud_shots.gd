extends Node
## The wide-screen reference HUD: villagers in the header, army count in the top-right,
## recruitable units bottom-left, and diplomacy / research / end-turn bottom-right.
## Confirms no permanent army-information panel is present, then saves shots:
## SHOT_W=1600 SHOT_H=900 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/hud_shots.tscn
var OUT := _tmp_dir("godot_hud")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1280
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 800
	get_window().size = Vector2i(w, h)
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 777, "size": 24, "mapType": "continents", "difficulty": "normal",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}, {"civId": "timurid", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "seljuk", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	await _frames(10)
	var dock := g.find_child("WideCommandDock", true, false)
	if dock == null or not dock.is_visible_in_tree():
		_die("HUD_FAILED: no reference-style wide command dock")
		return
	if g._wide_unit_strip == null or not g._wide_unit_strip.is_inside_tree():
		_die("HUD_FAILED: no wide recruitment strip")
		return
	if g._wide_villager_label == null or not g._wide_villager_label.is_inside_tree():
		_die("HUD_FAILED: villagers are missing from the top bar")
		return
	if g._ui.find_child("WideForceStats", true, false) != null or g._ui.find_child("WideStat_swords", true, false) != null:
		_die("HUD_FAILED: duplicate army-information panel is present")
		return
	if not g._pop_card.visible:
		_die("HUD_FAILED: top-right army count card is hidden")
		return
	var old_brand := g._ui.find_child("WideBrandLockup", true, false)
	var emblem := g._ui.find_child("WideRoundEmblem", true, false) as TextureRect
	var rail := g._rail
	if old_brand != null or emblem == null or emblem.custom_minimum_size != Vector2(72, 72) or rail.position.y <= emblem.position.y + 72:
		_die("HUD_FAILED: round emblem must float above the turn-order pill, without a rectangular brand")
		return
	var top_items := g._ui.find_child("IdleWorkersPill", true, false).get_parent()
	var last_resource := top_items.find_child("ResourcePill_gold", false, false)
	var resource_spacer := top_items.find_child("ResourceGroupSpacer", false, false)
	var round_meta := top_items.find_child("RoundMeta", false, false)
	var idle_pill := top_items.find_child("IdleWorkersPill", false, false)
	if last_resource == null or resource_spacer == null or round_meta == null or idle_pill == null or idle_pill.get_index() != last_resource.get_index() + 2 or not (top_items.get_child(last_resource.get_index() + 1) is VSeparator) or idle_pill.get_index() >= resource_spacer.get_index() or idle_pill.get_index() >= round_meta.get_index():
		_die("HUD_FAILED: idle workers must sit immediately after the four resources, before the spacer and round score")
		return
	if g._ui.find_child("WideCommanderPanel", true, false) == null or g._ui.find_child("WideCityPanel", true, false) == null:
		_die("HUD_FAILED: commander / city dashboard modules are missing")
		return
	for module_name in ["WideRecruitPanel", "WideCommanderPanel", "WideCityPanel", "WideActionsPanel"]:
		if g._ui.find_child(module_name, true, false) == null:
			_die("HUD_FAILED: dashboard module missing: %s" % module_name)
			return
	var tasks := g._ui.find_child("TaskList", true, false)
	if tasks == null or tasks.get_child_count() != 4:
		_die("HUD_FAILED: task panel must show Bəy, Qoşun and Liman")
		return
	var idle_pill_check := g._ui.find_child("IdleWorkersPill", true, false) as Button
	if idle_pill_check == null:
		_die("HUD_FAILED: idle-worker pill is missing from the top bar")
		return
	if idle_pill_check.custom_minimum_size.y != 32 or idle_pill_check.size_flags_vertical != Control.SIZE_SHRINK_CENTER:
		_die("HUD_FAILED: idle-worker pill height / vertical alignment is not compact")
		return
	for resource_name in ["food", "wood", "stone", "gold"]:
		var resource_pill := g._ui.find_child("ResourcePill_" + resource_name, true, false) as PanelContainer
		if resource_pill == null or resource_pill.custom_minimum_size.y != 32 or resource_pill.size_flags_vertical != Control.SIZE_SHRINK_CENTER:
			_die("HUD_FAILED: resource pill is missing or not 32px high: %s" % resource_name)
			return
	var dock_style := (dock as Control).get_theme_stylebox("panel") as StyleBoxFlat
	if dock.custom_minimum_size.y != 100 or dock_style == null or dock_style.border_width_top != 1:
		_die("HUD_FAILED: bottom dock dimensions / top border do not match compact spec")
		return
	for command in [g._btn_undo, g._btn_tech, g._btn_dip]:
		if command.custom_minimum_size != Vector2(44, 44) or command.find_child("Text", true, false) != null or command.tooltip_text.is_empty():
			_die("HUD_FAILED: desktop action buttons must be 44px icon-only controls with tooltips")
			return
	if g._btn_end.custom_minimum_size != Vector2(130, 44):
		_die("HUD_FAILED: end-turn button dimensions are incorrect")
		return
	var commander_portrait := g._wide_commander_panel.find_child("CommanderPortrait", true, false) as TextureRect
	var portrait_frame := commander_portrait.get_parent() as Control if commander_portrait != null else null
	if not (g._wide_commander_hp is Label) or portrait_frame == null or portrait_frame.custom_minimum_size != Vector2(56, 56):
		_die("HUD_FAILED: commander needs a compact HP label and 56px portrait")
		return
	var recruit_previous := g._ui.find_child("RecruitPrevious", true, false) as Control
	var recruit_next := g._ui.find_child("RecruitNext", true, false) as Control
	if recruit_previous == null or recruit_next == null or recruit_previous.visible or recruit_next.visible:
		_die("HUD_FAILED: recruit scroll arrows should be hidden when no city is selected")
		return
	var previous_lang := I18n.lang
	I18n.lang = "en"
	if I18n.t("Vəzifələr") != "Objectives" or I18n.t("Boş işçi: {n}", {"n": 2}) != "Idle workers: 2":
		_die("HUD_FAILED: required HUD labels are missing from the English locale")
		return
	I18n.lang = "tr"
	if I18n.t("Vəzifələr") != "Hedefler" or I18n.t("Komandan / seçili vahid") != "Komutan / seçili birlik":
		_die("HUD_FAILED: required HUD labels are missing from the Turkish locale")
		return
	I18n.lang = "ru"
	if I18n.t("Vəzifələr") != "Задачи" or I18n.t("Qoşun") != "Войско":
		_die("HUD_FAILED: required HUD labels are missing from the Russian locale")
		return
	I18n.lang = previous_lang
	for command in [g._btn_undo, g._btn_tech, g._btn_dip, g._btn_end]:
		if command == null or command.get_parent() == null:
			_die("HUD_FAILED: a bottom-right command button is missing")
			return
	var context_panel := g._ui.find_child("WideContextPanel", true, false) as Control
	if context_panel == null or context_panel.get_parent() != dock.find_child("WideDockRow", false, false) or g._ui.find_child("WideTransientSelection", true, false) != null:
		_die("HUD_FAILED: contextual tile panel must be embedded in the bottom dock, not floating over the map")
		return
	g.select_tile(Vector2i(-1, -1))
	await _frames(2)
	if g._wide_commander_panel.visible or g._wide_city_panel.visible or g._ui.find_child("WideRecruitPanel", true, false).visible or context_panel.visible:
		_die("HUD_FAILED: empty selection must hide all contextual left/centre panels")
		return
	await _shot("1_start")
	for r in 9:
		_play_round()
		g.end_turn()
		while g._thread != null:
			await _frames(1)
		g.skip_replay()
		await _frames(2)
	g.select_tile(Vector2i(-1, -1))
	g.rig.level = 1.3
	g._center_view()
	await _frames(20)
	await _shot("2_overview")
	# The full-width command dock must remain visible while the map camera moves independently.
	var before: Vector2 = g.rig.position
	g.rig.focus_on(g.map.to_px(Vector2i(2, 2)))
	await _frames(5)
	if g.rig.position.distance_to(before) < 1.0:
		_die("HUD_FAILED: map camera did not move independently of the dock")
		return
	await _shot("3_camera_move")
	# Tab still selects the next soldier without adding a "Next" button to the dock.
	if g._ready_units().size() > 0:
		g.next_ready_unit()
		await _frames(10)
		if g.selected_id == "":
			_die("HUD_FAILED: keyboard soldier navigation selected no soldier")
			return
		var first: String = g.selected_id
		var outside_unit: Dictionary = {}
		for candidate in Rules.units_of(g.plan, "p0"):
			if Rules.city_at(g.plan, int(candidate.x), int(candidate.y)) == null:
				outside_unit = candidate
				break
		if not outside_unit.is_empty():
			g.select_tile(Vector2i(int(outside_unit.x), int(outside_unit.y)))
			await _frames(5)
			if not g._wide_commander_panel.visible or g._wide_city_panel.visible or g._ui.find_child("WideRecruitPanel", true, false).visible or not context_panel.visible:
				_die("HUD_FAILED: outside-city unit selection must show only the commander module and unit actions")
				return
			await _shot("4_unit")
		var ev := InputEventKey.new()
		ev.keycode = KEY_TAB
		ev.pressed = true
		g._unhandled_key_input(ev)
		await _frames(5)
		if g._ready_units().size() > 1 and g.selected_id == first:
			_die("HUD_FAILED: Tab did not move on to the next soldier")
			return
	else:
		print("no soldier can move after 9 rounds: keyboard navigation not checked")
	var cap: Dictionary = Rules.cities_of(g.plan, "p0")[0] if Rules.cities_of(g.plan, "p0").size() else {}
	if not cap.is_empty():
		g.select_tile(Vector2i(cap.x, cap.y))
		g.rig.focus_on(g.map.to_px(Vector2i(cap.x, cap.y)))
		await _frames(20)
		if not g._ui.find_child("WideRecruitPanel", true, false).visible or not g._wide_city_panel.visible:
			_die("HUD_FAILED: own city selection must show recruit and city modules")
			return
		await _shot("5_city")
	for tile in g.plan.tiles:
		if tile.get("owner") == "p0" and not tile.get("cityId") and Rules.unit_at(g.plan, int(tile.x), int(tile.y)) == null:
			g.select_tile(Vector2i(int(tile.x), int(tile.y)))
			await _frames(10)
			if not context_panel.visible or g._ui.find_child("WideRecruitPanel", true, false).visible or g._wide_city_panel.visible or g._wide_commander_panel.visible:
				_die("HUD_FAILED: empty own land must show only tile information and buildable cards")
				return
			await _shot("6_land")
			break
	get_tree().quit()


func _play_round() -> void:
	var s: Dictionary = g.plan
	var me := Rules.player(s, "p0")
	var avail := Rules.available_techs(me)
	if avail.size():
		g.order({"kind": "research", "techId": avail[0]})
	for t in s.tiles:
		if t.get("owner") == "p0" and not t.get("cityId"):
			for b in Rules.buildable_here(s, me, t):
				if b != "road" and Rules.can_afford(me.resources, Rules.building_cost(me, b)):
					g.order({"kind": "build", "x": t.x, "y": t.y, "building": b})
					break
	for c in Rules.cities_of(s, "p0"):
		g.train_villager(c.id)
		for ut in ["rider", "archer", "warrior", "militia"]:
			if g.order({"kind": "train", "cityId": c.id, "unitType": ut}):
				break
	for id in s.units.keys():
		var u = g.plan.units.get(id)
		if u == null or u.owner != "p0" or u.moved or u.fresh or u.type == "king":
			continue
		# leave one soldier standing, so "Next" has someone to find
		if randi() % 3 == 0:
			continue
		g.select_tile(Vector2i(u.x, u.y))
		if g.reach.size():
			var keys: Array = g.reach.keys()
			var xy := Turn._xy(keys[keys.size() - 1])
			g.tap_tile(Vector2i(xy[0], xy[1]))


func _die(why: String) -> void:
	push_error(why)
	get_tree().quit(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		_die("Could not save screenshot: %s (error %d)" % [path, err])
		return
	print("shot ", path)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
