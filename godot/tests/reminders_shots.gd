extends Node
## Phone notifications (scripts/reminders.gd): the plan's rules, the one question after the first game and the
## switch in Ayarlar. On a PC nothing shows; Reminders.force_ui shows them here as on a phone.
## SHOT_W=1080 SHOT_H=2340 xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/reminders_shots.tscn
## Rules: at most one a day, only 12:00–21:00 by the phone's clock, none 7 days after the app was last open,
## the day's reward only when not taken, the saved game 24 hours after the app was left.

const R := preload("res://scripts/reminders.gd")
const DAY := 86400
var OUT := _tmp_dir("godot_reminders")
var fails := 0
var checks := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1080
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 2340
	get_window().size = Vector2i(w, h)
	I18n.lang = OS.get_environment("SHOT_LANG") if OS.get_environment("SHOT_LANG") != "" else "az"
	_plan_checks()
	await _ui_checks()
	print("reminders_shots: %d checks, %d failed" % [checks, fails])
	get_tree().quit(1 if fails else 0)


func _ui_checks() -> void:
	var cfg := ConfigFile.new()
	cfg.load(R.CFG)
	var keep: Dictionary = {}
	for k in ["enabled", "asked", "system_asked"]:
		if cfg.has_section_key("notif", k):
			keep[k] = cfg.get_value("notif", k)
	if cfg.has_section("notif"):
		cfg.erase_section("notif")
	cfg.save(R.CFG)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.theme = UiKit.theme()
	add_child(host)
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.09, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg)
	await _frames(3)
	var rem: Reminders = App.reminders
	ok(rem != null, "App.reminders exists")
	# a PC: no switch, no question
	R.force_ui = false
	UiKit.open_settings(host, func(): pass)
	await _frames(6)
	ok(host.find_child("NotifSwitch", true, false) == null, "no switch on a PC")
	_close_all(host)
	rem.after_game(host)
	await _frames(3)
	ok(host.find_child("NotifAsk", true, false) == null, "no question on a PC")
	ok(not rem.asked(), "not marked asked on a PC")
	# as on a phone: the question after the first game, in one sentence
	R.force_ui = true
	rem.after_game(host)
	await _frames(6)
	var ask: Control = host.find_child("NotifAsk", true, false)
	ok(ask != null, "the question shows after the first game")
	if ask != null:
		await _shot("1_question")
		var view := get_viewport().get_visible_rect()
		var no: Control = ask.find_child("NotifNo", true, false)
		var yes: Control = ask.find_child("NotifYes", true, false)
		ok(no != null and yes != null, "two buttons")
		if no != null and yes != null:
			ok(view.encloses(no.get_global_rect()) and view.encloses(yes.get_global_rect()), "buttons on screen")
			ok(not no.get_global_rect().intersects(yes.get_global_rect()), "buttons do not overlap")
			for b in [no, yes]:
				ok(b.size.y >= 48, "button tall enough")
			_clipped(ask)
			# "Yox": off, and not asked again
			no.emit_signal("pressed")
			await _frames(4)
			ok(not rem.enabled(), "«Yox» switches them off")
	ok(rem.asked(), "marked asked")
	rem.after_game(host)
	await _frames(4)
	ok(host.find_child("NotifAsk", true, false) == null, "not asked a second time")
	# the switch in Ayarlar
	UiKit.open_settings(host, func(): pass)
	await _frames(8)
	var sw: Control = host.find_child("NotifSwitch", true, false)
	ok(sw != null, "the switch in Ayarlar")
	if sw != null:
		var sc: ScrollContainer = host.find_children("*", "ScrollContainer", true, false)[0]
		await _frames(2)
		sc.ensure_control_visible(sw)
		await _frames(4)
		await _shot("2_settings_off")
		_clipped(sw.get_parent())
		sw.emit_signal("pressed")
		await _frames(8)
		ok(rem.enabled(), "the switch turns them on")
		sw = host.find_child("NotifSwitch", true, false)
		if sw != null:
			sc = host.find_children("*", "ScrollContainer", true, false)[0]
			await _frames(2)
			sc.ensure_control_visible(sw)
			await _frames(4)
			await _shot("3_settings_on")
	_close_all(host)
	R.force_ui = false
	cfg = ConfigFile.new()
	cfg.load(R.CFG)
	if cfg.has_section("notif"):
		cfg.erase_section("notif")
	for k in keep:
		cfg.set_value("notif", k, keep[k])
	cfg.save(R.CFG)


func _close_all(host: Control) -> void:
	for c in host.get_children():
		if c is ColorRect and c.get_child_count() > 0:
			c.free()


## no label wider than its box (a cut word on a phone)
func _clipped(root: Node) -> void:
	for l in root.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
			var lf: Font = l.get_theme_font("font")
			var lw := lf.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			ok(lw <= l.size.x + 1.0, "label «%s» is cut short" % l.text)
		elif l.is_visible_in_tree() and l.autowrap_mode == TextServer.AUTOWRAP_OFF and l.clip_text == false:
			var need: float = l.get_minimum_size().x
			ok(l.size.x + 1.0 >= need, "label «%s» is cut" % l.text)
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text != "":
			var f: Font = b.get_theme_font("font")
			var fs: int = b.get_theme_font_size("font_size")
			var tw := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ok(tw <= b.size.x, "button «%s» text is cut" % b.text)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	get_viewport().get_texture().get_image().save_png(path)
	print("shot ", path)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


## unix time of a local date-time for a phone tz seconds ahead of UTC
func at(y: int, mo: int, d: int, h: int, mi: int, tz: int) -> int:
	return Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": d, "hour": h, "minute": mi, "second": 0}) - tz


func local_day(t: int, tz: int) -> int:
	return floori(float(t + tz) / DAY)


func local_hour(t: int, tz: int) -> float:
	return float(posmod(t + tz, DAY)) / 3600.0


func check_rules(p: Array, now: int, tz: int, label: String) -> void:
	var days := {}
	for n in p:
		var d := local_day(n.at, tz)
		ok(not days.has(d), label + ": two on one day")
		days[d] = true
		var h := local_hour(n.at, tz)
		ok(h >= 12.0 and h <= 21.0, label + ": outside 12:00-21:00 (%.2f)" % h)
		ok(n.at > now, label + ": in the past")
		ok(n.at < now + 7 * DAY, label + ": past 7 days")
	var ids := {}
	for n in p:
		ok(not ids.has(n.id), label + ": the same id twice")
		ids[n.id] = true


func _plan_checks() -> void:
	var tzs := [4 * 3600, 0, -5 * 3600, 3 * 3600, 5 * 3600 + 1800, -10 * 3600, 14 * 3600]
	# every hour and half-hour of two days, every case: the rules always hold
	for tz in tzs:
		for m in range(0, 48 * 60, 30):
			var now := at(2026, 12, 24, 0, 0, tz) + m * 60
			for li in [true, false]:
				for cl in [true, false]:
					for rnd in [0, 7]:
						check_rules(R.plan(now, tz, li, cl, rnd), now, tz, "tz %d +%dmin %s %s %d" % [tz, m, li, cl, rnd])
	var tz := 4 * 3600 # Baku
	# not signed in and no saved game: nothing
	ok(R.plan(at(2026, 12, 24, 10, 0, tz), tz, false, false, 0).is_empty(), "nothing to remind")
	# signed in, the reward not taken, morning: today 19:00, then one a day until the 7th day
	var now := at(2026, 12, 24, 10, 0, tz)
	var p := R.plan(now, tz, true, false, 0)
	ok(p.size() == 7, "7 daily ones (got %d)" % p.size())
	ok(p[0].at == at(2026, 12, 24, 19, 0, tz), "today at 19:00")
	ok(p.all(func(n): return n.kind == "daily"), "all the day's reward")
	# the reward taken today: from tomorrow
	p = R.plan(now, tz, true, true, 0)
	ok(p[0].at == at(2026, 12, 25, 19, 0, tz), "taken today: tomorrow 19:00")
	# left at 22:00: nothing today
	now = at(2026, 12, 24, 22, 0, tz)
	p = R.plan(now, tz, true, false, 0)
	ok(p[0].at == at(2026, 12, 25, 19, 0, tz), "left at night: tomorrow")
	# a saved game in round 12, left at 15:00: tomorrow 19:00 «round 12», no reward line that day
	now = at(2026, 12, 24, 15, 0, tz)
	p = R.plan(now, tz, true, false, 12)
	ok(p[0].kind == "daily" and p[0].at == at(2026, 12, 24, 19, 0, tz), "today the reward")
	ok(p[1].kind == "game" and p[1].round == 12 and p[1].at == at(2026, 12, 25, 19, 0, tz), "tomorrow the game")
	ok(p.filter(func(n): return n.kind == "game").size() == 1, "the game once")
	# left at 20:30: the game the next day at 20:30 (24 hours), inside the window
	now = at(2026, 12, 24, 20, 30, tz)
	p = R.plan(now, tz, false, false, 3)
	ok(p.size() == 1 and p[0].kind == "game" and p[0].at == now + DAY, "game 24 h later at 20:30")
	# left at 21:30: 24 hours later is after 21:00, so the day after at 19:00
	now = at(2026, 12, 24, 21, 30, tz)
	p = R.plan(now, tz, false, false, 3)
	ok(p.size() == 1 and p[0].at == at(2026, 12, 26, 19, 0, tz), "game after the window: the next day")
	# not more than one a day, the main rule, said once more plainly
	now = at(2026, 12, 24, 11, 0, tz)
	p = R.plan(now, tz, true, false, 5)
	var per_day := {}
	for n in p:
		per_day[local_day(n.at, tz)] = per_day.get(local_day(n.at, tz), 0) + 1
	ok(per_day.values().all(func(c): return c == 1), "gündə 1 bildirişdən çox planlanmır")
	# the ids tell the kind (a tap opens the right screen)
	ok(R.kind_of(R.ID_BASE + 3) == "daily" and R.kind_of(R.GAME_BASE + 1) == "game" and R.kind_of(5) == "", "kind of id")
	# a PC or the web: no plugin, nothing happens
	ok(not R.supported(), "not supported off Android")
