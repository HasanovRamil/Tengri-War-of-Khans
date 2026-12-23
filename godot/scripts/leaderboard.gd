class_name LeaderboardScreen
extends Control
## The week's leaderboard (mock-up 15): the first three on the podium with their prizes, the next places,
## the player's own place, the prize tiers and how points are won. GET /api/leaderboard (online games:
## a win and a loss give points, a surrender none; the prizes are paid when the week turns in Baku).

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


func _prize(rank: int, games: int) -> int:
	for p in data.get("rewards", []):
		if rank >= int(p.from) and rank <= int(p.to):
			return int(p.qut)
	var part = data.get("participation")
	return int(part.qut) if part is Dictionary and games >= int(part.minGames) else 0


## 1st, 2nd, 3rd… in the player's language. Two keys could not carry English ("2st", "3th") nor the
## Azerbaijani vowel harmony (6-cı, 9-cu), so those two languages are worked out here
static func place_text(rank: int) -> String:
	if I18n.lang == "en":
		var tail := "th"
		if rank % 100 < 11 or rank % 100 > 13:
			tail = {1: "st", 2: "nd", 3: "rd"}.get(rank % 10, "th")
		return "%d%s" % [rank, tail]
	if I18n.lang == "az":
		return "%d-%s" % [rank, _az_suffix(rank)]
	return I18n.t("{n}-ci", {"n": rank}) if rank != 3 and rank != 4 else I18n.t("{n}-cü", {"n": rank})


## The ending of an Azerbaijani ordinal follows the last spoken vowel of the number
static func _az_suffix(n: int) -> String:
	if n == 0:
		return "cı"
	var units := n % 10
	if units != 0:
		return ["", "ci", "ci", "cü", "cü", "ci", "cı", "ci", "ci", "cu"][units]
	var tens := (n / 10) % 10
	if tens != 0:
		return ["", "cu", "ci", "cu", "cı", "ci", "cı", "ci", "ci", "cı"][tens]
	if (n / 100) % 10 != 0:
		return "cü" # yüz
	if (n / 1000) % 1000 != 0:
		return "ci" # min
	return "cu" # milyon


func _build() -> void:
	var parts := Yurt.frame(self, I18n.t("Liderlik"), _back, {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(14 * u))
	var left := Lp.plate(u, Color.WHITE, 16.0)
	left.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ll := Lp.tc("⌛ " + Lp.week_left(), 16.0, Lp.CREAM, u)
	ll.name = "Ends"
	left.add_child(ll)
	body.add_child(left)
	if data.is_empty():
		body.add_child(Lp.tc(error if error != "" else "⟳  " + I18n.t("Yüklənir…"), 17.0, Lp.RED if error != "" else Lp.SOFT, u, true))
		return
	var rows: Array = data.get("rows", [])
	# the podium: 2, 1, 3
	var pod := Lp.h(u, 12)
	pod.alignment = BoxContainer.ALIGNMENT_CENTER
	pod.custom_minimum_size.y = (430.0 if _wide else 470.0) * u
	pod.name = "Podium"
	for rank in [2, 1, 3]:
		var x: Dictionary = {}
		for r in rows:
			if int(r.rank) == rank:
				x = r
		pod.add_child(_step(rank, x))
	if rows.is_empty():
		body.add_child(Lp.tc(I18n.t("Bu həftə hələ heç kim oynamayıb"), 18.0, Lp.SOFT, u))
	var right: VBoxContainer = body
	if _wide:
		var two := Lp.h(u, 24)
		two.alignment = BoxContainer.ALIGNMENT_CENTER
		body.add_child(two)
		two.add_child(pod)
		right = Lp.v(u, 14)
		right.custom_minimum_size.x = 520.0 * u
		two.add_child(right)
	else:
		body.add_child(pod)
	# the next places, and mine
	var list := Lp.panel(u, Color.WHITE, 16.0)
	list.name = "Rows"
	var lv := Lp.v(u, 8)
	var shown := 0
	var me_shown := false
	for r in rows:
		if int(r.rank) <= 3:
			if r.get("me"):
				me_shown = true
			continue
		if shown >= 7 and not r.get("me"):
			continue
		lv.add_child(_row(r))
		shown += 1
		if r.get("me"):
			me_shown = true
	if not me_shown and data.get("me") != null:
		for r in rows:
			if r.get("me"):
				lv.add_child(_row(r))
	if Net.logged_in() and data.get("me") == null:
		lv.add_child(Lp.tc(I18n.t("Sən bu həftə hələ onlayn oynamamısan"), 15.0, Lp.SOFT, u))
	if lv.get_child_count() == 0:
		lv.add_child(Lp.tc("—", 15.0, Lp.SOFT, u))
	list.add_child(lv)
	right.add_child(list)
	# the prize tiers and the points
	var tiers := Lp.panel(u, Color.WHITE, 16.0)
	tiers.name = "Tiers"
	var tv := Lp.v(u, 6)
	tv.add_child(Lp.plank(I18n.t("Mükafat dərəcələri"), u, 18.0))
	var parts_t := []
	for p in data.get("rewards", []):
		if int(p.from) <= 3:
			continue
		parts_t.append("%d–%d: %s QUT" % [int(p.from), int(p.to), Lp.num(int(p.qut))])
	var part = data.get("participation")
	if part is Dictionary:
		parts_t.append(I18n.t("{g}+ oyun: {n} QUT", {"g": int(part.minGames), "n": int(part.qut)}))
	tv.add_child(Lp.tc("  |  ".join(parts_t), 15.0, Lp.CREAM, u, true))
	var L: Dictionary = Store.data.get("qut", {}).get("leaderboard", {"win": 3, "loss": 1})
	tv.add_child(Lp.tc(I18n.t("Qələbə {w} xal, məğlubiyyət {l} xal, təslim 0", {"w": int(L.get("win", 3)), "l": int(L.get("loss", 1))}), 14.0, Lp.SOFT, u, true))
	tiers.add_child(tv)
	right.add_child(tiers)


## A place on the podium: the prize, a crown, the "?" face, the name, the points, the block with its number
func _step(rank: int, x: Dictionary) -> Control:
	var u := _u
	var v := Lp.v(u, 6)
	v.name = "Place%d" % rank
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)
	v.custom_minimum_size.x = (160.0 if _wide else 210.0) * u
	var tint: Color = [Color(1.3, 1.1, 0.7), Color(0.85, 0.88, 0.95), Color(1.1, 0.85, 0.7)][rank - 1]
	var prize := Lp.plate(u, tint, 12.0)
	prize.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prize.add_child(Lp.tc("%s: %s QUT" % [place_text(rank), Lp.num(_prize(rank, 99))], 14.0, Lp.CREAM, u))
	v.add_child(prize)
	v.add_child(Lp.tc("👑", (40.0 if rank == 1 else 30.0), [Color("f2c76e"), Color("d8d8e0"), Color("d89a6a")][rank - 1], u))
	var face := Lp.tile(u, tint, 6.0)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sz := (110.0 if rank == 1 else 90.0)
	var q := Lp.tc(String(x.get("name", "?")).substr(0, 1).to_upper() if not x.is_empty() else "?", sz * 0.45, Lp.GOLD, u)
	q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	q.custom_minimum_size = Vector2(sz, sz) * u
	face.add_child(q)
	v.add_child(face)
	var nm := Lp.tc(I18n.upper(String(x.get("name", "—"))), 18.0, Lp.CREAM, u)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(nm)
	v.add_child(Lp.tc(I18n.t("{p} xal", {"p": int(x.get("pts", 0))}) if not x.is_empty() else " ", 15.0, Lp.SOFT, u))
	var block := Lp.panel(u, tint, 10.0)
	block.custom_minimum_size.y = ([120.0, 90.0, 70.0][rank - 1]) * u
	block.add_child(Lp.tc(str(rank), 44.0, Lp.CREAM, u))
	v.add_child(block)
	return v


func _row(r: Dictionary) -> Control:
	var u := _u
	var me: bool = r.get("me") == true
	var p := Lp.plate(u, Color(1.4, 1.1, 0.6) if me else Color.WHITE, 16.0)
	p.name = "Me" if me else "Row%d" % int(r.rank)
	var h := Lp.h(u, 12)
	var rk := Lp.t("#%d" % int(r.rank), 18.0, Lp.CREAM, u)
	rk.custom_minimum_size.x = 64.0 * u
	h.add_child(rk)
	var nm := Lp.t((I18n.t("Sən") + " (" + String(r.name) + ")") if me else I18n.upper(String(r.name)), 18.0, Lp.CREAM, u)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(nm)
	h.add_child(Lp.t(I18n.t("Oyun: {n}", {"n": int(r.games)}), 15.0, Lp.SOFT, u))
	var pts := Lp.t(I18n.t("{p} xal", {"p": int(r.pts)}), 18.0, Lp.CREAM, u)
	pts.custom_minimum_size.x = 90.0 * u
	pts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(pts)
	p.add_child(h)
	return p
