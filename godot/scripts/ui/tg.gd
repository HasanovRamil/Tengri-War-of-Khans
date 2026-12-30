extends RefCounted
## The look of the game's screens (30 December 2026): the sky of Tengri, cut metal buttons, dark turquoise
## panels under a thin gold line, a red carpet for the rewards. The colours, the fonts and every shared part
## are here; a screen only places them. Sizes are in units (`u` = screen px per unit, a phone is 390 wide).
## Used through `const Tg := preload(…)`: no class_name, so a Windows pack update is enough (see ui/privacy.gd).

const GOLD_HI := Color("f7d179")
const GOLD := Color("e5ae48")
const GOLD_LOW := Color("c98528")
const TURQ_HI := Color("1f6e78")
const TURQ_LOW := Color("0f4350")
const CARPET := Color("7c2019")
const CARPET_DARK := Color("4a0f0c")
const PANEL := Color("0f3540")
const MENU := Color("0d2d36")
const TILE := Color("0a252d")
const TEXT := Color("f7eacb")
const INK := Color("2b1608")
const LIGHT_GOLD := Color("ffd98a")
const ONLINE := Color("b8ee8e")
const MUTED := Color("b9cfcb")
const LINE := Color("3b636a")
const RIM := Color("ebc470")
const RIM_LOW := Color("8f5718")
const NIGHT := Color("191510")
const VEIL := Color(0.024, 0.063, 0.071, 0.62)

const TITLE := "Piazzolla_600SemiBold"
const TITLE_BOLD := "Piazzolla_700Bold"
const BODY := "AlegreyaSans_500Medium"
const BOLD := "AlegreyaSans_700Bold"
const HEAVY := "AlegreyaSans_800ExtraBold"


# ---------- words ----------


## A label that keeps its size (the art does not grow with the text setting); shrunk until it fits `width`
static func label(text: String, size_px: float, color: Color, width: float, font := BOLD, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.set_meta("ts", true)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var f := UiKit.font(font)
	var fs := maxi(8, roundi(size_px))
	while fs > 8 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.size = Vector2(width, f.get_height(fs))
	return l


static func text_width(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


# ---------- shapes (called from a control's draw) ----------


## A filled shape with smooth edges (the compatibility renderer has no 2D anti-aliasing)
static func poly(ci: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	ci.draw_colored_polygon(pts, color)
	var ring := pts.duplicate()
	ring.append(pts[0])
	ci.draw_polyline(ring, color, 1.0, true)


static func diamond(c: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])


## A hexagonal button of cut metal: gold (the one main button of a screen) or turquoise in a bronze rim
static func bevel(ci: CanvasItem, r: Rect2, gold: bool, u: float) -> void:
	# not laid out yet
	if r.size.x < r.size.y * 0.8 or r.size.y < 8.0 * u:
		return
	var drop := (6.0 if r.size.y > 56.0 * u else 4.0) * u
	var w := r.size.x
	var h := r.size.y - drop
	var a := h * 0.256
	var t := maxf(4.0 * u, h * (0.105 if gold else 0.097))
	var ix := a + t * 0.55
	var sx := t * 1.5
	var o := PackedVector2Array([Vector2(a, 0), Vector2(w - a, 0), Vector2(w, h / 2), Vector2(w - a, h), Vector2(a, h), Vector2(0, h / 2)])
	var i := PackedVector2Array([Vector2(ix, t), Vector2(w - ix, t), Vector2(w - sx, h / 2), Vector2(w - ix, h - t), Vector2(ix, h - t), Vector2(sx, h / 2)])
	for k in 6:
		o[k] += r.position
		i[k] += r.position
	var under := PackedVector2Array()
	for p in o:
		under.append(p + Vector2(0, drop))
	poly(ci, under, Color("1b1009") if not gold else Color("4a2a0e"))
	poly(ci, o, RIM_LOW)
	var sides: Array = ["fff0bf", "c98c34", "7e4c15", "8f5718", "a66a20", "f3cf7c"] if gold else ["e4b766", "b27b37", "6b431a", "7a4c1d", "8d5a24", "c08b45"]
	for k in 6:
		var n := (k + 1) % 6
		poly(ci, PackedVector2Array([o[k], o[n], i[n], i[k]]), Color(sides[k]))
	# the face: turquoise fades down; gold has a line of light across its middle
	var top := Color("f7d98d") if gold else TURQ_HI
	var mid_a := Color("ebc062") if gold else TURQ_HI.lerp(TURQ_LOW, 0.5)
	var mid_b := Color("e2ac44") if gold else mid_a
	var low := GOLD_LOW if gold else TURQ_LOW
	ci.draw_polygon(PackedVector2Array([i[0], i[1], i[2], i[5]]), PackedColorArray([top, top, mid_a, mid_a]))
	ci.draw_polygon(PackedVector2Array([i[5], i[2], i[3], i[4]]), PackedColorArray([mid_b, mid_b, low, low]))


## The thin gold line on a panel's top edge, with the small roof in its middle; `y` is the panel's top
static func gold_line(ci: CanvasItem, w: float, y: float, u: float, notch_x := -1.0) -> void:
	if notch_x >= 0.0:
		poly(ci, PackedVector2Array([Vector2(notch_x - 19 * u, y - 1 * u), Vector2(notch_x, y - 8 * u), Vector2(notch_x + 19 * u, y - 1 * u)]), RIM)
	ci.draw_rect(Rect2(0, y - 1.0 * u, w, 3.0 * u), RIM)
	ci.draw_rect(Rect2(0, y + 1.6 * u, w, 2.6 * u), RIM_LOW)


## The red carpet of the rewards: the field, the gold border, the fringe on both sides
static func carpet(ci: CanvasItem, r: Rect2, u: float) -> void:
	var y := 4.0 * u
	while y < r.size.y - 2.0 * u:
		for x in [0.0, r.size.x - 11.0 * u]:
			ci.draw_rect(Rect2(r.position + Vector2(x, y - 1.2 * u), Vector2(11.0, 2.4) * u), Color("e9d9ae"))
		y += 5.6 * u
	ci.draw_rect(Rect2(r.position + Vector2(10 * u, 0), r.size - Vector2(20 * u, 0)), CARPET)
	ci.draw_rect(Rect2(r.position + Vector2(14.5, 4.5) * u, r.size - Vector2(29, 9) * u), Color("e0ae58"), false, 1.6 * u)


## A day of the chain: "today" is a cut gold stone with a glow, "taken" flat gold, "chest" turquoise, "later" dark
static func day_stone(ci: CanvasItem, c: Vector2, kind: String, u: float) -> void:
	match kind:
		"today":
			for k in 7:
				poly(ci, diamond(c, (34.0 - k * 1.5) * u), Color(0.95, 0.69, 0.29, 0.075))
			var a := diamond(c, 25 * u)
			var b := diamond(c, 19 * u)
			for k in 4:
				poly(ci, PackedVector2Array([a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]]), Color(["ebc062", "8f5718", "b97a28", "fff0bf"][k]))
			ci.draw_polygon(b, PackedColorArray([Color("f7d98d"), GOLD, Color("d29433"), GOLD]))
		"taken":
			poly(ci, diamond(c, 20 * u), Color("d9a24a"))
			poly(ci, diamond(c, 17.5 * u), GOLD_LOW)
		"chest":
			poly(ci, diamond(c, 25 * u), RIM)
			poly(ci, diamond(c, 21.5 * u), Color("12505a"))
		_:
			poly(ci, diamond(c, 20 * u), Color("d9a24a"))
			poly(ci, diamond(c, 18 * u), CARPET_DARK)


# ---------- parts ----------


## A control drawn by `cb(control)`, drawn again when its size changes
static func canvas(parent: Node, r: Rect2, cb: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = r.position
	c.size = r.size
	c.draw.connect(func(): cb.call(c))
	parent.add_child(c)
	return c


static func icon(parent: Node, pic: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = UiKit.art(pic)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = r.position
	t.size = r.size
	parent.add_child(t)
	return t


## A tap area with nothing drawn; what is put in it gets darker while it is pressed
static func tap(parent: Node, r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = r.position
	b.size = r.size
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func(): b.modulate = Color(1.08, 1.07, 1.04))
	b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
	b.button_down.connect(func(): b.modulate = Color(0.84, 0.82, 0.8))
	b.button_up.connect(func(): b.modulate = Color.WHITE)
	if parent != null:
		parent.add_child(b)
	return b


## A metal button without its words: the screen puts the icon and the title in it
static func metal(parent: Node, r: Rect2, gold: bool, u: float, cb: Callable) -> Button:
	var b := tap(parent, r, cb)
	canvas(b, Rect2(Vector2.ZERO, r.size), func(c: Control): bevel(c, Rect2(Vector2.ZERO, c.size), gold, u))
	return b


## The switch of the settings: a pill with a round knob
static func switch(parent: Node, r: Rect2, on: bool, u: float, cb: Callable) -> Button:
	var b := tap(parent, r, cb)
	canvas(b, Rect2(Vector2.ZERO, r.size), func(c: Control):
		var sb := UiKit.pill(GOLD_LOW if on else TILE, roundi(15 * u), Color("a9c6c4"))
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		var h := 30.0 * u
		c.draw_style_box(sb, Rect2(0, (c.size.y - h) / 2.0, c.size.x, h))
		c.draw_circle(Vector2(c.size.x - 15 * u if on else 15 * u, c.size.y / 2.0), 11 * u, TEXT, true, -1.0, true))
	return b


# ---------- a page (every screen but the game and the home screen) ----------


## The units of a page: a phone is 390 wide; a tablet has the same column in its middle; a PC window is 620 high
static func unit(vs: Vector2) -> float:
	return vs.y / 620.0 if is_wide(vs) else minf(vs.x / 390.0, vs.y / 640.0)


static func is_wide(vs: Vector2) -> bool:
	return vs.x > vs.y * 1.15


## The fame of a ruler behind his picture: Standart plain, Nadir soft rays, Epik deep rays and a gold ring,
## Əfsanəvi the red carpet with the sun. `r` = where the picture stands, its corners cut by `cut`
static func fame_back(ci: CanvasItem, r: Rect2, fame: int, u: float, cut := 0.0) -> void:
	var ground := cut_rect(r, cut)
	ci.draw_colored_polygon(ground, [Color("17525b"), Color("1f626a"), Color("14323f"), CARPET][clampi(fame, 0, 3)])
	if fame <= 0:
		return
	var m := r.get_center() - Vector2(0, r.size.y * 0.03)
	var n: int = [0, 14, 18, 20][fame]
	var far := r.size.length()
	var col: Color = [Color.WHITE, Color("2c7780", 0.55), Color("1f6e78", 0.75), Color("c98528", 0.5)][fame]
	for i in n:
		var a := TAU * i / n
		var d := PI / n * 0.48
		var ray := PackedVector2Array([m, m + Vector2.from_angle(a - d) * far, m + Vector2.from_angle(a + d) * far])
		for part in Geometry2D.intersect_polygons(ray, ground):
			if part.size() > 2:
				ci.draw_colored_polygon(part, col)
	var big := minf(r.size.x, r.size.y)
	if fame == 2:
		ci.draw_arc(m, big * 0.34, 0, TAU, 48, Color(RIM, 0.8), maxf(1.0, 1.6 * u), true)
		ci.draw_arc(m, big * 0.375, 0, TAU, 48, Color(RIM, 0.55), maxf(1.0, 0.8 * u), true)
	elif fame == 3:
		ci.draw_circle(m, big * 0.36, GOLD, true, -1.0, true)
		ci.draw_circle(m, big * 0.325, GOLD_HI, true, -1.0, true)


## The fame round a ruler's card or picture: a thin line, silver, gold with turquoise stones, gold with the
## crown and red stones
static func fame_frame(ci: CanvasItem, r: Rect2, fame: int, u: float, cut := 0.0) -> void:
	if fame <= 0:
		var line := cut_rect(r.grow(-0.7 * u), cut)
		line.append(line[0])
		ci.draw_polyline(line, Color("2c5e68"), 1.4 * u, true)
		return
	var t: float = [0.0, 3.0, 3.8, 4.6][fame] * u
	var o := cut_rect(r, cut)
	var i := cut_rect(r.grow(-t), maxf(0.0, cut - t * 0.58))
	var c: Array = [[], ["edf3f2", "a9bdbe", "5f7678"], ["fff0bf", "d99a3a", "7e4c15"], ["fff0bf", "e5ae48", "8f5718"]][fame]
	for k in o.size():
		var q := (k + 1) % o.size()
		var out := (o[q] - o[k]).orthogonal()
		# light falls from the top left
		var way := out.normalized().dot(Vector2(-0.6, -0.8)) if out.length() > 0.01 else 0.0
		var shade: String = c[0] if way > 0.55 else (c[2] if way < -0.55 else c[1])
		if (o[q] - o[k]).length() > 0.01:
			poly(ci, PackedVector2Array([o[k], o[q], i[q], i[k]]), Color(shade))
	var stone := func(at: Vector2, s: float, col: Color):
		poly(ci, diamond(at, s + 1.3 * u), Color("7e4c15"))
		poly(ci, diamond(at, s), col)
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.5, -s * 0.5), at, at + Vector2(-s * 0.5, -s * 0.5)]), Color(1, 1, 1, 0.45))
	var top := Vector2(r.get_center().x, r.position.y + t * 0.5)
	if fame == 2:
		var col := Color("3fa7a8")
		stone.call(top, 4.0 * u, col)
		stone.call(Vector2(r.position.x + t * 0.5, r.position.y + r.size.y * 0.42), 4.0 * u, col)
		stone.call(Vector2(r.end.x - t * 0.5, r.position.y + r.size.y * 0.42), 4.0 * u, col)
	elif fame == 3:
		var red := Color("c2352a")
		for x in [r.position.x + t * 0.5, r.end.x - t * 0.5]:
			stone.call(Vector2(x, r.end.y - t * 0.5), 3.6 * u, red)
		# the crown on the upper edge
		var w := 13.0 * u
		var y := top.y + 6.0 * u
		var crown := PackedVector2Array([Vector2(-1, -0.95), Vector2(-0.5, -0.45), Vector2(0, -1.35), Vector2(0.5, -0.45), Vector2(1, -0.95), Vector2(0.84, 0.3), Vector2(-0.84, 0.3)])
		var big := PackedVector2Array()
		var small := PackedVector2Array()
		for p in crown:
			big.append(Vector2(top.x, y) + p * w)
			small.append(Vector2(top.x, y - 1.4 * u) + p * (w - 2.4 * u))
		poly(ci, big, Color("7e4c15"))
		poly(ci, small, GOLD_HI)
		poly(ci, diamond(Vector2(top.x, y - 2.0 * u), 2.6 * u), red)


## A rectangle with its corners cut
static func cut_rect(r: Rect2, c: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	if c <= 0.0:
		return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	return PackedVector2Array([a + Vector2(c, 0), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), Vector2(a.x, a.y + c)])


## A picture's plate (a PanelContainer or a Button) gets the fame behind the picture and round it.
## Call it after the picture is in the plate, so the frame lies over it
static func fame_plate(plate: Control, fame: int, u: float, mine := true) -> void:
	plate.draw.connect(func(): fame_back(plate, Rect2(Vector2.ZERO, plate.size), fame, u))
	var e := Control.new()
	e.name = "Fame"
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not mine:
		e.modulate = Color(0.6, 0.62, 0.64)
	e.draw.connect(func(): fame_frame(e, Rect2(-e.position, plate.size), fame, u))
	plate.resized.connect(e.queue_redraw)
	plate.add_child(e)


## The camp under the sky, its ground on the strip's lower edge, darker at the top for the title
static func scene_strip(strip: Control, vs: Vector2, bh: float, u: float, wide: bool, tall := false) -> void:
	var tex := UiKit.art("tg_scene_pc")
	if tex != null:
		var k := maxf(maxf(vs.x / 985.0, bh / 380.0), (0.62 if wide else 0.785) * u)
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.size = Vector2(985.0, 985.0 * tex.get_height() / tex.get_width()) * k
		pic.position = Vector2((vs.x - pic.size.x) / 2.0, bh - 386.0 * k)
		strip.add_child(pic)
	canvas(strip, Rect2(0, 0, vs.x, bh), func(c: Control):
		var a := Color("123840", 0.85)
		var z := Color("123840", 0.5 if wide and not tall else 0.0)
		var h := bh if wide and not tall else 70.0 * u
		c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(c.size.x, 0), Vector2(c.size.x, h), Vector2(0, h)]), PackedColorArray([a, a, z, z])))


## A page: the camp under the sky with "‹", the title and the Qut pill; a row of tabs; the scrolled body; the four
## sections at the bottom. opts: page (the key the scroll place is kept by), tabs [[id, name], …], tab, on_tab,
## section (which of the four is this page, -1 = none), qut (true), band (a taller scene, in units). Returns body, u, wide, column (its Rect2)
static func page(root: Control, title: String, back: Callable, opts := {}) -> Dictionary:
	var keep := UiKit._scroll_of(root, str(opts.get("page", title)))
	UiKit.clear(root)
	root.set_meta("full_width", true)
	var vs := root.size if root.size.x > 0.0 and root.size.y > 0.0 else root.get_viewport_rect().size
	var u := unit(vs)
	var wide := is_wide(vs)
	var cw := minf(vs.x, (880.0 if wide else 390.0) * u)
	var x0 := (vs.x - cw) / 2.0
	var ground := ColorRect.new()
	ground.color = TILE
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ground)
	# the scene in its strip
	var tall := float(opts.get("band", 0.0))
	var bh := (tall if tall > 0.0 else 92.0 if wide else 130.0) * u
	var strip := Control.new()
	strip.name = "Backdrop"
	strip.clip_contents = true
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.size = Vector2(vs.x, bh)
	root.add_child(strip)
	scene_strip(strip, vs, bh, u, wide, tall > 0.0)
	canvas(root, Rect2(0, bh, vs.x, 8.0 * u), func(c: Control): gold_line(c, c.size.x, 0.0, u))
	# "‹", the title, the pill
	var tx := x0 + 16.0 * u
	if back.is_valid():
		var b := tap(root, Rect2(x0 + 6.0 * u, 10.0 * u, 44.0 * u, 44.0 * u), back)
		b.name = "Back"
		b.tooltip_text = I18n.t("Geri")
		canvas(b, Rect2(Vector2.ZERO, b.size), func(c: Control):
			c.draw_polyline(PackedVector2Array([Vector2(27, 12) * u, Vector2(17, 22) * u, Vector2(27, 32) * u]), TEXT, 3.6 * u, true))
		tx = x0 + 54.0 * u
	var right := x0 + cw - 12.0 * u
	if opts.get("qut", true):
		right = qut_pill(root, right, 32.0 * u, u, root.scene_file_path.get_file().get_basename()) - 10.0 * u
	var t := label(title, 30.0 * u, TEXT, right - tx, TITLE)
	t.name = "Title"
	t.position = Vector2(tx, 31.0 * u - t.size.y / 2.0)
	root.add_child(t)
	var top := bh + 4.0 * u
	# the tabs
	var tabs: Array = opts.get("tabs", [])
	if not tabs.is_empty():
		var row := tab_row(tabs, String(opts.get("tab", "")), opts.get("on_tab", Callable()), cw, u)
		row.position = Vector2(x0, top)
		root.add_child(row)
		top += 45.0 * u
	# the sections
	var bottom := vs.y
	if opts.get("bar", true):
		var bar_h := (66.0 if wide else 84.0) * u
		bottom = vs.y - bar_h
		sections(root, vs, u, bar_h, int(opts.get("section", -1)))
	# the body
	var sc := ScrollContainer.new()
	sc.name = "PageScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 12
	sc.position = Vector2(x0, top)
	sc.size = Vector2(cw, bottom - top - 2.0 * u)
	root.add_child(sc)
	root.move_child(sc, strip.get_index() + 1)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, roundi(16.0 * u))
	m.add_theme_constant_override("margin_top", roundi(8.0 * u))
	m.add_theme_constant_override("margin_bottom", roundi(16.0 * u))
	sc.add_child(m)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_theme_constant_override("separation", roundi(8.0 * u))
	m.add_child(body)
	if keep > 0:
		UiKit._restore_scroll(sc, keep)
	return {"body": body, "u": u, "wide": wide, "column": Rect2(x0, top, cw, bottom - top)}


## The Qut of the account in a dark pill with a gold plus; a tap opens the store. Gives its left edge
static func qut_pill(root: Control, right: float, cy: float, u: float, here: String) -> float:
	var qut := int(Store.wallet.get("qut", 0))
	var text := "…" if Store.wallet.is_empty() else Yurt.short_num(qut)
	if not Net.logged_in():
		text = I18n.t("Daxil ol")
	var l := label(text, 18.0 * u, TEXT, 96.0 * u, HEAVY)
	l.name = "Balance"
	var w := text_width(l) + 45.0 * u
	var b := tap(root, Rect2(right - w, cy - 22.0 * u, w, 44.0 * u), func():
		StoreScreen.return_to_scene = here
		if here == "store":
			StoreScreen.return_to_scene = "home"
			StoreScreen.tab = "qut"
		App.go("store" if Net.logged_in() or here != "store" else "account"))
	b.name = "QutPill"
	b.tooltip_text = I18n.t("Mağaza") + ("" if Store.wallet.is_empty() else " · %s Qut" % StoreScreen._num(qut))
	canvas(b, Rect2(0, 4.0 * u, w, 36.0 * u), func(c: Control):
		var sb := UiKit.pill(Color("14323a"), roundi(18 * u), Color("c99a4a"))
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		c.draw_style_box(sb, Rect2(Vector2.ZERO, c.size))
		var p := Vector2(c.size.x - 18.0 * u, c.size.y / 2.0)
		c.draw_circle(p, 11.0 * u, GOLD, true, -1.0, true)
		c.draw_rect(Rect2(p - Vector2(5.5, 1.6) * u, Vector2(11.0, 3.2) * u), INK)
		c.draw_rect(Rect2(p - Vector2(1.6, 5.5) * u, Vector2(3.2, 11.0) * u), INK))
	l.position = Vector2(11.0 * u, 22.0 * u - l.size.y / 2.0)
	b.add_child(l)
	if Store.wallet.is_empty() and Net.logged_in():
		Store.load_wallet()
	return right - w


const SECTIONS := [["Store", "Mağaza", "tg_i_chest", "store"], ["Collection", "Kolleksiya", "tg_i_helmet", "collection"],
	["Leaderboard", "Liderlik", "tg_i_trophy", "leaderboard"], ["Academy", "Akademiya", "tg_i_book", "academy"]]


## The dark bar at the bottom with the four sections; the small roof of its gold line stands over the open one
static func sections(root: Control, vs: Vector2, u: float, h: float, active := -1) -> void:
	var w := minf(vs.x, (374.0 if vs.x < vs.y * 1.15 else 560.0) * u)
	var x := (vs.x - w) / 2.0
	var top := vs.y - h
	var cw := w / SECTIONS.size()
	canvas(root, Rect2(0, top, vs.x, h), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), MENU)
		gold_line(c, c.size.x, 0.0, u, x + (w / 2.0 if active < 0 else cw * (active + 0.5))))
	var small := h < 80.0 * u
	for i in SECTIONS.size():
		var s: Array = SECTIONS[i]
		var b := tap(root, Rect2(x + cw * i, top + 4.0 * u, cw, h - 10.0 * u), func():
			if i == active:
				return
			match String(s[3]):
				"store":
					StoreScreen.return_to_scene = "home"
					StoreScreen.tab = "chests"
				"collection":
					CollectionScreen.return_to_scene = "home"
				"leaderboard":
					LeaderboardScreen.return_to_scene = "home"
			App.go(s[3]))
		b.name = s[0]
		b.tooltip_text = I18n.t(s[1])
		var ic := (26.0 if small else 34.0) * u
		icon(b, s[2], Rect2((cw - ic) / 2.0, (3.0 if small else 6.0) * u, ic, ic))
		var l := label(I18n.t(s[1]), (14.0 if small else 16.0) * u, LIGHT_GOLD if i == active else TEXT, cw - 4.0 * u, BOLD, HORIZONTAL_ALIGNMENT_CENTER)
		l.position = Vector2(2.0 * u, (41.0 if small else 53.0) * u - l.size.y / 2.0)
		b.add_child(l)


## The tabs under the title: the open one in light gold with a gold line under it
static func tab_row(items: Array, chosen: String, cb: Callable, w: float, u: float) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Tabs"
	h.add_theme_constant_override("separation", 0)
	h.size = Vector2(w, 45.0 * u)
	for it in items:
		h.add_child(_tab(it, String(it[0]) == chosen, cb, w / items.size(), 45.0 * u, u, MENU, PANEL, "Tab_"))
	return h


## Choices beside each other inside a page (a filter)
static func pills(items: Array, chosen: String, cb: Callable, u: float, prefix := "Tab_") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(5.0 * u))
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		h.add_child(_tab(it, String(it[0]) == chosen, cb, 0.0, 44.0 * u, u, PANEL, Color("1f626a"), prefix))
	return h


static func _tab(it: Array, on: bool, cb: Callable, w: float, h: float, u: float, off_bg: Color, on_bg: Color, prefix: String) -> Button:
	var b := Button.new()
	b.name = prefix + String(it[0])
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta("ts", true)
	b.text = I18n.t(it[1])
	var f := UiKit.font(HEAVY if on else BOLD)
	var fs := roundi(17.0 * u)
	if w > 0.0:
		while fs > 8 and f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 8.0 * u:
			fs -= 1
	else:
		fs = roundi(16.0 * u)
		b.clip_text = true
		b.size_flags_stretch_ratio = maxf(3.0, f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / u + 14.0)
	b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", fs)
	b.custom_minimum_size = Vector2(w, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := (LIGHT_GOLD if w > 0.0 else TEXT) if on else MUTED
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, col)
	b.add_theme_constant_override("outline_size", 0)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = on_bg if on else off_bg
		if on:
			sb.border_width_bottom = roundi(4.0 * u)
			sb.border_color = RIM
		sb.content_margin_bottom = 0.0
		sb.content_margin_top = 0.0
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(func(): cb.call(String(it[0])))
	return b


## A metal button for a container: its words are the button's own text, `pic` an icon before them
static func button(text: String, cb: Callable, gold: bool, u: float, h := 48.0, enabled := true, pic := "", size_px := 0.0) -> Button:
	var b := Button.new()
	b.set_meta("ts", true)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.text = text
	b.disabled = not enabled
	var drop := 6.0 if h > 56.0 else 4.0
	var side := (h - drop) * 0.256 + 6.0
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = side * u
		e.content_margin_right = side * u
		e.content_margin_bottom = drop * u
		b.add_theme_stylebox_override(st, e)
	b.add_theme_font_override("font", UiKit.font(TITLE))
	b.add_theme_font_size_override("font_size", roundi((size_px if size_px > 0.0 else h * 0.4) * u))
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, INK if gold else TEXT)
	b.add_theme_constant_override("outline_size", 0)
	b.custom_minimum_size = Vector2(0, h * u)
	var ic := UiKit.art(pic) if pic != "" else null
	if ic != null:
		# the icon stands right before the words, the two together in the middle
		b.set_meta("icon", 24.0 * u)
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			(b.get_theme_stylebox(st) as StyleBoxEmpty).content_margin_left += 24.0 * u
	var under := Control.new()
	under.show_behind_parent = true
	under.set_anchors_preset(Control.PRESET_FULL_RECT)
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	under.draw.connect(func():
		bevel(under, Rect2(Vector2.ZERO, under.size), gold, u)
		if ic != null:
			var tw := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			var x := (under.size.x + 24.0 * u - tw) / 2.0 - 24.0 * u
			under.draw_texture_rect(ic, Rect2(x, (under.size.y - drop * u - 18.0 * u) / 2.0, 18.0 * u, 18.0 * u), false))
	b.add_child(under)
	if not enabled:
		b.modulate = Color(1, 1, 1, 0.5)
	else:
		b.mouse_entered.connect(func(): b.modulate = Color(1.08, 1.07, 1.04))
		b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
		b.button_down.connect(func(): b.modulate = Color(0.84, 0.82, 0.8))
		b.button_up.connect(func(): b.modulate = Color.WHITE)
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


## Words in a container; wrap: they break into lines at the container's width
static func words(text: String, size_px: float, color: Color, wrap := false, font := BOLD, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	# running text follows the player's text size; one-line words keep theirs
	if not wrap:
		l.set_meta("ts", true)
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	var fs := maxi(8, roundi(size_px))
	l.add_theme_font_override("font", tight(font, fs))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("line_spacing", 0)
	return l


static var _tight := {}


## A font with its own line height at a size: the fallback fonts (symbols, Chinese…) are much taller and pushed
## the lines of a text apart
static func tight(font: String, fs: int) -> Font:
	var key := "%s_%d_%s" % [font, fs, I18n.lang]
	if not _tight.has(key):
		var f := UiKit.font(font)
		var v := FontVariation.new()
		v.base_font = f
		v.set_spacing(TextServer.SPACING_TOP, mini(0, roundi(fs * 0.92 - f.get_ascent(fs))))
		v.set_spacing(TextServer.SPACING_BOTTOM, mini(0, roundi(fs * 0.3 - f.get_descent(fs))))
		_tight[key] = v
	return _tight[key]


## A flat plate for a container
static func plate(color: Color, pad: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## The red carpet as a container
static func carpet_box(u: float, pad := Vector2(22, 13)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = pad.x * u
	sb.content_margin_right = pad.x * u
	sb.content_margin_top = pad.y * u
	sb.content_margin_bottom = pad.y * u
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.draw.connect(func(): carpet(p, Rect2(Vector2.ZERO, p.size), u))
	return p


## The fame of a ruler in flames: Standart 1, Nadir 2, Epik 3, Əfsanəvi 4
static func flames(n: int, u: float, size_px := 18.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Flames"
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 0)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in n:
		var t := TextureRect.new()
		t.texture = UiKit.art("tg_i_flame")
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		t.custom_minimum_size = Vector2(size_px, size_px) * u
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(t)
	return h


# ---------- the daily chain ----------


## Where the account's 7-day chain stands: done (days taken in this round), today, claimed
static func chain_state() -> Dictionary:
	# the server sends the chain as "streak" (count, claimedToday, next, gift); this read an old "daily"
	# field that no longer comes, so the home screen always said day 0/7 and +10 while the store said day 4
	var st_raw = Store.wallet.get("streak") if Net.logged_in() else null
	var st: Dictionary = st_raw if st_raw is Dictionary else {}
	var count := int(st.get("count", 0))
	var claimed := bool(st.get("claimedToday", false))
	# a broken chain starts again at 1
	var done := 0
	if claimed:
		done = posmod(count - 1, 7) + 1 if count > 0 else 0
	elif int(st.get("next", 1)) > 1:
		done = posmod(count, 7)
	return {"st": st, "done": done, "claimed": claimed, "today": clampi(done if claimed else done + 1, 1, 7)}


## The seven stones on their line, `at` = the first one's centre
static func chain(parent: Node, at: Vector2, w: float, u: float) -> void:
	var s := chain_state()
	var kind_of := func(day: int) -> String:
		if day == s.today and not s.claimed:
			return "today"
		if day <= s.done:
			return "taken"
		return "chest" if day == 7 else "later"
	var xs := [0.0, 49.0, 91.6, 134.2, 176.8, 219.4, 265.0]
	var pos := func(day: int) -> Vector2: return Vector2(34.0 * u + xs[day - 1] / 265.0 * w, 34.0 * u)
	canvas(parent, Rect2(at - Vector2(34, 34) * u, Vector2(w + 68.0 * u, 68.0 * u)), func(c: Control):
		c.draw_line(pos.call(1), pos.call(7), Color("d9a24a"), 2.0 * u)
		for day in range(1, 8):
			if day != s.today:
				day_stone(c, pos.call(day), kind_of.call(day), u)
		day_stone(c, pos.call(s.today), kind_of.call(s.today), u))
	for day in range(1, 8):
		var p: Vector2 = at - Vector2(34, 34) * u + pos.call(day)
		if day == 7:
			icon(parent, "tg_i_chest", Rect2(p - Vector2(12.5, 12.5) * u, Vector2(25, 25) * u))
			continue
		var l := label(str(day), 18.0 * u, INK if kind_of.call(day) != "later" else TEXT, 30.0 * u, HEAVY, HORIZONTAL_ALIGNMENT_CENTER)
		l.position = p - l.size / 2.0
		parent.add_child(l)


# ---------- windows ----------


## The veil under a window; a tap on it closes the window when `easy`
static func veil(host: Control, easy := true) -> ColorRect:
	var cover := ColorRect.new()
	cover.color = VEIL
	cover.size = host.get_viewport_rect().size
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	if easy:
		cover.gui_input.connect(func(e: InputEvent):
			if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
				cover.queue_free())
	host.add_child(cover)
	return cover


## A window in the middle: a panel under the gold line, as tall as what is put in the returned column
static func window(cover: Control, u: float, w := 350.0) -> VBoxContainer:
	var center := CenterContainer.new()
	center.size = cover.get_viewport_rect().size
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(center)
	var p := plate(PANEL, Vector2(20, 22) * u)
	p.name = "Panel"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(func(_e: InputEvent): p.accept_event())
	p.custom_minimum_size.x = minf(w * u, center.size.x - 16.0 * u)
	p.draw.connect(func(): gold_line(p, p.size.x, 0.0, u, p.size.x / 2.0))
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(10.0 * u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	return v


## A panel that rises from the bottom with its title and "✕"; what does not fit is scrolled. Returns the column
static func sheet(cover: Control, title: String, u: float, w := 390.0) -> VBoxContainer:
	var vs := cover.get_viewport_rect().size
	var pw := minf(vs.x, w * u)
	var p := Control.new()
	p.name = "Panel"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.gui_input.connect(func(_e: InputEvent): p.accept_event())
	cover.add_child(p)
	canvas(p, Rect2(0, 0, pw, vs.y), func(c: Control):
		c.draw_rect(Rect2(Vector2.ZERO, c.size), PANEL)
		gold_line(c, c.size.x, 0.0, u, c.size.x / 2.0))
	var t := label(title, 28.0 * u, TEXT, pw - 90.0 * u, TITLE_BOLD)
	t.position = Vector2(20.0 * u, 42.0 * u - t.size.y / 2.0)
	p.add_child(t)
	var x := close_x(p, Vector2(pw - 54.0 * u, 20.0 * u), u, func(): cover.queue_free())
	x.name = "Close"
	x.add_to_group(UiKit.BACK_CLOSES)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.position = Vector2(20.0 * u, 70.0 * u)
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = pw - 40.0 * u
	v.add_theme_constant_override("separation", roundi(8.0 * u))
	sc.add_child(v)
	var fit := func():
		if not is_instance_valid(p):
			return
		var h := minf(v.get_combined_minimum_size().y + 90.0 * u, vs.y - 24.0 * u)
		p.size = Vector2(pw, h)
		p.position = Vector2((vs.x - pw) / 2.0, vs.y - h)
		sc.size = Vector2(pw - 40.0 * u, h - 86.0 * u)
	v.minimum_size_changed.connect(func(): fit.call_deferred())
	fit.call_deferred()
	return v


static func close_x(parent: Node, at: Vector2, u: float, cb: Callable) -> Button:
	var b := tap(parent, Rect2(at, Vector2(44, 44) * u), cb)
	b.tooltip_text = I18n.t("Bağla")
	canvas(b, Rect2(Vector2.ZERO, b.size), func(c: Control):
		var a := Vector2(14.0, 14.0) * u
		var z := Vector2(30.0, 30.0) * u
		c.draw_line(a, z, TEXT, 3.2 * u, true)
		c.draw_line(Vector2(z.x, a.y), Vector2(a.x, z.y), TEXT, 3.2 * u, true))
	return b


## A line to type in
static func field(u: float, hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.set_meta("ts", true)
	e.placeholder_text = hint
	e.custom_minimum_size = Vector2(0, 46.0 * u)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.virtual_keyboard_enabled = true
	e.set("virtual_keyboard_show_on_focus", true)
	e.add_theme_font_override("font", UiKit.font(BOLD))
	e.add_theme_font_size_override("font_size", roundi(17.0 * u))
	e.add_theme_color_override("font_color", TEXT)
	e.add_theme_color_override("font_placeholder_color", Color(MUTED, 0.75))
	for st in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = TILE
		sb.border_color = RIM if st == "focus" else Color("a9c6c4")
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		sb.content_margin_left = 12.0 * u
		sb.content_margin_right = 12.0 * u
		e.add_theme_stylebox_override(st, sb)
	clip_ready(e, u)
	_web_prompt(e)
	return e


## A phone's browser gives the game no keyboard of its own: the browser's box asks for the words (pasting works there)
static func _web_prompt(e: LineEdit) -> void:
	if not (OS.has_feature("web") and DisplayServer.is_touchscreen_available()):
		return
	e.set_meta("_last_prompt", 0)
	e.gui_input.connect(func(ev: InputEvent):
		var tapped: bool = (ev is InputEventScreenTouch and ev.pressed) or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT)
		var now := Time.get_ticks_msec()
		if not tapped or now - int(e.get_meta("_last_prompt", 0)) < 450:
			return
		e.set_meta("_last_prompt", now)
		var res = JavaScriptBridge.eval("window.prompt(%s, %s)" % [JSON.stringify(e.placeholder_text), JSON.stringify("" if e.secret else e.text)])
		if res != null:
			e.text = str(res)
			e.text_changed.emit(e.text))


# ---------- copy and paste ----------


## What the clipboard holds, given to cb(text). A browser hands it over only later, after its own question
static func clip_get(cb: Callable) -> void:
	if not OS.has_feature("web"):
		cb.call(DisplayServer.clipboard_get())
		return
	var nav = JavaScriptBridge.get_interface("navigator")
	if nav == null or nav.clipboard == null:
		cb.call(DisplayServer.clipboard_get())
		return
	_web_clip = JavaScriptBridge.create_callback(func(args): cb.call(str(args[0]) if args.size() > 0 else ""))
	nav.clipboard.readText().then(_web_clip)


## (kept while the browser answers)
static var _web_clip = null


## Pastes into a field. `pick` (a pattern) takes only the code out of a whole copied message
static func paste_into(e: Control, pick := "") -> void:
	clip_get(func(got: String):
		if not is_instance_valid(e) or got == "" or not e.get("editable"):
			return
		if e is TextEdit:
			e.insert_text_at_caret(got)
			return
		var line := " ".join(got.replace("\r", "").split("\n", false)).strip_edges()
		if pick != "":
			var found := RegEx.create_from_string(pick).search(line)
			if found != null:
				line = found.get_string()
			e.text = ""
		elif e.has_selection():
			e.delete_text(e.get_selection_from_column(), e.get_selection_to_column())
			e.deselect()
		e.insert_text_at_caret(line)
		e.text_changed.emit(e.text))


static func copy_from(e: Control, cut := false) -> void:
	var some: bool = e.has_selection()
	var text: String = e.get_selected_text() if some else e.text
	if text == "":
		return
	DisplayServer.clipboard_set(text)
	if not cut:
		return
	if e is TextEdit:
		if some:
			e.delete_selection()
		else:
			e.text = ""
			e.text_changed.emit()
		return
	if some:
		e.delete_text(e.get_selection_from_column(), e.get_selection_to_column())
		e.deselect()
	else:
		e.text = ""
	e.text_changed.emit(e.text)


const HOLD_SECONDS := 0.45


## A field answers a long press (a phone) or a right click (a computer) with «Yapışdır · Kopyala · Kəs».
## Godot's own menu came only on a right click, so on a phone nothing could be pasted
static func clip_ready(e: Control, u: float) -> void:
	e.set("context_menu_enabled", false)
	var held := {"n": 0, "at": Vector2.ZERO}
	e.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
			e.grab_focus()
			clip_menu(e, ev.global_position, u)
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			held.n += 1
			if not ev.pressed:
				return
			held.at = ev.global_position
			var mine: int = held.n
			e.get_tree().create_timer(HOLD_SECONDS).timeout.connect(func():
				if is_instance_valid(e) and held.n == mine:
					clip_menu(e, held.at, u))
		elif ev is InputEventMouseMotion and (ev.global_position - held.at).length() > 10.0 * u:
			held.n += 1)


static func clip_menu(e: Control, at: Vector2, u: float) -> Control:
	var layer := CanvasLayer.new()
	layer.name = "ClipMenu"
	layer.layer = 110
	e.get_tree().root.add_child(layer)
	var cover := Control.new()
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(cover)
	var close := func():
		if is_instance_valid(layer):
			layer.queue_free()
	cover.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			close.call())
	e.tree_exiting.connect(close, CONNECT_ONE_SHOT)
	var p := plate(PANEL, Vector2(3, 5) * u)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.draw.connect(func(): gold_line(p, p.size.x, 0.0, u))
	cover.add_child(p)
	var h := row(u, 0.0)
	p.add_child(h)
	var items := [["Paste", "Yapışdır", func(): paste_into(e, str(e.get_meta("paste_pick", "")))]]
	# a hidden password is not copied
	if e.get("text") != "" and e.get("secret") != true:
		items.append(["Copy", "Kopyala", func(): copy_from(e)])
		items.append(["Cut", "Kəs", func(): copy_from(e, true)])
	for it in items:
		var b := flat(I18n.t(it[1]), "", func():
			it[2].call()
			close.call(), u)
		b.name = it[0]
		h.add_child(b)
	var sz := p.get_combined_minimum_size()
	var vs := e.get_viewport_rect().size
	p.size = sz
	p.position = Vector2(clampf(at.x - sz.x / 2.0, 6.0 * u, maxf(6.0 * u, vs.x - sz.x - 6.0 * u)), at.y - sz.y - 22.0 * u)
	if p.position.y < 6.0 * u:
		p.position.y = at.y + 26.0 * u
	return p


## The paste sign at the right end of an empty field (codes, coupons): one tap and the code is in
static func paste_sign(e: LineEdit, u: float, pick := "", w := 40.0) -> Button:
	e.set_meta("paste_pick", pick)
	var b := tap(e, Rect2(), func(): paste_into(e, pick))
	b.name = "Paste"
	b.tooltip_text = I18n.t("Yapışdır")
	b.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	b.offset_left = -w * u
	if w >= 40.0:
		for st in ["normal", "focus", "read_only"]:
			e.get_theme_stylebox(st).content_margin_right = w * u
	var t := icon(b, "tg_i_paste", Rect2())
	t.set_anchors_preset(Control.PRESET_CENTER)
	t.offset_left = -10.0 * u
	t.offset_right = 10.0 * u
	t.offset_top = -10.0 * u
	t.offset_bottom = 10.0 * u
	b.visible = e.text == ""
	e.text_changed.connect(func(x: String): b.visible = x == "")
	return b


## A square that copies a text; a tick for a moment says it did
static func copy_sign(text: String, u: float, tip := "", sz := 44.0) -> Button:
	var b := tap(null, Rect2(), func(): DisplayServer.clipboard_set(text))
	b.name = "Copy"
	b.custom_minimum_size = Vector2(sz, sz) * u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = tip if tip != "" else I18n.t("Kopyala")
	var at := (sz - 20.0) / 2.0
	var sheet_ := icon(b, "tg_i_copy", Rect2(at * u, at * u, 20.0 * u, 20.0 * u))
	var tick := sign_of("check", 20.0, ONLINE, u)
	tick.position = Vector2(at, at) * u
	tick.size = tick.custom_minimum_size
	tick.hide()
	b.add_child(tick)
	b.pressed.connect(func():
		tick.show()
		sheet_.hide()
		var tw := b.create_tween()
		tw.tween_interval(1.2)
		tw.tween_callback(func():
			tick.hide()
			sheet_.show()))
	return b


# ---------- rulers and soldiers ----------


## A picture kept whole in its box
static func pic(tex: Texture2D, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = sz
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A soldier's numbers, each with its icon: [[icon, value], …]
static func stats(list: Array, u: float, size_px := 17.0) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.alignment = FlowContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("h_separation", roundi(12.0 * u))
	h.add_theme_constant_override("v_separation", roundi(4.0 * u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in list:
		var one := HBoxContainer.new()
		one.add_theme_constant_override("separation", roundi(4.0 * u))
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		one.add_child(pic(UiKit.art(x[0]), Vector2(size_px, size_px) * 1.15 * u))
		one.add_child(words(str(x[1]), size_px * u, TEXT, false, HEAVY))
		h.add_child(one)
	return h


## A list to choose from, in the look of a field
static func option(ob: OptionButton, u: float) -> void:
	ob.set_meta("ts", true)
	ob.focus_mode = Control.FOCUS_NONE
	ob.clip_text = true
	ob.custom_minimum_size.y = 46.0 * u
	ob.add_theme_font_override("font", UiKit.font(BOLD))
	ob.add_theme_font_size_override("font_size", roundi(16.0 * u))
	ob.add_theme_constant_override("outline_size", 0)
	ob.add_theme_constant_override("arrow_margin", roundi(10.0 * u))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		ob.add_theme_color_override(c, TEXT)
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = TILE
		sb.border_color = Color("a9c6c4")
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		sb.content_margin_left = 12.0 * u
		sb.content_margin_right = 28.0 * u
		ob.add_theme_stylebox_override(st, sb)
	# the arrow of the fields, not Godot's own small one
	ob.add_theme_icon_override("arrow", ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)))
	ob.draw.connect(func():
		var m := Vector2(ob.size.x - 19.0 * u, ob.size.y / 2.0)
		ob.draw_polyline(PackedVector2Array([m + Vector2(-6, -3) * u, m + Vector2(0, 3.5) * u, m + Vector2(6, -3) * u]), RIM, 2.8 * u, true))
	var pm := ob.get_popup()
	var board := StyleBoxFlat.new()
	board.bg_color = PANEL
	board.border_color = RIM
	board.border_width_top = roundi(3.0 * u)
	board.set_content_margin_all(6.0 * u)
	pm.add_theme_stylebox_override("panel", board)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color("1f626a")
	pm.add_theme_stylebox_override("hover", hover)
	pm.add_theme_font_override("font", UiKit.font(BOLD))
	pm.add_theme_font_size_override("font_size", roundi(17.0 * u))
	pm.add_theme_color_override("font_color", TEXT)
	pm.add_theme_color_override("font_hover_color", LIGHT_GOLD)
	pm.add_theme_constant_override("outline_size", 0)
	pm.add_theme_constant_override("v_separation", roundi(14.0 * u))
	for i in ob.item_count:
		pm.set_item_as_radio_checkable(i, false)
	pm.max_size.y = roundi(ob.get_viewport_rect().size.y * 0.7) if ob.is_inside_tree() else roundi(560.0 * u)


## A banner of honour hung from its gold bar: a spearhead, the field with a gold border, diamonds and a fringe
static func banner(ci: CanvasItem, r: Rect2, color: Color, u: float) -> void:
	var cx := r.position.x + r.size.x / 2.0
	var top := r.position.y
	ci.draw_rect(Rect2(cx - 2.5 * u, top - 28.0 * u, 5.0 * u, 28.0 * u), Color("6b4325"))
	var tip := Vector2(cx, top - 37.0 * u)
	poly(ci, PackedVector2Array([tip + Vector2(0, -13) * u, tip + Vector2(10, 0) * u, tip + Vector2(0, 13) * u, tip + Vector2(-10, 0) * u]), GOLD)
	poly(ci, PackedVector2Array([tip + Vector2(0, -13) * u, tip + Vector2(0, 0) * u, tip + Vector2(-10, 0) * u]), Color("fbedc0"))
	for i in 15:
		ci.draw_rect(Rect2(r.position.x + 4.0 * u + i * (r.size.x - 8.0 * u) / 14.0 - 1.2 * u, r.end.y - u, 2.4 * u, 9.0 * u), Color("e9d9ae"))
	ci.draw_rect(r, color)
	ci.draw_rect(Rect2(r.position + Vector2(4, 8) * u, r.size - Vector2(8, 26) * u), Color("e0ae58"), false, 1.6 * u)
	for i in 5:
		poly(ci, diamond(Vector2(r.position.x + 14.0 * u + i * (r.size.x - 28.0 * u) / 4.0, r.end.y - 8.5 * u), 5.0 * u), Color("e0ae58"))
	ci.draw_rect(Rect2(r.position.x - 6.0 * u, top - 4.0 * u, r.size.x + 12.0 * u, 5.0 * u), GOLD_HI)
	ci.draw_rect(Rect2(r.position.x - 6.0 * u, top + u, r.size.x + 12.0 * u, 3.0 * u), GOLD_LOW)


# ---------- choices, a footer, a password ----------


## Choices as a grid of plates, the chosen one lit: items [[id, text], …]. As many in a row as their words
## leave room for, rows of the same length
static func choices(items: Array, current, cb: Callable, u: float, w: float, off: Array = []) -> GridContainer:
	var gap := 5.0
	var f := UiKit.font(HEAVY)
	var need := 0.0
	var two := false
	for it in items:
		for line in String(it[1]).split("\n"):
			need = maxf(need, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0)
		two = two or "\n" in String(it[1])
	var px := 17.0
	var cols := 1
	for size_px in ([16.0, 15.0, 14.0] if two else [17.0, 16.0, 15.0]):
		px = size_px
		cols = clampi(int((w + gap) / (need * px + (3.0 if two else 12.0) + gap)), 1, items.size())
		if cols == items.size():
			break
	if cols < items.size():
		px = 17.0
		cols = clampi(int((w + gap) / (need * px + 12.0 + gap)), 1, items.size())
		cols = ceili(float(items.size()) / ceili(float(items.size()) / cols))
	var g := GridContainer.new()
	g.columns = cols
	g.mouse_filter = Control.MOUSE_FILTER_PASS
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", roundi(gap * u))
	g.add_theme_constant_override("v_separation", roundi(gap * u))
	for it in items:
		var on: bool = typeof(it[0]) == typeof(current) and it[0] == current
		var b := _tab([str(it[0]), String(it[1])], on, func(_id: String): cb.call(it[0]), 0.0, (50.0 if two else 44.0) * u, u, PANEL, Color("1f626a"), "Pick_")
		b.text = String(it[1])
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.custom_minimum_size.x = floorf((w - gap * (cols - 1)) / cols * u)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", roundi(px * u))
		b.add_theme_font_override("font", tight(HEAVY if on else BOLD, roundi(px * u)))
		b.add_theme_constant_override("line_spacing", roundi(px * (0.12 if I18n.lang in ["ja", "zh", "ko"] else 0.45) * u))
		if off.has(it[0]):
			b.disabled = true
			b.modulate.a = 0.4
			b.add_theme_color_override("font_disabled_color", MUTED)
			b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
		g.add_child(b)
	return g


## A bar at the foot of a page made with {"bar": false}: what it holds makes its height, the page above it shrinks
static func footer(root: Control, color: Color, u: float, wide: bool, notch := true) -> VBoxContainer:
	var vs := root.size if root.size.x > 0.0 and root.size.y > 0.0 else root.get_viewport_rect().size
	var cw := minf(vs.x, (880.0 if wide else 390.0) * u)
	var bar := ColorRect.new()
	bar.name = "Footer"
	bar.color = color
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.draw.connect(func(): gold_line(bar, bar.size.x, 0.0, u, bar.size.x / 2.0 if notch else -1.0))
	root.add_child(bar)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(8.0 * u))
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(v)
	var fit := func():
		if not is_instance_valid(bar) or not is_instance_valid(v):
			return
		v.position = Vector2((vs.x - cw) / 2.0 + 16.0 * u, 12.0 * u)
		v.size = Vector2(cw - 32.0 * u, 0)
		var h := v.get_combined_minimum_size().y + 22.0 * u
		bar.size = Vector2(vs.x, h)
		bar.position = Vector2(0, vs.y - h)
		var sc := root.find_child("PageScroll", true, false) as ScrollContainer
		if sc != null:
			sc.size.y = bar.position.y - sc.position.y - 2.0 * u
	v.minimum_size_changed.connect(func(): fit.call_deferred())
	fit.call()
	fit.call_deferred()
	return v


## A field with its name over it; a secret one has an eye that shows the words. Returns [box, field]
static func named_field(title: String, hint: String, text: String, u: float, secret := false) -> Array:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(4.0 * u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(words(title, 16.0 * u, MUTED, true))
	var e := field(u, hint)
	e.text = text
	e.secret = secret
	if secret:
		e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	v.add_child(e)
	if secret:
		for st in ["normal", "focus", "read_only"]:
			e.get_theme_stylebox(st).content_margin_right = 50.0 * u
		var eye_b := tap(e, Rect2(), func(): pass)
		eye_b.name = "Eye"
		eye_b.tooltip_text = I18n.t("Şifrəni göstər")
		eye_b.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		eye_b.offset_left = -46.0 * u
		eye_b.draw.connect(func(): eye(eye_b, eye_b.size / 2.0, MUTED if e.secret else LIGHT_GOLD, u, e.secret))
		eye_b.pressed.connect(func():
			e.secret = not e.secret
			eye_b.queue_redraw())
	return [v, e]


## A price: each resource's picture and its number; `sign` writes + before what is added
static func cost(price: Dictionary, u: float, size_px := 16.0, sign := false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(3.0 * u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["food", "wood", "stone", "gold"]:
		var n := int(price.get(k, 0))
		if n == 0:
			continue
		h.add_child(pic(UiKit.art("r_" + k), Vector2(size_px, size_px) * 1.2 * u))
		h.add_child(words(("+%d" if sign and n > 0 else "%d") % n, size_px * u, TEXT, false, HEAVY))
	return h


## A flat plate to tap with an icon before its words (a small second action)
static func flat(text: String, icon_name: String, cb: Callable, u: float, h := 44.0) -> Button:
	var b := Button.new()
	b.set_meta("ts", true)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.text = text
	b.icon = UiKit.art(icon_name) if icon_name != "" else null
	b.expand_icon = false
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	b.add_theme_constant_override("icon_max_width", roundi(20.0 * u))
	b.add_theme_constant_override("h_separation", roundi(7.0 * u))
	b.custom_minimum_size = Vector2(h, h) * u
	b.add_theme_font_override("font", UiKit.font(HEAVY))
	b.add_theme_font_size_override("font_size", roundi(16.0 * u))
	b.add_theme_constant_override("outline_size", 0)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, TEXT)
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("1f626a") if st in ["hover", "pressed", "hover_pressed"] else PANEL
		sb.content_margin_left = 12.0 * u
		sb.content_margin_right = 12.0 * u
		b.add_theme_stylebox_override(st, sb)
	if text == "":
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(UiKit._click)
	b.pressed.connect(cb)
	return b


## Smaller words on a button until they fit a width (in units, the cut ends apart)
static func fit(b: Button, w: float, u: float) -> Button:
	var f := b.get_theme_font("font")
	var px := b.get_theme_font_size("font_size")
	var one := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	while px > roundi(11.0 * u) and one * px > w * u:
		px -= 1
	b.add_theme_font_size_override("font_size", px)
	return b


## A small sign drawn in a container: "check" (done) or "arrow" (forward)
static func sign_of(kind: String, size_px: float, color: Color, u: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size_px, size_px) * u
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var k := c.size.x
		var pts := [[Vector2(0.12, 0.52), Vector2(0.4, 0.8), Vector2(0.9, 0.2)]]
		if kind == "arrow":
			pts = [[Vector2(0.08, 0.5), Vector2(0.9, 0.5)], [Vector2(0.55, 0.15), Vector2(0.9, 0.5), Vector2(0.55, 0.85)]]
		for p in pts:
			c.draw_polyline(PackedVector2Array(p.map(func(v): return v * k)), color, 0.15 * k, true))
	return c


## How far a task is: a thin bar
static func progress(part: float, u: float, groove := TILE) -> Control:
	var bar := Control.new()
	bar.custom_minimum_size.y = 7.0 * u
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func():
		bar.draw_rect(Rect2(Vector2.ZERO, bar.size), groove)
		bar.draw_rect(Rect2(0, 0, bar.size.x * clampf(part, 0.0, 1.0), bar.size.y), RIM))
	return bar


## An eye: open, or struck through when what it guards is hidden
static func eye(ci: CanvasItem, c: Vector2, color: Color, u: float, shut := false) -> void:
	var a := PackedVector2Array()
	for i in 13:
		a.append(c + Vector2(-12.0 + i * 2.0, -7.0 * sin(PI * i / 12.0)) * u)
	for i in range(11, 0, -1):
		a.append(c + Vector2(-12.0 + i * 2.0, 7.0 * sin(PI * i / 12.0)) * u)
	a.append(a[0])
	ci.draw_polyline(a, color, 2.0 * u, true)
	ci.draw_circle(c, 3.6 * u, color, true, -1.0, true)
	if shut:
		ci.draw_line(c + Vector2(-10, 9) * u, c + Vector2(10, -9) * u, color, 2.2 * u, true)


# ---------- small builders ----------


static func col(u: float, sep := 6.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", roundi(sep * u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	return v


static func row(u: float, sep := 8.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", roundi(sep * u))
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


## Words that fill their row: they wrap, or (wrap = false) end in "…"
static func para(text: String, px: float, u: float, color := TEXT, wrap := true, font := BOLD) -> Label:
	var l := words(text, px * u, color, wrap, font)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not wrap:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


## The same in the middle
static func mid(text: String, px: float, u: float, color := TEXT, font := BOLD) -> Label:
	var l := para(text, px, u, color, true, font)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A ✕ for a row of a list
static func cross(u: float, cb: Callable, tip := "", color := MUTED) -> Button:
	var b := tap(null, Rect2(), cb)
	b.custom_minimum_size = Vector2(44, 46) * u
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = tip
	b.draw.connect(func():
		var c := b.size / 2.0
		var d := 7.0 * u
		b.draw_line(c - Vector2(d, d), c + Vector2(d, d), color, 3.0 * u, true)
		b.draw_line(c + Vector2(-d, d), c + Vector2(d, -d), color, 3.0 * u, true))
	return b


## The box of a tick: empty, or gold with its tick
static func tick_box(ci: CanvasItem, r: Rect2, on: bool, u: float) -> void:
	ci.draw_rect(r, GOLD_HI if on else TILE)
	ci.draw_rect(r, RIM if on else Color("a9c6c4"), false, 1.5 * u)
	if on:
		var c := r.get_center()
		ci.draw_polyline(PackedVector2Array([c + Vector2(-7, 0) * u, c + Vector2(-2, 5) * u, c + Vector2(7.5, -5.5) * u]), INK, 3.0 * u, true)


## The head of a window: its title and the ✕
static func window_head(v: VBoxContainer, title: String, u: float, close: Callable) -> void:
	var h := row(u, 8.0)
	h.add_child(para(title, 25.0, u, TEXT, true, TITLE))
	if close.is_valid():
		var x := cross(u, close, I18n.t("Bağla"), TEXT)
		x.name = "Close"
		x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		x.add_to_group(UiKit.BACK_CLOSES)
		h.add_child(x)
	v.add_child(h)
