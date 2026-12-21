extends Control
## "Şikayətlər": the player tells us what is wrong with the game (a bug, a payment, the balance, anything
## else) and sees their complaints with our answers (server/complaints.ts). An admin answers from the panel;
## the answer comes as a letter to "Mesajlar" (with a Qut gift to take, sometimes) and to the account's e-mail.
## Not the same as «Şikayət et» next to a player (scripts/ui/report.gd), which is about another player.
## No class_name (a new global class would make installed PC games download the installer, not a pack):
## other screens set `load("res://scripts/complaints.gd").return_to` and then App.go("complaints").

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
	var parts := Yurt.frame(self, I18n.t("Şikayətlər"), func(): App.go(return_to), {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * _u))
	var form := _form()
	var mine := _mine()
	if _wide:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(16 * _u))
		for c in [form, mine]:
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(c)
		body.add_child(row)
	else:
		body.add_child(form)
		body.add_child(mine)


## A new complaint: the kind, the words, Göndər
func _form() -> Control:
	var sec := _section()
	var v: VBoxContainer = sec[1]
	v.name = "Form"
	v.add_child(_text(I18n.t("Yeni şikayət"), 22, Yurt.LABEL_GOLD))
	var hint := _text(I18n.t("Nə problem var? Hər şikayəti oxuyuruq və cavab yazırıq."), 16, Yurt.SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var tabs := Yurt.tabs(CATEGORIES.map(func(c): return [c[0], I18n.t(c[1])]), category, func(id: String):
		category = id
		error = ""
		_build(), 48.0 * _u)
	tabs.name = "Kinds"
	# four tabs in a narrow column: less room at the ends, so the words are not cut
	for t in tabs.get_children():
		if t is Button:
			for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
				var e: StyleBox = t.get_theme_stylebox(st)
				e.content_margin_left = 12.0 * _u
				e.content_margin_right = 12.0 * _u
	v.add_child(tabs)
	var te := TextEdit.new()
	te.name = "Words"
	te.text = draft
	te.placeholder_text = I18n.t("Nə baş verdiyini yaz: harada, nə vaxt, nə gözləyirdin")
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(0, 190.0 * _u)
	te.add_theme_font_size_override("font_size", int(19 * _u))
	te.add_theme_color_override("font_color", UiKit.TEXT)
	te.add_theme_color_override("font_placeholder_color", UiKit.DIM.darkened(0.2))
	te.add_theme_color_override("caret_color", UiKit.GOLD)
	var nb := Yurt.field_box(16)
	var fb := Yurt.field_box(16)
	fb.modulate_color = Color(1.25, 1.18, 1.05)
	te.add_theme_stylebox_override("normal", nb)
	te.add_theme_stylebox_override("focus", fb)
	te.editable = not busy
	v.add_child(te)
	var count := _text("%d / %d" % [draft.length(), MAX_CHARS], 14, Yurt.SOFT)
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
		var el := _text(error, 17, Color("ff8a80"))
		el.name = "Error"
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(el)
	if notice != "":
		var nl := _text(notice, 17, UiKit.TURQ)
		nl.name = "Notice"
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(nl)
	var go := Yurt.gold_button(I18n.upper(I18n.t("Göndər")), send, not busy, 58.0 * _u)
	go.name = "Send"
	v.add_child(go)
	return sec[0]


## My complaints, newest first, each with its answers
func _mine() -> Control:
	var sec := _section()
	var v: VBoxContainer = sec[1]
	v.name = "Mine"
	v.add_child(_text(I18n.t("Şikayətlərim"), 22, Yurt.LABEL_GOLD))
	if not loaded:
		v.add_child(_text(I18n.t("Yüklənir…"), 17, Yurt.SOFT))
		return sec[0]
	if list.is_empty():
		var none := _text(I18n.t("Hələ şikayət göndərməmisən"), 17, Yurt.SOFT)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(none)
		return sec[0]
	for c in list:
		v.add_child(_entry(c))
	return sec[0]


## One complaint on parchment: kind · when · state, the words, then each answer (and its gift)
func _entry(c: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.name = "Complaint_" + str(c.get("id", ""))
	var sb := UiKit.box(Color("e9d8b4"), 6, Color("6b4526"))
	sb.set_border_width_all(2)
	sb.set_content_margin_all(14 * _u)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(6 * _u))
	p.add_child(v)
	var ink := Color("3a2410")
	var head := HBoxContainer.new()
	v.add_child(head)
	var what := UiKit.label(category_name(str(c.get("category", ""))) + " · " + MailScreen.when(float(c.get("at", 0))), int(15 * _u), Color("7a5a3a"), true)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(what)
	var st := str(c.get("status", "open"))
	var sl := UiKit.label(status_text(st), int(15 * _u), Color("3f7a2c") if st == "answered" else Color("7a5a3a"), true)
	sl.name = "Status"
	sl.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(sl)
	var words := UiKit.label(str(c.get("text", "")), int(17 * _u), ink)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(words)
	for r in c.get("replies", []):
		var box := PanelContainer.new()
		box.name = "Answer"
		var rb := UiKit.box(Color("f6ecd3"), 6, Color("b89a6a"))
		rb.set_border_width_all(1)
		rb.set_content_margin_all(10 * _u)
		box.add_theme_stylebox_override("panel", rb)
		v.add_child(box)
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", int(4 * _u))
		box.add_child(rv)
		rv.add_child(UiKit.label(I18n.t("Cavabımız") + " · " + MailScreen.when(float(r.get("at", 0))), int(14 * _u), Color("7a5a3a"), true))
		if str(r.get("text", "")) != "":
			var t := UiKit.label(str(r.text), int(17 * _u), ink)
			t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rv.add_child(t)
		if int(r.get("qut", 0)) > 0:
			rv.add_child(UiKit.label(I18n.t("Hədiyyə: {qut} Qut — «Mesajlar»dan götür", {"qut": int(r.qut)}), int(15 * _u), Color("3f7a2c"), true))
	return p


func _section() -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(18, 16, 18, 18) * _u))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _u))
	p.add_child(v)
	return [p, v]


func _text(text: String, size_px: float, color: Color) -> Label:
	var l := UiKit.label(text, int(size_px * _u), color, true)
	l.set_meta("ts", true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16 * _u)))
	return l
