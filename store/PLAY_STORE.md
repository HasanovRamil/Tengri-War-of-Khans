# Google Play — buraxılış

## Hazır olanlar (bu repoda)
- `app.json`: paket adı `net.ocaq.tengri`, versionCode 1, ikonlar, splash
- `eas.json`: `production` profili Play üçün `.aab` yığır
- `store/icon-512.png`, `store/feature-graphic-1024x500.png`
- Məxfilik siyasəti: https://tengriwarofkhans.com/privacy (server yenilənəndən sonra; Play Console-da da bu ünvanı yaz)
- Hesab silmə: tətbiqdə (Əsas ekran → Hesabı sil) və https://tengriwarofkhans.com/delete-account

> Paket adı (`net.ocaq.tengri`) Play-ə ilk yükləmədən sonra **dəyişmir**. Başqa ad istəyirsənsə, ilk build-dən əvvəl `app.json`-da dəyiş.

## Addımlar
1. **Server-i yenilə** (yeni araşdırmalar, bina səviyyələri, hesab silmə, /privacy). `server/deploy.sh` ilə.
2. **Expo hesabı:** https://expo.dev — qeydiyyat, sonra kompüterdə:
   ```bash
   npx eas-cli@latest login
   npx eas-cli@latest init          # layihəni Expo hesabına bağlayır (app.json-a projectId yazır)
   npx eas-cli@latest build -p android --profile production
   ```
   İmza açarını (keystore) EAS özü yaradır və saxlayır. Build bitəndə `.aab` faylının linki verilir.
3. **Google Play Console:** https://play.google.com/console — birdəfəlik 25$ ödəniş.
   - "Create app" → ad: *Tengri: War of Khans*, Oyun, Pulsuz
   - İlk `.aab` faylını **əl ilə** yüklə (Google API ilk yükləməni qəbul etmir): Testing → Closed testing → Create release
4. **Şəxsi hesab (2023-cü il 13 noyabrdan sonra açılıbsa):** production-dan əvvəl **12 testçi 14 gün ardıcıl** qapalı testdə olmalıdır. Təşkilat (şirkət) hesabında bu şərt yoxdur.
5. Sonrakı versiyalar: `npx eas-cli@latest submit -p android` (Play Console → Setup → API access → service account açarını `google-play-key.json` kimi layihə qovluğuna qoy; bu fayl git-ə düşmür).

## Mağaza mətni

**Ad (30):** Tengri: War of Khans

**Qısa təsvir (80):**
- AZ: Türk xaqanlıqları və dünya imperiyaları ilə növbəli strategiya oyunu
- EN: Turn-based strategy with Turkic khaganates and world empires

**Tam təsvir (AZ):**
Tengri: Xaqanların Savaşı — türk xaqanlıqları və dünya imperiyaları haqqında növbəli strategiya oyunu.

• 22 xalq və tarixi hökmdar: Atilla, Mete Xan, Fatih Sultan Mehmet, Şah İsmayıl, Bilgə Xaqan, Alp Arslan, Əmir Teymur, Tomris, İsgəndər, Sezar, Napoleon və başqaları
• Hər xalqın öz xüsusi əsgəri: Yeniçəri, Qızılbaş, Börü atlısı, Legioner, Samuray...
• 6 qollu, 62 araşdırmalı ağac: Torpaq, At, Meşə, Dağ, Dəniz, Dövlət — casuslarla düşməni izlə
• İqtisadiyyat: tarla, ovçu daxması, odunçu, daş ocağı, qızıl mədəni — binaları və limanları 3 səviyyəyə yüksəlt, gəmiləri böyüt, kəndliləri işə göndər
• Hamı eyni anda planlaşdırır, tur sonunda hər şey canlı oynanır
• Müharibə dumanı, sərkərdələr, kral ölümü və üsyan
• Kompüterə qarşı, bir telefonda 2–8 nəfər və ya dostlarla online

**Full description (EN):**
Tengri: War of Khans is a turn-based strategy game about the Turkic khaganates and the great empires of the world.

• 22 civilizations with historical rulers — Attila, Modu Chanyu, Mehmed the Conqueror, Shah Ismail, Bilge Khagan, Alp Arslan, Timur, Tomyris, Alexander, Caesar, Napoleon and more
• Unique units for every nation: Janissary, Qizilbash, Legionary, Samurai…
• A 62-tech research tree in six branches — follow your rivals with spies
• Build farms, hunting lodges, lumber camps, quarries and gold mines, upgrade them and your ports to level 3, upgrade your ships and put your villagers to work
• Everyone plans at the same time; each round plays out live
• Fog of war, generals, and rebellion when your king falls
• Play against the computer, pass-and-play with 2–8 players, or online with friends

**Kateqoriya:** Oyun → Strategiya · **Teqlər:** strategiya, növbəli, tarix

## Data safety (Məlumat təhlükəsizliyi) cavabları
- Məlumat toplanır? **Bəli** (yalnız online hesab üçün)
  - Şəxsi məlumat → **E-poçt ünvanı**, **İstifadəçi adı (User IDs)**: toplanır, paylaşılmır, məqsəd: *Hesab idarəsi*
  - Tətbiq fəaliyyəti → *Digər istifadəçi məzmunu* (online oyun əmrləri): toplanır, paylaşılmır, məqsəd: *Tətbiqin funksionallığı*
- Məlumat ötürülərkən şifrələnir? **Bəli** (HTTPS)
- İstifadəçi məlumatın silinməsini istəyə bilər? **Bəli** — link: https://tengriwarofkhans.com/delete-account
  - Tətbiq fəaliyyəti → *Tətbiqdaxili qarşılıqlı əlaqə* (tətbiqi açma sayı, tətbiqdə vaxt, oflayn oyun sayı — yalnız hesaba daxil olanda): toplanır, paylaşılmır, məqsəd: *Analitika*
  - Maliyyə → *Alış tarixçəsi*: toplanır, paylaşılmır, məqsəd: *Tətbiqin funksionallığı* (alınan hökmdarlar başqa cihazda da açılsın)
  - Maliyyə → *Alış tarixçəsi* həm də Qut paketlərini və Qut tarixçəsini (sandıqlar, mükafatlar) əhatə edir.
- Reklam: mükafatlı video (AdMob) tətbiqə qoşulana qədər **yoxdur**. Qoşulan buildlə birlikdə dəyiş: **Contains ads: Bəli**; Cihaz və ya digər ID-lər → *Reklam ID-si*: toplanır, **paylaşılır** (Google AdMob), məqsəd: *Reklam və ya marketinq*. Tətbiqdə AdMob-a hamı üçün fərdiləşdirilməmiş reklam (`npa=1`, ABŞ üçün `rdp=1`) və `tag_for_under_age_of_consent` göndərilməlidir, məxfilik siyasətinin 10-cu bölməsi belə yazır.
- Tətbiqdaxili ödəniş: **bəli** (hökmdarlar və Qut paketləri, bir dəfəlik, abunə yoxdur)

## Tətbiqdaxili ödəniş (hökmdarlar) — quraşdırma
1. **Plagin:** Godot redaktorunda AssetLib → "Godot Google Play Billing" → Download → Install ("Ignore asset root" işarəsiz). Project Settings → Plugins → **GodotGooglePlayBilling** aktiv et. Kod onu özü tapır (`scripts/store.gd`); plagin olmasa, oyun işləyir, sadəcə alış düyməsi "Google Play-dən Android-də" yazır.
2. **Export:** "Android AAB" presetində `gradle_build/use_gradle_build` artıq açıqdır (köhnə "Android" presetində bağlıdır — Play üçün AAB presetindən istifadə et).
3. **Play Console → Monetize → Products → One-time products:** `store/play-products.csv` faylındakı 224 məhsulu yarat (`npx tsx scripts/store-products.ts` yenidən yaradır). Paketlər 25% endirimlidir. Qiymətlər ölkəyə görə (`shared/store.json` → `markets`):
   - **Defolt** `price_usd_world` (1 / 1.5 / 2 $). Türk dövlətlərinə (TR KZ UZ KG TM) də eyni qiyməti **əl ilə** yaz — yoxsa Play yerli valyutaya çevirəndə endirib yuvarlaya bilər.
   - **Azərbaycan** `price_usd_az` (50%: 0.5 / 0.75 / 1 $).
   - **Əmək haqqı yüksək ölkələr** `price_usd_high` (+50%: 1.5 / 2.25 / 3 $): US CA GB IE DE FR NL BE LU AT CH LI MC DK SE NO FI IS AU NZ JP KR SG IL AE QA.
   - Oyun telefonun ölkəsinə görə eyni cədvəli göstərir; Play qiyməti yüklənəndə həmişə Play-in qiymətini göstərir.
   - Pulsuz 1-ci səviyyə (28 dövlət, 14 türk + 14 dünya, 2026-12-15): Məmlüklər, Qaraxanilər, Xəzərlər, Eldənizlər, Qaraqoyunlu, Uyğurlar, Qəznəlilər, Tuna Bulqarları, Avropa Hunları, Avarlar, Ağ Hunlar, Xarəzmşahlar, Qızıl Orda, Baburlular; Astek, Zulu, İnka, Mali, Babil, Assuriya, Əyyubilər, Hititlər, Spartalılar, Sasanilər, Bizans, Macarıstan, Lehistan, Portuqaliya (`shared/store.json`). Bunların `king_<dövlət>_1` və `pack_<dövlət>_all` məhsulları yoxdur.
   - Ardıcıllıq: 2-ci səviyyə 1-ci olmadan, 3-cü 2-ci olmadan alınmır; `pack_*_all` heç bir səviyyəsi olmayana, `pack_*_23` 1-ci səviyyəsi olana.
4. **Server yoxlaması:** Play Console → Setup → API access → service account yarat, "View financial data / Manage orders" icazəsi ver, JSON açarını serverə qoy və `server/.env`-ə yaz:
   `GOOGLE_PLAY_PACKAGE=net.ocaq.tengri` · `GOOGLE_SERVICE_ACCOUNT_FILE=/data/play-service-account.json`
   Bunlar olmasa alış qəbul olunur, amma admin paneldə "(yoxlanmayıb)" yazılır.
5. **Test:** Play Console → License testing-ə öz Gmail-ini əlavə et, internal testing trekinə yüklə — test alışları pulsuzdur.

## Digər formalar
- **Content rating (IARC):** Zorakılıq → insanlara qarşı, tarixi müharibə, qan yoxdur; üslub «childlike» seçilməsin. Rəqəmsal alışlar → **bəli, təsadüfi əşyalar daxil** (sandıqlar): Play-də «In-Game Purchases (Includes Random Items)» yazılmalıdır. İstifadəçilər bir-biri ilə ünsiyyət qurur? → online oyunda yalnız adlar görünür, söhbət yoxdur.
- **Target audience:** 16–17 və 18+ (2 yanvar 2027: 13+ Google tərəfindən rədd edildi, «Inaccurate Target Audience»). Yeni hesab da oyunda 16 yaşdandır (`shared/privacy.json` → `accountAge`).
- **Ads:** AdMob qoşulana qədər «Yox», qoşulan buildlə «Bəli».
- **App access:** online hissə hesab tələb edir → test hesabının istifadəçi adı və şifrəsini Google-a ver

## Lazım olan, amma hələ olmayan
- **Ən azı 2 telefon ekran görüntüsü** (16:9 və ya 9:16, 1080px+). Oyunu aç, xəritə, araşdırma ağacı və xalq seçimi ekranlarının şəklini çək.

## AdMob (mükafatlı video → +10 Qut)

Telefonda «Video izlə» düyməsi Google AdMob-un mükafatlı videosunu göstərir (`godot/scripts/ads.gd`). Qutu tətbiq yox, server yazır: video sona qədər baxılanda AdMob serverə `/api/ads/ssv` sorğusu göndərir (Google imzası yoxlanır, hər video bir dəfə, gündə ən çox `qut.video.perDay`). Banner və özü açılan reklam yoxdur. PC, Mac, veb və itch.io buildlərində reklam yoxdur; CI-nin debug APK-sı Gradle build olmadığı üçün onda da video yoxdur — reklamı Play-dən (daxili test) yüklənən AAB-də yoxla.

1. admob.google.com → **Apps → Add app** → Android, «Play-də var» → `net.ocaq.tengri`. App ID (`ca-app-pub-…~…`) → `godot/project.godot`, `[admob]` bölməsi, `general/android/app_id`.
2. **Ad units → Add → Rewarded**. Mükafat: `10` / `Qut`. **Server-side verification** → callback URL: `https://tengriwarofkhans.com/api/ads/ssv`. Ad unit ID (`ca-app-pub-…/…`) → `shared/store.json` → `qut.video.adUnit.android` (sonra `npx tsx scripts/sync-shared.ts`).
3. **Privacy & messaging → GDPR**: mesaj yaratmaq lazım deyil — hər sorğu `tag_for_under_age_of_consent` ilə gedir, fərdiləşdirilməmiş reklam (`npa=1`) istənir.
4. **app-ads.txt**: AdMob-un verdiyi sətri saytın kökünə (`/app-ads.txt`) qoy, Play-dəki developer saytı ilə eyni domen olmalıdır.
5. Play Console: **Contains ads: Bəli**, Data safety (yuxarıda), **Advertising ID** bəyannaməsi: «Bəli, reklam üçün» (SDK `AD_ID` icazəsini özü əlavə edir).

ID-lər boş qalanda Google-un test ID-ləri işləyir: test videoları çıxır, Qut yazılmır (test unit-də SSV yoxdur).
