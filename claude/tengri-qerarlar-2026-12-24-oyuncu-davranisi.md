# Oyunçu davranışı analitikası (2026-12-24)

## Məqsəd
Ramil oyunçuların nə etdiyini, neçə dəqiqə oynadığını, harada çıxdığını görmək istəyir: oyun dizaynını buna görə düzəltmək üçün.

## Nə var idi
`godot/scripts/analytics.gd` + `server/analytics.ts` artıq quraşdırma, sessiya, heartbeat, giriş/qeydiyyat və reklam hadisələrini yazırdı (toplama açarı söndürülü). Ekran, oyun rejimi, təlim addımı və "harada çıxdı" yox idi, paneldə də davranış səhifəsi yox idi.

## Nə dəyişdi
- Tətbiq yeni hadisələr göndərir: `screen` (hər `App.go` və sessiyanın ilk ekranı), `game_start` (ai / hotseat / online / tutorial, `resumed`), `game_end` (won/lost, tur), `game_leave` (yarımçıq qoyulan oyun və turu; onlayn üçün yox), `tutorial_step`, `tutorial_end` (sona çatdı və ya ✕).
- Server hər sessiyanın son yerini saxlayır (`app_sessions.last_screen`, miqrasiya `analytics-003`).
- `GET /api/admin/analytics/behavior?range` və paneldə «Oyunçu davranışı» bölməsi (Əsas qrupunda, İcmaldan sonra): orta/median sessiya, D1/D7/D30, harada çıxırlar, təlimin hansı addımında qalırlar, yeni oyunçunun yolu, sessiya uzunluğu, ekranlar, oyun rejimləri, gün-gün, ilk günə görə geri qayıtma.
- Testlər: `server/analytics-test.ts` (davranış ssenarisi), `server/admin-panel-test.ts`.

## Fayllar
`godot/scripts/app.gd`, `godot/scripts/analytics.gd`, `godot/scripts/game.gd`, `godot/scripts/ui/tutorial.gd`, `server/analytics.ts`, `server/admin-analytics.ts`, `server/admin.html`, `server/analytics-test.ts`, `server/admin-panel-test.ts`, `server/ANALYTICS.md`.

## Açılması üçün nə lazımdır
1. PR birləşir, server deploy olunur.
2. Yeni build (Android/PC/web) çıxır: hadisələri tətbiq göndərir.
3. Məxfilik siyasəti v4 bu PR-dadır (4 dildə). Yeni build Play-ə çıxandan sonra paneldə Ayarlar → toplama açılır. O vaxta qədər tətbiq heç nə göndərmir.

## Məxfilik siyasəti: versiya 4 (Ramil «Əlavə et» dedi, 2026-12-24)
Köhnə mətn (v3) deyirdi: hesabsız oyunlar serverə göndərilmir, analitika şirkətlərinin izləmə alətləri yoxdur. İkincisi doğru qalır (hər şey öz serverimizdədir), amma birincisi hesabsız quraşdırmaların istifadə statistikası ilə ziddiyyət yaradırdı. `shared/privacy.json` (az, tr, en, ru) belə dəyişdi:
- Girişdə: «Hesabsız oynanan oyunların gedişi serverə göndərilmir; tətbiqdən istifadə statistikası (3-cü bölmə) isə hesab olmadan da göndərilir.»
- 3-cü bölməyə yeni bənd: «**Tətbiqdən istifadə statistikası** (hesab olsa da, olmasa da): tətbiqin bu quraşdırma üçün yaratdığı təsadüfi kod (cihaz identifikatoru deyil, tətbiqi silsəniz yenisi yaranır), tətbiqi nə vaxt açıb bağladığınız və ekranda nə qədər qaldığı, hansı ekranları açdığınız, hansı oyun rejimini başladığınız, bitirdiyiniz və ya yarımçıq qoyduğunuz (tur nömrəsi ilə), təlimin hansı addımına çatdığınız, cihazın modeli, əməliyyat sistemi, tətbiqin versiyası, ekran ölçüsü və dil. Oyundakı əmrləriniz və yazdığınız heç nə göndərilmir. Bunu yalnız Oyunu yaxşılaşdırmaq üçün öz serverimizdə saxlayırıq.»
- 4-cü bölmədə qanuni maraq bəndi artıq «ümumi saylara baxıb Oyunu yaxşılaşdırmaq» deyir: ora «və tətbiqdən istifadə statistikası» əlavə etmək.
- 7-ci bölməyə: «**Tətbiqdən istifadə statistikası**: ən çox 13 ay, sonra silinir.» (`ANALYTICS_EVENT_RETENTION_DAYS`, standart 395 gün.)
- Versiya 4: hesabı olan oyunçulara qaydalar yenidən göstərilir (privacy-consent axını).
- Saxlama vədinə uyğun olaraq `Analytics.prune` indi sessiyaları və 13 aydır görünməyən quraşdırmaları da silir (əvvəl sessiyalar 2 il, quraşdırmalar həmişəlik qalırdı).
