# Tengri — qərarlar, 2026-12-09

Dostlar oyunda xəta gördüklərini dedilər. Bütün testlər işə salındı: qaydalar, 80 simulyasiya oyunu, Godot uyğunluğu, ekran testləri, lokal serverlə online və server smoke. Üstəlik yeni uzun test 4 tam oyunu (~290 tur) oynadı. Oyunda xəta və ya çökmə tapılmadı. Dostların gördüyü xətalar çox güman ki #93–#95-də düzəldilənlərdir.

Branch `fix/test-tapintilari`:

- **Online panel** (`godot/scripts/game.gd`, `_refresh_net`): tur vaxtı olanda "Yerini kompüterə ver" və "İdarəni geri al" paneli saniyədə ~2 dəfə yenidən qurulurdu. Ona görə toxunuş itə bilirdi. İndi panel yalnız məzmunu dəyişəndə qurulur (`_banner_sig`).
- **`layout.gd`**: ekran 40 px kənarlardan kiçik olanda `Rect2i` mənfi ölçü xətası verirdi. Bu, ekransız (headless) rejimdə çıxırdı.
- **3D prototipin qalıqları silindi**: `scripts/main.gd`, `scenes/main.tscn`, `tests/shots.*`. Onların asılı olduğu `camera_rig.gd` və `unit_view.gd` əvvəldən yox idi, ona görə kompilyasiya olunmurdu.
- **`tests/parse_check.gd`**: parse xətalı skript də `GDScript` kimi yüklənir. İndi `can_instantiate()` yoxlanır, yəni belə skript həqiqətən tutulur.
- **Testlər Windows-da da işləyir**:
  - şəkillər `%TEMP%`-ə yazılır, Linux və CI-də əvvəlki kimi `/tmp`-yə;
  - `tap_through` düyməni oyunçunun dilində axtarır və nəticəyə görə exit kodu qaytarır;
  - server smoke serveri `node --import tsx` ilə açır (`npx` Windows-da `.cmd` olduğu üçün açılmırdı).
- **Yeni `tests/soak_play.tscn`**: 4 oyun oynayır (AI, arxipelaq, 3 nəfərlik hotseat, fəth). Təsadüfi toxunur, düymələri basır, Geri edir, ekranları açır, arada save/load edir. Hər script/engine xətasını oyun və turu ilə yazır, xəta olsa exit 1 qaytarır. Oyunçunun öz save faylını sonda bərpa edir. CI-də `SOAK_ROUNDS=10` ilə işləyir.
