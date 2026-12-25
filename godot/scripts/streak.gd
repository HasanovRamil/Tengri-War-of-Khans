class_name StreakScreen
extends Control
## The daily login chain (mock-up 14): "N gün ardıcıl", this week's seven days (taken, today, the next ones;
## day 7 the big one), the next big gift (a Legendary chest after 2 months and after a year), the long road
## to 365 days with its chests, and restoring a broken chain for Qut.
## The rules are the server's (src/game/wallet.ts streakGift / streakState); this page shows Store.wallet.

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
	return "%d QUT" % int(g.get("qut", 0))


func _build() -> void:
	if has_node("Ask") and not get_node("Ask").is_queued_for_deletion():
		return # the question is open: a wallet arriving now must not wipe it
	var parts := Yurt.frame(self, I18n.t("Gündəlik zəncir"), _back, {"no_panel": true, "qut_pill": true})
	_u = parts.u
	_wide = parts.wide
	var u := _u
	var body: VBoxContainer = parts.body
	body.add_theme_constant_override("separation", int(16 * u))
	var st: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	var count := int(st.get("count", 0))
	var claimed := bool(st.get("claimedToday", false))
	var next := int(st.get("next", 1))
	var can_take := Net.logged_in() and not st.is_empty() and not claimed
	var broken := int(st.get("missed", 0)) > 0
	var restorable := broken and bool(st.get("restorable", false))
	# "12 GÜN ARDICIL 🔥"; after a missed day the days no longer run on: a new chain begins, and what the old
	# one was (and how to keep it) is said right under it
	var had := count
	if broken:
		count = 0
	var big := Lp.tc(I18n.upper(I18n.t("Yeni zəncir") if broken else I18n.t("{n} gün ardıcıl", {"n": count})) + ("" if broken else " 🔥"), 44.0 if not _wide else 38.0, Lp.GOLD, u)
	big.name = "Count"
	body.add_child(big)
	if broken and not restorable:
		body.add_child(Lp.tc(I18n.t("Əvvəlki zəncirin: {n} gün", {"n": had}), 17.0, Lp.SOFT, u))
	if not Net.logged_in():
		body.add_child(Lp.tc(I18n.t("Mükafat üçün hesaba daxil ol"), 17.0, Lp.SOFT, u))
	# this week's seven days: the block of seven that holds today's (or the next) day
	var today_n := next if (can_take or claimed) else next
	if claimed:
		today_n = count
	var first := int((maxi(1, today_n) - 1) / 7) * 7 + 1
	body.add_child(Lp.plank(I18n.t("Bu həftənin mükafatları"), u))
	var g := GridContainer.new()
	g.columns = 7 if _wide else 4
	g.add_theme_constant_override("h_separation", int(12 * u))
	g.add_theme_constant_override("v_separation", int(12 * u))
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in 7:
		var n := first + i
		g.add_child(_day(n, n < next or (claimed and n <= count), n == next and can_take, i == 6))
	body.add_child(g)
	if _note != "":
		body.add_child(Lp.tc(_note, 17.0, Lp.GREEN, u, true))
	# the next big gift: the nearest Legendary chest on the road and how many days are left
	var goal := 0
	for n in ROAD:
		if n > count and is_legendary(gift_of(n)):
			goal = n
			break
	if goal > 0:
		body.add_child(_goal(goal, count))
	# the long road
	body.add_child(Lp.plank(I18n.t("Uzunmüddətli mükafatlar yolu"), u))
	var pill := Lp.plate(u, Color.WHITE, 16.0)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.add_child(Lp.tc(I18n.t("{a} / {b} gün", {"a": count, "b": 365}), 16.0, Lp.CREAM, u))
	body.add_child(pill)
	var road := GridContainer.new()
	road.name = "Road"
	road.columns = ROAD.size() if _wide else 4
	road.add_theme_constant_override("h_separation", int(10 * u))
	road.add_theme_constant_override("v_separation", int(12 * u))
	road.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for n in ROAD:
		road.add_child(_stop(n, count))
	body.add_child(road)
	body.add_child(Lp.bar(float(count) / 365.0, u, 12.0))
	# restoring: at the foot as a note, right under the head while a chain can still be saved
	var rp := Lp.panel(u, Color.WHITE, 18.0)
	rp.name = "Restore"
	var rh := Lp.h(u, 14)
	var rv := Lp.v(u, 4)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var R: Dictionary = Store.data.get("qut", {}).get("streak", {}).get("restore", {"windowDays": 3})
	rv.add_child(Lp.t(I18n.t("Bərpa etmə qeydi"), 19.0, Lp.CREAM, u))
	var why := I18n.t("Bir gün qaçırsan, {d} gün ərzində Qut ilə bərpa edə bilərsən", {"d": int(R.get("windowDays", 3))})
	if broken and restorable:
		why = I18n.t("Zəncir qırıldı: {m} gün buraxdın. Bərpa etsən, {n} günlük zəncir davam edir.", {"m": int(st.missed), "n": had})
	elif broken:
		why = I18n.t("Zəncir qırıldı və artıq bərpa olunmur: yenidən başla")
	rv.add_child(Lp.t(why, 15.0, Lp.RED if broken else Lp.SOFT, u, true))
	rh.add_child(rv)
	if restorable:
		var cost := int(st.get("restoreCost", 0))
		var b := Lp.gold(I18n.t("Bərpa et") + " (" + Lp.num(cost) + " QUT)", func(): _restore(cost), u, 52.0, not _busy)
		b.name = "RestoreStreak"
		rh.add_child(b)
	rp.add_child(rh)
	body.add_child(rp)
	if restorable:
		body.move_child(rp, big.get_index() + 1)


## One day: "Gün n", the gift, "ALINDI" when taken, "BU GÜN" + "GÖTÜR" for today; day 7 larger and gold
func _day(n: int, taken: bool, today: bool, seventh: bool) -> Control:
	var u := _u
	var gift := gift_of(n)
	var tint := Color(1.35, 1.1, 0.75) if seventh or today or is_legendary(gift) else Color.WHITE
	var p := Lp.tile(u, tint, 8.0)
	p.name = "Day%d" % n
	var w := (118.0 if _wide else 150.0) * (1.25 if seventh and not _wide else 1.0)
	p.custom_minimum_size = Vector2(w, (190.0 if _wide else 205.0)) * u
	var v := Lp.v(u, 4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(Lp.tc(I18n.t("Gün {n}", {"n": n}), 17.0, Lp.CREAM, u))
	var pic := "lp_chest_" + String(gift.chest) if gift.has("chest") else ("lp_pack2" if seventh else "lp_pack0")
	v.add_child(Lp.img(pic, Vector2(80, 64), u))
	var gl := Lp.tc((I18n.t("Xüsusi") + ":\n" if seventh else "") + gift_text(gift), 17.0, Lp.CREAM, u, true)
	v.add_child(gl)
	if taken:
		v.add_child(Lp.tc("✓ " + I18n.upper(I18n.t("Alındı")), 14.0, Lp.SOFT, u))
		p.modulate = Color(0.8, 0.78, 0.76)
	elif today:
		v.add_child(Lp.tc(I18n.upper(I18n.t("Bu gün")), 13.0, Lp.GOLD, u))
		var b := Lp.gold(I18n.t("Götür"), _take, u, 44.0, not _busy)
		b.name = "Take"
		v.add_child(b)
	p.add_child(v)
	return p


## "Növbəti böyük hədiyyə": the Legendary chest, its day ("60. gün · 2 ay ard-arda") and the days left
func _goal(n: int, count: int) -> Control:
	var u := _u
	var p := Lp.panel(u, Color(1.3, 1.05, 0.7), 18.0)
	p.name = "Goal"
	var h := Lp.h(u, 16)
	h.add_child(Lp.img("lp_chest_legendary", Vector2(120, 104), u))
	var v := Lp.v(u, 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(Lp.t(I18n.upper(I18n.t("Növbəti böyük hədiyyə")), 15.0, Lp.SOFT, u))
	v.add_child(Lp.t(gift_text(gift_of(n)), 24.0, Lp.GOLD, u))
	var when := I18n.t("{n}. gün", {"n": n}) + " · " + (I18n.t("1 il ard-arda") if n == 365 else I18n.t("{m} ay ard-arda", {"m": n / 30}))
	v.add_child(Lp.t(when, 16.0, Lp.CREAM, u, true))
	v.add_child(Lp.t(I18n.t("{d} gün qaldı", {"d": n - count}), 16.0, Lp.GREEN, u))
	var bar := Lp.bar(float(count) / float(n), u, 10.0)
	v.add_child(bar)
	h.add_child(v)
	p.add_child(h)
	return p


## One stop on the long road: the chest (or Qut), "60. gün", "2 ay"; Legendary stops in gold, taken ones grey
func _stop(n: int, count: int) -> Control:
	var u := _u
	var gift := gift_of(n)
	var leg := is_legendary(gift)
	var p := Lp.tile(u, Color(1.4, 1.1, 0.6) if leg else Color.WHITE, 8.0)
	p.name = "Stop%d" % n
	p.custom_minimum_size = Vector2(118.0 if _wide else 150.0, 176.0) * u
	var col := Lp.v(u, 2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(Lp.tc(I18n.t("{n}. gün", {"n": n}), 15.0, Lp.GOLD if count < n else Lp.SOFT, u))
	var pic := "lp_chest_" + String(gift.chest) if gift.has("chest") else "st_coin"
	col.add_child(Lp.img(pic, Vector2(84, 66) if leg else Vector2(70, 56), u))
	var gl := Lp.tc(gift_text(gift), 13.0, Lp.CREAM if leg else Lp.SOFT, u, true)
	gl.custom_minimum_size.x = 100.0 * u
	col.add_child(gl)
	var nm := road_name(n)
	if count >= n:
		col.add_child(Lp.tc("✓ " + I18n.upper(I18n.t("Alındı")), 12.0, Lp.SOFT, u))
		p.modulate = Color(0.7, 0.68, 0.66)
	elif nm != "":
		col.add_child(Lp.tc(I18n.upper(nm), 12.0, Lp.GOLD if leg else Lp.SOFT, u))
	p.add_child(col)
	return p


func _take() -> void:
	if _busy:
		return
	# a broken chain that could still be saved: the server gives day 1 only when the player says "start again"
	var st: Dictionary = Store.wallet.get("streak", {}) if Store.wallet.get("streak") is Dictionary else {}
	if int(st.get("missed", 0)) > 0 and bool(st.get("restorable", false)):
		var cost := int(st.get("restoreCost", 0))
		UiKit.ask(self, I18n.t("Yenidən başla"), I18n.t("Zəncir sıfırdan başlasın? {n} günlük zəncir itəcək.", {"n": int(st.get("count", 0))}), [
			[I18n.t("Yenidən başla"), "main", _claim.bind({"restart": true})],
			[I18n.t("Bərpa et") + " (" + Lp.num(cost) + " QUT)", "second", _restore.bind(cost)],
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
