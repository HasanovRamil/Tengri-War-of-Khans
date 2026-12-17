# Tengri qərarları — 2026-12-17

## Düşmən bütün tikililəri dağıda bilir: yol və körpünün də canı var

- **Nə idi:** tarla, bağ, ovçu, odunçu, daş ocağı, qızıl mədəni, balıqçılıq, qışla, bazar və limanın artıq canı vardı və düşmən onları dağıda bilirdi. Yol və körpü isə toxunulmaz idi.
- **İndi:** yolun 5, körpünün 10 canı var (`shared/buildings.json`: `roadHp`, `bridgeHp`). Düşmən yolu dağıdır, körpünü yandırır. Şəhər mərkəzi və divar (qala) əvvəlki kimi vurulmur, yalnız tutulur.
- **Kim vura bilər:** yolu üstündə dayanan piyada/atlı (binalar kimi); körpünü sahildən və ya yanındakı gəmidən; oxçu, atlı oxçu, mancanaq və döyüş gəmiləri uzaqdan. Körpünün üstündə kimsə dayanarkən (düşmən də, öz əsgəri də) körpü vurulmur: suda qalan əsgər olmur.
- **Zərbə:** binalardakı düstur. Taxta körpü tarla kimi yanır (3 qat), yol daş ocağı kimi (2 qat). Mancanaq 2 qat, Hunlar +50% və hər basqında +2 qızıl.
- **Dağılanda:** yol silinir (bazar karvanı və yol sürəti ilə birlikdə). Körpü yanırsa xana yenə dayaz sudur: piyada keçə bilmir, gəmi keçə bilir. Şəhər inkişafı itmir (yol inkişaf vermirdi).
- **Sağalma:** üstündə düşmən yoxdursa hər tur +2. "Təmir et" düyməsi xanadakı hər şeyi (bina + yol/körpü) birlikdə təmir edir, yol taxta ilə.
- **Kompüter:** düşmən körpüsünü görəndə yandırır; adi yolu yalnız gedəcək yeri olmayanda (irəli getdikdən sonra) dağıdır, yoxsa hücumu ləngiyərdi. Öz zədəli yol və körpüsünü təmir edir. Kompüter özü yol tikmir, ona görə `difficulty.ts` nəticələri dəyişmədi.
- **Ekran:** zədəli yol/körpünün üstündə can zolağı (solda yol rəngli işarə ilə), düşmən xanasında "Körpünü yandır" / "Yolu dağıt", öz xanasında "Körpü zədələnib: 4/10" və təmir. Şəkillər: `tengri-ui/tikili-cani/`, test: `godot/tests/raid_shots.tscn`.
- **Fayllar:** `src/game/{types,rules,turn,ai,view,describe}.ts`, `godot/engine/{rules,turn,ai}.gd`, `godot/scripts/{map2d,state_view,game}.gd`, `godot/scripts/ui/tile_panel.gd`, `shared/buildings.json`, `shared/i18n/*`. Testlər: `scripts/rules-test.ts`, `scripts/conformance.ts` (insan oyunçular indi yol və körpü tikir, düşmən vurur).
- **Deploy:** qayda dəyişikliyidir, onlayn oyunda yalnız server deploy-dan sonra işləyir.
