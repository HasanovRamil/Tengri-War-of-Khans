# Qərarlar — 2026-12-24: yeni oyunçunu saxlamaq

Məqsəd: yeni oyunçu ilk gün oyundan çıxmasın və ertəsi gün qayıtsın. Üç ayrı PR.

## PR #PR1 — Təlimdə döyüş və ilk oyunlar asan

**Təlim (godot/scripts/ui/tutorial.gd)**
- "Əsgər hazırla" ilə "Təlim tamamlandı" arasına 3 addım: Kəndi tut, Düşmən əsgərini vur, Zəif düşmən şəhərini tut. Cəmi 17 addım.
- Kənd və şəhər addımının kartı vəziyyətə görə dəyişir: apar → «Turu bitir» (bir tur dayanmalıdır) → «Kəndi tut» / «Şəhəri tut» → «Turu bitir». Halqa əvvəl əsgərin, əsgər seçiləndə hədəfin üstündədir.
- Yalnız təlim oyununda (App.start_tutorial) hazır vəziyyət: döyüş başlayanda paytaxtın yanında hazır atlı (rider) verilir, ən yaxın boş kənd hədəfdir; kənd tutulandan sonra atlının yanında 1 can ilə zəif düşmən piyadası çıxır; sonra ən yaxın boş kənd düşmənin kiçik şəhərinə çevrilir. Hədəflərin üstündən bulud götürülür.
- Təlim bitənə qədər kompüter bu əsgərlərə, xanalara və şəhərə toxunmur, sənin əsgərlərinə hücum etmir (game.gd `guard_orders`, yalnız təlim oyunu). Mühərrik (src/game, godot/engine) dəyişmədi.
- Testdə üç döyüş 7 turda bitir, hökmdar və atlı sağ qalır, oyun davam edir.
- İlk adi kompüter oyununda (first_ai_game) hazır vəziyyət yoxdur: əsgərin yanında (4 xana) boş kənd, 2 xana içində döyüşdə ölmədən vura biləcəyi düşmən, 4 xana içində boş düşmən şəhəri yoxdursa, addım gözlətmədən ötürülür.
- Son kart: hər iki tutma olubsa təsdiqlənmiş mətn; olmayıbsa "kənd və düşmən şəhəri tutdun" hissəsi çıxır.
- Ana ekran düymələri "Yeni oyun" və "Onlayn oyun" adlanır (sənəddə "Oyun qur"/"Dostla oyna" deyilmişdi): son mətndə əsl adlar yazılıb.

**İlk 2 oyun asan (app.gd, setup.gd, game.gd)**
- `settings.cfg` → `app/ai_games_done`: kompüterə qarşı sona çatan oyunlar (qələbə və ya məğlubiyyət). Təlim, bir telefon və onlayn sayılmır. Bir oyun bir dəfə sayılır.
- 2-dən az olanda "Oyunu qur" (yalnız kompüter rejimi) Asan ilə açılır və altında "Asan: Yeni oyunçu üçün tövsiyə olunur" yazılır. Xəritə ölçüsü (16×16) və rəqib sayı (3) dəyişmir.
- Yeni oyunçu çətinliyi özü seçsə, `app/difficulty_pick` saxlanır və növbəti dəfə o açılır.
- Köhnə oyunçular: yeni versiya ilk açılanda `settings.cfg` artıq varsa, sayğac 2 yazılır, onlara heç nə dəyişmir. Tamamilə yeni quraşdırmada 0-dan başlayır.

**Mətnlər**: 22 yeni sətir, 11 dilə (shared/i18n) əlavə olundu.

**Testlər**: tests/tutorial_shots (döyüşlər oynanır), yeni tests/new_player_shots (CI-yə əlavə olundu).

**Telefonda yoxlanmalıdır**: real Android telefonda hələ yoxlanmayıb.
