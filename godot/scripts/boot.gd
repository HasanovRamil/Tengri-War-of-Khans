extends Node
## Autoload "Boot" — must stay FIRST in the autoload list.
##
## Windows, macOS (and Linux) self-update. The installed game is Tengri.exe + Tengri.pck (on a Mac the .app). CI publishes
## every main build on the server (/desktop/godot/version.json + tengri-<build>.pck). A newer
## build is downloaded in the background into user://update/, checked (sha256) and loaded on
## the next start: _init() runs before every other autoload, so the whole game — scripts, scenes,
## texts — comes from the new pack.
##
## A pack can only replace files. When a build changes the engine, the autoload list or the
## global classes, its "base" differs: then the bar offers the new installer instead.
##
## Keep this script free of class_name references: those would load the old scripts before
## the new pack is mounted.

const DIR := "user://update/"
const CURRENT := "user://update/current.json"

## build number and base of the game that is running (0 = a dev run from the editor)
var build := 0
var base := ""
## build number of the installed (built-in) pack
var built_in := 0

var _bar: CanvasLayer
var _offer := {}


func _init() -> void:
	var own := _read_json("res://build.json")
	built_in = int(own.get("build", 0))
	build = built_in
	base = str(own.get("base", ""))
	if not _can_update():
		return
	var cur := _read_json(CURRENT)
	var b := int(cur.get("build", 0))
	var pck := DIR + "tengri-%d.pck" % b
	if b > built_in and str(cur.get("base", "")) == base and FileAccess.file_exists(pck):
		if ProjectSettings.load_resource_pack(pck, true):
			build = b
		else:
			push_warning("update pack %d did not load" % b)


func _ready() -> void:
	if not _can_update():
		return
	# a reinstall (newer built-in game) makes downloaded packs useless
	if build == built_in:
		_clean(-1)
	_check.call_deferred()


## Only an exported desktop game updates itself; the editor, tests, phones and the web do not
static func _can_update() -> bool:
	if OS.get_environment("TENGRI_UPDATE_TEST") == "1":
		return true
	return OS.has_feature("pc") and OS.has_feature("template") and not OS.has_feature("web")


func server() -> String:
	var s := OS.get_environment("TENGRI_UPDATE_BASE")
	return s if s != "" else "https://api.ocaq.net/ramilisaugur/desktop/godot"


func _check() -> void:
	var v = await _get_json(server() + "/version.json?t=%d" % Time.get_unix_time_from_system())
	if typeof(v) != TYPE_DICTIONARY or int(v.get("build", 0)) <= build:
		return
	if str(v.get("base", "")) != base:
		# the engine or the game's skeleton changed: only a new installer brings it
		var file := str(v.get("mac", "")) if OS.get_name() == "macOS" else str(v.get("installer", "Tengri-Setup.exe"))
		if file == "":
			return
		_offer = {"kind": "installer", "url": file if file.begins_with("https://") else server() + "/" + file}
		_show()
		return
	var ok := await _download(v)
	if ok:
		_offer = {"kind": "restart"}
		_show()


func _download(v: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(DIR)
	var b := int(v.build)
	var path := DIR + "tengri-%d.pck" % b
	var req := HTTPRequest.new()
	req.download_file = path + ".part"
	req.use_threads = true
	add_child(req)
	if req.request(server() + "/" + str(v.get("pck", "tengri-%d.pck" % b))) != OK:
		req.queue_free()
		return false
	var res: Array = await req.request_completed
	req.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".part"))
		return false
	if FileAccess.get_sha256(path + ".part") != str(v.get("sha256", "")):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".part"))
		return false
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".part"), ProjectSettings.globalize_path(path))
	var f := FileAccess.open(CURRENT, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"build": b, "base": base}))
	f.close()
	_clean(b)
	return true


## Remove downloaded packs except `keep` (-1: all)
func _clean(keep: int) -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	for f in d.get_files():
		if f.begins_with("tengri-") and f != "tengri-%d.pck" % keep:
			d.remove(f)
	if keep < 0 and FileAccess.file_exists(CURRENT):
		d.remove("current.json")


func _get_json(url: String):
	var req := HTTPRequest.new()
	req.timeout = 15
	add_child(req)
	if req.request(url) != OK:
		req.queue_free()
		return null
	var res: Array = await req.request_completed
	req.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS or res[1] != 200:
		return null
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if typeof(v) == TYPE_DICTIONARY else {}


# ---------- the bar on top of every screen ----------

const WORDS := {
	"az": {"restart": "Yeni versiya hazırdır", "restart_btn": "Yenidən başlat", "installer": "Yeni versiya var", "installer_btn": "Yüklə"},
	"tr": {"restart": "Yeni sürüm hazır", "restart_btn": "Yeniden başlat", "installer": "Yeni sürüm var", "installer_btn": "İndir"},
	"en": {"restart": "A new version is ready", "restart_btn": "Restart", "installer": "A new version is out", "installer_btn": "Download"},
	"ru": {"restart": "Новая версия готова", "restart_btn": "Перезапустить", "installer": "Есть новая версия", "installer_btn": "Скачать"},
}


func _show() -> void:
	if _bar != null:
		_bar.queue_free()
	# the game's language (looked up now, by path: the pack is mounted by this time)
	var w: Dictionary = WORDS.get(load("res://scripts/i18n.gd").lang, WORDS.az)
	var kind: String = _offer.kind
	_bar = CanvasLayer.new()
	_bar.layer = 100
	add_child(_bar)
	var row := PanelContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.2, 0.96)
	sb.border_color = Color("3a4178")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 18
	sb.content_margin_right = 8
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	row.add_theme_stylebox_override("panel", sb)
	_bar.add_child(row)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	row.add_child(h)
	var msg := Label.new()
	msg.text = "✨ " + str(w[kind])
	msg.add_theme_color_override("font_color", Color("f3e9d2"))
	msg.add_theme_font_size_override("font_size", 20)
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(msg)
	var btn := Button.new()
	btn.text = str(w[kind + "_btn"])
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", Color("1d1733"))
	btn.add_theme_color_override("font_hover_color", Color("1d1733"))
	btn.add_theme_color_override("font_pressed_color", Color("1d1733"))
	for st in ["normal", "hover", "pressed", "focus"]:
		var b := StyleBoxFlat.new()
		b.bg_color = Color("e9b949") if st != "hover" else Color("f2c862")
		b.set_corner_radius_all(10)
		b.content_margin_left = 16
		b.content_margin_right = 16
		b.content_margin_top = 6
		b.content_margin_bottom = 6
		btn.add_theme_stylebox_override(st, b)
	btn.pressed.connect(_act)
	h.add_child(btn)
	var close := Button.new()
	close.text = "✕"
	close.flat = true
	close.add_theme_color_override("font_color", Color("a3a8c6"))
	close.pressed.connect(func(): _bar.queue_free(); _bar = null)
	h.add_child(close)


func _act() -> void:
	if _offer.get("kind") == "installer":
		OS.shell_open(_offer.url)
		return
	# start the game again: Boot._init mounts the new pack before anything else loads
	OS.create_process(OS.get_executable_path(), OS.get_cmdline_user_args())
	get_tree().quit()
