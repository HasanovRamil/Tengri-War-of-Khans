class_name MiniMap
extends Control
## The small map of the whole land in the bottom-left corner of a wide screen, as in classic
## real-time strategy games: explored land, everyone's borders and towns, the units you can see and
## a frame around what the camera shows. A click (or a drag) on it moves the camera there.
## g = the game screen (scripts/game.gd): g.plan, g.ME, g.map, g.rig, g.explored(c), g.sees(c).

const FOG := Color("0b0f24")
const FRAME := Color("f3e9d2")

var g
var _drag := false
var _last_view := PackedVector2Array()


func setup(game) -> void:
	g = game
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	resized.connect(queue_redraw)


## The camera moves every frame while it is dragged: only then is the frame drawn again
func _process(_delta: float) -> void:
	if g == null or g.rig == null or g.map == null or g.map.grid == null:
		return
	var v := _view_corners()
	if v != _last_view:
		_last_view = v
		queue_redraw()


## Size of half a tile on the mini map and where tile (0, 0) sits
func _geom() -> Dictionary:
	var w: int = g.map.grid.width
	var h: int = g.map.grid.height
	var n := float(w + h)
	var sx := minf(size.x / n, size.y * 2.0 / n)
	var sy := sx * 0.5
	var off := Vector2((size.x - n * sx) * 0.5 + h * sx, (size.y - n * sy) * 0.5 + sy)
	return {"sx": sx, "sy": sy, "off": off}


func _at(fx: float, fy: float, gm: Dictionary) -> Vector2:
	return gm.off + Vector2((fx - fy) * gm.sx, (fx + fy) * gm.sy)


## A world pixel of the big map as a (fractional) tile: the inverse of GameMap2D.to_px
func _world_to_tile(p: Vector2) -> Vector2:
	var hh: int = g.map.grid.height
	var a := (p.x - (hh - 1) * MapArt.TW * 0.5 - MapArt.TW * 0.5) / (MapArt.TW * 0.5)
	var b := (p.y - MapArt.PAD - MapArt.TH * 0.5) / (MapArt.TH * 0.5)
	return Vector2((a + b) * 0.5, (b - a) * 0.5)


func _tile_to_world(t: Vector2) -> Vector2:
	var hh: int = g.map.grid.height
	return Vector2((t.x - t.y + hh - 1) * MapArt.TW * 0.5 + MapArt.TW * 0.5, (t.x + t.y) * MapArt.TH * 0.5 + MapArt.PAD + MapArt.TH * 0.5)


## The four corners of what the camera shows, on the mini map
func _view_corners() -> PackedVector2Array:
	var out := PackedVector2Array()
	if size.x < 4.0:
		return out
	var gm := _geom()
	var inv: Transform2D = g.rig.get_canvas_transform().affine_inverse()
	var vs: Vector2 = g.rig.get_viewport_rect().size
	for corner in [Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]:
		var t := _world_to_tile(inv * corner)
		out.append(_at(t.x, t.y, gm))
	return out


func _diamond(c: Vector2, gm: Dictionary, k := 1.0) -> PackedVector2Array:
	var dx: float = gm.sx * k
	var dy: float = gm.sy * k
	return PackedVector2Array([c + Vector2(0, -dy), c + Vector2(dx, 0), c + Vector2(0, dy), c + Vector2(-dx, 0)])


func _draw() -> void:
	if g == null or g.plan.is_empty() or g.map == null or g.map.grid == null:
		return
	var gm := _geom()
	var s: Dictionary = g.plan
	var colors := {}
	for p in s.players:
		colors[p.id] = Color(p.color)
	# the land
	for t in s.tiles:
		var c := Vector2i(int(t.x), int(t.y))
		var col := FOG
		if g.explored(c):
			col = GameMap2D.TOP.get(String(t.terrain), GameMap2D.SEA)
			var owner = t.get("owner")
			if owner != null and colors.has(owner):
				col = col.lerp(colors[owner], 0.55)
			if not g.sees(c):
				col = col.darkened(0.4)
		draw_colored_polygon(_diamond(_at(c.x, c.y, gm), gm, 1.02), col)
	# the edge of the land
	var w: int = g.map.grid.width
	var h: int = g.map.grid.height
	var edge := PackedVector2Array([_at(-0.5, -0.5, gm), _at(w - 0.5, -0.5, gm), _at(w - 0.5, h - 0.5, gm), _at(-0.5, h - 0.5, gm), _at(-0.5, -0.5, gm)])
	draw_polyline(edge, Color(UiKit.GOLD, 0.5), 1.0, true)
	# towns: a square in the owner's colour (grey when nobody holds it)
	var r: float = maxf(2.5, gm.sx * 0.9)
	for id in s.cities:
		var city: Dictionary = s.cities[id]
		var c := Vector2i(int(city.x), int(city.y))
		if not g.explored(c):
			continue
		var at := _at(c.x, c.y, gm)
		var owner = city.get("owner")
		var col: Color = colors.get(owner, Color("9a9a9a")) if owner != null else Color("9a9a9a")
		var box := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
		draw_rect(box.grow(1.0), Color("0b0f24"))
		draw_rect(box, col)
		if city.get("isCapital", false):
			draw_rect(box.grow(1.0), UiKit.GOLD, false, 1.0)
	# units you can see: a dot in the owner's colour, yours with a light rim
	var d: float = maxf(1.6, gm.sx * 0.5)
	for id in s.units:
		var u: Dictionary = s.units[id]
		var c := Vector2i(int(u.x), int(u.y))
		if u.owner != g.ME and not g.sees(c):
			continue
		var at := _at(c.x, c.y, gm) + Vector2(0, -gm.sy * 0.2)
		draw_circle(at, d + 1.0, FRAME if u.owner == g.ME else Color("0b0f24"))
		draw_circle(at, d, colors.get(u.owner, Color.WHITE))
	# what the camera shows
	var v := _view_corners()
	if v.size() == 4:
		var lo := Vector2(minf(v[0].x, v[3].x), minf(v[0].y, v[1].y))
		var hi := Vector2(maxf(v[1].x, v[2].x), maxf(v[2].y, v[3].y))
		var rect := Rect2(lo, hi - lo).intersection(Rect2(Vector2(1, 1), size - Vector2(2, 2)))
		if rect.size.x > 0 and rect.size.y > 0:
			draw_rect(rect, FRAME, false, 1.5)


func _gui_input(e: InputEvent) -> void:
	if g == null or g.rig == null:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed:
			_jump(e.position)
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		_jump(e.position)
		accept_event()
	elif e is InputEventScreenTouch:
		_drag = e.pressed
		if e.pressed:
			_jump(e.position)
		accept_event()
	elif e is InputEventScreenDrag:
		_jump(e.position)
		accept_event()


## Centre the camera on the point of the land under `p`
func _jump(p: Vector2) -> void:
	var gm := _geom()
	var v: Vector2 = p - gm.off
	var a: float = v.x / gm.sx
	var b: float = v.y / gm.sy
	var w: int = g.map.grid.width
	var h: int = g.map.grid.height
	var t := Vector2(clampf((a + b) * 0.5, 0.0, w - 1.0), clampf((b - a) * 0.5, 0.0, h - 1.0))
	g.rig.focus_on(_tile_to_world(t))
	queue_redraw()
