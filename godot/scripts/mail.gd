class_name MailScreen
extends Control
## "Mesajlar" (mock-up 17): the account's letters from the server (server/mail.ts). Rewards are
## taken with "Götür" (or all at once), a letter without a reward to take can be deleted. Players
## never write letters: they come from the game (by an i18n key) or from an admin (as written).

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

## what the server sent: {mail: [...], unread, rewards}
var data := {}
var error := ""
var busy := false
## "all" / "reward" / "system"
var tab := "all"
## the open letter's id ("" = none)
var _coupons := {} ## letter id -> what its coupons gave
var open_id := ""

var _u := 1.0
var _wide := false


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if not Net.logged_in():
		App.go.call_deferred("account")
		return
	Net.mail_changed.connect(refresh)
	_build()
	refresh()


func refresh() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/mail")
	if not is_inside_tree():
		return
	_take(r)


func _take(r: Dictionary) -> void:
	if r.ok:
		data = r.data
		error = ""
		if r.data.has("wallet"):
			Store._take_wallet(r.data.wallet)
	else:
		error = I18n.t(str(r.error))
	busy = false
	_build()


func _act(path: String, body := {}) -> void:
	if busy:
		return
	busy = true
	_take(await Net.call_api("POST", path, body))


func _open(m: Dictionary) -> void:
	open_id = String(m.id)
	if not m.get("read", false):
		m.read = true
		Net.call_api("POST", "/api/mail/read", {"id": open_id})
	_build()


# ---------- the words of a letter ----------


static func title_of(m: Dictionary) -> String:
	if m.get("title") != null:
		return String(m.title)
	return I18n.t(String(m.get("key", "")), _params(m))


static func body_of(m: Dictionary) -> String:
	if m.get("body") != null:
		return String(m.body)
	return I18n.t(String(m.get("bodyKey", "")), _params(m)) if m.get("bodyKey") != null else ""


static func _params(m: Dictionary) -> Dictionary:
	return m.get("params", {}) if m.get("params") is Dictionary else {}


static func when(ms: float) -> String:
	var now := Time.get_unix_time_from_system()
	var at := int(ms / 1000.0)
	var d := Time.get_datetime_dict_from_unix_time(at + Time.get_time_zone_from_system().bias * 60)
	var today := Time.get_date_dict_from_unix_time(int(now) + Time.get_time_zone_from_system().bias * 60)
	var hm := "%02d:%02d" % [d.hour, d.minute]
	if d.year == today.year and d.month == today.month and d.day == today.day:
		return I18n.t("Bu gün") + " " + hm
	var y := Time.get_date_dict_from_unix_time(int(now) - 86400 + Time.get_time_zone_from_system().bias * 60)
	if d.year == y.year and d.month == y.month and d.day == y.day:
		return I18n.t("Dünən") + " " + hm
	return "%02d.%02d.%d" % [d.day, d.month, d.year]


static func waiting(m: Dictionary) -> bool:
	return m.get("kind") == "reward" and not m.get("claimed", false) and int(m.get("qut", 0)) > 0


## Every code of the letter, one after the other; what came of them stands in the letter's place of the button
func _take_coupons(id: String, codes: String) -> void:
	if busy:
		return
	busy = true
	_build()
	var got := 0
	var why := ""
	for c in codes.split(", ", false):
		var r: Dictionary = await Store.wallet_act("promo", {"code": c})
		if r.ok:
			got += int(r.result.get("qut", 0))
		else:
			why = String(r.error)
	if not is_inside_tree():
		return
	busy = false
	if got > 0:
		_coupons[id] = I18n.t("Kupon qəbul olundu: +{q} Qut", {"q": got})
		Sfx.play("levelup", 0.7)
	else:
		_coupons[id] = why
	_build()


# ---------- the page ----------


func _build() -> void:
	var parts := Tg.page(self, I18n.t("Mesajlar"), func(): App.go("home"), {"bar": false, "page": "mail",
		"tabs": [["all", "Hamısı"], ["reward", "Mükafatlar"], ["system", "Sistem"]], "tab": tab, "on_tab": func(id: String): tab = id; _build()})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	if data.is_empty():
		body.add_child(Tg.mid(error if error != "" else I18n.t("Yüklənir…"), 17.0, u, RED if error != "" else Tg.MUTED))
		return
	var list: Array = data.get("mail", [])
	var opened := {}
	for m in list:
		if String(m.id) == open_id:
			opened = m
	# "Hamısını götür" while any reward waits, and the way to my complaints
	var top := Tg.row(u, 8.0)
	body.add_child(top)
	if int(data.get("rewards", 0)) > 0:
		# the open letter's own "Götür" is the gold one then
		var all := Tg.fit(Tg.button(I18n.t("Hamısını götür"), func(): _act("/api/mail/claim-all"), opened.is_empty() or not waiting(opened), u, 48.0, not busy, "", 18.0), 132.0, u)
		all.name = "ClaimAll"
		all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(all)
	var write := Tg.fit(Tg.button(I18n.t("Şikayətlər"), func():
		load("res://scripts/complaints.gd").return_to = "mail"
		App.go("complaints"), false, u, 48.0, true, "", 18.0), 132.0, u)
	write.name = "Complaints"
	write.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(write)
	if error != "":
		var el := Tg.para(error, 17.0, u, RED)
		el.name = "Error"
		body.add_child(el)
	var shown := list.filter(func(m): return tab == "all" or m.get("kind") == tab)
	var lv := Tg.col(u, 5.0)
	lv.name = "Letters"
	if shown.is_empty():
		lv.add_child(Tg.mid(I18n.t("Hələ məktub yoxdur"), 17.0, u, Tg.MUTED, Tg.BODY))
	var placed := false
	for m in shown:
		lv.add_child(_row(m, String(m.id) == open_id))
		# a phone opens the letter right under its row
		if not _wide and String(m.id) == open_id:
			lv.add_child(_detail(m))
			placed = true
	if not _wide:
		body.add_child(lv)
		if not opened.is_empty() and not placed:
			body.add_child(_detail(opened))
		return
	var row := Tg.row(u, 16.0)
	body.add_child(row)
	row.add_child(lv)
	var side := Tg.col(u)
	side.add_child(_detail(opened) if not opened.is_empty() else Tg.mid(I18n.t("Oxumaq üçün məktub seç"), 17.0, u, Tg.MUTED, Tg.BODY))
	row.add_child(side)


## One letter in the list: a chest or an envelope, the title, when; a red stone while unread
func _row(m: Dictionary, on: bool) -> Control:
	var u := _u
	var p := Tg.plate(Color("1f626a") if on else Tg.PANEL, Vector2(12, 7) * u)
	p.custom_minimum_size.y = 62.0 * u
	var h := Tg.row(u, 12.0)
	p.add_child(h)
	h.add_child(Tg.pic(UiKit.art("tg_i_chest" if m.get("kind") == "reward" else "tg_i_mail"), Vector2(30, 30) * u))
	var v := Tg.col(u, 0.0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(Tg.para(title_of(m), 17.0, u, Tg.TEXT, true, Tg.HEAVY if not m.get("read", false) else Tg.BOLD))
	v.add_child(Tg.para(when(float(m.get("at", 0))), 15.0, u, Tg.TEXT if on else Tg.MUTED, true, Tg.BODY))
	if waiting(m):
		h.add_child(Tg.words("+%d Qut" % int(m.qut), 17.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	if not m.get("read", false):
		var dot := Control.new()
		dot.name = "Unread"
		dot.custom_minimum_size = Vector2(14, 14) * u
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(func(): Tg.poly(dot, Tg.diamond(dot.size / 2.0, 7.0 * u), Color("e04a3a")))
		h.add_child(dot)
	var b := Tg.tap(null, Rect2(), func(): _open(m))
	b.name = "Mail_" + String(m.id)
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = title_of(m)
	p.add_child(b)
	return p


## The open letter: the title, when, the words, the reward on the red carpet, Götür / Sil
func _detail(m: Dictionary) -> Control:
	var u := _u
	var p := Tg.plate(Tg.PANEL, Vector2(16, 13) * u)
	p.name = "Letter"
	var v := Tg.col(u, 8.0)
	p.add_child(v)
	var head := Tg.row(u, 6.0)
	head.add_child(Tg.para(title_of(m), 21.0, u, Tg.TEXT, true, Tg.TITLE))
	# a code or a link in a letter can be taken along
	head.add_child(Tg.copy_sign((title_of(m) + "\n" + body_of(m)).strip_edges() if body_of(m) == "" else body_of(m), u))
	v.add_child(head)
	v.add_child(Tg.para(when(float(m.get("at", 0))), 15.0, u, Tg.MUTED, true, Tg.BODY))
	var words := body_of(m)
	if words != "":
		v.add_child(Tg.para(words, 17.0, u, Tg.TEXT, true, Tg.BODY))
	if m.get("kind") == "reward" and int(m.get("qut", 0)) > 0:
		var gift := Tg.carpet_box(u, Vector2(26, 12))
		v.add_child(gift)
		var gh := Tg.row(u, 10.0)
		gift.add_child(gh)
		gh.add_child(Tg.pic(UiKit.art("tg_i_chest"), Vector2(32, 32) * u))
		gh.add_child(Tg.para("+%d Qut" % int(m.qut), 22.0, u, Tg.LIGHT_GOLD, true, Tg.HEAVY))
		if m.get("claimed", false):
			gh.add_child(Tg.words(I18n.t("Götürüldü"), 16.0 * u, Tg.ONLINE, false, Tg.HEAVY))
			gh.add_child(Tg.sign_of("check", 18.0, Tg.ONLINE, u))
	var id := String(m.id)
	# the letter about unused coupons (server/index.ts, promos/remind): one tap takes them all
	var codes := String(_params(m).get("codes", ""))
	if codes != "" and m.get("title") == null:
		if _coupons.has(id):
			v.add_child(Tg.mid(String(_coupons[id]), 19.0, u, Tg.ONLINE, Tg.HEAVY))
		else:
			var use := Tg.button(I18n.t("Kuponu götür"), func(): _take_coupons(id, codes), true, u, 56.0, not busy, "", 21.0)
			use.name = "TakeCoupons"
			v.add_child(use)
	if waiting(m):
		var take := Tg.button(I18n.t("Götür"), func(): _act("/api/mail/claim", {"id": id}), true, u, 56.0, not busy, "", 21.0)
		take.name = "Claim"
		v.add_child(take)
	else:
		var del := Tg.button(I18n.t("Sil"), func():
			open_id = ""
			_act("/api/mail/delete", {"id": id}), false, u, 46.0, not busy, "", 18.0)
		del.name = "Delete"
		del.custom_minimum_size.x = 130.0 * u
		del.size_flags_horizontal = Control.SIZE_SHRINK_END
		v.add_child(del)
	return p
