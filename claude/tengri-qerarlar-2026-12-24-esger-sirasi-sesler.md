# Əsgər sırası, kral səsi, hərəkət səsləri – 2026-12-24

Telefonda (SM-S931B, v1.0.2453) 19-cu turda yoxlanıb. Branch: `fix/esger-sirasi-kral-sesi`.

## Düzəldildi

| Xəta | Düzəliş | Fayl |
|---|---|---|
| Şəhərdə əsgər düymələri araşdırmaların öyrənilmə ardıcıllığı ilə düzülürdü (Atlı → Nizəçi → Oxçu), hər oyunda sıra dəyişirdi | Hər yerdə bir sıra: Mühafizəçi, Piyada, Nizəçi, Oxçu, Atlı, Atlı oxçu, Mancanaq, xüsusi əsgər, gəmilər. Mühərrikə toxunulmayıb, yalnız görünüş | `army_view.gd` (`in_order`), `tile_panel.gd`, `game.gd` |
| "Öz ordun" və hökmdar məlumatında Mühafizəçi gəmilərdən sonra idi | Quru əsgərlərinin əvvəlində (xüsusi əsgər "Öz ordun"da yenə ən üstdədir) | `army_view.gd`, `ruler_sheet.gd` |
| "Qoşun" sətri ilə növbəti əsgərə keçəndə yeriyən əsgər siyahının sonuna düşürdü, `u100` `u24`-dən əvvəl gəlirdi | Sıra dəyişmir, yeriyənlər ötürülür | `game.gd` (`_next_of`, `_ready_units`) |
| Krala oxşayan xüsusi əsgər (Bəhri Məmlükü) "Ready for orders!" deyirdi | Kral, sərkərdə və kralın xüsusi əsgəri (`royal_*`) susur | `game.gd` (`select_tile`) |
| Tur keçəndən sonra "Turu bitir" düyməsi işləsə də, ilk toxunuşa qədər solğun qalırdı | Rəng düymənin yeni vəziyyətinə görə hesablanır | `game.gd` (`_refresh`) |

## Not: hərəkət səsləri (Ramil, 24 dekabr) – hələ edilməyib

Hər qoşun hərəkət edəndə öz səsini çıxarmalıdır (`sound.gd`, `move_name`):

| Qoşun | İndi | Lazımdır |
|---|---|---|
| At | `horse_move` | var |
| Fil | `elephant_move` | var |
| Dəvə | `camel` | var |
| Gəmi | `ship_move` | var |
| Top, mancanaq | `step` (adi addım) | **yeni səs**: təkər cırıltısı, ağır arabanın yerdə sürünməsi |

## Düzəldildi (2-ci hissə, Ramil: "xətaları düzəlt, github-a at")

| Xəta | Düzəliş | Fayl |
|---|---|---|
| Kompüterin kralı öz qışlasının üstündə dayanırdı, dolu qışlada əsgər hazırlanmır: 12×12 oyunda 20 tur 1 şəhər, 0 əsgər | Kral qışlaya çıxmır, qışladadırsa oradan düşür (şəhərə də qayıtmır). **İki mühərrikdə**, conformance yenilənib. Onlayn oyun üçün server deploy lazımdır | `src/game/ai.ts`, `godot/engine/ai.gd` |
| Telefonun "Geri" düyməsi bütün oyunu bağlayırdı | Ən üstdəki ✕ və ya "‹" kimi işləyir; oyunda əvvəl seçimi götürür, sonra menyunu açır; yalnız ana ekranda oyundan çıxır. Bağlanan yeni pəncərə düyməsinə `set_meta("back", true)` yaz | `app.gd` (`go_back`), `game.gd` (`on_back`) |
| Şəhərin arxasındakı xanaya toxunmaq çətin idi | Toxunuşu şəhərin düzbucaqlısı yox, şəklinin dolu hissəsi tutur. Damın tam arxası yenə şəhəri seçir (qəsdən: əvvəlki xəta geri qayıtmasın) | `map2d.gd` (`town_shows`), `game.gd` (`pick_tile`) |
| Yeriyən əsgər üstündən keçdiyi xananın toxunuşunu tuturdu | Yeriyən əsgər getdiyi xanada sayılır | `game.gd` (`pick_tile`) |
| Ana ekranda "Today's reward: +10 QUT" çərçivədən çıxırdı | Yazının eni çərçivəyə görədir | `home.gd` |
| "Back in 1 turns" | `n` = 1 olanda `1 …` açarı (varsa) götürülür: "Back in 1 turn"; 11 dildə | `i18n.gd`, `shared/i18n/*.json` |

Yeni testlər: `back_key.tscn`, `click_pick`-ə yeriyən əsgər və şəhər şəkli, `rules-test`-ə kral və qışla, `run_tests`-ə tək say. Hamısı kompüterdə yoxlanıb, telefonda hələ yox.

## Görünüş: kompüter və telefon (Ramil: "ikonlardan tutmuş hər şeyə bax")

| Nə idi | İndi | Fayl |
|---|---|---|
| Kompüterdə şəhərə basanda QOŞUN hissəsi alt zolaqda itirdi (~8%) | Zolağın 1/3-i, qızılı haşiyə, böyük kartlar: şəkil, ad, qiymət. Mühafizəçi də buradadır, bağlı əsgərlər qıfılla durur, basanda səbəbi deyir | `game.gd` (`_refresh_unit_bar`, `_locked_type_btn`), `tile_panel.gd` |
| Araşdırma ağacı birinci açılışda ekrandan kənarda qalırdı (kompüterdə boş, telefonda yuxarıda) | Oyunçu toxunana qədər kralın ətrafında mərkəzdə durur | `tech_tree.gd` |
| Kompüterdə ana ekranın kiçik düymələri MAĞAZA-nın üstünə minirdi | İki sıra | `home.gd` |
| Bina qeydi başlıqda kəsilirdi | Düymələrin altında, tam sətir | `tile_panel.gd` |
| Yazılar oyma çərçivənin kənarına dəyirdi | Kənar boşluqları artırılıb | `yurt.gd`, `ui_kit.gd`, `tile_panel.gd` |
| Telefonda kəndli / qoşun / gəmi kartı xırda idi | ~1,4 dəfə böyük | `game.gd` (`_pop_card_body`) |

## Kompüter rəqibi oyunun əvvəlində ilişmir

- **Nə idi:** ətrafında meyvə və heyvan olmayan rəqib taxtasını qışlaya, qızılını Atçılığa xərcləyirdi. İş yeri və kəndli qalmırdı, gəliri yalnız qızıl olurdu. 12×12 Pangeya, 72 dövlət, ilk 10 tur: asan / normal / xan səviyyəsində 9 dövlət heç kəndli yetişdirmirdi.
- **İndi:** kəndlisi və iş yeri olmayan rəqib əvvəl iş yeri açan araşdırmanı edir (birinci odunçu daxması: yalnız yemək tutur), iş yerinin taxtasını və birinci kəndlinin yeməyini saxlayır, qışla və əsgər ondan sonra gəlir. Meyvəsi və ya heyvanı olan başlanğıclarda qışla yenə birinci turda tikilir. Pangeya, Arxipelaq və Quraqlıqda ilişən: 0.
- **Çətinlik** (`difficulty.ts`, 24 oyun, "insan" qələbəsi, əvvəl → sonra): asan 7 → 10, normal 0 → 1, çətin 0 → 0. Oyun çətinləşmədi.
- **Fayllar:** `src/game/ai.ts`, `godot/engine/ai.gd`, test `scripts/rules-test.ts`. Onlayn oyunda deploy-dan sonra işləyir.
