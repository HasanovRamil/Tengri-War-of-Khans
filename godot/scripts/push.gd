class_name PushDevice
extends Node
## Notifications the server sends (Android, the Play build): the player's turn in an online game while the app is
## closed, and coupons and news. A child of the "App" autoload (App.push). There is no Java code of ours: the
## library comes with addons/tengri_push and is reached through JavaClassWrapper, and Android shows the notification
## by itself while the app is closed. Without the library (PC, web, the debug APK) nothing happens.
## The phone's token goes to the server only when the player is signed in and allows notifications
## (Reminders.is_on), and is taken back on sign-out or when they are switched off. Nothing is made before that:
## the library's own automatic start is off (addons/tengri_push).

const CFG := "user://settings.cfg"
const MESSAGING := "com.google.firebase.messaging.FirebaseMessaging"
const WAIT_MS := 20000
## the same registration is not sent again within this time
const REPEAT := 86400
const CH_TURN := "tengri_turn"
const CH_NEWS := "tengri_news"

var _token := ""
var _sent := ""
var _sent_at := 0
var _busy := false
## something changed while a registration was on its way
var _again := false


func _ready() -> void:
	# Android's own question was answered with yes
	if App.reminders != null:
		App.reminders.permission_answered.connect(func(granted: bool):
			if granted:
				sync())


static func supported() -> bool:
	return OS.has_feature("android") and OS.has_feature("template") and Engine.has_singleton("AndroidRuntime")


# ---------- the switches (Ayarlar) ----------


## kind: "turn" (on unless switched off) or "news" (off until the player says yes to it)
static func wants(kind: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	return bool(cfg.get_value("notif", kind, kind == "turn"))


static func set_wants(kind: String, on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("notif", kind, on)
	cfg.save(CFG)


# ---------- the server ----------


## What the server should know now: called when the home screen opens and after a switch changes
func sync() -> void:
	if not supported() or not Net.logged_in():
		return
	if _busy:
		_again = true
		return
	_busy = true
	_again = false
	await _register()
	_busy = false
	if _again:
		sync()


func _register() -> void:
	var turn := wants("turn")
	var news := wants("news")
	if App.reminders == null or not App.reminders.is_on() or not (turn or news):
		await forget()
		return
	if _token == "":
		_token = await _ask_token()
	if _token != "" and Net.logged_in():
		var now := int(Time.get_unix_time_from_system())
		var what := "%s|%s|%s|%s|%s" % [Net.user_name, _token, I18n.lang, turn, news]
		if what != _sent or now - _sent_at > REPEAT:
			var r: Dictionary = await Net.call_api("POST", "/api/push/device", {"token": _token, "lang": I18n.lang, "turn": turn, "news": news})
			if r.ok:
				_sent = what
				_sent_at = now
				_remember(_token)


## Take this phone off the account. Before signing out: the request leaves with the account's key at once, so
## the caller need not wait for the answer
func forget() -> void:
	if not supported() or not Net.logged_in():
		return
	var t := _token if _token != "" else _registered()
	if t == "" or _registered() == "":
		return
	_sent = ""
	_remember("")
	await Net.call_api("POST", "/api/push/forget", {"token": t})


## the token the server has for this phone ("" = none), kept for the sign-out
func _registered() -> String:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	return str(cfg.get_value("notif", "push_token", ""))


func _remember(token: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("notif", "push_token", token)
	cfg.save(CFG)


## The device token from Firebase ("" = none: no library, no Google Play services, no internet)
func _ask_token() -> String:
	var fm = JavaClassWrapper.wrap(MESSAGING)
	if fm == null:
		return ""
	var m = fm.getInstance()
	if m == null:
		return ""
	var task = m.getToken()
	if task == null:
		return ""
	var until := Time.get_ticks_msec() + WAIT_MS
	while not task.isComplete():
		if Time.get_ticks_msec() > until:
			return ""
		await get_tree().create_timer(0.25).timeout
	if not task.isSuccessful():
		return ""
	var t = task.getResult()
	return "" if t == null else str(t)


# ---------- a tap on a notification ----------


## The notification the app was opened from: {"kind", "game"}; {} = none. Taken once
func take_opened() -> Dictionary:
	if not supported():
		return {}
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var intent = activity.getIntent() if activity != null else null
	if intent == null:
		return {}
	var kind = intent.getStringExtra("kind")
	if kind == null or not str(kind) in ["turn", "news"]:
		return {}
	var game = intent.getStringExtra("game")
	intent.removeExtra("kind")
	return {"kind": str(kind), "game": "" if game == null else str(game)}


## Open what the tapped notification is about. true = another screen opens
func route(o: Dictionary) -> bool:
	if o.is_empty() or not Net.logged_in():
		return false
	if o.kind == "turn" and String(o.get("game", "")) != "":
		App.open_online(o.game)
		return true
	if o.kind == "news":
		App.go("mail")
		return true
	return false


func _notification(what: int) -> void:
	# a tap while the app was in the background: only from the home screen, a game is never interrupted
	if what == NOTIFICATION_APPLICATION_RESUMED and supported():
		var sc := get_tree().current_scene
		if sc != null and sc.scene_file_path == "res://scenes/home.tscn":
			route.call_deferred(take_opened())
