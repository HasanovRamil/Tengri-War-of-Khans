# Qərarlar — 2026-12-24: bütün səhifələrin testi

`main` (cb21718, build 2477) telefon (540×1170) və kompüter ölçüsündə səhifə-səhifə yoxlandı. Branch: `fix/sehife-testi-xetalari`.

| Xəta | Düzəliş | Fayl |
|---|---|---|
| 16:9 ekranlarda «Pəncərə» və «Oyundan çıx» «MAĞAZA» kartının üstünə düşürdü | Kiçik kartlar həmişə alt düymələrdən yuxarıda dayanır | `godot/scripts/home.gd` |
| Android «Geri» düyməsi oyunu bağlayırdı | Üstdəki pəncərəni bağlayır; pəncərə yoxdursa «‹» düyməsi kimi işləyir; oyunda menyunu açır; ana səhifədə oyundan çıxır. Yeni pəncərənin bağlama düyməsi `UiKit.BACK_CLOSES` qrupuna əlavə olunmalıdır | `godot/scripts/app.gd`, `ui/ui_kit.gd`, `ui/screens.gd` |
| Təlim odunçu daxması üçün səhv səbəb («taxta çatmır») deyirdi | «Meşəçilik» yoxdursa bunu deyir, qalan halda «meşə xanası və ya yemək» (11 dil) | `godot/scripts/ui/tutorial.gd`, `shared/i18n` |
| Profil hökmdarları 168-dən sayırdı | Kolleksiya kimi bütün siyahıdan (602) sayır | `godot/scripts/profile.gd` |
| Hökmdar mağazasında dövlət adları kəsilirdi | Ad kiçilir, sonra iki sətrə keçir | `godot/scripts/ruler_store.gd` |
| «Fatih Sultan Mehmet» / «Mehmed» | Hər yerdə «Mehmed» | `shared/civs.json` |
| Mətn taxta çərçivənin üstünə düşürdü | Yan boşluq artırıldı, oyundakı panelin küncləri kiçik çəkilir | `ui/yurt.gd`, `ui/tile_panel.gd` |
| Gözləmə otağında kodu kopyalayandan sonra jurnala xəta yazılırdı | Düymənin öz tween-i işlədilir | `godot/scripts/lobby.gd` |

**Testlər:** yeni `tests/back_and_layout` (CI-də). `tests/nav_crawl` qeydiyyatda yaşı göndərir və girişli səhifələri də gəzir.

**Telefonda yoxlanmalıdır:** Android «Geri» düyməsi real telefonda hələ yoxlanmayıb.
