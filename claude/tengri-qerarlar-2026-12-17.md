# Tengri qərarları, 2026-12-17

## Gözləmə otağı 1 saatdan sonra özü bağlanır (Ramilin qərarı)
- Ramil: "online oyunlarda 1 saatdan çox gözləmədə qalan oyunu bağla". "Gözləyən" oyun = hələ başlanmayan oyun (status `lobby`, siyahıdakı "Gözləyən" süzgəci, "Gözləmə otağı" ekranı). Başlamış oyunlara bu qayda toxunmur: orada qoşulmayan oyunçunun yerini 5 dəqiqədən sonra kompüter götürür (əvvəlki qayda).
- Əvvəl başlanmayan otaq 24 saatdan sonra silinirdi, yoxlama 10 dəqiqədə bir idi. İndi otaq yaradılandan 1 saat sonra bağlanır, yoxlama dəqiqədə bir (`LOBBY_MAX_MS`, `LOBBY_CHECK_MS`; testdə `LOBBY_MAX_SECONDS`). Server başlayanda da vaxtı keçmiş otaqlar dərhal bağlanır.
- Bağlanan otaq: yaddaşdan və diskdən silinir, açıq oyunlar siyahısından və "Oyunlarım"dan çıxır, kod artıq qoşmur, dostlara göndərilən dəvətlər silinir. Otaqda oturanlar otağı açanda 410 alır: "Oyun {m} dəqiqə ərzində başlamadığı üçün bağlandı" (bu məlumat RAM-da bir gün qalır, sonra sadəcə "Oyun tapılmadı").
- Server oyun xülasəsində `closesIn` (ms) göndərir. Gözləmə otağında "⏳ Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", siyahıda "Oyunçular gözlənilir · {m} dəq sonra bağlanır". Bağlanan otaqda səbəb və "Onlayn oyunlara qayıt" düyməsi çıxır, sorğu dayanır.
- Testlər: `server/lobby-expiry.ts` (`npm test` indi smoke + bu), `godot/tests/online_shots.gd` gözləmə otağında vaxtı yoxlayır.
- Fayllar: `server/index.ts`, `server/lobby-expiry.ts`, `server/package.json`, `godot/scripts/lobby.gd`, `godot/scripts/online.gd`, `shared/i18n/*.json` (+ `godot/shared`). Server dəyişikliyidir: birləşəndən sonra deploy lazımdır. Deploy-dan sonra 1 saatdan köhnə başlanmamış otaqlar dərhal bağlanacaq.

## Ayarlar düyməsi rahat basılır, ayarlar bir pəncərədədir (Ramilin istəyi)
- Səbəb: telefonda yuxarı zolağın sağındakı dişli 40 px idi (1080 px ekranda 60 piksel, təxminən 23 dp), barmaqla tez-tez boşa basılırdı. Dişlinin açdığı menyu (Səs, Ayarlar, Əsas menyu, Bağla) və onun arxasındakı ayarlar pəncərəsi Ramilə xoş gəlmirdi.
- Düymə: telefonda dişli 46 px çəkilir, düymə özü 64 px enində və sıra hündürlüyündədir. Toxunma sahəsi (`scripts/ui/hit_button.gd`, `touch_pad`) yuxarıda ekranın kənarına, sağda ekranın sağ kənarına, aşağıda run zolağının üstünə qədər uzanır: 79×95 px (1080 px ekranda 118×142 piksel, 48 dp-dən çox). Kompüter görünüşü (geniş ekran) dəyişmədi.
- Pəncərə: dişli indi birbaşa bir "Ayarlar" pəncərəsi açır (aralıq menyu yoxdur). Başlıqda qızılı halqada dişli, başlıq, dairəvi ✕, altında almazlı qızılı xətt. Kartlar: Səs (başlığında hamısı üçün bir açar, altında Effektlər / Musiqi / Səs cavabı), Yazı ölçüsü (beş "A" bir sırada), Dil (2×2). Altında oyunun öz düymələri: Əsas menyu, onlayn oyunda Təslim ol. Ən altda qızılı "Davam et" oyuna qaytarır. Ana səhifədə eyni pəncərə açılır, oyun düymələri olmadan, aşağıda "Bağla".
- Açarlar pəncərəni bağlamadan yerində dəyişir. Yazı ölçüsü və dil dəyişəndə əvvəlki kimi ekran yenidən qurulur.
- Fayllar: `godot/scripts/ui/ui_kit.gd` (`open_settings`, `_card`, `_switch`, `_switch_row`, `_close_button`, `_ornament_rule`, `picture_button`-un `icon` parametri), `godot/scripts/ui/hit_button.gd`, `godot/scripts/game.gd` (`_open_menu`), yeni test `godot/tests/settings_shots.tscn` (CI-yə əlavə olundu).
- Yalnız tətbiqdir: qaydalar, server, conformance dəyişmir, deploy lazım deyil. Real telefonda hələ yoxlanmayıb.
