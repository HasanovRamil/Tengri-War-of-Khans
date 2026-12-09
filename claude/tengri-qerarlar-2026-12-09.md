# Tengri — qərarlar, 2026-12-09

Dostlar oyunda xəta gördüklərini dedilər. Bütün testlər işə salındı: qaydalar, 80 simulyasiya oyunu, Godot uyğunluğu, ekran testləri, lokal serverlə online və server smoke. Üstəlik yeni uzun test 4 tam oyunu (~290 tur) oynadı. Oyunda xəta və ya çökmə tapılmadı. Dostların gördüyü xətalar çox güman ki #93–#95-də düzəldilənlərdir.

Branch `fix/test-tapintilari`:

- **Online panel** (`godot/scripts/game.gd`, `_refresh_net`): tur vaxtı olanda "Yerini kompüterə ver" və "İdarəni geri al" paneli saniyədə ~2 dəfə yenidən qurulurdu. Ona görə toxunuş itə bilirdi. İndi panel yalnız məzmunu dəyişəndə qurulur (`_banner_sig`).
- **`layout.gd`**: ekran 40 px kənarlardan kiçik olanda `Rect2i` mənfi ölçü xətası verirdi. Bu, ekransız (headless) rejimdə çıxırdı.
- **3D prototipin qalıqları silindi**: `scripts/main.gd`, `scenes/main.tscn`, `tests/shots.*`. Onların asılı olduğu `camera_rig.gd` və `unit_view.gd` əvvəldən yox idi, ona görə kompilyasiya olunmurdu.
- **`tests/parse_check.gd`**: parse xətalı skript də `GDScript` kimi yüklənir. İndi `can_instantiate()` yoxlanır, yəni belə skript həqiqətən tutulur.
- **Testlər Windows-da da işləyir**:
  - şəkillər `%TEMP%`-ə yazılır, Linux və CI-də əvvəlki kimi `/tmp`-yə;
  - `tap_through` düyməni oyunçunun dilində axtarır və nəticəyə görə exit kodu qaytarır;
  - server smoke serveri `node --import tsx` ilə açır (`npx` Windows-da `.cmd` olduğu üçün açılmırdı).
- **Yeni `tests/soak_play.tscn`**: 4 oyun oynayır (AI, arxipelaq, 3 nəfərlik hotseat, fəth). Təsadüfi toxunur, düymələri basır, Geri edir, ekranları açır, arada save/load edir. Hər script/engine xətasını oyun və turu ilə yazır, xəta olsa exit 1 qaytarır. Oyunçunun öz save faylını sonda bərpa edir. CI-də `SOAK_ROUNDS=10` ilə işləyir.

## UI yenilənməsi (branch `feat/ui-yenilenme`)
Yeni şəkil çəkilmədən bütün menyu ekranları eyni dizayn qaydasına salındı.
- **Ana ekran:** qızılı düymə yalnız bir dənədir. Yadda saxlanmış oyun varsa "Davam et", yoxdursa "Kompüterə qarşı". Online və Bir telefonda/kompüterdə tünd lövhələrdir. Təlim, Mağaza və Profil bir sırada üç kiçik kafeldir (`UiKit.tile_button`). PC-də "Oyundan çıx" böyük lövhə deyil, səs ikonlarının yanında dəyirmi ikondur.
- **Naviqasiya:** yan və alt menyuda "Kolleksiya" → "Mağaza", "Parametrlər" → "Ayarlar", ana ekranla eyni adlar. Bütün ekranlarda geri düyməsi dəyirmi "←"-dir (`UiKit.back_button`); köhnə kvadrat "‹" qalmadı.
- **Seçim düymələri** (xəritə ölçüsü, dil, filtrlər): seçilmiş variant artıq qızılı dolğu deyil, qızılı haşiyə və qızılı yazıdır (`"tab_on"`). Qızılı dolğu yalnız ekranın əsas hərəkəti üçündür. Yeni düymə növləri: `"link"` (firuzəyi mətn) və `UiKit.segmented`.
- **Mağaza:** başlıq digər ekranlarla eynidir ("←", başlıq, "8 / 162 hökmdar"). Hökmdar panelindəki "Geri" düyməsi mağazadan çıxarırdı, silindi; "Al" yalnız alınmamış hökmdarda görünür. Telefonda hökmdar paneli ekranın ən çox ~45%-ni tutur və öz içində sürüşür (əvvəl bütün ekranı tutub siyahını gizlədirdi); paket təklifi hökmdarın altındadır.
- **Hesab:** mərkəzdə kart, nə üçün olduğu yazılır, Daxil ol / Qeydiyyat seçimi. Əsas düymə sahələrin dərhal altındadır, "Şifrəni unutmusan?" link kimidir.
- **Profil (telefon):** 5 statistika bir zolaqdadır (2 sütunda 5-ci kart tək qalırdı). **Online:** "Qoşul" ikinci dərəcəli düymədir.
- **Oyunu qur → Dövlətini seç (telefon):** uzun mağaza təklifi paneli ekrandan kənara itələyirdi. İndi mətn sətirə bölünür.
- **Test:** `godot/tests/nav_crawl.tscn` hər ekrandakı hər düyməyə basır və hara getdiyini yazır. `NAV_WIDE=1` kompüter pəncərəsi, `NAV_LANG=en` tərcüməsi olmayan mətnləri göstərir, `NAV_SHOTS_ONLY=1` yalnız şəkil çəkir; `TENGRI_SERVER` ilə daxil olub online ekranlarını da gəzir. `I18n.missing` testlər üçündür.

## Şəhər paneli (branch `feat/seher-paneli`)
- Ramilin istəyi: yalnız dizayn dəyişsin, iş qaydası olduğu kimi qalsın. Şəhər mərkəzinə toxunanda adam hazırlanır (Kəndli, Mühafizəçi…), başqa xanaya toxunanda həmin xanaya görə tikilir.
- İlk cəhd (Hazırla/Tik kartları, şəhər panelindən torpağa keçid) bu qaydanı dəyişmişdi, ona görə geri qaytarıldı. **Bu sistemi bir daha dəyişmə.**
- Qalan dəyişikliklər yalnız görünüşdür: düymələr bir az böyük, çatmayan resursun rəqəmi qırmızı. Panel PC-də ən çox 380 px qalxır (əvvəl 128 px idi). PC-də sağdakı düymə paneli uzanmır.
- **Profil:** "Premium" yalnız premium hesabda yazılır. Standart hesabda nə nişan, nə də "Premium üçün yüksəlt" düyməsi görünür.
