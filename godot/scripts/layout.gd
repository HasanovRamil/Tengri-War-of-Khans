extends Node
## Autoload "Layout": the game on a PC screen.
##
## The screens are laid out for a phone (720x1280). In a wide window (Windows, a desktop browser)
## that made everything tiny and stretched the menus across the whole width. Here:
## - landscape windows use a 1600x1000 base size, so text and HUD stay crisp and compact on PC;
## - the PC home screen uses the full monitor width; other menu screens stay in a centred column;
## - on Windows/PC a compact top-right window bar gives Minimize (—), Fullscreen (⛶ / F11) and Quit (✕);
##   it stays hidden and slides in only when the mouse touches the top edge of the screen (as in most games);
## - on Windows the window opens at 1280x800 (or where the player left it) and is remembered.

const LANDSCAPE := Vector2i(1600, 1000)
const PORTRAIT := Vector2i(720, 1280)
## widest a menu column gets (base pixels)
const COLUMN := 960
const SETTINGS := "user://settings.cfg"

var _scene: Node
var _bg: CanvasLayer
var _pc_bar: CanvasLayer
var _pc_box: Control ## the buttons of the window bar (hidden until the mouse is at the top edge)
var _pc_shown := false
var _pc_away := 0.0
var _fs_btn: Button
var _prev_size := Vector2i(1280, 800)


func _ready() -> void:
	_bg = CanvasLayer.new()
	_bg.layer = -100
	var c := ColorRect.new()
	c.color = Color("121733")
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(c)
	add_child(_bg)
	if is_pc():
		_restore_window()
		_build_pc_controls()
	get_tree().root.size_changed.connect(_fit)
	_fit()


## A desktop game (Windows, Linux, macOS) – not a phone and not the browser
static func is_pc() -> bool:
	return OS.has_feature("pc") and not OS.has_feature("web")


## "Bir telefonda" on phones, "Bir kompüterdə" on a PC
static func one_device() -> String:
	return "Bir kompüterdə" if is_pc() else "Bir telefonda"


func _input(e: InputEvent) -> void:
	if not is_pc():
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	_auto_hide_bar(_d)
	var s := get_tree().current_scene
	if s != _scene:
		_scene = s
		_fit()


func _fit() -> void:
	var root := get_tree().root
	var wide := root.size.x > root.size.y
	root.content_scale_size = LANDSCAPE if wide else PORTRAIT
	_sync_fs_icon()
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


# ---------- PC window controls: Minimize, Fullscreen, Quit ----------


func _build_pc_controls() -> void:
	_pc_bar = CanvasLayer.new()
	_pc_bar.layer = 95
	add_child(_pc_bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	h.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pc_bar.add_child(h)
	_pc_box = h
	h.modulate.a = 0.0
	h.visible = false
	h.add_child(_win_btn("—", "Kiçilt", minimize_window))
	_fs_btn = _win_btn("⛶", "Tam ekran (F11)", toggle_fullscreen)
	h.add_child(_fs_btn)
	h.add_child(_win_btn("✕", "Çıxış", quit_game, true))
	_sync_fs_icon()


## The window bar shows while the mouse is at the very top of the screen (or over the bar) and
## hides again a moment after it leaves
func _auto_hide_bar(delta: float) -> void:
	if _pc_box == null:
		return
	var y := get_viewport().get_mouse_position().y
	var over := _pc_box.visible and _pc_box.get_global_rect().grow(12).has_point(get_viewport().get_mouse_position())
	if y <= 6.0 or over:
		_pc_away = 0.0
		if not _pc_shown:
			_pc_shown = true
			_pc_box.visible = true
			create_tween().tween_property(_pc_box, "modulate:a", 1.0, 0.15)
	elif _pc_shown:
		_pc_away += delta
		if _pc_away > 0.8:
			_pc_shown = false
			var tw := create_tween()
			tw.tween_property(_pc_box, "modulate:a", 0.0, 0.2)
			tw.tween_callback(func(): if not _pc_shown: _pc_box.visible = false)


func _win_btn(txt: String, tip: String, cb: Callable, danger := false) -> Button:
	var b := Button.new()
	b.text = txt
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(34, 30)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", Color("f3e9d2"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		if danger:
			sb.bg_color = Color("d0453a") if st != "normal" else Color(0.55, 0.16, 0.16, 0.85)
		else:
			sb.bg_color = Color(0.16, 0.2, 0.37, 0.92) if st != "normal" else Color(0.07, 0.09, 0.2, 0.82)
		sb.border_color = Color(0.91, 0.72, 0.28, 0.28)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	return b


func _is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _sync_fs_icon() -> void:
	if _fs_btn != null:
		_fs_btn.text = "❐" if _is_fullscreen() else "⛶"
		_fs_btn.tooltip_text = "Pəncərə modu (F11)" if _is_fullscreen() else "Tam ekran (F11)"


func minimize_window() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


func toggle_fullscreen() -> void:
	var win := get_window()
	if _is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		win.size = _prev_size
	else:
		if win.mode == Window.MODE_WINDOWED:
			_prev_size = win.size
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_sync_fs_icon()


func quit_game() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()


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
	if pos is Vector2i and Rect2i(area).grow(-40).has_point(pos + Vector2i(40, 40)):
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
		var fs := _is_fullscreen()
		var maxed := win.mode == Window.MODE_MAXIMIZED
		cfg.set_value("window", "fullscreen", fs)
		cfg.set_value("window", "maximized", maxed and not fs)
		if not fs and not maxed and win.mode == Window.MODE_WINDOWED:
			cfg.set_value("window", "size", win.size)
			cfg.set_value("window", "position", win.position)
		cfg.save(SETTINGS)