class_name LeaderboardScreen
extends Control
## The week's leaderboard, in the look of ui/tg.gd: the first three on hung banners with their prizes, the next
## places, the player's own place, the prize tiers and how points are won. GET /api/leaderboard (online games:
## a win and a loss give points, a surrender none; the prizes are paid when the week turns in Baku).

const Tg := preload("res://scripts/ui/tg.gd")

static var return_to_scene := "home"

var _u := 1.0
var _wide := false
var data := {}
var error := ""


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	resized.connect(_build)
	_load()


func _load() -> void:
	var r: Dictionary = await Net.call_api("GET", "/api/leaderboard")
	if not is_inside_tree():
		return
	if r.ok and r.data is Dictionary:
		data = r.data
		error = ""
	else:
		error = I18n.t("Serverə qoşulmaq olmadı. İnterneti yoxla və bir az sonra yenidən cəhd et.")
	_build()


func _back() -> void:
	var to := return_to_scene
	return_to_scene = "home"
	App.go(to)


func _rewards() -> Array:
	return data.get("rewards", Store.data.get("qut", {}).get("leaderboard", {}).get("rewards", []))


func _prize(rank: int, games: int) -> int:
	for p in _rewards():
		if rank >= int(p.from) and rank <= int(p.to):
			return int(p.qut)
	var part = data.get("participation")
	return int(part.qut) if part is Dictionary and games >= int(part.minGames) else 0


func _build() -> void:
	var band := 262.0 if Tg.is_wide(size if size.x > 0.0 else get_viewport_rect().size) else 326.0
	var parts := Tg.page(self, I18n.t("Liderlik"), _back, {"section": 2, "page": "leaderboard", "band": band})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(8 * u))
	var rows: Array = data.get("rows", [])
	_podium(rows, band)
	# whose week it is and how long it still runs
	var head := HBoxContainer.new()
	var hl := Tg.words(I18n.t("Həftəlik liderlik"), 20.0 * u, Tg.TEXT, false, Tg.TITLE)
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.clip_text = true
	head.add_child(hl)
	var ends := Tg.words(Lp.week_left(), 16.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY)
	ends.name = "Ends"
	head.add_child(ends)
	body.add_child(head)
	if data.is_empty():
		body.add_child(_tc(error if error != "" else I18n.t("Yüklənir…"), 17.0, Tg.TEXT if error != "" else Tg.MUTED))
		return
	if rows.is_empty():
		body.add_child(_tc(I18n.t("Bu həftə hələ heç kim oynamayıb"), 18.0, Tg.MUTED))
	var right: VBoxContainer = body
	var list := VBoxContainer.new()
	list.name = "Rows"
	list.add_theme_constant_override("separation", int(4 * u))
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _wide:
		var two := HBoxContainer.new()
		two.add_theme_constant_override("separation", int(14 * u))
		body.add_child(two)
		two.add_child(list)
		right = VBoxContainer.new()
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		two.add_child(right)
	else:
		body.add_child(list)
	# the next places, and mine
	var shown := 0
	var me_shown := false
	for r in rows:
		if int(r.rank) <= 3:
			if r.get("me"):
				me_shown = true
			continue
		if shown >= 7 and not r.get("me"):
			continue
		list.add_child(_row(r))
		shown += 1
		if r.get("me"):
			me_shown = true
	if not me_shown and data.get("me") != null:
		for r in rows:
			if r.get("me"):
				list.add_child(_row(r))
	if Net.logged_in() and data.get("me") == null:
		list.add_child(_tc(I18n.t("Sən bu həftə hələ onlayn oynamamısan"), 16.0, Tg.MUTED))
	# the prize tiers and the points
	var tiers := Tg.plate(Tg.PANEL, Vector2(14, 10) * u)
	tiers.name = "Tiers"
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", int(5 * u))
	tiers.add_child(tv)
	tv.add_child(Tg.words(I18n.t("Mükafat dərəcələri"), 20.0 * u, Tg.TEXT, false, Tg.TITLE))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", int(24 * u))
	g.add_theme_constant_override("v_separation", int(3 * u))
	tv.add_child(g)
	for p in _rewards():
		if int(p.from) > 3:
			g.add_child(_tier("%d–%d" % [int(p.from), int(p.to)], "%s Qut" % Lp.num(int(p.qut))))
	var part = data.get("participation")
	if part is Dictionary:
		var words := I18n.t("{g}+ oyun: {n} QUT", {"g": int(part.minGames), "n": int(part.qut)}).replace("：", ":")
		g.add_child(_tier(words.get_slice(":", 0).strip_edges(), "%s Qut" % Lp.num(int(part.qut))))
	var L: Dictionary = Store.data.get("qut", {}).get("leaderboard", {"win": 3, "loss": 1})
	tv.add_child(Tg.words(I18n.t("Qələbə {w} xal, məğlubiyyət {l} xal, təslim 0", {"w": int(L.get("win", 3)), "l": int(L.get("loss", 1))}), 16.0 * u, Tg.MUTED, true, Tg.BODY))
	right.add_child(tiers)


func _tc(text: String, px: float, color: Color) -> Label:
	return Tg.words(text, px * _u, color, true, Tg.BOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _tier(places: String, prize: String) -> Control:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var a := Tg.words(places, 17.0 * _u, Tg.TEXT)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(Tg.words(prize, 17.0 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	return h


## The first three on their banners before the camp: 2, 1, 3
func _podium(rows: Array, band: float) -> void:
	var pod := Control.new()
	pod.name = "Podium"
	pod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := (560.0 if _wide else 390.0) * _u
	var vw := size.x if size.x > 0.0 else get_viewport_rect().size.x
	pod.position.x = (vw - w) / 2.0
	pod.size = Vector2(w, band * _u)
	add_child(pod)
	for rank in [2, 1, 3]:
		var x: Dictionary = {}
		for r in rows:
			if int(r.rank) == rank:
				x = r
		pod.add_child(_step(rank, x, band))


## A place on its banner: the number on a cut gold stone, the name, the points, the prize
func _step(rank: int, x: Dictionary, band: float) -> Control:
	var u := _u
	var first := rank == 1
	var w := 122.0 if first else 108.0
	var h := 162.0 if first else 154.0
	var mid := 195.0 + (0.0 if first else -129.0 if rank == 2 else 129.0)
	if _wide:
		mid = 280.0 + (0.0 if first else -165.0 if rank == 2 else 165.0)
	var c := Control.new()
	c.name = "Place%d" % rank
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2(mid - w / 2.0, band - h - (38.0 if first else 26.0)) * u
	c.size = Vector2(w, h) * u
	var ry := 36.0
	var rr := 25.0 if first else 22.0
	Tg.canvas(c, Rect2(Vector2.ZERO, c.size), func(ci: Control):
		Tg.banner(ci, Rect2(Vector2.ZERO, ci.size), Tg.CARPET if first else Color("1b5f69"), u)
		var at := Vector2(w / 2.0, ry) * u
		Tg.poly(ci, Tg.diamond(at, rr * u), Tg.GOLD_LOW)
		Tg.poly(ci, Tg.diamond(at, (rr - 3.0) * u), Tg.GOLD_HI))
	var put := func(text: String, px: float, color: Color, y: float, font: String):
		var l := Tg.label(text, px * u, color, (w - 14.0) * u, font, HORIZONTAL_ALIGNMENT_CENTER)
		# a very long name ends in "…" rather than getting too small to read
		if l.get_theme_font_size("font_size") < 13.0 * u:
			l.add_theme_font_size_override("font_size", roundi(13.0 * u))
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.size = Vector2((w - 14.0) * u, 17.0 * u)
		l.position = Vector2(7.0 * u, y * u - l.size.y / 2.0)
		c.add_child(l)
	put.call(str(rank), 25.0 if first else 22.0, Tg.INK, ry, Tg.TITLE_BOLD)
	put.call(String(x.get("name", "—")), 20.0 if first else 18.0, Tg.TEXT, 78.0, Tg.HEAVY)
	put.call(I18n.t("{p} xal", {"p": int(x.pts)}) if not x.is_empty() else "", 16.0, Tg.TEXT, 98.0, Tg.BOLD)
	put.call("%s Qut" % Lp.num(_prize(rank, 99)), 19.0 if first else 17.0, Tg.LIGHT_GOLD, 119.0, Tg.HEAVY)
	return c


func _row(r: Dictionary) -> Control:
	var u := _u
	var me: bool = r.get("me") == true
	var p := Tg.plate(Color("1f626a") if me else Tg.PANEL, Vector2(14, 0) * u)
	p.name = "Me" if me else "Row%d" % int(r.rank)
	p.custom_minimum_size.y = 42.0 * u
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(8 * u))
	p.add_child(h)
	var rk := Tg.words(str(int(r.rank)), 18.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY)
	rk.custom_minimum_size.x = 34.0 * u
	h.add_child(rk)
	var nm := Tg.words((I18n.t("Sən") + " (" + String(r.name) + ")") if me else String(r.name), 18.0 * u, Tg.TEXT, false, Tg.HEAVY if me else Tg.BOLD)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(nm)
	h.add_child(Tg.words(I18n.t("Oyun: {n}", {"n": int(r.games)}), 15.0 * u, Tg.TEXT if me else Tg.MUTED, false, Tg.BODY))
	var pts := Tg.words(I18n.t("{p} xal", {"p": int(r.pts)}), 18.0 * u, Tg.TEXT, false, Tg.HEAVY, HORIZONTAL_ALIGNMENT_RIGHT)
	pts.custom_minimum_size.x = 62.0 * u
	h.add_child(pts)
	return p
