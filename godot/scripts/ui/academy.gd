class_name AcademyScreen
extends Control

## Reference library for the game's major systems. The guided tutorial remains a separate,
## action-based first-game experience started from this screen.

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
	["DÖYÜŞ — hücum və müdafiə", "Düşmən bölməsini seçilmiş öz qoşununla hədəflə. Hücumdan əvvəl paneldə təxmini vuracağın və alacağın zərəri yoxla. Can, hücum, müdafiə, hərəkət və məsafə göstəriciləri qoşunların rolunu müəyyən edir. Şəhər və ərazi müdafiəsini nəzərə al."],
	["ŞƏHƏRİ TUT — zəbt qaydası", "Düşmən şəhərinə daxil olmaq kifayət deyil: uyğun qoşun şəhərdə bir tur yerində qalmalı və həmin tur hücum etməməlidir. Şərt ödənəndə şəhəri tut əmri görünür. Zəbt edilmiş şəhər iqtisadiyyatını və müdafiəsini bərpa et."],
	["DONANMA — liman və gəmilər", "Dəniz xəritəsində liman və uyğun texnologiyalar donanma qurmağa kömək edir. Gəminin yük tutumunu yoxla; quru qoşununu yaxın gəmi ilə mindir, sahilə yaxınlaş və uyğun xanada endir. Gəmini təkmilləşdirmək mümkündürsə, gəmi panelində həmin əmri seç."],
	["BAZAR — resurs mübadiləsi", "Bazar tikildikdən sonra onun panelində resursları bir-biri ilə dəyişə bilərsən. Mübadilə məzənnəsini panel göstərir. Bazarın digər bazar və şəhərlərlə yol/şəhər əlaqələri də vacibdir; şəbəkəni genişləndir."],
	["DİPLOMATİYA — xalqlarla münasibətlər", "Diplomatiya ekranında tanıdığın xalqları və münasibətləri gör. Elçilik texnologiyası təkliflərə, Müqavilə/ittifaq texnologiyası ittifaqa imkan aça bilər. Sülh, ittifaq, ticarət təklifi, hədiyyə, tələb/ultimatum və müharibə elan etmə seçimləri mövcuddur. Təkliflər qarşı tərəfin cavabını gözləyir."],
	["BASQIN — kəndli və binalara zərbə", "Uyğun mövqedə olan qoşunla düşmən kəndlisinə hücum edə, binanı yandıra və ya dağıda bilərsən. Basqın hədəfləri qoşunun mövqeyindən, məsafədən və binanın xüsusiyyətindən asılıdır. Bu əmrləri verməzdən əvvəl nəticəni və geri çəkilmə yolunu düşün."],
	["QƏLƏBƏ — oyunun sonu", "Qələbə şərti seçilmiş oyun rejimindən asılıdır: xal hədəfi və ya fəth. Xal, şəhər, texnologiya, ordu və iqtisadiyyat göstəricilərini statistika ekranından izlə. Eyni vaxtlı əmrlərdə hamı planını verir, tur həll olunanda nəticələr birlikdə tətbiq edilir."]
]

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

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	page.add_child(header)
	var back := UiKit.button("‹", func(): App.go("home"), "second")
	back.custom_minimum_size = Vector2(58, 54)
	header.add_child(back)
	var title := UiKit.title(I18n.t("Təlim"), 30, UiKit.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)

	var start := UiKit.menu_button(UiKit.art("m_compass"), I18n.t("Başlayaq!"), func(): App.start_tutorial(), true)
	start.custom_minimum_size.y = 70
	page.add_child(start)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	page.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	if _selected < 0:
		body.add_child(UiKit.title(I18n.t("Təlim"), 23, UiKit.GOLD))
		var grid := GridContainer.new()
		var wide := get_viewport_rect().size.x >= 900.0
		grid.columns = 2 if wide else 1
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		body.add_child(grid)
		for i in LESSONS.size():
			var lesson: Array = LESSONS[i]
			var b := UiKit.button(I18n.t(lesson[0]), func(): _selected = i; _build(), "second")
			b.custom_minimum_size = Vector2(0, 64)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 17)
			grid.add_child(b)
	else:
		var lesson: Array = LESSONS[_selected]
		body.add_child(UiKit.title(I18n.t(lesson[0]), 24, UiKit.GOLD))
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, 16, UiKit.LINE))
		body.add_child(panel)
		var pad := MarginContainer.new()
		for edge in ["left", "right", "top", "bottom"]:
			pad.add_theme_constant_override("margin_" + edge, 16)
		panel.add_child(pad)
		var description := UiKit.label(I18n.t(lesson[1]), 19, UiKit.TEXT)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pad.add_child(description)

		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 10)
		body.add_child(actions)
		var back_to_list := UiKit.button(I18n.t("Geri"), func(): _selected = -1; _build(), "second")
		back_to_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(back_to_list)
		if _selected + 1 < LESSONS.size():
			var next := UiKit.button(I18n.t("Davam"), func(): _selected += 1; _build(), "main")
			next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(next)
