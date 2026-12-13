# Tengri — qərarlar, 2026-12-13

Branch `fix/liman-gemi-hokmdarsiz-balans`, PR #134. Hələ birləşməyib: Ramilin baxışını gözləyir. Birləşdikdən sonra server deploy lazımdır.

## Liman yüksəlişi şəhəri böyüdür
- Əvvəl liman istisna idi. İndi hər bina kimi yüksəliş +1 artım verir (`turn.ts`, `turn.gd`).

## Gəmi tur arası yerini dəyişirdi (xəta)
- Səbəb: vahidin hərəkəti alınmayanda (başqası xananı əvvəl tutub) eyni vahidin hücum əmri onu hədəfə doğru yaxınlaşdırırdı, gəmi planlanmayan xanaya gedirdi.
- İndi: vahidin hərəkət əmri varsa hücum yaxınlaşmır. Yerindən çatırsa vurur, çatmırsa təkrar siyahısına düşür (`retryAttack`, yaxınlaşmadan). Oyunçu "Hədəf uzaqdadır" səbəbini görür.

## Hökmdar ölsə də ordu əmrə tabedir
- Üsyan dövründə əmrlər dayandırılmır: əsgərlər hərəkət edir, vuruşur, qalan qızıl xərclənə bilər. Gəlir isə hökmdar qayıdanadək yoxdur (Şah yolu istisnası qalır).
- `turn`, `ai` (kompüter də oynayır), `server/index.ts` (gözləmə siyahısı), `game.gd` (əmr göndərmə, yeni mesaj, 4 dildə).

## Bazar
- Bazar araşdırmasının +1 qızılı artıq hər şəhərə yox, yalnız bazarı olan şəhərə (`rules.ts`, `rules.gd`).
- Karvan: hər bağlantı 2 → 1 qızıl, ən çox 3 → 2 bağlantı (`shared/game.json`). Tərcümələr yeniləndi.

## Ordu balansı
- Ölçü: can × (hücum+2) × (müdafiə+2), hərəkət və məsafə əmsalı ilə; dövlətin 3 xüsusi əsgəri və adi əsgər dəyişiklikləri. Ən güclü/ən zəif nisbəti 2,32 → 1,44 (Monqol 12,1 ən güclü, Çin 5,2 ən zəif idi).
- `difficulty.ts` 48 oyun əvvəl/sonra eyni: asan 42%, normal 13%, çətin 2%, xaqan 0%. `simulate.ts` 400 oyun: dövlət qələbə faizləri demək olar dəyişmədi (AI xüsusi əsgərlərdən az istifadə edir, sim bu dəyişikliyə həssas deyil).
- Qəznəvi fili 20 → 18 can (bazanın +2-si qalır). Mətnlər: "Döyüş filləri (can 16/18)", Spartalı hoplit can 13.

| Əsgər | Əvvəl (can/hücum/müdafiə/hərəkət/məsafə) | Sonra |
|---|---|---|
| Börü atlısı (`boru`) | 14/3/3/2/1 | 13/3/3/2/1 |
| Döyüş fili (`elephant`) | 18/4/2/1/1 | 16/4/2/1/1 |
| Bargir atlısı (`bargir`) | 9/2/1/3/1 | 10/2/1/3/1 |
| Çukonu arbaletçisi (`chukonu`) | 10/3/1/1/2 | 12/3/2/1/2 |
| Keşik (`keshik`) | 12/3/2/3/2 | 11/3/1/3/2 |
| Spartalı Hoplit (`spartan`) | 14/3/4/1/1 | 13/3/4/1/1 |
| Zənburək (dəvə topu) (`zamburak`) | 8/3/0/2/2 | 9/3/0/2/2 |
| Tarxan atlı oxçusu (`tarkhanArcher`) | 11/3/2/2/2 | 10/3/1/2/2 |
| Dəmirçi piyadası (`ironFoot`) | 13/3/3/1/1 | 12/3/2/1/1 |
| Hun zirehli atlısı (`hunArmored`) | 14/3/3/2/1 | 13/3/3/2/1 |
| Minqan ağır atlısı (`mingghan`) | 13/3/3/2/1 | 12/3/3/2/1 |
| Monqol Baaturları (`baatur`) | 14/4/3/1/1 | 13/3/3/1/1 |
| Qaraqoyunlu oxçusu (`karakoyunluArcher`) | 10/3/1/1/2 | 11/3/2/1/2 |
| Hind alayı (`hindRegiment`) | 12/3/2/1/1 | 11/3/2/1/1 |
| Cəzayirçi (`jazayerchi`) | 11/3/1/1/2 | 11/3/2/1/2 |
| Dəvəli oxçu (`camelArcher`) | 10/2/1/2/2 | 11/3/1/2/2 |
| Atlı topçu (`horseArtillery`) | 9/3/0/2/2 | 10/3/1/2/2 |
| Arkebuzçu (`arquebusier`) | 10/3/1/1/2 | 11/3/2/1/2 |
| Od nizəsi (`fireLance`) | 10/4/1/1/1 | 12/4/2/1/1 |
| Od oxu arabası (`fireArrowCart`) | 8/4/0/1/3 | 9/4/0/1/3 |
| Medjay (`medjay`) | 10/3/1/1/2 | 11/3/1/1/2 |
| Nubiya oxçusu (`nubianArcher`) | 11/3/1/1/2 | 11/3/2/1/2 |
| Varyaq qvardiyası (`varangian`) | 13/4/2/1/1 | 12/4/2/1/1 |
| Klibanofor (`klibanophoros`) | 15/3/3/1/1 | 14/3/3/1/1 |
| Dromon (Yunan atəşi) (`dromon`) | 12/4/2/2/2 | 12/3/2/2/2 |
| Klibanari (`clibanarii`) | 14/3/3/2/1 | 13/3/3/2/1 |
| Sapandçı (`slinger`) | 10/2/1/1/2 | 11/3/1/1/2 |
| Karolin (`carolean`) | 12/3/2/1/1 | 13/3/2/1/1 |
| Hakkapelitta (`hakkapeliitta`) | 11/3/1/2/1 | 12/3/2/2/1 |
| Yüngül alay topu (`regimentalGun`) | 8/3/0/2/2 | 10/3/1/2/2 |
| Tontiqi (`tontigi`) | 12/3/2/2/1 | 13/3/2/2/1 |
| Səhra dəvəlisi (`desertCamel`) | 11/2/1/2/1 | 12/3/1/2/1 |
| Mali zəhərli ox oxçusu (`poisonArcher`) | 10/3/1/1/2 | 11/3/2/1/2 |
| Inka veteranı (`incaVeteran`) | 12/3/2/1/1 | 13/3/2/1/1 |
| Antisuyu oxçusu (`antisuyu`) | 10/2/1/1/2 | 11/3/1/1/2 |
| Huaraca sapandçısı (`huaraca`) | 10/3/1/1/2 | 11/3/2/1/2 |

## Xəritədə atlı və fil böyük
- `unit2d.gd`: `art_scale()` — `cavalry` siyahısı ×1,22, fil ×1,38, ayaq nöqtəsindən böyüyür. Həm rəsm (`art/units`), həm bake şəkilləri üçün.

## İşlənməyən şəkillər silindi (527 fayl, 8,8 MB)
- `godot/art/map/city` 72 (city_3d-yə keçilib; `scripts/make-city-art.py` yenə yarada bilər), `godot/art/techs` 111 SVG (ağacda çəkilmir), `godot/art/map/*.png` 6, `godot/art/ui` 4 (compass, globe, people, swords_dark), kökdə `portraits` 159, `portraits_round` 159, `kings` 5, `buildings` 11.
- Saxlanıb: bake çıxışı (`art/icons`, `art/map/baked`, bake yenidən yaradır), `design/` (eskiz və orijinallar), `store/` (mağaza şəkilləri).
