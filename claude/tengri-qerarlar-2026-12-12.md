# Tengri — qərarlar, 2026-12-12

## Dövlət seçimində yalnız alınan krallıqlar, mağazada yalnız alınmayanlar (branch `store/sahib-olunan-krallar`, PR #130-un üstündə)
- Ramilin istəyi: kompüterə qarşı və onlayn oyunda bütün 54 dövlət görünməsin, yalnız oyunçunun öz krallıqları (pulsuz 14 + alınanlar) görünsün; altında mağazaya keçid olsun. Mağazada isə alınan krallıqlar görünməsin, siyahı alındıqca azalsın.
- "Sahib olunan krallıq" = üç hökmdarından ən azı biri oyunçudadır (`Store.best_ruler(civ) >= 0`). Premium hamısına sahibdir.
- `godot/scripts/setup.gd`: `Setup.owned_civs()`; dövlət şəbəkəsi yalnız bunları göstərir (bütün rejimlərdə: kompüterə qarşı, bir cihazda, onlayn yarat / qoşul / yerimi dəyiş, çünki alınmayan hökmdarla onsuz da başlamaq olmur). Altında "Daha N krallıq mağazadadır · Əlavə krallar üçün mağazaya keç". Mağazadan "geri" eyni addıma, eyni seçimlə qayıdır (`Setup._resume`). Kartlar bir az kiçildi (146 → 118 px, bayraq 76 → 62).
- `godot/scripts/store_screen.gd`: üç hökmdarı da alınmış dövlət siyahıdan çıxır (`StoreScreen.fully_owned`). Yalnız 1-ci hökmdarı olan (məs. pulsuz krallıqlar) mağazada qalır, çünki 2-ci və 3-cü hökmdar hələ satılır. Hamısı alınıbsa: "Bütün krallıqlar artıq səndədir."
- Yeni mətnlər (az/tr/en/ru): "Daha {n} krallıq mağazadadır", "Əlavə krallar üçün mağazaya keç", "Bütün krallıqlar artıq səndədir."
- Test: `godot/tests/store_shots.gd` hər iki ekranı telefon (390×844) və kompüter (1280×800) ölçüsündə yoxlayır.
