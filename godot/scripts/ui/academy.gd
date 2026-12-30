class_name AcademyScreen
extends Control

## "Akademiya", in the look of ui/tg.gd: one card for the guided first game (nothing else on the way in), and a short rule guide
## behind its own button that is read chapter by chapter (no list of chapters).

const Tg := preload("res://scripts/ui/tg.gd")

const LESSONS := [
	["RESURSLAR — nə nəyə lazımdır", "Oyunda 4 resurs var. Ət kəndli və əsgər hazırlamağa, taxta və daş bina tikməyə, qızıl araşdırmaya və güclü əsgərlərə gedir. Hər şəhər hər tur 1 qızıl, hər 2 səviyyəsinə görə daha 1 qızıl verir: 5-ci səviyyəli şəhər 3 qızıl gətirir. Nə qədər resursun olduğunu və hər tur nə qədər gələcəyini ekranın yuxarısında görürsən."],
	["KƏNDLİLƏR — binada işləyənlər", "Bina yalnız içində kəndli olanda resurs verir. Binaya toxun və «Kəndli göndər» düyməsinə bas, kəndlini başqa yerə aparmaq üçün geri çağır. Odunçu daxması taxta, daş ocağı daş, qızıl mədəni qızıl, tarla, meyvə bağı, ovçu və balıqçı daxması isə ət verir."],
	["BİNALAR — tikmək və yüksəltmək", "Bina yalnız öz torpağındakı boş xanaya tikilir. Xanaya toxun, açılan siyahıdan binanı seç. Hər binanı 3-cü səviyyəyə qədər yüksəltmək olar, amma çox vaxt əvvəl lazım olan araşdırmanı öyrənmək lazımdır. Yol əsgərləri sürətləndirir, divar şəhəri qoruyur, bazar resurs dəyişir, qışla əsgər hazırlayır."],
	["ŞƏHƏR — necə böyüyür", "Hər yeni bina və yüksəltmə şəhərin inkişafını artırır. Zolaq dolanda şəhər bir səviyyə qalxır və torpağı genişlənir. Hər şəhər səviyyəsindən 1 artıq kəndli və o qədər də əsgər saxlaya bilər. Neytral kəndi tutmaq üçün əsgərini ora apar və bir tur orada saxla."],
	["QIŞLA — əsgər haradan gəlir", "Əsgər hazırlamaq üçün şəhərin torpağında qışla tik, bunun üçün araşdırma lazım deyil. 1-ci səviyyəli qışla piyada verir. 2-ci səviyyə üçün Dəmirçilik və Atçılıq lazımdır: nizəçi, oxçu və atlılar açılır. 3-cü səviyyə üçün Oxçuluq və Mühasirə lazımdır: mancanaq açılır və şəhər +1 əsgər yeri alır."],
	["ORDU — əsgər növləri", "Əsgəri şəhərə toxunub hazırlayırsan. Hər əsgərin beş göstəricisi var: can, hücum, müdafiə, hərəkət və məsafə. Nizəçi atlıya qarşı güclüdür, atlı oxçunu tez tutur, oxçu uzaqdan vurur. Hər dövlətin öz xüsusi əsgərləri də var."],
	["SƏRKƏRDƏ — necə gəlir", "Sərkərdəni qışlada hazırlamaq olmur. Şəhər 4-cü səviyyəyə çatanda, sonra da hər yeni səviyyədə oyun sənə bir sərkərdə verir. O, şəhərin özündə yaranır. Sərkərdə ölsə, bir daha qayıtmır, ona görə onu qoru."],
	["ARAŞDIRMA — yeni imkanlar", "Araşdırma qızılla öyrənilir. Ağacda 6 budaq var: Torpaq, At, Meşə, Dağ, Dəniz və Dövlət. Hər araşdırmanın altında nə verdiyi yazılır: yeni bina, əsgər, binanın növbəti səviyyəsi və ya bonus. Bəzi araşdırmalarda iki yoldan birini seçirsən, digəri oyunun sonuna qədər bağlanır."],
	["HƏRƏKƏT — xəritədə gəzmək", "Öz əsgərinə toxun: işıqlanan xanalar onun gedə biləcəyi yerlərdir. Yol əsgəri daha uzağa aparır. Dağa çıxmaq üçün Dağçılıq araşdırması lazımdır. Hamı əmrini eyni vaxtda verir, əsgərlər tur bitəndə birlikdə yeriyir."],
	["DÖYÜŞ — hücum və müdafiə", "Əsgərini seç, sonra düşmənin durduğu xanaya toxun. Hücum əsgərə yox, xanaya edilir: sıran çatanda orada hansı düşmən varsa, o vurulur. Hücumdan əvvəl panel nə qədər vuracağını və nə qədər geri zərbə alacağını göstərir. Meşə, dağ və divar müdafiəçini daha güclü edir."],
	["ŞƏHƏRİ TUTMAQ — necə olur", "Düşmən şəhərinə girmək kifayət deyil. Əsgərin turu şəhərin içində başlamalı və həmin tur yerindən tərpənməməli, hücum etməməlidir. Onda «Tut» düyməsi çıxır. Sülh olan dövlətin şəhərini tutmaq üçün əvvəl müharibə elan etməlisən."],
	["DƏNİZ — liman və gəmilər", "Gəmi limanda hazırlanır, hər liman səviyyəsi 1 gəmi yeri verir. Quru əsgərini sahildə gəminin yanına apar və gəmiyə mindir. Sonra gəmini sahilə yaxınlaşdır və əsgəri quruya endir. Daha böyük gəmi üçün liman yüksəlməli və dəniz araşdırmaları öyrənilməlidir."],
	["BAZAR — resurs dəyişmək", "Bazarda artıq resursunu lazım olanla dəyişə bilərsən: 3 ver, 1 al. Bazara toxun, nə verib nə alacağını seç. Şəhərlərini yolla paytaxta bağla: hər bağlı şəhər hər tur qızıl gətirir."],
	["DİPLOMATİYA — başqa dövlətlərlə", "Diplomatiya ekranında tanıdığın dövlətləri və onlarla münasibətini görürsən. Sülh, ticarət və hədiyyə təklifi göndərmək üçün Elçilik araşdırması, ittifaq üçün Andlaşma araşdırması lazımdır. Təklif qarşı tərəf cavab verənə qədər gözləyir. Müharibə elan etmək həmişə mümkündür."],
	["BASQIN — düşmən binasına zərbə", "Düşmən torpağında əsgərinlə binanı yandıra, dağıda və ya içindəki kəndlini vura bilərsən. Tarla, meyvə bağı, ovçu, odunçu daxması və bazar yanır, qalanları dağıdılır. Mancanaq binaya daha çox zərər vurur. Bina hər tur bir az özü bərpa olur."],
	["QƏLƏBƏ — oyun necə bitir", "Qələbə şərtini oyunun əvvəlində seçirsən: xal həddinə ilk çatan və ya bütün rəqibləri məğlub edən qalib gəlir. Xal şəhər, bina, araşdırma, ordu və xəzinədən gəlir. Hər tur hamı əmrini verir, sonra əmrlər sıra ilə yerinə yetirilir. Sıra hər tur bir addım dəyişir: A-B-C, B-C-A, C-A-B."]
]


## The pictures over a chapter, from the game's own art (in the order of LESSONS)
const PICTURES := [
	["ui/r_food", "ui/r_wood", "ui/r_stone", "ui/r_gold"],
	["buildings/farm_1", "buildings/gatherer_1", "buildings/fishery_1"],
	["buildings/lumber_1", "buildings/lumber_3", "buildings/hunter_3"],
	["map/city_3d/capital_01", "map/city_3d/capital_05"],
	["buildings/barracks_1", "buildings/barracks_2", "buildings/barracks_3"],
	["soldiers/ottomanEpic_spearman", "soldiers/ottomanEpic_archer", "soldiers/ottomanEpic_rider"],
	["kings/greatHuns_2", "map/city_3d/capital_04"],
	["techs/farming", "techs/horsemanship", "techs/forestry", "techs/mining", "techs/sailing"],
	["soldiers/ottomanEpic_warrior", "soldiers/ottomanEpic_horseArcher"],
	["soldiers/ottomanEpic_warrior", "ui/tg_i_swords", "soldiers/byzantium_warrior"],
	["soldiers/ottomanEpic_spearman", "map/city_3d/capital_02"],
	["buildings/port_1", "buildings/port_3"],
	["ui/r_wood", "buildings/market", "ui/r_gold"],
	["kings/seljuk_1", "techs/embassy", "kings/byzantium_1"],
	["soldiers/ottomanEpic_catapult", "ui/tg_i_flame", "buildings/farm_3"],
	["kings/ottoman_1", "ui/tg_i_trophy", "kings/europeanHuns_2"]
]


## -1 = the start card; 0… = the guide's chapter being read
var _selected := -1
## set before App.go("academy") to open the rule guide at once (the home screen's "i" button)
static var open_guide := false


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if open_guide:
		open_guide = false
		_selected = 0
	_build()


func _build() -> void:
	var reading := _selected >= 0
	var parts := Tg.page(self, I18n.t("Oyun bələdçisi") if reading else I18n.t("Akademiya"), func():
		if not reading:
			App.go("home")
		else:
			_selected = -1
			_build(), {"section": 3, "page": "guide:%d" % _selected if reading else "academy"})
	_u = parts.u
	_wide = parts.wide
	var page: VBoxContainer = parts.body
	page.add_theme_constant_override("separation", int(8 * _u))
	if reading:
		_chapter(page)
	else:
		_start_card(page)
		_lessons(page)


var _u := 1.0
var _wide := false


func _t(text: String, px: float, color: Color, wrap := true, font := Tg.BOLD) -> Label:
	var l := Tg.words(text, px * _u, color, wrap, font)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _v(sep := 4.0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(sep * _u))
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _h(sep := 12.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(sep * _u))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## "RESURSLAR — nə nəyə lazımdır": the part before the dash is the chapter, the rest its title
func _names(i: int) -> Array:
	var parts := I18n.t(LESSONS[i][0]).split(" — ", true, 1)
	var chapter: String = parts[0]
	# written in capitals; here like every other name, "Resurslar"
	if chapter == I18n.upper(chapter):
		var rest := chapter.substr(1)
		if I18n.lang in ["az", "tr"]:
			rest = rest.replace("İ", "i").replace("I", "ı")
		chapter = chapter.left(1) + rest.to_lower()
	var name: String = parts[1] if parts.size() > 1 else ""
	return [chapter, name.left(1).to_upper() + name.substr(1)]


## The lesson's number on a cut gold stone
func _stone(i: int, sz: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(sz, sz) * _u
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		Tg.poly(c, Tg.diamond(c.size / 2.0, sz * 0.48 * _u), Tg.GOLD_LOW)
		Tg.poly(c, Tg.diamond(c.size / 2.0, sz * 0.42 * _u), Tg.GOLD_HI))
	var l := Tg.label(str(i + 1), sz * 0.4 * _u, Tg.INK, sz * _u, Tg.TITLE_BOLD, HORIZONTAL_ALIGNMENT_CENTER)
	l.position.y = (sz * _u - l.size.y) / 2.0
	c.add_child(l)
	return c


## The way in: the guided first game with the gold "Başlayaq!"
func _start_card(page: VBoxContainer) -> void:
	var panel := Tg.plate(Tg.PANEL, Vector2(14, 12) * _u)
	panel.name = "TutorialCard"
	page.add_child(panel)
	var v := _v(8)
	panel.add_child(v)
	var h := _h(12)
	v.add_child(h)
	var col := _v(3)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(col)
	col.add_child(_t(I18n.t("Rəhbərli ilk oyun"), 16, Tg.LIGHT_GOLD, true, Tg.HEAVY))
	col.add_child(_t(I18n.t("Oyunu addım-addım öyrən"), 24, Tg.TEXT, true, Tg.TITLE))
	col.add_child(_t(I18n.t("{n} addım · istənilən an dayandıra bilərsən", {"n": Tutorial.STEPS.size()}), 15, Tg.MUTED))
	var ground := Tg.plate(Color("1f626a"), Vector2(3, 3) * _u)
	ground.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ground.add_child(Tg.pic(load("res://art/kings/greatHuns_2.webp"), Vector2(116, 116) * _u))
	h.add_child(ground)
	v.add_child(_t(I18n.t("Kiçik xəritədə bir rəqibə qarşı oynayırsan. Hər addımda nə etməli olduğun yazılır; onu edəndə təlim özü davam edir."), 16, Tg.TEXT, true, Tg.BODY))
	var start := Tg.button(I18n.t("Başlayaq!"), func(): App.ask_new_game(self, App.start_tutorial), true, _u, 60.0)
	start.name = "Start"
	if _wide:
		start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		start.custom_minimum_size.x = 360.0 * _u
	v.add_child(start)


## The guide's chapters, a row each; a tap anywhere on the row opens it
func _lessons(page: VBoxContainer) -> void:
	var head := _h(8)
	head.add_child(_t(I18n.t("Təlim dərsləri"), 20, Tg.TEXT, false, Tg.TITLE))
	head.add_child(Tg.words(str(LESSONS.size()), 17 * _u, Tg.LIGHT_GOLD, false, Tg.HEAVY))
	page.add_child(head)
	var grid := GridContainer.new()
	grid.name = "Lessons"
	grid.columns = 2 if _wide else 1
	grid.add_theme_constant_override("h_separation", int(6 * _u))
	grid.add_theme_constant_override("v_separation", int(5 * _u))
	page.add_child(grid)
	for i in LESSONS.size():
		var names := _names(i)
		var card := Tg.plate(Tg.PANEL, Vector2(10, 6) * _u)
		card.name = "Lesson%d" % i
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 56.0 * _u
		grid.add_child(card)
		var h := _h(12)
		card.add_child(h)
		h.add_child(_stone(i, 44.0))
		var tv := _v(0)
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(tv)
		tv.add_child(_t(names[0], 18, Tg.TEXT, true, Tg.HEAVY))
		if names[1] != "":
			tv.add_child(_t(names[1], 16, Tg.MUTED, true, Tg.BODY))
		var arrow := Control.new()
		arrow.custom_minimum_size = Vector2(16, 20) * _u
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		arrow.draw.connect(func(): arrow.draw_polyline(PackedVector2Array([Vector2(4, 3) * _u, Vector2(12, 10) * _u, Vector2(4, 17) * _u]), Tg.RIM, 3.0 * _u, true))
		h.add_child(arrow)
		var open := Tg.tap(null, Rect2(), func():
			_selected = i
			_build())
		open.name = "Open"
		open.mouse_filter = Control.MOUSE_FILTER_PASS
		open.tooltip_text = names[0]
		card.add_child(open)


## One chapter of the guide: its pictures, the name, the text, and the way to the one before and after
func _chapter(page: VBoxContainer) -> void:
	var names := _names(_selected)
	var whole := _v(0)
	page.add_child(whole)
	var show := Tg.plate(Color("1f626a"), Vector2(8, 8) * _u)
	show.name = "Pictures"
	whole.add_child(show)
	var row := _h(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	show.add_child(row)
	var list: Array = PICTURES[_selected]
	var room := (640.0 if _wide else 330.0) / list.size() - 6.0
	# a short phone keeps "Növbəti" in sight
	var tall := 130.0 if size.y / _u > 760.0 or _wide else 78.0
	for name in list:
		var path := "res://art/%s.webp" % name
		if not ResourceLoader.exists(path):
			continue
		# the small icons stay small beside the big pictures
		var small: bool = String(name).begins_with("ui/") or String(name).begins_with("techs/")
		var w := minf(room, 66.0 if small else 150.0)
		row.add_child(Tg.pic(load(path), Vector2(w, tall) * _u))
	var panel := Tg.plate(Tg.PANEL, Vector2(16, 14) * _u)
	whole.add_child(panel)
	var v := _v(12)
	panel.add_child(v)
	var h := _h(12)
	v.add_child(h)
	h.add_child(_stone(_selected, 50.0))
	var tv := _v(0)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	tv.add_child(_t(names[0], 26, Tg.TEXT, true, Tg.TITLE))
	if names[1] != "":
		tv.add_child(_t(names[1], 17, Tg.LIGHT_GOLD))
	var text := _t(I18n.t(LESSONS[_selected][1]), 19, Tg.TEXT, true, Tg.BODY)
	text.add_theme_constant_override("line_spacing", roundi(5 * _u))
	v.add_child(text)

	var actions := _h(10)
	page.add_child(actions)
	var last := _selected + 1 >= LESSONS.size()
	var prev := Tg.button(I18n.t("Əvvəlki"), func():
		_selected -= 1
		_build(), false, _u, 54.0, _selected > 0, "", 20.0)
	prev.name = "Prev"
	prev.custom_minimum_size.x = 130.0 * _u
	actions.add_child(prev)
	var step := _t("%d / %d" % [_selected + 1, LESSONS.size()], 18, Tg.TEXT, false, Tg.HEAVY)
	step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_child(step)
	var next := Tg.button(I18n.t("Bitir") if last else I18n.t("Növbəti"), func():
		_selected = -1 if last else _selected + 1
		_build(), true, _u, 54.0, true, "", 20.0)
	next.name = "Next"
	next.custom_minimum_size.x = 130.0 * _u
	actions.add_child(next)
