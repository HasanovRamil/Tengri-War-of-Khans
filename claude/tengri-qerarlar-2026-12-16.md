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

## Hərəkət xətaları: iki əsgər bir xanada, gəmi körpüdə, Hun vur-qaç
- **İki əsgər bir xanada.** Səbəb `resolveRound`-dakı qrup budağı idi: eyni xanaya gedən bütün əmrlər bir hökmdarın olduğu üçün "hamısı müttəfiqdir" sayılırdı və hamısı xanaya yerləşirdi. Plan da ikinci əmri buraxırdı (birinci qısa düşəndə xana boş görünürdü). İndi bir xanaya oyunçunun öz sırasında birinci gələn əmr gedir, o biriləri ikinci cəhdə qalır və alınmasa "Xana başqa vahid tərəfindən tutulub" xətası alır. `resolveSingle` xanada canlı duran vahidi də yoxlayır.
- **Gəmi körpüdə.** Dəniz vahidi yolu olan su xanasına (körpüyə) girə bilirdi, körpü də gəminin altında tikilə bilirdi. İndi gəmi körpüyə girmir (körpülü xanadan keçə də bilmir), körpü gəmi olan xanada tikilmir, körpüdə liman və balıqçılıq tikilmir, köhnə yaddaşda körpüdə qalan gəmi `refloatShips` ilə ən yaxın boş suya keçir.
- **Hun / Zənburək vur-qaç.** Plan "vur, sonra get" göstərirdi, server isə əvvəl hərəkəti işlədib hücumu "Hədəf uzaqdadır" ilə ləğv edirdi. İndi həmin vahidin sonradan hərəkət əmri varsa hücum hökmdarın hərəkətindən əvvəl vurulur.
- Testlər: `scripts/rules-test.ts`-ə yeni yoxlamalar; `scripts/conformance.ts`-ə 3 "qarışıq" oyun (təsadüfi insan əmrləri, eyni xanaya iki əmr). `scripts/invariants.ts`: oyunun vəziyyətini yoxlayan fuzz (iki vahid bir xanada, gəmi körpüdə, mənfi kəndli və s.), `PLANCHECK=1` planı turla müqayisə edir.
- Fayllar: `src/game/turn.ts`, `src/game/rules.ts`, `godot/engine/turn.gd`, `godot/engine/rules.gd`. Qayda dəyişikliyidir: birləşəndən sonra deploy lazımdır.
- Hələ düzəlməyib (plan ilə tur arasında fərq): plan bağlı yolda "mümkün qədər yaxına" gedir, server "Yol bağlıdır" deyir; hücumda yaxınlaşma yolu sıradan asılı olaraq başqa xana seçə bilir; zəncirvari hərəkətdə plan xananı dolu görür, server isə keçirir.

## Şəhər adları hamıda eyni boz lövhədə, şəhərlərdə kiçik dalğalanan bayraq (Ramilin qərarı)
- PR #25-dəki rəngli adlar (öz yaşıl, müharibə qırmızı, sülh ağ) geri götürüldü: Ramil adların hamıda bir rəngdə olmasını istədi.
- İndi hər şəhərin adı eyni şəffaf boz lövhədədir (`MapLabels.PLATE_BG`), yazı ağ, yüngül tünd konturla; kənar zəif ağ xətdir. Ulduz, zəncir və səviyyə nişanı dəyişmədi.
- Şəhərin kimə aid olduğunu bayraq göstərir: sahibi olan hər şəhərdə millətin bayrağı (`art/flags/<civ>.webp`) dalğalanır. Ramil əvvəl böyük bayraq gördü, "o boyda olmasın" dedi və üç variantdan "kiçik, dalğalanan"ı seçdi: köhnə üçbucaq bayraq ölçüsündə (dirək 26, parça 14×9.5, paytaxtda 1.2 qat), düzbucaqlı və tərpənən. Sahibsiz kəndlərdə bayraq yoxdur.
- Necə: yeni `godot/scripts/map_flags.gd` (`MapFlags`, xəritənin uşağı, z 1: şəkillərin üstündə, əsgərlərin və adların altında). Dirəklər bu node-da, parça ayrıca uşaq node-da 10 zolağa bölünüb shader ilə (`TIME`) tərpənir, ona görə xəritə dalğa üçün yenidən çəkilmir. `map2d.gd`-dəki köhnə kiçik üçbucaq şəhər bayrağı silindi (binaların bayraqları qaldı).
- Test: `tests/city_look_shots.tscn` (bayraq hər sahibli şəhərdə, paytaxtınkı bir az böyük, piksellər zamanla dəyişir, lövhə boz, rəng məntiqi yoxdur), CI-də `tests.yml` və `godot-build.yml`-a əlavə olundu.
- Yalnız görünüşdür: qaydalar, server, conformance dəyişmir, deploy lazım deyil.

## Rəqiblərin turunda oyundan çıxanda çökmə

- 50 turluq oyunda tapıldı: kompüterlər düşünərkən "Əsas menyu" basılanda oyun ekranı silinirdi, AI thread-i isə işləməyə davam edirdi ("Thread destroyed without completion", sonra double free / Aborted).
- Qərar: `game.gd` `_exit_tree`-də thread-i gözləyir (hər çıxış yolu üçün sığorta). "Əsas menyu" isə `_leave()` ilə əvvəl saxlayır, "Rəqiblər düşünür…" göstərib thread bitənə qədər ekranı açıq saxlayır, sonra çıxır. Həmin turun nəticəsi atılır; qayıdanda tur saxlanmış vəziyyətdən yenidən oynanır.
- Test: `tests/leave_mid_round.tscn` (köhnə kodda 2 yoxlama düşür).
