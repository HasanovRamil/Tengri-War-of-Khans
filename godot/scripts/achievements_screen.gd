class_name AchievementsScreen
extends Control
## The achievements page (from the profile), in the look of ui/tg.gd: the total, the five rarities, the latest unlocks,
## the fifteen sections with their bars, search and filters, and a card for each achievement.
## What the account holds comes from the server (Awards); the texts from shared/achievements.json.
## Phone: one column of cards; a wide window: two or three.

const Tg := preload("res://scripts/ui/tg.gd")
const RED := Color("ffa08c")

static var return_to_scene := "profile"

## How many cards are built at first (more with "Daha çox göstər"): 310 cards at once is slow on a phone
const PAGE := 40

var cat := "" ## "" = every section
var status := "all" ## all / open / locked
var rarity := "" ## "" = every rarity
var query := ""
var shown := PAGE
var _wide := false
var _u := 1.0
var _built_for := Vector2.ZERO
var _body: VBoxContainer
var _list: Container
var _search: LineEdit
var _note := ""


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Awards.changed.connect(_on_changed)
	resized.connect(_on_resized)
	_build()
	if Net.logged_in():
		Awards.refresh()


func _on_changed() -> void:
	if is_inside_tree():
		_build()


func _on_resized() -> void:
	if absf(size.x - _built_for.x) > 1.0 or absf(size.y - _built_for.y) > 1.0:
		_build()


func _build() -> void:
	var focus := _search != null and is_instance_valid(_search) and _search.has_focus()
	var caret := _search.caret_column if focus else 0
	var parts := Tg.page(self, I18n.t("Nailiyyətlər"), func(): App.go(return_to_scene), {"bar": false, "page": "achievements"})
	_built_for = size
	_body = parts.body
	_wide = parts.wide
	_u = parts.u
	if not Net.logged_in():
		_signed_out()
		return
	_summary()
	_recent()
	_looks()
	_sections()
	_filters()
	_list_box()
	_fill_list()
	if focus:
		_search.grab_focus()
		_search.caret_column = caret


func _t(text: String, px: float, color := Tg.TEXT, wrap := true, font := Tg.BOLD) -> Label:
	var l := Tg.words(text, px * _u, color, wrap, font)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _tc(text: String, px: float, color := Tg.TEXT, font := Tg.BOLD) -> Label:
	var l := _t(text, px, color, true, font)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _v(sep := 6.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 8.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _grid(cols: int, sep := 5.0) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", int(sep * _u))
	g.add_theme_constant_override("v_separation", int(sep * _u))
	return g


## The stone of a rarity
func _stone(color: Color, sz: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz) * _u
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		Tg.poly(c, Tg.diamond(c.size / 2.0, c.custom_minimum_size.x * 0.49), color.darkened(0.42))
		Tg.poly(c, Tg.diamond(c.size / 2.0, c.custom_minimum_size.x * 0.38), color))
	return c


func _signed_out() -> void:
	var p := Tg.plate(Tg.PANEL, Vector2(16, 16) * _u)
	_body.add_child(p)
	var v := _v(12)
	p.add_child(v)
	v.add_child(Tg.pic(UiKit.art("tg_i_trophy"), Vector2(64, 64) * _u))
	v.add_child(_tc(I18n.t("Nailiyyətlər hesabında saxlanılır: hər cihazda eyni. Görmək üçün hesabına daxil ol."), 18, Tg.TEXT, Tg.BODY))
	var b := Tg.button(I18n.t("Daxil ol"), func():
		AccountScreen.return_to_scene = "achievements"
		App.go("account"), true, _u, 60.0)
	b.custom_minimum_size.x = 300.0 * _u
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)


# ---------- the total ----------


func _summary() -> void:
	var all: Array = Achievements.data().achievements
	var open := Awards.unlocked_ids()
	var n := 0
	for a in all:
		if open.has(a.id):
			n += 1
	var pct := roundi(n * 100.0 / maxf(1.0, all.size()))
	var hero := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	hero.name = "AchievementSummary"
	_body.add_child(hero)
	var v := _v(8)
	hero.add_child(v)
	var top := _h(13)
	v.add_child(top)
	top.add_child(Tg.pic(UiKit.art("tg_i_trophy"), Vector2(52, 52) * _u))
	var nums := _v(0)
	nums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(nums)
	nums.add_child(_t("%d / %d" % [n, all.size()], 30, Tg.TEXT, true, Tg.HEAVY))
	nums.add_child(_t(I18n.t("{p}% tamamlanıb", {"p": pct}), 16, Tg.LIGHT_GOLD))
	v.add_child(Tg.progress(float(n) / maxi(1, all.size()), _u))
	# the five rarities: how many of each are open
	var row := _h(4)
	v.add_child(row)
	for r in Achievements.data().rarities:
		var have := 0
		var total := 0
		for a in all:
			if a.rarity == r.id:
				total += 1
				if open.has(a.id):
					have += 1
		var cell := _v(1)
		row.add_child(cell)
		cell.add_child(_stone(Color(String(r.color)), 26.0))
		cell.add_child(_tc("%d/%d" % [have, total], 16, Tg.TEXT, Tg.HEAVY))
		var nm := Tg.label(Achievements.text(r.name, I18n.lang), 14.0 * _u, Tg.MUTED, (62.0 if not _wide else 150.0) * _u, Tg.BODY, HORIZONTAL_ALIGNMENT_CENTER)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(nm)
	var queued := int(Awards.data.get("queued", 0)) + Awards.outbox.size()
	if queued > 0:
		v.add_child(_t(I18n.t("{n} oyun yoxlanılır", {"n": queued}), 15, Tg.LIGHT_GOLD))
	if Awards.error != "":
		v.add_child(_t(I18n.t("Server ilə əlaqə yoxdur: son saxlanan vəziyyət göstərilir"), 15, RED))
	v.add_child(_t(I18n.t("Mükafatlar yalnız görünüşdür: oyunda üstünlük vermir."), 15, Tg.MUTED, true, Tg.BODY))


# ---------- the latest ----------


func _recent() -> void:
	var open := Awards.unlocked_ids()
	if open.is_empty():
		_body.add_child(_t(I18n.t("Hələ heç nə açılmayıb. Oyna, ilk nailiyyət gəlsin."), 17, Tg.MUTED, true, Tg.BODY))
		return
	open = open.filter(func(id): return not Achievements.by_id(id).is_empty())
	open.sort_custom(func(x, y): return Awards.unlocked_at(x) > Awards.unlocked_at(y))
	var box := _v(6)
	box.name = "RecentUnlocks"
	_body.add_child(box)
	box.add_child(_t(I18n.t("Son açılanlar"), 21, Tg.TEXT, true, Tg.TITLE))
	var row := _h(5)
	box.add_child(row)
	for id in open.slice(0, 5 if _wide else 3):
		var a := Achievements.by_id(id)
		var p := Tg.plate(Tg.PANEL, Vector2(4, 9) * _u)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.custom_minimum_size.x = 80.0 * _u
		row.add_child(p)
		var v := _v(3)
		p.add_child(v)
		v.add_child(Awards.medal(a, roundi(54 * _u), true))
		var nm := _tc(Achievements.text(a.name, I18n.lang), 16, Tg.TEXT, Tg.HEAVY)
		nm.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(nm)
		v.add_child(_tc(_date(Awards.unlocked_at(id)), 14, Tg.MUTED, Tg.BODY))


func _date(ms: float) -> String:
	var d := Time.get_date_dict_from_unix_time(int(ms / 1000.0))
	return "%02d.%02d.%d" % [d.day, d.month, d.year]


# ---------- the looks: a title and a frame for the profile ----------


func _looks() -> void:
	var cos: Dictionary = Achievements.cosmetics(Awards.unlocked_ids())
	if (cos.titles as Array).is_empty() and (cos.frames as Array).is_empty():
		return
	var prof: Dictionary = Awards.data.get("profile", {})
	var p := Tg.plate(Tg.PANEL, Vector2(14, 10) * _u)
	p.name = "AchievementLooks"
	_body.add_child(p)
	var v := _v(7)
	p.add_child(v)
	v.add_child(_t(I18n.t("Görünüş"), 20, Tg.TEXT, true, Tg.TITLE))
	var grid := _grid(2 if _wide else 1, 7.0)
	v.add_child(grid)
	var titles: Array = [["", I18n.t("Heç biri")]]
	for id in cos.titles:
		titles.append([id, Achievements.text(Achievements.by_id(id).name, I18n.lang)])
	grid.add_child(_picker(I18n.t("Ad"), titles, str(prof.get("title", "")), "title"))
	var frames: Array = [["", I18n.t("Heç biri")]]
	for f in Achievements.data().frames:
		if (cos.frames as Array).has(f.id):
			frames.append([f.id, Achievements.text(f.name, I18n.lang)])
	grid.add_child(_picker(I18n.t("Çərçivə"), frames, str(prof.get("frame", "")), "frame"))
	if _note != "":
		v.add_child(_t(_note, 15, RED))


func _picker(caption: String, items: Array, chosen: String, key: String) -> Control:
	var row := _h(10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := _t(caption, 16, Tg.MUTED)
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = 76.0 * _u
	row.add_child(l)
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in items.size():
		ob.add_item(items[i][1], i)
		if items[i][0] == chosen:
			ob.select(i)
	ob.item_selected.connect(func(i: int):
		_note = await Awards.set_profile({key: items[i][0]})
		if _note != "":
			_build())
	row.add_child(ob)
	Tg.option(ob, _u)
	return row


# ---------- the sections ----------


func _sections() -> void:
	var open := Awards.unlocked_ids()
	var box := _v(6)
	box.name = "AchievementSections"
	_body.add_child(box)
	box.add_child(_t(I18n.t("Bölmələr"), 21, Tg.TEXT, true, Tg.TITLE))
	var grid := _grid(4 if _wide else 2)
	box.add_child(grid)
	grid.add_child(_section_tile("", UiKit.art("tg_i_trophy"), I18n.t("Hamısı"), open.size(), Achievements.data().achievements.size()))
	for c in Achievements.data().categories:
		var have := 0
		var total := 0
		for a in Achievements.data().achievements:
			if a.cat == c.id:
				total += 1
				if open.has(a.id):
					have += 1
		grid.add_child(_section_tile(String(c.id), Awards.cat_icon(String(c.id)), Achievements.text(c.name, I18n.lang), have, total))


func _section_tile(id: String, icon: Texture2D, text: String, have: int, total: int) -> PanelContainer:
	var on := cat == id
	var p := Tg.plate(Color("1f626a") if on else Tg.PANEL, Vector2(10, 8) * _u)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := _v(6)
	p.add_child(v)
	var h := _h(8)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	h.add_child(Tg.pic(icon, Vector2(24, 24) * _u))
	var tv := _v(0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tv)
	tv.add_child(_t(text, 15, Tg.TEXT, true, Tg.HEAVY))
	tv.add_child(_t("%d/%d" % [have, total], 14, Tg.TEXT if on else Tg.MUTED))
	v.add_child(Tg.progress(float(have) / maxi(1, total), _u))
	var b := Tg.tap(null, Rect2(), func():
		cat = "" if cat == id else id
		shown = PAGE
		_build())
	b.name = "Section_" + (id if id != "" else "all")
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.tooltip_text = text
	p.add_child(b)
	return p


# ---------- search and filters ----------


func _filters() -> void:
	var box := _v(7)
	box.name = "AchievementFilters"
	_body.add_child(box)
	_search = Tg.field(_u, I18n.t("Axtar…"))
	_search.text = query
	_search.name = "AchievementSearch"
	_search.text_changed.connect(func(t: String):
		query = t
		shown = PAGE
		_fill_list())
	box.add_child(_search)
	box.add_child(Tg.pills([["all", "Hamısı"], ["open", "Açılanlar"], ["locked", "Açılmayanlar"]], status, func(id):
		status = id
		shown = PAGE
		_build(), _u))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", int(5 * _u))
	chips.add_theme_constant_override("v_separation", int(5 * _u))
	box.add_child(chips)
	for r in Achievements.data().rarities:
		var id := String(r.id)
		var b := Tg.flat(Achievements.text(r.name, I18n.lang), "", func():
			rarity = "" if rarity == id else id
			shown = PAGE
			_build(), _u)
		b.name = "Rarity_" + id
		# room for the stone before the words; the chosen one lit with a gold line
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st)
			sb.content_margin_left = 32.0 * _u
			if rarity == id:
				sb.bg_color = Color("1f626a")
				sb.border_width_bottom = roundi(4.0 * _u)
				sb.border_color = Tg.RIM
		var stone := _stone(Color(String(r.color)), 17.0)
		b.add_child(stone)
		stone.position = Vector2(10, 13.5) * _u
		stone.size = stone.custom_minimum_size
		chips.add_child(b)


func _matches(a: Dictionary, open: Array) -> bool:
	if cat != "" and a.cat != cat:
		return false
	if rarity != "" and a.rarity != rarity:
		return false
	var is_open := open.has(a.id)
	if status == "open" and not is_open:
		return false
	if status == "locked" and is_open:
		return false
	var q := query.strip_edges().to_lower()
	if q == "":
		return true
	# a hidden one is found only by what the card shows
	if a.get("hidden", false) and not is_open:
		return I18n.t("Gizli nailiyyət").to_lower().contains(q)
	var lang := I18n.lang
	return Achievements.text(a.name, lang).to_lower().contains(q) or Achievements.describe(a, lang).to_lower().contains(q)


# ---------- the cards ----------


func _list_box() -> void:
	var g := _grid(2 if _wide else 1)
	g.name = "AchievementList"
	_body.add_child(g)
	_list = g


func _fill_list() -> void:
	if _list == null or not is_instance_valid(_list):
		return
	UiKit.clear(_list)
	for n in _body.get_children():
		if n.name == "MoreButton" or n.name == "NothingFound":
			_body.remove_child(n)
			n.queue_free()
	var open := Awards.unlocked_ids()
	var hits: Array = []
	for a in Achievements.data().achievements:
		if _matches(a, open):
			hits.append(a)
	# open ones first (newest first), then the closest to done
	hits.sort_custom(func(x, y):
		var ox := open.has(x.id)
		var oy := open.has(y.id)
		if ox != oy:
			return ox
		if ox:
			return Awards.unlocked_at(x.id) > Awards.unlocked_at(y.id)
		var px: Array = Awards.progress_of(x)
		var py: Array = Awards.progress_of(y)
		return float(px[0]) / px[1] > float(py[0]) / py[1])
	if hits.is_empty():
		var none := _t(I18n.t("Heç nə tapılmadı"), 17, Tg.MUTED, true, Tg.BODY)
		none.name = "NothingFound"
		_body.add_child(none)
		return
	for a in hits.slice(0, shown):
		_list.add_child(card(a, open.has(a.id)))
	if hits.size() > shown:
		var more := Tg.button(I18n.t("Daha çox göstər") + "  (%d)" % (hits.size() - shown), func():
			shown += PAGE
			_fill_list(), false, _u, 48.0, true, "", 17.0)
		more.name = "MoreButton"
		_body.add_child(more)


## One achievement: medal, name, what to do, the bar and when it opened (a hidden one says nothing until open)
func card(a: Dictionary, open: bool) -> PanelContainer:
	var color := Awards.rarity_color(String(a.rarity))
	var secret: bool = a.get("hidden", false) and not open
	var p := Tg.plate(Tg.PANEL if open else Color("0c2932"), Vector2(8, 7) * _u)
	p.name = "Ach_" + String(a.id)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.y = 74.0 * _u
	var row := _h(11)
	p.add_child(row)
	row.add_child(Awards.medal(a, roundi(58 * _u), open))
	var v := _v(1)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	var head := _h(8)
	v.add_child(head)
	head.add_child(_t(I18n.t("Gizli nailiyyət") if secret else Achievements.text(a.name, I18n.lang), 18, Tg.TEXT if open else Color("c5d3d2"), true, Tg.HEAVY))
	head.add_child(Tg.words(Awards.rarity_name(String(a.rarity)), 14 * _u, color, false, Tg.BOLD))
	v.add_child(_t(I18n.t("Açılanda görünəcək") if secret else Achievements.describe(a, I18n.lang), 15, Tg.MUTED, true, Tg.BODY))
	if open:
		v.add_child(_t(I18n.t("Açıldı: {date}", {"date": _date(Awards.unlocked_at(String(a.id)))}), 15, Tg.ONLINE))
	elif not secret:
		var pr: Array = Awards.progress_of(a)
		if int(pr[1]) > 1:
			var bh := _h(9)
			v.add_child(bh)
			var bar := Tg.progress(float(pr[0]) / maxf(1.0, pr[1]), _u)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bh.add_child(bar)
			bh.add_child(Tg.words("%d/%d" % [pr[0], pr[1]], 15 * _u, Tg.TEXT, false, Tg.HEAVY))
	# the words end at the same place on every card
	var end := Control.new()
	end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(end)
	return p
