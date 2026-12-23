class_name AccountScreen
extends Control
## Accounts for online play: log in with a username or e-mail + password; sign up with
## username + e-mail + password, confirmed by a 6-digit code mailed to the address; a forgotten
## password is reset the same way. Same server and accounts as the phone app.
const Privacy := preload("res://scripts/ui/privacy.gd")
const Age := preload("res://scripts/ui/age.gd")

static var return_to_scene := "online"
static var login_notice := ""
## open straight at this step ("reset" from Profil → "Şifrəni dəyiş"), with this e-mail filled in
static var start_mode := ""
static var start_email := ""

var mode := "login" ## login, signup, signupCode, reset, resetCode
var f := {"login": "", "username": "", "email": "", "password": "", "password2": "", "code": "", "invite": ""}
var error := ""
var info := ""
## the server's guess after a typo in the e-mail ("ad@gmial.com" → "ad@gmail.com"): one tap fixes it
var suggestion := ""
var busy := false
var _inputs := {}
## the box «Qaydaları oxudum və qəbul edirəm» on the sign-up form (it stays ticked across the steps)
var consent := false
## the birth year and month on the sign-up form, and the parent's box under 18 (only "under 18" reaches the server's file)
var age := {"year": 0, "month": 0, "parent": false}
## the server's answer to the last call that failed (e.g. underAge, minAge)
var _last_fail := {}
var _meta_hit := false
const NEEDS_CONSENT := "Davam etmək üçün qaydaları qəbul et"


static func open_for_store() -> void:
	return_to_scene = "store"
	login_notice = "Hökmdar almaq üçün əvvəlcə hesab aç. Hesabın varsa, «Daxil ol»-a keç."
	start_mode = "signup"
	App.go("account")


func _ready() -> void:
	info = login_notice
	login_notice = ""
	if start_mode != "":
		mode = start_mode
		f.email = start_email
		start_mode = ""
		start_email = ""
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	# the minimum age is the country's (the server knows the IP's): the form's checks name the same age
	Age.refresh(func():
		if is_inside_tree() and mode == "signup":
			_read()
			_build())


func _go(m: String) -> void:
	_read()
	mode = m
	error = ""
	info = ""
	suggestion = ""
	f.code = ""
	_build()


func _read() -> void:
	for k in _inputs:
		if is_instance_valid(_inputs[k]):
			f[k] = _inputs[k].text


## A field of the form: gold label, the framed box with its icon (and the eye on a password)
func _field(into: Container, key: String, label: String, placeholder := "", secret := false, icon := "") -> LineEdit:
	var parts := Yurt.field(label, placeholder, f[key], icon, secret, 54.0 * _k)
	var e: LineEdit = parts[1]
	e.name = "Field_" + key
	e.text_submitted.connect(func(_t): _submit())
	_inputs[key] = e
	(parts[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(parts[0])
	return e


## Two fields side by side on a PC (one under the other on a phone)
func _pair() -> Container:
	if _wide:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(24 * _k))
		_form.add_child(h)
		return h
	return _form


## The login and sign-up form drawn like the mock-ups: the yurt, the title between two wings, the panel
## with the two tabs (Giriş / Qeydiyyat), the fields with their icons, the gold button, "VƏ YA" and
## "Qonaq kimi oyna" (play without an account: back to the home screen), and the line that switches
## to the other tab. The code and reset steps use the same panel without the tabs.
var _wide := false
var _k := 1.0
var _form: VBoxContainer


func _build() -> void:
	_inputs = {}
	var titles := {"login": "Hesaba giriş", "signup": "Qeydiyyat", "signupCode": "E-poçtu təsdiqlə", "reset": "Şifrəni yenilə", "resetCode": "Şifrəni yenilə"}
	_wide = Yurt.is_wide(self)
	var on_logo := mode in ["login", "signup"]
	var fr := Yurt.frame(self, "" if on_logo else I18n.t(titles[mode]), _back, {"title_logo": on_logo, "panel_title": I18n.t("Giriş" if mode == "login" else "Qeydiyyat")} if on_logo else {})
	_k = clampf(fr.u * (1.0 if _wide else 1.22), 0.8, 1.7)
	var outer: VBoxContainer = fr.body
	outer.add_theme_constant_override("separation", int((10 if _wide else 14) * _k))
	_form = outer
	var leads := {"signupCode": "E-poçtuna göndərdiyimiz 6 rəqəmli kodu yaz.", "reset": "Hesabının e-poçtunu yaz, şifrəni yeniləmək üçün kod göndərək.", "resetCode": "E-poçtuna gələn kodu və yeni şifrəni yaz."}
	if leads.has(mode):
		outer.add_child(UiKit.label(I18n.t(leads[mode]), roundi(18 * _k), Yurt.SOFT))
	match mode:
		"login":
			var row := _pair()
			_field(row, "login", I18n.t("İstifadəçi adı / e-poçt"), I18n.t("İstifadəçi adı və ya e-poçt daxil et"), false, "user")
			_field(row, "password", I18n.t("Şifrə"), "", true, "key")
			var forgot := UiKit.button(I18n.t("Şifrəni unutmusan?"), func(): _go("reset"), "link")
			forgot.name = "Forgot"
			forgot.custom_minimum_size.y = 34 * _k
			forgot.add_theme_font_size_override("font_size", roundi(17 * _k))
			forgot.size_flags_horizontal = Control.SIZE_SHRINK_END
			outer.add_child(forgot)
		"signup" when Age.blocked():
			outer.add_child(UiKit.label(Age.under_text(Age.blocked_age()), 21, Color("ff8a80"), true))
			outer.add_child(UiKit.label(I18n.t("Hesabsız oynamaq olar: kompüterə qarşı və bir cihazda dostlarla."), 18, Yurt.SOFT))
		"signup":
			var r1 := _pair()
			_field(r1, "username", I18n.t("İstifadəçi adı"), I18n.t("İstifadəçi adını daxil et"), false, "user")
			_field(r1, "email", I18n.t("E-poçt ünvanı"), I18n.t("E-poçt ünvanını daxil et"), false, "mail")
			outer.add_child(UiKit.label("⚠  " + I18n.t("Öz işlək e-poçtunu yaz: təsdiq kodu ora gələcək. Uydurma ünvanla qeydiyyat bitmir, şifrəni də bərpa edə bilməzsən."), roundi(15 * _k), LABEL_WARN))
			var r2 := _pair()
			_field(r2, "password", I18n.t("Şifrə"), I18n.t("Şifrə təyin et (min. 6 simvol)"), true, "key")
			_field(r2, "password2", I18n.t("Şifrənin təkrarı"), I18n.t("Şifrəni yenidən daxil et"), true, "lock")
			# a friend's invite code (optional): friends at once, and a gift for both after the first online game
			var inv := _field(outer, "invite", I18n.t("Dəvət kodu (könüllü)"), I18n.t("Dostunun kodu varsa, yaz"), false, "user")
			inv.max_length = 9
			outer.add_child(Age.form(age, func():
				if error in [I18n.t(Age.NEEDS_BIRTH), I18n.t(Age.NEEDS_PARENT), Age.under_text()]:
					_read()
					error = ""
					_build.call_deferred()))
			_consent_row(outer)
		"signupCode", "resetCode":
			_field(outer, "code", I18n.t("6 rəqəmli kod"), "123456", false, "mail")
			_inputs.code.max_length = 6
			_inputs.code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			if mode == "resetCode":
				var r3 := _pair()
				_field(r3, "password", I18n.t("Yeni şifrə"), "", true, "key")
				_field(r3, "password2", I18n.t("Şifrənin təkrarı"), "", true, "lock")
		"reset":
			_field(outer, "email", I18n.t("E-poçt ünvanı"), I18n.t("E-poçt ünvanını daxil et"), false, "mail")
	if _inputs.has("email"):
		_inputs.email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	if info != "":
		outer.add_child(UiKit.label(info, roundi(19 * _k), Yurt.LABEL_GOLD, true))
	if error != "":
		outer.add_child(UiKit.label(error, roundi(19 * _k), Color("ff8a80"), true))
	if suggestion != "" and _inputs.has("email"):
		var fix := suggestion
		outer.add_child(UiKit.button(I18n.t("Bəli, {email} yaz", {"email": fix}), func():
			_inputs.email.text = fix
			suggestion = ""
			_submit(), "second"))
	var texts := {"login": "Hesaba giriş et", "signup": "Hesab yarat", "signupCode": "Təsdiqlə", "reset": "Kodu göndər", "resetCode": "Şifrəni yenilə"}
	var main := Yurt.gold_button(I18n.upper(I18n.t("Gözlə…") if busy else I18n.t(texts[mode])), _submit, not busy and not (mode == "signup" and Age.blocked()), 62.0 * _k)
	main.name = "Submit"
	# no account without the rules: the button looks off until the box is ticked (a tap says why)
	if mode == "signup" and not consent:
		main.modulate = Color(1, 1, 1, 0.45)
		main.set_meta("needs_consent", true)
	var mw := CenterContainer.new()
	main.custom_minimum_size.x = minf(fr.rect.size.x - 80.0 * _k, 420.0 * _k)
	mw.add_child(main)
	outer.add_child(mw)
	if mode in ["signupCode", "resetCode"]:
		outer.add_child(UiKit.button(I18n.t("Kodu yenidən göndər"), _resend, "link"))
	if mode == "signupCode":
		outer.add_child(UiKit.button(I18n.t("Kod gəlmir? E-poçtu düzəlt"), func(): _go("signup"), "link"))
	if mode == "login" or mode == "signup":
		# "VƏ YA" and playing without an account (against the computer, on one device)
		outer.add_child(Yurt.or_line(I18n.t("Və ya"), 24.0 * _k))
		var guest := Yurt.plate_button(I18n.upper(I18n.t("Qonaq kimi oyna")), _play_as_guest, UiKit.art("yt_i_rider"), true, 58.0 * _k)
		guest.name = "Guest"
		guest.tooltip_text = I18n.t("Hesabsız oynamaq olar: kompüterə qarşı və bir cihazda dostlarla.")
		var gw := CenterContainer.new()
		guest.custom_minimum_size.x = minf(fr.rect.size.x - 80.0 * _k, 300.0 * _k)
		gw.add_child(guest)
		outer.add_child(gw)
		# "Hesabın yoxdur? Qeydiyyatdan keç" / "Artıq hesabın var? Giriş et"
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 6)
		var q := UiKit.label(I18n.t("Hesabın yoxdur?") if mode == "login" else I18n.t("Artıq hesabın var?"), roundi(17 * _k), Yurt.SOFT)
		q.autowrap_mode = TextServer.AUTOWRAP_OFF
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(q)
		var sw := UiKit.button(I18n.t("Qeydiyyatdan keç") if mode == "login" else I18n.t("Giriş et"), func(): _go("signup" if mode == "login" else "login"), "link")
		sw.name = "SwitchTab"
		sw.custom_minimum_size.y = 34 * _k
		sw.add_theme_font_size_override("font_size", roundi(17 * _k))
		for st in ["font_color", "font_hover_color", "font_pressed_color"]:
			sw.add_theme_color_override(st, Yurt.LABEL_GOLD)
		line.add_child(sw)
		outer.add_child(line)


const LABEL_WARN := Color("e9c27a")


## Play without an account: the home screen (against the computer, on one device)
func _play_as_guest() -> void:
	return_to_scene = "online"
	App.go("home")


func _back() -> void:
	match mode:
		"signupCode":
			_go("signup")
		"reset", "resetCode":
			_go("login")
		_:
			var destination := return_to_scene
			return_to_scene = "online"
			# the online screen sends a signed-out player straight back here: go home instead
			if destination == "online" and not Net.logged_in():
				destination = "home"
			App.go(destination)


func _submit() -> void:
	if busy:
		return
	_read()
	error = ""
	var email: String = f.email.strip_edges()
	match mode:
		"login":
			if f.login.strip_edges() == "" or f.password == "":
				return _err(I18n.t("Adı və şifrəni yaz"))
			if await _run(func(): return await Net.login(f.login.strip_edges(), f.password)):
				await _authenticated()
		"signup":
			if f.password != f.password2:
				return _err(I18n.t("Şifrələr eyni deyil"))
			var why := Age.problem(int(age.year), int(age.month), age.parent == true)
			if why == Age.UNDER:
				Age.block()
				return _err(Age.under_text())
			if why != "":
				return _err(I18n.t(why))
			if not consent:
				return _err(I18n.t(NEEDS_CONSENT))
			var r = await _run(func(): return await Net.start_signup(f.username.strip_edges(), email, f.password, Privacy.version(), _age_body(), InviteSheet.norm(f.invite)))
			if _last_fail.get("underAge", false) == true:
				Age.block(int(_last_fail.get("minAge", 0)))
				_build()
			if r:
				_go("signupCode")
				info = I18n.t("{email} ünvanına 6 rəqəmli kod göndərdik. Görmürsənsə, Spam qovluğuna bax.", {"email": email})
				f.code = str(r.get("devCode", ""))
				_build()
		"signupCode":
			if await _run(func(): return await Net.finish_signup(email, f.code.strip_edges())):
				await _authenticated()
		"reset":
			var r = await _run(func(): return await Net.start_reset(email))
			if r:
				_go("resetCode")
				f.password = ""
				f.password2 = ""
				info = I18n.t("{email} ünvanına kod göndərdik. Kodu və yeni şifrəni yaz.", {"email": email})
				f.code = str(r.get("devCode", ""))
				_build()
		"resetCode":
			if f.password != f.password2:
				return _err(I18n.t("Şifrələr eyni deyil"))
			if await _run(func(): return await Net.finish_reset(email, f.code.strip_edges(), f.password)):
				await _authenticated()


func _authenticated() -> void:
	var destination := return_to_scene
	await Store.sync_account()
	return_to_scene = "online"
	App.go(destination)


## Awaits a Net call with the button showing "Gözlə…"; returns its data, or null after an error
func _run(cb: Callable):
	busy = true
	suggestion = ""
	_build()
	var r: Dictionary = await cb.call()
	busy = false
	_last_fail = {}
	if not r.ok:
		_last_fail = r.data if r.data is Dictionary else {}
		suggestion = str(r.get("params", {}).get("email", ""))
		_err(r.error)
		return null
	_build()
	return r.data if r.data is Dictionary else {}


func _age_body() -> Dictionary:
	return Age.body(int(age.year), int(age.month), age.parent == true)


func _err(msg: String) -> void:
	error = msg
	_build()


func _resend() -> void:
	_read()
	var email: String = f.email.strip_edges()
	var signup := mode == "signupCode"
	var r = await _run(func():
		if signup:
			return await Net.start_signup(f.username.strip_edges(), email, f.password, Privacy.version(), _age_body())
		return await Net.start_reset(email))
	if r:
		info = I18n.t("Yeni kod göndərildi.")
		if r.get("devCode", "") != "":
			f.code = str(r.devCode)
		_build()


## «☐ Qaydaları oxudum və qəbul edirəm». A tap on the box or on the words ticks it; the underlined
## «Qaydaları» opens the rules, and «Oxudum, qəbul edirəm» there ticks the box too.
func _consent_row(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.set_meta("consent_row", true)
	body.add_child(row)
	var tick := Button.new()
	tick.toggle_mode = true
	tick.button_pressed = consent
	tick.focus_mode = Control.FOCUS_NONE
	tick.custom_minimum_size = Vector2(44, 44)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tick.tooltip_text = I18n.t("Qaydaları oxudum və qəbul edirəm")
	tick.set_meta("consent_box", true)
	tick.icon = UiKit.art("yt_check_on" if consent else "yt_check_off")
	tick.expand_icon = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		tick.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	tick.toggled.connect(func(on: bool): _set_consent.call_deferred(on))
	row.add_child(tick)
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.fit_content = true
	words.scroll_active = false
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	words.add_theme_font_override("normal_font", UiKit.font("Commissioner_700Bold"))
	words.add_theme_font_size_override("normal_font_size", roundi(18 * _k))
	words.add_theme_color_override("default_color", Yurt.CREAM)
	# the translation keeps [url]…[/url] around the word for "rules", wherever it stands in the sentence
	var line := I18n.t("[url]Qaydaları[/url] oxudum və qəbul edirəm")
	words.text = line.replace("[url]", "[url=rules][color=#%s]" % Yurt.LABEL_GOLD.to_html(false)).replace("[/url]", "[/color][/url]")
	words.set_meta("consent_words", true)
	words.meta_clicked.connect(func(_m):
		_meta_hit = true
		open_rules())
	# a tap on the other words ticks the box; the link's own tap is reported after this, so wait a frame
	words.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_meta_hit = false
			else:
				_tap_words.call_deferred())
	row.add_child(words)


func _tap_words() -> void:
	if _meta_hit:
		_meta_hit = false
		return
	_set_consent(not consent)


## The rules from the sign-up form: «Oxudum, qəbul edirəm» ticks the box
func open_rules() -> Control:
	return Privacy.open(self, "signup", func():
		_set_consent(true)
		return "")


func _set_consent(on: bool) -> void:
	if on == consent:
		return
	_read()
	consent = on
	if error == I18n.t(NEEDS_CONSENT):
		error = ""
	_build()
