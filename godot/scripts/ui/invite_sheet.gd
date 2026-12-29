class_name InviteSheet
extends RefCounted
## Dostlar → «Dostunu dəvət et»: my invite code in large letters and its link, shared by copying or through
## WhatsApp / Telegram (a web link, so nothing extra is needed on any platform); how many friends I invited;
## and, while my account is new (shared/store.json qut.invite.days), a box for a friend's code.
## The reward: qut.invite.qut Qut for both once the new player finishes their first online game that counts.
## The server decides everything (server/invites.ts: GET /api/invite, POST /api/invite/redeem).

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")


## A code as typed: spaces and dashes out, capitals (a Turkish "i" reads as I)
static func norm(s: String) -> String:
	return s.strip_edges().replace(" ", "").replace("-", "").replace("İ", "I").replace("ı", "I").to_upper()


## What is shared: one line in my language with the code and the link
static func share_text(d: Dictionary) -> String:
	return I18n.t("Tengri: War of Khans-da mənimlə oyna! Qeydiyyatda dəvət kodumu yaz: {code}", {"code": d.get("code", "")}) + " " + String(d.get("link", ""))


static func open(host: Control, on_friend := Callable()) -> Control:
	var u := Tg.unit(host.get_viewport_rect().size)
	var cover := Tg.veil(host)
	cover.name = "InviteSheet"
	var v := Tg.sheet(cover, I18n.t("Dostunu dəvət et"), u)
	var body := Tg.col(u, 9.0)
	v.add_child(body)
	body.add_child(Tg.mid(I18n.t("Yüklənir…"), 17.0, u, Tg.MUTED))
	_load(body, on_friend, u)
	return cover


static func _load(body: VBoxContainer, on_friend: Callable, u: float) -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/invite", null, Net.invite_device())
	if not is_instance_valid(body):
		return
	for c in body.get_children():
		c.queue_free()
	if not r.ok:
		body.add_child(Tg.para(r.error, 17.0, u, RED))
		return
	_fill(body, r.data, on_friend, u)


static func _fill(body: VBoxContainer, d: Dictionary, on_friend: Callable, u: float) -> void:
	var qut := int(d.get("qut", 500))
	body.add_child(Tg.para(I18n.t("Dostun qeydiyyatda sənin kodunu yazsın. O, ilk onlayn oyununu bitirəndə ikiniz də {qut} Qut alacaqsınız.", {"qut": qut}), 16.0, u, Tg.TEXT, true, Tg.BODY))
	# the code, large, and the link under it: a gift, so on the red carpet
	var code_box := Tg.carpet_box(u)
	var cv := Tg.col(u, 1.0)
	code_box.add_child(cv)
	cv.add_child(Tg.mid(I18n.t("Sənin dəvət kodun"), 15.0, u))
	var ch := Tg.row(u, 4.0)
	ch.alignment = BoxContainer.ALIGNMENT_CENTER
	var code := Tg.words(String(d.get("code", "")), 34.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY)
	code.name = "InviteCode"
	ch.add_child(code)
	ch.add_child(Tg.copy_sign(String(d.get("code", "")), u, I18n.t("Kodu kopyala")))
	cv.add_child(ch)
	var link := Tg.mid(String(d.get("link", "")), 14.0, u, Tg.TEXT, Tg.BODY)
	link.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	cv.add_child(link)
	body.add_child(code_box)
	var said := Tg.mid("", 16.0, u, Tg.ONLINE)
	said.hide()
	var msg := share_text(d)
	var copy := Tg.button(I18n.t("Kopyala"), func():
		DisplayServer.clipboard_set(msg)
		said.text = I18n.t("Kopyalandı: dostuna göndər")
		said.show(), true, u, 56.0, true, "", 21.0)
	copy.name = "CopyInvite"
	body.add_child(copy)
	body.add_child(said)
	var row := Tg.row(u, 8.0)
	var wa := Tg.button("WhatsApp", func(): OS.shell_open("https://wa.me/?text=" + msg.uri_encode()), false, u, 48.0, true, "", 18.0)
	wa.name = "ShareWhatsApp"
	var tg := Tg.button("Telegram", func(): OS.shell_open("https://t.me/share/url?url=%s&text=%s" % [String(d.get("link", "")).uri_encode(), msg.uri_encode()]), false, u, 48.0, true, "", 18.0)
	tg.name = "ShareTelegram"
	for b in [wa, tg]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	body.add_child(row)
	var stats := Tg.mid(I18n.t("Dəvət etdiklərin: {n} · Hədiyyə: {m} / {max}", {"n": int(d.get("invited", 0)), "m": int(d.get("rewarded", 0)), "max": int(d.get("maxRewards", 10))}), 16.0, u, Tg.MUTED)
	stats.name = "InviteStats"
	body.add_child(stats)
	var by = d.get("invitedBy")
	if by is Dictionary:
		body.add_child(Tg.mid(I18n.t("Səni {name} dəvət edib.", {"name": by.get("name", "")}), 16.0, u, Tg.MUTED))
	if d.get("canEnter", false):
		_enter_box(body, d, on_friend, u)


## A friend's code, while my account is new
static func _enter_box(body: VBoxContainer, d: Dictionary, on_friend: Callable, u: float) -> void:
	var p := Tg.plate(Tg.TILE, Vector2(12, 10) * u)
	body.add_child(p)
	var v := Tg.col(u, 6.0)
	p.add_child(v)
	v.add_child(Tg.para(I18n.t("Dostunun kodu var?"), 18.0, u, Tg.TEXT, true, Tg.TITLE))
	v.add_child(Tg.para(I18n.t("Hesab açılandan sonra {days} gün ərzində yaza bilərsən. Qalıb: {n} gün.", {"days": int(d.get("days", 7)), "n": int(d.get("daysLeft", 0))}), 15.0, u, Tg.MUTED, true, Tg.BODY))
	var h := Tg.row(u, 8.0)
	v.add_child(h)
	var e := Tg.field(u, I18n.t("Dəvət kodu"))
	e.name = "FriendCode"
	e.max_length = 9
	Tg.paste_sign(e, u, "[A-Za-z0-9]{4}-[A-Za-z0-9]{4}")
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(e)
	var say := Tg.para("", 16.0, u, Tg.MUTED)
	say.hide()
	var busy := [false]
	var send := func():
		var c := norm(e.text)
		if c == "" or busy[0]:
			return
		busy[0] = true
		say.show()
		say.text = I18n.t("Yoxlanılır…")
		say.add_theme_color_override("font_color", Tg.MUTED)
		var r: Dictionary = await Net.call_api("POST", "/api/invite/redeem", {"code": c}, Net.invite_device())
		busy[0] = false
		if not is_instance_valid(say):
			return
		if r.ok:
			say.text = I18n.t("{name} ilə dost oldunuz. İlk onlayn oyunundan sonra ikiniz də {qut} Qut alacaqsınız.", {"name": r.data.get("friend", ""), "qut": int(r.data.get("qut", 500))})
			say.add_theme_color_override("font_color", Tg.ONLINE)
			e.editable = false
			if on_friend.is_valid():
				on_friend.call()
		else:
			say.text = r.error
			say.add_theme_color_override("font_color", RED)
	e.text_submitted.connect(func(_t): send.call())
	var go := Tg.button(I18n.t("Yaz"), send, false, u, 46.0, true, "", 18.0)
	go.name = "SendFriendCode"
	go.custom_minimum_size.x = 96.0 * u
	h.add_child(go)
	v.add_child(say)
