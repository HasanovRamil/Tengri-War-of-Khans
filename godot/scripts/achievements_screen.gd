class_name AchievementsScreen
extends Control
## The achievements page (from the profile): the total, the five rarities, the latest unlocks,
## the fifteen sections with their bars, search and filters, and a card for each achievement.
## What the account holds comes from the server (Awards); the texts from shared/achievements.json.
## Phone: one column of cards; a wide window: two or three.

static var return_to_scene := "profile"

## How many cards are built at first (more with "Daha çox göstər"): 310 cards at once is slow on a phone
const PAGE := 40

var cat := "" ## "" = every section
var status := "all" ## all / open / locked
var rarity := "" ## "" = every rarity
var query := ""
var shown := PAGE
var _wide := false
var _body: VBoxContainer
var _list: Container
var _search: LineEdit
var _note := ""


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_meta("keep_scroll", true)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_wide = UiKit.is_wide(self)
	Awards.changed.connect(_on_changed)
	resized.connect(_on_resized)
	_build()
	if Net.logged_in():
		Awards.refresh()


func _on_changed() -> void:
	if is_inside_tree():
		_build()


func _on_resized() -> void:
	if UiKit.is_wide(self) != _wide:
		_wide = not _wide
		_build()


func _build() -> void:
	var focus := _search != null and is_instance_valid(_search) and _search.has_focus()
	var caret := _search.caret_column if focus else 0
	var parts := UiKit.nav_page(self, "profile", I18n.t("Nailiyyətlər"), func(): App.go(return_to_scene))
	_body = parts[0]
	_wide = UiKit.is_wide(self)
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


func _panel(color := Color("1c150e"), border := Color(0.831, 0.686, 0.216, 0.35), radius := 16) -> PanelContainer:
	# the low-poly kit: the carved box for the big parts, a dark plate for the cards (dimmer when
	# locked); the colour (a rarity) stays as a thin line along the left side
	var p := PanelContainer.new()
	var sb: StyleBoxTexture
	if radius >= 16:
		sb = Yurt.small_box("yt_panel_s", 43, 0.6, Vector4(18, 14, 18, 14))
	else:
		sb = Yurt.small_box("yt_plate", 17, 1.0, Vector4(16, 10, 12, 10))
		if color.get_luminance() < 0.075:
			sb.modulate_color = Color(0.72, 0.7, 0.68)
	p.add_theme_stylebox_override("panel", sb)
	if radius < 16 and border.a > 0.3:
		p.draw.connect(func(): p.draw_rect(Rect2(Vector2(5, 10), Vector2(3, p.size.y - 20)), Color(border, 0.9)))
	return p


func _signed_out() -> void:
	var p := _panel()
	_body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(UiKit.title("🏆", 48, Awards.GOLD))
	v.add_child(UiKit.label(I18n.t("Nailiyyətlər hesabında saxlanılır: hər cihazda eyni. Görmək üçün hesabına daxil ol."), 18, UiKit.TEXT))
	var sign_in := func():
		AccountScreen.return_to_scene = "achievements"
		App.go("account")
	var b := UiKit.button(I18n.t("Daxil ol"), sign_in, "main")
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
	var hero := _panel(Color("17110b"), Awards.GOLD, 18)
	hero.name = "AchievementSummary"
	_body.add_child(hero)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	hero.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	v.add_child(top)
	var cup := UiKit.title("🏆", 54 if _wide else 44, Awards.GOLD)
	cup.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(cup)
	var nums := VBoxContainer.new()
	nums.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nums.add_theme_constant_override("separation", 0)
	top.add_child(nums)
	var big := UiKit.label("%d / %d" % [n, all.size()], 40 if _wide else 32, UiKit.TEXT, true)
	big.autowrap_mode = TextServer.AUTOWRAP_OFF
	nums.add_child(big)
	nums.add_child(UiKit.label(I18n.t("{p}% tamamlanıb", {"p": pct}), 17, Awards.GOLD))
	v.add_child(_bar(n, all.size(), Awards.GOLD, 12))
	# the five rarities: how many of each are open
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for r in Achievements.data().rarities:
		var have := 0
		var total := 0
		for a in all:
			if a.rarity == r.id:
				total += 1
				if open.has(a.id):
					have += 1
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		row.add_child(cell)
		var dot := UiKit.title("●", 22, Color(String(r.color)))
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(dot)
		var cnt := UiKit.label("%d/%d" % [have, total], 16, UiKit.TEXT, true)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cnt.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.add_child(cnt)
		var nm := UiKit.label(Achievements.text(r.name, I18n.lang), 12, UiKit.DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		cell.add_child(nm)
	var queued := int(Awards.data.get("queued", 0)) + Awards.outbox.size()
	if queued > 0:
		v.add_child(UiKit.label("⌛  " + I18n.t("{n} oyun yoxlanılır", {"n": queued}), 15, UiKit.DIM))
	if Awards.error != "":
		v.add_child(UiKit.label(I18n.t("Server ilə əlaqə yoxdur: son saxlanan vəziyyət göstərilir"), 15, Color("ff8a80")))
	v.add_child(UiKit.label(I18n.t("Mükafatlar yalnız görünüşdür: oyunda üstünlük vermir."), 14, UiKit.DIM))


func _bar(value: float, total: float, color: Color, height := 8) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = maxf(total, 1.0)
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size.y = height
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UiKit.box(Color("2a2016"), roundi(height / 2.0)))
	var fill := UiKit.box(color, roundi(height / 2.0))
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	bar.add_theme_stylebox_override("fill", fill)
	return bar


# ---------- the latest ----------


func _recent() -> void:
	var open := Awards.unlocked_ids()
	if open.is_empty():
		var empty := _panel()
		_body.add_child(empty)
		empty.add_child(UiKit.label(I18n.t("Hələ heç nə açılmayıb. Oyna, ilk nailiyyət gəlsin."), 16, UiKit.DIM))
		return
	open = open.filter(func(id): return not Achievements.by_id(id).is_empty())
	open.sort_custom(func(x, y): return Awards.unlocked_at(x) > Awards.unlocked_at(y))
	var box := VBoxContainer.new()
	box.name = "RecentUnlocks"
	box.add_theme_constant_override("separation", 8)
	_body.add_child(box)
	box.add_child(Yurt.section(I18n.t("Son açılanlar"), 20))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	for id in open.slice(0, 5 if _wide else 3):
		var a := Achievements.by_id(id)
		var p := _panel(Color("1c150e"), Color(Awards.rarity_color(a.rarity), 0.7), 14)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		p.add_child(v)
		v.add_child(Awards.medal(a, 48, true))
		var nm := UiKit.label(Achievements.text(a.name, I18n.lang), 14, UiKit.TEXT, true)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(nm)
		var when := UiKit.label(_date(Awards.unlocked_at(id)), 12, UiKit.DIM)
		when.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(when)


func _date(ms: float) -> String:
	var d := Time.get_date_dict_from_unix_time(int(ms / 1000.0))
	return "%02d.%02d.%d" % [d.day, d.month, d.year]


# ---------- the looks: a title and a frame for the profile ----------


func _looks() -> void:
	var cos: Dictionary = Achievements.cosmetics(Awards.unlocked_ids())
	if (cos.titles as Array).is_empty() and (cos.frames as Array).is_empty():
		return
	var prof: Dictionary = Awards.data.get("profile", {})
	var p := _panel()
	p.name = "AchievementLooks"
	_body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(UiKit.title(I18n.t("Görünüş"), 22, UiKit.TEXT))
	var grid := GridContainer.new()
	grid.columns = 2 if _wide else 1
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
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
		v.add_child(UiKit.label(_note, 15, Color("ff8a80")))


func _picker(caption: String, items: Array, chosen: String, key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := UiKit.label(caption, 17, UiKit.DIM)
	l.custom_minimum_size.x = 90
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.custom_minimum_size.y = 48
	ob.add_theme_font_size_override("font_size", 17)
	Yurt.style_option(ob)
	for i in items.size():
		ob.add_item(items[i][1], i)
		if items[i][0] == chosen:
			ob.select(i)
	ob.item_selected.connect(func(i: int):
		_note = await Awards.set_profile({key: items[i][0]})
		if _note != "":
			_build())
	row.add_child(ob)
	return row


# ---------- the sections ----------


func _sections() -> void:
	var open := Awards.unlocked_ids()
	var box := VBoxContainer.new()
	box.name = "AchievementSections"
	box.add_theme_constant_override("separation", 8)
	_body.add_child(box)
	box.add_child(Yurt.section(I18n.t("Bölmələr"), 20))
	var grid := GridContainer.new()
	grid.columns = 3 if _wide else 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	grid.add_child(_section_tile("", "✦", I18n.t("Hamısı"), open.size(), Achievements.data().achievements.size()))
	for c in Achievements.data().categories:
		var have := 0
		var total := 0
		for a in Achievements.data().achievements:
			if a.cat == c.id:
				total += 1
				if open.has(a.id):
					have += 1
		grid.add_child(_section_tile(String(c.id), String(c.icon), Achievements.text(c.name, I18n.lang), have, total))


func _section_tile(id: String, icon: String, text: String, have: int, total: int) -> Button:
	var on := cat == id
	var b := Button.new()
	b.name = "Section_" + (id if id != "" else "all")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 74
	b.focus_mode = Control.FOCUS_NONE
	# a dark carved plate; the chosen one is the gold-edged plank of the tabs
	var sb := Yurt.small_box("yt_plate", 17, 1.0, Vector4.ZERO)
	if on:
		sb.modulate_color = Color(1.3, 1.15, 0.8)
	var hv := sb.duplicate()
	hv.modulate_color = sb.modulate_color * Color(1.12, 1.1, 1.06)
	for st in ["normal", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("hover", hv)
	b.pressed.connect(func():
		cat = "" if cat == id else id
		shown = PAGE
		_build())
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + k, 8)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	var ic := UiKit.label(icon, 18, Awards.GOLD)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var nm := UiKit.label(text, 15, UiKit.TEXT, true)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.clip_text = true
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(nm)
	var cnt := UiKit.label("%d/%d" % [have, total], 13, UiKit.DIM)
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cnt.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(cnt)
	v.add_child(_bar(have, total, Awards.GOLD, 6))
	return b


# ---------- search and filters ----------


func _filters() -> void:
	var box := VBoxContainer.new()
	box.name = "AchievementFilters"
	box.add_theme_constant_override("separation", 8)
	_body.add_child(box)
	_search = UiKit.input("🔍  " + I18n.t("Axtar…"), query)
	_search.name = "AchievementSearch"
	_search.text_changed.connect(func(t: String):
		query = t
		shown = PAGE
		_fill_list())
	box.add_child(_search)
	box.add_child(UiKit.segmented([["all", I18n.t("Hamısı")], ["open", I18n.t("Açılanlar")], ["locked", I18n.t("Açılmayanlar")]], status, func(id):
		status = id
		shown = PAGE
		_build()))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	box.add_child(chips)
	for r in Achievements.data().rarities:
		var id := String(r.id)
		var on := rarity == id
		var pick := func():
			rarity = "" if rarity == id else id
			shown = PAGE
			_build()
		var b := UiKit.button("● " + Achievements.text(r.name, I18n.lang), pick, "tab_on" if on else "second")
		if not on:
			b.add_theme_color_override("font_color", Color(String(r.color)))
		b.custom_minimum_size.y = 42
		b.add_theme_font_size_override("font_size", 15)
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
	var g := GridContainer.new()
	g.name = "AchievementList"
	g.columns = (3 if get_viewport_rect().size.x >= 1700.0 else 2) if _wide else 1
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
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
		var none := UiKit.label(I18n.t("Heç nə tapılmadı"), 17, UiKit.DIM)
		none.name = "NothingFound"
		_body.add_child(none)
		return
	for a in hits.slice(0, shown):
		_list.add_child(card(a, open.has(a.id)))
	if hits.size() > shown:
		var more := UiKit.button(I18n.t("Daha çox göstər") + "  (%d)" % (hits.size() - shown), func():
			shown += PAGE
			_fill_list())
		more.name = "MoreButton"
		more.custom_minimum_size.y = 52
		_body.add_child(more)


## One achievement: medal, name, what to do, the bar and when it opened (a hidden one says nothing until open)
func card(a: Dictionary, open: bool) -> PanelContainer:
	var color := Awards.rarity_color(String(a.rarity))
	var secret: bool = a.get("hidden", false) and not open
	var p := _panel(Color("1e1710") if open else Color("150f0a"), Color(color, 0.85 if open else 0.25), 14)
	p.name = "Ach_" + String(a.id)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	row.add_child(Awards.medal(a, 58, open))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	row.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var nm := UiKit.label(I18n.t("Gizli nailiyyət") if secret else Achievements.text(a.name, I18n.lang), 18, UiKit.TEXT if open else UiKit.DIM, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(nm)
	var rl := UiKit.label(Awards.rarity_name(String(a.rarity)), 13, color)
	rl.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(rl)
	v.add_child(UiKit.label(I18n.t("Açılanda görünəcək") if secret else Achievements.describe(a, I18n.lang), 15, UiKit.DIM))
	if open:
		v.add_child(UiKit.label("✓  " + I18n.t("Açıldı: {date}", {"date": _date(Awards.unlocked_at(String(a.id)))}), 14, Color("8fd18f")))
	elif not secret:
		var pr: Array = Awards.progress_of(a)
		if int(pr[1]) > 1:
			var bh := HBoxContainer.new()
			bh.add_theme_constant_override("separation", 8)
			v.add_child(bh)
			var bar := _bar(pr[0], pr[1], color, 7)
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bh.add_child(bar)
			var num := UiKit.label("%d / %d" % [pr[0], pr[1]], 13, UiKit.DIM)
			num.autowrap_mode = TextServer.AUTOWRAP_OFF
			bh.add_child(num)
	return p
