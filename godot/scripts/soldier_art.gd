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
		_made[unit_type] = _make(rid, like if ResourceLoader.exists(DIR + like + ".webp") else unit_type)
	return _made[unit_type]


static func royal_kind(unit_type: String) -> String:
	_ensure()
	return String(_data.royal.get(unit_type, ""))


## The picture of a common soldier of this ruler, null when his set has none
static func picture(rid: String, type: String) -> Texture2D:
	_ensure()
	if not _set_of.has(rid):
		return null
	var key := rid + "|" + type
	if not _made.has(key):
		var dress: String = _set_of[rid]
		if Rules.is_naval(type):
			dress = _data.fleets.get(dress, dress)
		dress = _data.wear.get(rid, {}).get(type, dress)
		_made[key] = _make(rid, "%s_%s" % [dress, type])
	return _made[key]


static func _make(rid: String, name: String) -> Texture2D:
	if not ResourceLoader.exists(DIR + name + ".webp"):
		return null
	var img := _image(DIR + name + ".webp")
	var civ := String(Data.roster[rid].civId)
	# a colour for the ruler himself comes before the one of his state ("" = the coat stays blue)
	var dress := String(_set_of.get(rid, ""))
	var coat: String = _data.coats.get("%s.%s" % [dress, rid], _data.coats.get("%s.%s" % [dress, civ], ""))
	if coat != "" and ResourceLoader.exists(DIR + name + ".tint.webp"):
		_dye(img, _image(DIR + name + ".tint.webp"), Color(coat))
	var flag := flag_of(rid)
	if flag != null and _data.cloth.has(name):
		_hang(img, flag, _data.cloth[name])
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The flag of a ruler: cut from his own portrait (art/king_flags), or the flag of his state
static func flag_of(rid: String) -> Image:
	_ensure()
	var from: String = _data.flags.get(rid, "")
	var path := "res://art/king_flags/%s.webp" % from if from != "" else "res://art/flags/%s.webp" % Data.roster[rid].civId
	if not _flags.has(path):
		var img: Image = null
		if ResourceLoader.exists(path):
			img = _image(path)
			if img.get_size() != FLAG_SIZE:
				img.resize(FLAG_SIZE.x, FLAG_SIZE.y, Image.INTERPOLATE_LANCZOS)
		_flags[path] = img
	return _flags[path]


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
