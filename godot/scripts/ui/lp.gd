class_name Lp
## Small pieces of the low-poly pages (the streak, the leaderboard, the Qut history): outlined labels,
## the carved frames, the gold bar. u: the page's unit (Yurt.frame's "u").

const CREAM := Yurt.CREAM
const SOFT := Yurt.SOFT
const GOLD := Yurt.LABEL_GOLD
const GREEN := Color("8fe08a")
const RED := Color("ff8a80")


static func t(text: String, px: float, color: Color, u: float, wrap := false) -> Label:
	var l := UiKit.label(text, int(px * u), color, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(px * 0.16 * u)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func tc(text: String, px: float, color: Color, u: float, wrap := false) -> Label:
	var l := t(text, px, color, u, wrap)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func _box(pic: String, m: int, k: float, tint: Color, pad: Vector4) -> StyleBoxTexture:
	var sb := Yurt.small_box(pic, m, k, pad)
	sb.modulate_color = tint
	return sb


## The big carved frame (cards, sections)
static func panel(u: float, tint := Color.WHITE, pad := 18.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("yt_panel_s", 43, 0.6, tint, Vector4(pad, pad, pad, pad) * u))
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	return p


## The small dark plate (rows, pills, notes)
static func plate(u: float, tint := Color.WHITE, pad := 12.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("yt_plate", 17, 0.7, tint, Vector4(pad, pad * 0.5, pad, pad * 0.5) * u))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## A tile in the low-poly frame (the day tiles)
static func tile(u: float, tint := Color.WHITE, pad := 8.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box("lp_tile", 17, 0.8, tint, Vector4(pad, pad, pad, pad) * u))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func v(u: float, sep := 8.0) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", int(sep * u))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func h(u: float, sep := 10.0) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", int(sep * u))
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


static func img(pic: String, sz: Vector2, u: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiKit.art(pic)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = sz * u
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The title on a plank (a section's head)
static func plank(text: String, u: float, px := 22.0) -> PanelContainer:
	var p := PanelContainer.new()
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 44.0 * u
	e.content_margin_right = 44.0 * u
	e.content_margin_top = 9.0 * u
	e.content_margin_bottom = 9.0 * u
	p.add_theme_stylebox_override("panel", e)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.draw.connect(func(): Yurt.draw_plate(p, "lp_plank", Rect2(Vector2.ZERO, p.size)))
	p.add_child(tc(I18n.upper(text), px, CREAM, u))
	return p


static func gold(text: String, cb: Callable, u: float, hh := 52.0, enabled := true) -> Button:
	var b := Yurt.gold_button(I18n.upper(text), cb, enabled, hh * u)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_size_override("font_size", roundi(hh * 0.38 * u))
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		var e: StyleBoxEmpty = b.get_theme_stylebox(st)
		e.content_margin_left = hh * 0.55 * u
		e.content_margin_right = hh * 0.55 * u
	return b


static func wood(text: String, cb: Callable, u: float, hh := 48.0, enabled := true) -> Button:
	var b := Yurt.plate_button(I18n.upper(text), cb, null, enabled, hh * u)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.add_theme_font_size_override("font_size", roundi(hh * 0.36 * u))
	return b


## The tabs, each as wide as its text
static func tabs(items: Array, chosen: String, cb: Callable, u: float, hh := 46.0) -> HBoxContainer:
	var t := Yurt.tabs(items, chosen, cb, hh * u)
	for b in t.get_children():
		(b as Button).clip_text = false
		(b as Button).add_theme_font_size_override("font_size", roundi(hh * 0.36 * u))
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var e: StyleBoxEmpty = (b as Button).get_theme_stylebox(st)
			e.content_margin_left = 24.0 * u
			e.content_margin_right = 24.0 * u
	return t


## A gold bar in a dark groove; segments > 0 draws that many parts
static func bar(frac: float, u: float, hh := 14.0, segments := 0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, hh * u)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var r := Rect2(Vector2.ZERO, c.size)
		c.draw_rect(r, Color("2a1a0e"))
		c.draw_rect(r, Color("8a6a3c"), false, maxf(1.0, 2.0 * u))
		var inner := r.grow(-3.0 * u)
		if segments > 0:
			var gap := 3.0 * u
			var w := (inner.size.x - gap * (segments - 1)) / segments
			for i in segments:
				if float(i) < frac * segments - 0.001:
					c.draw_rect(Rect2(inner.position + Vector2((w + gap) * i, 0), Vector2(w, inner.size.y)), Color("e8b64c"))
		else:
			c.draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(frac, 0.0, 1.0), inner.size.y)), Color("e8b64c")))
	return c


## 1250 -> "1,250"
static func num(n: int) -> String:
	return StoreScreen._num(n)


## When this week ends: Monday 00:00 in Baku (UTC+4), as the server's week turns
static func week_end() -> float:
	var now := Time.get_unix_time_from_system() + 4.0 * 3600.0
	var day := floori(now / 86400.0)
	var monday := day - posmod(day + 3, 7)
	return float(monday + 7) * 86400.0 - 4.0 * 3600.0


static func week_left() -> String:
	var left := maxi(0, int(week_end() - Time.get_unix_time_from_system()))
	return I18n.t("Bitməsinə {d} gün {h} saat", {"d": left / 86400, "h": (left % 86400) / 3600})
