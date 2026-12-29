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
## Android cannot load packs: there a new build is a new APK/AAB. The Play Store game asks Play itself
## (in-app updates, addons/play_update) whether an update is out for this player and offers "Yenilə" (the Play
## Store page) only then: a build still in Google's review, or not rolled out to this player, shows nothing.
## Only when Play cannot be asked does it go by the server (/api/app-version `android`, the build that counts as
## live on Play). The debug APK (net.ocaq.tengri.godot, installed by hand) follows every main build (`latest`)
## and offers the newest APK of the android-latest release.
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
## when the last check ran (ticks, ms): a game left open asks again when it comes back to the front
var _checked_at := -1
const RECHECK_MS := 15 * 60 * 1000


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
	if _android_notice():
		_check_android.call_deferred()
		return
	if not _can_update():
		return
	# a reinstall (newer built-in game) makes downloaded packs useless
	# (and a pack that was still running when the next one came goes now)
	_clean(-1 if build == built_in else build)
	_check.call_deferred()


## Only an exported desktop game updates itself; the editor, tests, phones and the web do not
static func _can_update() -> bool:
	if OS.get_environment("TENGRI_UPDATE_TEST") == "1":
		return true
	return OS.has_feature("pc") and OS.has_feature("template") and not OS.has_feature("web")


## An exported Android game (not a dev run: CI stamps the build number) only shows a notice
static func _android_notice() -> bool:
	if OS.get_environment("TENGRI_UPDATE_TEST") == "android":
		return true
	return OS.has_feature("android") and OS.has_feature("template")


## the game's server on the official domain: the same as Net.DEFAULT_SERVER (net.gd), written out because this
## script must not load other scripts before a new pack is mounted
const SERVER := "https://tengriwarofkhans.com"
const PLAY_URL := "https://play.google.com/store/apps/details?id=net.ocaq.tengri"
const APK_URL := "https://github.com/HasanovRamil/Tengri-War-of-Khans/releases/download/android-latest/tengri.apk"


## the debug APK (its own package, installed by hand next to the Play Store game)
static func _is_debug_apk() -> bool:
	var env := OS.get_environment("TENGRI_UPDATE_APK")
	if env != "":
		return env == "1"
	return OS.get_user_data_dir().contains("net.ocaq.tengri.godot")


## Back in front (a phone wakes the app, a PC window gets focus) after a while: look for a newer build again
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_RESUMED and what != NOTIFICATION_APPLICATION_FOCUS_IN:
		return
	if _checked_at < 0 or not _offer.is_empty() or Time.get_ticks_msec() - _checked_at < RECHECK_MS:
		return
	if _android_notice():
		_check_android()
	elif _can_update():
		_check()


func _check_android() -> void:
	_checked_at = Time.get_ticks_msec()
	if build <= 0 and OS.get_environment("TENGRI_UPDATE_TEST") != "android":
		return
	var api := OS.get_environment("TENGRI_SERVER")
	if api == "":
		api = SERVER
	var apk := _is_debug_apk()
	if not apk:
		# Play knows best: what it offers this player right now
		var play := await _play_update()
		if play != PLAY_UNKNOWN:
			if play == PLAY_AVAILABLE:
				_offer = {"kind": "update", "url": PLAY_URL}
				_show()
			return
	var v = await _get_json(api + "/api/app-version?t=%d" % Time.get_unix_time_from_system())
	if typeof(v) != TYPE_DICTIONARY:
		return
	# the APK follows every main build; the Play game only builds already live on Play
	var want := int(v.get("latest", 0)) if apk else int(v.get("android", 0))
	if want <= build:
		return
	_offer = {"kind": "update", "url": APK_URL if apk else PLAY_URL}
	_show()


enum { PLAY_UNKNOWN, PLAY_NONE, PLAY_AVAILABLE }
## Play Core's UpdateAvailability.UPDATE_AVAILABLE
const _UPDATE_AVAILABLE := 2
const PLAY_WAIT_MS := 15000


## Asks Google Play whether it offers this player a newer build (AppUpdateManager.getAppUpdateInfo, through
## JavaClassWrapper: the library is added to the Play build by addons/play_update). PLAY_UNKNOWN when Play cannot
## be asked: not on Android, the library missing (an older export, the debug APK), no Play Store, no answer.
## TENGRI_PLAY_UPDATE=available|none|unknown stands in for Play in tests.
func _play_update() -> int:
	match OS.get_environment("TENGRI_PLAY_UPDATE"):
		"available":
			return PLAY_AVAILABLE
		"none":
			return PLAY_NONE
		"unknown":
			return PLAY_UNKNOWN
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return PLAY_UNKNOWN
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var factory = JavaClassWrapper.wrap("com.google.android.play.core.appupdate.AppUpdateManagerFactory")
	if activity == null or factory == null:
		return PLAY_UNKNOWN
	var manager = factory.create(activity)
	if manager == null:
		return PLAY_UNKNOWN
	var task = manager.getAppUpdateInfo()
	if task == null:
		return PLAY_UNKNOWN
	# a Play Core Task: there is no callback through JavaClassWrapper, so look until it is done
	var until := Time.get_ticks_msec() + PLAY_WAIT_MS
	while not task.isComplete():
		if Time.get_ticks_msec() > until:
			return PLAY_UNKNOWN
		await get_tree().create_timer(0.25).timeout
	if not task.isSuccessful():
		return PLAY_UNKNOWN
	var info = task.getResult()
	if info == null:
		return PLAY_UNKNOWN
	if int(info.updateAvailability()) == _UPDATE_AVAILABLE and int(info.availableVersionCode()) > build:
		return PLAY_AVAILABLE
	return PLAY_NONE


func server() -> String:
	var s := OS.get_environment("TENGRI_UPDATE_BASE")
	return s if s != "" else SERVER + "/desktop/godot"


func _check() -> void:
	_checked_at = Time.get_ticks_msec()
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


## Remove downloaded packs except `keep` (-1: all) and the one this game is running from: Godot opens the pack again
## for every picture, sound and screen it loads, so without it the running game could load nothing more (it closed or
## stood still some time after a new version had come in the background). The next start removes it.
func _clean(keep: int) -> void:
	var d := DirAccess.open(DIR)
	if d == null:
		return
	for f in d.get_files():
		if f.begins_with("tengri-") and f != "tengri-%d.pck" % keep and (build == built_in or f != "tengri-%d.pck" % build):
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
	"az": {"restart": "Yeni versiya hazırdır", "restart_btn": "Yenidən başlat", "installer": "Yeni versiya var", "installer_btn": "Yüklə", "update": "Yeni versiya var", "update_btn": "Yenilə"},
	"tr": {"restart": "Yeni sürüm hazır", "restart_btn": "Yeniden başlat", "installer": "Yeni sürüm var", "installer_btn": "İndir", "update": "Yeni sürüm var", "update_btn": "Güncelle"},
	"en": {"restart": "A new version is ready", "restart_btn": "Restart", "installer": "A new version is out", "installer_btn": "Download", "update": "A new version is out", "update_btn": "Update"},
	"ru": {"restart": "Новая версия готова", "restart_btn": "Перезапустить", "installer": "Есть новая версия", "installer_btn": "Скачать", "update": "Есть новая версия", "update_btn": "Обновить"},
	"es": {"restart": "Hay una nueva versión lista", "restart_btn": "Reiniciar", "installer": "Hay una nueva versión", "installer_btn": "Descargar", "update": "Hay una nueva versión", "update_btn": "Actualizar"},
	"pt": {"restart": "Uma nova versão está pronta", "restart_btn": "Reiniciar", "installer": "Há uma nova versão", "installer_btn": "Baixar", "update": "Há uma nova versão", "update_btn": "Atualizar"},
	"de": {"restart": "Eine neue Version ist bereit", "restart_btn": "Neu starten", "installer": "Eine neue Version ist da", "installer_btn": "Herunterladen", "update": "Eine neue Version ist da", "update_btn": "Aktualisieren"},
	"fr": {"restart": "Une nouvelle version est prête", "restart_btn": "Redémarrer", "installer": "Une nouvelle version est disponible", "installer_btn": "Télécharger", "update": "Une nouvelle version est disponible", "update_btn": "Mettre à jour"},
	"id": {"restart": "Versi baru sudah siap", "restart_btn": "Mulai ulang", "installer": "Ada versi baru", "installer_btn": "Unduh", "update": "Ada versi baru", "update_btn": "Perbarui"},
	"zh": {"restart": "新版本已就绪", "restart_btn": "重新启动", "installer": "有新版本", "installer_btn": "下载", "update": "有新版本", "update_btn": "更新"},
	"ja": {"restart": "新しいバージョンの準備ができました", "restart_btn": "再起動", "installer": "新しいバージョンがあります", "installer_btn": "ダウンロード", "update": "新しいバージョンがあります", "update_btn": "アップデート"},
	"ko": {"restart": "새 버전이 준비됐어요", "restart_btn": "다시 시작", "installer": "새 버전이 나왔어요", "installer_btn": "다운로드", "update": "새 버전이 나왔어요", "update_btn": "업데이트"},
}


func _show() -> void:
	if _bar != null:
		_bar.queue_free()
	# the game's language (looked up now, by path: the pack is mounted by this time)
	var gl: String = load("res://scripts/i18n.gd").lang
	var w: Dictionary = WORDS.get(gl, WORDS.az if gl == "az" else WORDS.en)
	var kind: String = _offer.kind
	_bar = CanvasLayer.new()
	_bar.layer = 100
	add_child(_bar)
	# the look of ui/tg.gd, written out: this script names no other script of the game
	var vs := get_viewport().get_visible_rect().size
	var u := vs.y / 620.0 if vs.x > vs.y * 1.15 else minf(vs.x / 390.0, vs.y / 640.0)
	var row := PanelContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, int(10 * u))
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0f3540")
	sb.border_color = Color("ebc470")
	sb.border_width_top = roundi(3 * u)
	sb.content_margin_left = 14 * u
	sb.content_margin_right = 4 * u
	sb.content_margin_top = 7 * u
	sb.content_margin_bottom = 7 * u
	row.add_theme_stylebox_override("panel", sb)
	_bar.add_child(row)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(9 * u))
	row.add_child(h)
	var heavy: Font = load("res://fonts/AlegreyaSans_800ExtraBold.ttf") if ResourceLoader.exists("res://fonts/AlegreyaSans_800ExtraBold.ttf") else null
	var msg := Label.new()
	msg.text = str(w[kind])
	msg.add_theme_color_override("font_color", Color("f7eacb"))
	msg.add_theme_font_size_override("font_size", roundi(17 * u))
	msg.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(msg)
	var btn := Button.new()
	btn.text = str(w[kind + "_btn"])
	btn.custom_minimum_size.y = 44 * u
	btn.add_theme_font_size_override("font_size", roundi(17 * u))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(c, Color("2b1608"))
	for st in ["normal", "hover", "pressed", "focus"]:
		var b := StyleBoxFlat.new()
		b.bg_color = Color("e5ae48") if st != "hover" else Color("f7d179")
		b.border_color = Color("8f5718")
		b.border_width_bottom = roundi(4 * u)
		b.content_margin_left = 14 * u
		b.content_margin_right = 14 * u
		btn.add_theme_stylebox_override(st, b)
	btn.pressed.connect(_act)
	h.add_child(btn)
	for x in [msg, btn]:
		x.add_theme_constant_override("outline_size", 0)
		if heavy != null:
			x.add_theme_font_override("font", heavy)
	var close := Button.new()
	close.flat = true
	close.custom_minimum_size = Vector2(44, 44) * u
	close.draw.connect(func():
		var m := close.size / 2.0
		var d := 7.0 * u
		close.draw_line(m - Vector2(d, d), m + Vector2(d, d), Color("a9c6c4"), 3.0 * u, true)
		close.draw_line(m + Vector2(-d, d), m + Vector2(d, -d), Color("a9c6c4"), 3.0 * u, true))
	close.pressed.connect(func(): _bar.queue_free(); _bar = null)
	h.add_child(close)


func _act() -> void:
	if _offer.get("kind") in ["installer", "update"]:
		OS.shell_open(_offer.url)
		return
	# start the game again: Boot._init mounts the new pack before anything else loads
	OS.create_process(OS.get_executable_path(), OS.get_cmdline_user_args())
	get_tree().quit()
