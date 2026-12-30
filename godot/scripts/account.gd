class_name AccountScreen
extends Control
## Accounts for online play: log in with a username or e-mail + password; sign up with
## username + e-mail + password, confirmed by a 6-digit code mailed to the address; a forgotten
## password is reset the same way. Same server and accounts as the phone app.
const Privacy := preload("res://scripts/ui/privacy.gd")
const Age := preload("res://scripts/ui/age.gd")
const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")
const Welcome := preload("res://scripts/ui/welcome.gd")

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
	info = I18n.t(login_notice) if login_notice != "" else ""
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


## A field of the form with its name over it (and the eye on a password)
func _field(into: Container, key: String, label: String, placeholder := "", secret := false) -> LineEdit:
	var parts := Tg.named_field(label, placeholder, f[key], _u, secret)
	var e: LineEdit = parts[1]
	e.name = "Field_" + key
	e.text_submitted.connect(func(_t): _submit())
	_inputs[key] = e
	into.add_child(parts[0])
	return e


## Two fields side by side on a PC (one under the other on a phone)
func _pair() -> Container:
	if _wide:
		var h := Tg.row(_u, 16.0)
		_form.add_child(h)
		return h
	return _form


## The login and sign-up form, in the look of ui/tg.gd: the fields, the gold button, "Və ya" and "Qonaq kimi
## oyna" (play without an account: back to the home screen), and the line that switches between the two. The code
## and reset steps are the same page with their own fields.
var _wide := false
var _u := 1.0
var _form: VBoxContainer


func _build() -> void:
	_inputs = {}
	var titles := {"login": "Hesaba giriş", "signup": "Qeydiyyat", "signupCode": "E-poçtu təsdiqlə", "reset": "Şifrəni yenilə", "resetCode": "Şifrəni yenilə"}
	var fr := Tg.page(self, I18n.t(titles[mode]), _back, {"bar": false, "qut": false, "page": "account:" + mode})
	_u = fr.u
	_wide = fr.wide
	var u := _u
	var outer: VBoxContainer = fr.body
	if _wide:
		# a PC window: the form in the middle, not over the whole width
		outer = Tg.col(u, 9.0)
		outer.custom_minimum_size.x = 620.0 * u
		outer.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		fr.body.add_child(outer)
	outer.add_theme_constant_override("separation", int(9 * u))
	_form = outer
	var leads := {"signupCode": "E-poçtuna göndərdiyimiz 6 rəqəmli kodu yaz.", "reset": "Hesabının e-poçtunu yaz, şifrəni yeniləmək üçün kod göndərək.", "resetCode": "E-poçtuna gələn kodu və yeni şifrəni yaz."}
	if leads.has(mode):
		outer.add_child(Tg.para(I18n.t(leads[mode]), 17.0, u, Tg.TEXT, true, Tg.BODY))
	match mode:
		"login":
			if info != "":
				outer.add_child(Tg.para(info, 17.0, u, Tg.LIGHT_GOLD))
			var row := _pair()
			_field(row, "login", I18n.t("İstifadəçi adı / e-poçt"), I18n.t("İstifadəçi adı və ya e-poçt daxil et"))
			_field(row, "password", I18n.t("Şifrə"), "", true)
			var forgot := _link(I18n.t("Şifrəni unutmusan?"), func(): _go("reset"))
			forgot.name = "Forgot"
			forgot.size_flags_horizontal = Control.SIZE_SHRINK_END
			outer.add_child(forgot)
		"signup" when Age.blocked():
			outer.add_child(Tg.para(Age.under_text(Age.blocked_age()), 19.0, u, RED))
			outer.add_child(Tg.para(I18n.t("Hesabsız oynamaq olar: kompüterə qarşı və bir cihazda dostlarla."), 17.0, u, Tg.TEXT, true, Tg.BODY))
		"signup":
			if info != "":
				outer.add_child(Tg.para(info, 17.0, u, Tg.LIGHT_GOLD))
			var r1 := _pair()
			_field(r1, "username", I18n.t("İstifadəçi adı"), I18n.t("İstifadəçi adını daxil et"))
			_field(r1, "email", I18n.t("E-poçt ünvanı"), I18n.t("E-poçt ünvanını daxil et"))
			outer.add_child(Tg.para(I18n.t("Öz işlək e-poçtunu yaz: təsdiq kodu ora gələcək. Uydurma ünvanla qeydiyyat bitmir, şifrəni də bərpa edə bilməzsən."), 15.0, u, Tg.LIGHT_GOLD, true, Tg.BODY))
			var r2 := _pair()
			_field(r2, "password", I18n.t("Şifrə"), I18n.t("Şifrə təyin et (min. 6 simvol)"), true)
			_field(r2, "password2", I18n.t("Şifrənin təkrarı"), I18n.t("Şifrəni yenidən daxil et"), true)
			# a friend's invite code (optional): friends at once, and a gift for both after the first online game
			var inv := _field(outer, "invite", I18n.t("Dəvət kodu (könüllü)"), I18n.t("Dostunun kodu varsa, yaz"))
			inv.max_length = 9
			Tg.paste_sign(inv, u, "[A-Za-z0-9]{4}-[A-Za-z0-9]{4}")
			outer.add_child(Age.form(age, func():
				if error in [I18n.t(Age.NEEDS_BIRTH), I18n.t(Age.NEEDS_PARENT), Age.under_text()]:
					_read()
					error = ""
					_build.call_deferred()))
			_consent_row(outer)
		"signupCode", "resetCode":
			_field(outer, "code", I18n.t("6 rəqəmli kod"), "123456")
			_inputs.code.max_length = 6
			Tg.paste_sign(_inputs.code, u, "\\d{6}")
			_inputs.code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			if mode == "resetCode":
				var r3 := _pair()
				_field(r3, "password", I18n.t("Yeni şifrə"), "", true)
				_field(r3, "password2", I18n.t("Şifrənin təkrarı"), "", true)
		"reset":
			_field(outer, "email", I18n.t("E-poçt ünvanı"), I18n.t("E-poçt ünvanını daxil et"))
	if _inputs.has("email"):
		_inputs.email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	if info != "" and not mode in ["login", "signup"]:
		outer.add_child(Tg.para(info, 17.0, u, Tg.LIGHT_GOLD))
	if error != "":
		var el := Tg.para(error, 17.0, u, RED)
		el.name = "Error"
		outer.add_child(el)
	if suggestion != "" and _inputs.has("email"):
		var fix := suggestion
		outer.add_child(Tg.fit(Tg.button(I18n.t("Bəli, {email} yaz", {"email": fix}), func():
			_inputs.email.text = fix
			suggestion = ""
			_submit(), false, u, 48.0, true, "", 18.0), 300.0, u))
	var texts := {"login": "Hesaba giriş et", "signup": "Hesab yarat", "signupCode": "Təsdiqlə", "reset": "Kodu göndər", "resetCode": "Şifrəni yenilə"}
	var main := Tg.fit(Tg.button(I18n.t("Gözlə…") if busy else I18n.t(texts[mode]), _submit, true, u, 60.0, not busy and not (mode == "signup" and Age.blocked()), "", 24.0), 285.0, u)
	main.name = "Submit"
	# no account without the rules: the button looks off until the box is ticked (a tap says why)
	if mode == "signup" and not consent:
		main.modulate = Color(1, 1, 1, 0.45)
		main.set_meta("needs_consent", true)
	main.custom_minimum_size.x = 340.0 * u
	main.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(main)
	if mode in ["signupCode", "resetCode"]:
		outer.add_child(_link(I18n.t("Kodu yenidən göndər"), _resend))
	if mode == "signupCode":
		outer.add_child(_link(I18n.t("Kod gəlmir? E-poçtu düzəlt"), func(): _go("signup")))
	if mode == "login" or mode == "signup":
		# "Və ya" and playing without an account (against the computer, on one device)
		outer.add_child(_or_line())
		var guest := Tg.fit(Tg.button(I18n.t("Qonaq kimi oyna"), _play_as_guest, false, u, 52.0, true, "", 20.0), 230.0, u)
		guest.name = "Guest"
		guest.tooltip_text = I18n.t("Hesabsız oynamaq olar: kompüterə qarşı və bir cihazda dostlarla.")
		guest.custom_minimum_size.x = 280.0 * u
		guest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		outer.add_child(guest)
		# "Hesabın yoxdur? Qeydiyyatdan keç" / "Artıq hesabın var? Giriş et"
		var line := HFlowContainer.new()
		line.alignment = FlowContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("h_separation", int(2 * u))
		var q := Tg.words(I18n.t("Hesabın yoxdur?") if mode == "login" else I18n.t("Artıq hesabın var?"), 16.0 * u, Tg.MUTED)
		q.custom_minimum_size.y = 44.0 * u
		line.add_child(q)
		var sw := _link(I18n.t("Qeydiyyatdan keç") if mode == "login" else I18n.t("Giriş et"), func(): _go("signup" if mode == "login" else "login"))
		sw.name = "SwitchTab"
		line.add_child(sw)
		outer.add_child(line)


## Gold words to tap
func _link(text: String, cb: Callable) -> Button:
	var b := Tg.flat(text, "", cb, _u)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, Tg.LIGHT_GOLD)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		(b.get_theme_stylebox(st) as StyleBoxFlat).bg_color = Color(Tg.PANEL, 0.0)
	return b


## "— Və ya —"
func _or_line() -> Control:
	var h := Tg.row(_u, 12.0)
	for i in 3:
		if i == 1:
			h.add_child(Tg.words(I18n.t("Və ya"), 16.0 * _u, Tg.MUTED))
			continue
		var l := Control.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.draw.connect(func(): l.draw_rect(Rect2(0, l.size.y / 2.0, l.size.x, 1.5 * _u), Tg.RIM_LOW))
		h.add_child(l)
	return h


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
			if (destination == "online" or Welcome.active) and not Net.logged_in():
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
	var u := _u
	var row := Tg.row(u, 11.0)
	row.set_meta("consent_row", true)
	body.add_child(row)
	var tick := Button.new()
	tick.toggle_mode = true
	tick.button_pressed = consent
	tick.focus_mode = Control.FOCUS_NONE
	tick.custom_minimum_size = Vector2(44, 44) * u
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tick.tooltip_text = I18n.t("Qaydaları oxudum və qəbul edirəm")
	tick.set_meta("consent_box", true)
	var on_now := consent
	tick.draw.connect(func(): Tg.tick_box(tick, Rect2(Vector2(1, 7) * u, Vector2(30, 30) * u), on_now, u))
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
	words.add_theme_font_override("normal_font", UiKit.font(Tg.BOLD))
	words.add_theme_font_size_override("normal_font_size", roundi(17 * u))
	words.add_theme_color_override("default_color", Tg.TEXT)
	# the translation keeps [url]…[/url] around the word for "rules", wherever it stands in the sentence
	var line := I18n.t("[url]Qaydaları[/url] oxudum və qəbul edirəm")
	words.text = line.replace("[url]", "[url=rules][color=#%s]" % Tg.LIGHT_GOLD.to_html(false)).replace("[/url]", "[/color][/url]")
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
