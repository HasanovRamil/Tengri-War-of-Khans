# Tengri qərarları, 2026-12-19: onlayn ekranı nümunə şəkil kimi

## Ramilin istəyi: «bu səhifəni də et» (onlayn ekranının nümunə şəkli)
- **Görünüş:** ana menyu ilə eyni yurd fonu. Yuxarıda «‹» geri, dəbilqə və «ONLAYN», «Dostlar» kapsulu, yaşıl kapsulda daxil olan oyunçunun adı. Sonra böyük «Sürətli oyun» kartı (atlı oxçular, «Oyun axtar»), «Otaq yarat» və «Otağa qoşul» kartları, «Açıq oyunlar» siyahısı, altında «Oyunlarım» (süzgəclərlə). Ən altda hörgülü zolaqda səs düymələri və ana menyu düyməsi, bir sətir.
- **Qrafika:** nümunə şəkildən kəsilib (`godot/art/ui/on_*.webp`), yazılar silinib, kodda 4 dildə yazılır. Fon, dil kapsulu, zolaq və dairəvi düymə ana menyunun `hm_*` şəkilləridir. Kəsmə skripti layihə qovluğunda: `tengri-onlayn/source/sprites.py`.
- **Şəkildə olub oyunda olmayanlar:** «1,250 Qut +» → «Dostlar» (dəvətlər və dostluq təklifləri qırmızı sayla, köhnə zəng düyməsinin işi); «12 Oyunçu» → daxil olan oyunçunun adı (serverdə onlayn oyunçu sayı yoxdur), toxunanda profil. Reytinq düyməsi → səs cavabı. «Oyun axtar» təsadüfi rəqib axtarmır: ən çox adam olan açıq oyuna qoşulur; açıq oyun yoxdursa «Açıq oyun yarat» olur və quruluş ekranını açır.
- **Şəkildə olmayan, amma saxlanan:** «Oyunlarım» (davam edən, gözləyən, bitmiş oyunlar). Sənin növbən olan oyunun düyməsi qızılı, digərləri tunc rəngdədir. Hökmdar alınmayıbsa düymələr sönükdür, böyük kart mağazaya aparır.
- **Ölçülər:** düzən nümunənin pikselləri ilə (756×1344); üst sıra və zolaq yerində qalır, kartlar və siyahılar aralarında sürüşür. Planşetdə və PC-də ortada 9:16 sütun.
- **Test:** `godot/tests/online_screen_shots.tscn` (serversiz: 4 ölçü, 4 dil, boş siyahı, hökmdarsız hal, düymələrin hara apardığı); CI siyahısına əlavə olundu. `online_shots` lokal serverlə keçir.
- **Fayllar:** `godot/scripts/online.gd`, `godot/scripts/home.gd` (`outlined` paylaşılır), `godot/art/ui/on_*.webp`, `shared/i18n/*.json` (10 yeni mətn), `godot/tests/online_screen_shots.*`, `.github/workflows/tests.yml`, `docs/ui/onlayn/`.
- **Deploy:** server dəyişməyib. Yeni build (Android, Windows, Web) lazımdır.
