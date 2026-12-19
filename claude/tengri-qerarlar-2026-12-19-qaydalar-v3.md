# Tengri qərarları, 2026-12-19: qaydalar versiya 3 (Qut, sandıqlar, reklam)

Hüseynin istəyi: oyundakı bütün dünya KVKK qaydalarına baxıb daha yaxşı etmək.

## Niyə
Versiya 2 (PR #46) Qut iqtisadiyyatından əvvəl yazılmışdı. PR #50 (birləşib) və PR #51 (açıq) oyuna Qut, sandıqlar, giriş təqvimi, tapşırıqlar, həftəlik liderlik cədvəli və AdMob mükafatlı videoları gətirdi, amma qaydalarda «reklam yoxdur», «yalnız hökmdarlar satılır» yazılmışdı. Toplanan məlumat dəyişdiyi üçün mətn yenilənib və versiya artırılıb: hər hesab bir dəfə yeni mətni təsdiqləyir.

## `shared/privacy.json` versiya 3 (az / tr / en / ru, yenə 18 bölmə)
- **3:** Qut balansı və tarixçəsi, açılan sandıqlar, səviyyə/XP, giriş günləri, tapşırıqlar, liderlik nəticələri; mükafatlı videonun Google təsdiqi. IP-dən ölkə həm də pullu sandığın icazəsi üçün.
- **4:** Qut və mükafatlar müqavilə əsasıdır; reklamlar heç vaxt fərdiləşdirilmir.
- **5:** Google AdMob (yalnız videoya baxanda); liderlik cədvəlində ad, yer və xal hamıya görünür.
- **7:** Qut tarixçəsi hesabla silinir; mağaza alış kodu iki dəfə yazılmasın deyə silinmədən sonra da qalır (adsız).
- **10:** Banner və özü açılan reklam yoxdur. Mükafatlı video yalnız düymə ilə, hamıya fərdiləşdirilməmiş reklam, azyaşlı işarəsi, Aİ/UK/CH-də Google razılıq pəncərəsi.
- **11:** Qut qaydaları (pul dəyəri yoxdur, geri pula çevrilmir, ötürülmür, hesab olduqca müddəti bitmir), sandıq ehtimalları açmadan əvvəl, 18 yaşdan kiçiklərə və Belçikada pullu sandıq bağlı, refund Qutu balansdan çıxır, Family Link, hesab silinəndə Qut və hökmdarlar silinir, bağlanmadan 60 gün əvvəl Qut satışı dayanır.
- **16:** Braziliya Rəqəmsal ECA (15.211/2025, 17.03.2026-dan qüvvədə: azyaşlılara loot box qadağası), Koreya ehtimal açıqlaması, Hindistan DPDP, Yaponiya, Çin, Vyetnam, Kanada, Avstraliya.
- `store/PLAY_STORE.md`: Data safety və IARC cavabları (Qut, AdMob, «təsadüfi əşyalar»).

## Kodda yoxlanan
- Pullu sandıq 18 yaşdan kiçiklərə və BE-də bağlıdır (main və PR #51).
- Hesab silinəndə PR #51-in iqtisadiyyat cədvəlləri (wallets, inventory, ledger) silinir.

## Ramilin/Hüseynin etməli olduğu (kod deyil)
1. **Rusiya:** 152-FZ ruslara aid məlumatı əvvəlcə Rusiyadakı serverdə saxlamağı tələb edir (2025-dən daha sərt; 2026-da Roskomnadzor EA və Take-Two-nu cərimələyib). Qərar lazımdır.
2. **Türkiyə:** xaricdəki məlumat sahibi VERBİS-də qeydiyyatdan keçməli və Türkiyədə nümayəndə təyin etməlidir; xaricə ötürmə üçün standart müqavilə 5 iş günü ərzində Şuraya bildirilir.
3. **Aİ və UK:** GDPR 27-ci maddə: Aİ-də (və UK-də) nümayəndə təyin etmək lazımdır.
4. **`address`** boşdur (künye).
5. AdMob qoşulanda: `npa=1`, `rdp=1`, `tag_for_under_age_of_consent`, UMP razılıq pəncərəsi və Play Data safety formasını dəyişmək.

## PR #46 ilə yoxlama (Hüseynin istəyi: hamısını yoxla, düzdürsə qalsın)
- PR #46 artıq main-dədir; v3 onun üstündə qurulub, heç nə silinməyib: 18 bölmə, ölkə yaş cədvəli, şikayət, /contact, /my-data, 6 KVKK bəndi olduğu kimi qalır.
- Yaş cədvəli yoxlandı: Aİ ölkələri GDPR 8-ci maddəsinin milli rəqəmləri ilə üst-üstə düşür (Sloveniya 2023-dən 15, ZVOP-2). Çili 14 yeni 21.719 Qanunu ilə düzdür.
- 18 yaş (`adultAge`) qalır: Koreyada oyun vaxtı qaydası 18-ə qədərdir, Taylandda 10–20 yaş üçün valideyn razılığı hər zaman məcburi deyil.
- Əlavə olundu: Çili bölməsi; Koreyada 19 yaşdan kiçiyin razılıqsız alışının ləğvi.
- İzlənməli: İspaniya yaşı 16-ya qaldıran qanun layihəsi (hələ qəbul olunmayıb); Koreyada yerli nümayəndə yalnız 100 000 Koreyalı istifadəçidən sonra.

## PR #51 üçün tövsiyələr (PR #51-də edildi, commit 3d69dbe)
- `/api/me/export` `ledger` cədvəlini də versin (indi yalnız `wallet` surəti).
- Həftəlik sandığın ehtimalı hər açılışda dəyişir: Koreya və Google Play üçün hər açılışın cari ehtimalını göstərmək.
- Aİ istehlakçı orqanlarının 2025 virtual valyuta prinsipləri: Qut qiymətinin yanında real pul ekvivalenti, zənciri «Qutla bərpa» kimi tələsdirən təkliflərə diqqət.

Bu hüquqi məsləhət deyil; buraxılışdan əvvəl hüquqşünasa göstərmək məsləhətdir.
