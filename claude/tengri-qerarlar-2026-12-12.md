# Tengri — qərarlar, 2026-12-12

## Dövlət seçimində yalnız alınan krallıqlar, mağazada yalnız alınmayanlar (branch `store/sahib-olunan-krallar`, PR #130-un üstündə)
- Ramilin istəyi: kompüterə qarşı və onlayn oyunda bütün 54 dövlət görünməsin, yalnız oyunçunun öz krallıqları (pulsuz 14 + alınanlar) görünsün; altında mağazaya keçid olsun. Mağazada isə alınan krallıqlar görünməsin, siyahı alındıqca azalsın.
- "Sahib olunan krallıq" = üç hökmdarından ən azı biri oyunçudadır (`Store.best_ruler(civ) >= 0`). Premium hamısına sahibdir.
- `godot/scripts/setup.gd`: `Setup.owned_civs()`; dövlət şəbəkəsi yalnız bunları göstərir (bütün rejimlərdə: kompüterə qarşı, bir cihazda, onlayn yarat / qoşul / yerimi dəyiş, çünki alınmayan hökmdarla onsuz da başlamaq olmur). Altında "Daha N krallıq mağazadadır · Əlavə krallar üçün mağazaya keç". Mağazadan "geri" eyni addıma, eyni seçimlə qayıdır (`Setup._resume`). Kartlar bir az kiçildi (146 → 118 px, bayraq 76 → 62).
- `godot/scripts/store_screen.gd`: üç hökmdarı da alınmış dövlət siyahıdan çıxır (`StoreScreen.fully_owned`). Yalnız 1-ci hökmdarı olan (məs. pulsuz krallıqlar) mağazada qalır, çünki 2-ci və 3-cü hökmdar hələ satılır. Hamısı alınıbsa: "Bütün krallıqlar artıq səndədir."
- Yeni mətnlər (az/tr/en/ru): "Daha {n} krallıq mağazadadır", "Əlavə krallar üçün mağazaya keç", "Bütün krallıqlar artıq səndədir."
- Test: `godot/tests/store_shots.gd` hər iki ekranı telefon (390×844) və kompüter (1280×800) ölçüsündə yoxlayır.

## Massagetlər çıxır, Tuna Bulqar, Avar və Litva gəlir (branch `claude/massaget-yerine-bulqar-avar-litva`)
- Ramilin qərarı: Massagetlər tarixən Saka qoludur, ona görə ayrıca dövlət kimi silinir. Yerinə üç dövlət: Tuna Bulqar Xanlığı (Asparux, Tervel, Krum), Avar Xaqanlığı (Kandik, Bayan I, Bayan II), Litva Böyük Knyazlığı (Mindauqas, Gediminas, Vitovt). Dövlət sayı 54 → 56.
- Tomris qalır: Madiyin yerinə Sakaların 2-ci hökmdarıdır, portreti `saka_1`-ə keçdi.
- Balans yalnız data ilə: Bulqar köhnə Massaget paketini götürür (atlı can 11 / hücum 3, hökmdarlara +2 hücum, kənddən +3 qızıl), Avar nizəli atlı və mühasirə, Litva sürətli yüngül atlı və təpə qalaları. Massaget doktrinaları və mancanaq endirimi mühərrikdən (TS və GD) çıxdı.
- Yeni əsgərlər: slavAlly, boyarCav, avarLancer, lithuanianRider, samogitian (`scripts/armies-data.py`). Dəyişiklik skripti: `scripts/add-bulgar-avar-lithuania.py`.
- Köhnə oyunlar, yaddaşlar və alışlar Sakalara keçir (`RENAMED_CIVS` in `src/game/store.ts`, server yükləməsi, `app.gd` load_save); `king_massagetae_*` alışı bərpa olunanda Saka hökmdarı verir.
- Bayraqlar müvəqqəti, yaradılmış (IYI işarəsi, tuq, Gediminas sütunları). 9 yeni hökmdarın portreti və kral şəkli yoxdur.
- Mağaza: Play Console və itch-də 15 yeni məhsul yaradılmalı, 5 massagetae məhsulu söndürülməli, king_saka_2 adı "Sakalar: Tomris" olmalı (Ramil edir).
