class_name Tutorial
extends PanelContainer
## The first game, step by step: a card at the top says what to do; the step moves on BY ITSELF
## when the player does it (the game emits ordered / selected / screen_opened / screen_closed / round_done).
## A step that can't be done yet (no wood for a building, no gold for research, no room for a villager)
## says why and moves on by itself after a few seconds — nobody has to press anything to go on.
## A gold ring pulses on the tile to tap, and the button to press glows. "Ötür" skips a step,
## "✕" ends the lesson. Shown on the first game against the computer and from "Təlim" on the home screen.

const STEPS := [
	{"id": "intro", "manual": true},
	{"id": "king"},
	{"id": "move"},
	{"id": "city"},
	{"id": "build"},
	{"id": "villager"},
	{"id": "research"},
	{"id": "end"},
	{"id": "practice_lumber"},
	{"id": "practice_assign"},
	{"id": "practice_upgrade"},
	{"id": "practice_barracks"},
	{"id": "practice_train"},
	{"id": "outro", "manual": true},
]

var g ## the game screen (game.gd)
var step := 0
var _text: Label ## what to do now
var _hint: Label ## one short line why (dim)
var _count: Label
var _bar: ProgressBar ## how far through the lesson
var _next: Button
var _ring: TileRing
var _glow: Tween
var _glowing: Control
var _auto: SceneTreeTimer ## a step that can't be done moves on by itself
var _research_empty := false


static func make(game) -> Tutorial:
	var t := Tutorial.new()
	t.g = game
	return t


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PANEL2, 0.97), 16, UiKit.GOLD))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = 10
	offset_right = -10
	offset_top = 96
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UiKit.title(I18n.t("Təlim"), 23)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(title)
	_count = UiKit.label("", 16, UiKit.DIM)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(_count)
	var close := UiKit.button("✕", finish)
	close.custom_minimum_size = Vector2(52, 44)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(close)
	_bar = UiKit.thin_bar(STEPS.size(), Color(UiKit.BG, 0.8))
	v.add_child(_bar)
	_text = UiKit.label("", 21, UiKit.TEXT, true)
	v.add_child(_text)
	_hint = UiKit.label("", 17, UiKit.DIM)
	v.add_child(_hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	_next = UiKit.button(I18n.t("Keç"), next_step)
	_next.custom_minimum_size = Vector2(150, 48)
	row.add_child(_next)
	# the gold ring on the tile to tap
	_ring = TileRing.new(true)
	g.add_child(_ring)
	g.ordered.connect(_on_order)
	g.selected.connect(_on_select)
	g.screen_opened.connect(_on_screen)
	g.screen_closed.connect(_on_screen_closed)
	g.round_done.connect(_on_round)
	_show()


func _id() -> String:
	return STEPS[step].id


func _me() -> Dictionary:
	return Rules.player(g.plan, g.ME)


func _capital():
	for c in Rules.cities_of(g.plan, g.ME):
		if c.isCapital:
			return c
	var all := Rules.cities_of(g.plan, g.ME)
	return all[0] if all.size() else null


func _king():
	for id in g.plan.units:
		var u: Dictionary = g.plan.units[id]
		if u.owner == g.ME and u.type == "king":
			return u
	return null


## A free tile of ours next to the capital where something can be built
func _build_spot():
	var cap = _capital()
	if cap == null:
		return null
	var best = null
	for t in g.plan.tiles:
		if t.get("owner") != g.ME or t.get("cityId") or t.get("building") != null:
			continue
		if Rules.idist(t.x, t.y, cap.x, cap.y) > 1:
			continue
		var can := Rules.buildable_here(g.plan, _me(), t).filter(func(b): return b != "road")
		if can.is_empty():
			continue
		if best == null or (t.get("resource") != null and best.get("resource") == null):
			best = t
	return best




## Find an owned tile that supports a specific real in-game action
func _practice_tile(building: String, mode: String = "build"):
	for t in g.plan.tiles:
		if t.get("owner") != g.ME or t.get("cityId") != null:
			continue
		var b = t.get("building")
		if mode == "build":
			if b != null:
				continue
			if building in Rules.buildable_here(g.plan, _me(), t) and Rules.can_afford(_me().resources, Rules.building_cost(_me(), building)):
				return t
		elif mode == "assign":
			if b != null and b.get("type") == building and not b.get("worked", false) and Rules.free_villagers(g.plan, g.ME) > 0:
				return t
		elif mode == "upgrade":
			if b != null and b.get("type") == building and int(b.get("level", 1)) < Rules.max_level():
				var blocker = Rules.upgrade_blocker_info(_me(), t)
				if blocker == null and Rules.can_afford(_me().resources, Rules.upgrade_cost(_me(), t)):
					return t
	return null


func _practice_barracks_tile():
	var cap = _capital()
	if cap == null:
		return null
	var t = Rules.tile_at(g.plan, cap.x, cap.y)
	if t == null:
		return null
	if t.get("building") != null:
		return null
	if "barracks" in Rules.buildable_here(g.plan, _me(), t) and Rules.can_afford(_me().resources, Rules.building_cost(_me(), "barracks")):
		return t
	return null


## What to do (bold), then one short line why (dim)
func _say(todo: String, why := "") -> void:
	_text.text = todo
	_text.add_theme_color_override("font_color", UiKit.TEXT)
	_hint.text = why
	_hint.visible = why != ""


## The step can't be done now: say why and go on by itself
func _skip_soon(why: String) -> void:
	_say(why, I18n.t("Bu addımı sonra edəcəksən — təlim özü davam edir…"))
	_text.add_theme_color_override("font_color", UiKit.GOLD)
	var at := step
	_auto = get_tree().create_timer(4.0)
	_auto.timeout.connect(func(): if is_inside_tree() and step == at: next_step())


func _can_build() -> bool:
	var spot = _build_spot()
	if spot == null:
		return false
	for b in Rules.buildable_here(g.plan, _me(), spot):
		if b != "road" and Rules.can_afford(_me().resources, Rules.building_cost(_me(), b)):
			return true
	return false


func _can_villager() -> bool:
	return Rules.can_train_villager(g.plan, g.ME) and Rules.can_afford(_me().resources, Data.units.villagerCost)


func _can_research() -> bool:
	var me := _me()
	var n := Rules.cities_of(g.plan, g.ME).size()
	for id in Rules.available_techs(me, g.plan.get("diplomacyMode", "")):
		if Data.all_techs.has(id) and me.resources.gold >= Data.tech_cost(Data.all_techs[id], n, me.civId, me.techs, g.plan.get("diplomacyMode", "")):
			return true
	return false


func _show() -> void:
	Net.track("tutorial_step", {"step": _id(), "n": step})
	_count.text = I18n.t("Addım {n} / {all}", {"n": step + 1, "all": STEPS.size()})
	_bar.value = step + 1
	var manual: bool = STEPS[step].get("manual", false)
	_next.text = I18n.t("Davam") if manual else I18n.t("Ötür")
	_next.visible = true
	if _id() == "outro":
		_next.text = I18n.t("Başlayaq!")
	_ring.visible = false
	_research_empty = false
	_stop_glow()
	var ruler := I18n.ruler_name(_me())
	match _id():
		"intro":
			var cap = _capital()
			_say(I18n.t("Xoş gəldin, {ruler}! Bu, sənin paytaxtındır. Məqsəd: şəhərləri böyütmək, torpaq tutmaq və qalib gəlmək.", {"ruler": ruler}), I18n.t("Hər addımda nə etməli olduğun yazılacaq. Onu edəndə təlim özü növbəti addıma keçir."))
			if cap != null:
				_point(Vector2i(cap.x, cap.y))
		"king":
			var k = _king()
			_say(I18n.t("Qızıl halqadakı hökmdarına toxun."), I18n.t("Əsgərləri və hökmdarı toxunaraq seçirsən."))
			if k != null:
				_point(Vector2i(k.x, k.y))
		"move":
			_say(I18n.t("İşıqlanan xanalardan birinə toxun — hökmdar ora gedəcək."), I18n.t("Səhv etsən, \"↶\" ilə geri ala bilərsən."))
		"city":
			var cap = _capital()
			_say(I18n.t("Qızıl halqadakı paytaxtına toxun."), I18n.t("Şəhər kəndli və əsgər hazırlayır, yanında bina tikilir."))
			if cap != null:
				_point(Vector2i(cap.x, cap.y))
		"build":
			if not _can_build():
				_skip_soon(I18n.t("Bina tikmək üçün indi resurs çatmır."))
				return
			var spot = _build_spot()
			_say(I18n.t("Qızıl halqadakı xanaya toxun və aşağıda bir bina seç."), I18n.t("Tarla və meyvə bağı ət, odunçu daxması taxta, daş ocağı daş verir. Hər yeni bina şəhərin inkişafını artırır."))
			if spot != null:
				_point(Vector2i(spot.x, spot.y))
		"villager":
			if not _can_villager():
				_skip_soon(I18n.t("Kəndli üçün indi yer və ya ət çatmır."))
				return
			var cap = _capital()
			_say(I18n.t("Paytaxtına toxun və \"Kəndli\" düyməsinə bas."), I18n.t("Bina kəndlisiz işləmir; kəndli boş binaya özü gedir."))
			if cap != null:
				_point(Vector2i(cap.x, cap.y))
		"research":
			if not _can_research():
				_skip_soon(I18n.t("Araşdırma üçün hələ qızıl çatmır. \"Araşdırma\" düyməsi aşağıdadır — qızıl yığılanda ora bax."))
				_glow_button(g._btn_tech)
				return
			_say(I18n.t("Parlayan \"Araşdırma\" düyməsinə bas və bir araşdırma seç."), I18n.t("Araşdırmalar qızılla açılır: yeni binalar, əsgərlər, güclər verir."))
			_glow_button(g._btn_tech)
		"end":
			_say(I18n.t("Parlayan \"Turu bitir\" düyməsinə bas."), I18n.t("Tur sıra ilə oynanır: solda kimin birinci olduğunu görürsən. Hər tur sıra dəyişir."))
			_glow_button(g._btn_end)
		"practice_lumber":
			var lumber = _practice_tile("lumber")
			if lumber == null:
				_skip_soon(I18n.t("Odunçu daxması tikmək üçün boş meşə xanası və ya taxta çatmır."))
				return
			_say(I18n.t("TƏCRÜBƏ 1/5 — Odunçu daxması tik"), I18n.t("Qızıl halqalı xanaya toxun və «Odunçu daxması» seç. Tikinti əmrini verəndə bu addım bitir."))
			_point(Vector2i(lumber.x, lumber.y))
		"practice_assign":
			var workplace = _practice_tile("lumber", "assign")
			if workplace == null:
				_skip_soon(I18n.t("Kəndlisi olmayan odunçu daxması və ya boş kəndli yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 2/5 — Kəndlini odunçu daxmasına göndər"), I18n.t("Odunçu daxmasına toxun və «Kəndli göndər» düyməsinə bas."))
			_point(Vector2i(workplace.x, workplace.y))
		"practice_upgrade":
			var workplace = _practice_tile("lumber", "upgrade")
			if workplace == null:
				_skip_soon(I18n.t("Yüksəldilə bilən odunçu daxması yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 3/5 — Odunçu daxmasını yüksəlt"), I18n.t("Odunçu daxmasına toxun və «Yüksəlt» düyməsinə bas."))
			_point(Vector2i(workplace.x, workplace.y))
		"practice_barracks":
			var barracks_tile = _practice_barracks_tile()
			if barracks_tile == null:
				_skip_soon(I18n.t("Paytaxtda qışla tikmək üçün uyğun xana və resurs yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 4/5 — Qışla tik"), I18n.t("Paytaxtın yanındakı qızıl halqalı xanaya toxun və «Qışla» seç."))
			_point(Vector2i(barracks_tile.x, barracks_tile.y))
		"practice_train":
			var cap = _capital()
			if cap == null or Rules.trainable_units(g.plan, _me(), cap).is_empty():
				_skip_soon(I18n.t("İndi hazırlana bilən əsgər yoxdur. Qışla, resurs və ya lazım olan araşdırma çatmır."))
				return
			_say(I18n.t("TƏCRÜBƏ 5/5 — Əsgər hazırla"), I18n.t("Paytaxta toxun və açıq olan əsgərlərdən birini hazırla."))
			_point(Vector2i(cap.x, cap.y))
		"outro":
			_say(I18n.t("Təlim tamamlandı"), I18n.t("Afərin! Hər tur resurs gəlir (yuxarıda görünür). Əsgər hazırlamaq üçün şəhər torpağında Qışla tik. Qışlanı 2-ci səviyyəyə qaldırmaq üçün Dəmirçilik və Atçılıq, 3-cü səviyyəyə qaldırmaq üçün Oxçuluq və Mühasirə araşdırmaları lazımdır. Şəhərlər böyüdükcə daha çox kəndli və əsgər yeri verir. Kəndləri tut, yol çək, qonşularla danış. Uğurlar!"))


func _point(c: Vector2i) -> void:
	_ring.visible = true
	_ring.position = g.map.to_px(c)
	g.rig.focus_on(g.map.to_px(c))


func _glow_button(b: Control) -> void:
	if b == null:
		return
	_glowing = b
	_glow = create_tween().set_loops()
	_glow.tween_property(b, "modulate", Color(1.5, 1.35, 0.8), 0.45)
	_glow.tween_property(b, "modulate", Color.WHITE, 0.45)


func _stop_glow() -> void:
	if _glow != null:
		_glow.kill()
		_glow = null
	if _glowing != null and is_instance_valid(_glowing):
		_glowing.modulate = Color.WHITE
	_glowing = null


func next_step() -> void:
	if step + 1 >= STEPS.size():
		finish()
		return
	step += 1
	_show()


func finish() -> void:
	# done = the last step was reached; otherwise "✕" closed the lesson at this step
	Net.track("tutorial_end", {"step": _id(), "n": step, "done": 1 if step >= STEPS.size() - 1 else 0})
	_stop_glow()
	if is_instance_valid(_ring):
		_ring.queue_free()
	App.seen_once("tutorial_done")
	queue_free()


func _on_order(o: Dictionary) -> void:
	match _id():
		"move":
			if o.kind == "move":
				next_step()
		"build":
			if o.kind == "build":
				next_step()
		"villager":
			if o.kind == "trainVillager" or o.kind == "train":
				next_step()
		"practice_lumber":
			if o.kind == "build" and o.get("building") == "lumber":
				next_step()
		"practice_assign":
			if o.kind == "assign" and o.get("on", false):
				next_step()
		"practice_upgrade":
			if o.kind == "upgrade":
				next_step()
		"practice_barracks":
			if o.kind == "build" and o.get("building") == "barracks":
				next_step()
		"practice_train":
			if o.kind == "train":
				next_step()
		"research":
			if o.kind == "research":
				next_step()
				g.close_screen()


func _on_select(c: Vector2i) -> void:
	match _id():
		"king":
			var u = Rules.unit_at(g.plan, c.x, c.y)
			if u != null and u.owner == g.ME and u.type == "king":
				next_step()
		"city":
			var city = Rules.city_at(g.plan, c.x, c.y)
			if city != null and city.get("owner") == g.ME:
				next_step()


func _on_screen(kind: String) -> void:
	if _id() == "research" and kind == "research":
		_stop_glow()
		# nothing affordable: let them go on
		var me := _me()
		var any := false
		var n := Rules.cities_of(g.plan, g.ME).size()
		for id in Rules.available_techs(me, g.plan.get("diplomacyMode", "")):
			if Data.all_techs.has(id) and me.resources.gold >= Data.tech_cost(Data.all_techs[id], n, me.civId, me.techs, g.plan.get("diplomacyMode", "")):
				any = true
		if not any:
			_research_empty = true
			_say(I18n.t("Hələ qızıl çatmır — bir neçə turdan sonra qayıt. Pəncərəni bağla, təlim özü davam edəcək."))
			_text.add_theme_color_override("font_color", UiKit.GOLD)


func _on_screen_closed(kind: String) -> void:
	# looked at the research tree: good enough to go on, bought something or not
	if _id() == "research" and kind == "research":
		next_step()


func _on_round() -> void:
	if _id() == "end":
		next_step()
