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
	{"id": "academy_economy", "manual": true},
	{"id": "academy_workplaces", "manual": true},
	{"id": "academy_buildings", "manual": true},
	{"id": "academy_city", "manual": true},
	{"id": "academy_barracks", "manual": true},
	{"id": "academy_army", "manual": true},
	{"id": "academy_commander", "manual": true},
	{"id": "academy_technology", "manual": true},
	{"id": "academy_movement", "manual": true},
	{"id": "academy_combat", "manual": true},
	{"id": "academy_capture", "manual": true},
	{"id": "academy_navy", "manual": true},
	{"id": "academy_market", "manual": true},
	{"id": "academy_diplomacy", "manual": true},
	{"id": "academy_raids", "manual": true},
	{"id": "academy_victory", "manual": true},
	{"id": "outro", "manual": true},
]

var g ## the game screen (game.gd)
var step := 0
var _text: Label
var _count: Label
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
	var title := UiKit.title("📖 " + I18n.t("Təlim"), 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_count = UiKit.label("", 18, UiKit.DIM)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(_count)
	var close := UiKit.button("✕", finish)
	close.custom_minimum_size = Vector2(52, 44)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(close)
	_text = UiKit.label("", 21, UiKit.TEXT)
	v.add_child(_text)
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


## "👉 what to do" on the first line, then one short line why
func _say(todo: String, why := "") -> void:
	_text.text = "👉 " + todo + ("\n" + why if why != "" else "")


## The step can't be done now: say why and go on by itself
func _skip_soon(why: String) -> void:
	_text.text = "⏳ " + why + "\n" + I18n.t("Bu addımı sonra edəcəksən — təlim özü davam edir…")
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
	for id in Rules.available_techs(me):
		if Data.all_techs.has(id) and me.resources.gold >= Data.tech_cost(Data.all_techs[id], n, me.civId, me.techs):
			return true
	return false


func _show() -> void:
	_count.text = "%d/%d" % [step + 1, STEPS.size()]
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
			_text.text = I18n.t("Xoş gəldin, {ruler}! Bu, sənin paytaxtındır. Məqsəd: şəhərləri böyütmək, torpaq tutmaq və qalib gəlmək.", {"ruler": ruler}) + "\n" + I18n.t("Hər addımda nə etməli olduğun yazılacaq. Onu edəndə təlim özü növbəti addıma keçir.")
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
			_say(I18n.t("Qızıl halqadakı xanaya toxun və aşağıda bir bina seç."), I18n.t("Tarla və meyvə bağı ət, odunçu taxta, daş ocağı daş verir. Hər bina şəhəri böyüdür."))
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
			_say(I18n.t("Parlayan \"Turu bitir\" düyməsinə bas."), I18n.t("Hamı eyni anda oynayır; tur bitəndə nəticəni görəcəksən."))
			_glow_button(g._btn_end)
		"practice_lumber":
			var lumber = _practice_tile("lumber")
			if lumber == null:
				_skip_soon(I18n.t("Odunçu tikmək üçün uyğun boş xana və ya kifayət qədər taxta yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 1/5 — Odunçu tik"), I18n.t("Qızıl halqalı xanaya toxun və Odunçu binasını seç. Tikinti əmrini verdikdə bu dərs tamamlanacaq."))
			_point(Vector2i(lumber.x, lumber.y))
		"practice_assign":
			var workplace = _practice_tile("lumber", "assign")
			if workplace == null:
				_skip_soon(I18n.t("İşləməyən odunçu və ya boş kəndli yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 2/5 — Kəndlini odunçuya göndər"), I18n.t("Odunçu binasını seç və Kəndli göndər düyməsinə bas."))
			_point(Vector2i(workplace.x, workplace.y))
		"practice_upgrade":
			var workplace = _practice_tile("lumber", "upgrade")
			if workplace == null:
				_skip_soon(I18n.t("Təkmilləşdirilə bilən odunçu yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 3/5 — Odunçunu təkmilləşdir"), I18n.t("Odunçu binasını seç və Yüksəlt düyməsinə bas."))
			_point(Vector2i(workplace.x, workplace.y))
		"practice_barracks":
			var barracks_tile = _practice_barracks_tile()
			if barracks_tile == null:
				_skip_soon(I18n.t("Paytaxtda qışla tikmək üçün uyğun xana və resurs yoxdur."))
				return
			_say(I18n.t("TƏCRÜBƏ 4/5 — Qışla tik"), I18n.t("Paytaxtın üzərindəki qızıl halqalı xanaya toxun və Qışla seç."))
			_point(Vector2i(barracks_tile.x, barracks_tile.y))
		"practice_train":
			var cap = _capital()
			if cap == null or Rules.trainable_units(g.plan, _me(), cap).is_empty():
				_skip_soon(I18n.t("Hazırda hazırlana bilən əsgər yoxdur. Qışla və uyğun resurs/texnologiya tələb oluna bilər."))
				return
			_say(I18n.t("TƏCRÜBƏ 5/5 — Əsgər hazırla"), I18n.t("Paytaxtı seç və açıq olan qoşun növlərindən birini hazırla."))
			_point(Vector2i(cap.x, cap.y))
		"academy_economy":
			_say(I18n.t("İQTİSADİYYAT — əsas resurslar"), I18n.t("Ət kəndli və ordu hazırlamaq, taxta və daş tikinti, qızıl isə araşdırma və bəzi əməliyyatlar üçün lazımdır. Resurs ehtiyatını yuxarı paneldən, tur gəlirini isə gəlir göstəricilərindən izlə."))
		"academy_workplaces":
			_say(I18n.t("İŞ YERLƏRİ — kəndliləri düzgün yerləşdir"), I18n.t("Odunçu taxta, daş ocağı daş, qızıl mədəni qızıl, tarla və meyvə bağı ərzaq, ovçu daxması ərzaq, balıqçılıq binası balıq/ərzaq gəliri verir. İş yeri kəndlisiz işləməz: binaya toxun, kəndlini təyin et və ya geri götür."))
		"academy_buildings":
			_say(I18n.t("BİNALAR — tikinti və təkmilləşdirmə"), I18n.t("Boş, sənə məxsus və uyğun xanada tikinti et. Odunçu, tarla, meyvə bağı, ovçu, daş ocağı, qızıl mədəni, balıqçılıq və liman iqtisadiyyat yaradır. Yol hərəkət və əlaqə, divar müdafiə, bazar ticarət, qışla isə əsgər hazırlamaq üçündür. Mövcud binanı seçərək mümkün olduqda təkmilləşdir, təmir et və ya sök."))
		"academy_city":
			_say(I18n.t("ŞƏHƏR — böyümə və əhali"), I18n.t("Şəhərin inkişaf göstəricisi dolduqca səviyyəsi yüksəlir. Şəhər səviyyəsi və əhali kəndli/əsgər hazırlamaq imkanlarına təsir edir. Paytaxtı qorumaq vacibdir; yeni neytral kəndə daxil olub bir tur dayanmaqla onu özünə birləşdirə bilərsən."))
		"academy_barracks":
			_say(I18n.t("QİŞLA — ordunun istehsal mərkəzi"), I18n.t("Əsgər hazırlamaq üçün şəhər ərazisində qışla tik. Qışlanın səviyyəsi hansı qoşun növlərinin hazırlana biləcəyini müəyyən edir. Qışlanı təkmilləşdirmək üçün tələb olunan texnologiyaları araşdır; boş yer yoxdursa, mövcud qışladan əsgəri çıxar və ya əlavə qışla tik."))
		"academy_army":
			_say(I18n.t("ORDU — qoşun növləri"), I18n.t("Şəhər panelində açıq olan qoşunları görəcəksən: piyada, nizəçi, oxçu, süvari, uzaqmənzilli və mühasirə dəstələri, həmçinin xalqına məxsus xüsusi birliklər. Hər birinin qiymətini və göstəricilərini yoxla. Bəzi qoşunlar yüksək səviyyəli qışla və araşdırma tələb edir."))
		"academy_commander":
			_say(I18n.t("SƏRKƏRDƏ — necə əldə edilir"), I18n.t("Sərkərdə adi əsgər kimi düymədən hazırlanmır. Şəhər 4-cü səviyyəyə çatanda oyun onu avtomatik verir. Sərkərdəni ordunun yanında saxla, hərəkət və döyüş imkanlarından düzgün istifadə et; sərkərdə itirilərsə yenidən dirilmir."))
		"academy_technology":
			_say(I18n.t("TEXNOLOGİYA — inkişaf ağacı"), I18n.t("Araşdırma ekranını açaraq mövcud texnologiyalara bax. İqtisadiyyat və torpaq, atçılıq, meşəçilik, mədənçilik, donanma və dövlət istiqamətləri fərqli üstünlüklər açır. Texnologiyalar yeni binaları, qoşunları, qışla səviyyələrini və diplomatik imkanları aça bilər."))
		"academy_movement":
			_say(I18n.t("HƏRƏKƏT — xəritəni idarə et"), I18n.t("Öz bölməni seçdikdə işıqlanan xanalar gedə biləcəyi yerlərdir. Dağlıq ərazi hərəkəti məhdudlaşdıra bilər; yollar və keçidlərdən yararlan. Düşmən ərazisinə girməzdən əvvəl münasibətləri və mümkün döyüş nəticəsini yoxla."))
		"academy_combat":
			_say(I18n.t("DÖYÜŞ — hücum və müdafiə"), I18n.t("Düşmən bölməsini seçilmiş öz qoşununla hədəflə. Hücumdan əvvəl paneldə təxmini vuracağın və alacağın zərəri yoxla. Can, hücum, müdafiə, hərəkət və məsafə göstəriciləri qoşunların rolunu müəyyən edir. Şəhər və ərazi müdafiəsini nəzərə al."))
		"academy_capture":
			_say(I18n.t("ŞƏHƏRİ TUT — zəbt qaydası"), I18n.t("Düşmən şəhərinə daxil olmaq kifayət deyil: uyğun qoşun şəhərdə bir tur yerində qalmalı və həmin tur hücum etməməlidir. Şərt ödənəndə şəhəri tut əmri görünür. Zəbt edilmiş şəhər iqtisadiyyatını və müdafiəsini bərpa et."))
		"academy_navy":
			_say(I18n.t("DONANMA — liman və gəmilər"), I18n.t("Dəniz xəritəsində liman və uyğun texnologiyalar donanma qurmağa kömək edir. Gəminin yük tutumunu yoxla; quru qoşununu yaxın gəmi ilə mindir, sahilə yaxınlaş və uyğun xanada endir. Gəmini təkmilləşdirmək mümkündürsə, gəmi panelində həmin əmri seç."))
		"academy_market":
			_say(I18n.t("BAZAR — resurs mübadiləsi"), I18n.t("Bazar tikildikdən sonra onun panelində resursları bir-biri ilə dəyişə bilərsən. Mübadilə məzənnəsini panel göstərir. Bazarın digər bazar və şəhərlərlə yol/şəhər əlaqələri də vacibdir; şəbəkəni genişləndir."))
		"academy_diplomacy":
			_say(I18n.t("DİPLOMATİYA — xalqlarla münasibətlər"), I18n.t("Diplomatiya ekranında tanıdığın xalqları və münasibətləri gör. Elçilik texnologiyası təkliflərə, Müqavilə/ittifaq texnologiyası ittifaqa imkan aça bilər. Sülh, ittifaq, ticarət təklifi, hədiyyə, tələb/ultimatum və müharibə elan etmə seçimləri mövcuddur. Təkliflər qarşı tərəfin cavabını gözləyir."))
		"academy_raids":
			_say(I18n.t("BASQIN — kəndli və binalara zərbə"), I18n.t("Uyğun mövqedə olan qoşunla düşmən kəndlisinə hücum edə, binanı yandıra və ya dağıda bilərsən. Basqın hədəfləri qoşunun mövqeyindən, məsafədən və binanın xüsusiyyətindən asılıdır. Bu əmrləri verməzdən əvvəl nəticəni və geri çəkilmə yolunu düşün."))
		"academy_victory":
			_say(I18n.t("QƏLƏBƏ — oyunun sonu"), I18n.t("Qələbə şərti seçilmiş oyun rejimindən asılıdır: xal hədəfi və ya fəth. Xal, şəhər, texnologiya, ordu və iqtisadiyyat göstəricilərini statistika ekranından izlə. Eyni vaxtlı əmrlərdə hamı planını verir, tur həll olunanda nəticələr birlikdə tətbiq edilir."))
		"outro":
			_text.text = I18n.t("Afərin! Təlimin əsas mərhələsini bitirdin. Bu Akademiya oyundakı iqtisadiyyat, tikinti, ordu, texnologiya, döyüş, diplomatiya və qələbə sistemlərini izah edir. İstənilən mövzunu yenidən oxumaq üçün Təlimi yenidən aç. Uğurlar!")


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
		for id in Rules.available_techs(me):
			if Data.all_techs.has(id) and me.resources.gold >= Data.tech_cost(Data.all_techs[id], n, me.civId, me.techs):
				any = true
		if not any:
			_research_empty = true
			_text.text = "⏳ " + I18n.t("Hələ qızıl çatmır — bir neçə turdan sonra qayıt. Pəncərəni bağla, təlim özü davam edəcək.")


func _on_screen_closed(kind: String) -> void:
	# looked at the research tree: good enough to go on, bought something or not
	if _id() == "research" and kind == "research":
		next_step()


func _on_round() -> void:
	if _id() == "end":
		next_step()
