# Tengri qərarları, 2026-12-18

## Oyunçu uzun müddət daxil olmuş qalır, yeniləmədən sonra da

- **Nə idi:** Ramil: "hər dəfə güncəlləmə olanda və bir müddətdən bir hesaba yenidən girmək lazımdır". Səbəb serverdə deyil: serverin tokeni heç vaxt bitmir (`users.json`, yenidən başlamada da qalır). Səbəb telefon APK-sıdır (`android-latest`, `net.ocaq.tengri.godot`): GitHub Actions hər build-də **yeni** imza açarı yaradırdı (`keytool -genkeypair`). Android başqa açarla imzalanmış yeniləməni quraşdırmır, oyunu silib yenidən qurmaq lazım gəlirdi, bu da `user://net.cfg`-dəki girişi (həmçinin ayarları və oflayn oyunu) silirdi. APK hər main build-də yeniləndiyi üçün bu "bir müddətdən bir" də olurdu.
- **İndi:**
  - APK hər build-də eyni açarla, oyunun öz keystore-u ilə imzalanır (Play bundle-ın istifadə etdiyi `ANDROID_KEYSTORE_*` secret-ləri). "Yenilə" APK-nı üstündən yeniləyir, giriş qalır. Secret yoxdursa köhnə kimi təzə açar və workflow-da xəbərdarlıq.
  - Tətbiq girişi yalnız serverin öz cavabı "giriş bitib" deyəndə unudur: `401` + `signedOut: true` (köhnə serverdə onun xəta mətni). Səhv şifrə, proksi və ya otel Wi-Fi-ın 401 səhifəsi, server düşməsi girişi silmir.
  - `net.cfg` əvvəl `.tmp`-yə yazılır, sonra yerinə qoyulur: yazı yarımçıq qalsa da giriş itmir.
- **Giriş hələ də bitir (qəsdən):** yeni şifrə (bütün cihazlar), admin paneldə "hər yerdən çıxart", hesab silinməsi, "Çıxış" düyməsi (yalnız o cihazda).
- **Bir dəfəlik:** köhnə açarlar itib, ona görə APK istifadəçiləri bu yeniləmədə **son dəfə** oyunu silib yenisini qurur və bir dəfə daxil olur. Play Store oyunçularına aid deyil.
- **PR:** #40.
- **Fayllar:** `.github/workflows/godot-build.yml`, `server/index.ts` (`auth`), `godot/scripts/net.gd`. Testlər: `server/stay-signed-in.ts` (`npm test`), `godot/tests/run_tests.gd` (`_net`).
- **Deploy:** server deploy lazımdır (`signedOut`), amma onsuz da yeni tətbiq köhnə serverlə düzgün işləyir.
