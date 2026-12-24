# Qərarlar: telefon bildirişləri (2026-12-24)

PR #129: telefon bildirişləri (branch `claude/telefon-bildirisleri`). Yalnız Android.

## Nə edildi
- Bildirişlər telefonun özündə planlanır, server və Firebase yoxdur.
- Plaqin: **Godot Notification Scheduler v6.0** (godot-mobile-plugins/godot-notification-scheduler), MIT lisenziyası,
  Godot 4.7 ilə yoxlanıb. Ramil 2026-12-24-də təsdiq etdi. Fayllar: `godot/addons/NotificationSchedulerPlugin`
  (LICENSE içində), `godot/addons/GMPShared` (yalnız GmpLogger.gd, SpmDependency.gd; GMP menyusu, yəni yükləyici,
  daxil edilmədi), `godot/assets/NotificationSchedulerPlugin` (standart bildiriş ikonu).
- Plaqinin AAR faylı iki əlavə icazə istəyir: `SCHEDULE_EXACT_ALARM` və `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`.
  Bizə lazım deyil (xatırlatma dəqiqəsinə qədər dəqiq olmamalıdır) və Google Play bunları ayrıca yoxlayır.
  `godot/addons/tengri_android` (yalnız redaktor plaqini) Godot-un yazdığı manifestə `tools:node="remove"` əlavə
  edir, Gradle birləşdirəndə bu icazələr düşür. Qalan icazələr: POST_NOTIFICATIONS, RECEIVE_BOOT_COMPLETED
  (telefon yenidən açılanda plan itməsin), WAKE_LOCK.
- `godot/scripts/reminders.gd` (`App.reminders`):
  - «Bu günün mükafatı səni gözləyir»: hesaba girilib və bu günün mükafatı alınmayıb.
  - «İmperiyan {n}-ci turda qalıb»: kompüterə qarşı yadda saxlanmış oyun var, tətbiq 24 saatdır açılmayıb.
  - Gündə ən çox 1 bildiriş, yalnız 12:00–21:00 (telefonun saatı). Adi vaxt 19:00. Oyun xatırlatması həmin gün
    mükafat xatırlatmasının yerini tutur.
  - 7 gündən sonra heç nə planlanmır. Tətbiq açılanda bütün plan silinir, arxa fona keçəndə/bağlananda
    yenidən qurulur.
  - Bildirişin id-si növünü deyir (7100+gün mükafat, 7200+gün oyun). Toxunanda: oyun → yadda saxlanmış oyun açılır,
    mükafat → əsas ekran (gündəlik mükafat orada).
- İcazə ilk açılışda istənmir. İlk oyun bitəndən sonra (qələbə və ya məğlubiyyət, iki nəfərlik oyun xaric)
  bir cümlə ilə soruşulur: «İcazə ver» → Android-in öz sualı; «İndi yox» → bildirişlər sönür, sual bir daha
  çıxmır.
- Ayarlar → «Xatırlatmalar» kartı, «Bildirişlər» açarı. Android icazəni artıq rədd edibsə, açar tətbiqin
  Android ayarlarını açır (Android öz sualını yalnız 1–2 dəfə göstərir).
- Veb, Windows, macOS, Linux: `Reminders.supported()` false, açar və sual görünmür, plaqin yüklənmir.
  Redaktor plaqinləri ixracdan çıxarılıb (`exclude_filter`). APK preset-i Gradle-sız qurulur, orada plaqin yoxdur
  və bildiriş də olmur; Play-ə gedən AAB Gradle ilə qurulur.
- Yeni mətnlər 11 dildə.

## Bilinən məhdudiyyətlər
- Saat qurşağı plan qurulan anda götürülür; yay/qış saatı dəyişən gün xatırlatma 1 saat sürüşə bilər.
- «{n}-ci» şəkilçisi rəqəmə görə dəyişmir (Ramilin verdiyi mətn; 3-cü, 6-cı əvəzinə «-ci»).
- Bildiriş ikonu plaqinin standart ikonudur; sonra oyunun ağ siluet ikonu ilə əvəz etmək olar.
- Real telefonda yoxlanmayıb.
- project.godot və yeni qlobal siniflər dəyişdiyi üçün Windows/Mac oyunçularına bu buildlə yalnız paket yox,
  quraşdırıcı təklif olunacaq.

## «Onlayn oyunda sıra səndədir» (edilmədi, yalnız plan)
1. Server: oyunçunun növbəsi başlayanda, o 10+ dəqiqə oflayndırsa, bir push göndərmək; gündə limit, gecə yox.
2. Firebase Cloud Messaging: Firebase layihəsi, `google-services.json`, Android FCM plaqini (Godot 4.7 uyğun),
   tətbiq FCM token-i serverə göndərir (`POST /api/push-token`), server FCM HTTP v1 API ilə göndərir
   (xidmət hesabı açarı yalnız VPS-də, koda yox).
3. Play Console: Data safety formunda «Device or other IDs» (push token) əlavə etmək, məxfilik siyasətinə bir cümlə.
4. Ayarlarda ayrıca açar «Onlayn oyunda sıra mənə çatanda».
