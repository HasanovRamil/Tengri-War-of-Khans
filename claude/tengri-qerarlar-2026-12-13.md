# Tengri — qərarlar, 2026-12-13

Branch `fix/liman-gemi-hokmdarsiz-balans`, PR #134. 14 dekabrda Ramilin sözü ilə PR #135 ilə birlikdə main-ə birləşdi. Server deploy lazımdır.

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

## Xüsusi əsgərlərin standart sətirləri (PR #134-ün üstündən)
- Ramil: "bəzi əsgərlərin canında plus çox var, bəzilərində yoxdur, standartlaşsın". `scripts/unit-standard.py` 33 əsgəri standart sətirə gətirir (can/hücum/müdafiə):
  - piyada adi 12/3/2, ağır 13/3/3, zərbə 12/4/2; atıcı piyada 11/3/1, zirehli 11/3/2
  - atlı yüngül 11/3/1, orta 13/3/2, ağır 13/3/3; atlı oxçu 11/3/1; xüsusi döyüş gəmisi 12/3/2
- Dəyişənlər: hindRegiment 11→12 can; grenadier, hypaspist, mauriceFoot, otomi 12→13 can; carolean, incaVeteran müdafiə 2→3; teppo, tufangchi, barqandaz, georgianArcher, tigraxauda 10→11 can; preobrazhensky 13/3/3→12/3/2; avarLancer, assyrianChariot, klibanophoros 14→13 can; mingghan 12/3/3→13/3/3; sakaLancer, conquistador, sogdianGuard, hetairoi, wingedHussar, hakkapeliitta, jaguar 12→13 can; qizilbash 11→13 can; turkmenRider, tarkhanArcher müdafiə/can 11/3/1; desertCamel 12→11 can; ulfhednar 12→11 can; lithuanianRider 10/2/1→11/3/1; carrack 14→12 can; pandur 9→10 can; hungarianHussar 12→11 can.
- Qəsdən fərqli qalır: fil, spartalı 13/3/4, samuray 13/4/2, berserk, mühasirə maşınları, ölməzlər və qalxanlı oxçular 12/2/2, fit çalan oxçu 10/2/1 və başqa xüsusi rollar.
- Ordu gücü fərqi (sadə ölçü: can × hücum × müdafiə × hərəkət × məsafə): 1,59× → 1,48×.
- `scripts/armies-data.py`-dəki rəqəmlər də units.json-a uyğunlaşdırıldı (PR #134-ün 36 əsgəri daxil): skript yenidən işləsə balans geri qayıtmır.

## Gizli əsas əsgər bonusları çıxdı
- Təsvirdə yazılmayan bonuslar: Göytürk atlısı +1 can +1 müdafiə, Osmanlı atlısı +1 can, Səlcuq, Maratha, Eldənizli oxçusu +1 müdafiə, Roma katapultu +1 can, Assuriya katapultu +2 can.
- Çin (oxçu, nizəçi +1 can) və Mali (atlı +1 can) qalır: orduları ən zəiflərdəndir.

## Hökmdar başına başlanğıc araşdırması
- Ramil: "türk xalqlarının çoxunda atçılıq var, krallar dəyişsə belə özəllik dəyişmir... tarixdən uzaq qalmayaq".
- `civs.json` → `levels[i].startTech` (istəyə bağlı); yoxdursa dövlətin `startTech`-i. TS `civStartTech`, GD `Data.civ_start_tech`; `startingTechs`, `unitBarracksLevel`, `unlockingTech` hökmdarı nəzərə alır. Araşdırma qiyməti hökmdardan asılı deyil (üç hökmdarın pulsuz başlanğıcı sayılmır).
- 3-cü hökmdar dövlətin bugünkü başlanğıcını saxlayır: kompüter rəqibləri hökmdarsız 3-cü kimi oynayır, onların balansı dəyişmir.
- Avropa Hunları: Uldin oxçuluq (→ kompozit yay), Rua Törə. Bulqar: Asparux əkinçilik, Tervel Törə. Avar: Kandik Törə, Bayan I oxçuluq. Ağqoyunlu: Sultan Yaqub Yazı. Qaraqoyunlu: İsgəndər bəy dağçılıq. Əfşar: Şahrux mədənçilik. Qəznəli: Səbüktəkin dağçılıq. Qaraxanlı: Satuq Buğra Törə, Tamğac Yazı. Xarəzm: Atsız Törə. Məmlük: Qutuz oxçuluq (→ kompozit yay), Qalavun Yazı. Eftalit: Mihirakula dağçılıq.
- Seçim ekranında "Başlanğıc" sətri seçilmiş hökmdarın araşdırmasını göstərir.

## Nailiyyət sistemi (branch `feature/achievements`)
- Ramilin istəyi: 250-dən çox nailiyyət, 15 bölmə, 5 nadirlik (Tunc, Gümüş, Qızıl, Platin, Əfsanəvi), 4 dil, serverdə saxlanma, ayrıca səhifə və açılış bildirişi. Mükafatlar **yalnız görünüşdür** (medal, nişan, ad, çərçivə): oyunda heç bir üstünlük vermir, pay-to-win yoxdur.
- Siyahı: `shared/achievements.json` (310 nailiyyət), mənbə `scripts/make-achievements.py` (yoxlamaları da var: 4 dil, artan pillələr, yalnız kosmetik mükafat). Hər nailiyyət = bir sayğac (`stats`) + hədəf; ad `sayğac_hədəf` (məs. `kills_25`). Gizli olanlar açılana qədər adını göstərmir.
- Sayğac iki mühərrikdə eynidir: `src/game/achievements.ts` və `godot/engine/achievements.gd`. Hər raundun hadisələrini sayır (`trackRound`), oyunun sonunda xülasə çıxarır (`gameSummary`), hesabın irəliləyişinə əlavə edir (`applySummary`), açılanları tapır (`evaluate`). Conformance fixture-də hər oyunun `ach` həşi var: TS və GD eyni saymalıdır.
- Hakim serverdir (`server/achievements.ts`, `server/index.ts`): tətbiq heç vaxt özü nailiyyət açmır.
  - Onlayn oyun: server hər raundu özü sayır (`Game.ach`), oyun bitəndə hər oturana bir dəfə yazır (`online:<id>`), oyun ərzində çatılanları da açır. Tərk edilmiş oyun (qalib yoxdur) "oynanmış" sayılmır, əməlləri sayılır.
  - Oflayn oyun (kompüterə qarşı): tətbiq oyunun ayarlarını və yalnız oyunçunun əmrlərini göndərir (`POST /api/achievements/offline`). Server ayarları yoxlayır (yalnız sahib olduğu hökmdar, bir insan, 30 raund rejimi qəbul olunmur), oyunu toxumdan özü yenidən oynayır və nəticəni yazır. Saxta əmr heç nə vermir. Eyni oyun ikinci dəfə sayılmır (həş açarı).
  - Növbə fayllarda saxlanır (`DATA_DIR/ach-queue`): server yenidən başlasa itmir. Açılanlar dərhal `users.json`-a yazılır, WS ilə `achievements` siqnalı gedir.
  - Bir cihazda (hotseat) və təlim oyunları sayılmır.
- API: `GET /api/achievements`, `POST /api/achievements/offline`, `POST /api/achievements/profile` (yalnız qazanılmış ad və çərçivə).
- Godot: `Awards` autoload (`godot/scripts/awards.gd`) serverdən oxuyur, oflayn oyunları göndərir (göndərilməyənlər `user://achievements-outbox.json`-da gözləyir), yeni açılanlar üçün yuxarıdan sürüşən bildiriş göstərir. Səhifə: `scenes/achievements.tscn` + `scripts/achievements_screen.gd` (cəmi və faiz, nadirliklər, son açılanlar, görünüş seçimi, 15 bölmə və zolaqları, axtarış, filtr, kartlar). Profildə "Nailiyyətlər" bölməsi. Rəng: qara obsidian fon, antik qızıl #D4AF37.
- Testlər: `scripts/achievements-test.ts` (CI-a əlavə olundu), `server/smoke.ts` (oflayn oyun, təkrar sayılmama, server yenidən başlayanda saxlanma), `godot/tests/run_tests.gd`, `godot/tests/achievement_shots.tscn` (telefon və geniş ekran, 4 dil).
- Deploy: server dəyişikliyi yalnız deploy-dan sonra işləyir: `ssh ocaq-vps "cd ~/tengri-rise-of-khans && bash server/deploy.sh"`.

## Profil rəqəmləri (Bitən oyun, Qələbə, Davam edən)
- Səhv: `/api/me` yalnız serverin yaddaşındakı oyunları sayırdı. Bitən online oyun bitəndən 10 dəqiqə sonra yaddaşdan çıxır, 2 saat hərəkətsiz qalan oyun da. Ona görə rəqəmlər demək olar həmişə 0 idi.
- Düzəliş: `profileStats` (server/achievements.ts) diskdəki bütün online oyunları sayır, üstünə server yoxladığı oflayn oyunları əlavə edir (nailiyyət hesabından: played − onlinePlayed, won − onlineWon).
- Köhnə oflayn oyunlar serverə heç göndərilməyib, onlar sayıla bilməz. Yeni tətbiqlə oynanan oflayn oyunlar sayılır.
- Yalnız server dəyişir: deploy-dan sonra işləyir, yeni APK lazım deyil.
