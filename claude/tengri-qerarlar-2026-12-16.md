# Tengri qərarları, 2026-12-16

## Xana əsgərlərə nisbətən böyüdü (Ramilin qərarı)
- Məqsəd: kiçik xanada fil çox böyük görünürdü. Xana əsgərlərə nisbətən 1⅓ dəfə böyük olmalıdır (əsgərlər üçün 96×48 xana), fil piyadanın 1.6, atlı 1.2 qatı.
- Necə edildi: xəritənin öz ölçüsü (`MapArt.TW/TH` = 72×36) dəyişmədi. Əvəzinə bütün əsgər (şəkil, işıq, bayraq, can zolağı) 3/4 ölçüdə çəkilir: `UnitView2D.TILE_GROWTH = 4/3`, `scale = 1 / TILE_GROWTH`. Belə yollar, sərhədlər, şəhər adları və kamera əvvəlki kimi qalır.
- Ölçü pillələri (`unit2d.gd`): piyada 0.85, atlı 0.85×1.2 = 1.02 (əvvəl 1.15), fil 0.85×1.6 = 1.36 (əvvəl 1.35), top/mancanaq 1.1 dəyişmədi. Sadə fiqurlarda limit (`SIMPLE_SCALE_MAX`) filə bərabər oldu, fil orada da piyadanın 1.6 qatıdır.
- Kamera: `MAX_ZOOM` 2.2 → 2.9, əsgərlərə əvvəlki qədər yaxından baxmaq olsun.
- Fayllar: `godot/scripts/unit2d.gd`, `godot/scripts/map_camera.gd`. Yalnız görünüşdür: qaydalar, server, conformance dəyişmir, deploy lazım deyil.

## Əsgərlər xananın ortasında (Ramilin qərarı)
- Əvvəl əsgərin işığı xananın ortasından 7 piksel aşağıda idi, əsgər xananın aşağı küncünə yaxın dururdu.
- İndi işıq xananın tam ortasındadır (`LIGHT_AT = (0, 0)`), əsgər onun üstündə durur (`FEET_Y` 9 → 2). Kral şəkli, kral nişanı, can zolağı və gəmidəki əsgər sayı da eyni qədər (7 piksel) yuxarı qalxdı.
- Bina, şəhər, meşə, dağ və heyvan şəkilləri onsuz da xananın ortasına bağlıdır (`atlas.json` ox/oy, `CITY_Y_ANCHOR`), onlar dəyişmədi.
- Fayl: `godot/scripts/unit2d.gd`.

## Android ikonu və açılış ekranı: loqo eyni qaldı (Ramilin qərarı)
- Ramil loqonun dəyişməməsini istədi. Yeni ikon çəkilmədi, yalnız kəsilmə və açılışdakı görünüş düzəldi.
- Səbəb: Android presetlərində `launcher_icons/*` boş idi, Godot bütün kvadrat `icon.png`-ni adaptive ikonun ön qatı edirdi və telefon maskası kənarları kəsirdi ("ENGR"). Açılışda `boot_splash/fullsize=false` (4.7-də `stretch_mode=0`) 512 px kvadrat ikonu ortada kiçik göstərirdi.
- İndi: `godot/art/brand/icon_fg_432.png` (bütün loqo 432-nin 270 px-nə sığır, hər maskada görünən hissənin içində), `icon_bg_432.png` (ikonun öz tünd göyü), `splash.png` (loqo öz ölçüsündə, şəffaf 900×900, arxada yumşaq işıq).
- `project.godot`: `boot_splash/image=res://art/brand/splash.png`, `boot_splash/stretch_mode=1` (Keep: ekrana sığdırır). `export_presets.cfg` (Android və Android AAB): `launcher_icons/*`, `splash_screen/background_color` açılışla eyni göy. Android 12+ sistem açılışı ön qatı götürür, o da artıq kəsilmir.
- Yenidən qurmaq: `python3 scripts/make-android-icon.py`. Windows (`icon.ico`), Web və menyu loqosu dəyişmədi.
- Real telefonda hələ yoxlanmayıb.

## Rəqiblərin turunda oyundan çıxanda çökmə

- 50 turluq oyunda tapıldı: kompüterlər düşünərkən "Əsas menyu" basılanda oyun ekranı silinirdi, AI thread-i isə işləməyə davam edirdi ("Thread destroyed without completion", sonra double free / Aborted).
- Qərar: `game.gd` `_exit_tree`-də thread-i gözləyir (hər çıxış yolu üçün sığorta). "Əsas menyu" isə `_leave()` ilə əvvəl saxlayır, "Rəqiblər düşünür…" göstərib thread bitənə qədər ekranı açıq saxlayır, sonra çıxır. Həmin turun nəticəsi atılır; qayıdanda tur saxlanmış vəziyyətdən yenidən oynanır.
- Test: `tests/leave_mid_round.tscn` (köhnə kodda 2 yoxlama düşür).
