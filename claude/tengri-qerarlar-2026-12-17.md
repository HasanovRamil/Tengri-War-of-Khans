# Tengri qərarları, 2026-12-17

## Gözləmə otağı 1 saatdan sonra özü bağlanır (Ramilin qərarı)
- Ramil: "online oyunlarda 1 saatdan çox gözləmədə qalan oyunu bağla". "Gözləyən" oyun = hələ başlanmayan oyun (status `lobby`, siyahıdakı "Gözləyən" süzgəci, "Gözləmə otağı" ekranı). Başlamış oyunlara bu qayda toxunmur: orada qoşulmayan oyunçunun yerini 5 dəqiqədən sonra kompüter götürür (əvvəlki qayda).
- Əvvəl başlanmayan otaq 24 saatdan sonra silinirdi, yoxlama 10 dəqiqədə bir idi. İndi otaq yaradılandan 1 saat sonra bağlanır, yoxlama dəqiqədə bir (`LOBBY_MAX_MS`, `LOBBY_CHECK_MS`; testdə `LOBBY_MAX_SECONDS`). Server başlayanda da vaxtı keçmiş otaqlar dərhal bağlanır.
- Bağlanan otaq: yaddaşdan və diskdən silinir, açıq oyunlar siyahısından və "Oyunlarım"dan çıxır, kod artıq qoşmur, dostlara göndərilən dəvətlər silinir. Otaqda oturanlar otağı açanda 410 alır: "Oyun {m} dəqiqə ərzində başlamadığı üçün bağlandı" (bu məlumat RAM-da bir gün qalır, sonra sadəcə "Oyun tapılmadı").
- Server oyun xülasəsində `closesIn` (ms) göndərir. Gözləmə otağında "⏳ Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", siyahıda "Oyunçular gözlənilir · {m} dəq sonra bağlanır". Bağlanan otaqda səbəb və "Onlayn oyunlara qayıt" düyməsi çıxır, sorğu dayanır.
- Testlər: `server/lobby-expiry.ts` (`npm test` indi smoke + bu), `godot/tests/online_shots.gd` gözləmə otağında vaxtı yoxlayır.
- Fayllar: `server/index.ts`, `server/lobby-expiry.ts`, `server/package.json`, `godot/scripts/lobby.gd`, `godot/scripts/online.gd`, `shared/i18n/*.json` (+ `godot/shared`). Server dəyişikliyidir: birləşəndən sonra deploy lazımdır. Deploy-dan sonra 1 saatdan köhnə başlanmamış otaqlar dərhal bağlanacaq.
