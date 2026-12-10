class_name AcademyScreen
extends Control

## "Təlim": one card for the guided first game (nothing else on the way in), and a short rule guide
## behind its own button that is read chapter by chapter (no list of chapters).

const LESSONS := [
	["İQTİSADİYYAT — əsas resurslar", "Ət kəndli və ordu hazırlamaq, taxta və daş tikinti, qızıl isə araşdırma və bəzi əməliyyatlar üçün lazımdır. Resurs ehtiyatını yuxarı paneldən, tur gəlirini isə gəlir göstəricilərindən izlə."],
	["İŞ YERLƏRİ — kəndliləri düzgün yerləşdir", "Odunçu taxta, daş ocağı daş, qızıl mədəni qızıl, tarla və meyvə bağı ərzaq, ovçu daxması ərzaq, balıqçılıq binası balıq/ərzaq gəliri verir. İş yeri kəndlisiz işləməz: binaya toxun, kəndlini təyin et və ya geri götür."],
	["BİNALAR — tikinti və təkmilləşdirmə", "Boş, sənə məxsus və uyğun xanada tikinti et. Odunçu, tarla, meyvə bağı, ovçu, daş ocağı, qızıl mədəni, balıqçılıq və liman iqtisadiyyat yaradır. Yol hərəkət və əlaqə, divar müdafiə, bazar ticarət, qışla isə əsgər hazırlamaq üçündür. Mövcud binanı seçərək mümkün olduqda təkmilləşdir, təmir et və ya sök."],
	["ŞƏHƏR — böyümə və əhali", "Şəhərin inkişaf göstəricisi dolduqca səviyyəsi yüksəlir. Şəhər səviyyəsi və əhali kəndli/əsgər hazırlamaq imkanlarına təsir edir. Paytaxtı qorumaq vacibdir; yeni neytral kəndə daxil olub bir tur dayanmaqla onu özünə birləşdirə bilərsən."],
	["QİŞLA — ordunun istehsal mərkəzi", "Əsgər hazırlamaq üçün şəhər ərazisində qışla tik. Qışlanın səviyyəsi hansı qoşun növlərinin hazırlana biləcəyini müəyyən edir. Qışlanı təkmilləşdirmək üçün tələb olunan texnologiyaları araşdır; boş yer yoxdursa, mövcud qışladan əsgəri çıxar və ya əlavə qışla tik."],
	["ORDU — qoşun növləri", "Şəhər panelində açıq olan qoşunları görəcəksən: piyada, nizəçi, oxçu, süvari, uzaqmənzilli və mühasirə dəstələri, həmçinin xalqına məxsus xüsusi birliklər. Hər birinin qiymətini və göstəricilərini yoxla. Bəzi qoşunlar yüksək səviyyəli qışla və araşdırma tələb edir."],
	["SƏRKƏRDƏ — necə əldə edilir", "Sərkərdə adi əsgər kimi düymədən hazırlanmır. Şəhər 4-cü səviyyəyə çatanda oyun onu avtomatik verir. Sərkərdəni ordunun yanında saxla, hərəkət və döyüş imkanlarından düzgün istifadə et; sərkərdə itirilərsə yenidən dirilmir."],
	["TEXNOLOGİYA — inkişaf ağacı", "Araşdırma ekranını açaraq mövcud texnologiyalara bax. İqtisadiyyat və torpaq, atçılıq, meşəçilik, mədənçilik, donanma və dövlət istiqamətləri fərqli üstünlüklər açır. Texnologiyalar yeni binaları, qoşunları, qışla səviyyələrini və diplomatik imkanları aça bilər."],
	["HƏRƏKƏT — xəritəni idarə et", "Öz bölməni seçdikdə işıqlanan xanalar gedə biləcəyi yerlərdir. Dağlıq ərazi hərəkəti məhdudlaşdıra bilər; yollar və keçidlərdən yararlan. Düşmən ərazisinə girməzdən əvvəl münasibətləri və mümkün döyüş nəticəsini yoxla."],
	["DÖYÜŞ — hücum və müdafiə", "Düşmənin durduğu xananı seçilmiş öz qoşununla hədəflə. Hücum əsgərə yox, xanaya edilir: sıran çatanda orada hansı düşmən varsa, o vurulur. Hücumdan əvvəl paneldə təxmini vuracağın və alacağın zərəri yoxla. Can, hücum, müdafiə, hərəkət və məsafə göstəriciləri qoşunların rolunu müəyyən edir. Şəhər və ərazi müdafiəsini nəzərə al."],
	["ŞƏHƏRİ TUT — zəbt qaydası", "Düşmən şəhərinə daxil olmaq kifayət deyil: uyğun qoşun şəhərdə bir tur yerində qalmalı və həmin tur hücum etməməlidir. Şərt ödənəndə şəhəri tut əmri görünür. Zəbt edilmiş şəhər iqtisadiyyatını və müdafiəsini bərpa et."],
	["DONANMA — liman və gəmilər", "Dəniz xəritəsində liman və uyğun texnologiyalar donanma qurmağa kömək edir. Gəminin yük tutumunu yoxla; quru qoşununu yaxın gəmi ilə mindir, sahilə yaxınlaş və uyğun xanada endir. Gəmini təkmilləşdirmək mümkündürsə, gəmi panelində həmin əmri seç."],
	["BAZAR — resurs mübadiləsi", "Bazar tikildikdən sonra onun panelində resursları bir-biri ilə dəyişə bilərsən. Mübadilə məzənnəsini panel göstərir. Bazarın digər bazar və şəhərlərlə yol/şəhər əlaqələri də vacibdir; şəbəkəni genişləndir."],
	["DİPLOMATİYA — xalqlarla münasibətlər", "Diplomatiya ekranında tanıdığın xalqları və münasibətləri gör. Elçilik texnologiyası təkliflərə, Müqavilə/ittifaq texnologiyası ittifaqa imkan aça bilər. Sülh, ittifaq, ticarət təklifi, hədiyyə, tələb/ultimatum və müharibə elan etmə seçimləri mövcuddur. Təkliflər qarşı tərəfin cavabını gözləyir."],
	["BASQIN — kəndli və binalara zərbə", "Uyğun mövqedə olan qoşunla düşmən kəndlisinə hücum edə, binanı yandıra və ya dağıda bilərsən. Basqın hədəfləri qoşunun mövqeyindən, məsafədən və binanın xüsusiyyətindən asılıdır. Bu əmrləri verməzdən əvvəl nəticəni və geri çəkilmə yolunu düşün."],
	["QƏLƏBƏ — oyunun sonu", "Qələbə şərti seçilmiş oyun rejimindən asılıdır: xal hədəfi və ya fəth. Xal, şəhər, texnologiya, ordu və iqtisadiyyat göstəricilərini statistika ekranından izlə. Hamı planını verir, sonra hərəkət, hücum və zəbt sıra ilə baş verir. Sıra oyunun əvvəlində püşklə təyin olunur və hər tur bir addım dəyişir: A-B-C, B-C-A, C-A-B."]
]


## -1 = the start card; 0… = the guide's chapter being read
var _selected := -1


func _ready() -> void:
	Data.ensure()
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	# "İQTİSADİYYAT — əsas resurslar": the part before the dash is the chapter, the rest its title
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
