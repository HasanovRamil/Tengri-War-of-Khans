extends RefCounted
## A short look round the home screen after a new player's lesson: five places, one line each. A tap anywhere
## goes on, «Ötür» ends it at once; shown one time only (ui/welcome.gd marks who is new).
## Used with preload("res://scripts/ui/home_tour.gd") by home.gd.
const Tg := preload("res://scripts/ui/tg.gd")

const STEPS := [
	["Online", "Onlayn", "Dostunla və ya başqa oyunçularla oyna."],
	["DailyChain", "Gündəlik zəncir", "Hər gün gir, mükafatını götür."],
	["Store", "Mağaza", "Qut ilə sandıq aç, yeni hökmdarlar topla."],
	["Settings", "Ayarlar", "Səs, dil və kupon buradadır. Kupon kodu ilə pulsuz hədiyyə alırsan."],
	["Academy", "Akademiya", "Nəyisə unutsan, qaydalar burada qısa yazılıb."],
]

## the step on the screen, -1 = not running (the home screen builds itself anew when a letter comes)
static var step := -1


static func wanted() -> bool:
	return step >= 0 or (App.has_seen("welcome") and not App.has_seen("home_tour"))


static func start(home: Control, u: float) -> void:
	step = maxi(step, 0)
	App.seen_once("home_tour")
	_show(home, u)


static func stop(home: Control) -> void:
	step = -1
	var old := home.get_node_or_null("HomeTour")
	if old != null:
		home.remove_child(old)
		old.queue_free()


static func _next(home: Control, u: float) -> void:
	step += 1
	if step >= STEPS.size():
		stop(home)
	else:
		_show(home, u)


static func _show(home: Control, u: float) -> void:
	var old := home.get_node_or_null("HomeTour")
	if old != null:
		home.remove_child(old)
		old.queue_free()
	var target := home.find_child(STEPS[step][0], true, false) as Control
	if target == null:
		_next(home, u)
		return
	var vs := home.get_viewport_rect().size
	var hole := target.get_global_rect().grow(5.0 * u).intersection(Rect2(Vector2.ZERO, vs))
	var cover := Control.new()
	cover.name = "HomeTour"
	cover.size = vs
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	cover.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_next(home, u))
	# dark all round the place, a gold line breathing on its edge
	cover.draw.connect(func():
		var d := Color(Tg.VEIL, 0.78)
		cover.draw_rect(Rect2(0, 0, vs.x, hole.position.y), d)
		cover.draw_rect(Rect2(0, hole.end.y, vs.x, vs.y - hole.end.y), d)
		cover.draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), d)
		cover.draw_rect(Rect2(hole.end.x, hole.position.y, vs.x - hole.end.x, hole.size.y), d))
	home.add_child(cover)
	var line := Tg.canvas(cover, hole, func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Tg.GOLD, false, 3.0 * u))
	var tw := line.create_tween().set_loops()
	tw.tween_property(line, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(line, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	# the words: above the place when it is in the lower half, else under it
	var p := Tg.plate(Tg.PANEL, Vector2(18, 14) * u)
	p.name = "Words"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size.x = minf(340.0 * u, vs.x - 24.0 * u)
	p.draw.connect(func(): Tg.gold_line(p, p.size.x, 0.0, u))
	var v := Tg.col(u, 6.0)
	p.add_child(v)
	v.add_child(Tg.para(I18n.t(STEPS[step][1]), 23.0, u, Tg.LIGHT_GOLD, true, Tg.TITLE))
	v.add_child(Tg.para(I18n.t(STEPS[step][2]), 18.0, u))
	var row := Tg.row(u, 10.0)
	v.add_child(row)
	var skip := Tg.button(I18n.t("Ötür"), func(): stop(home), false, u, 48.0)
	skip.name = "Skip"
	skip.add_to_group(UiKit.BACK_CLOSES)
	var last := step == STEPS.size() - 1
	var on := Tg.button(I18n.t("Başlayaq!") if last else "%s  %d/%d" % [I18n.t("Davam"), step + 1, STEPS.size()], func(): _next(home, u), true, u, 48.0)
	on.name = "Next"
	for b in ([on] if last else [skip, on]):
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	if last:
		on.add_to_group(UiKit.BACK_CLOSES)
		skip.free()
	cover.add_child(p)
	p.modulate.a = 0.0
	# the wrapped lines know their height only once they have their width
	await home.get_tree().process_frame
	await home.get_tree().process_frame
	if not is_instance_valid(p):
		return
	p.reset_size()
	var y := hole.position.y - p.size.y - 12.0 * u if hole.get_center().y > vs.y / 2.0 else hole.end.y + 12.0 * u
	p.position = Vector2(clampf(hole.get_center().x - p.size.x / 2.0, 12.0 * u, vs.x - p.size.x - 12.0 * u), clampf(y, 8.0 * u, vs.y - p.size.y - 8.0 * u))
	p.create_tween().tween_property(p, "modulate:a", 1.0, 0.15)
