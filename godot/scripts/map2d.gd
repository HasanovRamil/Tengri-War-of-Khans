class_name GameMap2D
extends Node2D
## The map as on the phone (src/components/IsoMap.tsx): diamond tiles seen from an angle, land as
## low blocks, the phone's own pictures for forests, mountains, animals, buildings and towns (MapArt).
##
## Painted tiles: res://art/map/tiles/<terrain>.webp or <terrain>_0.webp … <terrain>_5.webp, where
## terrain is field / forest / mountain / water / ocean. A picture 2:1 wide is just the top diamond
## (the soil sides are still drawn); a taller one is a whole block with its sides.

const TW := MapArt.TW
const TH := MapArt.TH
const T := TH
const CARDINALS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const BORDER_DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const EYE_POINTS := [
	Vector2(5.000000, -2.000000),
	Vector2(4.755283, -1.134752),
	Vector2(4.045085, -0.354201),
	Vector2(2.938926, 0.265248),
	Vector2(1.545085, 0.662958),
	Vector2(0.000000, 0.800000),
	Vector2(-1.545085, 0.662958),
	Vector2(-2.938926, 0.265248),
	Vector2(-4.045085, -0.354201),
	Vector2(-4.755283, -1.134752),
	Vector2(-5.000000, -2.000000),
	Vector2(-4.755283, -2.865248),
	Vector2(-4.045085, -3.645799),
	Vector2(-2.938926, -4.265248),
	Vector2(-1.545085, -4.662958),
	Vector2(-0.000000, -4.800000),
	Vector2(1.545085, -4.662958),
	Vector2(2.938926, -4.265248),
	Vector2(4.045085, -3.645799),
	Vector2(4.755283, -2.865248)
]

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
var _city_solid := {} ## town picture → BitMap of its solid pixels (town_shows)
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
var flags: MapFlags ## the big waving town flags, over the map, under the units
var _order: Array = []
var _city_tex := {}
var _drawn_bounds := Rect2i(0, 0, -1, -1) ## the cells the last _draw covered (only those are drawn)

var _drawn_screen := Rect2() ## the part of the board (pixels) the last _draw covered, margin included

static var _tile_tex := {}


## The painted pictures of one terrain (empty when there are none)
static func _tile_pictures(terrain: String) -> Array:
	if not _tile_tex.has(terrain):
		var list := []
		var names := [terrain]
		for i in TILE_VARIANTS:
			names.append("%s_%d" % [terrain, i])
		for fname in names:
			var path := "res://art/map/tiles/%s.webp" % fname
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
	flags = MapFlags.new(self)
	add_child(flags)
	labels = MapLabels.new(self)
	add_child(labels)


## Only the cells in view are drawn, so draw again when the camera has brought other cells into
## view: at the start the camera flies to the capital after the first draw, and panning or zooming
## would otherwise leave the rest of the map as bare sea until something else redraws it.
func _process(_delta: float) -> void:
	if grid == null:
		return
	var now := _visible_tile_bounds()
	if now != _drawn_bounds or not _drawn_screen.encloses(_screen_rect()):
		queue_redraw()


func load_data(d: Dictionary) -> void:
	data = d
	var size_changed := grid == null or grid.width != int(d.width) or grid.height != int(d.height)
	if size_changed:
		grid = TileGrid.new(int(d.width), int(d.height))
	tiles.resize(grid.width * grid.height)
	for t in d.tiles:
		tiles[grid.index(Vector2i(int(t.x), int(t.y)))] = t
	players.clear()
	for p in d.players:
		players[p.id] = p
	cities.clear()
	for c in d.get("cities", []):
		cities[Vector2i(int(c.x), int(c.y))] = c
	linked = _capital_links()
	if size_changed:
		_order = []
		for s in grid.width + grid.height - 1:
			for x in grid.width:
				var y := s - x
				if y >= 0 and y < grid.height:
					_order.append(y * grid.width + x)
	queue_redraw()
	if flags != null:
		flags.refresh()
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


## Where the town on tile c is drawn (its solid part, board pixels), or an empty Rect2 when there is
## no town there or the tile is under the clouds. A town stands taller than its tile: its roofs reach
## over the tiles behind it, and a click there must still open the town (see Game.pick_tile).
func town_rect(c: Vector2i) -> Rect2:
	var city = cities.get(c)
	var t := _tile(c)
	if city == null or t.is_empty() or t.terrain == "fog":
		return Rect2()
	var p := to_px(c)
	var w := TW * CITY_TILE_FIT
	var h := w * 0.6 # a village or a drawn town: low
	var pic := _city_picture(city)
	if pic != null:
		h = w * (float(pic.get_height()) / maxf(1.0, float(pic.get_width())))
	# the pictures have a clear margin round the buildings: keep to their solid middle
	var bottom := p.y + TH * CITY_Y_ANCHOR
	return Rect2(Vector2(p.x - w * 0.4, bottom - h * 0.82), Vector2(w * 0.8, h * 0.82))


## Does the town's picture really cover this point? Only its rectangle used to count, so the clear air
## beside a tower took the taps meant for the tile behind the town.
func town_shows(c: Vector2i, at: Vector2) -> bool:
	if not town_rect(c).has_point(at):
		return false
	var pic := _city_picture(cities[c])
	if pic == null:
		return true
	if not _city_solid.has(pic):
		var img := pic.get_image()
		var bits: BitMap = null
		if img != null and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			bits = BitMap.new()
			bits.create_from_image_alpha(img, 0.3)
		_city_solid[pic] = bits
	var solid: BitMap = _city_solid[pic]
	if solid == null:
		return true
	# where _town draws it
	var w := TW * CITY_TILE_FIT
	var h := w * float(pic.get_height()) / maxf(1.0, float(pic.get_width()))
	var p := to_px(c)
	var in_pic := (at - Vector2(p.x - w * 0.5, p.y + TH * CITY_Y_ANCHOR - h)) / Vector2(w, h)
	var n := solid.get_size()
	var px := Vector2i(in_pic * Vector2(n))
	return px.x >= 0 and px.y >= 0 and px.x < n.x and px.y < n.y and solid.get_bitv(px)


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
			var here = cities.get(c)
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


## The part of the board the window shows, in board pixels
func _screen_rect() -> Rect2:
	return get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()


func _visible_tile_bounds() -> Rect2i:
	# Convert all four viewport corners back into this map's local isometric space.
	# Two extra cells keep tall art, bridges and border strokes from popping at the edges.
	var inv := get_global_transform_with_canvas().affine_inverse()
	var vr := get_viewport_rect()
	var corners := [
		inv * vr.position,
		inv * Vector2(vr.end.x, vr.position.y),
		inv * vr.end,
		inv * Vector2(vr.position.x, vr.end.y),
	]
	var min_px: Vector2 = corners[0]
	var max_px: Vector2 = corners[0]
	for p: Vector2 in corners:
		min_px = min_px.min(p)
		max_px = max_px.max(p)
	var coords := [
		tile_at(min_px), tile_at(Vector2(max_px.x, min_px.y)),
		tile_at(max_px), tile_at(Vector2(min_px.x, max_px.y)),
	]
	var lo: Vector2i = coords[0]
	var hi: Vector2i = coords[0]
	for c: Vector2i in coords:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	lo = Vector2i(maxi(0, lo.x - 2), maxi(0, lo.y - 2))
	hi = Vector2i(mini(grid.width - 1, hi.x + 2), mini(grid.height - 1, hi.y + 2))
	if hi.x < lo.x or hi.y < lo.y:
		return Rect2i()
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _in_visible_bounds(t: Dictionary, bounds: Rect2i) -> bool:
	var x := int(t.x)
	var y := int(t.y)
	return x >= bounds.position.x and y >= bounds.position.y and x < bounds.end.x and y < bounds.end.y


func _draw() -> void:
	if grid == null:
		return
	var r := world_rect()
	draw_rect(r.grow(TW * 40), SEA)
	var visible := _visible_tile_bounds()
	_drawn_bounds = visible
	if visible.size.x <= 0 or visible.size.y <= 0:
		return
	# Visit only visible cells, in the same x+y diagonal order as the full-map
	# render order. Reuse this compact index list for each visual pass.
	var lo := visible.position
	var hi := visible.end - Vector2i.ONE
	var visible_indices := PackedInt32Array()
	# the cells around the screen form a diamond: about half of that square block of cells lies outside it. The margin
	# keeps what stands taller than its tile (towns, trees, the cloth of a flag) and one more cell for panning.
	var screen := _screen_rect().grow_individual(TW * 2.0, TH * 3.0, TW * 2.0, TH * 6.0)
	# asked again once a cell inside the margin comes near the edge
	_drawn_screen = _screen_rect().grow_individual(TW, TH, TW, TH)
	for diagonal in range(lo.x + lo.y, hi.x + hi.y + 1):
		for x in range(maxi(lo.x, diagonal - hi.y), mini(hi.x, diagonal - lo.y) + 1):
			var y := diagonal - x
			if not screen.has_point(to_px(Vector2i(x, y))):
				continue
			visible_indices.append(grid.index(Vector2i(x, y)))
	# Bridges stay inside their own water tile, so each is drawn with its tile, back to front:
	# whatever stands on a tile in front of it (trees, towns) is drawn over it, never under it.
	for i in visible_indices:
		var bt: Dictionary = tiles[i]
		_cell(bt)
		if bt.get("road", false) and bt.terrain == "water":
			_bridge(Vector2i(int(bt.x), int(bt.y)))
	for i in visible_indices:
		_borders(tiles[i])
	for i in visible_indices:
		var tile: Dictionary = tiles[i]
		if tile.get("intel", false) and tile.terrain != "fog":
			_eye(to_px(Vector2i(int(tile.x), int(tile.y))))
		if tile.get("roadHp") != null and tile.terrain != "fog":
			_draw_road_hp(to_px(Vector2i(int(tile.x), int(tile.y))), tile)


func _cell(t: Dictionary) -> void:
	var c := Vector2i(int(t.x), int(t.y))
	var p := to_px(c)
	if t.terrain == "fog":
		_cloud(p)
		return
	_block(t, p)
	if (t.get("road", false) or t.get("city")) and t.terrain != "water" and t.terrain != "ocean":
		for d in CARDINALS:
			var n := _tile(c + d)
			if n.is_empty() or n.terrain == "fog" or not (n.get("road", false) or n.get("city")) or not (t.get("road", false) or n.get("road", false)):
				continue
			var m := (p + to_px(c + d)) * 0.5
			draw_line(p, m, Color("c7a46d"), 6.0, true)
			draw_circle(p, 3.0, Color("c7a46d"))
			draw_circle(m, 3.0, Color("c7a46d"))
	if t.get("dim", false):
		draw_colored_polygon(diamond(p), Color(0.078, 0.059, 0.039, 0.28))
	var city = cities.get(c)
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


## A wooden bridge over one tile of water. It stays inside its own water tile (it reaches the banks
## exactly at the water's edge and never lies on a neighbour), so trees, towns and soldiers on the banks
## are never drawn over. The deck is a parallelogram along the tile's own edges, symmetric about the
## tile's centre: stone abutments at both ends, two piers, railings with posts on both sides.
func _bridge(c: Vector2i) -> void:
	var d := _bridge_dir(c)
	var p := to_px(c)
	var u := to_px(c + d) - p  # one step along the bridge, in board pixels
	var diagonal := d.x != 0 and d.y != 0
	var e := Vector2i(-d.y, d.x) if not diagonal else (Vector2i(1, -1) if d == Vector2i(1, 1) else Vector2i(1, 1))
	var across := to_px(c + e) - p  # one step across the bridge
	# half the deck width, along the tile's edge (straight) or level (diagonal: corner to corner)
	var w := across * (0.25 if not diagonal else 0.15)
	if w.y < 0.0 or (is_zero_approx(w.y) and w.x < 0.0):
		w = -w  # +w is the side nearer the viewer
	var reach := 0.5  # the water's edge
	var arch := 4.0 if absf(u.x) > 1.0 else 0.0  # seen end-on, an arch would only stretch the deck
	var n := 14
	var mid: Array[Vector2] = []
	for i in n + 1:
		var k := -1.0 + 2.0 * i / n
		mid.append(p + u * reach * k + Vector2(0, -arch * (1.0 - k * k)))
	var wood_dark := Color("5c381a")
	var wood := Color("9a6331")
	var plank := Color("c8935a")
	var plank_hi := Color("e0b27a")
	var stone := Color("a39a8c")
	var stone_dark := Color("6f675c")
	# shadow on the water
	var drop := Vector2(0, 5.0)
	draw_colored_polygon(PackedVector2Array([p - u * 0.42 - w * 1.05 + drop, p + u * 0.42 - w * 1.05 + drop, p + u * 0.42 + w * 1.05 + drop, p - u * 0.42 + w * 1.05 + drop]), Color(0.05, 0.18, 0.32, 0.3))
	# two piers standing in the water, the same distance from the centre
	if true:
		for k in ([-0.5, 0.5] if absf(u.x) > 1.0 else [0.0]):
			var top: Vector2 = p + u * reach * k + Vector2(0, -arch * (1.0 - k * k) + 2.0)
			for side in [-1.0, 1.0]:
				var q: Vector2 = top + w * 0.7 * side
				var foot := q + Vector2(0, 8.0)
				draw_colored_polygon(PackedVector2Array([q + Vector2(-2.2, 0), q + Vector2(2.2, 0), foot + Vector2(2.2, 0), foot + Vector2(-2.2, 0)]), wood_dark)
			_wave(top + Vector2(-7, 10), 14.0, -1.5, Color(1, 1, 1, 0.5), 1.2)
	# stone abutments at both ends, inside the water tile, the same size
	for sgn in [-1.0, 1.0]:
		var a0: Vector2 = p + u * 0.4 * sgn
		var a1: Vector2 = p + u * reach * sgn
		var ww := w * 1.15
		draw_colored_polygon(PackedVector2Array([a0 + ww, a1 + ww, a1 + ww + Vector2(0, 4), a0 + ww + Vector2(0, 4)]), stone_dark)
		draw_colored_polygon(PackedVector2Array([a0 - ww, a1 - ww, a1 + ww, a0 + ww]), stone)
		draw_line(a0 - ww, a0 + ww, stone_dark, 1.0, true)
	# the side beam under the near edge of the deck
	var side_beam := PackedVector2Array()
	for q in mid:
		side_beam.append(q + w)
	for i in range(mid.size() - 1, -1, -1):
		side_beam.append(mid[i] + w + Vector2(0, 3.5))
	draw_colored_polygon(side_beam, wood_dark)
	# the far railing (behind the deck)
	_rail(mid, -w, wood_dark, wood)
	# the deck and its planks
	var deck := PackedVector2Array()
	for q in mid:
		deck.append(q - w)
	for i in range(mid.size() - 1, -1, -1):
		deck.append(mid[i] + w)
	draw_colored_polygon(deck, wood)
	var planks := 16
	for i in planks + 1:
		var k := -1.0 + 2.0 * i / planks
		var q: Vector2 = p + u * reach * k + Vector2(0, -arch * (1.0 - k * k))
		draw_line(q - w * 0.9, q + w * 0.9, plank_hi if i % 2 == 0 else plank, 2.0, true)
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
	var h := Vector2(0, -6.0) if absf(side.y) > 0.5 else Vector2(0, -5.0)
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
	var _btex := _building_3d(bt, lv)
	if _btex != null:
		var _bw := TW * (0.70 if bt != "barracks" else (0.72 + (lv - 1) * 0.04))
		var _bsz := Vector2(_bw, _bw)
		draw_texture_rect(_btex, Rect2(Vector2(p.x - _bw * 0.5, p.y + TH * 0.34 - _bw), _bsz), false)
		# its owner's flag waves over it on the flag layer (MapFlags), see building_flies_flag
		_draw_building_hp(p, b)
		if not b.get("worked", true) and t.get("mine", false) and not bt in ["port", "market", "barracks"]:
			MapArt.piece(self, "idle", p)
		return
	if bt == "barracks":
		_barracks(p, lv, t.get("owner"))
		_draw_building_hp(p, b)
		return
	if bt == "market":
		lv = 1 + mini(2, int(t.get("links", 0)))
	if bt == "port":
		lv = 1
	var key := "b_%s_%d%s" % [bt, lv, "_grow" if bt == "farm" and b.get("grow", false) else ""]
	MapArt.piece(self, key, p)
	_draw_building_hp(p, b)
	if not b.get("worked", true) and t.get("mine", false) and not bt in ["port", "market", "barracks"]:
		MapArt.piece(self, "idle", p)


## Whether the building on this tile flies its owner's small waving flag. MapFlags draws it, over the
## map like the town flags, so it waves and shows the whole nation flag. Not on fog, roads or walls,
## nor on a port or a market drawn without its own picture (as before).
func building_flies_flag(t: Dictionary) -> bool:
	if t.is_empty() or t.terrain == "fog" or t.get("owner") == null or not players.has(t.owner):
		return false
	if cities.has(Vector2i(int(t.x), int(t.y))):
		return false
	var b = t.get("building")
	if b == null:
		return false
	var bt := String(b.type)
	if bt in ["road", "walls"]:
		return false
	if _building_3d(bt, clampi(int(b.get("level", 1)), 1, 3)) != null:
		return true
	return not bt in ["port", "market", "barracks"]


func _city_picture(city: Dictionary) -> Texture2D:
	var owner = city.get("owner")
	if owner == null or not players.has(owner):
		return null
	var lvl := clampi(int(city.get("level", 1)), 1, CITY_ART_LEVELS)
	var kind := "capital" if city.get("capital", false) else "city"
	var key := "%s_%02d" % [kind, lvl]
	if not _city_tex.has(key):
		var path := "res://art/map/city_3d/%s.webp" % key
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
		return
	var lvl := clampi(int(city.get("level", 1)), 1, 4)
	var key := "town_%d%s%s" % [lvl, "_cap" if city.get("capital", false) else "", "_walls" if walls else ""]
	MapArt.piece(self, key, p)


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
	for i in 4:
		var d: Vector2i = BORDER_DIRS[i]
		var a: Vector2
		var b: Vector2
		match i:
			0:
				a = p + Vector2(0, -hh)
				b = p + Vector2(hw, 0)
			1:
				a = p + Vector2(hw, 0)
				b = p + Vector2(0, hh)
			2:
				a = p + Vector2(0, hh)
				b = p + Vector2(-hw, 0)
			_:
				a = p + Vector2(-hw, 0)
				b = p + Vector2(0, -hh)
		var n := _tile(c + d)
		if not n.is_empty() and n.get("owner") == own:
			continue
		if is_me:
			var sh := Color(0.06, 0.08, 0.10, 0.50)
			var wcol := Color(0.99, 0.99, 0.96, 0.96)
			draw_line(a, b, sh, 4.6, true)
			draw_line(a, b, wcol, 2.6, true)
			draw_circle(a, 1.4, wcol)
			draw_circle(b, 1.4, wcol)
		else:
			var ocol := Color(0.95, 0.90, 0.72, 0.62)
			var _p1: Vector2 = a.lerp(b, 0.08)
			var _p2: Vector2 = a.lerp(b, 0.44)
			var _p3: Vector2 = a.lerp(b, 0.56)
			var _p4: Vector2 = a.lerp(b, 0.92)
			draw_line(_p1, _p2, ocol, 1.8, false)
			draw_line(_p3, _p4, ocol, 1.8, false)

func _eye(p: Vector2) -> void:
	var pts := PackedVector2Array()
	for point in EYE_POINTS:
		pts.append(p + point)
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
		var p := "res://art/flags/%s.webp" % civ_id
		_flag_tex[civ_id] = load(p) if ResourceLoader.exists(p) else null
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
	_hp_bar(p + Vector2(0, 11.0), int(b.hp), Rules.building_max_hp(b))


## A damaged road or bridge: the same bar, lower on the tile (under a building's own bar) with a road-coloured
## notch at its left end, so it reads as the road's health and not the building's
func _draw_road_hp(p: Vector2, t: Dictionary) -> void:
	var mhp: int = maxi(1, Rules.road_max_hp(t))
	var chp: int = clampi(int(t.roadHp), 0, mhp)
	if chp >= mhp:
		return
	var land: bool = t.terrain != "water" and t.terrain != "ocean"
	var at := p + Vector2(0, 15.0 if land else 4.0)
	_hp_bar(at, chp, mhp)
	draw_rect(Rect2(at + Vector2(-17.0, -1.0), Vector2(4.0, 5.5)), Color("c7a46d"))


func _hp_bar(at: Vector2, cur: int, max_hp: int) -> void:
	var mhp: int = maxi(1, max_hp)
	var chp: int = clampi(cur, 0, mhp)
	if chp >= mhp:
		return
	var w := 24.0
	var h := 3.5
	var pos := at + Vector2(-w * 0.5, 0.0)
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
		var p_lv := "res://art/buildings/%s_%d.webp" % [bt, lv]
		var p_base := "res://art/buildings/%s.webp" % bt
		if ResourceLoader.exists(p_lv):
			_b3d_tex[key] = load(p_lv)
		elif ResourceLoader.exists(p_base):
			_b3d_tex[key] = load(p_base)
		else:
			_b3d_tex[key] = null
	return _b3d_tex[key]
