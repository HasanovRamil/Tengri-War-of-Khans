class_name Reminders
extends Node
## Phone notifications planned on the phone itself (Android only, addons/NotificationSchedulerPlugin; no server,
## no Firebase). A child of the "App" autoload (App.reminders). Two kinds:
##   - "daily": «Bu günün mükafatı səni gözləyir» (signed in, the day's reward not taken)
##   - "game":  «İmperiyan {n}-ci turda qalıb» (a saved game against the computer, 24 h after the app was left)
## Rules: at most one a day, only 12:00–21:00 by the phone's own clock, none more than 7 days after the app was
## last open. Opening the app cancels the plan; leaving it (to the background, closed) plans again from what is
## true then. The Android permission is asked once, after the first finished game, with one sentence why; a "no"
## is not asked again (Ayarlar → Bildirişlər can turn them on). A tap opens the matching screen.
## Web, Windows, macOS, Linux and an Android build without the plugin: nothing happens (supported() is false).

const CFG := "user://settings.cfg"
const DAY := 86400
const FROM_HOUR := 12
const TO_HOUR := 21
## the usual time of the day's notification (between FROM_HOUR and TO_HOUR)
const SLOT_HOUR := 19
const MAX_DAYS := 7
## the plan's notification ids: ID_BASE + day 0 … MAX_DAYS (the day's reward), GAME_BASE + day (the saved game)
const ID_BASE := 7100
const GAME_BASE := 7200
const CHANNEL := "tengri_reminders"
const PLUGIN := "res://addons/NotificationSchedulerPlugin/NotificationScheduler.gd"
const DATA := "res://addons/NotificationSchedulerPlugin/model/NotificationData.gd"
const CHANNEL_SCRIPT := "res://addons/NotificationSchedulerPlugin/model/NotificationChannel.gd"

## tests: show the settings switch and the question on a PC
static var force_ui := false

var _sched: Node = null
var _ready_plugin := false
## the kind of the notification the app was opened from ("" = none), taken once by the home screen
var opened_kind := ""
## the last plan made (tests read it)
var last_plan: Array = []

signal permission_answered(granted: bool)


static func supported() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton("NotificationSchedulerPlugin")


## Is the switch in Ayarlar shown?
static func shows_switch() -> bool:
	return supported() or force_ui


# ---------- the plan (pure, tested) ----------


## The notifications to plan when the app is left at `now` (unix seconds), the phone `tz` seconds ahead of UTC.
## logged_in: a signed-in account (the day's reward needs one); claimed_today: the reward of today is taken;
## save_round: the round of the saved game against the computer (0 = none).
## Returns [{id, at, kind, round}], at most one per local day, each inside FROM_HOUR..TO_HOUR local time and
## before now + MAX_DAYS days.
static func plan(now: int, tz: int, logged_in: bool, claimed_today: bool, save_round: int) -> Array:
	var out := []
	var local_now := now + tz
	var midnight := local_now - posmod(local_now, DAY) # today 00:00, local
	var game_left := save_round > 0
	for d in MAX_DAYS + 1:
		var day0 := midnight + d * DAY - tz # this day's 00:00 in unix time
		var from := day0 + FROM_HOUR * 3600
		var to := day0 + TO_HOUR * 3600
		var slot := day0 + SLOT_HOUR * 3600
		var at := -1
		var kind := ""
		if game_left and to >= now + DAY:
			# the game left 24 hours ago: the first moment of a day's window after that
			at = slot if slot >= now + DAY else maxi(from, now + DAY)
			kind = "game"
			game_left = false
		elif logged_in and (d > 0 or not claimed_today) and slot > now + 1800:
			at = slot
			kind = "daily"
		if at < 0 or at > to or at < from or at >= now + MAX_DAYS * DAY:
			continue
		out.append({"id": (GAME_BASE if kind == "game" else ID_BASE) + d, "at": at, "kind": kind, "round": save_round})
	return out


# ---------- the phone ----------


func _ready() -> void:
	if not supported():
		return
	_sched = load(PLUGIN).new()
	add_child(_sched)
	_sched.initialization_completed.connect(_on_ready_plugin)
	_sched.notification_opened.connect(_on_opened)
	_sched.post_notifications_permission_granted.connect(func(_p): permission_answered.emit(true))
	_sched.post_notifications_permission_denied.connect(func(_p): permission_answered.emit(false))
	_sched.initialize()


func _on_ready_plugin() -> void:
	_ready_plugin = true
	var ch = load(CHANNEL_SCRIPT).new()
	ch.set_id(CHANNEL).set_name(I18n.t("Xatırlatmalar")).set_description(I18n.t("Gündəlik mükafat və yarımçıq oyun"))
	_sched.create_notification_channel(ch)
	# the channels of what the server sends (scripts/push.gd)
	for c in [[PushDevice.CH_TURN, "Onlayn oyun", "Onlayn oyunda növbəm çatanda"], [PushDevice.CH_NEWS, "Kupon və xəbərlər", "Kupon və xəbərlər"]]:
		var x = load(CHANNEL_SCRIPT).new()
		x.set_id(c[0]).set_name(I18n.t(c[1])).set_description(I18n.t(c[2]))
		_sched.create_notification_channel(x)
	# the app was started by a tap on one of ours
	opened_kind = kind_of(_sched.get_notification_id(-1))
	cancel_all()
	if opened_kind != "" and _on_home():
		route()


func _notification(what: int) -> void:
	if not _ready_plugin:
		return
	match what:
		NOTIFICATION_APPLICATION_RESUMED:
			cancel_all()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			schedule_now()


## The kind of a notification by its id: ID_BASE + day is the day's reward, GAME_BASE + day the saved game
static func kind_of(id: int) -> String:
	if id >= ID_BASE and id <= ID_BASE + MAX_DAYS:
		return "daily"
	if id >= GAME_BASE and id <= GAME_BASE + MAX_DAYS:
		return "game"
	return ""


func cancel_all() -> void:
	if not _ready_plugin:
		return
	for d in MAX_DAYS + 1:
		_sched.cancel(ID_BASE + d)
		_sched.cancel(GAME_BASE + d)


## Plan from what is true now (the app is being left)
func schedule_now() -> void:
	cancel_all()
	if not _ready_plugin or not enabled() or not _sched.has_post_notifications_permission():
		return
	var save = App.load_save()
	var rnd := 0
	if save != null and save.get("mode") == "ai" and typeof(save.get("state")) == TYPE_DICTIONARY:
		rnd = int(save.state.get("round", 0))
	var st: Dictionary = Store.wallet.get("streak", {}) if typeof(Store.wallet.get("streak")) == TYPE_DICTIONARY else {}
	var now := int(Time.get_unix_time_from_system())
	var tz := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	last_plan = plan(now, tz, Net.logged_in(), bool(st.get("claimedToday", false)), rnd)
	for p in last_plan:
		var n = load(DATA).new()
		var text := I18n.t("İmperiyan {n}-ci turda qalıb", {"n": p.round}) if p.kind == "game" else I18n.t("Bu günün mükafatı səni gözləyir")
		n.set_id(p.id).set_channel_id(CHANNEL).set_title("Tengri: War of Khans").set_content(text).set_delay(maxi(60, p.at - now))
		_sched.schedule(n)


## A tap while the app was in the background
func _on_opened(data) -> void:
	opened_kind = kind_of(int(data.get_id())) if data != null else ""
	if _on_home():
		route()
	elif not _in_game():
		opened_kind = ""


func _on_home() -> bool:
	var sc := get_tree().current_scene
	return sc != null and sc.scene_file_path == "res://scenes/home.tscn"


func _in_game() -> bool:
	var sc := get_tree().current_scene
	return sc != null and sc.scene_file_path == "res://scenes/game.tscn"


## Open the screen the tapped notification is about (once): the saved game; the day's reward is on home
func route() -> void:
	var k := opened_kind
	opened_kind = ""
	if k == "game" and App.load_save() != null:
		App.continue_game()


# ---------- the switch and the question ----------


func enabled() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	return bool(cfg.get_value("notif", "enabled", true))


func set_enabled(on: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("notif", "enabled", on)
	var sys_asked := bool(cfg.get_value("notif", "system_asked", false))
	if on and _ready_plugin and not _sched.has_post_notifications_permission():
		if sys_asked:
			# Android shows its question only once or twice; after a "no" the switch opens the app's page there
			_sched.open_app_info_settings()
		else:
			cfg.set_value("notif", "system_asked", true)
			_sched.request_post_notifications_permission()
	cfg.save(CFG)


## Is the switch shown on? (on, and on the phone Android allows them)
func is_on() -> bool:
	if not enabled():
		return false
	return not _ready_plugin or _sched.has_post_notifications_permission()


## Was the question asked already (once, after the first finished game)?
func asked() -> bool:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	# the question names online turns and coupons since the server can send them: who said yes to the older one
	# is asked once more; an "İndi yox" stays a no
	return bool(cfg.get_value("notif", "asked_push", false)) or (bool(cfg.get_value("notif", "asked", false)) and not bool(cfg.get_value("notif", "enabled", true)))


func _mark_asked() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("notif", "asked", true)
	cfg.set_value("notif", "asked_push", true)
	cfg.save(CFG)


## After a game ended: the first time, say in one sentence why, and ask (Android only). «İndi yox» turns them
## off and is not asked again; Ayarlar → Bildirişlər turns them on
func after_game(host: Control) -> void:
	if not shows_switch() or asked():
		return
	_mark_asked()
	ask(host)


func ask(host: Control) -> Control:
	var tg = load("res://scripts/ui/tg.gd")
	var u: float = tg.unit(host.get_viewport_rect().size)
	var cover: ColorRect = tg.veil(host, false)
	cover.name = "NotifAsk"
	var v: VBoxContainer = tg.window(cover, u)
	tg.window_head(v, I18n.t("Bildirişlər"), u, Callable())
	v.add_child(tg.para(I18n.t("Günün mükafatı, yarımçıq oyunun, onlayn oyunda növbən və yeni kuponlar haqqında telefonuna bildiriş göndərək? Hər birini Ayarlarda söndürə bilərsən."), 17.0, u, tg.TEXT, true, tg.BODY))
	var row: HBoxContainer = tg.row(u, 8.0)
	v.add_child(row)
	var no: Button = tg.button(I18n.t("İndi yox"), func():
		set_enabled(false)
		cover.queue_free(), false, u, 56.0, true, "", 19.0)
	no.name = "NotifNo"
	var yes: Button = tg.button(I18n.t("İcazə ver"), func():
		cover.queue_free()
		# the question named the coupons and news too
		PushDevice.set_wants("news", true)
		set_enabled(true)
		App.push.sync(), true, u, 56.0, true, "", 19.0)
	yes.name = "NotifYes"
	for b in [no, yes]:
		tg.fit(b, 112.0, u)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return cover
