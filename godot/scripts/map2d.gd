class_name GameMap2D
extends Node2D
## The map as on the phone (src/components/IsoMap.tsx): diamond tiles seen from an angle, land as
## low blocks, the phone's own pictures for forests, mountains, animals, buildings and towns (MapArt).
##
## Painted tiles: res://art/map/tiles/<terrain>.png or <terrain>_0.png … <terrain>_5.png, where
## terrain is field / forest / mountain / water / ocean. A picture 2:1 wide is just the top diamond
## (the soil sides are still drawn); a taller one is a whole block with its sides.

const TW := MapArt.TW
const TH := MapArt.TH
const T := TH

const TERRAIN := {
	"field": Color("a5cf5e"),
	"forest": Color("8fbf55"),
	"mountain": Color("b9ad97"),
	"water": Color("5cb8e8"),
	"ocean": Color("2c6fae"),
}
const SEA := Color("2c6fae")
const TOP := {
	"field": Color("a5cf5e"),
	"forest": Color("8fbf55"),
	"mountain": Color("b9ad97"),
	"water": Color("5cb8e8"),
	"ocean": Color("3f92d6"),
}

const CITY_ART_LEVELS := 12
const CITY_TILE_FIT := 1.00 ## saray eni / xana eni (TW)
const CITY_Y_ANCHOR := 0.42 ## sarayin alt oturusu (TH nisbeti)
const TILE_VARIANTS := 6

var grid: TileGrid
var data: Dictionary
var tiles: Array = []
var players := {}
var cities := {}
var linked := {}
var labels: Node2D
var _order: Array = []
var _city_tex := {}

static var _tile_tex := {}


## The painted pictures of one terrain (empty when there are none)
static func _tile_pictures(terrain: String) -> Array:
	if not _tile_tex.has(terrain):
		var list := []
		var names := [terrain]
		for i in TILE_VARIANTS:
			names.append("%s_%d" % [terrain, i])
		for fname in names:
			var path := "res://art/map/tiles/%s.png" % fname
			if ResourceLoader.exists(path):
				list.append(load(path))
		_tile_tex[terrain] = list
	return _tile_tex[terrain]


func _paint_tile(pic: Texture2D, p: Vector2) -> void:
	var w := TW + 1.0
	var h := w * float(pic.get_height()) / float(pic.get_width())
	draw_texture_rect(pic, Rect2(p + Vector2(-w * 0.5, -TH * 0.5), Vector2(w, h)), false)


func _ready() -> void:
	material = MapArt.material()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	labels = MapLabels.new(self)
	add_child(labels)


func load_data(d: Dictionary) -> void:
	data = d
	var size_changed := grid == null or grid.width != int(d.width) or grid.height != int(d.height)
	grid = TileGrid.new(int(d.width), int(d.height))
	tiles.resize(grid.width * grid.height)
	for t in d.tiles:
		tiles[grid.index(Vector2i(int(t.x), int(t.y)))] = t
	players.clear()
	for p in d.players:
		players[p.id] = p
	cities.clear()
	for c in d.get("cities", []):
		cities["%d,%d" % [int(c.x), int(c.y)]] = c
	linked = _capital_links()
	if size_changed:
		_order = []
		for s in grid.width + grid.height - 1:
			for x in grid.width:
				var y := s - x
				if y >= 0 and y < grid.height:
					_order.append(y * grid.width + x)
	queue_redraw()
	if labels != null:
		labels.queue_redraw()


func to_px(c: Vector2i) -> Vector2:
	var h := grid.height if grid != null else 1
	return Vector2((c.x - c.y + h - 1) * TW * 0.5 + TW * 0.5, (c.x + c.y) * TH * 0.5 + MapArt.PAD + TH * 0.5)


func tile_at(p: Vector2) -> Vector2i:
	var h := grid.height if grid != null else 1
	var a := (p.x - (h - 1) * TW * 0.5 - TW * 0.5) / (TW * 0.5)
	var b := (p.y - MapArt.PAD - TH * 0.5) / (TH * 0.5)
	return Vector2i(roundi((a + b) * 0.5), roundi((b - a) * 0.5))


func world_rect() -> Rect2:
	var n := grid.width + grid.height
	return Rect2(Vector2.ZERO, Vector2(n * TW * 0.5, n * TH * 0.5 + MapArt.PAD + MapArt.DEPTH))


func terrain_at(c: Vector2i) -> String:
	if grid == null or not grid.in_bounds(c):
		return "ocean"
	return tiles[grid.index(c)].terrain


func _owner_color(owner: Variant) -> Color:
	if owner == null or not players.has(owner):
		return Color(0, 0, 0, 0)
	return Color(players[owner].color)


func _tile(c: Vector2i) -> Dictionary:
	return tiles[grid.index(c)] if grid.in_bounds(c) else {}


static func diamond(c: Vector2, inset := 0.0) -> PackedVector2Array:
	var hw := TW * 0.5 - inset
	var hh := TH * 0.5 - inset * 0.5
	return PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0)])


func _capital_links() -> Dictionary:
	var out := {}
	for k in cities:
		var cap: Dictionary = cities[k]
		if not cap.get("capital", false) or cap.get("owner") == null:
			continue
		var start := Vector2i(int(cap.x), int(cap.y))
		var seen := {start: true}
		var q: Array[Vector2i] = [start]
		var qi := 0
		while qi < q.size():
			var c := q[qi]
			qi += 1
			var here = cities.get("%d,%d" % [c.x, c.y])
			if here != null and here.id != cap.id:
				out[here.id] = true
			for n in grid.neighbors(c):
				if seen.has(n):
					continue
				var t := _tile(n)
				if t.is_empty() or t.get("owner") != cap.owner or not (t.get("road", false) or t.get("city")):
					continue
				seen[n] = true
				q.append(n)
	return out


func _draw() -> void:
	if grid == null:
		return
	var r := world_rect()
	draw_rect(r.grow(TW * 40), SEA)
	for i in _order:
		_cell(tiles[i])
	# bridges after the ground, so a span that reaches onto both banks is not cut by the bank in front
	for i in _order:
		var bt: Dictionary = tiles[i]
		if bt.get("road", false) and bt.terrain == "water":
			_bridge(Vector2i(int(bt.x), int(bt.y)))
	for t in tiles:
		_borders(t)
	for t in tiles:
		if t.get("intel", false) and t.terrain != "fog":
			_eye(to_px(Vector2i(int(t.x), int(t.y))))


func _cell(t: Dictionary) -> void:
	var c := Vector2i(int(t.x), int(t.y))
	var p := to_px(c)
	if t.terrain == "fog":
		_cloud(p)
		return
	_block(t, p)
	if (t.get("road", false) or t.get("city")) and t.terrain != "water" and t.terrain != "ocean":
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var n := _tile(c + d)
			if n.is_empty() or n.terrain == "fog" or not (n.get("road", false) or n.get("city")) or not (t.get("road", false) or n.get("road", false)):
				continue
			var m := (p + to_px(c + d)) * 0.5
			draw_line(p, m, Color("c7a46d"), 6.0, true)
			draw_circle(p, 3.0, Color("c7a46d"))
			draw_circle(m, 3.0, Color("c7a46d"))
	if t.get("dim", false):
		draw_colored_polygon(diamond(p), Color(0.078, 0.059, 0.039, 0.28))
	var city = cities.get("%d,%d" % [c.x, c.y])
	if city != null:
		_town(city, p)
	else:
		_decor(t, p)


## The way a bridge on this water tile runs: the first pair of opposite neighbours that are both land
## (straight first, then diagonal, as Rules.bridge_span). Older saves may hold longer bridges: then a
## bridge or a city on the far side counts as a bank too.
func _bridge_dir(c: Vector2i) -> Vector2i:
	var bank := func(n: Dictionary, loose: bool) -> bool:
		if n.is_empty():
			return false
		if n.terrain != "water" and n.terrain != "ocean":
			return true
		return loose and (n.get("road", false) or n.get("city") != null)
	for loose in [false, true]:
		for d in Rules.BRIDGE_DIRS:
			if bank.call(_tile(c - d), loose) and bank.call(_tile(c + d), loose):
				return d
	return Vector2i(1, 0)


## A wooden bridge over one tile of water: stone abutments on both banks, a gently arched plank deck
## with a side beam, two piers in the water and railings with posts. It lies on the ground plane in the
## direction it runs, so a diagonal bridge (corner to corner) looks as right as a straight one.
func _bridge(c: Vector2i) -> void:
	var d := _bridge_dir(c)
	var p := to_px(c)
	var u := to_px(c + d) - p  # one step along the bridge, in board pixels
	var e := Vector2i(-d.y, d.x) if d.x != d.y else Vector2i(1, -1)
	var upright := absf(u.x) < 1.0  # a diagonal bridge that runs straight up the screen
	var w := (to_px(c + e) - p).normalized() * (8.0 if upright else 6.5)  # half the deck width, across the bridge
	if w.y < 0.0 or (is_zero_approx(w.y) and w.x < 0.0):
		w = -w  # +w is the side nearer the viewer
	# the deck reaches 0.64 onto each bank (0.5 = the water's edge), but stops at the shore where the
	# bank is a city, so neither the deck nor the stone abutment climbs onto a castle/town tile
	var city_neg: bool = cities.has("%d,%d" % [(c - d).x, (c - d).y])
	var city_pos: bool = cities.has("%d,%d" % [(c + d).x, (c + d).y])
	var rn := 0.46 if city_neg else 0.64  # reach toward -d
	var rp := 0.46 if city_pos else 0.64  # reach toward +d
	var reach_at := func(k: float) -> float: return rn if k < 0.0 else rp
	var arch := 0.0 if upright else 6.0  # seen end-on, an arch would only stretch the deck
	var n := 14
	var mid: Array[Vector2] = []
	for i in n + 1:
		var k := -1.0 + 2.0 * i / n
		mid.append(p + u * reach_at.call(k) * k + Vector2(0, -arch * (1.0 - k * k)))
	var wood_dark := Color("5c381a")
	var wood := Color("9a6331")
	var plank := Color("c8935a")
	var plank_hi := Color("e0b27a")
	var stone := Color("a39a8c")
	var stone_dark := Color("6f675c")
	# shadow on the water
	var sh := PackedVector2Array()
	var drop := Vector2(0, 4.0 + arch * 0.6)
	for sgn in [-1.0, 1.0]:
		for k in [-0.46, 0.46]:
			sh.append(p + u * k + w * 1.1 * sgn * (1.0 if k < 0 else 1.0) + drop)
	sh = PackedVector2Array([sh[0], sh[1], sh[3], sh[2]])
	draw_colored_polygon(sh, Color(0.05, 0.18, 0.32, 0.3))
	# two piers standing in the water
	for k in ([] if upright else [-0.28, 0.28]):
		var top: Vector2 = p + u * reach_at.call(k) * k + Vector2(0, -arch * (1.0 - k * k) + 2.0)
		var foot := Vector2(top.x, p.y + 9.0)
		var pw := 3.2
		draw_colored_polygon(PackedVector2Array([top + Vector2(-pw, 0), top + Vector2(pw, 0), foot + Vector2(pw, 0), foot + Vector2(-pw, 0)]), wood_dark)
		draw_line(top + Vector2(-pw + 1.0, 1.0), foot + Vector2(-pw + 1.0, -1.0), wood, 1.2, true)
		_wave(foot + Vector2(-6, 1), 12.0, -1.5, Color(1, 1, 1, 0.55), 1.2)
	# stone abutments on both banks
	for sgn in [-1.0, 1.0]:
		if (sgn < 0.0 and city_neg) or (sgn > 0.0 and city_pos):
			continue  # the city's own wall/gate stands on this bank; no separate stone abutment
		var r: float = rn if sgn < 0.0 else rp
		var a0: Vector2 = p + u * 0.47 * sgn
		var a1: Vector2 = p + u * (r + 0.04) * sgn
		var ww := w * 1.3
		draw_colored_polygon(PackedVector2Array([a0 + ww, a1 + ww, a1 + ww + Vector2(0, 4), a0 + ww + Vector2(0, 4)]), stone_dark)
		draw_colored_polygon(PackedVector2Array([a0 - ww, a1 - ww, a1 + ww, a0 + ww]), stone)
		draw_line(a0 - ww, a0 + ww, stone_dark, 1.0, true)
	# the side beam under the near edge of the deck
	var side := PackedVector2Array()
	for q in mid:
		side.append(q + w)
	for i in range(mid.size() - 1, -1, -1):
		side.append(mid[i] + w + Vector2(0, 3.5))
	draw_colored_polygon(side, wood_dark)
	# the far railing (behind the deck)
	_rail(mid, -w, wood_dark, wood)
	# the deck and its planks
	var deck := PackedVector2Array()
	for q in mid:
		deck.append(q - w)
	for i in range(mid.size() - 1, -1, -1):
		deck.append(mid[i] + w)
	draw_colored_polygon(deck, wood)
	var planks := 18
	for i in planks + 1:
		var k := -1.0 + 2.0 * i / planks
		var q: Vector2 = p + u * reach_at.call(k) * k + Vector2(0, -arch * (1.0 - k * k))
		draw_line(q - w * 0.92, q + w * 0.92, plank_hi if i % 2 == 0 else plank, 2.0, true)
	draw_polyline(_shift(mid, -w), wood_dark, 1.0, true)
	draw_polyline(_shift(mid, w), wood_dark, 1.0, true)
	# the near railing
	_rail(mid, w, wood_dark, wood)


func _shift(pts: Array[Vector2], by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in pts:
		out.append(q + by)
	return out


## Posts along one edge of the deck and a hand rail on top of them
func _rail(mid: Array[Vector2], side: Vector2, dark: Color, light: Color) -> void:
	var h := Vector2(0, -6.0) if absf(side.y) > 0.5 else Vector2(0, -3.0)
	var rail := PackedVector2Array()
	for i in mid.size():
		var q: Vector2 = mid[i] + side * 0.95
		rail.append(q + h)
		if i % 2 == 0:
			draw_line(q, q + h, dark, 1.8, true)
	draw_polyline(rail, dark, 2.4, true)
	draw_polyline(rail, light, 1.0, true)


func _block(t: Dictionary, p: Vector2) -> void:
	var land: bool = t.terrain != "water" and t.terrain != "ocean"
	var top: Color = TOP.get(t.terrain, TOP.field)
	# a painted picture for this tile, if the art folder has one (variant picked by position)
	var list := _tile_pictures(String(t.terrain))
	var pic: Texture2D = null
	if not list.is_empty():
		pic = list[posmod(int(t.x) * 7 + int(t.y) * 13, list.size())]
	# Natural terrain colors (ownership shown by flags)
	if not land:
		var q := p + Vector2(0, 4)
		if pic != null:
			_paint_tile(pic, q)
			return
		draw_colored_polygon(diamond(q), top)
		if t.terrain == "water":
			_wave(q + Vector2(-14, 2), 8.0, -3.0, MapArt.tint(top, 0.35), 1.4)
			_wave(q + Vector2(-6, 2), 8.0, -3.0, MapArt.tint(top, 0.35), 1.4)
		else:
			_wave(q + Vector2(-6, -4), 6.0, -2.0, MapArt.tint(top, 0.25), 1.2)
		return
	var soil := Color("8a7d69") if t.terrain == "mountain" else Color("9a6b3f")
	var hw := TW * 0.5
	var hh := TH * 0.5
	var dp := MapArt.DEPTH
	# a tall picture already holds the sides of the block
	var full_block := pic != null and float(pic.get_height()) / float(pic.get_width()) > 0.6
	if not full_block:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-hw, 0), p + Vector2(0, hh), p + Vector2(0, hh + dp), p + Vector2(-hw, dp)]), MapArt.shade(soil, 0.05))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, hh), p + Vector2(hw, 0), p + Vector2(hw, dp), p + Vector2(0, hh + dp)]), MapArt.shade(soil, 0.25))
	if pic != null:
		_paint_tile(pic, p)
	else:
		draw_colored_polygon(diamond(p), top)
		draw_polyline(PackedVector2Array([p + Vector2(-hw, 0), p + Vector2(0, -hh), p + Vector2(hw, 0)]), MapArt.tint(top, 0.25), 1.0, true)


func _wave(from: Vector2, w: float, lift: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 7:
		var k := i / 6.0
		pts.append(from + Vector2(w * k, lift * 4.0 * k * (1.0 - k) * 0.5))
	draw_polyline(pts, col, width, true)


func _decor(t: Dictionary, p: Vector2) -> void:
	var b = t.get("building")
	var bt: String = String(b.type) if b != null else ""
	var res = t.get("resource")
	if t.terrain == "forest":
		MapArt.piece(self, "forest_lumber" if bt == "lumber" else "forest", p)
	if t.terrain == "mountain":
		MapArt.piece(self, "mountain_gold" if res == "gold" else "mountain", p)
	if res == "fruit" and b == null:
		MapArt.piece(self, "fruit", p)
	elif res == "fruit" and bt != "farm" and bt != "gatherer":
		MapArt.piece(self, "fruit_small", p)
	if res == "animal" and b == null:
		MapArt.piece(self, "animal", p)
	if res == "fish" and b == null:
		MapArt.piece(self, "fish", p)
	if res == "pearl":
		MapArt.piece(self, "pearl", p)
	if b == null or bt in ["road", "walls"]:
		return

	var lv := clampi(int(b.get("level", 1)), 1, 3)
	# Market visuals have historically grown with connected road links; retain that gameplay cue.
	if bt == "market":
		lv = clampi(1 + int(t.get("links", 0)), 1, 3)

	var tex := _building_3d(bt, lv)
	var has_level_art := ResourceLoader.exists("res://art/buildings/%s_%d.png" % [bt, lv])
	var scale_factor := 1.0 if lv == 1 else (1.08 if lv == 2 else 1.16)
	if tex != null:
		var bw := TW * (0.70 if bt != "barracks" else (0.72 + (lv - 1) * 0.04)) * scale_factor
		var bsz := Vector2(bw, bw)
		var tint := Color.WHITE
		# quarry and goldmine intentionally share mine.png only as a base; their material tones differ.
		if not has_level_art and bt == "quarry":
			tint = Color("c4cbd0")
		elif not has_level_art and bt == "goldmine":
			tint = Color("ffe0a0")
		# Upgrade plinths are drawn first so the building sits on top of them.
		if not has_level_art and lv >= 2:
			_draw_building_plinth(p, lv)
		draw_texture_rect(tex, Rect2(Vector2(p.x - bw * 0.5, p.y + TH * 0.34 - bw), bsz), false, tint)
		if not has_level_art and lv >= 2:
			_draw_building_upgrade_details(bt, lv, p, t.get("owner"))
		if t.get("owner") != null:
			_draw_civ_flag(p + Vector2(14, -6), t.get("owner"), 16.0, 12.0, 7.5, true)
		if lv >= 3 and t.get("owner") != null:
			_draw_building_owner_trim(p, t.get("owner"))
		if lv >= 2:
			_draw_building_level_badge(p, lv)
		_draw_building_hp(p, b)
		if not b.get("worked", true) and t.get("mine", false) and not bt in ["port", "market", "barracks"]:
			MapArt.piece(self, "idle", p)
		return

	if bt == "barracks":
		_barracks(p, lv, t.get("owner"))
		_draw_building_hp(p, b)
		return

	# Legacy MapArt fallback: still add the same level language around the existing piece.
	var key := "b_%s_%d%s" % [bt, lv, "_grow" if bt == "farm" and b.get("grow", false) else ""]
	if bt == "quarry" or bt == "goldmine":
		key = "b_mine_%d" % lv
	MapArt.piece(self, key, p)
	if lv >= 2:
		_draw_building_plinth(p, lv)
		_draw_building_upgrade_details(bt, lv, p, t.get("owner"))
	if t.get("owner") != null and not bt in ["port", "market"]:
		_draw_civ_flag(p + Vector2(12, -2), t.get("owner"), 16.0, 12.0, 7.5, true)
	if lv >= 3 and t.get("owner") != null:
		_draw_building_owner_trim(p, t.get("owner"))
	if lv >= 2:
		_draw_building_level_badge(p, lv)
	_draw_building_hp(p, b)
	if not b.get("worked", true) and t.get("mine", false) and not bt in ["port", "market", "barracks"]:
		MapArt.piece(self, "idle", p)


## Level 2 uses a timber/earth plinth; level 3 upgrades it to a broad stone foundation.
func _draw_building_plinth(p: Vector2, lv: int) -> void:
	var s := TW / 64.0
	if lv == 2:
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-20, 7) * s, p + Vector2(0, -2) * s,
			p + Vector2(20, 7) * s, p + Vector2(0, 16) * s
		]), Color(0.12, 0.09, 0.06, 0.30))
		draw_polyline(PackedVector2Array([
			p + Vector2(-20, 7) * s, p + Vector2(0, 16) * s,
			p + Vector2(20, 7) * s
		]), Color("9b7044"), 2.0 * s, true)
	else:
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-23, 7) * s, p + Vector2(0, -3) * s,
			p + Vector2(23, 7) * s, p + Vector2(0, 18) * s
		]), Color("77766f"))
		draw_polyline(_closed(PackedVector2Array([
			p + Vector2(-23, 7) * s, p + Vector2(0, -3) * s,
			p + Vector2(23, 7) * s, p + Vector2(0, 18) * s
		])), Color("d0c9b8"), 2.0 * s, true)
		for i in 3:
			draw_line(p + Vector2(-13 + i * 13, 9) * s, p + Vector2(-13 + i * 13, 14) * s, Color("555650"), 1.2 * s, true)


## Small, tile-relative accents. These are drawn only for fallback art, not for dedicated *_level PNGs.
func _draw_building_upgrade_details(bt: String, lv: int, p: Vector2, owner: Variant) -> void:
	var s := TW / 64.0
	var wood := Color("8b5b32")
	var wood_hi := Color("c18a4e")
	var stone := Color("aeb1b0")
	var gold := Color("f2c64b")
	var green := Color("477d3a")
	if lv == 2:
		match bt:
			"farm":
				draw_line(p + Vector2(-22, 2) * s, p + Vector2(-15, 9) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(-15, 9) * s, p + Vector2(-7, 12) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(7, 12) * s, p + Vector2(15, 9) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(15, 9) * s, p + Vector2(22, 2) * s, wood, 2.0 * s, true)
				draw_colored_polygon(PackedVector2Array([p + Vector2(-19, -1) * s, p + Vector2(-14, -5) * s, p + Vector2(-9, -1) * s, p + Vector2(-14, 3) * s]), Color("d8b45a"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(10, 1) * s, p + Vector2(15, -3) * s, p + Vector2(20, 1) * s, p + Vector2(15, 5) * s]), Color("d8b45a"))
			"lumber":
				for i in 3:
					draw_line(p + Vector2(-20, 2 + i * 3) * s, p + Vector2(-9, 2 + i * 3) * s, wood_hi, 3.0 * s, true)
				draw_line(p + Vector2(10, -3) * s, p + Vector2(22, -3) * s, wood, 3.0 * s, true)
				draw_line(p + Vector2(12, -7) * s, p + Vector2(12, 4) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(20, -7) * s, p + Vector2(20, 4) * s, wood, 2.0 * s, true)
			"hunter":
				draw_colored_polygon(PackedVector2Array([p + Vector2(-21, -3) * s, p + Vector2(-10, -12) * s, p + Vector2(1, -3) * s]), Color("9a633d"))
				draw_line(p + Vector2(13, 8) * s, p + Vector2(13, -15) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(9, -11) * s, p + Vector2(17, -11) * s, wood_hi, 2.0 * s, true)
			"gatherer":
				for i in 3:
					var q := p + Vector2(-19 + i * 13, -4 + (i % 2) * 5) * s
					draw_circle(q, 5.0 * s, green)
					draw_circle(q + Vector2(2, -1) * s, 1.7 * s, Color("d84b37"))
				draw_rect(Rect2(p + Vector2(13, 5) * s, Vector2(7, 5) * s), Color("b98549"))
			"quarry":
				for i in 3:
					var q := p + Vector2(-20 + i * 9, 5 - (i % 2) * 5) * s
					draw_colored_polygon(PackedVector2Array([q + Vector2(-4, 0) * s, q + Vector2(0, -4) * s, q + Vector2(5, -2) * s, q + Vector2(4, 4) * s, q + Vector2(-3, 5) * s]), stone)
				draw_line(p + Vector2(10, 5) * s, p + Vector2(20, -12) * s, wood, 2.5 * s, true)
				draw_line(p + Vector2(7, -10) * s, p + Vector2(22, -10) * s, wood_hi, 2.0 * s, true)
			"goldmine":
				draw_colored_polygon(PackedVector2Array([p + Vector2(-20, 5) * s, p + Vector2(-12, -3) * s, p + Vector2(-4, 5) * s]), wood)
				draw_rect(Rect2(p + Vector2(8, 2) * s, Vector2(10, 6) * s), wood)
				draw_circle(p + Vector2(11, 1) * s, 3.0 * s, gold)
				draw_circle(p + Vector2(19, 1) * s, 3.0 * s, Color("ffe28a"))
			"fishery":
				draw_line(p + Vector2(-22, 7) * s, p + Vector2(20, 7) * s, wood_hi, 3.0 * s, true)
				draw_line(p + Vector2(12, 7) * s, p + Vector2(12, -12) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(12, -12) * s, p + Vector2(23, -2) * s, Color("d7e3df"), 1.5 * s, true)
				draw_line(p + Vector2(12, -12) * s, p + Vector2(4, -1) * s, Color("d7e3df"), 1.5 * s, true)
			"market":
				for i in 2:
					var x := -18 + i * 24
					draw_colored_polygon(PackedVector2Array([p + Vector2(x - 6, 1) * s, p + Vector2(x, -9) * s, p + Vector2(x + 7, 1) * s]), Color("b94735") if i == 0 else Color("2d9b83"))
					draw_line(p + Vector2(x - 6, 1) * s, p + Vector2(x + 7, 1) * s, wood, 2.0 * s, true)
			"port":
				draw_line(p + Vector2(-21, 9) * s, p + Vector2(22, 9) * s, wood_hi, 4.0 * s, true)
				draw_line(p + Vector2(-14, 5) * s, p + Vector2(-14, 12) * s, wood, 2.0 * s, true)
				draw_line(p + Vector2(14, 5) * s, p + Vector2(14, 12) * s, wood, 2.0 * s, true)
				draw_rect(Rect2(p + Vector2(8, -1) * s, Vector2(9, 7) * s), Color("b77b3e"))
	else:
		match bt:
			"farm":
				draw_rect(Rect2(p + Vector2(12, -10) * s, Vector2(13, 11) * s), Color("9c7650"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(10, -10) * s, p + Vector2(18, -17) * s, p + Vector2(27, -10) * s]), Color("6e4930"))
				for i in 4:
					draw_line(p + Vector2(-20 + i * 10, 7) * s, p + Vector2(-16 + i * 10, 3) * s, gold, 2.0 * s, true)
			"lumber":
				draw_rect(Rect2(p + Vector2(8, -12) * s, Vector2(18, 14) * s), Color("8d6037"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(6, -12) * s, p + Vector2(17, -21) * s, p + Vector2(28, -12) * s]), Color("5b3b25"))
				for i in 4:
					draw_line(p + Vector2(-22, 2 + i * 3) * s, p + Vector2(-7, 2 + i * 3) * s, wood_hi, 3.0 * s, true)
			"hunter":
				draw_rect(Rect2(p + Vector2(9, -12) * s, Vector2(16, 15) * s), Color("8e8c82"))
				draw_colored_polygon(PackedVector2Array([p + Vector2(7, -12) * s, p + Vector2(17, -22) * s, p + Vector2(27, -12) * s]), Color("565b58"))
			"gatherer":
				draw_polyline(_closed(PackedVector2Array([p + Vector2(-23, 7) * s, p + Vector2(0, -3) * s, p + Vector2(23, 7) * s, p + Vector2(0, 18) * s])), Color("d0c7a8"), 3.0 * s, true)
				for i in 4:
					draw_circle(p + Vector2(-17 + i * 11, -4 + (i % 2) * 5) * s, 5.0 * s, green)
					draw_circle(p + Vector2(-15 + i * 11, -5 + (i % 2) * 5) * s, 1.8 * s, Color("e34b3d"))
			"quarry":
				for i in 5:
					var q := p + Vector2(-21 + (i % 3) * 12, 2 - int(i / 3) * 7) * s
					draw_rect(Rect2(q, Vector2(8, 6) * s), stone)
					draw_rect(Rect2(q, Vector2(8, 6) * s), Color("6e7478"), false, 1.0 * s)
				draw_line(p + Vector2(10, 9) * s, p + Vector2(21, -20) * s, wood, 3.0 * s, true)
				draw_line(p + Vector2(4, -13) * s, p + Vector2(25, -13) * s, wood_hi, 3.0 * s, true)
			"goldmine":
				draw_line(p + Vector2(-20, 7) * s, p + Vector2(20, 7) * s, Color("d6a52f"), 3.0 * s, true)
				draw_line(p + Vector2(-18, 2) * s, p + Vector2(18, 2) * s, Color("f6d45c"), 2.0 * s, true)
				for i in 4:
					draw_circle(p + Vector2(-16 + i * 10, -2 - (i % 2) * 5) * s, 3.0 * s, gold)
				draw_rect(Rect2(p + Vector2(10, -12) * s, Vector2(12, 9) * s), Color("8b6037"))
			"fishery", "port":
				draw_rect(Rect2(p + Vector2(-22, 5) * s, Vector2(44, 9) * s), Color("8d9291"))
				draw_line(p + Vector2(13, 8) * s, p + Vector2(13, -24) * s, wood, 3.0 * s, true)
				draw_line(p + Vector2(13, -23) * s, p + Vector2(27, -23) * s, wood_hi, 3.0 * s, true)
				draw_line(p + Vector2(27, -23) * s, p + Vector2(27, -5) * s, wood, 2.0 * s, true)
				if bt == "port":
					draw_colored_polygon(PackedVector2Array([p + Vector2(-22, -7) * s, p + Vector2(-10, -14) * s, p + Vector2(2, -7) * s]), Color("e6dfc9"))
			"market":
				for i in 3:
					var x := -20 + i * 19
					var c: Color = [Color("b94735"), Color("2d9b83"), Color("d4a83f")][i]
					draw_colored_polygon(PackedVector2Array([p + Vector2(x - 7, 3) * s, p + Vector2(x, -14) * s, p + Vector2(x + 8, 3) * s]), c)
					draw_line(p + Vector2(x, -14) * s, p + Vector2(x, -22) * s, wood, 1.6 * s, true)


func _draw_building_owner_trim(p: Vector2, owner: Variant) -> void:
	var col := _owner_color(owner)
	if col.a < 0.1:
		return
	var s := TW / 64.0
	draw_line(p + Vector2(-17, 13) * s, p + Vector2(17, 13) * s, col, 3.0 * s, true)
	draw_line(p + Vector2(-17, 15) * s, p + Vector2(17, 15) * s, Color(0.9, 0.82, 0.58, 0.9), 1.0 * s, true)


func _draw_building_level_badge(p: Vector2, lv: int) -> void:
	var s := TW / 64.0
	var origin := p + Vector2(TW * 0.27, TH * 0.19)
	for i in lv:
		var q := origin + Vector2(-5.0 * (lv - 1) + i * 10.0, 0) * s
		var r := 3.3 * s
		draw_colored_polygon(PackedVector2Array([
			q + Vector2(0, -r), q + Vector2(r, 0), q + Vector2(0, r), q + Vector2(-r, 0)
		]), Color("f5d36b"))
		draw_polyline(_closed(PackedVector2Array([
			q + Vector2(0, -r), q + Vector2(r, 0), q + Vector2(0, r), q + Vector2(-r, 0)
		])), Color("80551e"), 0.9 * s, true)


func _city_picture(city: Dictionary) -> Texture2D:
	var owner = city.get("owner")
	if owner == null or not players.has(owner):
		return null
	var lvl := clampi(int(city.get("level", 1)), 1, CITY_ART_LEVELS)
	var kind := "capital" if city.get("capital", false) else "city"
	var key := "%s_%02d" % [kind, lvl]
	if not _city_tex.has(key):
		var path := "res://art/map/city_3d/%s.png" % key
		_city_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _city_tex[key]

func _town(city: Dictionary, p: Vector2) -> void:
	if city.get("owner") == null:
		MapArt.piece(self, "village", p)
		return
	var walls: bool = city.get("walls", false)
	var pic := _city_picture(city)
	if pic != null:
		if walls:
			draw_polyline(_closed(diamond(p + Vector2(0, 2), 8)), Color("9e9e9e"), 5.0, true)
			draw_polyline(_closed(diamond(p, 8)), Color("cfcfcf"), 3.0, true)
		var w := TW * CITY_TILE_FIT
		var h := w * (float(pic.get_height()) / maxf(1.0, float(pic.get_width())))
		var pos := Vector2(p.x - w * 0.5, p.y + TH * CITY_Y_ANCHOR - h)
		draw_texture_rect(pic, Rect2(pos, Vector2(w, h)), false)
		_draw_civ_flag(p + Vector2(14, -14), city.owner, 20.0, 14.0, 8.5, true)
		return
	var lvl := clampi(int(city.get("level", 1)), 1, 4)
	var key := "town_%d%s%s" % [lvl, "_cap" if city.get("capital", false) else "", "_walls" if walls else ""]
	MapArt.piece(self, key, p)
	_draw_civ_flag(p + Vector2(14, -12), city.owner, 20.0, 14.0, 8.5, true)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	pts.append(pts[0])
	return pts


func _borders(t: Dictionary) -> void:
	var own = t.get("owner")
	if own == null or t.terrain == "fog":
		return
	var c := Vector2i(int(t.x), int(t.y))
	var p := to_px(c)
	var is_me := (str(own) == viewer_id) if viewer_id != "" else (str(own) == str(data.get("viewer", data.get("me", "p0"))))
	var hw := TW * 0.5
	var hh := TH * 0.5
	var sides := [
		[Vector2i(0, -1), p + Vector2(0, -hh), p + Vector2(hw, 0)],
		[Vector2i(1, 0), p + Vector2(hw, 0), p + Vector2(0, hh)],
		[Vector2i(0, 1), p + Vector2(0, hh), p + Vector2(-hw, 0)],
		[Vector2i(-1, 0), p + Vector2(-hw, 0), p + Vector2(0, -hh)],
	]
	for s in sides:
		var n := _tile(c + s[0])
		if not n.is_empty() and n.get("owner") == own:
			continue
		if is_me:
			var sh := Color(0.06, 0.08, 0.10, 0.50)
			var wcol := Color(0.99, 0.99, 0.96, 0.96)
			draw_line(s[1], s[2], sh, 4.6, true)
			draw_line(s[1], s[2], wcol, 2.6, true)
			draw_circle(s[1], 1.4, wcol)
			draw_circle(s[2], 1.4, wcol)
		else:
			var ocol := Color(0.95, 0.90, 0.72, 0.62)
			var _p1: Vector2 = s[1].lerp(s[2], 0.08)
			var _p2: Vector2 = s[1].lerp(s[2], 0.44)
			var _p3: Vector2 = s[1].lerp(s[2], 0.56)
			var _p4: Vector2 = s[1].lerp(s[2], 0.92)
			draw_line(_p1, _p2, ocol, 1.8, false)
			draw_line(_p3, _p4, ocol, 1.8, false)

func _eye(p: Vector2) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(p + Vector2(cos(a) * 5.0, sin(a) * 2.8 - 2.0))
	draw_colored_polygon(pts, Color(0.953, 0.918, 0.847, 0.75))
	draw_polyline(_closed(pts.duplicate()), Color(0.357, 0.173, 0.435, 0.75), 0.8, true)
	draw_circle(p + Vector2(0, -2), 1.5, Color(0.357, 0.173, 0.435, 0.75))


func _cloud(p: Vector2) -> void:
	draw_colored_polygon(diamond(p + Vector2(0, -2)), Color("f4f1ea"))
	draw_circle(p + Vector2(-14, -2), 10.0, Color("fbfaf6"))
	draw_circle(p + Vector2(2, -8), 13.0, Color("ffffff"))
	draw_circle(p + Vector2(16, -1), 9.0, Color("f8f6f0"))


var viewer_id: String = ""
var _flag_tex := {}


func _civ_of_owner(owner: Variant) -> String:
	if owner == null or not players.has(owner):
		return ""
	return str(players[owner].get("civ", players[owner].get("civId", "")))


func _flag_picture(civ_id: String) -> Texture2D:
	if civ_id == "":
		return null
	if not _flag_tex.has(civ_id):
		var p_png := "res://art/flags/%s.png" % civ_id
		var p_webp := "res://art/flags/%s.webp" % civ_id
		if ResourceLoader.exists(p_png):
			_flag_tex[civ_id] = load(p_png)
		elif ResourceLoader.exists(p_webp):
			_flag_tex[civ_id] = load(p_webp)
		else:
			_flag_tex[civ_id] = null
	return _flag_tex[civ_id]


## Draw a crisp civ flag on a wooden flagpole (falls back to clean banner if PNG not yet placed)
func _draw_civ_flag(base_pos: Vector2, owner: Variant, pole_h := 22.0, flag_w := 14.0, flag_h := 9.0, triangular := true) -> void:
	if owner == null:
		return
	var civ_id := _civ_of_owner(owner)
	var col := _owner_color(owner)
	if col.a < 0.1:
		col = Color("c94a38")
	var top_pos := base_pos + Vector2(0, -pole_h)
	draw_line(base_pos, top_pos, Color("5a391e"), 1.8, true)
	draw_circle(top_pos + Vector2(0, -1), 1.6, Color("d8b24c"))
	var tex := _flag_picture(civ_id)
	if triangular:
		var pts := PackedVector2Array([
			top_pos + Vector2(1, 0),
			top_pos + Vector2(1 + flag_w, flag_h * 0.5),
			top_pos + Vector2(1, flag_h),
		])
		if tex != null:
			var uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.5), Vector2(0.0, 1.0)])
			draw_polygon(pts, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]), uvs, tex)
		else:
			draw_colored_polygon(pts, col)
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.15, 0.12, 0.1, 0.55), 0.8, true)
	elif tex != null:
		draw_texture_rect(tex, Rect2(top_pos + Vector2(1, 0), Vector2(flag_w, flag_h)), false)
		draw_rect(Rect2(top_pos + Vector2(1, 0), Vector2(flag_w, flag_h)), Color(0.15, 0.12, 0.1, 0.45), false, 0.8)
	else:
		draw_colored_polygon(PackedVector2Array([
			top_pos + Vector2(1, 0),
			top_pos + Vector2(1 + flag_w, 1),
			top_pos + Vector2(1 + flag_w, flag_h + 1),
			top_pos + Vector2(1, flag_h),
		]), col)
		draw_rect(Rect2(top_pos + Vector2(1, 0), Vector2(flag_w, flag_h)), Color("e6c86e"), false, 0.8)


## Mini HP bar under damaged buildings so higher-level durability is visible on the map
func _draw_building_hp(p: Vector2, b: Dictionary) -> void:
	if b == null or b.get("hp") == null:
		return
	var mhp: int = maxi(1, Rules.building_max_hp(b))
	var chp: int = clampi(int(b.hp), 0, mhp)
	if chp >= mhp:
		return
	var w := 24.0
	var h := 3.5
	var pos := p + Vector2(-w * 0.5, 11.0)
	draw_rect(Rect2(pos - Vector2(1, 1), Vector2(w + 2, h + 2)), Color(0.08, 0.08, 0.08, 0.75))
	var ratio := float(chp) / float(mhp)
	var bar_col := Color("59c257") if ratio > 0.5 else (Color("e6b83c") if ratio > 0.25 else Color("d9453a"))
	draw_rect(Rect2(pos, Vector2(w * ratio, h)), bar_col)


## Isometric 3D-style Barracks (Qışla) with distinct visuals for Level 1, 2, and 3
func _barracks(p: Vector2, lv: int, owner: Variant) -> void:
	var col := _owner_color(owner)
	var flag_col := col if col.a > 0.1 else Color("c94a38")
	var shadow := Color(0.06, 0.08, 0.06, 0.34)
	draw_colored_polygon(PackedVector2Array([
		p + Vector2(-22, 2), p + Vector2(0, -8), p + Vector2(22, 2), p + Vector2(0, 12)
	]), shadow)

	if lv <= 1:
		# Level 1: Wooden timber palisade barracks with pitched roof
		var wall_l := Color("a67442")
		var wall_r := Color("7d542d")
		var roof_l := Color("6e4422")
		var roof_r := Color("4f2f16")
		var door := Color("2e1d10")
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-15, 1), p + Vector2(0, 8), p + Vector2(0, -4), p + Vector2(-15, -11)
		]), wall_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, 8), p + Vector2(15, 1), p + Vector2(15, -11), p + Vector2(0, -4)
		]), wall_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-17, -10), p + Vector2(0, -3), p + Vector2(0, -19), p + Vector2(-11, -21)
		]), roof_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, -3), p + Vector2(17, -10), p + Vector2(11, -21), p + Vector2(0, -19)
		]), roof_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-8, 4), p + Vector2(-3, 6), p + Vector2(-3, -1), p + Vector2(-8, -3)
		]), door)
		_draw_civ_flag(p + Vector2(12, -2), owner, 20.0, 12.0, 7.5, true)

	elif lv == 2:
		# Level 2: Fortified stone bastion + timber upper barracks + terracotta tiled roof
		var stone_l := Color("a6a094")
		var stone_r := Color("7d786e")
		var upper_l := Color("9c6c3b")
		var upper_r := Color("754e28")
		var roof_l := Color("9e3d2d")
		var roof_r := Color("73291d")
		var gate := Color("2b2017")
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-18, 2), p + Vector2(0, 10), p + Vector2(0, 0), p + Vector2(-18, -8)
		]), stone_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, 10), p + Vector2(18, 2), p + Vector2(18, -8), p + Vector2(0, 0)
		]), stone_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-14, -6), p + Vector2(0, 0), p + Vector2(0, -10), p + Vector2(-14, -16)
		]), upper_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, 0), p + Vector2(14, -6), p + Vector2(14, -16), p + Vector2(0, -10)
		]), upper_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-16, -15), p + Vector2(0, -9), p + Vector2(0, -24), p + Vector2(-11, -25)
		]), roof_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, -9), p + Vector2(16, -15), p + Vector2(11, -25), p + Vector2(0, -24)
		]), roof_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-10, 5), p + Vector2(-3, 8), p + Vector2(-3, 0), p + Vector2(-10, -3)
		]), gate)
		draw_circle(p + Vector2(7, 2), 2.8, Color("c49b3b"))
		draw_circle(p + Vector2(13, -1), 2.8, Color("c49b3b"))
		_draw_civ_flag(p + Vector2(15, -4), owner, 20.0, 14.0, 8.5, true)

	else:
		# Level 3: Grand stone citadel-barracks with twin watchtowers, battlements & royal banner
		var stone_l := Color("bdb7ab")
		var stone_r := Color("8c877c")
		var roof_dark := Color("434852")
		var gold := Color("e3b84c")
		var keep_roof := Color("7d2b22")
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-20, 2), p + Vector2(0, 11), p + Vector2(0, -3), p + Vector2(-20, -12)
		]), stone_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, 11), p + Vector2(20, 2), p + Vector2(20, -12), p + Vector2(0, -3)
		]), stone_r)
		draw_polyline(PackedVector2Array([
			p + Vector2(-20, -12), p + Vector2(0, -3), p + Vector2(20, -12)
		]), Color("d9d4c7"), 2.5, true)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-21, -8), p + Vector2(-13, -5), p + Vector2(-13, -22), p + Vector2(-21, -25)
		]), stone_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-23, -24), p + Vector2(-17, -33), p + Vector2(-11, -22)
		]), roof_dark)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(13, -5), p + Vector2(21, -8), p + Vector2(21, -25), p + Vector2(13, -22)
		]), stone_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(11, -22), p + Vector2(17, -33), p + Vector2(23, -24)
		]), roof_dark)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-11, -8), p + Vector2(0, -3), p + Vector2(0, -18), p + Vector2(-11, -23)
		]), stone_l)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(0, -3), p + Vector2(11, -8), p + Vector2(11, -23), p + Vector2(0, -18)
		]), stone_r)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-13, -22), p + Vector2(0, -17), p + Vector2(13, -22), p + Vector2(0, -32)
		]), keep_roof)
		draw_polyline(PackedVector2Array([
			p + Vector2(-13, -22), p + Vector2(0, -32), p + Vector2(13, -22)
		]), gold, 1.8, true)
		draw_colored_polygon(PackedVector2Array([
			p + Vector2(-11, 6), p + Vector2(-3, 9), p + Vector2(-3, 0), p + Vector2(-11, -3)
		]), Color("252930"))
		draw_line(p + Vector2(-7, 7), p + Vector2(-7, -1), Color("68707d"), 1.2, true)
		draw_circle(p + Vector2(-7, -5), 2.2, gold)
		_draw_civ_flag(p + Vector2(0, -31), owner, 16.0, 14.0, 8.5, true)

var _b3d_tex := {}


func _building_3d(bt: String, lv: int) -> Texture2D:
	var key := "%s_%d" % [bt, lv]
	if not _b3d_tex.has(key):
		var p_lv := "res://art/buildings/%s_%d.png" % [bt, lv]
		var p_base := "res://art/buildings/%s.png" % bt
		var p_mine := "res://art/buildings/mine.png"
		if ResourceLoader.exists(p_lv):
			_b3d_tex[key] = load(p_lv)
		elif ResourceLoader.exists(p_base):
			_b3d_tex[key] = load(p_base)
		elif bt in ["quarry", "goldmine"] and ResourceLoader.exists(p_mine):
			_b3d_tex[key] = load(p_mine)
		else:
			_b3d_tex[key] = null
	return _b3d_tex[key]
