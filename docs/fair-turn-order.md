# Ədalətli tur sırası

Tarix: 2026-12-17. Kod: `src/game/order.ts` və `godot/engine/order.gd` (iki mühərrik eyni nəticəni verir).

## Nə dəyişdi

**Əvvəl:** püşk sırası hər tur bir addım fırlanırdı. Hər hökmdar hər yerdə eyni sayda olurdu, amma cütlər ədalətsiz idi: püşkdə sizdən dərhal sonra gələn rəqib hər N turun N−1-də sizdən sonra oynayırdı. Fərq oyun uzandıqca böyüyürdü (7 hökmdarda 10 dövrdən sonra 50 tur).

**İndi:** sıra 2N turluq "güzgü" cədvəlidir. Hər fırlanmadan dərhal sonra onun tərsi gəlir:

```
F_0, tərs F_0, F_1, tərs F_1, ..., F_{N-1}, tərs F_{N-1}     (F_r = püşk sırası r addım fırlanmış)
```

Hər 2N turda:
- hər hökmdar hər yerdə dəqiq 2 dəfə olur;
- hər iki hökmdar bir-birindən dəqiq N dəfə əvvəl oynayır;
- hamı eyni xal toplayır (1-ci yer 1 xal, N-ci yer N xal);
- hər hökmdar dəqiq bir dəfə "ardıcıl iki hərəkət" alır (bir turda sonuncu, növbəti turda birinci).

Dövrün istənilən anında iki hökmdar arasında "kim əvvəl" fərqi 1-dən çox olmur.

Sübutlar, tam cədvəllər və köhnə kodun yoxlanması: [stage1/merhele-1-hesabat.md](fair-turn-order/stage1/merhele-1-hesabat.md).

## Niyə 2N, cüt N üçün də

- Tək N üçün 2N onsuz da ən qısa ədalətli dövrdür (sübut: N | L və 2 | L).
- Cüt N üçün N turluq ədalətli cədvəl var (Mərhələ 1, Teorem B), amma orada ardıcıl iki hərəkəti hökmdarların yarısı alır, yarısı almır. Cüt N ≥ 4 üçün N turda həm "fərq hər an ≤ 1", həm də "ardıcıl hərəkət hamıya bərabər" mümkün deyil (sübut hesabatın 4-cü bölməsində).
- Ona görə bütün N üçün bir qayda: 2N.

N = 5 üçün (püşk nömrələri):

```
 1: 1 2 3 4 5     2: 5 4 3 2 1
 3: 2 3 4 5 1     4: 1 5 4 3 2
 5: 3 4 5 1 2     6: 2 1 5 4 3
 7: 4 5 1 2 3     8: 3 2 1 5 4
 9: 5 1 2 3 4    10: 4 3 2 1 5
```

## Kodda necə işləyir

`GameState.turnPlan = { lot, start, epoch, rows }`

- `lot`: püşk sırası (sağ qalanlar).
- `rows`: 2N sətirlik cədvəl, `buildSchedule(base)` qurur.
- Turun sırası: `rows[(round − start) mod 2N]`. Sıra tur nömrəsindən hesablanır, ona görə eyni tur iki dəfə göndərilsə də cədvəl iki addım irəli getmir.
- `epoch`: hər çıxışda 1 artır.

**Hökmdar oyundan çıxanda** (`dropFromOrder`): yeni cədvəl qurulur, onun əsası sağ qalanların növbəti turdakı sırasıdır. Ona görə növbəti turu kim başlayacaqdısa, o başlayır, sıra sıçramır. Çıxan hökmdar heç vaxt geri qayıtmır. `turnDraw` (püşk nəticəsi) dəyişmir.

**Köhnə saxlanışlar:** `turnPlan` yoxdursa, yüklənəndə yaradılır. Əsası köhnə fırlanmanın həmin turdakı sırasıdır, ona görə oyunun ortasında açılan köhnə oyunda sıra sıçramır. `turnOrder` əl ilə dəyişdirilsə (`lot` uyğun gəlmirsə), cədvəl yenidən qurulur.

**Bota ötürmə** sıranı dəyişmir: sıra yalnız `alive`-a baxır.

**Determinizm:** `Math.random`, `**`, `Math.hypot` yoxdur. TS və Godot eyni sıranı verir (aşağıdakı yoxlamalar).

## Server

- `game` WS hadisəsi artıq `round` və həmin turun `order`-ini göndərir; bütün oyunçular eyni sıranı görür.
- Xəta düzəldildi: təslim olmuş oyunçu WS ilə yenidən qoşulanda yerini botdan geri alırdı. İndi yer botda qalır (`!player.surrendered` şərti), smoke testi bunu yoxlayır.
- Yükləmədə `ensureTurnOrder` köhnə oyunlara `turnPlan` yaradır.

## Yoxlamalar (hamısı işlədilib, 2026-12-17)

| Yoxlama | Nəticə |
|---|---|
| `npx tsx scripts/rules-test.ts` | all rules ok |
| `npx tsx scripts/turn-order-check.ts` | order trace ok (`2e528ebd1036479e`, Godot ilə eyni) |
| `npx tsx scripts/achievements-test.ts` | ok (7586 yoxlama) |
| `npx tsx scripts/conformance.ts` + Godot `conformance.gd` | all equal: 21 oyun, 798 tur |
| Godot `run_tests.gd` | all 19 godot checks ok |
| Godot `parse_check.gd` | 52 skript, 0 xəta |
| `npx tsc --noEmit` | xətasız |
| `cd server && npm test` | SMOKE OK |
| sync-shared, check-secrets, i18n (app və Godot), simulate | ok |

Rules testində yeni yoxlamalar: yeni oyun 2N cədvəli saxlayır; hər tur öz sətrində oynayır; 2..16 hökmdar üçün cədvəl ədalətlidir; çıxış növbəti turun sırasını saxlayır (N = 2..9, tur 1..20); köhnə saxlanış (o cümlədən 6-cı turda) sıçramır; saxla-yüklə eyni sıranı verir; bota ötürmə sıranı dəyişmir; 7 → 2 hökmdar 1200 turda.

Server smoke testində yeni yoxlamalar: hər oyunçu eyni `turnPlan` görür; eyni tur iki dəfə və paralel göndəriləndə bir dəfə oynanır; WS `game` hadisəsində sıra hər kəs üçün eynidir; dövrün ortasında server dayanıb yenidən açılanda sıra davam edir; `turnPlan`-sız köhnə fayl yüklənəndə cədvəl yaranır; çıxış yeni epoxa başladır və sıra saxlanır; çıxan oyunçunun yenidən qoşulması onu dirildmir.

## Simulyasiya: 7 hökmdardan 2-yə

`npx tsx scripts/turn-order-sim.ts 2026 60`, çıxışlar 10, 11, 22, 30, 45-ci turlarda. Tam çıxış: [simulation-7-to-2.txt](fair-turn-order/simulation-7-to-2.txt).

```
finished cycles: epoch 2 (5): fair, epoch 3 (4): fair, epoch 4 (3): fair, epoch 4 (3): fair, epoch 5 (2): fair, epoch 5 (2): fair, epoch 5 (2): fair
worst first-in-pair gap inside an epoch: 1; wrong rulers: 0; next-starter breaks: 0
lifetime per ruler (rounds, first, last, average place share):
  p0: 60 rounds, first 19, last 17, share 0.484
  p1: 60 rounds, first 19, last 20, share 0.508
  p2: 30 rounds, first 5, last 5, share 0.500
  p3: 45 rounds, first 11, last 12, share 0.513
  p4: 22 rounds, first 4, last 4, share 0.507
  p5: 11 rounds, first 1, last 1, share 0.473
  p6: 10 rounds, first 1, last 1, share 0.500
```

Hər bitmiş dövr ədalətlidir. Ömürlük paylar 0.5-ə yaxındır, amma tam 0.5 deyil, çünki çıxış dövrü yarıda kəsir.

## Sürət

`npx tsx scripts/bench.ts 32 9` (32×32, 9 oyunçu, 23 tur), bu konteynerdə, hərəsi 2-3 dəfə:

| | plan, ms/tur | resolve, ms/tur | ən pis tur, ms |
|---|---|---|---|
| əvvəl | 35.2, 37.2, 37.6 | 31.6, 32.2, 32.8 | 224, 219, 233 |
| sonra | 39.2, 37.0, 37.8 | 31.6, 30.7, 31.4 | 215, 209, 213 |

Fərq ölçmə səsi daxilindədir. Bir `turnOrder()` çağırışı 9 hökmdarla təxminən 1.07 µs çəkir (200 000 çağırış).

## Məhdudiyyətlər

- Qayda dəyişikliyi onlayn oyunda yalnız server deploy-dan sonra işləyir: `ssh ocaq-vps "cd ~/tengri-rise-of-khans && bash server/deploy.sh"`.
- Tətbiqin köhnə versiyaları yenilənənə qədər öz ekranında köhnə fırlanma sırasını göstərə bilər; serverin oynatdığı sıra isə yenisidir.
- Ömürlük statistika (`turnPlan`-dan başqa) oyun vəziyyətində saxlanmır; testlərdə və simulyasiyada hesablanır.
- "Ardıcıl iki hərəkət"in oyunda nə qədər üstünlük verdiyi ölçülməyib, yalnız bərabər paylanıb.
