extends Node
## Autoload "Store": which ruler levels this player owns, Google Play purchases and usage counters.
## The same rules as src/game/store.ts (the server):
##   king_<civ>_<1|2|3>, pack_<civ>_all (all three, 25% off), pack_<civ>_23 (levels 2+3, 25% off)
##   a level can be bought only after the one below it; 14 states have level 1 free (shared/store.json)
## Owned levels come from three places, kept together in user://store.cfg:
##   Google Play purchases on this phone · the account on the server (purchases, admin gifts) · premium.
## Google Play needs the "GodotGooglePlayBilling" plugin (Godot AssetLib) on Android; elsewhere buying is off.
const Privacy := preload("res://scripts/ui/privacy.gd")

signal changed
signal message(text: String)
signal login_required
## Qut changed (the wallet below came back from the server)
signal wallet_changed
# CI validation: guest purchase access is guarded before platform billing starts.

const CFG := "user://store.cfg"
const BILLING_SCRIPT := "res://addons/GodotGooglePlayBilling/BillingClient.gd"
const PURCHASED := 1 # BillingClient.PurchaseState.PURCHASED
const PENDING := 2
const RC_OK := 0
const INAPP := 0

var data: Dictionary = {}
var _server_hold = null


## States whose sale is paused (the server's list once known, else the app's own)
func sale_hold() -> Array:
	if _server_hold is Array:
		return _server_hold
	return data.get("saleHold", [])
var owned: Array = [] ## "civId:level"
## Levels Google Play says this phone owns right now (a refunded purchase is not among them)
var _play_owned: Array = []
var premium := false
## false for accounts made after the roster: no free 1st rulers, the starter chest instead (src/game/store.ts)
var free_level1 := true
var prices: Dictionary = {} ## product id -> price text from Google Play

var _billing: Node = null
var _usage_left := 60.0
var _itch_market := "world" ## Windows / web: the price market the server found from the IP
var _was_logged_in := false
## Qut: the account's wallet as the server sent it (GET /api/wallet, src/game/wallet.ts); {} = not loaded
var wallet: Dictionary = {}
var wallet_loading := false


func _ready() -> void:
	Data.ensure()
	data = JS.load_json("res://shared/store.json")
	var cfg := ConfigFile.new()
	if cfg.load(CFG) == OK:
		owned = cfg.get_value("store", "owned", [])
		premium = cfg.get_value("store", "premium", false)
		free_level1 = cfg.get_value("store", "freeLevel1", true)
	_was_logged_in = Net.logged_in()
	# The local cache also contains account gifts/purchases. Never expose those to a signed-out
	# visitor; Android restores genuine Play purchases below through BillingClient.
	if not _was_logged_in and OS.get_name() != "Android":
		_clear_guest_entitlements()
	_start_billing()
	if OS.get_name() != "Android":
		_load_itch_market()
	# usage: one app open, then the seconds while the app is open
	if Net.logged_in():
		Net.call_api("POST", "/api/me/session")
		sync_account()
	Net.wallet_changed.connect(load_wallet)
	Net.achievements_changed.connect(load_wallet)


func _process(delta: float) -> void:
	var signed_in := Net.logged_in()
	if _was_logged_in and not signed_in:
		_clear_guest_entitlements()
	_was_logged_in = signed_in
	_usage_left -= delta
	if _usage_left <= 0.0:
		_usage_left = 60.0
		if Net.logged_in():
			Net.call_api("POST", "/api/me/ping", {"seconds": 60})


func _clear_guest_entitlements() -> void:
	wallet = {}
	if owned.is_empty() and not premium:
		return
	owned.clear()
	premium = false
	free_level1 = true
	_save()
	changed.emit()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("store", "owned", owned)
	cfg.set_value("store", "premium", premium)
	cfg.set_value("store", "freeLevel1", free_level1)
	cfg.save(CFG)


# ---------- rules ----------


func is_free(civ: String, level: int) -> bool:
	return free_level1 and level == 1 and data.get("freeLevel1", []).has(civ)


## Does this player hold the roster ruler (shared/roster.json id)? A ruler with an old id goes by that level.
func owns_ruler(id: String) -> bool:
	Data.ensure()
	if premium or owned.has(id):
		return true
	# a ruler the catalogue had twice: the dropped id (shared/roster.json "merged") holds the kept ruler
	for gone in Data.roster_merged:
		if Data.roster_merged[gone] == id and owned.has(gone):
			return true
	var r = Data.roster.get(id)
	if r == null or not (r.get("legacy") is String):
		return false
	var parts := String(r.legacy).split(":")
	return owns(parts[0], int(parts[1]))


## The roster rulers of a state this player holds and can play, in roster order
func owned_rulers(civ: String) -> Array:
	Data.ensure()
	var out := []
	for id in Data.roster:
		var r: Dictionary = Data.roster[id]
		if r.civId == civ and r.has("unitType") and owns_ruler(id):
			out.append(id)
	return out


func owns(civ: String, level: int) -> bool:
	return premium or is_free(civ, level) or owned.has("%s:%d" % [civ, level])


## Online play opens once any ruler is bought or gifted (the free level-1 rulers don't count), or with premium
func can_play_online() -> bool:
	return premium or not owned.is_empty()


## The ruler index (0..2) a state starts with: the highest owned one, or -1 when none is owned
func best_ruler(civ: String) -> int:
	for lvl in [3, 2, 1]:
		if owns(civ, lvl):
			return lvl - 1
	return -1


func product_id(kind: String, civ: String, part: String) -> String:
	return "%s_%s_%s" % [kind, civ.to_lower(), part]


## {id, civ, levels} or {} for an unknown id
func parse(id: String) -> Dictionary:
	Data.ensure()
	var parts := id.split("_")
	if parts.size() != 3:
		return {}
	var civ := ""
	for c in Data.civs:
		if String(c).to_lower() == parts[1]:
			civ = c
	if civ == "":
		return {}
	if parts[0] == "king" and parts[2] in ["1", "2", "3"]:
		return {"id": id, "civ": civ, "levels": [int(parts[2])]}
	if parts[0] == "pack" and parts[2] == "all" and not data.get("freeLevel1", []).has(civ):
		return {"id": id, "civ": civ, "levels": [1, 2, 3]}
	if parts[0] == "pack" and parts[2] == "23":
		return {"id": id, "civ": civ, "levels": [2, 3]}
	return {}


## Why it can't be bought now ("" = it can)
func buy_blocker(p: Dictionary) -> String:
	var civ: String = p.civ
	var levels: Array = p.levels
	var all_owned := true
	for l in levels:
		if not owns(civ, l):
			all_owned = false
	if all_owned:
		return "Bu artıq səndədir"
	if sale_hold().has(civ):
		return "Satış müvəqqəti dayandırılıb"
	if levels.size() == 1:
		var l: int = levels[0]
		if l > 1 and not owns(civ, l - 1):
			return I18n.t("Əvvəl {n}-ci səviyyəni al", {"n": l - 1})
		return ""
	if levels.has(1):
		# Full kingdom pack is offered only when none of its three rulers is owned.
		for level in levels:
			if owns(civ, int(level)):
				return "Krallıq təklifi artıq əlçatan deyil"
		return ""
	if not owns(civ, 1):
		return "Əvvəl 1-ci səviyyəni al"
	# The 2-ruler kingdom pack is available only while both levels 2 and 3 are unowned.
	if owns(civ, 2) or owns(civ, 3):
		return "Qalan səviyyəni ayrıca al"
	return ""


## Products shown for a state: individual rulers plus exactly one eligible 25% kingdom bundle.
func offers_for(civ: String) -> Array:
	var out := []
	for l in [1, 2, 3]:
		if not owns(civ, l):
			out.append(parse(product_id("king", civ, str(l))))
	var bundle := {}
	if not owns(civ, 1) and not data.get("freeLevel1", []).has(civ):
		bundle = parse(product_id("pack", civ, "all"))
	elif owns(civ, 1) and not owns(civ, 2) and not owns(civ, 3):
		bundle = parse(product_id("pack", civ, "23"))
	if not bundle.is_empty() and buy_blocker(bundle) == "":
		out.append(bundle)
	return out


## Price market. Android (Google Play), from the phone's country: AZ 50%, high-wage developed countries
## +50%, the rest standard; Play shows its real price once loaded. Computer / web (itch.io), from the
## server: the Turkic states (Azerbaijan included) standard, every other country +50%.
func market() -> String:
	# itch.io (Windows / web): the server picks the market from the IP and sells that sub-product
	if OS.get_name() != "Android":
		return _itch_market
	var loc := OS.get_locale()
	var country := loc.get_slice("_", 1).to_upper() if loc.contains("_") else ""
	if country == "" and OS.get_locale_language() == "az":
		country = "AZ"
	var m: Dictionary = data.get("markets", {})
	for k in ["az", "high"]:
		if (m.get(k, []) as Array).has(country):
			return k
	return "world"


func price_text(p: Dictionary) -> String:
	if prices.has(p.id):
		return prices[p.id]
	var table: Array = data.prices.get(market(), data.prices.world)
	var sum := 0.0
	for l in p.levels:
		sum += float(table[l - 1])
	if p.levels.size() > 1:
		sum = round(sum * (1.0 - float(data.bundleDiscount)) * 100.0) / 100.0
	return "$%.2f" % sum


func all_product_ids() -> Array:
	var out := qut_pack_ids()
	for c in Data.civs:
		for part in ["1", "2", "3"]:
			if not is_free(c, int(part)):
				out.append(product_id("king", c, part))
		if not data.get("freeLevel1", []).has(c):
			out.append(product_id("pack", c, "all"))
		out.append(product_id("pack", c, "23"))
	return out


func _grant(p: Dictionary) -> void:
	var added := false
	for l in p.levels:
		var key := "%s:%d" % [p.civ, l]
		if not owned.has(key):
			owned.append(key)
			added = true
	if not added:
		return
	_save()
	changed.emit()


# ---------- account ----------


## The account has not accepted this version of the privacy rules (an account from before them, or the rules
## went up): ask again. A server that knows nothing of the rules (no privacyVersion), or that does not know this
## version yet, asks nothing.
static func needs_privacy(me) -> bool:
	if not me is Dictionary or not me.has("privacyVersion"):
		return false
	var want := Privacy.version()
	return int(me.privacyVersion) >= want and int(me.get("consentVersion", 0)) < want


## Bring in what the account holds on the server (purchases on other phones, admin gifts, premium)
func sync_account() -> void:
	if not Net.logged_in():
		return
	var r: Dictionary = await Net.call_api("GET", "/api/me")
	if not r.ok:
		return
	if needs_privacy(r.data):
		Privacy.ask_again(get_tree())
	# screens redraw on `changed` (closing open windows, scrolling to the top), and this runs
	# every 10 s while an itch purchase is open and whenever the window gets focus: only say so
	# when the account really holds something new
	var was_premium := premium
	var added := false
	premium = bool(r.data.get("premium", false))
	var free_now := bool(r.data.get("freeLevel1", true))
	if free_now != free_level1:
		free_level1 = free_now
		added = true
	# the server decides which sales are paused, so a pause can be lifted without a new app
	var hold = r.data.get("saleHold")
	if hold is Array and (not (_server_hold is Array) or hold != _server_hold):
		_server_hold = hold
		added = true
	# the account is the truth: a refunded purchase leaves it, so it leaves this phone too
	# (Play purchases seen on this phone stay until the server has them)
	var now: Array = []
	for k in r.data.get("owned", []) + _play_owned:
		if not now.has(k):
			now.append(k)
	now.sort()
	var before := owned.duplicate()
	before.sort()
	if now != before:
		owned = now
		added = true
	if not added and premium == was_premium:
		return
	_save()
	changed.emit()


## An offline game started (counted on the account for the admin panel)
func count_offline_game() -> void:
	Net.track("offline_game")
	if Net.logged_in():
		Net.call_api("POST", "/api/me/offline-game")


# ---------- Google Play ----------


func can_buy_here() -> bool:
	return _billing != null


func _start_billing() -> void:
	if not Engine.has_singleton("GodotGooglePlayBilling") or not ResourceLoader.exists(BILLING_SCRIPT):
		return
	_billing = load(BILLING_SCRIPT).new()
	add_child(_billing)
	_billing.connected.connect(_on_connected)
	_billing.query_product_details_response.connect(_on_product_details)
	_billing.query_purchases_response.connect(func(res): _on_purchases(res, true))
	_billing.on_purchase_updated.connect(_on_purchases)
	_billing.disconnected.connect(_reconnect_later)
	_billing.connect_error.connect(func(_code, _msg): _reconnect_later())
	_billing.start_connection()


## Google Play drops the connection now and then (Play Store updating, no network): try again
func _reconnect_later() -> void:
	await get_tree().create_timer(5.0).timeout
	if _billing != null and not _billing.is_ready():
		_billing.start_connection()


func _on_connected() -> void:
	_billing.query_product_details(all_product_ids(), INAPP)
	_billing.query_purchases(INAPP)


func _on_product_details(res: Dictionary) -> void:
	if int(res.get("response_code", -1)) != RC_OK:
		return
	for d in res.get("product_details", []):
		var offer = d.get("one_time_purchase_offer_details")
		if offer is Dictionary and offer.has("formatted_price"):
			prices[String(d.get("product_id", ""))] = String(offer.formatted_price)
	changed.emit()


## Both new purchases and the ones restored at start (full = the whole list) come here
func _on_purchases(res: Dictionary, full := false) -> void:
	var code := int(res.get("response_code", -1))
	if code == 1: # USER_CANCELED
		return
	if code != RC_OK:
		message.emit(I18n.t("Ödəniş alınmadı ({n})", {"n": code}))
		return
	var restored := []
	for pur in res.get("purchases", []):
		var state := int(pur.get("purchase_state", 0))
		if state == PENDING:
			message.emit(I18n.t("Ödəniş gözləmədədir — təsdiqlənəndə hökmdar açılacaq"))
			continue
		if state != PURCHASED:
			continue
		var token := String(pur.get("purchase_token", ""))
		# a Qut pack: the server credits it once, then it is consumed (so it can be bought again);
		# if the server can't be reached it stays unconsumed and comes back at the next start
		var qut_ids: Array = (pur.get("product_ids", []) as Array).filter(func(x): return qut_pack(String(x)).size() > 0)
		if not qut_ids.is_empty():
			_credit_qut(String(qut_ids[0]), token)
			continue
		for pid in pur.get("product_ids", []):
			var p := parse(String(pid))
			if p.is_empty():
				continue
			for l in p.levels:
				var key := "%s:%d" % [p.civ, l]
				restored.append(key)
				if not _play_owned.has(key):
					_play_owned.append(key)
			_grant(p)
			if Net.logged_in():
				Net.call_api("POST", "/api/store/purchase", {"productId": String(pid), "purchaseToken": token})
		# a one-time product must be acknowledged within 3 days or Google refunds it
		if not bool(pur.get("is_acknowledged", false)):
			_billing.acknowledge_purchase(token)
	# the full list at start: signed out, Google Play alone says what this phone owns, so drop
	# what was refunded
	if full and not Net.logged_in():
		var keep := restored.duplicate()
		keep.sort()
		var have := owned.duplicate()
		have.sort()
		if keep != have:
			owned = keep
			_save()
			changed.emit()


## Start the Google Play purchase screen (a ruler product, or a Qut pack from qut_pack())
func buy(p: Dictionary) -> void:
	if not Net.logged_in():
		message.emit(I18n.t("Hökmdar almaq üçün əvvəlcə hesab aç. Hesabın varsa, «Daxil ol»-a keç." if not p.has("qut") else "Qut almaq üçün əvvəlcə hesab aç. Hesabın varsa, «Daxil ol»-a keç."))
		login_required.emit()
		return
	var why := buy_blocker(p) if not p.has("qut") else ""
	if why != "":
		message.emit(I18n.t(why))
		return
	if _billing == null:
		_buy_itch(p)
		return
	if not _billing.is_ready():
		_billing.start_connection()
		message.emit(I18n.t("Google Play-ə qoşulur — bir neçə saniyədən sonra yenidən bas"))
		return
	var r: Dictionary = _billing.purchase(String(p.id))
	var code := int(r.get("response_code", -1))
	if code == 4: # ITEM_UNAVAILABLE: the product is not (yet) active in Play Console
		message.emit(I18n.t("Bu məhsul hələ Google Play-də satışa çıxmayıb"))
	elif code != RC_OK:
		message.emit(I18n.t("Ödəniş açılmadı ({n})", {"n": code}))


# ---------- itch.io (Windows / web): the server gives a purchase link, itch pays, the server grants ----------


## The same market the purchase link will use, so the store shows the price itch will ask
func _load_itch_market() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/store/market")
	if r.ok and str(r.data.get("market", "")) in ["az", "world", "high"]:
		# itch has no price under $1: never show the Azerbaijan (Play) price on a computer
		var m := "world" if str(r.data.market) == "az" else str(r.data.market)
		if m != _itch_market:
			_itch_market = m
			changed.emit()


var _itch_urls: Dictionary = {} ## product id -> purchase link (a second tap opens it at once)
var _itch_wait_until := 0.0


func _buy_itch(p: Dictionary) -> void:
	if OS.get_name() == "Android":
		# an Android build without Google Play Billing (debug APK, or an old Play build)
		message.emit(I18n.t("Bu versiyada ödəniş yoxdur — oyunu Play Store-dan yenilə"))
		return
	if not Net.logged_in():
		message.emit(I18n.t("Almaq üçün hesaba daxil ol"))
		return
	var url: String = _itch_urls.get(p.id, "")
	if url == "":
		var r: Dictionary = await Net.call_api("POST", "/api/store/itch-url", {"productId": String(p.id)})
		if not r.ok:
			message.emit(I18n.t(str(r.get("error", "Ödəniş açılmadı"))))
			return
		url = str(r.data.url)
		_itch_urls[p.id] = url
		var lm := str(r.data.get("market", _itch_market))
		lm = "world" if lm == "az" else lm
		if lm != _itch_market:
			_itch_market = lm
			changed.emit()
	if not _open_url(url):
		message.emit(I18n.t("Brauzer yeni pəncərəni blokladı — düyməni bir də bas"))
		return
	message.emit(I18n.t("itch.io-da ödə, sonra oyuna qayıt — hökmdar özü açılacaq" if not p.has("qut") else "itch.io-da ödə, sonra oyuna qayıt — Qut özü əlavə olunacaq"))
	_itch_wait_until = Time.get_ticks_msec() + 15 * 60 * 1000.0
	_poll_itch()


## The web build runs inside itch's page: window.open can be blocked, so say when it was
func _open_url(url: String) -> bool:
	if OS.has_feature("web"):
		return JavaScriptBridge.eval("!!window.open(%s, '_blank')" % JSON.stringify(url)) == true
	OS.shell_open(url)
	return true


## While a purchase is open, look at the account every 10 s (focus events don't always come on the web)
func _poll_itch() -> void:
	while Time.get_ticks_msec() < _itch_wait_until:
		await get_tree().create_timer(10.0).timeout
		var before := owned.size()
		var qut_before := qut()
		await sync_account()
		await load_wallet()
		if owned.size() > before:
			_itch_wait_until = 0.0
			message.emit(I18n.t("Hökmdar açıldı!"))
		elif qut() > qut_before:
			_itch_wait_until = 0.0
			message.emit(I18n.t("Qut əlavə olundu!"))


## Back from the browser: fetch what the account now holds
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and Time.get_ticks_msec() < _itch_wait_until:
		sync_account()
		load_wallet()


# ---------- Qut (the server keeps it: src/game/wallet.ts) ----------


func qut() -> int:
	return int(wallet.get("qut", 0))


func qut_pack_ids() -> Array:
	var out := []
	for p in data.get("qut", {}).get("packs", []):
		out.append(String(p.id))
	return out


## The pack {id, qut, bonus, usd, best} of a product id, {} for any other id
func qut_pack(id: String) -> Dictionary:
	for p in data.get("qut", {}).get("packs", []):
		if String(p.id) == id:
			return p
	return {}


## The pack's price: Google Play's text once loaded, else the list price of this market (itch: +50% abroad)
func qut_price_text(p: Dictionary) -> String:
	if prices.has(p.id):
		return prices[p.id]
	var usd := float(p.get("usd", 0.0))
	match market():
		"az":
			usd = maxf(0.3, round(usd * 50.0) / 100.0)
		"high":
			usd = round(usd * 150.0) / 100.0
	return "$%.2f" % usd


func load_wallet() -> void:
	if not Net.logged_in() or wallet_loading:
		return
	wallet_loading = true
	var r: Dictionary = await Net.call_api("GET", "/api/wallet")
	wallet_loading = false
	if r.ok and r.data is Dictionary:
		_take_wallet(r.data)


## A Qut action (daily, level, mission, chest, rotation, video): {ok, result, error}.
## A path starting with "/" is the whole path (/api/shop/..., /api/collections/...).
## Each action carries its own Idempotency-Key, so a retried request is never charged twice.
func wallet_act(path: String, body := {}) -> Dictionary:
	if not Net.logged_in():
		login_required.emit()
		return {"ok": false, "error": I18n.t("Qut üçün hesaba daxil ol")}
	var url := path if path.begins_with("/") else "/api/wallet/" + path
	var r: Dictionary = await Net.call_api("POST", url, body, {"Idempotency-Key": "%d-%d" % [Time.get_unix_time_from_system() * 1000.0, randi()]})
	if not r.ok:
		var params: Dictionary = r.get("params", {}) if r.get("params") is Dictionary else {}
		return {"ok": false, "error": I18n.t(str(r.get("error", "Xəta")), params)}
	if r.data is Dictionary and r.data.get("wallet") is Dictionary:
		_take_wallet(r.data.wallet)
	return {"ok": true, "result": r.data.get("result", {}) if r.data is Dictionary else {}}


func _take_wallet(w: Dictionary) -> void:
	wallet = w
	# rulers from a chest or the rotation are on the account: bring them in
	if w.get("owned") is Array:
		var now: Array = []
		for k in (w.owned as Array) + _play_owned:
			if not now.has(k):
				now.append(k)
		now.sort()
		var before := owned.duplicate()
		before.sort()
		if now != before:
			owned = now
			_save()
			changed.emit()
	wallet_changed.emit()


func _credit_qut(pid: String, token: String) -> void:
	if not Net.logged_in():
		return
	var r: Dictionary = await Net.call_api("POST", "/api/wallet/purchase", {"productId": pid, "purchaseToken": token})
	if not r.ok:
		message.emit(I18n.t(str(r.get("error", "Ödəniş alınmadı"))))
		return
	if _billing != null:
		_billing.consume_purchase(token)
	if r.data is Dictionary and r.data.get("wallet") is Dictionary:
		_take_wallet(r.data.wallet)
	if r.data is Dictionary and bool(r.data.get("credited", false)):
		message.emit(I18n.t("Qut əlavə olundu!"))
