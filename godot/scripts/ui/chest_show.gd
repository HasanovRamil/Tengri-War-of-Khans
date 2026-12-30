extends Control
## The light round an opening chest: slow rays and embers while it waits, harder shakes, the lid flying up in a
## beam of light, then the rulers' cards turning over one by one. The better the ruler, the stronger the light:
## Standart turquoise, Nadir silver, Epik gold, Əfsanəvi gold and red with a second burst.
## Used with preload("res://scripts/ui/chest_show.gd") by store_screen.gd; it lies over the opening's backdrop.
const Tg := preload("res://scripts/ui/tg.gd")

const LIGHT := [Color("59c3c4"), Color("dfeceb"), Color("f7d179"), Color("ffb03a")]
const SECOND := [Color("f7d179"), Color("8fd3d6"), Color("fff0bf"), Color("e0402f")]
## where the lid ends on the chest pictures (326 × 243)
const LID := 0.468

var u := 1.0
## the middle of the light, in this control's own space
var heart := Vector2.ZERO
var fame := 0
var power := 0.22 ## the rays' strength
var _turn := 0.0
var _sparks: Array = [] ## [pos, velocity, age, life, size, colour, falls]
var _rings: Array = [] ## [age, colour]
var _flash := 0.0
var _ember := 0.0


static func over(host: Control, unit: float) -> Control:
	var s: Control = load("res://scripts/ui/chest_show.gd").new()
	s.name = "ChestShow"
	s.u = unit
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(s)
	return s


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_turn += delta * (0.16 + power * 0.35)
	_flash = maxf(0.0, _flash - delta * 2.4)
	_ember -= delta
	if _ember <= 0.0:
		_ember = 0.16
		var x := randf_range(-150.0, 150.0) * u
		_sparks.append([heart + Vector2(x, 90.0 * u), Vector2(randf_range(-8, 8), randf_range(-55, -30)) * u, 0.0, randf_range(1.6, 2.6), randf_range(1.2, 2.4), SECOND[fame] if randf() < 0.35 else LIGHT[2], false])
	for s in _sparks:
		s[2] += delta
		s[0] += s[1] * delta
		if s[6]:
			s[1].y += 420.0 * u * delta
			s[1] *= 1.0 - 0.9 * delta
	_sparks = _sparks.filter(func(s): return s[2] < s[3])
	for r in _rings:
		r[0] += delta
	_rings = _rings.filter(func(r): return r[0] < 0.7)
	queue_redraw()


func _draw() -> void:
	var col: Color = LIGHT[fame]
	var far := size.length() * 0.62
	# two fans of rays turning against each other, fading outwards
	for fan in 2:
		var n: int = [12, 8][fan]
		var c: Color = col if fan == 0 else SECOND[fame]
		for i in n:
			var a := TAU * i / n + _turn * (1.0 if fan == 0 else -0.7)
			var w := (0.13 if fan == 0 else 0.07)
			var reach := far * (0.55 + 0.45 * power) * (1.0 if i % 2 == 0 else 0.8)
			var hot := Color(c, (0.5 if fan == 0 else 0.4) * power)
			var out := Color(c, 0.0)
			draw_polygon(PackedVector2Array([heart, heart + Vector2.from_angle(a - w) * reach, heart + Vector2.from_angle(a + w) * reach]), PackedColorArray([hot, out, out]))
	# the glow in the middle
	var hub := PackedVector2Array([heart])
	var shade := PackedColorArray([Color(col, 0.75 * power)])
	for i in 33:
		hub.append(heart + Vector2.from_angle(TAU * i / 32.0) * (110.0 + 90.0 * power) * u)
		shade.append(Color(col, 0.0))
	for i in 32:
		draw_polygon(PackedVector2Array([hub[0], hub[i + 1], hub[i + 2]]), PackedColorArray([shade[0], shade[1], shade[1]]))
	for r in _rings:
		var t: float = r[0] / 0.7
		draw_arc(heart, (30.0 + 260.0 * (1.0 - pow(1.0 - t, 3.0))) * u, 0, TAU, 72, Color(r[1], 0.8 * (1.0 - t)), maxf(1.0, 7.0 * (1.0 - t) * u), true)
	for s in _sparks:
		var t: float = s[2] / s[3]
		var fade := minf(1.0, t * 6.0) * (1.0 - t * t)
		var d: float = s[4] * u * (1.0 - 0.4 * t)
		draw_colored_polygon(Tg.diamond(s[0], maxf(0.6, d * 1.5)), Color(s[5], fade))
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.96, 0.84, minf(1.0, _flash) * 0.85))


## Sparks and a ring flying out of `at`
func burst(at: Vector2, n: int, f := -1, strong := 1.0) -> void:
	var k := fame if f < 0 else f
	for i in n:
		var v := Vector2.from_angle(randf() * TAU) * randf_range(90.0, 430.0) * strong
		v.y -= 110.0 * strong
		_sparks.append([at, v * u, 0.0, randf_range(0.55, 1.35), randf_range(1.8, 4.6), [LIGHT[k], SECOND[k], Color("fff6dc")][i % 3], true])


func ring(col: Color) -> void:
	_rings.append([0.0, col])


func flash() -> void:
	_flash = 1.0


func glow(to: float, time: float) -> void:
	create_tween().tween_property(self, "power", to, time).set_trans(Tween.TRANS_SINE)


# ---------- the chest ----------


## The chest in two parts, the lid and the box, so that it can open. `pic` = its picture, `sz` = its size
static func chest(pic: Texture2D, sz: Vector2) -> Control:
	var c := Control.new()
	c.name = "Chest"
	c.custom_minimum_size = sz
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.pivot_offset = Vector2(sz.x / 2.0, sz.y * 0.95)
	var cut := roundf(pic.get_height() * LID)
	for part in ["Box", "Lid"]:
		var a := AtlasTexture.new()
		a.atlas = pic
		a.region = Rect2(0, 0, pic.get_width(), cut) if part == "Lid" else Rect2(0, cut, pic.get_width(), pic.get_height() - cut)
		var t := TextureRect.new()
		t.name = part
		t.texture = a
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k := sz.y / pic.get_height()
		t.position = Vector2(0, 0.0 if part == "Lid" else cut * k)
		t.size = Vector2(sz.x, a.region.size.y * k)
		if part == "Lid":
			t.pivot_offset = Vector2(sz.x * 0.86, t.size.y)
		c.add_child(t)
	return c


## The chest falls in and stands breathing until it is tapped. Returns the loop, to be stopped by open()
func arrive(c: Control) -> Tween:
	c.modulate.a = 0.0
	c.scale = Vector2(1.5, 1.5)
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(c, "scale", Vector2(1.08, 0.86), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		Sfx.play("build", 0.5)
		burst(heart + Vector2(0, 70.0 * u), 14, 0, 0.5))
	tw.tween_property(c, "scale", Vector2(0.96, 1.05), 0.12)
	tw.tween_property(c, "scale", Vector2.ONE, 0.14)
	var idle := c.create_tween().set_loops()
	idle.tween_interval(0.8)
	idle.tween_property(c, "scale", Vector2(1.04, 1.04), 0.55).set_trans(Tween.TRANS_SINE)
	idle.tween_property(c, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE)
	idle.tween_property(c, "rotation", 0.035, 0.06)
	idle.tween_property(c, "rotation", -0.035, 0.09)
	idle.tween_property(c, "rotation", 0.0, 0.06)
	idle.pause()
	tw.finished.connect(idle.play)
	return idle


## Three jolts, each harder, while the light takes the best ruler's colour
func shake(c: Control, best: int) -> void:
	c.scale = Vector2.ONE
	for jolt in 3:
		if not is_instance_valid(c) or not is_inside_tree():
			return
		if jolt == 1:
			fame = best
		glow(0.35 + 0.2 * jolt, 0.18)
		Sfx.play("click", 0.5 + 0.15 * jolt, 0.05)
		burst(heart, 6 + 5 * jolt, fame, 0.55)
		var a := 0.035 + 0.03 * jolt
		var tw := c.create_tween()
		tw.tween_property(c, "scale", Vector2(1.05, 0.95), 0.05)
		for i in 3:
			tw.tween_property(c, "rotation", a if i % 2 == 0 else -a, 0.045)
		tw.tween_property(c, "rotation", 0.0, 0.045)
		tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.05)
		tw.tween_interval(0.16 - 0.04 * jolt + 0.05 * best)
		await tw.finished


## The lid flies up in the light, the box sinks away
func open(c: Control) -> void:
	var lid: Control = c.get_node("Lid")
	var box: Control = c.get_node("Box")
	Sfx.play("levelup", 0.8)
	flash()
	ring(LIGHT[fame])
	burst(heart, 46 + 22 * fame)
	glow(1.0, 0.12)
	var tw := c.create_tween().set_parallel()
	tw.tween_property(lid, "position:y", lid.position.y - 120.0 * u, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lid, "rotation", 0.75, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lid, "modulate:a", 0.0, 0.2).set_delay(0.24)
	tw.tween_property(box, "modulate:a", 0.0, 0.2).set_delay(0.28)
	tw.tween_property(c, "scale", Vector2(1.12, 1.12), 0.42)
	if fame == 3:
		tw.tween_callback(func():
			ring(SECOND[3])
			burst(heart, 40, 3, 1.25)).set_delay(0.2)
	await tw.finished


# ---------- the cards ----------


## The cards lie face down and turn over one by one, the best one last to shine. `fames` = each card's fame
func deal(cards: Array, fames: Array, after: Control) -> void:
	after.modulate.a = 0.0
	glow(0.55, 0.5)
	var backs := []
	for c in cards:
		c.pivot_offset = c.size / 2.0
		var b := Control.new()
		b.name = "Back"
		b.top_level = false
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.draw.connect(_back.bind(b))
		var host := Control.new() # a panel lays its children out inside its margins: the back hangs on a plain node
		host.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(host)
		host.add_child(b)
		backs.append(b)
		c.modulate.a = 0.0
	await get_tree().process_frame # the panels give the plain nodes their places
	for i in cards.size():
		if not is_instance_valid(cards[i]) or not is_inside_tree():
			return
		backs[i].position = -backs[i].get_parent().position
		backs[i].size = cards[i].size
		cards[i].scale = Vector2(0.2, 0.2)
	var tw := create_tween()
	for i in cards.size():
		tw.parallel().tween_property(cards[i], "modulate:a", 1.0, 0.12).set_delay(0.07 * i)
		tw.parallel().tween_property(cards[i], "scale", Vector2.ONE, 0.32).set_delay(0.07 * i).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	for i in cards.size():
		var c: Control = cards[i]
		var f: int = fames[i]
		if not is_instance_valid(c) or not is_inside_tree():
			return
		var t := c.create_tween()
		# a great ruler keeps you waiting a moment
		if f >= 2:
			t.tween_property(c, "scale", Vector2(1.08, 1.08), 0.28).set_trans(Tween.TRANS_SINE)
		t.tween_property(c, "scale:x", 0.0, 0.11).set_ease(Tween.EASE_IN)
		t.tween_callback(func():
			backs[i].get_parent().queue_free()
			var at: Vector2 = c.get_global_rect().get_center() - global_position
			burst(at, 14 + 18 * f, f, 0.6 + 0.2 * f)
			if f >= 2:
				ring(LIGHT[f])
				flash()
			Sfx.play("victory" if f == 3 else ("levelup" if f == 2 else "click"), 0.7))
		t.tween_property(c, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await t.finished
	if is_instance_valid(after):
		after.create_tween().tween_property(after, "modulate:a", 1.0, 0.2)


## The back of a card: turquoise, a gold line and the sun
func _back(b: Control) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	Tg.fame_back(b, r, 2, u)
	Tg.fame_frame(b, r, 2, u)
	var m := r.get_center()
	b.draw_circle(m, 15.0 * u, Tg.GOLD, true, -1.0, true)
	b.draw_circle(m, 12.0 * u, Tg.GOLD_HI, true, -1.0, true)
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12.0)
		Tg.poly(b, Tg.diamond(m + d * 22.0 * u, 3.0 * u), Tg.GOLD)
