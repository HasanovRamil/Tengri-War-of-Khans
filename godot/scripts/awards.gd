extends Node
## Autoload "Awards": the player's achievements (definitions: res://shared/achievements.json, rules:
## engine/achievements.gd = src/game/achievements.ts).
##
## The server is the only judge (server/achievements.ts): it counts online games itself and replays
## an offline game from its settings and the person's orders before it credits anything. So the app
## never unlocks on its own; it sends finished offline games, asks what the account holds and shows
## a popup for what is new. Rewards are only looks (medal, badge, title, frame): never gameplay.
##
## user://achievements.json  the last answer of the server (shown offline) + what was already shown
## user://achievements-outbox.json  offline games not yet taken by the server (kept across restarts)

signal changed

const Tg := preload("res://scripts/ui/tg.gd")
const CACHE := "user://achievements.json"
const OUTBOX := "user://achievements-outbox.json"
## the server takes at most 5 games of one account at a time; older ones are dropped
const MAX_OUTBOX := 5
## the antique gold of the achievement pages
const GOLD := Color("d4af37")

## The server's last answer: {progress, unlocked: {id: ms}, games, profile, cosmetics, queued, owner}
var data := {}
## Unlocks already celebrated on this device (popups are shown once)
var seen: Array = []
## Unlocks older than this (ms) are not celebrated: they were earned before this device first asked
var since := 0.0
var outbox: Array = []
var error := ""
var loading := false

var _sending := false
var _queue: Array = []
var _showing := false
## During a game no popup covers the map: new unlocks wait here until the game ends or is left
var _held: Array = []
var _hold := false
var _layer: CanvasLayer


func _ready() -> void:
	_load()
	Net.achievements_changed.connect(refresh)
	if Net.logged_in():
		refresh.call_deferred()


# ---------- what the account holds ----------


func unlocked_ids() -> Array:
	return (data.get("unlocked", {}) as Dictionary).keys() if mine() else []


func unlocked_at(id: String) -> float:
	return float(data.get("unlocked", {}).get(id, 0)) if mine() else 0.0


func progress() -> Dictionary:
	return data.get("progress", {}) if mine() else {}


## The cached answer belongs to the account signed in now
func mine() -> bool:
	return Net.logged_in() and str(data.get("owner", "")) == Net.user_name and data.has("unlocked")


## How far one achievement is: [current (at most the target), target]
func progress_of(a: Dictionary) -> Array:
	var target := int(a.target)
	if unlocked_at(String(a.id)) > 0:
		return [target, target]
	return [mini(Achievements.stat_value(progress(), String(a.stat), unlocked_ids().size()), target), target]


## Ask the server (and send what waits first). New unlocks get a popup.
func refresh() -> void:
	if not Net.logged_in() or loading:
		return
	loading = true
	await flush()
	var r: Dictionary = await Net.call_api("GET", "/api/achievements")
	loading = false
	if not r.ok:
		error = String(r.error)
		changed.emit()
		return
	error = ""
	var answer: Dictionary = r.data
	var first := str(data.get("owner", "")) != Net.user_name
	answer["owner"] = Net.user_name
	data = answer
	var now := Time.get_unix_time_from_system() * 1000.0
	if first or since <= 0.0:
		# a new device or account: what was earned before is not news (two minutes for a clock that is off)
		seen = []
		since = now - 120000.0
	var fresh: Array = []
	for id in data.get("unlocked", {}):
		if seen.has(id):
			continue
		seen.append(id)
		if float(data.unlocked[id]) >= since and not Achievements.by_id(id).is_empty():
			fresh.append(id)
	fresh.sort_custom(func(x, y): return float(data.unlocked[x]) < float(data.unlocked[y]))
	_save()
	changed.emit()
	if fresh.size():
		celebrate(fresh)


## Show the chosen title and frame on the profile (the server accepts only earned ones)
func set_profile(body: Dictionary) -> String:
	var r: Dictionary = await Net.call_api("POST", "/api/achievements/profile", body)
	if not r.ok:
		return String(r.error)
	var answer: Dictionary = r.data
	answer["owner"] = Net.user_name
	answer["queued"] = data.get("queued", 0)
	data = answer
	_save()
	changed.emit()
	return ""


# ---------- offline games ----------


## A finished (or left) offline game against the computer: its settings and the person's orders.
## Kept on disk until the server has it; the server replays it and decides.
func submit(record: Dictionary) -> void:
	if record.is_empty() or (record.get("orders", []) as Array).is_empty():
		return
	outbox.append({"record": record, "at": Time.get_unix_time_from_system()})
	while outbox.size() > MAX_OUTBOX:
		outbox.pop_front()
	_save_outbox()
	if Net.logged_in():
		await flush()
		# the server sends a ping when the replay is done; ask again in case the live channel is down
		for wait in [6.0, 20.0]:
			await get_tree().create_timer(wait).timeout
			if not loading:
				await refresh()


## Send the games that wait. A record the server refuses for good (400) is dropped; the rest wait.
func flush() -> void:
	if _sending or not Net.logged_in():
		return
	_sending = true
	while outbox.size():
		var r: Dictionary = await Net.call_api("POST", "/api/achievements/offline", {"record": outbox[0].record})
		if r.ok or int(r.status) == 400:
			if not r.ok:
				push_warning("achievements: offline game refused: " + String(r.error))
			outbox.pop_front()
			_save_outbox()
			continue
		break
	_sending = false


# ---------- the popup ----------


## While a game runs (on = true) new unlocks are kept back; on its end (or on leaving it) they are
## shown together, like "new achievements" after the match.
func hold_popups(on: bool) -> void:
	_hold = on
	if on or _held.is_empty():
		return
	var ids := _held.duplicate()
	_held.clear()
	celebrate(ids)


## "Nailiyyət açıldı": one small card at a time sliding down from the top; more than three become one line
func celebrate(ids: Array) -> void:
	if _hold:
		for id in ids:
			if not _held.has(id):
				_held.append(id)
		return
	var shown := ids.slice(0, 3)
	for id in shown:
		_queue.append(id)
	if ids.size() > shown.size():
		_queue.append("+%d" % (ids.size() - shown.size()))
	if not _showing:
		_next_popup()


func _next_popup() -> void:
	if _queue.is_empty():
		_showing = false
		return
	_showing = true
	if _layer == null or not is_instance_valid(_layer):
		_layer = CanvasLayer.new()
		_layer.layer = 120
		add_child(_layer)
	var item: String = _queue.pop_front()
	var card := popup_card(item)
	_layer.add_child(card)
	await get_tree().process_frame
	if not is_instance_valid(card):
		_next_popup()
		return
	var vw := card.get_viewport_rect().size.x
	var u := Tg.unit(card.get_viewport_rect().size)
	var w := minf(420.0 * u, vw - 24.0 * u)
	# its labels do not wrap, so the card is only as tall as its one row (a wrapping label measured
	# before it had a width made the card as tall as the screen)
	card.custom_minimum_size = Vector2(w, 0.0)
	card.reset_size()
	card.size = Vector2(w, card.get_combined_minimum_size().y)
	card.position = Vector2((vw - w) / 2.0, -card.size.y - 20.0)
	card.modulate.a = 0.0
	Sfx.play("levelup")
	var tw := card.create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "position:y", 24.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.3)
	tw.chain().tween_interval(3.2)
	tw.chain().tween_property(card, "modulate:a", 0.0, 0.4)
	await tw.finished
	if is_instance_valid(card):
		card.queue_free()
	_next_popup()


## The popup's card ("+3" = that many more). Also used by the tests.
func popup_card(item: String) -> PanelContainer:
	var a := Achievements.by_id(item)
	var u := Tg.unit(get_viewport().get_visible_rect().size) if is_inside_tree() else 1.0
	var card := Tg.plate(Tg.PANEL, Vector2(14, 11) * u)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.draw.connect(func(): Tg.gold_line(card, card.size.x, 0.0, u))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(12 * u))
	card.add_child(row)
	if a.is_empty():
		var more := _one_line(Tg.words(I18n.t("+{n} nailiyyət daha", {"n": item.substr(1)}), 18 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(more)
		return card
	row.add_child(medal(a, roundi(62 * u), true))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	v.add_child(_one_line(Tg.words(I18n.t("Nailiyyət açıldı"), 15 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY)))
	v.add_child(_one_line(Tg.words(Achievements.text(a.name, I18n.lang), 22 * u, Tg.TEXT, false, Tg.TITLE)))
	v.add_child(_one_line(Tg.words(rarity_name(String(a.rarity)) + "  ·  " + Achievements.describe(a, I18n.lang), 15 * u, Tg.MUTED, false, Tg.BODY)))
	return card


## A popup line never wraps: a long one ends in "…"
static func _one_line(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


# ---------- looks shared by the page and the popup ----------


func rarity_color(id: String) -> Color:
	for r in Achievements.data().rarities:
		if r.id == id:
			return Color(String(r.color))
	return GOLD


func rarity_name(id: String) -> String:
	for r in Achievements.data().rarities:
		if r.id == id:
			return Achievements.text(r.name, I18n.lang)
	return id


func category(id: String) -> Dictionary:
	for c in Achievements.data().categories:
		if c.id == id:
			return c
	return {}


## The section's sign in the game's own gold
const CAT_ART := {"military": "swords", "conquest": "castle", "rule": "crown", "economy": "coin", "build": "hammer", "science": "book",
	"army": "helmet", "siege": "siege", "naval": "ship", "diplomacy": "scroll", "factions": "flag", "explore": "compass",
	"multiplayer": "people", "challenge": "star", "legend": "trophy"}


func cat_icon(id: String) -> Texture2D:
	return UiKit.art("tg_i_" + String(CAT_ART.get(id, "star")))


## A medal: the section's sign on a dark stone in a rim of the rarity's metal (dim, or a lock, while closed)
func medal(a: Dictionary, size: int, open: bool) -> Control:
	var color := rarity_color(String(a.get("rarity", "bronze")))
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var rim := color if open else Color("4a6066")
	var tex := UiKit.art("tg_i_lock") if not open and a.get("hidden", false) else cat_icon(String(a.get("cat", "")))
	c.draw.connect(func():
		var m := c.size / 2.0
		var r := size * 0.49
		Tg.poly(c, Tg.diamond(m, r), rim.darkened(0.42))
		Tg.poly(c, Tg.diamond(m, r * 0.88), rim)
		Tg.poly(c, Tg.diamond(m, r * 0.67), Tg.TILE)
		if tex != null:
			var k := size * 0.36
			c.draw_texture_rect(tex, Rect2(m - Vector2(k, k) / 2.0, Vector2(k, k)), false, Color.WHITE if open else Color(0.62, 0.68, 0.7, 0.8)))
	return c


# ---------- files ----------


func _load() -> void:
	var c = JS.load_json(CACHE) if FileAccess.file_exists(CACHE) else null
	if typeof(c) == TYPE_DICTIONARY:
		data = c.get("data", {}) if typeof(c.get("data")) == TYPE_DICTIONARY else {}
		seen = c.get("seen", []) if typeof(c.get("seen")) == TYPE_ARRAY else []
		since = float(c.get("since", 0))
	var o = JS.load_json(OUTBOX) if FileAccess.file_exists(OUTBOX) else null
	if typeof(o) == TYPE_ARRAY:
		outbox = o.filter(func(x): return typeof(x) == TYPE_DICTIONARY and typeof(x.get("record")) == TYPE_DICTIONARY)


func _save() -> void:
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"data": data, "seen": seen, "since": since}))


func _save_outbox() -> void:
	var f := FileAccess.open(OUTBOX, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(outbox))
