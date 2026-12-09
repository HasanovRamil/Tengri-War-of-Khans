class_name AccountScreen
extends Control
## Accounts for online play: log in with a username or e-mail + password; sign up with
## username + e-mail + password, confirmed by a 6-digit code mailed to the address; a forgotten
## password is reset the same way. Same server and accounts as the phone app.

static var return_to_scene := "online"
static var login_notice := ""
## open straight at this step ("reset" from Profil → "Şifrəni dəyiş"), with this e-mail filled in
static var start_mode := ""
static var start_email := ""

var mode := "login" ## login, signup, signupCode, reset, resetCode
var f := {"login": "", "username": "", "email": "", "password": "", "password2": "", "code": ""}
var error := ""
var info := ""
var busy := false
var _inputs := {}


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


func _go(m: String) -> void:
	_read()
	mode = m
	error = ""
	info = ""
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
	var body: VBoxContainer = parts[0]
	var bottom: VBoxContainer = parts[1]
	if mode == "login" or mode == "signup":
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 8)
		for t in [["login", "Daxil ol"], ["signup", "Qeydiyyat"]]:
			var b := UiKit.button(I18n.t(t[1]), func(): _go(t[0]), "main" if mode == t[0] else "second")
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tabs.add_child(b)
		body.add_child(tabs)
	match mode:
		"login":
			_field(body, "login", I18n.t("İstifadəçi adı və ya e-poçt"), I18n.t("xaqan və ya ad@gmail.com"))
			_field(body, "password", I18n.t("Şifrə"), "", true)
			body.add_child(UiKit.button(I18n.t("Şifrəni unutmusan?"), func(): _go("reset")))
		"signup":
			_field(body, "username", I18n.t("İstifadəçi adı"), "xaqan")
			_field(body, "email", I18n.t("E-poçt"), "ad@gmail.com")
			_field(body, "password", I18n.t("Şifrə (ən azı 6 simvol)"), "", true)
			_field(body, "password2", I18n.t("Şifrəni təkrarla"), "", true)
		"signupCode", "resetCode":
			_field(body, "code", I18n.t("6 rəqəmli kod"), "123456")
			_inputs.code.max_length = 6
			_inputs.code.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			if mode == "resetCode":
				_field(body, "password", I18n.t("Yeni şifrə"), "", true)
				_field(body, "password2", I18n.t("Şifrəni təkrarla"), "", true)
			body.add_child(UiKit.button(I18n.t("Kodu yenidən göndər"), _resend))
		"reset":
			_field(body, "email", I18n.t("E-poçt"), "ad@gmail.com")
	if _inputs.has("email"):
		_inputs.email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	if info != "":
		body.add_child(UiKit.label(info, 21, UiKit.GOLD, true))
	if error != "":
		body.add_child(UiKit.label(error, 20, Color("ff8a80"), true))
	var texts := {"login": "Daxil ol", "signup": "Kodu göndər", "signupCode": "Təsdiqlə", "reset": "Kodu göndər", "resetCode": "Şifrəni yenilə"}
	bottom.add_child(UiKit.button(I18n.t("Gözlə…") if busy else I18n.t(texts[mode]), _submit, "main", not busy))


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
			var r = await _run(func(): return await Net.start_signup(f.username.strip_edges(), email, f.password))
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
	_build()
	var r: Dictionary = await cb.call()
	busy = false
	if not r.ok:
		_err(r.error)
		return null
	_build()
	return r.data if r.data is Dictionary else {}


func _err(msg: String) -> void:
	error = msg
	_build()


func _resend() -> void:
	_read()
	var email: String = f.email.strip_edges()
	var signup := mode == "signupCode"
	var r = await _run(func():
		if signup:
			return await Net.start_signup(f.username.strip_edges(), email, f.password)
		return await Net.start_reset(email))
	if r:
		info = I18n.t("Yeni kod göndərildi.")
		if r.get("devCode", "") != "":
			f.code = str(r.devCode)
		_build()
