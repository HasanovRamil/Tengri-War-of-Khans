# «Yeni versiya var» banneri yalnız Play-də çıxmış versiya üçün – 2026-12-24

Telefonda 1.0.2399 açıq idi, Play-də yeni versiya yox idi (2436 Google yoxlamasında), amma ana ekranda «Yeni versiya var / Yenilə» çıxırdı.

**Səbəb:** server (`/api/app-version`, `android`) Play Developer API-dən buraxılış trekini oxuyur və "completed" buraxılışı Play-də çıxmış sayırdı. Google API-si yükləmə yoxlamaya göndəriləndə onu dərhal "completed" göstərir: yoxlamada olanla oyunçuya açılanı ayırmır.

| Dəyişiklik | Fayl |
|---|---|
| Play oyunu yeniləməni Play-in özündən soruşur (in-app updates, `AppUpdateManager.getAppUpdateInfo`, JavaClassWrapper ilə). Banner yalnız Play bu oyunçuya yeniləmə təklif edəndə çıxır. Play-dən soruşmaq mümkün olmayanda serverə baxır. | `godot/scripts/boot.gd` |
| `com.google.android.play:app-update:2.1.0` yalnız Gradle (AAB) build-ə əlavə olunur | `godot/addons/play_update/` |
| R8 Play kitabxanasını silməsin | `scripts/ci/android-r8.py` |
| Server yeni versiyanı yalnız trek onu `PLAY_LIVE_HOURS` (72) saat "completed" göstərəndən sonra sayır (köhnə build-lər üçün); admin düyməsi dərhal təsdiqləyir | `server/play-live.ts`, `server/index.ts`, `server/admin.html` |
| Testlər | `server/play-live-test.ts`, `server/play-recheck-test.ts`, `godot/tests/update_notice_shots.gd` (`TENGRI_PLAY_UPDATE`, `EXPECT_NOTICE`) |

Debug APK (`net.ocaq.tengri.godot`) və kompüter versiyası əvvəlki kimi qalır. Play in-app yoxlaması real telefonda hələ yoxlanmayıb.
