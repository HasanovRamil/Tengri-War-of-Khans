class_name OrderDraw
extends PanelContainer
## Shown once when a game starts: who plays first is drawn by lot. A number drum in the middle
## spins through 1…N for each ruler in turn and stops on the number they drew (state.turnDraw);
## the number is marked next to them. At the end the list lines up by number and the screen explains
## how the order turns: this is the starting round, then A-B-C → B-C-A → C-A-B.
## "Ötür" skips straight to the result, "Oyuna başla" closes it.

signal done

var state: Dictionary
var me := "" ## "" on one phone: nobody is "you"
var drawn := {} ## pid -> number
var got := {} ## numbers shown so far
var cur := -1 ## index of the ruler drawing now
var finished := false
var _skip := false
var _drum: Label
var _drum_box: PanelContainer
var _who: Label
var _hint: Label
var _list: GridContainer
var _btn: Button
var _box: VBoxContainer ## title, hint, drum / rounds, list, button


static func make(s: Dictionary, viewer: String) -> OrderDraw:
	var d := OrderDraw.new()
	d.state = s
	d.me = viewer
	return d


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UiKit.box(Color("1d140c"), 0))
	# the inside of the yurt (mock-up 21), dimmed a little so the cards stand out
	var wide := get_viewport_rect().size.x > get_viewport_rect().size.y
	var back := TextureRect.new()
	back.texture = UiKit.art("lp_bg_pc" if wide else "lp_bg")
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	back.modulate = Color(0.62, 0.58, 0.54)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var order: Array = state.get("turnOrder", [])
	var draw: Dictionary = state.get("turnDraw", {})
	for p in state.players:
		drawn[p.id] = int(draw.get(p.id, order.find(p.id) + 1))
	var m := MarginContainer.new()
	# wide screens: one column of at most 1000 px in the middle
	var side := 24 if not wide else maxi(24, int((get_viewport_rect().size.x - 1000.0) / 2.0))
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, side)
	m.add_theme_constant_override("margin_top", 40)
	m.add_theme_constant_override("margin_bottom", 30)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	_box = v
	# the carved title board: the title and, under it, what is going on
	var board := PanelContainer.new()
	board.add_theme_stylebox_override("panel", Yurt.small_box("yt_panel_s", 43, 0.6, Vector4(22, 14, 22, 14)))
	v.add_child(board)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	board.add_child(bv)
	var tl := Yurt.outlined(I18n.upper(I18n.t("Sıra püşklə təyin olunur")), 30, Yurt.LABEL_GOLD, 640.0)
	tl.custom_minimum_size.y = 40
	bv.add_child(tl)
	_hint = UiKit.label(I18n.t("Hər hökmdar 1-dən {n}-ə qədər bir rəqəm çəkir. 1 birinci oynayır.", {"n": state.players.size()}), 18, Yurt.SOFT)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_hint)
	_who = UiKit.label(" ", 22, UiKit.TEXT, true)
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_who)
	_drum_box = PanelContainer.new()
	_drum_box.custom_minimum_size = Vector2(150, 150)
	_drum_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_drum_box.pivot_offset = Vector2(75, 75)
	v.add_child(_drum_box)
	_drum = UiKit.title("?", 88)
	_drum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drum.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_drum.autowrap_mode = TextServer.AUTOWRAP_OFF
	_drum_box.add_child(_drum)
	_drum_color(UiKit.GOLD)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	# the rulers as cards, two to four in a row (mock-up 21)
	var n: int = state.players.size()
	var cols := 2 if n <= 4 else (3 if n <= 9 else 4)
	if wide:
		cols = mini(n, 4 if n <= 8 else 6)
	_list = GridContainer.new()
	_list.columns = cols
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 10)
	_list.add_theme_constant_override("v_separation", 10)
	sc.add_child(_list)
	_btn = Yurt.gold_button(I18n.t("Ötür"), _press, true, 64.0)
	v.add_child(_btn)
	_rows()
	_run()


func _drum_color(c: Color) -> void:
	var sb := UiKit.disc(UiKit.PANEL, 150, c)
	sb.set_border_width_all(5)
	_drum_box.add_theme_stylebox_override("panel", sb)


## The rows: while drawing in seat order, at the end lined up by number
func _rows() -> void:
	UiKit.clear(_list)
	var list: Array = state.players.duplicate()
	if finished:
		list.sort_custom(func(a, b): return drawn[a.id] < drawn[b.id])
	var cols := _list.columns
	var face := 92.0 if cols <= 2 else (70.0 if cols == 3 else 54.0)
	if get_viewport_rect().size.x > get_viewport_rect().size.y:
		face = 88.0 if cols <= 4 else 64.0
	for p in list:
		var on: bool = cur >= 0 and state.players[cur].id == p.id
		var mine: bool = p.id == me
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", Yurt.small_box("yt_panel_s", 43, 0.45 if cols <= 3 else 0.36, Vector4(10, 10, 10, 10)))
		if on or mine:
			# the ruler drawing now in their colour, you in gold
			var edge: Color = Color(p.color).lightened(0.2) if on else Yurt.LABEL_GOLD
			card.draw.connect(func(): card.draw_rect(Rect2(Vector2(3, 3), card.size - Vector2(6, 6)), edge, false, 3.0))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(cv)
		var top := HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override("separation", 6)
		cv.add_child(top)
		top.add_child(Screens.ruler_face(p, face))
		var fl := Home._flag(p.civId, roundi(face * 0.3))
		fl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(fl)
		var nm := Yurt.outlined(I18n.upper(I18n.t("Sən") if mine else I18n.ruler_name(p)), 17 if cols <= 2 else 14, Yurt.CREAM, face * 1.9, 2)
		nm.custom_minimum_size.y = nm.size.y
		cv.add_child(nm)
		var civ := UiKit.label("(" + I18n.civ_short(p.civId) + ")", 13, Yurt.SOFT, true)
		civ.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		civ.autowrap_mode = TextServer.AUTOWRAP_OFF
		civ.clip_text = true
		cv.add_child(civ)
		# the number drawn on a small plate: "·" until it is drawn
		var plate := PanelContainer.new()
		plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		plate.add_theme_stylebox_override("panel", Yurt.small_box("yt_plate", 17, 0.8, Vector4(14, 2, 14, 4)))
		cv.add_child(plate)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", -6)
		plate.add_child(pv)
		var num := Yurt.outlined(str(got[p.id]) if got.has(p.id) else "·", 26 if cols <= 2 else 20, Yurt.LABEL_GOLD if got.has(p.id) else Yurt.SOFT, 80.0)
		num.name = "Number"
		num.custom_minimum_size.y = num.size.y
		pv.add_child(num)
		var word := UiKit.label(I18n.upper(I18n.t("növbə")), 11, Yurt.SOFT, true)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.autowrap_mode = TextServer.AUTOWRAP_OFF
		pv.add_child(word)
		_list.add_child(card)


func _wait(sec: float) -> bool:
	await get_tree().create_timer(sec).timeout
	return _skip or not is_inside_tree()


## The draw: each ruler in seat order; the numbers flick past, slow down, stop on theirs
func _run() -> void:
	var n: int = state.players.size()
	var per: float = clampf(6.0 / maxf(1, n), 0.42, 1.1)
	var taken := {}
	if await _wait(0.35):
		return
	for k in n:
		var p: Dictionary = state.players[k]
		cur = k
		_who.text = I18n.t("{name} çəkir…", {"name": I18n.civ_short(p.civId)})
		_drum_color(Color(p.color))
		_rows()
		var free := []
		for x in range(1, n + 1):
			if not taken.has(x):
				free.append(x)
		var gap := 0.045
		var spent := 0.0
		while spent + gap < per * 0.7:
			spent += gap
			_drum.text = str(free[randi() % free.size()] if free.size() > 1 else drawn[p.id])
			if await _wait(gap):
				return
			gap *= 1.16
		_drum.text = str(drawn[p.id])
		got[p.id] = drawn[p.id]
		taken[drawn[p.id]] = true
		var tw := create_tween()
		_drum_box.scale = Vector2(1.18, 1.18)
		tw.tween_property(_drum_box, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		_rows()
		if await _wait(per * 0.35):
			return
	_finish()


func _finish() -> void:
	if finished:
		return
	finished = true
	cur = -1
	got = drawn.duplicate()
	_drum.text = "✓"
	_drum_color(UiKit.GOLD)
	_who.text = I18n.t("Püşk bitdi")
	_hint.text = I18n.t("Bu, sizin başlanğıc turunuzdur. Bundan sonra hər tur sıra dəyişir: birinci olan axıra keçir.")
	_drum_box.visible = false
	var rb := rounds_box(state, int(state.get("round", 1)), 3)
	_box.add_child(rb)
	_box.move_child(rb, _drum_box.get_index())
	var how := UiKit.label(I18n.t("Hərəkət, hücum və zəbt bu sıra ilə baş verir. Hücum əsgərə yox, xanaya edilir: sıran çatanda orada hansı düşmən varsa, o vurulur."), 18, UiKit.DIM)
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(how)
	_box.move_child(how, rb.get_index() + 1)
	_btn.text = I18n.t("Oyuna başla")
	_rows()


## The order of `count` rounds from `from_round` on, one row of flags for each: 1-ci A-B-C, 2-ci B-C-A…
static func rounds_box(s: Dictionary, from_round: int, count: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	for r in count:
		var at := s.duplicate()
		at.round = from_round + r
		var row := PanelContainer.new()
		var rb := Yurt.small_box("yt_plate", 17, 0.8, Vector4(12, 6, 12, 6))
		if r > 0:
			rb.modulate_color = Color(0.8, 0.78, 0.76)
		row.add_theme_stylebox_override("panel", rb)
		v.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		row.add_child(h)
		var name := UiKit.label(I18n.t("Tur {n}", {"n": from_round + r}), 17, UiKit.GOLD if r == 0 else UiKit.DIM, true)
		name.custom_minimum_size.x = 76
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(name)
		var order := TurnOrder.turn_order(at)
		var size := clampi(int(300.0 / maxf(1, order.size())) - 14, 18, 36)
		for i in order.size():
			if i > 0:
				var to := UiKit.label("›", 17, UiKit.DIM)
				to.autowrap_mode = TextServer.AUTOWRAP_OFF
				to.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				h.add_child(to)
			h.add_child(Home._flag(order[i].civId, size))
	return v


func _press() -> void:
	if not finished:
		_skip = true
		_finish()
		return
	done.emit()
	queue_free()
