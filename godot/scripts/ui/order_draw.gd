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
var _list: VBoxContainer
var _btn: Button
var _box: VBoxContainer ## title, hint, drum / rounds, list, button


static func make(s: Dictionary, viewer: String) -> OrderDraw:
	var d := OrderDraw.new()
	d.state = s
	d.me = viewer
	return d


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.BG, 0.97), 0))
	var order: Array = state.get("turnOrder", [])
	var draw: Dictionary = state.get("turnDraw", {})
	for p in state.players:
		drawn[p.id] = int(draw.get(p.id, order.find(p.id) + 1))
	var m := MarginContainer.new()
	for k in ["left", "right"]:
		m.add_theme_constant_override("margin_" + k, 24)
	m.add_theme_constant_override("margin_top", 40)
	m.add_theme_constant_override("margin_bottom", 30)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	_box = v
	var tl := UiKit.title(I18n.t("Sıra püşklə təyin olunur"), 34)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	_hint = UiKit.label(I18n.t("Hər hökmdar 1-dən {n}-ə qədər bir rəqəm çəkir. 1 birinci oynayır.", {"n": state.players.size()}), 19, UiKit.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_hint)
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
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	sc.add_child(_list)
	_btn = UiKit.button(I18n.t("Ötür"), _press, "main")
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
	for p in list:
		var on: bool = cur >= 0 and state.players[cur].id == p.id
		var row := PanelContainer.new()
		var sb := UiKit.box(UiKit.PANEL2 if on else UiKit.PANEL, 14, Color(p.color) if on else (UiKit.GOLD if p.id == me else Color(0, 0, 0, 0)))
		if on:
			sb.set_border_width_all(3)
		row.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		row.add_child(h)
		h.add_child(Home._flag(p.civId, 52))
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		tv.add_child(UiKit.label(I18n.civ_short(p.civId), 21, Color(p.color).lightened(0.35), true))
		tv.add_child(UiKit.label(I18n.t("Sən") if p.id == me else I18n.ruler_name(p), 17, UiKit.DIM))
		var chip := UiKit.label(str(got[p.id]) if got.has(p.id) else "·", 26, UiKit.ON_GOLD if got.has(p.id) else UiKit.DIM, true)
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.custom_minimum_size = Vector2(52, 52)
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.add_theme_stylebox_override("normal", UiKit.disc(UiKit.GOLD if got.has(p.id) else UiKit.PANEL2, 52))
		h.add_child(chip)
		_list.add_child(row)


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
		row.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL2 if r == 0 else UiKit.PANEL, 12, UiKit.GOLD if r == 0 else Color(0, 0, 0, 0)))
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
