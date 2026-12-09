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

## Eyni anda döyüş (branch `fix/eyni-anda-doyus`)
- **Problem:** dostların dediyi "turda rəqib kralını öldürdük, tur keçəndə sağ idi, yerindən də tərpənməmişdi". Turun həllində hücumlar oyunçu nömrəsi ilə gedirdi: p0-ın bütün hücumları birinci işləyirdi. Rəqib sənin hücum edəcək əsgərini qabaqcadan öldürür və ya yaralayırdı, planda öldürdüyün kral sağ qalırdı. Süni intellekt oyunlarında belə halların 68-dən 64-ü sonra gələn oyunçuda idi.
- **Qayda:** döyüş başlayanda sahədə olan hər vahid öz zərbəsini döyüşün əvvəlindəki gücü ilə vurur, həmin fazada düşmən zərbəsi onu yaralasa və ya öldürsə belə. Ölmüş vahid yaxınlaşa bilmir, cavab zərbəsi almır, boşalan xanaya keçmir. Hadisədə `fallen: true` olur. Kralı bu fazada ölən oyunçunun qalan hücumları da işləyir. `src/game/turn.ts` (`strike`) və `godot/engine/turn.gd` (`_strike`) birlikdə dəyişdi; conformance: 682 tur eynidir (onlarda 138 belə zərbə var).
- **Nəticə:** planda öldürülüb real turda sağ qalan halların sayı 68-dən 28-ə düşdü. Qalanlarının demək olar hamısında hədəf həqiqətən qaçıb.
- **Kəndli (ikinci şikayət):** tutulan kəndə eyni turda kəndli göndərmək köhnə kodda işləmirdi ("Burada kəndli işləyə bilməz"). #95 (1b5d571) bunu artıq düzəldib; dostlar onda #95-dən əvvəlki versiyada oynayırdılar. Online oyunda işləməsi üçün server deploy lazımdır.
- **Test:** `scripts/preview-vs-round.ts` planı (önizləməni) real turla müqayisə edir.

## İkinci cəhd: planda işləyən əmr itmir (branch `fix/eyni-anda-doyus`)
- **Problem:** Ramilin istəyi: "səbəb yoxdursa hamısı icra olsun, səbəb varsa olmasın". Turda əvvəl bütün hərəkətlər, sonra hücumlar işləyir; planda isə əmrlər oyunçunun yazdığı sırayla gedir. Ona görə planda işləyən əmrlər real turda itirdi. Rəqib heç nə etməsə belə, 20 süni intellekt oyununda 237 belə əmr itdi. Ən çox rast gələn hallar:
  - hücum edib irəli keçən əsgərin boşaltdığı xanaya öz əsgərini göndərmək (121);
  - yol bağlıdır (34);
  - boş qışla yoxdur (27);
  - qarət (19);
  - gəmiyə min, sonra üz (18).
- **Qayda:** öz başqa əmrinə görə alınmayan hərəkət, yerə enmə, qarət və gəmiyə minmə döyüşdən sonra oyunçunun sırası ilə bir də sınanır. Heç nə alınmayanadək təkrarlanır, zəbtdən sonra bir dəfə də.
  - İkinci cəhd yalnız oyunçunun öz planında (planPreview) işləmiş əmrlərə verilir. Planda da alınmayan əmr dərhal öz səbəbi ilə rədd olunur.
  - Səbəb rəqibdirsə (sahildə rəqib əsgəri, müttəfiq vahid), əmr ikinci cəhd almır.
  - İki fərqli oyunçu ikinci cəhddə eyni xanaya getmək istəsə, heç biri getmir.
  - İkinci cəhddəki hərəkət yalnız boş xanaya, boş yolla gedir: dolama yol da, döyüş də yoxdur. Bu turda hazırlanan və siyahıda sonra hərəkət edən öz əsgərlərin yolu bağlamır.
  - Gəmiyə minəndən sonra yazılan gəmi hərəkəti minmədən sonra işləyir.
  - Kod: `src/game/turn.ts` (`retries`, `retryMove`, `failsInPlan`) və `godot/engine/turn.gd` (`_retry_move`, `_fails_in_plan`). Conformance: 672 tur eynidir.
- **Nəticə:** itən əmrlər 237-dən 0-a düşdü (`scripts/preview-vs-round.ts 20`). rules-test-ə 5 yoxlama əlavə olundu.
