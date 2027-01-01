class_name SoldierArt
extends RefCounted
## Soldiers that rulers of the same age share (shared/soldier-art.json, res://art/soldiers/<set>_<type>.webp):
## one picture of a man beside a flag pole. The cloth on the pole becomes the flag of the ruler who leads,
## and the blue coat of a set that several states share is dyed in the state's own colour.

const DIR := "res://art/soldiers/"
const FLAG_SIZE := Vector2i(96, 72)

static var _data: Dictionary = {}
static var _set_of: Dictionary = {} ## ruler id -> set
static var _by_legacy: Dictionary = {} ## "civ:level" -> ruler id
static var _by_royal: Dictionary = {} ## the ruler's own 11th soldier -> ruler id
static var _flags: Dictionary = {}
static var _made: Dictionary = {}


static func _ensure() -> void:
	if not _data.is_empty():
		return
	Data.ensure()
	_data = JS.load_json("res://shared/soldier-art.json")
	for s in _data.sets:
		for rid in _data.sets[s]:
			_set_of[rid] = s
	for rid in Data.roster:
		var r: Dictionary = Data.roster[rid]
		if r.get("legacy") is String:
			_by_legacy[r.legacy] = rid
		if r.get("unitType") is String:
			_by_royal[r.unitType] = rid


## The roster ruler who leads this player: his id, or the one of his old level (1…3)
static func ruler_of(p: Dictionary) -> String:
	if p.get("rulerId") is String:
		return p.rulerId
	return legacy_ruler(String(p.get("civId", "")), int(p.get("ruler", 2)) + 1)


static func legacy_ruler(civ: String, level: int) -> String:
	_ensure()
	return String(_by_legacy.get("%s:%d" % [civ, level], ""))


static func ruler_of_royal(unit_type: String) -> String:
	_ensure()
	return String(_by_royal.get(unit_type, ""))


## What the picture of a common soldier shows ({az, en, …}), null when the common word is right
static func name_of(rid: String, civ: String, type: String):
	_ensure()
	var own = _data.names.get(rid, {}).get(type)  # this one ruler's word comes first
	return own if own != null else _data.names.get(_set_of.get(rid, civ), {}).get(type)


## The picture of a ruler's own 11th soldier: painted for him, or the state's soldier of that kind ("royal" in the json)
static func royal_picture(unit_type: String) -> Texture2D:
	var rid := ruler_of_royal(unit_type)
	if rid == "":
		return null
	if not _made.has(unit_type):
		var like := royal_kind(unit_type)
		var own := _make(rid, like if ResourceLoader.exists(DIR + like + ".webp") else unit_type)
		if own == null:  # one of the state's own soldiers (units.json "baseOf": Fatih → Dəli), or not painted yet
			Data.ensure()
			own = stand_in(rid, like if like != "" else String(Data.units.get("baseOf", {}).get(unit_type, unit_type)))
		_made[unit_type] = own
	return _made[unit_type]


static func royal_kind(unit_type: String) -> String:
	_ensure()
	return String(_data.royal.get(unit_type, ""))


## A soldier with no painting of his own: the painting of his kind ("kinds" in the json) or, without one, the common
## soldier of his arm in this ruler's dress. A special soldier's flag has a gold hem, so he is told from the common one.
static func stand_in(rid: String, type: String) -> Texture2D:
	_ensure()
	if not Data.roster.has(rid) or type == "king" or type == "commander":
		return null
	var key := rid + "|~" + type
	if not _made.has(key):
		var civ := String(Data.roster[rid].civId)
		var name: String = _data.kinds.get(civ + "." + type, _data.kinds.get(type, ""))
		var tex: Texture2D = _make(rid, name, true) if name != "" else null
		if tex == null:
			var dress := dress_of(rid)
			if Rules.is_naval(type):
				dress = _data.fleets.get(dress, dress)
			for arm in ([type, "ship"] if Rules.is_naval(type) else [type, _arm(type), "warrior"]):
				tex = _make(rid, "%s_%s" % [dress, arm], arm != type)
				if tex != null:
					break
		_made[key] = tex
	return _made[key]


## The common soldier who fights like this one
static func _arm(type: String) -> String:
	Data.ensure()
	var u: Dictionary = Data.units
	if type == "zamburak" or String(u.get("looks", {}).get(type, "")) == "catapult":
		return "catapult"
	var shoots: bool = u.archers.has(type)
	if Rules.cavalry().has(type):
		return "horseArcher" if shoots else "rider"
	return "archer" if shoots else ("spearman" if u.pikes.has(type) else "warrior")


## The set a ruler's men wear: their own, or the nearest one until theirs is painted ("borrow" in the json)
static func dress_of(rid: String) -> String:
	_ensure()
	if _set_of.has(rid):
		return _set_of[rid]
	var civ := String(Data.roster[rid].civId) if Data.roster.has(rid) else ""
	return String(_data.borrow.get(rid, _data.borrow.get(civ, "")))


## The picture of a common soldier of this ruler, null when his set has none
static func picture(rid: String, type: String) -> Texture2D:
	_ensure()
	if dress_of(rid) == "":
		return null
	var key := rid + "|" + type
	if not _made.has(key):
		var dress := dress_of(rid)
		if Rules.is_naval(type):
			dress = _data.fleets.get(dress, dress)
		dress = _data.wear.get(rid, {}).get(type, dress)
		_made[key] = _make(rid, "%s_%s" % [dress, type])
	return _made[key]


static func _make(rid: String, name: String, hem := false) -> Texture2D:
	if not ResourceLoader.exists(DIR + name + ".webp"):
		return null
	var img := _image(DIR + name + ".webp")
	var civ := String(Data.roster[rid].civId)
	# a colour for the ruler himself comes before the one of his state ("" = the coat stays blue)
	var dress := dress_of(rid)
	var coat: String = _data.coats.get("%s.%s" % [dress, rid], _data.coats.get("%s.%s" % [dress, civ], ""))
	if coat != "" and ResourceLoader.exists(DIR + name + ".tint.webp"):
		_dye(img, _image(DIR + name + ".tint.webp"), Color(coat))
	var flag := flag_of(rid)
	if flag != null and _data.cloth.has(name):
		_hang(img, _hemmed(flag) if hem else flag, _data.cloth[name])
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The flag with a gold hem and a dark thread inside it; a pennant gets them along its own edge
static func _hemmed(flag: Image) -> Image:
	if is_shaped(flag):
		var out: Image = flag.duplicate()
		var w := flag.get_width()
		var h := flag.get_height()
		for y in h:
			for x in w:
				if flag.get_pixel(x, y).a < 0.5:
					continue
				var near := 9
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
					for r: int in [2, 5, 6]:
						var q: Vector2i = Vector2i(x, y) + d * r
						if r < near and (q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or flag.get_pixelv(q).a < 0.5):
							near = r
				if near == 5:
					out.set_pixel(x, y, Color("f0c04a"))
				elif near == 6:
					out.set_pixel(x, y, Color("6b3d14"))
		return out
	var img := Image.create_empty(FLAG_SIZE.x, FLAG_SIZE.y, false, Image.FORMAT_RGBA8)
	img.fill(Color("f0c04a"))
	img.fill_rect(Rect2i(8, 8, FLAG_SIZE.x - 16, FLAG_SIZE.y - 16), Color("6b3d14"))
	var inner := Rect2i(10, 10, FLAG_SIZE.x - 20, FLAG_SIZE.y - 20)
	img.blit_rect(flag, inner, inner.position)
	return img


## A pennant, two points, a raven banner, a vexillum: cut out along its own edge, in its own size
static func is_shaped(flag: Image) -> bool:
	return flag.get_size() != FLAG_SIZE


## The flag of a ruler for the buildings on the map: a pennant keeps its shape, the rest of the picture is clear
static func flag_texture(rid: String) -> Texture2D:
	var key := "flag:" + rid
	if not _made.has(key):
		var img: Image = flag_of(rid) if Data.roster.has(rid) else null
		if img != null:
			img = img.duplicate()
			if is_shaped(img):
				var k := minf(float(FLAG_SIZE.x) / img.get_width(), float(FLAG_SIZE.y) / img.get_height())
				img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
				var all := Image.create_empty(FLAG_SIZE.x, FLAG_SIZE.y, false, Image.FORMAT_RGBA8)
				all.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
				img = all
			img.generate_mipmaps()
		_made[key] = ImageTexture.create_from_image(img) if img != null else null
	return _made[key]


## The flag of a ruler: cut from his own portrait (art/king_flags), or the flag of his state
static func flag_of(rid: String) -> Image:
	_ensure()
	var from: String = _data.flags.get(rid, "")
	var path := "res://art/king_flags/%s.webp" % from if from != "" else "res://art/flags/%s.webp" % Data.roster[rid].civId
	if not _flags.has(path):
		var img: Image = null
		if ResourceLoader.exists(path):
			img = _image(path)
			# the state flags are bigger; a ruler's own flag of another size is one with a shape
			if img.get_size() != FLAG_SIZE and from == "":
				img.resize(FLAG_SIZE.x, FLAG_SIZE.y, Image.INTERPOLATE_LANCZOS)
		_flags[path] = img
	return _flags[path]


## Let go of the pictures made so far (tests go through all rulers)
static func forget() -> void:
	_made.clear()


static func _image(path: String) -> Image:
	var img: Image = (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	return img


static func _dye(img: Image, coat: Image, c: Color) -> void:
	var box := coat.get_used_rect()
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var m := coat.get_pixel(x, y)
			if m.a > 0.02:
				var p := img.get_pixel(x, y)
				var q := p.lerp(c * m.r, m.a)
				q.a = p.a
				img.set_pixel(x, y, q)


## Hang the flag on the cloth: column by column between its upper and lower edge, with soft folds.
## The outermost row stays, it is the drawn outline.
static func _hang(img: Image, flag: Image, cloth: Dictionary) -> void:
	var x0 := int(cloth.x)
	var top: Array = cloth.top
	var bottom: Array = cloth.bottom
	var n := top.size()
	if is_shaped(flag):
		_fly(img, flag, x0, top, bottom)
		return
	for i in range(1, n - 1):
		var a := int(top[i]) + 1
		var b := int(bottom[i]) - 1
		if b - a < 2:
			continue
		var u := float(i) / (n - 1)
		var fx := int(u * (FLAG_SIZE.x - 1))
		for y in range(a, b + 1):
			var v := float(y - a) / (b - a)
			var f := flag.get_pixel(fx, int(v * (FLAG_SIZE.y - 1)))
			var fold := 0.9 + 0.1 * sin(u * 11.0 + v * 2.5)
			img.set_pixel(x0 + i, y, Color(f.r * fold, f.g * fold, f.b * fold, img.get_pixel(x0 + i, y).a))


## A flag with a shape: the painted cloth goes, and the flag flies from the same place on the pole
static func _fly(img: Image, flag: Image, x0: int, top: Array, bottom: Array) -> void:
	var n := top.size()
	var high := 0
	for i in n + 4:
		var j := mini(i, n - 1)
		high = maxi(high, int(bottom[j]) - int(top[j]))
		for y in range(maxi(0, int(top[j]) - 3), mini(img.get_height(), int(bottom[j]) + 4)):
			if x0 + i < img.get_width():
				img.set_pixel(x0 + i, y, Color(0, 0, 0, 0))
	# as wide as the cloth was; a banner that hangs down may be longer than it
	var k := minf(float(n + 1) / flag.get_width(), 1.45 * high / flag.get_height())
	var f: Image = flag.duplicate()
	f.resize(maxi(4, int(flag.get_width() * k)), maxi(4, int(flag.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	img.blend_rect(f, Rect2i(Vector2i.ZERO, f.get_size()), Vector2i(x0 - 1, int(top[0])))
