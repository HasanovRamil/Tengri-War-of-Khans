extends Node
## Autoload "Layout": the game on a PC screen.
##
## The screens are laid out for a phone (720x1280). In a wide window (Windows, a desktop browser)
## that made everything tiny and stretched the menus across the whole width. Here:
## - landscape windows use a 1600x1000 base size, so text and HUD stay crisp and compact on PC;
## - the PC home screen uses the full monitor width; other menu screens stay in a centred column;
## - on a PC the home screen has an "Oyundan çıx" icon and a fullscreen switch beside the sound
##   icons; F11 / Alt+Enter toggle fullscreen and Esc leaves it;
## - on Windows the window opens at 1280x800 (or where the player left it) and is remembered.

const LANDSCAPE := Vector2i(1600, 1000)
const PORTRAIT := Vector2i(720, 1280)
## widest a menu column gets (base pixels)
const COLUMN := 960
const SETTINGS := "user://settings.cfg"

var _scene: Node
var _bg: CanvasLayer
var _prev_size := Vector2i(1280, 800)

## fullscreen switched on or off (the home screen redraws its switch)
signal fullscreen_changed


func _ready() -> void:
	_bg = CanvasLayer.new()
	_bg.layer = -100
	var c := ColorRect.new()
	c.color = Color("100a06")
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(c)
	add_child(_bg)
	if is_pc():
		_restore_window()
	get_tree().root.size_changed.connect(_fit)
	_fit()


## A desktop game (Windows, Linux, macOS) – not a phone and not the browser
## (TENGRI_AS_PHONE=1 shows a PC build as a phone: the screenshots of the phone screens)
static func is_pc() -> bool:
	if OS.get_environment("TENGRI_AS_PHONE") == "1":
		return false
	return OS.has_feature("pc") and not OS.has_feature("web")


## Rewarded video ads run only in the phone apps (AdMob on Android and iOS). The PC, browser and
## itch.io builds show no ads and no "watch a video" offer. TENGRI_AS_PHONE=1 counts as a phone.
static func has_ads() -> bool:
	if OS.get_environment("TENGRI_AS_PHONE") == "1":
		return true
	return OS.has_feature("android") or OS.has_feature("ios")


## the name of the mode where friends take turns on one phone or PC
static func one_device() -> String:
	return "Bir cihazda"


func _input(e: InputEvent) -> void:
	if not is_pc():
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif e.keycode == KEY_ESCAPE and is_fullscreen():
			# Esc leaves fullscreen first; in a window it does what the screen uses it for
			toggle_fullscreen()
			get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	var s := get_tree().current_scene
	if s != _scene:
		_scene = s
		_fit()


func _fit() -> void:
	var root := get_tree().root
	var wide := root.size.x > root.size.y
	root.content_scale_size = LANDSCAPE if wide else PORTRAIT
	var s := get_tree().current_scene
	var menu := s is Control and not s.scene_file_path.ends_with("/game.tscn")
	_bg.visible = menu or s == null
	if not menu:
		return
	var c := s as Control
	var w := root.get_visible_rect().size.x
	# The home screen has a full-bleed background image. Keep its root full-screen
	# on PC while its buttons remain centred by Home's own layout.
	# The menu-frame screens (UiKit.nav_frame: side menu + content) mark themselves "full_width".
	var full_width_menu := s.scene_file_path.ends_with("/home.tscn") or c.has_meta("full_width")
	if wide and w > COLUMN and not full_width_menu:
		c.set_anchors_preset(Control.PRESET_CENTER_TOP)
		c.anchor_bottom = 1.0
		c.offset_left = -COLUMN / 2.0
		c.offset_right = COLUMN / 2.0
		c.offset_top = 0
		c.offset_bottom = 0
	else:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---------- PC: fullscreen and quit (the home screen has the buttons) ----------


func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_fullscreen() -> void:
	var win := get_window()
	if is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		win.size = _prev_size
	else:
		if win.mode == Window.MODE_WINDOWED:
			_prev_size = win.size
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	fullscreen_changed.emit()


func quit_game() -> void:
	if _to_background():
		return
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


## Android: the game goes to the background, like the Home button, and the system closes it when it needs the memory.
## Quitting the engine there can crash: its render thread may still draw while the process is being taken down (SIGABRT,
## "destroyed mutex", in Play's crash reports up to build 2436). The save, the reminders and the analytics are written
## by NOTIFICATION_APPLICATION_PAUSED, which follows. False = not on Android, or Android refused: quit as before.
func _to_background() -> bool:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return false
	return activity.moveTaskToBack(true) == true


# ---------- the window on a PC ----------


func _restore_window() -> void:
	var win := get_window()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	var screen := DisplayServer.window_get_current_screen()
	var area := DisplayServer.screen_get_usable_rect(screen)
	var size: Vector2i = cfg.get_value("window", "size", Vector2i(1280, 800))
	size = size.clamp(Vector2i(640, 480), area.size)
	_prev_size = size
	win.min_size = Vector2i(640, 480)
	win.size = size
	var pos = cfg.get_value("window", "position") if cfg.has_section_key("window", "position") else null
	# a screen smaller than the 40 px margins (or none at all, when run without a window) has no room for a saved place
	var inner := Rect2i(area).grow(-40)
	if pos is Vector2i and inner.size.x > 0 and inner.size.y > 0 and inner.has_point(pos + Vector2i(40, 40)):
		win.position = pos
	else:
		win.position = area.position + (area.size - size) / 2
	if cfg.get_value("window", "fullscreen", false):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif cfg.get_value("window", "maximized", false):
		win.mode = Window.MODE_MAXIMIZED


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_pc():
		var win := get_window()
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		var fs := is_fullscreen()
		var maxed := win.mode == Window.MODE_MAXIMIZED
		cfg.set_value("window", "fullscreen", fs)
		cfg.set_value("window", "maximized", maxed and not fs)
		if not fs and not maxed and win.mode == Window.MODE_WINDOWED:
			cfg.set_value("window", "size", win.size)
			cfg.set_value("window", "position", win.position)
		cfg.save(SETTINGS)