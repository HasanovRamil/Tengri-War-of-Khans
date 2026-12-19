# Tengri qərarları, 2026-12-19: bütün menyu ekranları yurd üslubunda

## İstək: «bu səhifələr bizdə var, sadəcə loqo öz köhnə loqomuz olacaq, bütün UI-ı yenidən düzəlt» (telefon və PC nümunələri)
- **Loqo:** nümunələrdəki canavar loqosu yox, oyunun öz köhnə loqosu (`godot/art/ui/logo.webp`).
- **Ümumi çərçivə:** yeni `godot/scripts/ui/yurt.gd` (`Yurt`): yurd fonu, «‹» geri və dişli düyməsi, qanadlı başlıq, oyma künclü panel, altda hörgülü zolaq (səs, musiqi, nailiyyətlər, ana menyu, bələdçi, versiya sətri), Qut kapsulu. `UiKit.nav_page` / `page` / `button` / `segmented` / `input` hamısı bunu işlədir, ona görə bütün menyu ekranları (ayarlar, dostlar, lobbi, nailiyyətlər, məxfilik, oyun qurma, akademiya) yurd üslubundadır.
- **Qrafika:** nümunələrdən kəsilib (`godot/art/ui/yt_*.webp`), yazılar silinib, kodda 4 dildə yazılır. Kəsmə skriptləri: `tengri-yurd/source/`.
- **Giriş və qeydiyyat:** nümunə kimi tablar, ikonlu sahələr, PC-də iki sütun, «Və ya», «Qonaq kimi oyna». Google düyməsi yoxdur (oyunda Google girişi yoxdur).
- **Ana səhifə və onlayn, PC:** nümunədəki geniş düzən (yalnız 16:10–2:1 ekranlarda; qalanlarında köhnə 9:16 sütun).
- **Profil:** «seçilmiş hökmdar» bloku yoxdur. Real məlumat: ad, səviyyə, XP, statistika (onlayn oyunlar, qələbələr, məğlubiyyətlər, qələbə faizi, davam edən, dostlar), kolleksiya (sahib olunan hökmdarlar), hesab hərəkətləri, nailiyyətlər. Dil seçimi Ayarlardadır.
- **Oyun qurma:** bölmələr yurd qutusunda, başlıqlar qanadlı; 4-ə qədər qısa seçim tab sırasıdır. Nümunədəki tək səhifəli düzən (hökmdar şəbəkəsi, nadirlik, 11-ci əsgər kartı) iqtisadiyyat PR-ı (#51) birləşəndən sonra edilir, çünki hökmdar seçimini o dəyişir. Ulduz reytinqi olmayacaq (nadirlik güc demək deyil). Dövlət seçimi ayrıca olmayacaq: hökmdar seçilir, dövlət ondan gəlir (#51 tərəfdə).
- **Mağaza:** bu PR-da toxunulmayıb; sandıq nümunələrinə görə #51-in üstündə edilir (şanslar və qiymətlər serverdən).
- **Test:** `godot/tests/yurt_shots.tscn` (5 ölçü, dil seçimi); CI siyahısına əlavə olundu.
- **Deploy:** server dəyişməyib. Yeni build (Android, Windows, Web) lazımdır.

## Oyun ekranı (HUD), araşdırma, diplomatiya, püşk: «özümüzdəkini təkmilləşdirək»
- Nümunədəki altıbucaqlı xəritə və rəssam üslubunda əsgərlər götürülmür: oyun kvadrat xanalarla qurulub (qaydalar, süni intellekt, onlayn). Xəritə olduğu kimi qalır.
- HUD: göy rənglər tünd-bürüncə keçdi, dişli düyməsi yurd medalyonu (`yt_gear_round`), əmr düymələri bürünc lövhə, alt zolağın hissələri (Qoşun, Sərkərdə, Şəhər) oyma künclü yurd qutusu. Məzmun oyunun özündəndir (4 resurs, əsgər göstəriciləri, əmrlər).
- Araşdırma ağacı: ulduzlu göy yerinə tutqun yurd içi, qanadlı başlıq, məlumat qutusu yurd qutusu. Ağac, budaqlar və qiymətlər dəyişməyib.
- Diplomatiya və püşk: yurd fonu, qanadlı başlıqlar. Hərəkətlər və məlumat dəyişməyib.
