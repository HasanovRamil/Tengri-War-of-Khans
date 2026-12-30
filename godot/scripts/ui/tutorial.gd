class_name Tutorial
extends PanelContainer
## The first game, step by step: a card at the top says what to do; the step moves on BY ITSELF
## when the player does it (the game emits ordered / selected / screen_opened / screen_closed / round_done).
## A step that can't be done yet (no wood for a building, no gold for research, no room for a villager)
## says why and moves on by itself after a few seconds — nobody has to press anything to go on.
## A gold ring pulses on the tile to tap, and the button to press glows. "Ötür" skips a step,
## "✕" ends the lesson. Shown on the first game against the computer and from "Təlim" on the home screen.
## The three fight steps (take a village, strike an enemy soldier, take a weak enemy town): in the lesson's own
## game the board is set up for them close by (a ready soldier, a weak enemy, a small enemy town) and the
## computer leaves those alone; in the first ordinary game a fight step shows only when its target is near,
## otherwise it is passed over at once.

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
	{"id": "fight_village"},
	{"id": "fight_attack"},
	{"id": "fight_city"},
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
const FIGHTS := ["fight_village", "fight_attack", "fight_city"]
const NEAR := 4 ## the first ordinary game: a fight step shows only when its target is this close to my soldier
var _fighter := "" ## my soldier for the fight steps
var _target := Vector2i(-1, -1) ## the village / town to take
var _foe := "" ## the enemy soldier to strike
var _sent := false ## this round's capture or strike is ordered: now "Turu bitir"
var _taken := 0 ## the village and the town taken (the last card says so only when both were)


static func make(game) -> Tutorial:
	var t := Tutorial.new()
	t.g = game
	return t


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 0, UiKit.Tg.GOLD))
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
				if not Data.has_tech(_me().techs, _me().civId, "forestry"):
					_skip_soon(I18n.t("Odunçu daxması üçün əvvəl «{t}» araşdırması lazımdır.", {"t": I18n.tech_name("forestry")}))
				else:
					_skip_soon(I18n.t("Odunçu daxması tikmək üçün boş meşə xanası və ya yemək çatmır."))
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
		"fight_village", "fight_attack", "fight_city":
			if g.busy:
				_say(I18n.t("Rəqiblər düşünür…"))
				return # the round is being played: set up when it is over (_on_round)
			if not _setup_fight():
				_skip_fight()
				return
			_render_fight()
		"outro":
			if _taken >= 2:
				_say(I18n.t("Təlim tamamlandı!"), I18n.t("Afərin! Bina tikdin, kəndli və əsgər hazırladın, kənd və düşmən şəhəri tutdun. Bu oyunu davam etdirə bilərsən. Ana ekranda «Yeni oyun» ilə kompüterə qarşı öz oyununu qur, «Onlayn oyun» ilə dostunla oyna."))
			else:
				_say(I18n.t("Təlim tamamlandı!"), I18n.t("Afərin! Bina tikdin, kəndli və əsgər hazırladın. Bu oyunu davam etdirə bilərsən. Ana ekranda «Yeni oyun» ilə kompüterə qarşı öz oyununu qur, «Onlayn oyun» ilə dostunla oyna."))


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
	_target = Vector2i(-1, -1)
	_foe = ""
	_sent = false
	_show()


func finish() -> void:
	g.tutorial_guard = {}
	# done = the last step was reached; otherwise "✕" closed the lesson at this step
	Net.track("tutorial_end", {"step": _id(), "n": step, "done": 1 if step >= STEPS.size() - 1 else 0})
	_stop_glow()
	if is_instance_valid(_ring):
		_ring.queue_free()
	App.seen_once("tutorial_done")
	if step >= STEPS.size() - 1:
		App.seen_once("tutorial_full")
	queue_free()


func _on_order(o: Dictionary) -> void:
	if _id() in FIGHTS and _ready_fight():
		if (o.kind == "capture" and str(o.get("unitId")) == _fighter) or (o.kind == "attack" and str(o.get("targetId")) == _foe and _foe != ""):
			_sent = true
		_render_fight()
		return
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
	if _id() in FIGHTS and _ready_fight():
		_render_fight()
		return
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
	elif _id() in FIGHTS:
		if not _ready_fight():
			_show() # it began while the round was played: set it up now
			return
		_sent = false
		match _id():
			"fight_village", "fight_city":
				var c = Rules.city_at(g.state, _target.x, _target.y)
				if c != null and c.get("owner") == g.ME:
					_taken += 1
					next_step()
					return
			"fight_attack":
				if not g.state.units.has(_foe):
					next_step()
					return
		_render_fight()


# ---------- the fight steps ----------


func _ready_fight() -> bool:
	return _fighter != "" and (_foe != "" if _id() == "fight_attack" else _target.x >= 0)


## Pick (or, in the lesson's own game, set up) what this fight step is about. False: it can't be done here.
func _setup_fight() -> bool:
	if _ready_fight():
		return true
	match _id():
		"fight_village":
			return _setup_village()
		"fight_attack":
			return _setup_foe()
		"fight_city":
			return _setup_town()
	return false


func _skip_fight() -> void:
	if g.tutorial_game:
		var why := {
			"fight_village": I18n.t("Yaxında tutulacaq kənd yoxdur."),
			"fight_attack": I18n.t("Düşmən əsgəri artıq yoxdur."),
			"fight_city": I18n.t("Yaxında tutulacaq düşmən şəhəri yoxdur."),
		}
		_skip_soon(why[_id()])
		return
	# the first ordinary game: nothing near to fight for, so no waiting; go on at once
	_text.text = ""
	_hint.visible = false
	var at := step
	(func(): if is_inside_tree() and step == at: next_step()).call_deferred()


## My soldier that fights: the one set up / picked, or (first ordinary game) my soldier nearest to the target
func _soldier():
	var u = g.plan.units.get(_fighter)
	return u if u != null and u.owner == g.ME else null


func _is_soldier(u: Dictionary) -> bool:
	return u.owner == g.ME and not (u.type in ["king", "commander", "militia"]) and not Rules.is_naval(u.type)


func _enemy_id() -> String:
	for p in g.plan.players:
		if p.alive and p.id != g.ME and Diplomacy.hostile(g.plan, g.ME, p.id):
			return p.id
	return ""


func _free_village_near(c: Vector2i, r: int, not_at := Vector2i(-1, -1)):
	var best = null
	var bd := 999
	for id in g.plan.cities:
		var v: Dictionary = g.plan.cities[id]
		if v.get("owner") != null or Vector2i(v.x, v.y) == not_at or Rules.unit_at(g.plan, v.x, v.y) != null:
			continue
		var d := Rules.idist(v.x, v.y, c.x, c.y)
		if d <= r and d < bd:
			best = v
			bd = d
	return best


## A free land tile next to c (no town, no one standing there), the one nearest to "toward"
func _free_next_to(c: Vector2i, toward: Vector2i):
	var best = null
	var bd := 999.0
	for t in Rules.neighbors(g.plan, c.x, c.y):
		if not Rules.is_land(t) or t.terrain == "mountain" or t.get("cityId"):
			continue
		if Rules.unit_at(g.plan, t.x, t.y) != null or Rules.unit_at(g.state, t.x, t.y) != null:
			continue
		var d := Rules.dist(t.x, t.y, toward.x, toward.y)
		if d < bd:
			best = t
			bd = d
	return best


static func _new_unit(s: Dictionary, id: String, owner: String, type: String, x: int, y: int, hp := -1) -> Dictionary:
	var u := {"id": id, "owner": owner, "type": type, "x": x, "y": y, "hp": 0, "startX": x, "startY": y, "moved": false, "attacked": false, "fresh": false}
	u.hp = hp if hp > 0 else int(Rules.unit_stats(s, u).hp)
	return u


## The clouds lift over the lesson's target and around it, so the gold ring is not on a cloud
static func _reveal(s: Dictionary, pid: String, c: Vector2i) -> void:
	Rules.update_explored(s, pid)
	var p := Rules.player(s, pid)
	var w: int = s.width
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var x := c.x + dx
			var y := c.y + dy
			if x >= 0 and y >= 0 and x < w and y < int(s.height):
				p.explored[y * w + x] = 1


func _guard(unit_id: String, tile: Vector2i, city_id := "") -> void:
	var gd: Dictionary = g.tutorial_guard
	if gd.is_empty():
		gd.merge({"me": g.ME, "units": [], "tiles": [], "cities": []})
	if unit_id != "":
		gd.units.append(unit_id)
	gd.tiles.append("%d,%d" % [tile.x, tile.y])
	if city_id != "":
		gd.cities.append(city_id)
	g.tutorial_guard = gd


func _setup_village() -> bool:
	if g.tutorial_game:
		# the lesson: a ready rider next to the capital, on the side of the nearest free village
		var cap = _capital()
		if cap == null:
			return false
		var v = _free_village_near(Vector2i(cap.x, cap.y), 5)
		if v == null:
			return false
		var spot = _free_next_to(Vector2i(cap.x, cap.y), Vector2i(v.x, v.y))
		if spot == null:
			return false
		var me: String = g.ME
		var at := Vector2i(v.x, v.y)
		g.patch_state(func(s):
			s.units["tut1"] = _new_unit(s, "tut1", me, "rider", spot.x, spot.y)
			_reveal(s, me, at))
		_fighter = "tut1"
		_target = Vector2i(v.x, v.y)
		_guard(_fighter, _target)
		_guard("", Vector2i(spot.x, spot.y))
		return true
	# the first ordinary game: only when one of my soldiers has a free village near
	var bd := 999
	for id in g.plan.units:
		var u: Dictionary = g.plan.units[id]
		if not _is_soldier(u):
			continue
		var v = _free_village_near(Vector2i(u.x, u.y), NEAR)
		if v == null:
			continue
		var d := Rules.idist(u.x, u.y, v.x, v.y)
		if d < bd:
			bd = d
			_fighter = u.id
			_target = Vector2i(v.x, v.y)
	return _fighter != ""


func _setup_foe() -> bool:
	var f = _soldier()
	if f == null:
		# the first ordinary game may come here without the village step: any soldier of mine
		for id in g.plan.units:
			if _is_soldier(g.plan.units[id]):
				_fighter = id
				f = g.plan.units[id]
				break
	if f == null:
		return false
	if g.tutorial_game:
		# the lesson: a weak enemy foot soldier right next to my rider (one blow takes it down)
		var foe_owner := _enemy_id()
		var spot = _free_next_to(Vector2i(f.x, f.y), Vector2i(f.x, f.y + 1))
		if foe_owner == "" or spot == null:
			return false
		g.patch_state(func(s): s.units["tut2"] = _new_unit(s, "tut2", foe_owner, "warrior", spot.x, spot.y, 1))
		_foe = "tut2"
		_guard(_foe, Vector2i(spot.x, spot.y))
		return true
	# the first ordinary game: a seen enemy soldier close by that my soldier beats without dying
	for id in g.plan.units:
		var e: Dictionary = g.plan.units[id]
		if e.owner == g.ME or not Diplomacy.hostile(g.plan, g.ME, e.owner) or e.type == "king" or not g.sees(Vector2i(e.x, e.y)):
			continue
		if Rules.idist(e.x, e.y, f.x, f.y) > 2:
			continue
		var pc: Dictionary = Rules.preview_combat(g.plan, f, e)
		if not pc.get("attackerDied", false):
			_foe = e.id
			return true
	return false


func _setup_town() -> bool:
	var f = _soldier()
	if f == null:
		return false
	if g.tutorial_game:
		# the lesson: the nearest free village becomes a small enemy town with no one inside
		var foe_owner := _enemy_id()
		var v = _free_village_near(Vector2i(f.x, f.y), 6, Vector2i(f.x, f.y))
		if foe_owner == "" or v == null:
			return false
		var vid: String = v.id
		var me: String = g.ME
		g.patch_state(func(s):
			var c: Dictionary = s.cities[vid]
			var p := Rules.player(s, foe_owner)
			var used := {}
			for id in s.cities:
				used[s.cities[id].name] = true
			for n in Data.civs[p.civId].cityNames:
				if not used.has(n):
					c.name = n
					break
			Rules.set_city_owner(s, c, foe_owner)
			_reveal(s, me, Vector2i(c.x, c.y)))
		_target = Vector2i(v.x, v.y)
		_guard("", _target, vid)
		return true
	# the first ordinary game: an enemy town close by with no one inside
	for id in g.plan.cities:
		var c: Dictionary = g.plan.cities[id]
		if c.get("owner") == null or c.owner == g.ME or not Diplomacy.hostile(g.plan, g.ME, c.owner):
			continue
		if Rules.idist(c.x, c.y, f.x, f.y) > NEAR or Rules.unit_at(g.plan, c.x, c.y) != null or not g.sees(Vector2i(c.x, c.y)):
			continue
		_target = Vector2i(c.x, c.y)
		return true
	return false


## The card for the fight step as things stand now (called again after each tap, order and round)
func _render_fight() -> void:
	_ring.visible = false
	_stop_glow()
	var f = _soldier()
	if f == null:
		_skip_fight()
		return
	var pick: bool = g.selected_id != _fighter
	match _id():
		"fight_attack":
			if _sent:
				_say(I18n.t("Parlayan \"Turu bitir\" düyməsinə bas."))
				_glow_button(g._btn_end)
				return
			var e = g.plan.units.get(_foe)
			if e == null:
				_say(I18n.t("Parlayan \"Turu bitir\" düyməsinə bas."))
				_glow_button(g._btn_end)
				return
			_say(I18n.t("Döyüş 2/3, Düşmən əsgərini vur") + "\n" + I18n.t("Əsgərini seç, sonra qızıl halqadakı düşmən əsgərinə toxun."),
				I18n.t("Hücumdan əvvəl neçə zərər vuracağın və alacağın yazılır. Bu düşmən zəifdir."))
			_point(Vector2i(f.x, f.y) if pick else Vector2i(e.x, e.y))
		"fight_village", "fight_city":
			var town: bool = _id() == "fight_city"
			var head := I18n.t("Döyüş 3/3, Zəif düşmən şəhərini tut") if town else I18n.t("Döyüş 1/3, Kəndi tut")
			if _sent:
				_say(I18n.t("Afərin! «Turu bitir» bas, şəhər tur bitəndə sənin olacaq.") if town else I18n.t("Afərin! «Turu bitir» bas, kənd tur bitəndə sənin olacaq."))
				_glow_button(g._btn_end)
				return
			var su = g.state.units.get(_fighter)
			var stayed: bool = su != null and su.x == _target.x and su.y == _target.y and not su.get("fresh", false)
			if stayed and f.x == _target.x and f.y == _target.y:
				_say(head + "\n" + (I18n.t("Əsgərinə toxun və «Şəhəri tut» düyməsinə bas.") if town else I18n.t("Əsgərinə toxun və «Kəndi tut» düyməsinə bas.")))
				_point(_target)
			elif f.x == _target.x and f.y == _target.y:
				_say(head + "\n" + (I18n.t("Əsgər şəhərdədir. İndi «Turu bitir» bas: bir tur orada dayanmalıdır.") if town else I18n.t("Əsgər kənddədir. İndi «Turu bitir» bas: bir tur orada dayanmalıdır.")))
				_glow_button(g._btn_end)
			else:
				if town:
					_say(head + "\n" + I18n.t("Əsgərini qızıl halqadakı düşmən şəhərinə apar."), I18n.t("Şəhəri qoruyan yoxdur. Kənddəki kimi: gir, bir tur dayan, sonra «Şəhəri tut»."))
				else:
					_say(head + "\n" + I18n.t("Əsgərini seç və qızıl halqadakı kəndə apar."), I18n.t("Qayda: əsgər kəndə girir, bir tur orada dayanır, növbəti tur «Kəndi tut» düyməsi çıxır."))
				# moved this round and still on the way: the next round goes on from there
				if f.get("moved", false) and f.x != _target.x:
					_glow_button(g._btn_end)
				_point(Vector2i(f.x, f.y) if pick and not f.get("moved", false) else _target)
