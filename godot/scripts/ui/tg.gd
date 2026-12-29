class_name Tg
## The look of the game's screens (30 December 2026): the sky of Tengri, cut metal buttons, dark turquoise
## panels under a thin gold line, a red carpet for the rewards. The colours, the fonts and every shared part
## are here; a screen only places them. Sizes are in units (`u` = screen px per unit, a phone is 390 wide).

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
		var sb := UiKit.box(GOLD_LOW if on else TILE, roundi(15 * u), Color("a9c6c4"))
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		var h := 30.0 * u
		c.draw_style_box(sb, Rect2(0, (c.size.y - h) / 2.0, c.size.x, h))
		c.draw_circle(Vector2(c.size.x - 15 * u if on else 15 * u, c.size.y / 2.0), 11 * u, TEXT, true, -1.0, true))
	return b
