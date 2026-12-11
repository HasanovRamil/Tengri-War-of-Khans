extends Node
## The research tree on a PC window and a phone, with a research picked and learned:
## SHOT_W=1280 SHOT_H=800 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/research_shots.tscn
var OUT := _tmp_dir("godot_research")
var g: Node


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := OS.get_environment("SHOT_W")
	var h := OS.get_environment("SHOT_H")
	get_window().size = Vector2i(int(w) if w else 540, int(h) if h else 1170)
	g = load("res://scenes/game.tscn").instantiate()
	add_child(g)
	await _frames(20)
	var me := Rules.player(g.plan, g.ME)
	me.resources.gold = 40
	g.open_screen("research")
	await _frames(10)
	var tree := _tree()
	if g._screen == null or g._screen.get_parent() != g._screen_layer:
		push_error("RESEARCH_OVERLAY_LAYER_FAILED: research screen is not on the foreground layer")
		get_tree().quit(1)
		return
	if tree.size.x < 200.0 or tree.size.y < 200.0 or tree._nodes.is_empty():
		push_error("RESEARCH_TREE_NOT_VISIBLE: tree size=%s nodes=%d" % [tree.size, tree._nodes.size()])
		get_tree().quit(1)
		return
	await _shot("1_tree")
	var avail: Array = tree.available
	if avail.is_empty():
		push_error("RESEARCH_NO_AVAILABLE_TECH: there is nothing selectable at game start")
		get_tree().quit(1)
		return
	# pick the first research that can be learned (tap its circle)
	for n in tree._nodes:
		if n.tech.id == avail[0]:
			tree._tap(tree._s(n.pos))
	await _frames(5)
	await _shot("2_picked")
	tree.zoom_by(1.6)
	await _frames(5)
	await _shot("3_zoomed")
	var z0: float = tree._zoom
	g.order({"kind": "research", "techId": avail[0]})
	await _frames(10)
	var after := Rules.player(g.plan, g.ME)
	print("learned %s: %s; camera kept: %s" % [avail[0], after.techs.has(avail[0]), is_equal_approx(_tree()._zoom, z0)])
	await _shot("4_learned")
	get_tree().quit()


func _tree() -> TechTree:
	return g._screen.find_children("*", "TechTree", true, false)[0]


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)


## Where screenshots go: /tmp/<name>/ (CI uploads those), the user temp folder on Windows
static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
