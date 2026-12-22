# Admin panel: bir səhifə, bir menyu (2026-12-22)

## Nə dəyişdi
- Əvvəl iki ayrı səhifə idi: `…/<ADMIN_PATH>/` (İcmal, İstifadəçilər, Oyunlar, Şikayətlər, Oyun şikayətləri, Kuponlar) və ayrıca `…/analytics` (11 bölmə). Analitikaya getmək üçün «Analitika →» düyməsi, geri qayıtmaq üçün «Köhnə panel» lazım idi; oyunçu da iki yerdə idi.
- İndi bir səhifədir (`server/admin.html`), bir menyu var, qruplarla: Əsas (İcmal, Oyunçular, Oyunlar, Şikayətlər, Kuponlar), Gəlir və Qut (Gəlir hesabatı, Alışlar, Reklam, Qut iqtisadiyyatı), Statistika (Hökmdarlar, Sandıqlar, Sayt), Sistem (Audit, Ayarlar).
- İcmal açılan kimi: böyük rəqəmlər (indi onlayn, bu gün aktiv, bu gün qeydiyyat, cəmi oyunçu, bu gün/bu ay gəlir), «Diqqət tələb edir» siyahısı (açıq şikayətlər, Play versiyası oxunmur, e-poçt yox, analitika söndürülüb), sonra hər iki köhnə icmalın bütün rəqəmləri, oyunlar, xalqlar, tətbiq versiyası, server.
- Oyunçular: bir siyahı (axtarış, sıralama, səhifələr, onlayn nöqtəsi, oyun sayı) və bir oyunçu səhifəsi: analitika + bütün alətlər (blokla, cihazlardan çıxart, hesabı sil (PR #39 təsdiq qutusu ilə), Premium, hökmdar hədiyyəsi, Qut hədiyyəsi və düzəlişi, məktub, iadə, oyunları, cihazlar, tranzaksiyalar sözlə).
- Şikayətlər: oyun haqqında və oyunçu haqqında bir səhifədə; açıq sayı menyuda qırmızı nişanla.
- Telefonda menyu yuxarıda bir sıra düymədir, həmişə görünür (gizli ☰ yoxdur).
- `…/analytics` köhnə əlfəcinlər üçün eyni səhifəni açır (`#ads`, `#reports` və s. işləyir).
- Kiçik xəta düzəldi: köhnə paneldə məktub mətni qutusunun id-si modalın öz id-si ilə eyni idi (`mbody`), ona görə oyunçu səhifəsindəki «Məktub göndər» düyməsi xəta verib heç nə göndərmirdi. İndi `mtext`.
- Moderatorlar yalnız analitika bölmələrini görür (əvvəlki kimi).

## Fayllar
- `server/admin.html` (yeni vahid səhifə), `server/admin-analytics.html` silindi.
- `server/index.ts`: `…/analytics` da `admin.html`-i verir.
- `server/admin-panel-test.ts` (yeni): səhifənin skripti, bütün API çağırışları, menyu bölmələri, id-lər yoxlanır; `npm test`-ə əlavə olundu.
- `server/admin-path-test.ts`, `server/admin-path.ts`, `server/ANALYTICS.md`.

## Deploy
Server deploy lazımdır (səhifə serverdən gəlir).
