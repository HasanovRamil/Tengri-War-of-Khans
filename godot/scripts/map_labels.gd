class_name MapLabels
extends Node2D
## Over the units (as on the phone): town name plates (the name green / red / white as the soldiers' lights, the rim in the owner's colour (★ capital, a chain when
## joined to the capital by road, the level in a yellow badge) and a flame on hit buildings.
## Text is drawn three times larger and scaled down, so it stays sharp when the map is zoomed in.

const K := 3.0

var map: GameMap2D
var _font: Font


func _init(m: GameMap2D) -> void:
	map = m
	z_index = 4
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_font = UiKit.font("Commissioner_700Bold")


func _text_w(t: String, size: float) -> float:
	return _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * K)).x / K


func _text(at: Vector2, t: String, size: float, col: Color) -> void:
	draw_set_transform(at, 0.0, Vector2(1.0 / K, 1.0 / K))
	draw_string(_font, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * K), col)
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	if map.grid == null:
		return
	for t in map.tiles:
		if t.get("hurt", false) and t.terrain != "fog":
			var p := map.to_px(Vector2i(int(t.x), int(t.y)))
			var fire := MapArt.icon("fire")
			if fire != null:
				draw_texture_rect(fire, Rect2(p + Vector2(-8, -MapArt.TH * 0.5 - 6), Vector2(16, 16)), false)
	for k in map.cities:
		_plate(map.cities[k])


func _plate(c: Dictionary) -> void:
	var p := map.to_px(Vector2i(int(c.x), int(c.y)))
	var owned: bool = c.get("owner") != null
	var rim := map._owner_color(c.owner) if owned else Color("6d5c45")
	if owned and rim.a == 0.0:
		rim = Color("555555")
	# the name in the colour of the soldiers' lights: my towns green, at war red, at peace (and free
	# villages) white; on a dark plate so every colour reads, the rim in the owner's colour
	var side := "neutral"
	if owned:
		var sides: Dictionary = map.data.get("sides", {})
		side = String(sides.get(String(c.owner), "me" if String(c.owner) == map.viewer_id and map.viewer_id != "" else "neutral"))
	var name_col: Color = UnitView2D.SIDE_COLORS.get(side, Color.WHITE)
	var bg := Color(0.05, 0.07, 0.12, 0.9)
	var name := I18n.city_name(String(c.name))
	var w := _text_w(name, 9)
	var star := "★" if c.get("capital", false) else ""
	var lvl := str(int(c.get("level", 1))) if owned else ""
	var linked: bool = owned and map.linked.has(c.id)
	var sw := _text_w(star, 9) + 3.0 if star != "" else 0.0
	var lw := _text_w(lvl, 8) + 6.0 + 3.0 if lvl != "" else 0.0
	var kw := 11.0 + 3.0 if linked else 0.0
	var maxw := MapArt.TW + 28.0 - 10.0 - sw - lw - kw
	if w > maxw:
		while name.length() > 2 and _text_w(name + "…", 9) > maxw:
			name = name.left(name.length() - 1)
		name += "…"
		w = _text_w(name, 9)
	var total := 10.0 + sw + w + kw + lw
	var r := Rect2(p.x - total * 0.5, p.y + MapArt.TH * 0.5 - 2.0, total, 14.0)
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.set_corner_radius_all(6)
	box.set_border_width_all(2)
	box.border_color = rim
	box.anti_aliasing = true
	draw_style_box(box, r)
	var x := r.position.x + 5.0
	var base := r.position.y + 10.5
	if star != "":
		_text(Vector2(x, base), star, 9, Color("ffe082"))
		x += sw
	_text(Vector2(x, base), name, 9, name_col)
	x += w + 3.0
	if linked:
		var ic := MapArt.icon("link")
		if ic != null:
			draw_texture_rect(ic, Rect2(x, r.position.y + 1.5, 11, 11), false)
		x += kw
	if lvl != "":
		var lb := StyleBoxFlat.new()
		lb.bg_color = Color("ffe082")
		lb.set_corner_radius_all(5)
		lb.anti_aliasing = true
		var lr := Rect2(x - 3.0 + 3.0, r.position.y + 2.0, _text_w(lvl, 8) + 6.0, 10.0)
		draw_style_box(lb, lr)
		_text(Vector2(lr.position.x + 3.0, r.position.y + 9.8), lvl, 8, Color("1b1410"))
