# Tengri qərarları, 2026-12-19: qaydalar bütün dünya qanunlarına görə (versiya 2)

Ramilin istəyi: Türkiyənin KVKK siyahısındakı 6 bənd və dünyada ondan sərt nə varsa, hamısına uyğun qaydalar; yaş həddi hər ölkənin öz qanunu ilə.

## Mətn
- `shared/privacy.json` versiya 2: bir qlobal sənəd (istifadə şərtləri + məxfilik siyasəti), 18 bölmə, az / tr / en / ru. Ən sərt qanunlara görə yazılıb (GDPR, UK GDPR, KVKK, LGPD, PIPA, COPPA, CCPA/CPRA, Azərbaycan qanunu), 16-cı bölmədə ölkələrə görə əlavə hüquqlar.
- Surəti: layihə qovluğunda `tengri-qaydalar/qaydalar-v2-global.md`.
- `address` boşdur: Ramil poçt ünvanını yazmalıdır (künye, 5651 m.3).

## Yaş
- Minimum yaş ölkəyə görədir: `ageByCountry` (16: DE, NL, PL, IE, HU, HR, LU, RO, SK, LI, SM, AW, CW, SX, BQ; 15: FR, CZ, GR, SI, RS, VN; 14: AT, BG, CY, ES, IT, LT, KR, CN, CA, CL, CO, PE, VE), qalan ölkələr 13, ölkə bilinməsə 16.
- Ölkə: IP-nin ölkəsi (GeoLite2) və cihazın regionu; ikisindən sərt olanı. Ölkə saxlanılmır, yalnız `minAgeApplied`.
- Doğum ili və ayı neytral seçicidə soruşulur, tarix saxlanılmır (`minor`, `ageCheckedAt`, `parentConsentAt`). 18 yaşa qədər valideyn razılığı qutusu.
- Minimum yaşdan kiçik: hesab açılmır, cihaz bunu 1 gün yadda saxlayır. Köhnə hesab razılığı yenidən verəndə minimum yaşdan kiçik cavab verərsə, xəbərdarlıqdan sonra hesab silinir.
- `GET /api/age?country=XX`: tətbiq formada eyni yaşı göstərsin deyə.

## Yeni
- Şikayət: 🚩 düyməsi Dostlar (dost, istək, dəvət) və lobbi oturacaqlarında; `POST /api/report`; adminlərə e-poçt; admin panelində «Şikayətlər» (Adı sil / Blokla / Əsassız); bağlanmış şikayətlər 1 ildən sonra silinir.
- `/contact` (künye), `/my-data` (parolla məlumatları JSON yükləmək), `GET /api/me/export`.
- Ayarlar → Məxfilik siyasəti: «Əlaqə», «Məlumatlarımı yüklə».
- Mağazada «Al» altında: birdəfəlik alış, abunə və avtomatik yenilənmə yoxdur.
- Hesab silinəndə bitmiş oyunlarda ad «Silinmiş oyunçu» olur, şikayətlərdən ad silinir.
- Düzəliş: oyun faylı silinəndən sonra gözləyən yaddaşa yazma onu geri gətirmirdi (`removeGameFile`).

## Deploy
- Server dəyişikliyidir: birləşəndən sonra deploy lazımdır. Köhnə tətbiq yeni serverdə qeydiyyatdan keçə bilmir (yeniləmə istənir), köhnə hesablar köhnə tətbiqdə işləyir. Yeni tətbiqdə hər hesab bir dəfə yeni qaydaları və yaşı təsdiqləyir.

## Fayllar
`shared/privacy.json`, `shared/i18n/*`, `server/index.ts`, `server/admin.html`, `server/{privacy-consent,admin-delete,smoke,lobby-expiry,stay-signed-in}.ts`, `godot/scripts/ui/{age,report,privacy,ui_kit}.gd`, `godot/scripts/{account,net,friends,lobby,store_screen}.gd`, `godot/tests/privacy_shots.gd`.
