# Tengri qərarları, 2026-12-19: mağaza 4 şəkil kimi, Qut iqtisadiyyatı ilə

## Ramilin istəyi
- 12:45 «Bunlari da qur» (4 şəkil: Sandıqlar, Qut al, Krallar, Pulsuz). 12:54 «Sen düzəlt play market ve itch.io men özüm hell edecem»: tam iqtisadiyyat qurulur, Play Console və itch.io ayarları Ramilindir.

## Qut (serverdə, hesabda)
- Balans, səviyyə, giriş təqvimi, tapşırıqlar `src/game/wallet.ts`-dədir, server `/api/wallet*` ilə işlədir. Tətbiq yalnız göstərir. Qonaq (hesabsız) Qut ala və qazana bilməz, «Daxil ol» görür.
- Bütün rəqəmlər `shared/store.json → qut` bölməsindədir, dəyişmək üçün kod lazım deyil (server deploy lazımdır).

## Paketlər (Qut al)
- 6 paket (dizayna görə): `qut_500` $0.99, `qut_1200` $1.99, `qut_3000` $4.99 (ən populyar), `qut_7000` $9.99, `qut_15000` $19.99, `qut_40000` $49.99 (ən sərfəli), bonussuz. Google Play-də istehlak məhsuludur: server yoxlayıb hesaba yazandan sonra tətbiq alışı «consume» edir; server əlçatmazsa alış qalır, növbəti açılışda yenidən göndərilir. Hər token bir dəfə yazılır.
- itch.io: `qut_<n>` və `qut_<n>_high` sub-məhsulları, hökmdarlarla eyni yol (imzalı link, ölkə yoxlaması, bir dəfə).
- Geri qaytarılan (refund) paket: Qut balansdan çıxır (mənfiyə düşə bilər).
- `store/play-products.csv` və `store/itch-products.csv`-də 8 yeni sətir; `scripts/play-create-products.ts` onları da yaradır (Qut üçün ayrı təsvir).

## Sandıqlar
- Nadirlik = hökmdar səviyyəsi: Sıradan 1-ci, Nadir 2-ci, Epik 3-cü hökmdar.
- Kiçik 500 Qut / 1 hökmdar (75/20/5%), Xanlar 1400 / 3 (60/30/10%), Əfsanəvi 2300 / 5 (45/35/20%, 1 Epik zəmanətli).
- Səndə olan hökmdar çıxmır (təkrar yoxdur). O nadirlikdə qalmayıbsa ən yaxın nadirlik verilir, heç biri qalmayıbsa həmin hökmdarın Qutu qaytarılır. Ehtimallar ödənişdən əvvəl ekranda görünür (Google Play tələbi).
- Pullu sandıq Belçikada (`chestBanCountries`) və 18 yaşdan kiçik hesablarda (`u.minor`, PR #46 yaş yoxlaması) bağlıdır. Ölkə serverdə IP-dən təyin olunur.
- Sandıqdan və həftəlik rotasiyadan gələn hökmdarlar `wallet.rulers`-də qeyd olunur: eyni səviyyənin pullu alışı geri qaytarılsa belə hökmdar qalır.

## Həftənin hökmdarları (Krallar)
- Hər həftə (Bakı vaxtı bazar ertəsi 00:00) hamı üçün eyni 3 dövlət seçilir, onların 3-cü (Epik) hökmdarı 2500 Qut. Satışı dayandırılmış dövlətlər seçilmir. Hamı üçün açıq: `GET /api/store/rotation`.
- Şəkildəki 9,500–14,000 Qut əvəzinə 2500 Qut: 500 Qut ≈ $0.99 olduğuna görə şəkildəki qiymət ~$20–28 olardı, birbaşa alış isə $2-dır. Rəqəm `store.json`-dadır.
- Real pulla bütün hökmdarlar qalır: köhnə kataloq ekranı `RulerStore` (`scenes/rulers.tscn`), Krallar bölməsində «Bütün hökmdarlar → BAX» və zolaqdakı tac düyməsi ilə açılır.

## Pulsuz
- 7 günlük giriş: 10, 15, 20, 25, 35, 50, 100 Qut, 7-ci gün üstəlik pulsuz kiçik sandıq (sandıq bağlı olan yerdə +400 Qut). Gün Bakı vaxtı ilə dəyişir, buraxılan gün sıranı sıfırlamır.
- Gündəlik zəncir (yenilənib): 7-ci gün Standart sandıq (60 Qut əvəzinə), 14-cü gün Nadir, 30-cu gün Epik sandıq; 21-ci gün 100 Qut.
- Səviyyə: XP yalnız serverin saydığı oyunlardan (onlayn oyunlar, serverdə yenidən oynanan oflayn oyunlar, nailiyyətlərlə eyni yol). L→L+1 üçün 100×L XP, hər səviyyə +50 Qut («AL»).
- Təslim olma: oyunun başlanğıcından 15 dəqiqə keçəndən sonra təslim olan məğlub sayılır (5 Qut, 1 liderlik xalı). 15 dəqiqədən əvvəl təslim olan heç nə almır; oyunda «Təslim ol» sualı bunu əvvəlcədən deyir (`GET /api/games/:id/surrender`). Qısa oyun və iştirak yoxlamaları təslim anına qədərki raundlara görə edilir.
- Onlayn mükafat (yenilənib): qələbə 25 Qut (20 qələbə = 1 Standart sandıq), məğlubiyyət 5 Qut. Gündəlik limit yoxdur; qəsdən uduzub Qut yığmasınlar deyə eyni rəqiblə gündə yalnız ilk 3 oyun Qut verir. Liderlik xalları dəyişmir (qələbə 3, məğlubiyyət 1).
- Gündəlik 2 tapşırıq (hamı üçün eyni, 6-lıq siyahıdan): oyun bitir, qazan, əsgər məhv et, şəhər fəth et, tur oyna.
- Mükafatlı video: server tərəfi hazırdır (`/api/wallet/video`, +12 Qut, gündə 10), amma reklam SDK-sı (AdMob plugin) qoşulmayıb, ona görə ekranda video bölməsi yoxdur. Qoşmaq üçün AdMob hesabı, plugin və məxfilik siyasətinin yenilənməsi lazımdır.

## Görünüş
- Şəkillərdən kəsilib (`godot/art/ui/st_*.webp`), yazılar silinib, 4 dildə kodda yazılır. Kəsmə skriptləri: layihə qovluğu `tengri-magaza/source/`.
- Şəkildən fərqlər: «Günlük reklam video 3/5» nişanı → günlük giriş nişanı; «Ən çox seçilən» → «7% endirim» (hər hökmdar üçün), «Əfsanəvi» → «1 Epik zəmanətli», Krallar kartında «Həftənin seçimi»; «11-ci birlik» → 3-cü hökmdarın 12-ci birliyi; parametr dişlisi yoxdur; altda hörgülü zolaq hər bölmədə.

## Fayllar və testlər
- `src/game/wallet.ts`, `src/game/store.ts`, `server/index.ts`, `server/wallet-test.ts`, `server/wallet-api.ts`, `godot/scripts/store_screen.gd` (yeni), `godot/scripts/ruler_store.gd` (köhnə mağaza), `godot/scripts/store.gd`, `godot/scripts/net.gd`, `shared/store.json`, `shared/i18n/*.json` (88 mətn), `godot/tests/magaza_shots.*` (CI-yə əlavə), `docs/ui/magaza/`.
- Deploy: server deploy MÜTLƏQDİR (Qut endpoint-ləri). Yeni build (Android, Windows, Web).
