extends Node
## The privacy rules at sign-up (scripts/ui/privacy.gd, scripts/account.gd): «Qaydaları oxudum və qəbul edirəm».
## Checks that the text is there in every language, that «Kodu göndər» does not sign up until the box is ticked,
## that a tap on the words ticks the box, that «Qaydaları» opens the rules and «Oxudum, qəbul edirəm» there ticks
## it, that «Bağla» does not; the window an old account must answer (no ✕, a tap outside does nothing, an error
## keeps it open) and the line in Ayarlar. Saves shots:
## xvfb-run -a godot --path godot --rendering-driver opengl3 res://tests/privacy_shots.tscn
const Privacy := preload("res://scripts/ui/privacy.gd")
const StoreScript := preload("res://scripts/store.gd")
const Age := preload("res://scripts/ui/age.gd")
const Report := preload("res://scripts/ui/report.gd")

var OUT := _tmp_dir("godot_privacy")
var acc: Control
var failed := 0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var w := int(OS.get_environment("SHOT_W")) if OS.get_environment("SHOT_W") != "" else 1080
	var h := int(OS.get_environment("SHOT_H")) if OS.get_environment("SHOT_H") != "" else 2340
	get_window().size = Vector2i(w, h)
	I18n.lang = OS.get_environment("SHOT_LANG") if OS.get_environment("SHOT_LANG") != "" else "az"
	# no server: nothing here may reach one
	Net.server = "http://127.0.0.1:9"
	Net.token = ""

	# --- the text
	var d := Privacy.data()
	var json = JSON.parse_string(FileAccess.get_file_as_string("res://shared/privacy.json"))
	_check(Privacy.version() >= 1 and Privacy.version() == int(json.version), "the rules have a version (%d)" % Privacy.version())
	for l in ["az", "en", "tr", "ru"]:
		var t: Dictionary = d.texts.get(l, {})
		_check(t.get("sections", []).size() == 18 and String(t.get("title", "")) != "", "%s: a title and 18 sections" % l)
		_check(JSON.stringify(t).contains(String(d.email)), "%s: the contact e-mail is in the text" % l)
	var bb := Privacy.bbcode(["Bir **qalın** söz [x]", "• bir", "• iki", "son"])
	_check(bb == "Bir [b]qalın[/b] söz [lb]x]\n[ul]bir\niki[/ul]\nson", "**bold**, [ and list lines become BBCode: %s" % bb.c_escape())
	_check(StoreScript.needs_privacy({"privacyVersion": Privacy.version(), "consentVersion": 0}), "an account with no consent is asked")
	_check(not StoreScript.needs_privacy({"privacyVersion": Privacy.version(), "consentVersion": Privacy.version()}), "an account that accepted this version is not asked")
	_check(not StoreScript.needs_privacy({"consentVersion": 0}), "a server that knows nothing of the rules asks nothing")
	_check(not StoreScript.needs_privacy({"privacyVersion": Privacy.version() - 1, "consentVersion": 0}), "a server that does not know this version asks nothing")

	# --- the age table: the country's minimum age
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Age.FILE))
	var Y := int(Time.get_date_dict_from_system(true).year)
	_check(int(d.ageByCountry.DE) == 16 and int(d.ageByCountry.KR) == 14 and int(d.ageByCountry.FR) == 15 and not d.ageByCountry.has("AZ"), "the table: Germany 16, France 15, Korea 14, Azerbaijan the default 13")
	_check(Age.status(Y - 30, 5) == "adult" and Age.status(Y - 17, 1) == "minor" and Age.status(Y - 15, 1) == "under" and Age.status(Y - 5, 1) == "under" and Age.status(0, 0) == "", "the age answers: adult, minor, under, none")
	Age.server_min = 17
	_check(Age.min_age() == 17 and Age.status(Y - 17, 1) == "under", "the server's stricter age wins over the device's")
	Age.server_min = 0

	# --- the sign-up form
	AccountScreen.start_mode = "signup"
	acc = load("res://scenes/account.tscn").instantiate()
	add_child(acc)
	await _frames(6)
	_check(acc.mode == "signup" and not acc.consent, "the sign-up form opens with the box empty")
	_check(_find_meta(acc, "consent_row") != null, "the box «Qaydaları oxudum və qəbul edirəm» is on the form")
	_check(_find_meta(acc, "needs_consent") != null, "«Kodu göndər» looks off before the box is ticked")
	acc._inputs.username.text = "Yeni"
	acc._inputs.email.text = "yeni@example.com"
	acc._inputs.password.text = "parol123"
	acc._inputs.password2.text = "parol123"
	await _shot("1_signup_empty")
	_check(_find_meta(acc, "age_picker") != null, "the form asks the birth year and month")
	acc._submit()
	await _frames(3)
	_check(acc.error == I18n.t(Age.NEEDS_BIRTH) and not acc.busy, "without the birth year and month nothing is sent")
	# the year: the plank opens a window of big buttons that scrolls with the finger (not Godot's drop-down)
	(_find_meta(acc, "age_year") as Button).pressed.emit()
	await _frames(4)
	var ys := _find_meta(get_tree().root, "age_sheet")
	_check(ys != null, "«İl» opens the window of years")
	var ysc: ScrollContainer = _find_meta(ys, "age_scroll") if ys != null else null
	_check(ysc != null and ysc.get_v_scroll_bar().max_value > ysc.size.y + 200, "the 100 years scroll inside the window")
	_check(ys != null and _choice(ys, Y - 17) != null and _choice(ys, Y - 99) != null, "every year from this one back 99 years is a button")
	await _shot("1a_age_years")
	# a press that ends after the list moved is a drag, not a pick
	var drag_b := _choice(ys, Y - 3)
	drag_b.button_down.emit()
	ysc.scroll_vertical += 120
	drag_b.pressed.emit()
	await _frames(3)
	_check(_find_meta(get_tree().root, "age_sheet") != null and int(acc.age.get("year", 0)) == 0, "a drag over the years picks nothing and keeps the window open")
	ysc.scroll_vertical = int(ysc.get_v_scroll_bar().max_value)
	await _frames(3)
	await _shot("1a2_age_years_bottom")
	_choice(ys, Y - 17).pressed.emit()
	await _frames(4)
	_check(_find_meta(get_tree().root, "age_sheet") == null and acc.age.year == Y - 17, "a tap on a year picks it and closes the window")
	_check((_find_meta(acc, "age_year") as Button).text == str(Y - 17), "the plank shows the year")
	# the month: 12 buttons, no scroll
	(_find_meta(acc, "age_month") as Button).pressed.emit()
	await _frames(4)
	var ms := _find_meta(get_tree().root, "age_sheet")
	_check(ms != null and _find_meta(ms, "age_scroll") == null and _choice(ms, 12) != null, "«Ay» opens the 12 months, all in sight")
	await _shot("1a3_age_months")
	_choice(ms, 1).pressed.emit()
	await _frames(4)
	# opened again, the years window starts at the chosen year
	(_find_meta(acc, "age_year") as Button).pressed.emit()
	await _frames(6)
	ys = _find_meta(get_tree().root, "age_sheet")
	ysc = _find_meta(ys, "age_scroll")
	var picked := _choice(ys, Y - 17)
	_check(picked != null and ysc.scroll_vertical <= picked.position.y and picked.position.y < ysc.scroll_vertical + ysc.size.y, "opened again, the years start at the chosen one")
	# a tap outside closes it and changes nothing
	var away := InputEventMouseButton.new()
	away.button_index = MOUSE_BUTTON_LEFT
	away.pressed = true
	(ys as Control).gui_input.emit(away)
	await _frames(3)
	_check(_find_meta(get_tree().root, "age_sheet") == null and acc.age.year == Y - 17, "a tap outside closes the years and keeps the answer")
	_check(acc.age.year == Y - 17 and acc.age.month == 1 and _find_meta(acc, "age_parent") != null, "a player under 18 sees the parent's box")
	await _shot("1b_signup_minor")
	acc._submit()
	await _frames(3)
	_check(acc.error == I18n.t(Age.NEEDS_PARENT), "under 18 without the parent's box: nothing is sent")
	acc.age.year = Y - 30
	acc.age.month = 5
	acc.age.parent = false
	acc._submit()
	await _frames(3)
	_check(acc.error == I18n.t("Davam etmək üçün qaydaları qəbul et") and not acc.busy, "without the box: «Davam etmək üçün qaydaları qəbul edin», nothing is sent")
	_check(acc.f.username == "Yeni", "the typed fields stay")
	await _shot("2_signup_needs_consent")

	# a tap on the words (not on the link) ticks the box
	var words: RichTextLabel = _find_meta(acc, "consent_words")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	words.gui_input.emit(up)
	await _frames(3)
	_check(acc.consent and acc.error == "", "a tap on the words ticks the box and clears the hint")
	_check(_find_meta(acc, "needs_consent") == null, "«Kodu göndər» is lit once the box is ticked")
	var tick: Button = _find_meta(acc, "consent_box")
	_check(tick != null and tick.button_pressed, "the box shows the tick")
	await _shot("3_signup_ticked")
	# the box itself unticks it
	tick.button_pressed = false
	await _frames(3)
	_check(not acc.consent, "a tap on the box unticks it")

	# «Qaydaları» opens the rules; «Bağla» leaves the box as it was
	words = _find_meta(acc, "consent_words")
	words.meta_clicked.emit("rules")
	words.gui_input.emit(up)
	await _frames(4)
	var cover := _cover(acc)
	_check(cover != null and cover.get_meta("privacy") == "signup", "«Qaydaları» opens the rules")
	_check(not acc.consent, "opening the rules does not tick the box by itself")
	await get_tree().create_timer(0.3).timeout
	await _shot("4_rules_top")
	var sc: ScrollContainer = _find_meta(cover, "privacy_scroll")
	_check(sc != null and sc.get_v_scroll_bar().max_value > sc.size.y + 200, "the long text scrolls inside the window")
	sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)
	await _frames(3)
	await _shot("5_rules_bottom")
	_find_button(cover, "close").pressed.emit()
	await _frames(3)
	_check(_cover(acc) == null and not acc.consent, "«Bağla» closes the rules and leaves the box empty")
	# «Oxudum, qəbul edirəm» closes the rules and ticks the box
	cover = acc.open_rules()
	await _frames(3)
	_find_button(cover, "accept").pressed.emit()
	await _frames(4)
	_check(_cover(acc) == null and acc.consent, "«Oxudum, qəbul edirəm» closes the rules and ticks the box")
	await _shot("6_signup_accepted")
	# the tick stays across the steps (back from the code step to fix the e-mail)
	acc._go("signupCode")
	acc._go("signup")
	await _frames(3)
	_check(acc.consent and (_find_meta(acc, "consent_box") as Button).button_pressed, "the tick stays after going to the code step and back")

	# --- an account that has not accepted the rules: it must answer
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.theme = UiKit.theme()
	add_child(host)
	var tries := [0]
	var left := [false]
	cover = Privacy.open(host, "required", func():
		tries[0] += 1
		await get_tree().process_frame
		return "Serverə qoşulmaq olmadı" if tries[0] == 1 else "",
	func(): left[0] = true)
	await _frames(4)
	_check(_find_button(cover, "leave") != null and _find_button(cover, "close") == null, "the required window has «Hesabdan çıx» and no ✕ or «Bağla»")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	cover.gui_input.emit(tap)
	await _frames(2)
	_check(is_instance_valid(cover) and not cover.is_queued_for_deletion(), "a tap outside does not close it")
	_find_button(cover, "accept").pressed.emit()
	await _frames(4)
	_check(is_instance_valid(cover) and not cover.is_queued_for_deletion() and tries[0] == 1, "a failed accept keeps it open")
	_check(_find_meta(cover, "age_form") != null, "the required window asks the age too")
	await get_tree().create_timer(0.3).timeout
	await _shot("7_required_error")
	_find_button(cover, "accept").pressed.emit()
	await _frames(4)
	_check(not is_instance_valid(cover) or cover.is_queued_for_deletion(), "accepting closes it")
	cover = Privacy.open(host, "required", func(): return "", func(): left[0] = true)
	await _frames(2)
	_find_button(cover, "leave").pressed.emit()
	await _frames(2)
	_check(left[0] and (not is_instance_valid(cover) or cover.is_queued_for_deletion()), "«Hesabdan çıx» runs the sign-out and closes it")

	# --- Ayarlar: «Məxfilik siyasəti» → «Qaydaları oxu»
	UiKit.open_settings(host, func(): pass)
	await get_tree().create_timer(0.4).timeout
	var read: Button = _find_meta(host, "privacy_open")
	_check(read != null, "Ayarlar has «Qaydaları oxu»")
	_check(_find_meta(host, "privacy_contact") != null and _find_meta(host, "privacy_my_data") != null, "Ayarlar has «Əlaqə» and «Məlumatlarımı yüklə»")
	if read != null:
		read.pressed.emit()
		await _frames(4)
		cover = _cover(host)
		_check(cover != null and cover.get_meta("privacy") == "read" and _find_button(cover, "accept") == null, "it opens the rules to read, with only «Bağla»")
		await get_tree().create_timer(0.3).timeout
		await _shot("8_settings_rules")
		cover.queue_free()
	# the other languages show their own text
	for l in ["en", "ru"]:
		I18n.lang = l
		cover = Privacy.open(host, "read")
		await get_tree().create_timer(0.3).timeout
		var found := false
		for n in cover.find_children("*", "Label", true, false):
			if (n as Label).text == String(d.texts[l].title):
				found = true
		_check(found, "%s: the window shows the %s text" % [l, l])
		await _shot("9_rules_" + l)
		cover.queue_free()
		await _frames(2)
	I18n.lang = "az"

	# --- «Şikayət et»: four reasons, «Göndər» lights up once one is picked
	var rep := Report.open(host, {"userId": "x"}, "Pisad")
	await get_tree().create_timer(0.3).timeout
	var send: Button = _find_meta(rep, "report_send")
	_check(send != null and send.disabled, "the report window opens with «Göndər» off")
	var reasons := rep.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("report_reason"))
	_check(reasons.size() == 4, "the report has four reasons")
	reasons[0].pressed.emit()
	await _frames(2)
	_check(not send.disabled, "picking a reason lights «Göndər»")
	await _shot("10_report")
	rep.queue_free()

	# --- under the minimum age: no account, and the device remembers it for a day
	acc._go("signup")
	acc.age.year = Y - 9
	acc.age.month = 1
	acc._submit()
	await _frames(4)
	_check(Age.blocked() and acc.error == Age.under_text() and not acc.busy, "under the minimum age: no code is asked, the device remembers it")
	await _shot("11_signup_under_age")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Age.FILE))

	print("%d FAILED" % failed if failed else "PRIVACY OK")
	get_tree().quit(1 if failed else 0)


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failed += 1
		push_error("PRIVACY_FAILED: " + what)


func _cover(host: Node) -> Control:
	for c in host.get_children():
		if c.has_meta("privacy") and not c.is_queued_for_deletion():
			return c
	return null


func _find_meta(root: Node, key: String) -> Node:
	for n in root.find_children("*", "", true, false):
		if n.has_meta(key) and not n.is_queued_for_deletion():
			return n
	return null


func _choice(sheet: Node, value: int) -> Button:
	for n in sheet.find_children("*", "Button", true, false):
		if int(n.get_meta("age_choice", -1)) == value:
			return n
	return null


func _find_button(root: Node, kind: String) -> Button:
	for n in root.find_children("*", "Button", true, false):
		if n.get_meta("privacy_button", "") == kind:
			return n
	return null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := OUT + name + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		_check(false, "Could not save screenshot: %s (error %d)" % [path, err])
		return
	print("shot ", path)


static func _tmp_dir(name: String) -> String:
	var root := OS.get_environment("TEMP") if OS.get_name() == "Windows" else "/tmp"
	return root.replace("\\", "/").path_join(name) + "/"
