class_name TechTree
extends Control
## The research tree, as in the phone app (src/components/TechTree.tsx): the ruler in the centre,
## each first-tier research starts a branch, every tier is one ring further out. Drag to move,
## mouse wheel / two fingers / the buttons to zoom, tap a research to see it and learn it.
## Drawn in _draw (one control, no node per research), in screen pixels so text stays sharp.

const RING := 150.0 # distance between rings
const NODE := 100.0 # research circle
const CORE := 130.0 # the ruler in the centre
const PAD := 60.0
const BRANCH_GAP := 1
const MAX_ZOOM := 2.5
const SKY := Color("120d09")
const LOCKED_LINE := Color("6b5a44")

const BRANCH_COLOR := {
	"economy": Color("e0b83a"), "riding": Color("d47b2a"), "forest": Color("3ea846"),
	"mining": Color("9aa8ab"), "navy": Color("2fa0f5"), "state": Color("b05cd6"),
}
const BRANCH_ICON_NAME := {
	"economy": "wheat", "riding": "horse", "forest": "tree",
	"mining": "pickaxe", "navy": "anchor", "state": "crown",
}

## the camera survives the screen being rebuilt after an order (keyed by state)
static var _cams := {}

## emitted with a tech id when its circle is tapped ("" = empty space)
signal picked_changed(id: String)

var tree: Array = []
var known: Array = []
var available: Array = []
var civ := ""
var picked := ""
var cost: Callable

var _nodes: Array = [] # {tech, pos, parent, parent2}
var _size := 0.0
var _stars: Array = []
var _yurt: Texture2D
var _cam := Vector2.ZERO
var _zoom := 1.0
var _portrait: Texture2D
var _ptr := {} # pointer index -> position
var _start := {}
var _moved := false
var _cam_key := ""
var _placed := false # this tree has been placed once: later resizes keep it still
var _placed_size := Vector2.ZERO


## `ruler_`: which of the state's three rulers leads (0…2): his own portrait goes in the centre
func setup(tree_: Array, known_: Array, available_: Array, civ_: String, cost_: Callable, cam_key: String, ruler_ := 2) -> void:
	tree = tree_
	known = known_
	available = available_
	civ = civ_
	cost = cost_
	_cam_key = cam_key
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	# the chosen ruler's portrait (portraits/<civ>.webp is an older picture for some states)
	for p in ["res://art/portraits/%s_%d.webp" % [civ, ruler_], "res://art/portraits/%s_2.webp" % civ, "res://art/flags/%s.webp" % civ]:
		if ResourceLoader.exists(p):
			_portrait = load(p)
			break
	_layout()
	_make_stars()
	resized.connect(_on_resized)


# ---------- layout (same maths as the app) ----------


func _layout() -> void:
	var kids := {}
	for t in tree:
		var r = t.get("requires")
		var k: String = r if r != null else ""
		if not kids.has(k):
			kids[k] = []
		kids[k].append(t)
	var angles := {}
	var depth := {}
	var state := {"slot": 0.0, "max": 1}
	var walk := func(t: Dictionary, d: int, self_ref: Callable) -> float:
		depth[t.id] = d
		state.max = maxi(state.max, d)
		var ks: Array = kids.get(t.id, [])
		var a: float
		if ks.is_empty():
			a = state.slot
			state.slot += 1.0
		else:
			var first := 0.0
			var last := 0.0
			for i in ks.size():
				var v: float = self_ref.call(ks[i], d + 1, self_ref)
				if i == 0:
					first = v
				last = v
			a = (first + last) / 2.0
		angles[t.id] = a
		return a
	for r in kids.get("", []):
		walk.call(r, 1, walk)
		state.slot += BRANCH_GAP
	var total: float = state.slot
	# ring radii: at least RING apart, and far enough that neighbours on a ring don't touch
	var radius := [0.0]
	for d in range(1, state.max + 1):
		var a := []
		for t in tree:
			if depth.get(t.id) == d:
				a.append(angles[t.id])
		a.sort()
		var gap := total
		for i in a.size():
			gap = minf(gap, (a[i + 1] - a[i]) if i + 1 < a.size() else (a[0] + total - a[i]))
		var rad := minf(PI, maxf(gap, 1e-6) / total * TAU)
		var need := (NODE + 16) / (2.0 * sin(rad / 2.0))
		radius.append(maxf(radius[d - 1] + (CORE / 2 + NODE / 2 + 34 if d == 1 else RING), need))
	_size = ceilf(2 * (radius[state.max] + NODE / 2 + PAD))
	var c := _size / 2
	var pos := func(id) -> Vector2:
		if id == null or not angles.has(id):
			return Vector2(c, c)
		var ang: float = angles[id] / total * TAU - PI / 2
		var r: float = radius[depth[id]]
		return Vector2(c + cos(ang) * r, c + sin(ang) * r)
	_nodes.clear()
	for t in tree:
		if not angles.has(t.id):
			continue
		var p2 = t.get("requires2")
		_nodes.append({
			"tech": t, "pos": pos.call(t.id), "parent": pos.call(t.get("requires")), "root": t.get("requires") == null,
			"parent2": pos.call(p2) if p2 != null and angles.has(p2) else null,
		})


func _make_stars() -> void:
	var seed := 7
	_stars.clear()
	for i in roundi(_size / 6):
		var v := []
		for k in 4:
			seed = (seed * 16807) % 2147483647
			v.append(seed / 2147483647.0)
		_stars.append([Vector2(v[0] * _size, v[1] * _size), 0.6 + v[2] * 1.4, 0.3 + v[3] * 0.6])


# ---------- camera ----------


func _min_zoom() -> float:
	return clampf(minf(size.x, size.y) / _size * 0.95, 0.2, 0.6)


func _on_resized() -> void:
	if size.x < 2:
		return
	if _cams.has(_cam_key) or (_placed and picked != ""):
		# The camera is kept: after the screen is rebuilt (after every order), and while the info panel under
		# the tree grows and shrinks with each pick. Centring again would make the tree jump, so the top
		# edge stays where it was and the camera moves only to keep the picked research in view.
		var k: Array = _cams.get(_cam_key, [_cam, _zoom, _placed_size])
		_zoom = k[1]
		_cam = k[0] + Vector2((size.x - k[2].x) / 2, 0)
		_reveal_picked()
		if _cams.has(_cam_key):
			_keep()
	else:
		# start at a readable size, centred on the ruler (not remembered until the player moves it). The first sizes
		# come while the window is still being laid out: until the player touches the tree every new size centres it
		# again (placed once at the first size, the whole tree was off the screen on a PC and half cut on a phone)
		center(maxf(_min_zoom(), 0.8))
		_cams.erase(_cam_key)
	_placed = true
	_placed_size = size
	queue_redraw()


## Scroll as little as needed so the picked research is not cut off by the bottom (or top) edge
func _reveal_picked() -> void:
	if picked == "":
		return
	for n in _nodes:
		if n.tech.id != picked:
			continue
		var p := _s(n.pos)
		var r := (NODE / 2 + 12) * _zoom
		if p.y + r > size.y:
			_cam.y -= p.y + r - size.y
		elif p.y - r < 0:
			_cam.y -= p.y - r
		return


func center(z: float) -> void:
	_zoom = z
	_cam = size / 2 - Vector2(_size, _size) / 2 * z
	_keep()


func zoom_by(f: float) -> void:
	_zoom_at(clampf(_zoom * f, _min_zoom(), MAX_ZOOM), size / 2)


func _zoom_at(z: float, at: Vector2) -> void:
	var w := (at - _cam) / _zoom
	_zoom = z
	_cam = at - w * z
	_keep()


func _keep() -> void:
	_cams[_cam_key] = [_cam, _zoom, size]
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_at(clampf(_zoom * 1.12, _min_zoom(), MAX_ZOOM), e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_at(clampf(_zoom / 1.12, _min_zoom(), MAX_ZOOM), e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_pointer(-1 - e.button_index, e.position, e.pressed)
		accept_event()
	elif e is InputEventMouseMotion:
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			return
		for k in _ptr.keys():
			if k < 0:
				_drag(k, e.position)
		accept_event()
	elif e is InputEventScreenTouch:
		_pointer(e.index, e.position, e.pressed)
		accept_event()
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position)
		accept_event()
	elif e is InputEventMagnifyGesture:
		_zoom_at(clampf(_zoom * e.factor, _min_zoom(), MAX_ZOOM), e.position)
		accept_event()
	elif e is InputEventPanGesture:
		_cam -= e.delta * 8
		_keep()
		accept_event()


func _pointer(idx: int, p: Vector2, down: bool) -> void:
	if down:
		if _ptr.is_empty():
			_moved = false
		_ptr[idx] = p
		_restart()
	else:
		var was_single := _ptr.size() == 1
		_ptr.erase(idx)
		if was_single and not _moved:
			_tap(p)
		_restart()


## a finger came or went: the gesture starts again from here
func _restart() -> void:
	_start = {"cam": _cam, "zoom": _zoom, "ptr": _ptr.duplicate()}


func _drag(idx: int, p: Vector2) -> void:
	if not _ptr.has(idx):
		return
	_ptr[idx] = p
	var s: Dictionary = _start.ptr
	if _ptr.size() == 1:
		var d: Vector2 = p - s[idx]
		if d.length() > 8:
			_moved = true
		if _moved:
			_cam = _start.cam + d
			_keep()
	elif _ptr.size() >= 2:
		_moved = true
		var k: Array = _ptr.keys().slice(0, 2)
		var d0: float = (s[k[0]] as Vector2).distance_to(s[k[1]])
		var d1: float = (_ptr[k[0]] as Vector2).distance_to(_ptr[k[1]])
		var m0: Vector2 = (s[k[0]] + s[k[1]]) / 2
		var m1: Vector2 = (_ptr[k[0]] + _ptr[k[1]]) / 2
		if d0 < 12.0:
			return
		var z := clampf(_start.zoom * d1 / d0, _min_zoom(), MAX_ZOOM)
		var w: Vector2 = (m0 - _start.cam) / _start.zoom
		_zoom = z
		_cam = m1 - w * z
		_keep()


func _tap(p: Vector2) -> void:
	var w := (p - _cam) / _zoom
	var best := ""
	var bd := pow(NODE / 2 + 10, 2)
	for n in _nodes:
		var d: float = (n.pos as Vector2).distance_squared_to(w)
		if d < bd:
			bd = d
			best = n.tech.id
	picked = best
	picked_changed.emit(best)
	queue_redraw()


# ---------- drawing ----------


func _s(p: Vector2) -> Vector2:
	return _cam + p * _zoom


## where a line from a towards b leaves a circle of radius r around a
static func _edge(a: Vector2, b: Vector2, r: float) -> Vector2:
	var d := a.distance_to(b)
	return a + (b - a) / maxf(d, 1.0) * r


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SKY)
	# inside the yurt (the menus' backdrop, dimmed so the tree reads), it covers the whole view
	if _yurt == null:
		_yurt = UiKit.art("hm_bg_blur")
	if _yurt != null:
		var ts := _yurt.get_size()
		var k := maxf(size.x / ts.x, size.y / ts.y)
		draw_texture_rect(_yurt, Rect2((size - ts * k) / 2.0, ts * k), false, Color(0.42, 0.38, 0.34))
	var z := _zoom
	# lines: dashed for a second parent, solid for the main one; coloured once learned
	for n in _nodes:
		var done: bool = known.has(n.tech.id)
		var col: Color = BRANCH_COLOR.get(n.tech.branch, UiKit.GOLD) if done else LOCKED_LINE
		if n.parent2 != null:
			var a := _edge(n.parent2, n.pos, NODE / 2)
			var b := _edge(n.pos, n.parent2, NODE / 2)
			draw_dashed_line(_s(a), _s(b), col, (6.0 if done else 4.0) * z, 10 * z, true, true)
		var from_r := CORE / 2 if n.root else NODE / 2
		draw_line(_s(_edge(n.parent, n.pos, from_r)), _s(_edge(n.pos, n.parent, NODE / 2)), col, (8.0 if done else 5.0) * z, true)
	# the ruler in the centre
	var c := _s(Vector2(_size, _size) / 2)
	var cr := CORE / 2 * z
	draw_circle(c, cr, UiKit.PANEL2)
	if _portrait != null:
		_draw_round_texture(_portrait, c, cr - 4 * z)
	draw_arc(c, cr, 0, TAU, 64, UiKit.GOLD, 4 * z, true)
	var font := UiKit.font("Commissioner_700Bold")
	for n in _nodes:
		_draw_node(n, font)


func _draw_node(n: Dictionary, font: Font) -> void:
	var t: Dictionary = n.tech
	var z := _zoom
	var p := _s(n.pos)
	var r := NODE / 2 * z
	if not Rect2(Vector2.ZERO, size).grow(r).has_point(p):
		return
	var done: bool = known.has(t.id)
	var open: bool = available.has(t.id)
	var col: Color = BRANCH_COLOR.get(t.branch, UiKit.GOLD)
	var ex = t.get("excludes")
	var forked: bool = not done and ex != null and known.has(ex)
	# Bright, crisp readability even on locked nodes (no muddy 0.45 fade)
	var ring_alpha := 1.0 if done or open else 0.78
	var icon_alpha := 1.0 if done or open else 0.86
	var text_alpha := 1.0 if done or open else 0.84
	if t.id == picked:
		r *= 1.08
	if open:
		# a warm gold glow around what can be learned now
		draw_circle(p, r + 9 * z, Color(UiKit.GOLD, 0.42))
	draw_circle(p, r, col if done else Color(UiKit.PANEL2 if open else UiKit.PANEL, 0.96))
	var ring := Color.WHITE if t.id == picked else Color(col, ring_alpha)
	draw_arc(p, r, 0, TAU, 48, ring, (6.0 if open else 4.0) * z, true)
	var text_col := Color(UiKit.TEXT, text_alpha)
	# Each research has its own full-colour picture (art/techs/<id>.webp); the branch's icon is the
	# fallback for one that has none. The old SVG emblems there are dark pixel badges, not drawn.
	var icon_tex := MapArt.tech_icon(t.id)
	if icon_tex == null:
		var icon_name: String = "star" if t.get("unique", false) else BRANCH_ICON_NAME.get(t.branch, "star")
		icon_tex = MapArt.icon(icon_name)
	var fs_name := int(14 * z)
	var w := r * 1.8
	if icon_tex != null and r >= 16.0:
		var isz := r * 0.62
		draw_texture_rect(icon_tex, Rect2(p + Vector2(-isz * 0.5, -r * 0.74), Vector2(isz, isz)), false, Color(1, 1, 1, icon_alpha))
	if fs_name >= 6:
		# a long word ("Horsemanship") shrinks until it fits the circle instead of being cut
		var name := I18n.tech_name(t.id)
		var longest := 0.0
		for word in name.split(" "):
			longest = maxf(longest, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_name).x)
		if longest > w * 0.92:
			fs_name = maxi(6, int(fs_name * w * 0.92 / longest))
		draw_multiline_string(font, p + Vector2(-w / 2, fs_name * 0.65), name, HORIZONTAL_ALIGNMENT_CENTER, w, fs_name, 2, text_col)
	if open and int(15 * z) >= 6:
		var ctext := str(cost.call(t))
		var gold_tex := MapArt.icon("gold")
		var cfs := int(15 * z)
		var csz := 16.0 * z
		var tw := font.get_string_size(ctext, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
		var start_x := p.x - (csz + 3.0 * z + tw) * 0.5
		if gold_tex != null:
			draw_texture_rect(gold_tex, Rect2(Vector2(start_x, p.y + r * 0.54), Vector2(csz, csz)), false)
		draw_string(font, Vector2(start_x + csz + 3.0 * z, p.y + r * 0.80), ctext, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, UiKit.GOLD)
	if t.get("unique", false):
		# the state's own research: a gold star, still seen when the whole tree is zoomed out
		_draw_star_badge(p + Vector2(-r * 0.70, -r * 0.70), maxf(15.0 * z, 9.0))
	if forked:
		var ltex := MapArt.icon("lock")
		if ltex != null:
			var bsz := 20.0 * z
			draw_texture_rect(ltex, Rect2(p + Vector2(r * 0.42, -r * 0.85), Vector2(bsz, bsz)), false)
	elif ex != null and done:
		var otex := MapArt.icon("ok")
		if otex != null:
			var bsz := 20.0 * z
			draw_texture_rect(otex, Rect2(p + Vector2(r * 0.42, -r * 0.85), Vector2(bsz, bsz)), false)


## The state's own research: a gold star on a dark disc at the circle's top-left
func _draw_star_badge(c: Vector2, r: float) -> void:
	draw_circle(c, r + maxf(2.0 * _zoom, 1.0), UiKit.GOLD_DEEP)
	draw_circle(c, r, UiKit.ON_GOLD)
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var rr := r * (0.78 if i % 2 == 0 else 0.34)
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, UiKit.GOLD)


## a texture cut into a circle (a textured polygon)
func _draw_round_texture(tex: Texture2D, c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var ts := tex.get_size()
	var side := minf(ts.x, ts.y)
	var off := (ts - Vector2(side, side)) / 2
	for i in 48:
		var a := TAU * i / 48
		var u := Vector2(cos(a), sin(a))
		pts.append(c + u * r)
		uvs.append((off + (u * 0.5 + Vector2(0.5, 0.5)) * side) / ts)
	draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, tex)