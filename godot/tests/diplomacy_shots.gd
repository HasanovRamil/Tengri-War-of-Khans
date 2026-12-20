extends Node
## The diplomacy sheet with every people met and a mix of treaties: my own relations (first tab)
## and how the other peoples stand with each other (second tab). Fails on a missing tab or an
## empty relations tab, then saves shots:
## SHOT_W=1600 SHOT_H=900 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/diplomacy_shots.tscn
var OUT := _tmp_dir("godot_diplomacy")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1280
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 800
	get_window().size = Vector2i(w, h)
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 777, "size": 24, "mapType": "continents", "difficulty": "normal",
		"players": [{"civId": "ottoman", "isAI": false, "name": "Sən"}, {"civId": "timurid", "isAI": true}, {"civId": "rome", "isAI": true}, {"civId": "seljuk", "isAI": true}, {"civId": "safavid", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	var s: Dictionary = g.plan
	var ids := []
	for p in s.players:
		ids.append(String(p.id))
	# I have met everyone; a mix of treaties between all of them
	Rules.player(s, g.ME).met = ids.filter(func(i): return i != g.ME)
	Diplomacy.set_relation(s, ids[0], ids[1], "peace")
	Diplomacy.set_relation(s, ids[0], ids[2], "alliance")
	Diplomacy.set_relation(s, ids[1], ids[2], "war")
	Diplomacy.set_relation(s, ids[1], ids[3], "alliance")
	Diplomacy.set_relation(s, ids[2], ids[3], "peace")
	Diplomacy.set_relation(s, ids[3], ids[4], "peace")
	Diplomacy.dip(s)["warGrace"] = {Diplomacy.key(ids[2], ids[4]): int(s.round) + 2}
	for p in s.players:
		if p.id == ids[0] or p.id == ids[1] or p.id == ids[3]:
			p.techs.append("embassy")
	Diplomacy.dip(s).offers.append({"id": "t1", "from": ids[1], "to": g.ME, "give": {"gold": 5}, "want": {"wood": 3}})
	g.open_screen("diplomacy")
	await _frames(15)
	var tabs := _find_tabs(g._screen)
	if tabs == null or tabs.get_tab_count() < 2:
		_die("DIPLOMACY_FAILED: expected my relations and the world relations tabs")
		return
	await _shot("1_my_relations")
	tabs.current_tab = 1
	await _frames(10)
	if tabs.get_current_tab_control().find_children("*", "Label", true, false).size() < 4:
		_die("DIPLOMACY_FAILED: the world relations tab is empty")
		return
	await _shot("2_world_relations")
	# the gift composer: +1 must show the chosen amount (a lambda bug left it at 0), Send queues
	# the gift, the sheet lists it, and the composer and the sheet both close
	tabs.current_tab = 0
	var ally := Rules.player(s, ids[2])
	Screens.composer(g, ally, "gift")
	await _frames(5)
	var overlay: Control = g._ui.get_child(g._ui.get_child_count() - 1)
	var plus := _button(overlay, "+1")
	if plus == null:
		_die("DIPLOMACY_FAILED: no +1 button in the gift composer")
		return
	plus.pressed.emit()
	await _frames(3)
	plus = _button(overlay, "+1")
	plus.pressed.emit()
	await _frames(3)
	if not _has_label(overlay, " 2 / "):
		_die("DIPLOMACY_FAILED: +1 twice does not show 2 in the gift composer")
		return
	await _shot("3_gift_composer")
	var send := _button(overlay, I18n.t("Göndər"))
	send.pressed.emit()
	await _frames(5)
	if is_instance_valid(overlay) and overlay.is_inside_tree():
		_die("DIPLOMACY_FAILED: the gift composer stays open after sending")
		return
	if not g.orders.any(func(o): return o.get("kind") == "gift" and o.get("to") == ids[2]):
		_die("DIPLOMACY_FAILED: the gift was not queued")
		return
	if not _has_label(g._screen, I18n.t("Bu tur gedir → {p}: {t}", {"p": I18n.player_name(ally), "t": ""}).strip_edges()):
		_die("DIPLOMACY_FAILED: the queued gift is not listed in the diplomacy sheet")
		return
	await _shot("4_gift_listed")
	g.close_screen()
	await _frames(3)
	if g._screen != null:
		_die("DIPLOMACY_FAILED: the diplomacy sheet does not close after a gift")
		return
	get_tree().quit()


func _button(node: Node, text: String) -> Button:
	for b in node.find_children("*", "Button", true, false):
		if b.text.strip_edges() == text and not b.disabled:
			return b
	return null


func _has_label(node: Node, part: String) -> bool:
	for l in node.find_children("*", "Label", true, false):
		if l.text.contains(part):
			return true
	return false


func _find_tabs(node: Node) -> TabContainer:
	if node is TabContainer:
		return node
	for child in node.get_children():
		var found := _find_tabs(child)
		if found != null:
			return found
	return null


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
