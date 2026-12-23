extends Node
## Autoload "Net": the online server (server/index.ts, the same one the phone app uses).
## The address, the account token and the player's name are kept in user://net.cfg.
## call_api() is awaited: var r := await Net.call_api("GET", "/api/games") → {ok, status, data, error}.
## A WebSocket brings "something changed" pings (game / friends / bot / achievements) and reconnects by itself.

signal game_changed(id: String)
signal friends_changed
signal bot_note(note: Dictionary)
signal achievements_changed ## the server credited a game: ask Awards for the news
signal wallet_changed ## Qut changed on the server (a game credited, an itch payment): ask the store
signal mail_changed ## a new letter came (server/mail.ts)

const CFG := "user://net.cfg"
## the game's server on the official domain (Caddy passes /api and /ws to it; docs/domain-deploy.md)
const DEFAULT_SERVER := "https://tengriwarofkhans.com"
## the address builds before the domain move used: the old ocaq.net HTTPS proxy in front of the same server, so the
## same accounts. A saved copy of it is moved to DEFAULT_SERVER when the sign-in is read (migrate_server), and it
## answers in its place while the new domain cannot be reached at all (base_url). Remove it once that proxy is gone.
const LEGACY_SERVERS := ["https://api.ocaq.net/ramilisaugur", "http://api.ocaq.net/ramilisaugur"]
const LEGACY_SERVER := "https://api.ocaq.net/ramilisaugur"

var server := DEFAULT_SERVER
var token := ""
var user_name := ""
## true while, in this run, the official domain could not be reached and the old proxy answered instead (never saved)
var _legacy := false

var _ws: WebSocketPeer
var _ws_retry := 0.0
## installation, session and ad events for the admin panel (scripts/analytics.gd); sends nothing unless the server collects
var analytics: Node


func _ready() -> void:
	analytics = preload("res://scripts/analytics.gd").new()
	analytics.name = "Analytics"
	add_child(analytics)
	load_cfg()
	# tests and a local server: TENGRI_SERVER=http://127.0.0.1:1313
	var env := OS.get_environment("TENGRI_SERVER")
	if env != "":
		server = env


## The saved sign-in. The server's token does not expire, so it lasts until the player signs out, sets a new
## password or the account is deleted. If the app was closed in the middle of a save, the copy that was being
## written (.tmp) is used.
func load_cfg(file := CFG) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK and cfg.load(file + ".tmp") != OK:
		return
	var saved := str(cfg.get_value("net", "server", DEFAULT_SERVER))
	server = migrate_server(saved)
	token = cfg.get_value("net", "token", "")
	user_name = cfg.get_value("net", "name", "")
	# the old address moves to the official domain once, with the sign-in, name and everything else kept
	if server != saved.strip_edges().trim_suffix("/"):
		save_cfg(file)


## A saved server address as it should be used now: the old ocaq.net proxy (or nothing) becomes the official
## domain; any other address (a test or local server) stays as it is.
static func migrate_server(url: String) -> String:
	var u := url.strip_edges().trim_suffix("/")
	if u == "" or u.to_lower() in LEGACY_SERVERS:
		return DEFAULT_SERVER
	return u


## The address requests go to: the saved server, or the old proxy while the official domain cannot be reached
func base_url() -> String:
	return LEGACY_SERVER if _legacy and server == DEFAULT_SERVER else server


## The official domain could not be reached at all (no such name yet, no certificate yet, nothing listening):
## the same request goes once more through the old proxy. A timeout or any answer of the server does not count.
func _use_legacy(result: int) -> bool:
	if _legacy or server != DEFAULT_SERVER:
		return false
	if not (result in [HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, HTTPRequest.RESULT_CONNECTION_ERROR]):
		return false
	_legacy = true
	return true


## Written to a .tmp file first and then put in place, so a phone that closes the app mid-write
## never leaves a half-written file that forgets the sign-in.
func save_cfg(file := CFG) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("net", "server", server)
	cfg.set_value("net", "token", token)
	cfg.set_value("net", "name", user_name)
	var tmp := file + ".tmp"
	if cfg.save(tmp) != OK:
		cfg.save(file)
		return
	if DirAccess.rename_absolute(tmp, file) != OK:
		cfg.save(file)
		DirAccess.remove_absolute(tmp)


func _save() -> void:
	save_cfg()


## Only the game server's own answer that the saved sign-in is gone signs the player out (account deleted,
## new password, signed out by the admin). A wrong password, or a 401 page from a proxy or a hotel Wi-Fi,
## keeps the sign-in. Older servers send no signedOut, only their error text.
static func ends_session(code: int, data) -> bool:
	if code != 401 or not data is Dictionary:
		return false
	return data.get("signedOut", false) == true or str(data.get("error", "")) == "Qeydiyyat lazımdır — hesabına daxil ol"


func logged_in() -> bool:
	return token != ""


## An analytics event (scripts/analytics.gd): dropped at once when the server does not collect
func track(event_name: String, data: Dictionary = {}) -> void:
	if analytics != null:
		analytics.track(event_name, data)


func logout() -> void:
	track("logout")
	token = ""
	user_name = ""
	_save()
	if _ws != null:
		_ws.close()
	_ws = null


func set_server(url: String) -> void:
	server = url.strip_edges().trim_suffix("/")
	_legacy = false
	_save()


## One request. The server answers errors in Azerbaijani; they come back translated.
func call_api(method: String, path: String, body = null, extra_headers := {}) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = 20.0
	add_child(req)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	for k in extra_headers:
		headers.append("%s: %s" % [k, extra_headers[k]])
	if analytics != null:
		var ah: Dictionary = analytics.header()
		for k in ah:
			headers.append("%s: %s" % [k, ah[k]])
	var m := HTTPClient.METHOD_POST if method == "POST" else HTTPClient.METHOD_GET
	var err := req.request(base_url() + path, headers, m, "" if body == null else JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return _fail(0, I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et."))
	var res: Array = await req.request_completed
	req.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	if result != HTTPRequest.RESULT_SUCCESS:
		if _use_legacy(result):
			return await call_api(method, path, body, extra_headers)
		# the old proxy failed too: next time the official domain is tried first again
		_legacy = false
		return _fail(0, I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et."))
	var text: String = (res[3] as PackedByteArray).get_string_from_utf8()
	# a proxy or a server that is down can answer with an HTML page: that is not JSON
	var data = {}
	if text.begins_with("{") or text.begins_with("["):
		var j := JSON.new()
		if j.parse(text) == OK:
			data = j.data
	if data == null:
		data = {}
	var needs_int_conversion := text.length() >= 16384
	if data is Dictionary:
		needs_int_conversion = needs_int_conversion or data.has("view") or data.has("round") or data.has("orders")
	if needs_int_conversion and not (data is Dictionary and data.get("unchanged", false)):
		data = JS.ints(data)
	if code < 200 or code >= 300:
		if ends_session(code, data):
			logout()
		var msg: String = data.get("error", "Server xətası ({n})") if data is Dictionary else "Server xətası ({n})"
		# some errors carry values for the template, e.g. {"email": "ad@gmail.com"} after a typo
		var params := {"n": code}
		if data is Dictionary and data.get("params") is Dictionary:
			params.merge(data.params, true)
		var r := _fail(code, I18n.t(msg, params))
		r["params"] = params
		# the server's answer stays readable after an error (e.g. under13, deleted)
		if data is Dictionary:
			r["data"] = data
		return r
	return {"ok": true, "status": code, "data": data, "error": ""}


func _fail(code: int, msg: String) -> Dictionary:
	return {"ok": false, "status": code, "data": {}, "error": msg}


# ---------- accounts ----------


func _remember(r: Dictionary) -> Dictionary:
	if r.ok:
		token = r.data.token
		user_name = r.data.user.name
		_save()
		_connect_ws()
	return r


## Sign-up step 1: the server checks the details and mails a 6-digit code (data.devCode on test servers).
## `consent` is the version of the privacy rules the player ticked «Qaydaları oxudum və qəbul edirəm» for
## (Privacy.version()); the server makes no account without it.
## age: {"birthYear", "birthMonth", "parentConsent"} from the sign-up form (only "under 18 or not" is kept)
func start_signup(username: String, email: String, password: String, consent: int, age: Dictionary = {}, invite_code := "") -> Dictionary:
	var body := {"username": username, "email": email, "password": password, "consentVersion": consent}
	body.merge(age)
	if invite_code != "":
		body["inviteCode"] = invite_code
	track("registration_started")
	return await call_api("POST", "/api/auth/register", body)


## The player accepted this version of the privacy rules again (a new version, or an account from before them)
## (the age is asked again too; a player under 13 loses the account and is signed out)
func accept_privacy(version: int, age: Dictionary = {}) -> Dictionary:
	var body := {"version": version}
	body.merge(age)
	return await call_api("POST", "/api/me/consent", body)


## A report about another player: {"userId": …} or {"gameId": …, "seat": …}, a reason (name, cheat, abuse, other)
func report(target: Dictionary, reason: String, note := "") -> Dictionary:
	var body := {"reason": reason, "note": note}
	body.merge(target)
	return await call_api("POST", "/api/report", body)


## Sign-up step 2: the code creates the account and logs in
func finish_signup(email: String, code: String) -> Dictionary:
	var r := _remember(await call_api("POST", "/api/auth/register/verify", {"email": email, "code": code}, invite_device()))
	if r.ok:
		track("registration_completed")
	return r


## The header the friend invite's requests carry: this installation's random id, so the server can tell
## accounts made on the same phone (server/invites.ts keeps only a hash of it)
func invite_device() -> Dictionary:
	return {"X-Invite-Device": analytics.device_id()} if analytics != null else {}


func login(login_name: String, password: String) -> Dictionary:
	var r := _remember(await call_api("POST", "/api/auth/login", {"login": login_name, "password": password}))
	if r.ok:
		track("login", {"method": "password"})
	return r


func start_reset(email: String) -> Dictionary:
	return await call_api("POST", "/api/auth/reset", {"email": email})


func finish_reset(email: String, code: String, password: String) -> Dictionary:
	var r := _remember(await call_api("POST", "/api/auth/reset/verify", {"email": email, "code": code, "password": password}))
	if r.ok:
		track("login", {"method": "reset"})
	return r


## Profil: a new username (shown at once in lobbies and running games too)
func change_username(username: String) -> Dictionary:
	return _remember(await call_api("POST", "/api/me/username", {"username": username}))


## Profil: a new e-mail, step 1 — the password, then a code goes to the new address
func start_email_change(email: String, password: String) -> Dictionary:
	return await call_api("POST", "/api/me/email", {"email": email, "password": password})


## Profil: a new e-mail, step 2 — the code from the new address switches the account over
func finish_email_change(code: String) -> Dictionary:
	return await call_api("POST", "/api/me/email/verify", {"code": code})


# ---------- live pings ----------


func _process(delta: float) -> void:
	if token == "":
		return
	if _ws == null:
		_ws_retry -= delta
		if _ws_retry <= 0.0:
			_connect_ws()
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				var d = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
				if not d is Dictionary:
					continue
				match d.get("type", ""):
					"game":
						game_changed.emit(String(d.get("id", "")))
					"friends":
						friends_changed.emit()
					"bot":
						bot_note.emit(d)
					"achievements":
						achievements_changed.emit()
					"wallet":
						wallet_changed.emit()
					"mail":
						mail_changed.emit()
		WebSocketPeer.STATE_CLOSED:
			_ws = null
			_ws_retry = 3.0


func _connect_ws() -> void:
	if token == "":
		return
	if _ws != null:
		_ws.close()
	_ws = WebSocketPeer.new()
	var url := base_url().replace("https://", "wss://").replace("http://", "ws://") + "/ws?token=" + token.uri_encode()
	if _ws.connect_to_url(url) != OK:
		_ws = null
		_ws_retry = 3.0


## "1 dəq", "24 saat"… (labels translated with I18n.t)
const TURN_TIMES := [[60, "1 dəq"], [180, "3 dəq"], [300, "5 dəq"], [420, "7 dəq"], [600, "10 dəq"], [86400, "24 saat"], [0, "Limitsiz"]]


static func turn_time_label(sec: int) -> String:
	for t in TURN_TIMES:
		if t[0] == sec:
			return I18n.t(t[1])
	return "%ds" % sec
