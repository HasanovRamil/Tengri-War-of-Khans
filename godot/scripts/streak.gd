class_name StreakScreen
extends Control
## The daily login chain (mock-up 14): "N gün ardıcıl", this week's seven days (taken, today, the next ones;
## day 7 the big one), the next big gift (a Legendary chest after 2 months and after a year), the long road
## to 365 days with its chests, and restoring a broken chain for Qut.
## The rules are the server's (src/game/wallet.ts streakGift / streakState); this page shows Store.wallet.

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

static var return_to_scene := "home"
## The stops on the long road (their gifts come from store.json: 60 and 365 are Legendary chests)
const ROAD := [7, 14, 30, 60, 100, 180, 270, 365]

var _u := 1.0
var _wide := false
var _busy := false
var _note := ""


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Store.wallet_changed.connect(func():
		if is_inside_tree():
			_build())
	if Net.logged_in():
		Store.load_wallet()
	_build()
	resized.connect(_build)


func _back() -> void:
	var to := return_to_scene
	return_to_scene = "home"
	App.go(to)


## What day n (1-based) of the chain gives: the same rule as the server's streakGift
static func gift_of(n: int) -> Dictionary:
	var s: Dictionary = Store.data.get("qut", {}).get("streak", {})
	var days: Array = s.get("days", [])
	if n <= days.size():
		return days[n - 1]
	var ms: Dictionary = s.get("milestones", {})
	if ms.has(str(n)):
		return ms[str(n)]
	var mo: Dictionary = s.get("monthly", {"every": 30, "chests": ["standard"]})
	if n % int(mo.every) == 0:
		var list: Array = mo.chests
		var k := n / int(mo.every) - 2
		return {"chest": list[posmod(k, list.size())]}
	for a in s.get("after", []):
		if n >= int(a.from) and n <= int(a.to):
			return {"qut": int(a.qut)}
	return {"qut": 0}


## What a stop on the road is called besides its day number: "2 ay", "1 il"
static func road_name(n: int) -> String:
	if n == 365:
		return I18n.t("1 il")
	if n % 30 == 0:
		return I18n.t("{n} ay", {"n": n / 30})
	if n % 7 == 0:
		return I18n.t("{n} həftə", {"n": n / 7})
	return ""


static func is_legendary(g: Dictionary) -> bool:
	return String(g.get("chest", "")) == "legendary"


static func gift_text(g: Dictionary) -> String:
	if g.has("chest"):
		return I18n.t(StoreScreen.CHEST_NAMES.get(String(g.chest), String(g.chest)))
	return "%d Qut" % int(g.get("qut", 0))


func _build() -> void:
	if has_node("Ask") and not get_node("Ask").is_queued_for_deletion():
		return # the question is open: a wallet arriving now must not wipe it
	var parts := Tg.page(self, I18n.t("Gündəlik zəncir"), _back, {"bar": false, "page": "streak"})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	var st: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	var count := int(st.get("count", 0))
	var claimed := bool(st.get("claimedToday", false))
	var next := int(st.get("next", 1))
	var can_take := Net.logged_in() and not st.is_empty() and not claimed
	var broken := int(st.get("missed", 0)) > 0
	var restorable := broken and bool(st.get("restorable", false))
	var had := count
	# after a missed day the days no longer run on: a new chain begins, and what the old one was (and how to keep
	# it) is said right under it
	if broken:
		count = 0
	var today_n := count if claimed else next
	# the red carpet: how many days in a row, today's gift and "Götür"
	var carpet := Tg.carpet_box(u, Vector2(26, 14))
	carpet.name = "Hero"
	body.add_child(carpet)
	var cr := Tg.row(u, 10.0)
	carpet.add_child(cr)
	var cv := Tg.col(u, 1.0)
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cr.add_child(cv)
	var big := Tg.para(I18n.t("Yeni zəncir") if broken else I18n.t("{n} gün ardıcıl", {"n": count}), 26.0, u, Tg.TEXT, true, Tg.TITLE)
	big.name = "Count"
	cv.add_child(big)
	if broken and not restorable:
		cv.add_child(Tg.para(I18n.t("Əvvəlki zəncirin: {n} gün", {"n": had}), 16.0, u))
	if not Net.logged_in():
		cv.add_child(Tg.para(I18n.t("Mükafat üçün hesaba daxil ol"), 16.0, u, Tg.LIGHT_GOLD))
	elif can_take:
		cv.add_child(Tg.para(I18n.t("Bu gün") + ": " + gift_text(gift_of(next)), 17.0, u, Tg.LIGHT_GOLD))
		var take := Tg.button(I18n.t("Götür"), _take, true, u, 60.0, not _busy, "", 23.0)
		take.name = "Take"
		take.custom_minimum_size.x = 134.0 * u
		take.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cr.add_child(take)
	elif claimed:
		cv.add_child(Tg.para(I18n.t("Alındı") + ": " + gift_text(gift_of(maxi(1, count))), 17.0, u, Tg.LIGHT_GOLD))
	if _note != "":
		body.add_child(Tg.mid(_note, 17.0, u, Tg.ONLINE))
	# restoring: right under the head while a chain can still be saved, else at the foot as a note
	var rp := _restore_box(st, broken, restorable, had)
	if restorable:
		body.add_child(rp)
	# this week's seven days: the block of seven that holds today's (or the next) day
	var first := int((maxi(1, today_n) - 1) / 7) * 7 + 1
	body.add_child(Tg.para(I18n.t("Bu həftənin mükafatları"), 21.0, u, Tg.TEXT, true, Tg.TITLE))
	var g := _grid(7 if _wide else 4)
	for i in 7:
		var n := first + i
		g.add_child(_day(n, n < next or (claimed and n <= count), n == next and can_take))
	body.add_child(g)
	# the next big gift: the nearest Legendary chest on the road and how many days are left
	var goal := 0
	for n in ROAD:
		if n > count and is_legendary(gift_of(n)):
			goal = n
			break
	if goal > 0:
		body.add_child(_goal(goal, count))
	# the long road
	var rh := Tg.row(u, 8.0)
	rh.add_child(Tg.para(I18n.t("Uzunmüddətli mükafatlar yolu"), 21.0, u, Tg.TEXT, true, Tg.TITLE))
	rh.add_child(Tg.words(I18n.t("{a} / {b} gün", {"a": count, "b": 365}), 16.0 * u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	body.add_child(rh)
	body.add_child(Tg.progress(float(count) / 365.0, u, Color("1f626a")))
	var road := _grid(ROAD.size() if _wide else 4)
	road.name = "Road"
	for n in ROAD:
		road.add_child(_stop(n, count))
	body.add_child(road)
	if not restorable:
		body.add_child(rp)


func _grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", int(5 * _u))
	g.add_theme_constant_override("v_separation", int(5 * _u))
	return g


func _restore_box(st: Dictionary, broken: bool, restorable: bool, had: int) -> Control:
	var u := _u
	var rp := Tg.plate(Tg.PANEL, Vector2(14, 11) * u)
	rp.name = "Restore"
	var rv := Tg.col(u, 5.0)
	rp.add_child(rv)
	var R: Dictionary = Store.data.get("qut", {}).get("streak", {}).get("restore", {"windowDays": 3})
	rv.add_child(Tg.para(I18n.t("Bərpa etmə qeydi"), 19.0, u, Tg.TEXT, true, Tg.TITLE))
	var why := I18n.t("Bir gün qaçırsan, {d} gün ərzində Qut ilə bərpa edə bilərsən", {"d": int(R.get("windowDays", 3))})
	if broken and restorable:
		why = I18n.t("Zəncir qırıldı: {m} gün buraxdın. Bərpa etsən, {n} günlük zəncir davam edir.", {"m": int(st.missed), "n": had})
	elif broken:
		why = I18n.t("Zəncir qırıldı və artıq bərpa olunmur: yenidən başla")
	rv.add_child(Tg.para(why, 16.0, u, RED if broken else Tg.MUTED, true, Tg.BODY))
	if restorable:
		var cost := int(st.get("restoreCost", 0))
		var b := Tg.fit(Tg.button(I18n.t("Bərpa et") + " (" + Lp.num(cost) + " Qut)", func(): _restore(cost), false, u, 50.0, not _busy, "", 19.0), 290.0, u)
		b.name = "RestoreStreak"
		rv.add_child(b)
	return rp


## A gift's picture: its chest, or a stack of Qut
static func _gift_pic(gift: Dictionary, big: bool) -> Texture2D:
	return UiKit.art("tg_chest_" + String(gift.chest) if gift.has("chest") else ("tg_pack2" if big else "tg_pack0"))


## A tile of a day: its name, the gift, one line under it. lit = today, dim = taken, a Legendary chest on the carpet
func _tile(name: String, head: String, gift: Dictionary, foot: String, lit: bool, taken: bool, big: bool) -> Control:
	var u := _u
	var leg := is_legendary(gift)
	var p := Tg.plate(Tg.CARPET if leg else Color("1f626a") if lit else Tg.PANEL, Vector2(4, 8) * u)
	p.name = name
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = 82.0 * u
	if leg or lit:
		p.draw.connect(func(): p.draw_rect(Rect2(Vector2(3, 3) * u, p.size - Vector2(6, 6) * u), Color("e0ae58"), false, 1.6 * u))
	var v := Tg.col(u, 2.0)
	p.add_child(v)
	v.add_child(Tg.mid(head, 15.0, u, Tg.LIGHT_GOLD if lit or leg else Tg.TEXT, Tg.HEAVY))
	var pic := Tg.pic(_gift_pic(gift, big), Vector2(62, 48) * u)
	if taken:
		pic.modulate = Color(0.55, 0.6, 0.62)
	v.add_child(pic)
	var gl := Tg.mid(gift_text(gift), 14.0, u, Tg.MUTED if taken else Tg.TEXT, Tg.HEAVY)
	gl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gl)
	if taken:
		var tick := Tg.sign_of("check", 16.0, Tg.ONLINE, u)
		tick.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tick.tooltip_text = I18n.t("Alındı")
		v.add_child(tick)
	elif foot != "":
		v.add_child(Tg.mid(foot, 14.0, u, Tg.LIGHT_GOLD if lit or leg else Tg.MUTED))
	return p


func _day(n: int, taken: bool, today: bool) -> Control:
	return _tile("Day%d" % n, I18n.t("Gün {n}", {"n": n}), gift_of(n), I18n.t("Bu gün") if today else "", today, taken, n % 7 == 0)


## "Növbəti böyük hədiyyə": the Legendary chest, its day ("60. gün · 2 ay ard-arda") and the days left
func _goal(n: int, count: int) -> Control:
	var u := _u
	var p := Tg.carpet_box(u, Vector2(24, 12))
	p.name = "Goal"
	var h := Tg.row(u, 12.0)
	p.add_child(h)
	h.add_child(Tg.pic(UiKit.art("tg_chest_legendary"), Vector2(98, 84) * u))
	var v := Tg.col(u, 2.0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(Tg.para(I18n.t("Növbəti böyük hədiyyə"), 15.0, u))
	v.add_child(Tg.para(gift_text(gift_of(n)), 21.0, u, Tg.LIGHT_GOLD, true, Tg.TITLE))
	v.add_child(Tg.para(I18n.t("{n}. gün", {"n": n}) + " · " + (I18n.t("1 il ard-arda") if n == 365 else I18n.t("{m} ay ard-arda", {"m": n / 30})), 16.0, u, Tg.TEXT, true, Tg.BODY))
	v.add_child(Tg.para(I18n.t("{d} gün qaldı", {"d": n - count}), 16.0, u, Tg.TEXT, true, Tg.HEAVY))
	v.add_child(Tg.progress(float(count) / float(n), u))
	return p


## One stop on the long road: the chest (or Qut), "60. gün", "2 ay"
func _stop(n: int, count: int) -> Control:
	return _tile("Stop%d" % n, I18n.t("{n}. gün", {"n": n}), gift_of(n), road_name(n), false, count >= n, true)


func _take() -> void:
	if _busy:
		return
	# a broken chain that could still be saved: the server gives day 1 only when the player says "start again"
	var st: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	if int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false)):
		var cost := int(st.get("restoreCost", 0))
		UiKit.ask(self, I18n.t("Yenidən başla"), I18n.t("Zəncir sıfırdan başlasın? {n} günlük zəncir itəcək.", {"n": int(st.get("count", 0))}), [
			[I18n.t("Yenidən başla"), "main", _claim.bind({"restart": true})],
			[I18n.t("Bərpa et") + " (" + Lp.num(cost) + " Qut)", "second", _restore.bind(cost)],
		])
		return
	_claim({})


func _claim(body: Dictionary) -> void:
	_busy = true
	var r: Dictionary = await Store.wallet_act("daily", body)
	_busy = false
	if not is_inside_tree():
		return
	if r.ok:
		var drops: Array = r.result.get("drops", [])
		_note = I18n.t("Gün {n}: +{q} Qut", {"n": int(r.result.get("day", 1)), "q": int(r.result.get("qut", 0))}) if drops.is_empty() else I18n.t("Gün {n}: sandıq hədiyyə!", {"n": int(r.result.get("day", 1))})
	else:
		_note = r.error
	_build()


func _restore(cost: int) -> void:
	if Store.qut() < cost:
		_note = I18n.t("Qut çatmır: {n} Qut lazımdır", {"n": Lp.num(cost)})
		_build()
		return
	_busy = true
	var r: Dictionary = await Store.wallet_act("streak/restore", {"cost": cost})
	_busy = false
	if not is_inside_tree():
		return
	_note = I18n.t("Zəncir bərpa olundu: {n} gün", {"n": int(r.result.get("count", 0))}) if r.ok else r.error
	_build()
