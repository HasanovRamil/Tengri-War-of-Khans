# Tengri — qərarlar, 2026-12-15

Branch `qa/ui-va-oyun-duzelisleri`. Server deploy edilib (Ramil, 15 dekabr): nailiyyətlər və profil sayğacı canlı serverdə işləyir. Bütün ekranlar telefon (540×1170) və PC (1280×800) ölçüsündə, 4 dildə yoxlandı. Massiv xəritədə (32×32) 8 bota qarşı oyunlar oynandı.

## Dil seçimi (UI)
- Yeni ortaq komponent: `UiKit.lang_button` / `UiKit.lang_grid`. Dil kodu nişanı (AZ/TR/EN/RU), dilin öz adı, seçilmiş dildə qızılı çərçivə və ✓.
- Ana menyunun dil pəncərəsi yenidən quruldu: qlobus, başlıq, ✕ düyməsi. Profildə PC-də 4 sütun adları kəsirdi ("Azə"), indi 2 sütundur.
- Dil Ayarlar pəncərəsinə də əlavə olundu. Səs düymələri iri qızılı düymələr əvəzinə açar (switch) sətirləri oldu. Ayarlar alçaq PC pəncərəsində sürüşür (scroll).

## Digər ekranlar
- Profil: hökmdar portretləri yarıdan kəsilirdi, indi telefonda 6, PC-də 9 dar kart. "Hesabı sil" sona keçdi.
- Mağaza və "Xüsusiyyətlər": səviyyə adı/mətni, üstünlüklər, zəif tərəf seçilmiş dildə (`I18n.civ_levels`, `I18n.civ_weakness`). Əvvəl Azərbaycanca qalırdı.
- Mağaza: hamısı alınanda boş səhifə əvəzinə bütün dövlətlər görünür, üstdə qeyd var.
- `art/flags/*.png.import` (53 fayl) silindi: png-lər çoxdan webp olub. Mağaza png-ni əvvəl axtarıb xəta verirdi.
- `Net.call_api`: server HTML qaytaranda (404, proksi) JSON xətası çıxmır.

## Yaddaş: replay kadrları (Massiv xəritədə 600 MB)
- `turn.gd` `snap`: hər hadisədə bütün vəziyyətin tam surəti saxlanırdı. İndi dəyişməyən əsgər, şəhər, oyunçu və xana əvvəlki kadrla paylaşılır, `lastEvents` kadrda saxlanmır.
- 9 oyunçu, 32×32: 530 MB → 73 MB (yalnız mühərrik), oyun ekranında 560 əsgərlə ~150 MB. Tur da daha sürətlidir. Conformance: 18 oyun, 653 tur, hamısı eyni (qaydaya toxunulmayıb).

## Məğlub olan oyunçu
- Əvvəl: insanın şəhəri qalmayanda oyun heç nə demirdi, boş xəritədə "Turu bitir" basmalı idi.
- İndi: "Məğlub oldun" ekranı (kim aldı, statistika). "Sona qədər izlə" turları özü oynadır, "Ana ekran" yaddaşı silir. Bir telefonda hamı məğlub olanda da işləyir (əvvəl `_humans(state)[0]` boş massivdə xəta verərdi). Tərcümələr tr/en/ru.

## Açıq qalanlar
- **Ayrı PR (Ramilin qərarı):** gec oyunda tur yavaşdır: 32×32, 9 dövlət, 500+ əsgər. PC-də 7–10 san, telefonda çox olacaq. Profil: `updateExplored` (hər əmrdən sonra bütün görmə yenidən hesablanır) vaxtın ~40%-i.
- Xal limiti 5000 Massiv xəritədə ~20–23 turda bitir. Xəritə ölçüsünə görə limit düşünülə bilər (balans qərarı).
- Ölmüş oyunçu ilə yüklənmiş oyunda (pəncərəli test) bəzən əsas axın donur. Köhnə kodda da var, səbəbi tapılmadı.

## Testlər
- Yeni `tests/qa_shots.tscn`: hər ekran və pəncərənin şəkli, `QA_WIDE=1`, `QA_LANG=en`, istəyə görə `QA_LOGIN`/`QA_PASSWORD`.
- `soak_play`: `SOAK_GAME=massive` (32×32, 8 bot, vaxt və yaddaş ölçüsü), `SOAK_WIN=conquest`.

## Əsgər yolda dayananda səbəb deyilir
- `move_check` testi 2397 hərəkət əmrində iki səssiz hal tapdı (~0,3%): yol bağlanıb əsgər yaxına qədər gedir; hücum hədəfə doğru gedir, çatmır.
- Hərəkət hadisəsinə `short: 'blocked' | 'far'` əlavə olundu (`turn.ts` `markShort`, `turn.gd` `_mark_short`). Turdan sonra oyunçuya "Yol bağlı idi…" / "Hədəfə çatmadı…" deyilir, əsgərə toxunanda da görünür. Conformance fixture yeniləndi, `rules-test` testi əlavə olundu. **Server deploy lazımdır.**

## Ordu məlumatı yalnız öz ordundur (Ramilin qərarı)
- Müttəfiq və rəqib ordularının siyahısı və sayı çıxarıldı. Ekran: öz əsgərlərim növə görə (say, güc, can), altında Qışlada hər əsgərin qiyməti.
