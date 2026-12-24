extends Node
## App analytics for the admin panel (server/analytics.ts): this installation, its sessions and a few events
## (app opened / to the background / back, sign-in, sign-up, sign-out, rewarded-ad steps). A child of the "Net"
## autoload (Net.analytics), not an autoload of its own, so desktop packs keep the same base.
##
## Nothing leaves the device while the server's switch is off: the app asks GET /api/t/config once per start and,
## when it says collect = false, drops every event and sends no installation id. With it on, events are queued,
## sent in batches (POST /api/t/events) every 30 seconds and when the app goes to the background, and kept on disk
## until the server has them (a phone without internet sends them later). Each event has its own id, so a batch
## sent twice is stored once.
##
## Ids: installation_id = random, made once per installation (user://install.cfg; a reinstall or cleared data
## makes a new one: it is not a device id). session_id = new for each app start, and again after 30 minutes in
## the background. Sent device fields: platform, model, OS version, the game's build, screen size, language.
## No IMEI, MAC address, advertising id or anything typed by the player.
## The friend invite (Dostlar → «Dostunu dəvət et», a code at sign-up) also sends the installation id, whatever the
## switch, only with its own requests (X-Invite-Device): the server keeps a hash of it so that accounts made on the
## same phone get no invite reward (server/invites.ts).

const CFG := "user://install.cfg"
const QUEUE_FILE := "user://analytics_queue.json"
const HEARTBEAT_SEC := 60.0
const FLUSH_SEC := 30.0
const MAX_QUEUE := 500
const MAX_BATCH := 100
## after this long in the background the next start in the foreground is a new session
const NEW_SESSION_AFTER_MS := 30 * 60 * 1000

var installation_id := ""
var session_id := ""
## the server collects (known after /api/t/config); false until it said so
var enabled := false
var _known := false
var _queue: Array = []
var _heartbeat_left := HEARTBEAT_SEC
var _flush_left := 5.0
var _since_heartbeat := 0.0
var _in_background := false
var _background_at := 0
var _sending := false


func _ready() -> void:
	# a run from the Godot editor (development, CI tests) never reports: TENGRI_ANALYTICS=1 turns it on for testing
	if OS.has_feature("editor") and OS.get_environment("TENGRI_ANALYTICS") != "1":
		_known = true
		return
	_load_installation()
	_load_queue()
	_new_session()
	# queued now, sent once the server says it collects (dropped if it does not)
	track("app_open")
	_track_scene.call_deferred()
	_ask_server.call_deferred()


## Record an event. `data` keys the server knows for that event (server/analytics.ts EVENT_FIELDS); others are dropped there.
func track(event_name: String, data: Dictionary = {}) -> void:
	if _known and not enabled:
		return
	var e := {"id": "e" + _rand_hex(12), "name": event_name, "at": _now_ms(), "sid": session_id}
	if not data.is_empty():
		e["data"] = data
	_queue.append(e)
	if _queue.size() > MAX_QUEUE:
		_queue = _queue.slice(_queue.size() - MAX_QUEUE)


## The header the Net requests carry while collecting, so the server links the signed-in account to this installation
func header() -> Dictionary:
	return {"X-Installation-Id": installation_id} if enabled else {}


func _process(delta: float) -> void:
	if not enabled or _in_background:
		return
	_since_heartbeat += delta
	_heartbeat_left -= delta
	if _heartbeat_left <= 0.0:
		_heartbeat_left = HEARTBEAT_SEC
		track("heartbeat", {"seconds": int(round(_since_heartbeat))})
		_since_heartbeat = 0.0
	_flush_left -= delta
	if _flush_left <= 0.0:
		_flush_left = FLUSH_SEC
		flush()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if _in_background:
				return
			_in_background = true
			_background_at = _now_ms()
			track("app_background", {"seconds": int(round(_since_heartbeat))})
			_since_heartbeat = 0.0
			_save_queue()
			flush()
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN:
			if not _in_background:
				return
			_in_background = false
			_heartbeat_left = HEARTBEAT_SEC
			if _now_ms() - _background_at > NEW_SESSION_AFTER_MS:
				track("session_ended")
				_new_session()
				track("app_open")
				_track_scene()
			else:
				track("app_foreground")
		NOTIFICATION_WM_CLOSE_REQUEST:
			track("session_ended", {"seconds": int(round(_since_heartbeat))})
			_save_queue()
			flush()


## Send what is queued, one session's events per request (in the order they happened)
func flush() -> void:
	if not enabled or _sending or _queue.is_empty():
		return
	_sending = true
	var sid := str(_queue[0].get("sid", session_id))
	var batch: Array = []
	for e in _queue:
		if str(e.get("sid", "")) != sid or batch.size() >= MAX_BATCH:
			break
		var out := {"id": e.id, "name": e.name, "at": e.at}
		if e.has("data"):
			out["data"] = e.data
		batch.append(out)
	var body := {"installationId": installation_id, "sessionId": sid, "device": device(), "events": batch}
	var r: Dictionary = await Net.call_api("POST", "/api/t/events", body)
	_sending = false
	if r.ok:
		_queue = _queue.slice(batch.size())
		if r.data is Dictionary and r.data.get("collect", true) == false:
			_turn_off()
			return
		_save_queue()
	elif int(r.status) == 400:
		# the server refused this batch (an old app's event, a bad id): drop it rather than send it forever
		_queue = _queue.slice(batch.size())
		_save_queue()


## What the server keeps about this installation
func device() -> Dictionary:
	var size := DisplayServer.screen_get_size()
	return {
		"platform": OS.get_name(),
		"model": OS.get_model_name(),
		"os": OS.get_version(),
		"app": str(Boot.build),
		"screen": "%dx%d" % [size.x, size.y],
		"locale": OS.get_locale_language(),
	}


func _ask_server() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/t/config")
	if not r.ok or not r.data is Dictionary:
		# no answer (offline, old server): keep the queue and ask again at the next start
		return
	_known = true
	enabled = r.data.get("collect", false) == true
	if not enabled:
		_turn_off()
		return
	flush()


func _turn_off() -> void:
	enabled = false
	_known = true
	_queue.clear()
	if FileAccess.file_exists(QUEUE_FILE):
		DirAccess.remove_absolute(QUEUE_FILE)


## The scene on screen now (a session's first place: App.go reports the later ones)
func _track_scene() -> void:
	var sc := get_tree().current_scene
	if sc != null and sc.scene_file_path != "":
		track("screen", {"name": sc.scene_file_path.get_file().get_basename()})


func _new_session() -> void:
	session_id = "s" + _rand_hex(16)
	_since_heartbeat = 0.0


func _load_installation() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		installation_id = str(cfg.get_value("install", "id", ""))
	if installation_id.length() < 16:
		installation_id = "i" + _rand_hex(16)
		cfg.set_value("install", "id", installation_id)
		cfg.set_value("install", "created", _now_ms())
		cfg.save(CFG)


func _load_queue() -> void:
	if not FileAccess.file_exists(QUEUE_FILE):
		return
	var j = JSON.parse_string(FileAccess.get_file_as_string(QUEUE_FILE))
	if j is Array:
		_queue = j.slice(maxi(0, j.size() - MAX_QUEUE)) + _queue


func _save_queue() -> void:
	if not enabled and _known:
		return
	var f := FileAccess.open(QUEUE_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_queue))


static func _rand_hex(bytes: int) -> String:
	return Crypto.new().generate_random_bytes(bytes).hex_encode()


static func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


## This installation's id for the friend invite's requests (made now if there is none yet)
func device_id() -> String:
	if installation_id == "":
		_load_installation()
	return installation_id
