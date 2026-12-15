extends Node
## Bridges and unit sizes close up: a test patch beside the capital with a river, bridges in every
## direction and one of each unit type. xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/look_shots.tscn
var OUT := OS.get_environment("SHOTS_OUT") if OS.get_environment("SHOTS_OUT") != "" else "/tmp/shots/"
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_window().size = Vector2i(540, 1170)
	App.seen_once("first_ai_game")
	App.pending = {"mode": "ai", "opts": {
		"seed": 4242, "size": 16, "mapType": "pangea", "difficulty": "normal",
		"players": [{"civId": OS.get_environment("CIV") if OS.get_environment("CIV") != "" else "timurid", "isAI": false, "name": "Sən"}, {"civId": "seljuk", "isAI": true}],
	}}
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(10)
	for n in g.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().get_global_name() == "OrderDraw":
			n.queue_free()
	var s: Dictionary = g.plan
	var cap: Dictionary = Rules.cities_of(s, "p0")[0]
	var ox: int = clampi(int(cap.x) - 3, 0, int(s.width) - 8)
	var oy: int = clampi(int(cap.y) + 2, 0, int(s.height) - 8)
	if oy + 7 >= int(s.height):
		oy = clampi(int(cap.y) - 9, 0, int(s.height) - 8)
	# clear the patch: fields, no owner, no buildings or units
	for id in s.units.keys():
		var u: Dictionary = s.units[id]
		if u.x >= ox and u.x < ox + 8 and u.y >= oy and u.y < oy + 8:
			s.units.erase(id)
	for t in s.tiles:
		if t.x >= ox and t.x < ox + 8 and t.y >= oy and t.y < oy + 8 and not t.get("cityId"):
			t.terrain = "field"
			t.erase("building")
			t.erase("resource")
			t.erase("road")
			t.owner = "p0"
	# a river along y = oy+3 with straight bridges (x+1 and y+1 directions) and a diagonal one
	for x in range(ox, ox + 8):
		Rules.tile_at(s, x, oy + 3).terrain = "water"
	Rules.tile_at(s, ox + 1, oy + 3).road = true
	Rules.tile_at(s, ox + 5, oy + 3).road = true
	# a vertical river along x = ox+7 rows 5..7 with a bridge
	for y in range(oy + 5, oy + 8):
		Rules.tile_at(s, ox + 7, y).terrain = "water"
	Rules.tile_at(s, ox + 7, oy + 6).road = true
	# a lone water tile reached on the diagonal
	Rules.tile_at(s, ox + 3, oy + 6).terrain = "water"
	Rules.tile_at(s, ox + 3, oy + 6).road = true
	Rules.tile_at(s, ox + 3, oy + 5).terrain = "water"
	Rules.tile_at(s, ox + 3, oy + 7).terrain = "water"
	# a diagonal bridge: water on all four sides, land on two opposite corners
	for xy in [[5, 5], [4, 6], [5, 6], [6, 6], [5, 7]]:
		Rules.tile_at(s, ox + xy[0], oy + xy[1]).terrain = "water"
	Rules.tile_at(s, ox + 5, oy + 6).road = true
	# one of each kind, side by side
	var kinds := ["warrior", "spearman", "archer", "rider", "horseArcher", "elephant", "catapult", "king"]
	var spots := [[ox + 0, oy + 1], [ox + 1, oy + 1], [ox + 2, oy + 1], [ox + 3, oy + 1], [ox + 4, oy + 1], [ox + 5, oy + 1], [ox + 6, oy + 1], [ox + 7, oy + 1]]
	var me := Rules.player(s, "p0")
	for i in kinds.size():
		var u: Dictionary = Turn.spawn_unit(s, me, kinds[i], spots[i][0], spots[i][1])
		u.fresh = false
	Rules.update_explored(s, "p0")
	for i in me.explored.size():
		me.explored[i] = 1
	g._redraw()
	g.select_tile(Vector2i(-1, -1))
	g.rig.level = float(OS.get_environment("ZOOM")) if OS.get_environment("ZOOM") != "" else 2.2
	g.rig.focus_on(g.map.to_px(Vector2i(ox + int(OS.get_environment("FX") if OS.get_environment("FX") != "" else "4"), oy + int(OS.get_environment("FY") if OS.get_environment("FY") != "" else "3"))))
	await _frames(25)
	await _shot("look_" + (OS.get_environment("TAG") if OS.get_environment("TAG") != "" else "now"))
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)
