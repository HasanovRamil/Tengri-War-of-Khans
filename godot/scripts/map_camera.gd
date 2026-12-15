class_name MapCamera
extends Camera2D
## The camera over the flat map. Phone: one finger drags the map, two fingers pinch to zoom.
## PC: drag with the left or middle mouse button, wheel zooms (towards the pointer), WASD/arrows pan.
## A short press without dragging is a tap: `tapped` gives the map point under it.

signal tapped(world: Vector2)
## Screen point -> true when an interface control lies there. A touch that starts on the interface
## is not a tap or a drag of the map: on phones the touch itself also reaches the map after the
## button under the finger took it, so a tap on a panel button also "tapped" the tile behind it.
var blocks: Callable

const DRAG_START := 12.0 ## pixels a press may wander and still count as a tap
const MIN_ZOOM := 0.35
const MAX_ZOOM := 2.9 ## soldiers are drawn at 3/4 (UnitView2D.TILE_GROWTH): come as close to them as before

var bounds := Rect2() ## the map, in world pixels

var _touches := {} ## index -> screen position
var _ignored := {} ## touch index -> true: started on the interface
var _press_at := Vector2.ZERO
var _press_index := -1
var _dragged := false
var _pinch_dist := 0.0
var _mouse_down := false


func _ready() -> void:
	make_current()


## Zoom 1 = a tile is 64 screen pixels
var level := 1.0:
	set(v):
		level = clampf(v, MIN_ZOOM, MAX_ZOOM)
		zoom = Vector2(level, level)
		_clamp()


func focus_on(p: Vector2) -> void:
	position = p
	_clamp()


## The view fits the whole map (for overviews)
func fit_all() -> void:
	var vs := get_viewport_rect().size
	level = minf(vs.x / bounds.size.x, vs.y / bounds.size.y) * 0.95
	position = bounds.get_center()


func _clamp() -> void:
	if bounds.size == Vector2.ZERO:
		return
	var half := get_viewport_rect().size / zoom * 0.5
	var lo := bounds.position + half - Vector2(64, 64) * 2.0
	var hi := bounds.end - half + Vector2(64, 64) * 2.0
	position.x = bounds.get_center().x if lo.x > hi.x else clampf(position.x, lo.x, hi.x)
	position.y = bounds.get_center().y if lo.y > hi.y else clampf(position.y, lo.y, hi.y)


func _process(delta: float) -> void:
	var v := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	for k in [[KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]:
		if Input.is_physical_key_pressed(k[0]):
			v += k[1]
	if v != Vector2.ZERO:
		position += v.normalized() * 700.0 * delta / level
		_clamp()


func _zoom_at(factor: float, screen: Vector2) -> void:
	var before := get_canvas_transform().affine_inverse() * screen
	level *= factor
	var after := get_canvas_transform().affine_inverse() * screen
	position += before - after
	_clamp()


## Leaving the app with a finger down: its release never comes, and the next finger would "pinch"
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_touches.clear()
		_ignored.clear()
		_mouse_down = false
		_dragged = true


func _unhandled_input(e: InputEvent) -> void:
	# Godot also sends every touch as a mouse event: with both, the map ran twice as far as the
	# finger, jumped while pinching, and one tap counted as two
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventScreenTouch:
		if e.pressed and blocks.is_valid() and blocks.call(e.position):
			_ignored[e.index] = true
			return
		if not e.pressed and _ignored.has(e.index):
			_ignored.erase(e.index)
			return
		if e.pressed:
			_touches[e.index] = e.position
			if _touches.size() == 1:
				_press_at = e.position
				_press_index = e.index
				_dragged = false
			else:
				_dragged = true # a second finger: no tap
				_pinch_dist = _pinch()
		else:
			# a release whose press the map never saw (the interface took it, e.g. a panel button
			# that rebuilt the panel under the finger) is not a tap on the map
			var seen := _touches.has(e.index)
			_touches.erase(e.index)
			if seen and e.index == _press_index and not _dragged and _touches.is_empty():
				tapped.emit(get_canvas_transform().affine_inverse() * e.position)
			if _touches.size() == 1:
				_pinch_dist = 0.0
	elif e is InputEventScreenDrag:
		if _ignored.has(e.index):
			return
		var old: Vector2 = _touches.get(e.index, e.position)
		_touches[e.index] = e.position
		if _touches.size() >= 2:
			var d := _pinch()
			if _pinch_dist > 0.0 and d > 0.0:
				var mid := Vector2.ZERO
				for p in _touches.values():
					mid += p
				_zoom_at(d / _pinch_dist, mid / _touches.size())
			_pinch_dist = d
		else:
			if e.position.distance_to(_press_at) > DRAG_START:
				_dragged = true
			if _dragged:
				position -= (e.position - old) / level
				_clamp()
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_at(1.12, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_at(1.0 / 1.12, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed and blocks.is_valid() and blocks.call(e.position):
				return
			if not e.pressed and not _mouse_down:
				return
			if e.pressed:
				_mouse_down = true
				_press_at = e.position
				_dragged = false
			else:
				_mouse_down = false
				if not _dragged and e.button_index == MOUSE_BUTTON_LEFT:
					tapped.emit(get_canvas_transform().affine_inverse() * e.position)
	elif e is InputEventMagnifyGesture:
		_zoom_at(e.factor, e.position)
	elif e is InputEventPanGesture:
		position += e.delta * 12.0 / level
		_clamp()
	elif e is InputEventMouseMotion and _mouse_down:
		if e.position.distance_to(_press_at) > DRAG_START:
			_dragged = true
		if _dragged:
			position -= e.relative / level
			_clamp()


func _pinch() -> float:
	var ps := _touches.values()
	return ps[0].distance_to(ps[1]) if ps.size() >= 2 else 0.0
