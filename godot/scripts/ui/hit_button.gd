extends Button
## A button whose touch area reaches past the rectangle it is drawn in: a finger on a phone is much
## wider than a 40 px picture. `touch_pad` is how far it reaches on each side, in px: left, top,
## right, bottom. The extra area takes taps only where no other control sits on top of it.

var touch_pad := PackedFloat32Array([0, 0, 0, 0])


func _has_point(p: Vector2) -> bool:
	return Rect2(-touch_pad[0], -touch_pad[1], size.x + touch_pad[0] + touch_pad[2], size.y + touch_pad[1] + touch_pad[3]).has_point(p)
