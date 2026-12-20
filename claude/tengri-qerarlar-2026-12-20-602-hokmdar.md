# Tengri qərarları, 2026-12-20: 602 hökmdar (nadirliyə görə yeni siyahı)

## Ramilin istəyi
"Bütün hökmdarlar nadirliyə görə (genişləndirilmiş, yeni sıralama)" PDF-i: 602 hökmdar (22 Əfsanəvi, 65 Epik,
166 Nadir, 349 Standart), 249 yeni hökmdar, köhnə siyahıdakı 5 təkrar silinir. "Bu ikisini də əlavə edək".
Ramil üç təklifin üçünü də qəbul etdi ("Hamısı belə olsun").

## Qərarlar
- **Qiymətlər:** main-dəki üç pillə qalır (Əfsanəvi 15 000 / 12 500 / 10 000, Epik 8 000 / 6 500 / 5 000). PDF-dəki
  "10 000" və "8 000 və ya 6 000" xülasədir. Yeni Əfsanəvilər: II Kir, Avqust, Şarlman, Qin Şi Huanq 2-ci pillə
  (12 500, legendaryTiers-də artıq var idi), Xubilay, Əkbər, Mansa Musa, I Pyotr 3-cü pillə (10 000). Epikə enən Leonid
  və Nobunaqa Epik 1-ci pillə (8 000).
- **Yeni hökmdarların 11-ci əsgəri:** PDF-də yoxdur. Yeni 245 hökmdar dövlətin öz əsgəri ilə çıxır (civs.json `army`),
  top/gəmi olan 11-cilərdəki kimi, adı "Dəli (II Bəyazid)" şəklində, güc eyni zolaqda (33–34). Qüdsün 4 yeni hökmdarı
  (Qüds hələ xəritədə yoxdur) Qüdsün kataloq əsgərlərindən birinin öz dəstəsi ilə.
- **Kolleksiya:** oyunçuda olan hökmdar qalır, yeni nadirliklə görünür, pul qaytarılmır. Silinən 5 təkrarın id-si
  (`roster.json` `merged`) saxlanan hökmdarı verir: Məsud I → I Məsud, I Vilhelm Oranjlı → Susqun Vilhelm,
  Jogaila → II Vladislav Yagello (Polşa), Bağa Tarkan → Alp Qutluq, Qara Çurin → Tardu.
- PDF-də 4 sətir həm YENİ, həm "əvvəl Epik" yazılıb (Sultan Səncər, Xlodviq, İstemi Xaqan, Ragnar Lodbrok): oyunda
  yox idilər, yeni Nadir kimi girdilər.

## Fayllar
- `docs/roster/rarity-602.json` (PDF-dən oxunmuş siyahı), `scripts/build-roster.py` (siyahı + təkrarlar + yeni
  hökmdarlar), `shared/roster.json`, `shared/units.json` (249 yeni royal_* əsgər), `shared/store.json` (legendary 22,
  epicTiers), `src/game/roster.ts` və `godot/scripts/store.gd` + `godot/engine/data.gd` (`merged` sahibliyi),
  `server/wallet-test.ts`, `server/wallet-api.ts`.

## Deploy
- Server deploy lazımdır (Ramil): yeni hökmdarlar sandıqdan yalnız deploy-dan sonra çıxır.
- Köhnə tətbiq yeni hökmdarları tanımır (sandıqda "?" kimi görünür). Yeni build Play-də çıxandan sonra deploy etmək daha
  təhlükəsizdir.
- Yeni hökmdarların şəkli yoxdur: "?" ilə görünürlər (185 → 434).
