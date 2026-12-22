class_name UnitView2D
extends Node2D
## One unit on the map, drawn as on the phone: the little figure of its kind (MapArt) in the owner's
## colour, with the ruler's face for nations that have one. A health bar only when wounded, the
## ruler's portrait under the king, the number of soldiers a ship carries.
## Kings can have their own painted picture: res://art/units/king_<civ>.webp, transparent
## background. When it exists it replaces the little figure, the badge and the flag.
## Walks tile by tile with a small hop; back to rest on arrival.

signal arrived(unit: UnitView2D)

const STEP_TIME := 0.3 ## seconds per tile
const KING_ART_H := 58.0 ## height of a painted king on the map (board pixels; a tile is 72 wide)

var unit_id := ""
var unit_type := ""
var owner_id := ""
var civ := ""
var tile := Vector2i.ZERO
var color := Color.GRAY
var map: GameMap2D
var hp := 1
var max_hp := 1
var cargo := 0
var waiting_for_order := false
var side := "foe"

var _path: Array[Vector2] = []
var _from := Vector2.ZERO
var _t := 0.0
var _font: Font

static var _king_art := {}
static var _soldier_art := {}

## Painted soldiers: res://art/units/<folder>/T<level>/<civ>_<type>_L<level>.webp, level = the ruler
## the player picked (ruler 0/1/2 -> L1/L2/L3). A type a level has no picture for (Dəli has no L1)
## falls back to the nearest level that has one; with none at all the little figure is drawn.
const SOLDIER_ART_FOLDER := {
	"ottoman": "ottoman", "europeanHuns": "european_huns",
	"afshar": "afshar", "timurid": "timurid", "safavid": "safavid",
	"greatHuns": "great_huns", "sparta": "sparta", "mongols": "mongols",
	"vikings": "vikings", "mughal": "mughal",
	"seljuk": "seljuk", "gokturk": "gokturk",
}
const SOLDIER_ART_H := 48.0 ## drawn size of a painted foot soldier (square picture; a tile is 72 wide)
## The tile is 1⅓ times bigger than the soldiers who stand on it (a 96×48 tile for these soldiers, where
## the board's own tile is 72×36): the whole unit, its light, flag and bars included, is drawn at 3/4.
## So the map, its roads, borders and names stay as they were, and only the soldiers get smaller beside it.
const TILE_GROWTH := 4.0 / 3.0
const FOOT_SCALE := 0.85 ## a man on foot is drawn a little small, so the riders can stand out without growing much
const MOUNT_SCALE := FOOT_SCALE * 1.2 ## a rider on his horse or camel is 1.2 times a man on foot
const SIEGE_SCALE := 1.1 ## a catapult, ram or gun is a big machine beside the men who work it
const ELEPHANT_SCALE := FOOT_SCALE * 1.6 ## and a war elephant is the biggest of all: 1.6 times a man on foot
const SIMPLE_SCALE_MAX := ELEPHANT_SCALE ## the simple drawn figures keep the same steps as the painted ones
const FEET_Y := 2.0 ## where every figure stands, from the middle of the tile: on its light, which sits in the middle
static var _siege_types: Dictionary = {}


## How much bigger than a foot soldier a unit is drawn: elephant > riders and siege engines > foot.
## Every painted picture fills its square the same way, so this alone sets the sizes on the map.
static func art_scale(type: String) -> float:
	if type == "elephant":
		return ELEPHANT_SCALE
	if is_siege(type):
		return SIEGE_SCALE
	if Rules.cavalry().has(type):
		return MOUNT_SCALE
	if type == "king" or type == "commander" or Rules.is_naval(type):
		return 1.0
	return FOOT_SCALE


## Siege engines: the catapult and every unit drawn as one (shared/units.json "looks"), and the camel gun
static func is_siege(type: String) -> bool:
	if _siege_types.is_empty():
		Data.ensure()
		_siege_types["catapult"] = true
		_siege_types["zamburak"] = true
		var looks: Dictionary = Data.units.get("looks", {})
		for k in looks:
			if looks[k] is String and looks[k] == "catapult":
				_siege_types[k] = true
	return _siege_types.has(type)


## `rid`: the roster ruler who leads. His age decides the dress (SoldierArt), his flag flies beside the soldier.
static func soldier_art(civ_id: String, type: String, level: int, rid := "") -> Texture2D:
	if type != "king" and type != "commander" and not type.begins_with("royal_"):
		var own := SoldierArt.picture(rid if rid != "" else SoldierArt.legacy_ruler(civ_id, level), type)
		if own != null:
			return own
	if type.begins_with("royal_"):
		var royal := SoldierArt.royal_picture(type)
		if royal != null:
			return royal
	if not SOLDIER_ART_FOLDER.has(civ_id) or type == "king" or type == "commander":
		return null
	# a ruler's 11th that is one of the state's own soldiers (units.json "baseOf": Fatih → Dəli) wears its picture
	Data.ensure()
	var kind := SoldierArt.royal_kind(type)
	type = kind if kind != "" and not kind.begins_with("royal_") else String(Data.units.get("baseOf", {}).get(type, type))
	var key := "%s|%s|%d" % [civ_id, type, level]
	if not _soldier_art.has(key):
		var tex: Texture2D = null
		var order := [level, level + 1, level - 1, level + 2, level - 2]
		for l in order:
			if l < 1 or l > 3:
				continue
			var p := "res://art/units/%s/T%d/%s_%s_L%d.webp" % [SOLDIER_ART_FOLDER[civ_id], l, civ_id, type, l]
			if ResourceLoader.exists(p):
				tex = load(p)
				break
		_soldier_art[key] = tex
	return _soldier_art[key]


## The painted king of a nation, or null when there is none
static func king_art(civ_id: String) -> Texture2D:
	if civ_id == "":
		return null
	if not _king_art.has(civ_id):
		var tex: Texture2D = null
		for ext in ["webp"]:
			var p := "res://art/units/king_%s.%s" % [civ_id, ext]
			if ResourceLoader.exists(p):
				tex = load(p)
				break
		_king_art[civ_id] = tex
	return _king_art[civ_id]


func setup(id: String, type: String, owner: String, c: Color, at: Vector2i, m: GameMap2D, civ_id := "") -> void:
	unit_id = id
	unit_type = type
	owner_id = owner
	civ = civ_id
	color = c
	tile = at
	map = m
	position = map.to_px(at)
	scale = Vector2.ONE / TILE_GROWTH
	_font = UiKit.font("Commissioner_700Bold")
	material = MapArt.material()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()


func is_walking() -> bool:
	return not _path.is_empty()


## A yellow line around the light marks only our own units that have no order this round.
func set_waiting_for_order(value: bool) -> void:
	if waiting_for_order == value:
		return
	waiting_for_order = value
	queue_redraw()


## Walk along these tiles (the start tile excluded)
func walk(tiles: Array[Vector2i]) -> void:
	_path.clear()
	for c in tiles:
		_path.append(map.to_px(c))
	if tiles.size():
		tile = tiles[-1]
	_from = position
	_t = 0.0


func set_health(now: int, most: int, carried: int) -> void:
	if now != hp or most != max_hp or carried != cargo:
		hp = now
		max_hp = most
		cargo = carried
		queue_redraw()


func _process(delta: float) -> void:
	if _path.is_empty():
		return
	_t += delta / STEP_TIME
	var to: Vector2 = _path[0]
	if _t >= 1.0:
		position = to
		_from = to
		_path.pop_front()
		_t = 0.0
		if _path.is_empty():
			arrived.emit(self)
		return
	# a small hop on every step
	position = _from.lerp(to, _t) + Vector2(0, -sin(_t * PI) * 6.0)


## The light under a unit's feet says whose it is: green = mine, red = at war with me, white = neutral
## (peace or alliance)
const SIDE_COLORS := {"me": Color("4dff4a"), "neutral": Color("ffffff"), "foe": Color("ff3b3b")}
const IDLE_LINE := Color("ffc933") ## the line around the light of my unit that has no order yet
const LIGHT_AT := Vector2(0, 0) ## its centre: the middle of the tile, so every unit stands in the middle
const LIGHT_R := Vector2(19.0, 9.0)
const GLOW := 1.4 ## how far the glow reaches, in light radii
static var _glow: GradientTexture2D


## "me", "neutral" or "foe": which light burns under this unit
func set_side(value: String) -> void:
	if side == value:
		return
	side = value
	queue_redraw()


static func _ellipse(at: Vector2, r: Vector2, n := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var a := TAU * i / n
		out.append(at + Vector2(cos(a), sin(a)) * r)
	return out


## A see-through disc (35-45% near its edge, clearer in the middle), a thin bright rim and a soft glow
## outside it; for my idle unit a yellow line hugs the rim. Drawn first, so the unit stands on it.
func _draw_light() -> void:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.4, 1.0 / GLOW, 1.0 / GLOW + 0.02, 1.0])
		var alphas := [0.22, 0.32, 0.45, 0.5, 0.0]
		var cols := PackedColorArray()
		for a in alphas:
			cols.append(Color(1, 1, 1, a))
		g.colors = cols
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	var c: Color = SIDE_COLORS[side]
	# a faint shade under it: green on grass and white on pale ground stay readable
	draw_colored_polygon(_ellipse(LIGHT_AT, LIGHT_R), Color(0.03, 0.05, 0.08, 0.3))
	var spread := LIGHT_R * GLOW
	# alpha below MapArt.TEAM_ALPHA: an edge fading through it would come out as white specks
	draw_texture_rect(_glow, Rect2(LIGHT_AT - spread, spread * 2.0), false, Color(c, 0.96))
	draw_polyline(_ellipse(LIGHT_AT, LIGHT_R), Color(c.lightened(0.15), 0.96), 1.3, true)
	if waiting_for_order:
		draw_polyline(_ellipse(LIGHT_AT, LIGHT_R + Vector2(2.0, 1.4)), Color(IDLE_LINE, 0.96), 1.4, true)


func _draw() -> void:
	_draw_light()
	# a painted picture (king or soldier) stands on the light; without one, the little figure
	var art: Texture2D = null
	if unit_type == "king":
		art = roster_king(String(get_meta("rid", "")))
		if art == null:
			art = _load_3d_king(civ, int(get_meta("ruler", 2)))
		if art != null:
			draw_texture_rect(art, Rect2(Vector2(-30.0, 4.0 - 60.0), Vector2(60.0, 60.0)), false)
		else:
			art = king_art(civ)
			if art != null:
				var w := KING_ART_H * float(art.get_width()) / float(art.get_height())
				draw_texture_rect(art, Rect2(Vector2(-w * 0.5, 1.0 - KING_ART_H), Vector2(w, KING_ART_H)), false)
	else:
		art = soldier_art(civ, unit_type, int(get_meta("ruler", 2)) + 1, String(get_meta("rid", "")))
		if art != null:
			var h := SOLDIER_ART_H * art_scale(unit_type)
			draw_texture_rect(art, Rect2(Vector2(-h * 0.5, FEET_Y + 3.0 - h), Vector2(h, h)), false)
	if art == null:
		# mounts grow from the feet up, so they still stand on their light
		# the simple drawn figures are already broad: the elephant is held to a smaller step than a painted one
		# the little figures have their feet at y = 0 (the tile's middle, the light's upper rim): every
		# soldier is set down onto its light, and a big one grows up from there, so none floats above it
		var k := minf(art_scale(unit_type), SIMPLE_SCALE_MAX) if unit_type != "king" else 1.0
		var drop := 0.0 if unit_type == "king" or Rules.is_naval(unit_type) else FEET_Y - 1.0
		draw_set_transform(Vector2(0.0, drop), 0.0, Vector2(k, k))
		MapArt.unit(self, unit_type, civ, Vector2.ZERO, color)
		draw_set_transform(Vector2.ZERO)
		# the king's portrait badge under him (only when the nation has a portrait)
		if unit_type == "king":
			var pic := MapArt.portrait(civ)
			if pic != null:
				draw_circle(Vector2(0, 3), 10.0, color)
				draw_circle(Vector2(0, 3), 8.5, Color("fdf6e3"))
				MapArt.disc(self, pic, Vector2(0, 3), 8.5, Rect2(0.18, 0.06, 0.64, 0.64))
	# health only on wounded units (the king's bar goes to the right of his badge, or under his picture)
	if hp < max_hp:
		var r := clampf(float(hp) / maxf(1.0, max_hp), 0.0, 1.0)
		var bx := 11.0 if (unit_type == "king" and art == null) else -13.0
		var by := 12.0 if cargo == 0 else -6.0 # under the light, so it does not cover the rim
		var col := Color("43a047") if r > 0.6 else (Color("fbc02d") if r > 0.3 else Color("e53935"))
		_round_rect(Rect2(bx, by, 26, 6), 3.0, Color(0, 0, 0, 0.55))
		_round_rect(Rect2(bx + 1, by + 1, maxf(2.0, 24.0 * r), 4), 2.0, col)
	if cargo > 0:
		var text := "⚔×%d" % cargo
		var k := 3.0
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(8 * k)).x / k
		var at := Vector2(-w * 0.5, 5 if unit_type != "king" else 15)
		_round_rect(Rect2(at + Vector2(-3, 0), Vector2(w + 6, 11)), 3.0, MapArt.shade(color, 0.25))
		draw_set_transform(at + Vector2(0, 8.5), 0.0, Vector2(1.0 / k, 1.0 / k))
		draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(8 * k), Color.WHITE)
		draw_set_transform(Vector2.ZERO)
	if art == null:
		# the flag goes down with its soldier
		draw_set_transform(Vector2(0.0, 0.0 if unit_type == "king" or Rules.is_naval(unit_type) else FEET_Y - 1.0))
		_draw_unit_flag(str(unit_type), str(civ), color)
		draw_set_transform(Vector2.ZERO)

func _round_rect(r: Rect2, radius: float, col: Color) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(int(ceil(radius)))
	b.anti_aliasing = true
	draw_style_box(b, r)


static var _unit_flag_cache := {}


func _load_unit_flag(cid: String) -> Texture2D:
	if cid == "":
		return null
	if not _unit_flag_cache.has(cid):
		var p := "res://art/flags/%s.webp" % cid
		_unit_flag_cache[cid] = load(p) if ResourceLoader.exists(p) else null
	return _unit_flag_cache[cid]


## Hamida duzbucaqli bayraq: esgerler ve gemilerde kicik, Serkerdelerde kral kimi boyuk
func _draw_unit_flag(ut: String, cid: String, fallback_col: Color) -> void:
	# 3D kral spayti onsuz da oz bayragini tutur, ikinci bayraq cekme
	if ut == "king":
		return
	var tex := _load_unit_flag(cid)
	var is_commander := (ut == "commander")
	var is_ship := Rules.is_naval(ut)
	var base_pos := Vector2(10.0, -4.0) if not is_ship else Vector2(2.0, -14.0)
	var pole_h := 28.0 if is_commander else (20.0 if is_ship else 19.0)
	var flag_w := 16.0 if is_commander else (14.0 if is_ship else 13.0)
	var flag_h := 12.0 if is_commander else (8.5 if is_ship else 8.0)
	var top_pos := base_pos + Vector2(0.0, -pole_h)

	# Wooden spear/flagpole with golden finial
	draw_line(base_pos, top_pos, Color("5a391e"), 1.7 if is_commander else 1.3, true)
	draw_circle(top_pos + Vector2(0.0, -1.2), 1.6 if is_commander else 1.2, Color("e6c15a"))

	if is_commander:
		# Serkerde: kralin tutdugu kimi kvadrat/duzbucaqli qizili cerciveli bayraq
		var rect := Rect2(top_pos + Vector2(1.0, 0.0), Vector2(flag_w, flag_h))
		if tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(rect, fallback_col)
		draw_rect(rect, Color("e6c15a"), false, 1.1)
	else:
		# Butun diger esgerler ve gemiler: kicik duzbucaqli bayraq (ucbucaq yox, Ramil 2026-12-22)
		var small := Rect2(top_pos + Vector2(1.0, 0.0), Vector2(flag_w, flag_h))
		if tex != null:
			draw_texture_rect(tex, small, false)
		else:
			draw_rect(small, fallback_col)
		draw_rect(small, Color(0.15, 0.12, 0.08, 0.55), false, 0.8)


static var _king_3d_cache := {}


## The roster ruler who leads, when he is painted on his own (art/kings/<roster id>.webp)
static func roster_king(rid: String) -> Texture2D:
	if rid == "":
		return null
	# kept here: a picture nobody holds is freed before it reaches the screen
	if not _king_3d_cache.has(rid):
		var p := "res://art/kings/%s.webp" % rid
		_king_3d_cache[rid] = load(p) if ResourceLoader.exists(p) else null
	return _king_3d_cache[rid]


func _load_3d_king(cid: String, ridx: int) -> Texture2D:
	var key := "%s_%d" % [cid, ridx]
	if not _king_3d_cache.has(key):
		var p1 := "res://art/kings/%s_%d.webp" % [cid, ridx]
		var p2 := "res://art/kings/%s_2.webp" % cid
		if ResourceLoader.exists(p1):
			_king_3d_cache[key] = load(p1)
		elif ResourceLoader.exists(p2):
			_king_3d_cache[key] = load(p2)
		else:
			_king_3d_cache[key] = null
	return _king_3d_cache[key]
