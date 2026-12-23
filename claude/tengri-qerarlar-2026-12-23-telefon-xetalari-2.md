# Telefon testində tapılan xətalar (2-ci tur) – 2026-12-23

Eyni 20×20 oyun telefonda (SM-S931B, v1.0.2432 → 1.0.2436) 16-cı turdan 19-cu tura qədər oynanıb. Branch: `telefon-xetalari-2`.

| Xəta | Düzəliş | Fayl |
|---|---|---|
| Hücum planında öz əsgərimiz cavab zərbəsindən ölürdü (7 can → 25 canlı sərkərdəyə), amma mesaj bunu demirdi, əsgər sadəcə xəritədən itirdi | "⚠ cavab zərbəsindən sənin əsgərin həlak olacaq (↩ ilə geri al)", ölmürsə "cavab zərbəsi: N" | `game.gd` (`order`) |
| "Sıran" ("bu tur neçənci hərəkət edirsən") ingiliscə "Your place" idi, reytinq kimi oxunurdu (2-ci olan "4/4" görürdü) | "Turn order" və digər dillərdə uyğun söz | `shared/i18n/*` |
| Hökmdarın kartında "SƏRKƏRDƏ / COMMANDER" yazılırdı | "HÖKMDAR / RULER" | `tile_panel.gd` (`unit_caption`) |
| Hökmdar ölü ikən şəhər/torpaq düymələri (Kəndli, Milis, tikinti) adi görünürdü, yalnız basanda imtina gəlirdi | Düymələr boz, altında "☠ Hökmdarın ölüb: N tur sonra qayıdır…" | `tile_panel.gd` (`_leaderless`) |
| Hökmdar ölü ikən araşdırma ağacında "Öyrən" heç nə etmirdi (imtina pəncərənin arxasında qalırdı) | Düymə boz + səbəb; qızıl çatmayanda da "Qızıl çatmır: 🪙6 / 11" | `screens.gd` (`research`) |
| Əsgər kartında "HP 10 (0) · ATK 2 (0) …" – mötərizədə həmişə 0 | Yalnız standart əsgərdən fərqlənən dəyər göstərilir, fərq yoxdursa sətir gizlənir | `tile_panel.gd` |
| Hücum etmiş əsgərdə "hərəkət edib" yazılırdı | "hücum edib" | `tile_panel.gd` |
| "0/0 Gəmi" sətrinə basanda heç nə olmurdu | "Gəmin yoxdur: sahildə Liman tik…" (əsgər üçün də) | `game.gd` (`_next_of`) |
| Dil siyahısında "Bahasa Indo…" kəsilirdi | Uzun ad kiçik şriftlə, boş ✓ yeri tutmur | `ui_kit.gd` (`lang_button`) |
| Reytinq siyahısı xəritəyə toxunanda və "Turu bitir"də açıq qalırdı | Xəritəyə toxunuş və tur sonu siyahını bağlayır | `game.gd` |
| Oyun ayarında "NO ALLIAN…" kəsilirdi | Uzun yazılı seçimlər qısa düymə rejiminə düşmür | `setup.gd` (`_pills`) |
| Çətinlik seçimində "NORM", "KHAG" kəsilirdi | Eyni (`_pills`), sekmələrdə kənar boşluq azaldı | `setup.gd`, `yurt.gd` |
| Hökmdar seçimində / Xüsusiyyətlər kartında bütün qoşuna +1 MÜD görünürdü (öyrənilməmiş Qulam mühafizəsindən) | Yalnız başlanğıc texnologiyaları sayılır, oyundakı "Ordu"ilə eynidir | `army_view.gd` |
| Kolleksiyada uzun adlar kəsilirdi ("ALEXANDER T…") | Uzun ad iki sətirdə, bir az kiçik şriftlə | `collection.gd` |
| Bütün hökmdarlar olanda mağaza yenə "Hər sandıqdan bir hökmdar çıxır" deyirdi | "Bütün hökmdarlar səndədir: sandıqdan yalnız Qut qayıdır…" (qırmızı) | `store_screen.gd` |
| Ana ekranda Gündəlik zəncir həmişə "0/7 gün, +10 QUT", mağazada isə "4-cü gün, +15" | Ana ekran serverin göndərdiyi `streak` sahəsini oxuyur (köhnə `daily` sahəsi artıq gəlmir) | `home.gd` |
| Liderlik cədvəlində "2st", "3th" | İngiliscə 1st/2nd/3rd, Azərbaycanca sait ahənginə görə (6-cı, 9-cu) | `leaderboard.gd` |
| "1 players" | "1 player" (ayrıca açar) | `home.gd` |

Düzəldilməyənlər (qərar lazımdır):
- Tanış olmadığımız xalqın adı "Tur 17 · birinci: Gürcüstan" bildirişində görünür, reytinqdə isə "Naməlum". Püşkdə bütün xalqlar onsuz da göstərildiyi üçün toxunulmayıb.
- Düşmən əsgəri dayanan öz xanamızda tikinti olur (mühərrik yoxlamır) – qayda qərarıdır, iki mühərrikdə birlikdə dəyişməlidir.
- Araşdırma təsvirlərində "1 daş baha" iki dəfə (təsvir + ⚠ sətri) – mətnlərin özündədir.
- Telefonda barmaq qalxandan sonra ipucu (tooltip) ekranda qalır ("Daily chain").
- Təxminən 600 kral əsgəri adı (məs. "Bəhri Məmlükü") tərcümə olunmayıb; bəzi əsgərlərin portreti yoxdur.
- Hökmdar ölü ikən gəlir +0 olur – bu qaydadır (`player_income`), xəta deyil.
- Ana ekranda açıq qapının yanında açıq rəngli düzbucaqlı ləkə.
