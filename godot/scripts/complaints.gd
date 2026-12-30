extends Control
## "Şikayətlər": the player tells us what is wrong with the game (a bug, a payment, the balance, anything
## else) and sees their complaints with our answers (server/complaints.ts). An admin answers from the panel;
## the answer comes as a letter to "Mesajlar" (with a Qut gift to take, sometimes) and to the account's e-mail.
## Not the same as «Şikayət et» next to a player (scripts/ui/report.gd), which is about another player.
## No class_name (a new global class would make installed PC games download the installer, not a pack):
## other screens set `load("res://scripts/complaints.gd").return_to` and then App.go("complaints").

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

## where "‹" goes back to
static var return_to := "home"

const CATEGORIES := [["bug", "Xəta"], ["payment", "Ödəniş"], ["gameplay", "Oyun"], ["other", "Başqa"]]
const MIN_CHARS := 10
const MAX_CHARS := 1000

## what the server sent: [{id, at, category, text, status, replies: [{at, text, qut}]}]
var list: Array = []
var loaded := false
var error := ""
## a line under the form: the result of sending
var notice := ""
var busy := false
## the form: the chosen kind and the words, kept while the page rebuilds
var category := ""
var draft := ""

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
	# an answer comes as a letter: then the page shows it too
	Net.mail_changed.connect(refresh)
	_build()
	refresh()


func refresh() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/complaints")
	if not is_inside_tree():
		return
	if r.ok:
		list = r.data.get("complaints", [])
		loaded = true
		error = ""
	else:
		error = str(r.error)
	_build()


func send() -> void:
	if busy:
		return
	var words := draft.strip_edges()
	if category == "":
		error = I18n.t("Şikayətin növünü seç")
		_build()
		return
	if words.length() < MIN_CHARS:
		error = I18n.t("Şikayəti bir az ətraflı yaz (ən az 10 hərf)")
		_build()
		return
	busy = true
	error = ""
	notice = ""
	_build()
	var r: Dictionary = await Net.call_api("POST", "/api/complaints", {"category": category, "text": words})
	if not is_inside_tree():
		return
	busy = false
	if r.ok:
		list = r.data.get("complaints", list)
		loaded = true
		draft = ""
		category = ""
		notice = I18n.t("Şikayətin göndərildi. Təşəkkür edirik! Cavabımız «Mesajlar» bölməsinə və e-poçtuna gələcək.")
	else:
		error = str(r.error)
	_build()


static func category_name(id: String) -> String:
	for c in CATEGORIES:
		if c[0] == id:
			return I18n.t(c[1])
	return id


static func status_text(s: String) -> String:
	return I18n.t({"open": "Baxılır", "answered": "Cavablandı", "closed": "Bağlandı"}.get(s, "Baxılır"))


# ---------- the page ----------


func _build() -> void:
	var parts := Tg.page(self, I18n.t("Şikayətlər"), func(): App.go(return_to), {"bar": false, "page": "complaints"})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	if _wide:
		var row := Tg.row(_u, 16.0)
		row.add_child(_form())
		row.add_child(_mine())
		body.add_child(row)
	else:
		body.add_child(_form())
		body.add_child(_mine())


## A new complaint: the kind, the words, Göndər
func _form() -> Control:
	var u := _u
	var v := Tg.col(u, 8.0)
	v.name = "Form"
	v.add_child(Tg.para(I18n.t("Yeni şikayət"), 21.0, u, Tg.TEXT, true, Tg.TITLE))
	v.add_child(Tg.para(I18n.t("Nə problem var? Hər şikayəti oxuyuruq və cavab yazırıq."), 16.0, u, Tg.MUTED, true, Tg.BODY))
	var tabs := Tg.pills(CATEGORIES, category, func(id: String):
		category = id
		error = ""
		_build(), u)
	tabs.name = "Kinds"
	v.add_child(tabs)
	var te := TextEdit.new()
	te.name = "Words"
	te.set_meta("ts", true)
	te.text = draft
	te.placeholder_text = I18n.t("Nə baş verdiyini yaz: harada, nə vaxt, nə gözləyirdin")
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(0, 150.0 * u)
	te.add_theme_font_override("font", UiKit.font(Tg.BODY))
	te.add_theme_font_size_override("font_size", roundi(17 * u))
	te.add_theme_color_override("font_color", Tg.TEXT)
	te.add_theme_color_override("font_readonly_color", Tg.MUTED)
	te.add_theme_color_override("font_placeholder_color", Color(Tg.MUTED, 0.75))
	te.add_theme_color_override("caret_color", Tg.LIGHT_GOLD)
	for st in ["normal", "focus", "read_only"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Tg.TILE
		sb.border_color = Tg.RIM if st == "focus" else Color("a9c6c4")
		sb.set_border_width_all(maxi(1, roundi(1.5 * u)))
		sb.set_content_margin_all(11.0 * u)
		te.add_theme_stylebox_override(st, sb)
	te.editable = not busy
	Tg.clip_ready(te, u)
	v.add_child(te)
	var count := Tg.para("%d / %d" % [draft.length(), MAX_CHARS], 14.0, u, Tg.MUTED, true, Tg.BODY)
	count.name = "Count"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(count)
	te.text_changed.connect(func():
		if te.text.length() > MAX_CHARS:
			te.text = te.text.substr(0, MAX_CHARS)
			te.set_caret_line(te.get_line_count() - 1)
			te.set_caret_column(te.get_line(te.get_line_count() - 1).length())
		draft = te.text
		count.text = "%d / %d" % [draft.length(), MAX_CHARS])
	if error != "":
		var el := Tg.para(error, 17.0, u, RED)
		el.name = "Error"
		v.add_child(el)
	if notice != "":
		var nl := Tg.para(notice, 17.0, u, Tg.ONLINE)
		nl.name = "Notice"
		v.add_child(nl)
	var go := Tg.button(I18n.t("Göndər"), send, true, u, 60.0, not busy)
	go.name = "Send"
	v.add_child(go)
	return v


## My complaints, newest first, each with its answers
func _mine() -> Control:
	var u := _u
	var v := Tg.col(u, 6.0)
	v.name = "Mine"
	v.add_child(Tg.para(I18n.t("Şikayətlərim"), 21.0, u, Tg.TEXT, true, Tg.TITLE))
	if not loaded:
		v.add_child(Tg.para(I18n.t("Yüklənir…"), 17.0, u, Tg.MUTED))
	elif list.is_empty():
		v.add_child(Tg.para(I18n.t("Hələ şikayət göndərməmisən"), 17.0, u, Tg.MUTED, true, Tg.BODY))
	for c in list if loaded else []:
		v.add_child(_entry(c))
	return v


## One complaint: kind · when · state, the words, then each answer (and its gift)
func _entry(c: Dictionary) -> Control:
	var u := _u
	var p := Tg.plate(Tg.PANEL, Vector2(14, 11) * u)
	p.name = "Complaint_" + str(c.get("id", ""))
	var v := Tg.col(u, 6.0)
	p.add_child(v)
	var head := Tg.row(u, 8.0)
	v.add_child(head)
	head.add_child(Tg.para(category_name(str(c.get("category", ""))) + " · " + MailScreen.when(float(c.get("at", 0))), 15.0, u, Tg.MUTED))
	var st := str(c.get("status", "open"))
	var sl := Tg.words(status_text(st), 15.0 * u, Tg.ONLINE if st == "answered" else Tg.LIGHT_GOLD, false, Tg.HEAVY)
	sl.name = "Status"
	head.add_child(sl)
	v.add_child(Tg.para(str(c.get("text", "")), 17.0, u, Tg.TEXT, true, Tg.BODY))
	for r in c.get("replies", []):
		# our answer: a darker plate with a gold line at its left
		var box := Tg.plate(Tg.TILE, Vector2(12, 9) * u)
		box.name = "Answer"
		var sb: StyleBoxFlat = box.get_theme_stylebox("panel")
		sb.border_width_left = roundi(3 * u)
		sb.border_color = Tg.RIM
		v.add_child(box)
		var rv := Tg.col(u, 3.0)
		box.add_child(rv)
		var rh := Tg.row(u, 6.0)
		rh.add_child(Tg.para(I18n.t("Cavabımız") + " · " + MailScreen.when(float(r.get("at", 0))), 15.0, u, Tg.LIGHT_GOLD))
		if str(r.get("text", "")) != "":
			rh.add_child(Tg.copy_sign(str(r.text), u))
		rv.add_child(rh)
		if str(r.get("text", "")) != "":
			rv.add_child(Tg.para(str(r.text), 17.0, u, Tg.TEXT, true, Tg.BODY))
		if int(r.get("qut", 0)) > 0:
			rv.add_child(Tg.para(I18n.t("Hədiyyə: {qut} Qut — «Mesajlar»dan götür", {"qut": int(r.qut)}), 15.0, u, Tg.ONLINE))
	return p
