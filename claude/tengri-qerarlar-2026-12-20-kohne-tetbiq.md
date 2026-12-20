# Tengri qərarları, 2026-12-20: köhnə tətbiq bağlanmır

## Köhnə versiyada oyun davam edir (Ramilin istəyi)
- **Problem:** qaydalar v3 olandan sonra köhnə tətbiq (qaydalar v2 ilə) «Oxudum, qəbul edirəm» basanda server `version !== 3` deyib rədd edirdi: «…köhnə versiyasındasansa, oyunu yenilə». Pəncərə bağlanmırdı, oyunçu yalnız hesabdan çıxa bilirdi. Köhnə tətbiqdən qeydiyyat da eyni səbəbdən alınmırdı.
- **İndi:** server tətbiqin göstərdiyi köhnə qaydaların qəbulunu da qəbul edir və hesabda həmin versiyanı saxlayır (`consentVersion`), yenisini heç vaxt aşağı salmır. Oyunçu oynamağa davam edir. Tətbiqi yeniləyəndə yeni tətbiq versiyanın aşağı olduğunu görür və yeni mətni bir dəfə soruşur (`Store.needs_privacy`, dəyişməyib).
- **Qeydiyyat:** ən azı qaydalar v2 lazımdır (yaş yoxlaması v2-də başlayır). Qaydalardan əvvəlki tətbiq (Play-də 17 dekabr build-i kimi) və v1 tətbiqi hələ də hesab yarada bilmir: onlarda yaş yoxlaması yoxdur. Bu tətbiqlərdə mövcud hesabla giriş və oyun işləyir.
- **`/api/me/consent`:** 1…cari versiya qəbul olunur. v2 və yuxarı yaş istəyir (13 yaşdan kiçik hesab silinir, əvvəlki kimi). v1 yaş istəmir (o mətndə yaş yox idi).
- **«Yeni versiya var»:** Android-də artıq var (`godot/scripts/boot.gd`, #26): girişdə yuxarıda kiçik zolaq, «Yenilə» və ✕. Məcburi deyil. Kompüter özü yenilənir, web həmişə yenidir.
- **Fayllar:** `server/index.ts`, `server/privacy-consent.ts`.
- **Deploy:** server dəyişikliyidir, birləşəndən sonra deploy lazımdır.
