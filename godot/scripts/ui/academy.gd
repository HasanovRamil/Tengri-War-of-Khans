class_name AcademyScreen
extends Control

## "Təlim": one card for the guided first game (nothing else on the way in), and a short rule guide
## behind its own button that is read chapter by chapter (no list of chapters).

const LESSONS := [
	["RESURSLAR — nə nəyə lazımdır", "Oyunda 4 resurs var. Ət kəndli və əsgər hazırlamağa, taxta və daş bina tikməyə, qızıl araşdırmaya və güclü əsgərlərə gedir. Nə qədər resursun olduğunu və hər tur nə qədər gələcəyini ekranın yuxarısında görürsən."],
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
	UiKit.clear(self)
	var bg := ColorRect.new()
	bg.color = UiKit.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	# one readable column, also in a wide PC window
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(center)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	page.custom_minimum_size = Vector2(minf(get_viewport_rect().size.x - 32.0, 720.0), get_viewport_rect().size.y - 30.0)
	center.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	page.add_child(header)
	header.add_theme_constant_override("separation", 14)
	header.add_child(UiKit.back_button(func():
		if _selected < 0:
			App.go("home")
		else:
			_selected = -1
			_build(), 56.0))
	var title := UiKit.title(I18n.t("Oyun bələdçisi") if _selected >= 0 else I18n.t("Təlim"), 30, UiKit.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	if _selected < 0:
		_start_card(page)
	else:
		_chapter(page)


## The way in: what the guided game is, and one button to begin
func _start_card(page: VBoxContainer) -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 18, UiKit.LINE))
	page.add_child(panel)
	var pad := MarginContainer.new()
	for edge in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + edge, 24)
	for edge in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + edge, 26)
	panel.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	pad.add_child(col)

	var icon := TextureRect.new()
	icon.texture = UiKit.art("m_compass")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(0, 84)
	col.add_child(icon)
	var over := UiKit.label(I18n.t("Rəhbərli ilk oyun"), 16, UiKit.GOLD, true)
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(over)
	var head := UiKit.title(I18n.t("Oyunu addım-addım öyrən"), 30, UiKit.TEXT)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(head)
	var text := UiKit.label(I18n.t("Kiçik xəritədə bir rəqibə qarşı oynayırsan. Hər addımda nə etməli olduğun yazılır; onu edəndə təlim özü davam edir."), 19, UiKit.TEXT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(text)
	var meta := UiKit.label(I18n.t("{n} addım · istənilən an dayandıra bilərsən", {"n": Tutorial.STEPS.size()}), 16, UiKit.DIM)
	meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(meta)
	var start := UiKit.menu_button(UiKit.art("m_compass"), I18n.t("Başlayaq!"), func(): App.start_tutorial(), true)
	start.custom_minimum_size.y = 70
	col.add_child(start)

	var guide := UiKit.button(I18n.t("Oyun bələdçisi"), func(): _selected = 0; _build(), "second")
	guide.custom_minimum_size = Vector2(0, 54)
	page.add_child(guide)
	var spacer2 := Control.new()
	spacer2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer2)


## One chapter of the guide, with the way to the one before and after
func _chapter(page: VBoxContainer) -> void:
	var lesson: Array = LESSONS[_selected]
	# "RESURSLAR — nə nəyə lazımdır": the part before the dash is the chapter, the rest its title
	var parts := I18n.t(lesson[0]).split(" — ", true, 1)
	var chapter: String = parts[0]
	var name: String = parts[1] if parts.size() > 1 else ""
	if name != "":
		name = name.left(1).to_upper() + name.substr(1)

	var over := UiKit.label("%s  ·  %d / %d" % [chapter, _selected + 1, LESSONS.size()], 15, UiKit.GOLD, true)
	page.add_child(over)
	var bar := UiKit.thin_bar(LESSONS.size(), UiKit.PANEL)
	bar.value = _selected + 1
	page.add_child(bar)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	page.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	scroll.add_child(body)
	if name != "":
		var head := UiKit.title(name, 28, UiKit.TEXT)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(head)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.LINE))
	body.add_child(panel)
	var pad := MarginContainer.new()
	for edge in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + edge, 18)
	panel.add_child(pad)
	var description := UiKit.label(I18n.t(lesson[1]), 19, UiKit.TEXT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pad.add_child(description)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	page.add_child(actions)
	var prev := UiKit.button(I18n.t("Əvvəlki"), func(): _selected -= 1; _build(), "second", _selected > 0)
	prev.custom_minimum_size.y = 54
	prev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(prev)
	var last := _selected + 1 >= LESSONS.size()
	var next := UiKit.button(I18n.t("Bitir") if last else I18n.t("Növbəti"), func():
		_selected = -1 if last else _selected + 1
		_build(), "main")
	next.custom_minimum_size.y = 54
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(next)
