class_name MapArt
extends RefCounted
## The phone app's map art, baked to PNGs by scripts/bake (from src/components/MapArt.tsx), so the
## Godot map looks the same as the phone. atlas.json gives each piece's size and where the tile centre
## (or a unit's feet) is inside it, in board pixels (a tile is TW wide).
##
## Pieces in a player's colour hold two renders: colour black (top half) and colour white (bottom half).
## Drawn with `team()` under MapArt.material(), the shader mixes them with the colour.

const TW := 72.0 ## tile width (board pixels), as on the phone
const TH := 36.0 ## tile height
const DEPTH := 9.0 ## thickness of a land block
const PAD := 44.0 ## room above the first row (trees, towers, units)
const DIR := "res://art/map/baked/"
const TEAM_ALPHA := 0.993 ## modulate alpha that tells the shader "this is a team piece"

static var _atlas := {}
static var _faces := {}
static var _spots := {}
static var _tex := {}
static var _mat: ShaderMaterial
static var _portraits := {}
static var _icons := {}


static func _load() -> void:
	if not _atlas.is_empty():
		return
	var f := FileAccess.open(DIR + "atlas.json", FileAccess.READ)
	if f == null:
		push_error("map art missing: run scripts/bake")
		_atlas = {"": {}}
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	_atlas = d.pieces
	for c in d.faces:
		_faces[c] = true
	_spots = d.faceSpots


static func has(name: String) -> bool:
	_load()
	return _atlas.has(name)


static func _texture(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := DIR + name + ".webp"
		_tex[name] = load(p) if ResourceLoader.exists(p) else null
	return _tex[name]


## The shader every map layer draws with: plain pieces as usual, team pieces mixed with the colour
static func material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type canvas_item;
varying vec4 vcol;
void vertex() { vcol = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (abs(vcol.a - %f) < 0.002) {
		vec4 w = texture(TEXTURE, UV + vec2(0.0, 0.5));
		COLOR = vec4(mix(t.rgb, w.rgb, vcol.rgb), t.a);
	} else {
		COLOR = t * vcol;
	}
}
""" % TEAM_ALPHA
		_mat = ShaderMaterial.new()
		_mat.shader = sh
	return _mat


## Draw a plain piece with its anchor at `at` (scale s, alpha a)
static func piece(ci: CanvasItem, name: String, at: Vector2, s := 1.0, a := 1.0) -> void:
	_load()
	var info: Dictionary = _atlas.get(name, {})
	var tex := _texture(name)
	if info.is_empty() or tex == null:
		return
	ci.draw_texture_rect(tex, Rect2(at - Vector2(info.ox, info.oy) * s, Vector2(info.w, info.h) * s), false, Color(1, 1, 1, a))


## Draw a piece in a player's colour
static func team(ci: CanvasItem, name: String, at: Vector2, color: Color, s := 1.0) -> void:
	_load()
	var info: Dictionary = _atlas.get(name, {})
	var tex := _texture(name)
	if info.is_empty() or tex == null:
		return
	var src := Rect2(0, 0, tex.get_width(), tex.get_height() * 0.5 - 8.0)
	ci.draw_texture_rect_region(tex, Rect2(at - Vector2(info.ox, info.oy) * s, Vector2(info.w, info.h) * s), src, Color(color.r, color.g, color.b, TEAM_ALPHA))


## A unit standing with its feet at `at`: body, the ruler's face, then hat, weapon and mount
static func unit(ci: CanvasItem, type: String, civ: String, at: Vector2, color: Color) -> void:
	_load()
	# a unit without its own picture yet borrows the nearest one (Zənburək → top, the rulers' own soldiers →
	# shared/units.json "looks": Dəli → Qıpçaq atlısı, Baatur → piyada…)
	var t := type
	if not has("u_%s_a" % t):
		Data.ensure()
		var look = Data.units.get("looks", {}).get(type)
		t = String(look) if look != null and has("u_%s_a" % String(look)) else ("catapult" if type == "zamburak" else "warrior")
	team(ci, "u_%s_a" % t, at, color)
	var spot = _spots.get(t)
	if spot != null and _faces.has(civ):
		var face := _texture("face_" + civ)
		var r: float = spot[2]
		# the face picture is the 13×13 box around a radius-6 disc
		var k := r / 6.0
		ci.draw_texture_rect(face, Rect2(at + Vector2(spot[0], spot[1]) - Vector2(6.5, 6.5) * k, Vector2(13, 13) * k), false)
	var top := "u_king_b_" + civ if t == "king" and has("u_king_b_" + civ) else "u_%s_b" % t
	team(ci, top, at, color)


## A state's painted portrait (for badges): its third main ruler
static func portrait(civ: String) -> Texture2D:
	if not _portraits.has(civ):
		var p := "res://art/portraits/%s_2.webp" % civ
		_portraits[civ] = load(p) if ResourceLoader.exists(p) else null
	return _portraits[civ]


## One of the phone's icons (res://art/icons, baked from src/components/icons.ts)
static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var p := "res://art/icons/%s.webp" % name
		_icons[name] = load(p) if ResourceLoader.exists(p) else null
	return _icons[name]


## A research's own picture (res://art/techs/<id>.webp), or null when it has none
static func tech_icon(id: String) -> Texture2D:
	var key := "tech:" + id
	if not _icons.has(key):
		var p := "res://art/techs/%s.webp" % id
		_icons[key] = load(p) if ResourceLoader.exists(p) else null
	return _icons[key]


## A disc of a texture (a portrait in a round badge): `uv` is the square of the picture to show
static func disc(ci: CanvasItem, tex: Texture2D, at: Vector2, r: float, uv := Rect2(0, 0, 1, 1)) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		var d := Vector2(cos(a), sin(a))
		pts.append(at + d * r)
		uvs.append(uv.position + (d * 0.5 + Vector2(0.5, 0.5)) * uv.size)
	ci.draw_colored_polygon(pts, Color.WHITE, uvs, tex)


## Colour helpers of the phone (mix with black / white)
static func shade(c: Color, t: float) -> Color:
	return c.lerp(Color.BLACK, t)


static func tint(c: Color, t: float) -> Color:
	return c.lerp(Color.WHITE, t)
