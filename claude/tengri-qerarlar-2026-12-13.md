# Tengri — qərarlar, 2026-12-13

## Nailiyyət sistemi (branch `feature/achievements`)
- Ramilin istəyi: 250-dən çox nailiyyət, 15 bölmə, 5 nadirlik (Tunc, Gümüş, Qızıl, Platin, Əfsanəvi), 4 dil, serverdə saxlanma, ayrıca səhifə və açılış bildirişi. Mükafatlar **yalnız görünüşdür** (medal, nişan, ad, çərçivə): oyunda heç bir üstünlük vermir, pay-to-win yoxdur.
- Siyahı: `shared/achievements.json` (310 nailiyyət), mənbə `scripts/make-achievements.py` (yoxlamaları da var: 4 dil, artan pillələr, yalnız kosmetik mükafat). Hər nailiyyət = bir sayğac (`stats`) + hədəf; ad `sayğac_hədəf` (məs. `kills_25`). Gizli olanlar açılana qədər adını göstərmir.
- Sayğac iki mühərrikdə eynidir: `src/game/achievements.ts` və `godot/engine/achievements.gd`. Hər raundun hadisələrini sayır (`trackRound`), oyunun sonunda xülasə çıxarır (`gameSummary`), hesabın irəliləyişinə əlavə edir (`applySummary`), açılanları tapır (`evaluate`). Conformance fixture-də hər oyunun `ach` həşi var: TS və GD eyni saymalıdır.
- Hakim serverdir (`server/achievements.ts`, `server/index.ts`): tətbiq heç vaxt özü nailiyyət açmır.
  - Onlayn oyun: server hər raundu özü sayır (`Game.ach`), oyun bitəndə hər oturana bir dəfə yazır (`online:<id>`), oyun ərzində çatılanları da açır. Tərk edilmiş oyun (qalib yoxdur) "oynanmış" sayılmır, əməlləri sayılır.
  - Oflayn oyun (kompüterə qarşı): tətbiq oyunun ayarlarını və yalnız oyunçunun əmrlərini göndərir (`POST /api/achievements/offline`). Server ayarları yoxlayır (yalnız sahib olduğu hökmdar, bir insan, 30 raund rejimi qəbul olunmur), oyunu toxumdan özü yenidən oynayır və nəticəni yazır. Saxta əmr heç nə vermir. Eyni oyun ikinci dəfə sayılmır (həş açarı).
  - Növbə fayllarda saxlanır (`DATA_DIR/ach-queue`): server yenidən başlasa itmir. Açılanlar dərhal `users.json`-a yazılır, WS ilə `achievements` siqnalı gedir.
  - Bir cihazda (hotseat) və təlim oyunları sayılmır.
- API: `GET /api/achievements`, `POST /api/achievements/offline`, `POST /api/achievements/profile` (yalnız qazanılmış ad və çərçivə).
- Godot: `Awards` autoload (`godot/scripts/awards.gd`) serverdən oxuyur, oflayn oyunları göndərir (göndərilməyənlər `user://achievements-outbox.json`-da gözləyir), yeni açılanlar üçün yuxarıdan sürüşən bildiriş göstərir. Səhifə: `scenes/achievements.tscn` + `scripts/achievements_screen.gd` (cəmi və faiz, nadirliklər, son açılanlar, görünüş seçimi, 15 bölmə və zolaqları, axtarış, filtr, kartlar). Profildə "Nailiyyətlər" bölməsi. Rəng: qara obsidian fon, antik qızıl #D4AF37.
- Testlər: `scripts/achievements-test.ts` (CI-a əlavə olundu), `server/smoke.ts` (oflayn oyun, təkrar sayılmama, server yenidən başlayanda saxlanma), `godot/tests/run_tests.gd`, `godot/tests/achievement_shots.tscn` (telefon və geniş ekran, 4 dil).
- Deploy: server dəyişikliyi yalnız deploy-dan sonra işləyir: `ssh ocaq-vps "cd ~/tengri-rise-of-khans && bash server/deploy.sh"`.

## Profil rəqəmləri (Bitən oyun, Qələbə, Davam edən)
- Səhv: `/api/me` yalnız serverin yaddaşındakı oyunları sayırdı. Bitən online oyun bitəndən 10 dəqiqə sonra yaddaşdan çıxır, 2 saat hərəkətsiz qalan oyun da. Ona görə rəqəmlər demək olar həmişə 0 idi.
- Düzəliş: `profileStats` (server/achievements.ts) diskdəki bütün online oyunları sayır, üstünə server yoxladığı oflayn oyunları əlavə edir (nailiyyət hesabından: played − onlinePlayed, won − onlineWon).
- Köhnə oflayn oyunlar serverə heç göndərilməyib, onlar sayıla bilməz. Yeni tətbiqlə oynanan oflayn oyunlar sayılır.
- Yalnız server dəyişir: deploy-dan sonra işləyir, yeni APK lazım deyil.
