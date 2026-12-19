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
var f := {"login": "", "username": "", "email": "", "password": "", "password2": "", "code": ""}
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


func _field(body: VBoxContainer, key: String, label: String, placeholder := "", secret := false) -> void:
	body.add_child(UiKit.label(label, 19, UiKit.DIM))
	var e := UiKit.input(placeholder, f[key], secret)
	e.text_submitted.connect(func(_t): _submit())
	_inputs[key] = e
	body.add_child(e)


func _build() -> void:
	_inputs = {}
	var titles := {"login": "Daxil ol", "signup": "Qeydiyyat", "signupCode": "E-poçtu təsdiqlə", "reset": "Şifrəni yenilə", "resetCode": "Şifrəni yenilə"}
	var parts := UiKit.page(self, I18n.t(titles[mode]), _back)
	# one centred card: what the account is for, the fields and, right under them, the main button
	var outer: VBoxContainer = parts[0]
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(center)
	var card := PanelContainer.new()
	var cs := UiKit.box(UiKit.PANEL, 18, UiKit.LINE)
	cs.set_content_margin_all(22)
	card.add_theme_stylebox_override("panel", cs)
	card.custom_minimum_size.x = minf(get_viewport_rect().size.x - 40.0, 560.0)
	center.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	card.add_child(body)
	var bottom := body
	var leads := {"login": "Onlayn oynamaq, dostlarla oyun qurmaq və alışlarını hər cihazda saxlamaq üçün hesabına daxil ol.", "signup": "Hesab pulsuzdur. E-poçtuna 6 rəqəmli təsdiq kodu göndəririk.", "signupCode": "E-poçtuna göndərdiyimiz 6 rəqəmli kodu yaz.", "reset": "Hesabının e-poçtunu yaz, şifrəni yeniləmək üçün kod göndərək.", "resetCode": "E-poçtuna gələn kodu və yeni şifrəni yaz."}
	var lead := UiKit.label(I18n.t(leads[mode]), 18, UiKit.DIM)
	body.add_child(lead)
	if mode == "login" or mode == "signup":
		body.add_child(UiKit.segmented([["login", I18n.t("Daxil ol")], ["signup", I18n.t("Qeydiyyat")]], mode, func(id): _go(id)))
	match mode:
		"login":
			_field(body, "login", I18n.t("İstifadəçi adı və ya e-poçt"), I18n.t("xaqan və ya ad@gmail.com"))
			_field(body, "password", I18n.t("Şifrə"), "", true)
		"signup" when Age.blocked():
			body.add_child(UiKit.label(Age.under_text(Age.blocked_age()), 21, Color("ff8a80"), true))
			body.add_child(UiKit.label(I18n.t("Hesabsız oynamaq olar: kompüterə qarşı və bir cihazda dostlarla."), 18, UiKit.DIM))
		"signup":
			_field(body, "username", I18n.t("İstifadəçi adı"), "xaqan")
			_field(body, "email", I18n.t("E-poçt"), "ad@gmail.com")
			body.add_child(UiKit.label("⚠  " + I18n.t("Öz işlək e-poçtunu yaz: təsdiq kodu ora gələcək. Uydurma ünvanla qeydiyyat bitmir, şifrəni də bərpa edə bilməzsən."), 16, UiKit.GOLD))
			_field(body, "password", I18n.t("Şifrə (ən azı 6 simvol)"), "", true)
			_field(body, "password2", I18n.t("Şifrəni təkrarla"), "", true)
			body.add_child(Age.form(age, func():
				if error in [I18n.t(Age.NEEDS_BIRTH), I18n.t(Age.NEEDS_PARENT), Age.under_text()]:
					_read()
					error = ""
					_build.call_deferred()))
			_consent_row(body)
		"signupCode", "resetCode":
			_field(body, "code", I18n.t("6 rəqəmli kod"), "123456")
			_inputs.code.max_length = 6
			_inputs.code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			if mode == "resetCode":
				_field(body, "password", I18n.t("Yeni şifrə"), "", true)
				_field(body, "password2", I18n.t("Şifrəni təkrarla"), "", true)
		"reset":
			_field(body, "email", I18n.t("E-poçt"), "ad@gmail.com")
	if _inputs.has("email"):
		_inputs.email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	if info != "":
		body.add_child(UiKit.label(info, 21, UiKit.GOLD, true))
	if error != "":
		body.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
	if suggestion != "" and _inputs.has("email"):
		var fix := suggestion
		body.add_child(UiKit.button(I18n.t("Bəli, {email} yaz", {"email": fix}), func():
			_inputs.email.text = fix
			suggestion = ""
			_submit(), "second"))
	var texts := {"login": "Daxil ol", "signup": "Kodu göndər", "signupCode": "Təsdiqlə", "reset": "Kodu göndər", "resetCode": "Şifrəni yenilə"}
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	bottom.add_child(gap)
	var main := UiKit.button(I18n.t("Gözlə…") if busy else I18n.t(texts[mode]), _submit, "main", not busy and not (mode == "signup" and Age.blocked()))
	# no account without the rules: the button looks off until the box is ticked (a tap says why)
	if mode == "signup" and not consent:
		main.modulate = Color(1, 1, 1, 0.45)
		main.set_meta("needs_consent", true)
	bottom.add_child(main)
	if mode == "login":
		bottom.add_child(UiKit.button(I18n.t("Şifrəni unutmusan?"), func(): _go("reset"), "link"))
	elif mode in ["signupCode", "resetCode"]:
		bottom.add_child(UiKit.button(I18n.t("Kodu yenidən göndər"), _resend, "link"))
	if mode == "signupCode":
		bottom.add_child(UiKit.button(I18n.t("Kod gəlmir? E-poçtu düzəlt"), func(): _go("signup"), "link"))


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
			var r = await _run(func(): return await Net.start_signup(f.username.strip_edges(), email, f.password, Privacy.version(), _age_body()))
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
	tick.custom_minimum_size = Vector2(52, 52)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tick.tooltip_text = I18n.t("Qaydaları oxudum və qəbul edirəm")
	tick.set_meta("consent_box", true)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var on: bool = st in ["pressed", "hover_pressed"]
		var sb := UiKit.box(UiKit.GOLD if on else UiKit.PANEL2, 10, UiKit.GOLD if on or st == "hover" else Color(UiKit.GOLD, 0.6))
		sb.set_border_width_all(2)
		tick.add_theme_stylebox_override(st, sb if st != "focus" else StyleBoxEmpty.new())
	var mark := Control.new()
	mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(func():
		if tick.button_pressed:
			var c := mark.size / 2.0
			mark.draw_polyline(PackedVector2Array([c + Vector2(-11, 0), c + Vector2(-3, 8), c + Vector2(12, -9)]), UiKit.ON_GOLD, 4.0, true))
	tick.add_child(mark)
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
	words.add_theme_font_size_override("normal_font_size", 19)
	words.add_theme_color_override("default_color", UiKit.TEXT)
	# the translation keeps [url]…[/url] around the word for "rules", wherever it stands in the sentence
	var line := I18n.t("[url]Qaydaları[/url] oxudum və qəbul edirəm")
	words.text = line.replace("[url]", "[url=rules][color=#%s]" % UiKit.TURQ.to_html(false)).replace("[/url]", "[/color][/url]")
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
