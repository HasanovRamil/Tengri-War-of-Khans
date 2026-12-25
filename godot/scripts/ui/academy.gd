class_name AcademyScreen
extends Control

## "Təlim": one card for the guided first game (nothing else on the way in), and a short rule guide
## behind its own button that is read chapter by chapter (no list of chapters).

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
	# the yurt frame: "‹" (back to the lessons, or home), the title, the panel
	var fr := Yurt.frame(self, I18n.t("Oyun bələdçisi") if _selected >= 0 else I18n.t("Akademiya"), func():
		if _selected < 0:
			App.go("home")
		else:
			_selected = -1
			_build(), {"scroll": _selected < 0, "no_panel": _selected < 0})
	_u = fr.u
	_wide = fr.wide
	var page: VBoxContainer = fr.body
	page.add_theme_constant_override("separation", int(14 * _u))

	if _selected < 0:
		_start_card(page)
		_lessons(page)
	else:
		_chapter(page)


var _u := 1.0
var _wide := false


func _text(text: String, size_px: float, color: Color) -> Label:
	var l := UiKit.label(text, int(size_px * _u), color, true)
	l.set_meta("ts", true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_outline_color", Yurt.OUTLINE)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size_px * 0.16 * _u)))
	return l


## The way in: the guided first game, in a carved box with the gold "Başlayaq!"
func _start_card(page: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.name = "TutorialCard"
	panel.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(22, 18, 22, 20) * _u))
	page.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(16 * _u))
	panel.add_child(h)
	var icon := TextureRect.new()
	icon.texture = UiKit.art("m_compass")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(96, 96) * _u
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", int(6 * _u))
	h.add_child(col)
	col.add_child(_text(I18n.upper(I18n.t("Rəhbərli ilk oyun")), 14, Yurt.LABEL_GOLD))
	col.add_child(_text(I18n.t("Oyunu addım-addım öyrən"), 24, Yurt.CREAM))
	col.add_child(_text(I18n.t("Kiçik xəritədə bir rəqibə qarşı oynayırsan. Hər addımda nə etməli olduğun yazılır; onu edəndə təlim özü davam edir."), 16, Yurt.SOFT))
	col.add_child(_text(I18n.t("{n} addım · istənilən an dayandıra bilərsən", {"n": Tutorial.STEPS.size()}), 14, Yurt.SOFT))
	var start := Yurt.gold_button(I18n.upper(I18n.t("Başlayaq!")), func(): App.ask_new_game(self, App.start_tutorial), true, 58.0 * _u)
	start.name = "Start"
	col.add_child(start)


## "TƏLİM DƏRSLƏRİ": the guide's chapters as wooden cards, each opens at its own page
func _lessons(page: VBoxContainer) -> void:
	var box := PanelContainer.new()
	box.name = "Lessons"
	box.add_theme_stylebox_override("panel", Yurt.box_of("yt_panel_s", 43, 1.0, Vector4(18, 16, 18, 18) * _u))
	page.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _u))
	box.add_child(v)
	v.add_child(Yurt.section(I18n.t("Təlim dərsləri"), 21.0 * _u))
	var grid := GridContainer.new()
	grid.columns = 2 if _wide else 1
	grid.add_theme_constant_override("h_separation", int(10 * _u))
	grid.add_theme_constant_override("v_separation", int(10 * _u))
	v.add_child(grid)
	for i in LESSONS.size():
		var parts := I18n.t(LESSONS[i][0]).split(" — ", true, 1)
		var chapter: String = parts[0]
		var name: String = parts[1] if parts.size() > 1 else ""
		if name != "":
			name = name.left(1).to_upper() + name.substr(1)
		var card := PanelContainer.new()
		card.name = "Lesson%d" % i
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", Yurt.box_of("lp_wood", 18, 1.0, Vector4(12, 10, 12, 10) * _u))
		grid.add_child(card)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", int(12 * _u))
		card.add_child(h)
		# the lesson's number on a dark carved square
		var num := PanelContainer.new()
		num.add_theme_stylebox_override("panel", Yurt.small_box("lp_sq_dark", 12, 1.6, Vector4.ZERO))
		num.custom_minimum_size = Vector2(56, 56) * _u
		num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nl := _text(str(i + 1), 24, Yurt.LABEL_GOLD)
		nl.autowrap_mode = TextServer.AUTOWRAP_OFF
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_child(nl)
		h.add_child(num)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.add_theme_constant_override("separation", int(2 * _u))
		h.add_child(tv)
		tv.add_child(_text(chapter, 18, Yurt.CREAM))
		if name != "":
			tv.add_child(_text(name, 14, Yurt.SOFT))
		var open := Yurt.plate_button(I18n.upper(I18n.t("Aç")), func(): _selected = i; _build(), null, true, 42.0 * _u)
		open.autowrap_mode = TextServer.AUTOWRAP_OFF
		open.custom_minimum_size.x = 84.0 * _u
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(open)


## One chapter of the guide, on a parchment-coloured plate, with the way to the one before and after
func _chapter(page: VBoxContainer) -> void:
	var lesson: Array = LESSONS[_selected]
	# "RESURSLAR — nə nəyə lazımdır": the part before the dash is the chapter, the rest its title
	var parts := I18n.t(lesson[0]).split(" — ", true, 1)
	var chapter: String = parts[0]
	var name: String = parts[1] if parts.size() > 1 else ""
	if name != "":
		name = name.left(1).to_upper() + name.substr(1)

	var over := _text("%d. %s" % [_selected + 1, chapter], 24, Yurt.LABEL_GOLD)
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(over)
	if name != "":
		var head := _text(name, 18, Yurt.CREAM)
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	page.add_child(scroll)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# the parchment of the mock-up: the wooden plate, lightened
	var sb := UiKit.box(Color("e9d8b4"), 6, Color("6b4526"))
	sb.set_border_width_all(3)
	sb.content_margin_left = 22 * _u
	sb.content_margin_right = 22 * _u
	sb.content_margin_top = 18 * _u
	sb.content_margin_bottom = 18 * _u
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 6
	panel.add_theme_stylebox_override("panel", sb)
	scroll.add_child(panel)
	var description := UiKit.label(I18n.t(lesson[1]), int(19 * _u), Color("3a2410"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(description)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", int(10 * _u))
	page.add_child(actions)
	var prev := Yurt.plate_button(I18n.t("Əvvəlki"), func(): _selected -= 1; _build(), null, _selected > 0, 54.0 * _u)
	prev.custom_minimum_size.x = 150.0 * _u
	actions.add_child(prev)
	var step := _text("%d / %d" % [_selected + 1, LESSONS.size()], 18, Yurt.SOFT)
	step.autowrap_mode = TextServer.AUTOWRAP_OFF
	step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(step)
	var last := _selected + 1 >= LESSONS.size()
	var next := Yurt.gold_button(I18n.upper(I18n.t("Bitir") if last else I18n.t("Növbəti")), func():
		_selected = -1 if last else _selected + 1
		_build(), true, 54.0 * _u)
	next.custom_minimum_size.x = 150.0 * _u
	actions.add_child(next)
