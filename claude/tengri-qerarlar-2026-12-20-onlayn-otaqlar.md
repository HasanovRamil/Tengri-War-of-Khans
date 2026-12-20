# Onlayn oyunlar siyahısı: otaq adı, gizli otaq, axtarış (2026-12-20)

## Nə dəyişdi
- Onlayn ekranında "Oyunlarım" və "Açıq oyunlar" bir siyahıda birləşdi: **Oyunlar**.
  - Axtarış: otaq adına və ya qurucunun adına görə.
  - Filtrlər: Hamısı · Açıq · Davam edən · Gizli. Bitmiş oyunlar onlayn ekranında yoxdur: profildə **Bitmiş oyunlarım** bölməsindədir (Nəticələr düyməsi ilə).
  - Əvvəl mənim oyunlarım (növbəm olan yuxarıda), sonra başqalarının otaqları: açıq (Qoşul), gizli (kilid, Qoşul → şifrə sətri), dolu (Dolu), davam edən (Başlayıb).
  - 12 sətirdən sonra "Daha çox göstər".
- Otaq yaratmaq: **Otaq adı** (istəyə görə, 3–24 simvol: hərf, rəqəm, boşluq, - _ . ' ! ? #), **Açıq oyun / Gizli otaq**. Gizli otaq üçün **şifrə** (4–32 simvol) məcburidir.
- Gizli otaq siyahıda kilidlə görünür, kodu göstərilmir. Doğru şifrə serverdən otaq kodunu alır, sonra adi qoşulma gedir. Otaq kodu ilə qoşulma və dəvətlər əvvəlki kimi işləyir.
- Şifrəsiz gizli otaqlar (köhnə tətbiqlər) siyahıya düşmür: yalnız kodla.

- Otaq ayarı **Eyni hökmdarlarla oynamaq: Olmaz / Olar** (`settings.sameCivs`). Olar olanda bir neçə oyunçu eyni dövləti və hökmdarı seçə bilər; ordu rəngləri `distinctColors` ilə ayrılır, kompüter yenə tutulmamış dövlət götürür. İki nəfər eyni dövlətlə oturubsa "Olmaz"a qaytarmaq olmur.

## Server
- `settings.name`, `Game.passHash` (scrypt, heç kimə göndərilmir), `summary.locked`, `summary.host`.
- `GET /api/rooms`: başqalarının görə bildiyi otaqlar (açıq, şifrəli, dolu, davam edən), ən çox 60.
- `POST /api/rooms/:id/unlock {password}` → `{id, code}`. 8 səhv şifrədən sonra 10 dəqiqə bağlanır.
- `/api/lobby` köhnə tətbiqlər üçün dəyişmədi. Yeni tətbiq köhnə serverdə `/api/lobby`-yə qayıdır.

## Fayllar
server/index.ts, server/smoke.ts, godot/scripts/online.gd, setup.gd, lobby.gd, godot/tests/online_screen_shots.gd, shared/i18n/*.json

Otaq adları üçün söyüş filtri yoxdur (istifadəçi adları kimi).
Server deploy-dan sonra işləyir.
