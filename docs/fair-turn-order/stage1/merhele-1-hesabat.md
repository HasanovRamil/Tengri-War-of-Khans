# Ədalətli tur sırası — Mərhələ 1 (riyaziyyat + indiki kodun yoxlanması)

Tarix: 2026-12-17. Oyun kodu dəyişdirilməyib, PR açılmayıb.

**İcra statusu.** `verify-schedules.ts` həqiqətən işlədilib: Node v22.23.5, `node --no-warnings verify-schedules.ts <repo>/src/game/order.ts` (Node 22-nin daxili TypeScript dəstəyi ilə; `tsx` quraşdırılmayıb, heç nə yüklənməyib). Skript repo-nun öz `turnOrder()` və `dropFromOrder()` funksiyalarını çağırır (commit `2866dc6`). Tam çıxış: `run-output.txt`. Godot tərəfi (`godot/engine/order.gd`) yalnız oxunub, **işlədilməyib** (bu mühitdə Godot yoxdur).

İşarələr: N = sağ qalan hökmdar sayı, L = dövr uzunluğu (tur sayı), oyunçular `0..N-1` (indeks = püşk nömrəsi − 1), mövqe `j = 0..N-1`, mövqe `j` = `j+1` xal.

---

## 1. Aşağı sərhəd: L həmişə lcm(N,2)-nin misli olmalıdır

**P1 ⇒ N | L.** Mövqe 0-a baxaq. Hər turda bu mövqeni dəqiq bir oyunçu tutur, deməli L tur ərzində N oyunçunun bu mövqedəki saylarının cəmi L-dir. P1 bu sayların hamısının bərabər olmasını tələb edir: hər biri L/N. Tam ədəd olmalıdır, deməli N | L. ∎

**P2 ⇒ 2 | L.** İstənilən cüt (a,b) üçün hər turda ya a b-dən əvvəldir, ya b a-dan; ikisi birdən olmur. Deməli `before(a,b) + before(b,a) = L`. P2 bunların bərabərliyini tələb edir, onda L = 2·before(a,b), cüt ədəd. (N ≥ 2 olanda heç olmasa bir cüt var.) ∎

Deməli P1+P2 ⇒ N | L və 2 | L ⇒ lcm(N,2) | L. Tək N üçün minimum 2N, cüt N üçün N. Bu yalnız **zəruri** sərhəddir; aşağıda hər N üçün ona çatıldığı qurma ilə sübut olunur.

**P3 P1-dən çıxır.** P1 olanda hər oyunçu hər mövqedə L/N dəfədir, xalı `Σ_j (j+1)·L/N = (L/N)·N(N+1)/2 = L(N+1)/2`, hamı üçün eyni. ∎
**Tərsi doğru deyil:** `ABC, CBA` (N=3, L=2): xallar 4, 4, 4 (P3 ✓), P2 ✓, amma B hər dəfə 2-ci yerdədir (P1 ✗). Skript bunu təsdiqləyir: `{"positionBalanced":false,"pairwiseBalanced":true,"pointsEqual":true}`.

## 2. Yeni qurma: "güzgü" cədvəli (hər N üçün)

**Ümumi lemma.** Tutaq ki, F_0..F_{m-1} sıraları və onların tərsləri rev F_0..rev F_{m-1} birlikdə hər oyunçunu hər mövqeyə eyni sayda qoyur. Onda bu 2m tur P1 və P2-ni ödəyir. P2: hər (F_r, rev F_r) cütündə a-b-dən əvvəl dəqiq bir dəfə olur (tərs sıra bütün qarşılaşmaları çevirir), deməli hər cüt üçün `before(a,b) = before(b,a) = m`. ∎

**Teorem A (istənilən N, L = 2N).** F_r: mövqe i-də oyunçu `(i + r) mod N`, r = 0..N−1; sonra hər birinin tərsi.
P1: F_r-də p mövqe i-dədir ⇔ r ≡ p − i: hər (p,i) üçün dəqiq bir r. rev F_r-də mövqe i-də `(N−1−i+r) mod N` durur; p orada ⇔ r ≡ p − (N−1−i): yenə dəqiq bir r. Cəmi hər oyunçu hər mövqedə 2 dəfə. P2 lemmadan. ∎

**Teorem B (cüt N, L = N — minimum).** F_r: mövqe i-də `(i + 2r) mod N`, r = 0..N/2−1; sonra tərsləri.
P1: r < N/2 üçün `2r mod N` hər cüt qalığı bir dəfə alır. F_r-də p mövqe i-dədir ⇔ p − i cütdür və onda dəqiq bir r var. rev F_r-də mövqe i-də `N−1−i+2r` durur; N cüt olduğundan N−1−i-nin cütlüyü i-nin əksinədir, deməli p orada ⇔ p − i təkdir, yenə dəqiq bir r. p − i ya cüt, ya təkdir, ona görə hər (p,i) cütü bütün N turda dəqiq bir dəfə görünür. P2 lemmadan. ∎
Nəticə: **lcm(N,2) hər N üçün əldə olunur**, o cümlədən N = 6 və N = 12 (12 turluq cədvəl mövcuddur, Teorem B ilə qurulur və skriptlə yoxlanıb).

**XOR kvadratı (N = 2^m, L = N).** Tur r, mövqe i: oyunçu `i XOR r`. Sətirlər və sütunlar permutasiyadır (XOR bijeksiyadır) → P1. Oyunçu p tur r-də `p XOR r` mövqeyindədir. a, b-dən əvvəldir ⇔ `(a⊕r) < (b⊕r)`; bunu a və b-nin fərqləndiyi ən yüksək bit h həll edir: `a_h ⊕ r_h` = 1 olan böyükdür. r = 0..N−1 üzrə r_h düz yarısında 0, yarısında 1-dir, deməli a b-dən N/2 dəfə əvvəl, N/2 dəfə sonra → P2, **N turda kifayət edir, 2N lazım deyil.** ∎ N=2,4,8,16 üçün skriptlə də təsdiqlənib. Teorem B eyni nəticəni bütün cüt N üçün verdiyindən Mərhələ 2-də XOR-a ehtiyac yoxdur.

## 3. İndiki fırlanma (order.ts) P2-ni verirmi?

`turnOrder()` püşk sırasını hər tur `(round−1) mod N` sola fırladır. Püşk sırasında b a-dan d addım sonra olsun (d = 1..N−1).
Fırlanma r-də a `(−r) mod N`, b `(d−r) mod N` mövqeyindədir. r = 0: a əvvəl. r = 1..d: a `N−r` (sonda), b `d−r` → b əvvəl, **d tur**. r = d+1..N−1: a `N−r` < b `N+d−r` → a əvvəl. Cəmi: **a əvvəl N−d dəfə, b əvvəl d dəfə.** Bərabərlik yalnız d = N/2 olanda.
- N ≥ 3 üçün d = 1 cütü həmişə var (N−1 : 1), deməli **fırlanma heç bir N ≥ 3 üçün P2 vermir**, dövr nə qədər uzun olsa da. N = 2 üçün verir.
- Ən kiçik nümunə N=3: `ABC, BCA, CAB` — A B-dən 2 dəfə əvvəl, B A-dan 1 dəfə.
- Fərq toplanır: püşkdə sizdən dərhal sonra gələn rəqib hər N turda N−1 dəfə sizdən sonra oynayır; k dövrdən sonra fərq k(N−2). N=7 üçün 10 dövrdə 50 (skript: `pair@10L = 50`).
- P1 və P3 isə hər N turda düzdür (fırlanma Latın kvadratıdır).
Skript formulanı N=3,5,7,8 üçün bütün d-lərdə real `turnOrder()` ilə təsdiqləyir.

## 4. Yarımçıq dövrlər (oyun istənilən turda bitə bilər)

Ölçülər, ilk k turdan sonra (k = 1..L): **mövqe fərqi** = bir mövqedə oyunçular arasında say fərqinin maksimumu; **cüt fərqi** = `max |before(a,b) − before(b,a)|`; **xal fərqi** = ən çox və ən az xal fərqi. "Ardıcıl iki hərəkət" = bir turda sonuncu, növbəti turda birinci (2-ci fazada arada heç kim hərəkət etmir).

| N | cədvəl | L | maks. mövqe | maks. cüt | maks. xal | cüt @10L | ardıcıl iki hərəkət (dövrdə, min..maks) |
|---|---|---|---|---|---|---|---|
| 5 | indiki fırlanma | 5 | 1 | 4 | 6 | 30 | 0..0 |
| 5 | güzgü A, növbəli | 10 | 2 | **1** | 4 | 0 | 1..1 |
| 5 | güzgü A, bloklu | 10 | 1 | 4 | 6 | 0 | 0..1 |
| 7 | indiki fırlanma | 7 | 1 | 6 | 12 | 50 | 0..0 |
| 7 | güzgü A, növbəli | 14 | 2 | **1** | 6 | 0 | 1..1 |
| 8 | indiki fırlanma | 8 | 1 | 7 | 16 | 60 | 0..0 |
| 8 | güzgü B, növbəli | 8 | 1 | **1** | 7 | 0 | 0..1 |
| 8 | güzgü B, bloklu | 8 | 1 | 4 | 10 | 0 | 0..0 |
| 8 | güzgü A, növbəli | 16 | 2 | **1** | 7 | 0 | 1..1 |

(Bütün N = 2..9, 12, 16 üçün tam cədvəl `run-output.txt`-dədir.) "Növbəli" = F_0, rev F_0, F_1, rev F_1, …; "bloklu" = əvvəl bütün F, sonra bütün tərslər.

Sübut olunan faktlar:
- **Növbəli düzülüşdə cüt fərqi hər an ≤ 1-dir** və hər cüt turdan sonra 0: hər (F_r, rev F_r) cütü bütün qarşılaşmaları bərabərləşdirir, aradakı tək tur hər cütə ən çox 1 əlavə edir.
- **Xal fərqi N−1-dən aşağı ola bilməz:** 1-ci turdan sonra birinci 1, sonuncu N xal alır. Növbəli güzgü məhz N−1-də qalır; indiki fırlanma N=7-də 12-yə çatır.
- Cüt fərqinin hər an ≤ 1 olması üçün 2-ci tur 1-cinin tərsi olmalıdır (cüt k-da fərq cüt ədəddir, ≤ 1 olduqda 0), deməli 1-cinin sonuncusu 2-cidə birinci olur: **ardıcıl iki hərəkət qaçılmazdır.** Onda ədalət üçün hər hökmdar dövrdə eyni sayda bunu almalıdır.
  - Güzgü A növbəli: hər hökmdar dövrdə dəqiq 1 dəfə (bütün N üçün, ölçülüb).
  - Güzgü B növbəli (cüt N, L = N): yarısı 1 dəfə, yarısı 0 — **bərabər deyil.**
  - **Cüt N ≥ 4 üçün L = N-də hər ikisi (cüt fərqi ≤ 1 hər an + bərabər ardıcıl hərəkət) mümkün deyil.** Sübut: cüt fərqi ≤ 1 ⇒ hər tək tur ardınca öz tərsi gəlir ⇒ dövrdə ən azı N/2 ardıcıl hərəkət. Bərabərlik üçün say N-in misli olmalıdır, L = N keçiddə bu yalnız N ola bilər, yəni hər keçid ardıcıl hərəkətdir. Onda hər cüt turun birincisi əvvəlki cüt turun birincisinə bərabər olur, birinci mövqedə eyni hökmdar N/2 dəfə durur və P1 pozulur. ∎

## 5. Yekun cədvəl

| N | L | qurma | lcm(N,2)-yə çatılır? | sübut | kodla yoxlanıb (P1, P2, P3) |
|---|---|---|---|---|---|
| 2 | 2 | B (= AB, BA) | bəli | Teorem B | bəli |
| 3 | 6 | A | bəli | Teorem A + §1 | bəli |
| 4 | 4 | B (və ya XOR) | bəli | Teorem B, XOR | bəli |
| 5 | 10 | A | bəli | Teorem A | bəli |
| 6 | 6 | B | bəli | Teorem B | bəli |
| 7 | 14 | A | bəli | Teorem A | bəli |
| 8 | 8 | B (və ya XOR) | bəli | Teorem B, XOR | bəli |
| 9 | 18 | A | bəli | Teorem A | bəli |
| 12 | 12 | B | bəli | Teorem B | bəli |
| 16 | 16 | B (və ya XOR) | bəli | Teorem B, XOR | bəli |
| cüt N | 2N | A | yox (qəsdən) | Teorem A | N = 2,4,6,8,12,16 üçün bəli |

Skriptin yekun sətri: `ALL NEW CONSTRUCTIONS PASS P1+P2+P3 at L = lcm(N,2): true`. İndiki fırlanma bütün N ≥ 3 üçün `P2 = false` göstərir.

**Mərhələ 2 üçün tövsiyə:** bütün N üçün tək qurma — **güzgü A, növbəli, L = 2N**. Tək N üçün bu onsuz da minimumdur. Cüt N üçün minimumdan (N) iki dəfə uzundur, amma hər hökmdara dövrdə eyni sayda ardıcıl iki hərəkət verir, §4-dəki sübuta görə L = N bunu cüt fərqi ≤ 1 ilə birlikdə verə bilməz. Alternativ: cüt N üçün güzgü B (ən qısa dövr, ardıcıl hərəkət bərabər deyil).

## 6. Tam cədvəllər (püşk nömrələri 1..N, güzgü A növbəli)

N = 5, L = 10:
```
 1: 1 2 3 4 5     2: 5 4 3 2 1
 3: 2 3 4 5 1     4: 1 5 4 3 2
 5: 3 4 5 1 2     6: 2 1 5 4 3
 7: 4 5 1 2 3     8: 3 2 1 5 4
 9: 5 1 2 3 4    10: 4 3 2 1 5
```
N = 7, L = 14:
```
 1: 1 2 3 4 5 6 7     2: 7 6 5 4 3 2 1
 3: 2 3 4 5 6 7 1     4: 1 7 6 5 4 3 2
 5: 3 4 5 6 7 1 2     6: 2 1 7 6 5 4 3
 7: 4 5 6 7 1 2 3     8: 3 2 1 7 6 5 4
 9: 5 6 7 1 2 3 4    10: 4 3 2 1 7 6 5
11: 6 7 1 2 3 4 5    12: 5 4 3 2 1 7 6
13: 7 1 2 3 4 5 6    14: 6 5 4 3 2 1 7
```
Hər ikisi skriptin çıxışından köçürülüb və P1, P2, P3 üçün yoxlanıb (hər hökmdar hər mövqedə 2 dəfə; hər cüt N : N).

## 7. İndiki kodun yoxlanması (order.ts / order.gd)

1. **P2 yoxdur** (bölmə 3): fırlanma N ≥ 3-də cütlər üzrə ədalətsizdir və fərq oyun uzandıqca böyüyür. Əsas qüsur budur.
2. `dropFromOrder`: çıxan hökmdardan sonra fırlanma düzgün davam edir. Yoxlanıb (icra olunub): N = 3..9, bir çıxış 560 hal, eyni turda iki çıxış 1718 hal, uyğunsuzluq 0. Çıxan hökmdar heç vaxt geri qayıtmır.
3. Bota ötürmə sıranı dəyişmir: `turnOrder()` yalnız `alive`-a baxır, `controlledBy`-a yox (kod oxunub).
4. Kiçik risk (oxunub, işlədilməyib): `turnOrder()` siyahıda olmayan sağ hökmdarı sona əlavə edir, `dropFromOrder` isə `s.turnOrder.length` ilə hesablayır. Belə hökmdar olarsa (yalnız qeyri-adi köhnə saxlanışda), yenidən bağlama sürüşə bilər. Mərhələ 2-də cədvələ keçidlə aradan qalxacaq.
5. Köhnə saxlanış: `ensureTurnOrder` püşk yox, oyunçu siyahısının sırasını götürür; deterministikdir.
6. Godot `order.gd` (`turn_order`, `drop`) TS ilə eyni düsturlardır (`posmod(i − round, m)` = TS-in `back` sürüşməsi). Yalnız oxunub, Godot işlədilməyib.

## 8. Məhdudiyyətlər

- Yarımçıq dövr ölçüləri epoxanın (çıxışlar arası dövrün) başlanğıcından sayılır. Çıxışlar epoxanı kəsdikdə ömürlük statistika yenə tam bərabər olmaya bilər; bu qaçılmazdır və Mərhələ 2-də ömürlük/epoxa statistikası ayrıca saxlanacaq.
- "Ardıcıl iki hərəkət" oyunda nə qədər üstünlük verir, ölçülməyib; yalnız sayılıb.
- XOR və güzgü B-dən başqa N = 12 üçün digər mümkün 12 turluq cədvəllər araşdırılmayıb (lazım deyil: mövcudluq qurma ilə sübut olunub).
