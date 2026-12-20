class_name MapFlags
extends Node2D
## A small waving flag on every town that has an owner (Ramil, 2026-12-16), and a smaller one on every
## owned building (2026-12-19): a pole with the owner's nation flag on it, the size of the old pennant but square-cut and moving in the wind. Over the map pictures, under the units and the name
## plates. Only the poles are drawn here; the cloth is a child node whose shader moves it, so the flags
## wave without drawing the map again.

## pole height and cloth size in map pixels (the board tile is 72×36); a capital's flag is a bit bigger
const POLE_H := 26.0
const CLOTH := Vector2(14, 9.5)
const CAP_GROWTH := 1.2
## where the pole stands: on the town, a little right of the middle, so the cloth stays over the tile
## and does not hang out past its edge
const BASE := Vector2(6, -6)
## the smaller flag on a building (farm, mine, lumber camp...): the same waving nation flag, its pole
## close to the middle of the tile so the cloth stays inside the tile and the border
const B_POLE_H := 18.0
const B_CLOTH := Vector2(11, 7.5)
const B_BASE := Vector2(5, -6)
## columns the cloth is cut into, so the wave bends it smoothly
const STRIPS := 10

const WAVE_SHADER := """
shader_type canvas_item;
// UV.x is 0 at the pole and 1 at the free end: the free end moves most, the pole edge not at all.
// The wave's phase comes from where the pole stands, so neighbouring flags do not move together.
uniform float cloth_w = 30.0;
varying float fold;

void vertex() {
	float k = UV.x;
	float pole_x = VERTEX.x - k * cloth_w;
	float ph = pole_x * 0.11 + VERTEX.y * 0.05;
	float a = TIME * 3.2 - k * 5.0 + ph;
	VERTEX.y += sin(a) * cloth_w * 0.085 * k;
	VERTEX.x -= (1.0 - cos(a)) * cloth_w * 0.035 * k;
	fold = cos(a) * k;
}

void fragment() {
	// COLOR already holds the flag picture times the vertex colour here; sampling TEXTURE again and
	// multiplying would square the colours and turn a red flag almost black.
	vec4 c = COLOR;
	c.rgb *= 0.94 + 0.10 * fold;
	COLOR = c;
}
"""

var map: GameMap2D
var cloth: Node2D
static var _material: ShaderMaterial


func _init(m: GameMap2D) -> void:
	map = m
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cloth = _Cloth.new(self)
	cloth.material = wave_material()
	add_child(cloth)


static func wave_material() -> ShaderMaterial:
	if _material == null:
		var sh := Shader.new()
		sh.code = WAVE_SHADER
		_material = ShaderMaterial.new()
		_material.shader = sh
		_material.set_shader_parameter("cloth_w", CLOTH.x)
	return _material


func refresh() -> void:
	queue_redraw()
	cloth.queue_redraw()


## the towns that get a flag: every town with an owner, back to front
func flagged() -> Array:
	var out := []
	for k in map.cities:
		var c: Dictionary = map.cities[k]
		if c.get("owner") != null and map.players.has(c.owner):
			out.append(c)
	out.sort_custom(func(a, b): return int(a.x) + int(a.y) < int(b.x) + int(b.y))
	return out


func pole_of(c: Dictionary) -> Dictionary:
	var g := CAP_GROWTH if c.get("capital", false) else 1.0
	var base := map.to_px(Vector2i(int(c.x), int(c.y))) + BASE
	return {"base": base, "top": base + Vector2(0, -POLE_H * g), "size": CLOTH * g}


## the owned buildings that fly a flag (map2d decides which), back to front
func building_flagged() -> Array:
	var out := []
	for t in map.tiles:
		if t is Dictionary and map.building_flies_flag(t):
			out.append(t)
	out.sort_custom(func(a, b): return int(a.x) + int(a.y) < int(b.x) + int(b.y))
	return out


func building_pole_of(t: Dictionary) -> Dictionary:
	var base := map.to_px(Vector2i(int(t.x), int(t.y))) + B_BASE
	return {"base": base, "top": base + Vector2(0, -B_POLE_H), "size": B_CLOTH}


## every flag to draw, towns and buildings, back to front: {base, top, size, owner}
func poles() -> Array:
	var out := []
	for c in flagged():
		var f := pole_of(c)
		f["owner"] = c.owner
		f["order"] = int(c.x) + int(c.y)
		out.append(f)
	for t in building_flagged():
		var f := building_pole_of(t)
		f["owner"] = t.owner
		f["order"] = int(t.x) + int(t.y)
		out.append(f)
	out.sort_custom(func(a, b): return a.order < b.order)
	return out


func _draw() -> void:
	for f in poles():
		# the wooden pole and a golden knob on top, as the old pennant had
		draw_line(f.base, f.top, Color("5a391e"), 1.8, true)
		draw_circle(f.top + Vector2(0, -1), 1.6, Color("d8b24c"))


## The cloth: the nation flag cut into strips with their own UVs, waved by the shader.
class _Cloth:
	extends Node2D
	var owner_layer: MapFlags

	func _init(o: MapFlags) -> void:
		owner_layer = o
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var m := owner_layer.map
		for f in owner_layer.poles():
			var size: Vector2 = f.size
			var at: Vector2 = f.top + Vector2(1.0, 0.0)
			var tex := m._flag_picture(m._civ_of_owner(f.owner))
			var col := Color.WHITE
			if tex == null:
				col = m._owner_color(f.owner)
				if col.a < 0.1:
					col = Color("c94a38")
			var cols := PackedColorArray([col, col, col, col])
			for i in MapFlags.STRIPS:
				var u0 := float(i) / MapFlags.STRIPS
				var u1 := float(i + 1) / MapFlags.STRIPS
				var pts := PackedVector2Array([
					at + Vector2(size.x * u0, 0), at + Vector2(size.x * u1, 0),
					at + Vector2(size.x * u1, size.y), at + Vector2(size.x * u0, size.y),
				])
				var uvs := PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1), Vector2(u0, 1)])
				draw_primitive(pts, cols, uvs, tex)
