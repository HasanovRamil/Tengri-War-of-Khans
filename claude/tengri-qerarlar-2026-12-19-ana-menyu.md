# Tengri qərarları, 2026-12-19: ana menyu nümunə şəkil kimi

## Ramilin istəyi: «ana səhifə göndərdiyim şəkil kimi olsun, loqo bizim öz loqomuz»
- **Görünüş:** ana menyu yurdun içindən açıq pərdələrə, günəş doğarkən çöl düşərgəsinə baxır. Solda dayanan döyüşçü fonun bir hissəsidir. Rejimlər yerdə dairəvi medalyonlardır: böyük «Davam et» (içində «Tur N»), «Kompüterə qarşı», «Onlayn», «Bir cihazda». Altda «Təlim / Mağaza / Profil» lövhələri, hörgülü zolaqda səs düymələri, ən altda bir sətir (dövlət sayı, versiya).
- **Qrafika:** hamısı Ramilin nümunə şəklindən kəsilib (`godot/art/ui/hm_*.webp`): fon (düymələr və yazılar silinib), 4 medalyon, oyunçu kartı, dil kapsulu, sağ üst çərçivə, lövhələr, dairəvi düymə, zolaq. Yazılar şəkildən silinib, kodda 4 dildə yazılır. Loqo bizim `logo.webp`-dir. Kəsmə skriptləri layihə qovluğunda: `tengri-ana-menyu/source/`.
- **Şəkildə olub oyunda olmayanlar:** «Level 44» → hökmdar kolleksiyası (sahib olunan / 168, zolaq); «1,250 Qut +» → dil seçimi (qlobus, dilin adı, ▾); poçt → nailiyyətlər; reytinq və «i» düymələri → səs effektləri, musiqi, səs cavabı (PC-də + tam ekran, çıxış); «12 Oyunçu» sayı göstərilmir (serverdə belə məlumat yoxdur). Hesab yoxdursa kartda «Daxil ol» yazılır.
- **Saxlanmış oyun yoxdursa:** böyük medalyon «Kompüterə qarşı» olur, «Onlayn» və «Bir cihazda» yuxarı keçir.
- **Ölçülər:** düzən nümunənin öz pikselləri ilə (756×1344) qurulur. Uzun telefonda fon ekranı örtür, medalyonlar və loqo fondakı yerində qalır; üst sıra yuxarı, lövhələr aşağı kənara yapışır. Planşetdə və PC pəncərəsində ortada 9:16 sütun, yanlarda bulanıq fon.
- **Test:** `godot/tests/home_shots.tscn` (4 ölçü, saxlanmış oyunla və oyunsuz, 4 dil, düymələrin ekranda olması və hara apardığı); CI siyahısına əlavə olundu.
- **Fayllar:** `godot/scripts/home.gd`, `godot/art/ui/hm_*.webp`, `godot/tests/home_shots.*`, `.github/workflows/tests.yml`.
- **Deploy:** server dəyişməyib. Yeni build (Android, Windows, Web) lazımdır.

## Bir-birə eyni (PR: claude/ana-menyu-birebir)
Ramil telefonundakı görünüşü göndərdi: «oxşayır, amma tam eyni deyil, birebir eynisini et».
- **Həmişə 4 medalyon** şəkildəki yerlərdə. Saxlanmış oyun yoxdursa böyük medalyon «Yeni oyun» olur (kompüterə qarşı oyun qurmağa aparır).
- **Nisbət:** hər şey ekranın enindən ölçülür (şəkildəki nisbət). Uzun telefonda şəkil aşağıda durur, yuxarıda yurdun damı uzanır, üst sıra ekranın başındadır (`hm_bg` 460 px dam əlavəsi ilə).
- **İkonlar şəkildəki kimi:** sağ üstdə məktub (Dostlar) və dişli (Ayarlar); alt zolaqda səs, musiqi, kubok (Nailiyyətlər), «i» (Oyun bələdçisi). PC-də + tam ekran, çıxış. Səs cavabı və dil Ayarlarda qalır.
- **Sikkə kapsulu:** sahib olunan hökmdarlar / hamısı, «+» mağazaya aparır. Kartda «Level» yerinə nailiyyətlər (★ N/M + zolaq).
- **«12 Oyunçu»:** serverdə yeni `GET /api/online` (yalnız say, ad yoxdur). Medalyonda yaşıl nöqtə və altda say kapsulu. Server deploy olunana qədər kapsul görünmür.
- **İşıq:** medalyonların ətrafındakı narıncı/mavi işıq və qığılcımlar şəkildən götürüldü.
- **Fayllar:** `godot/scripts/home.gd`, `godot/scripts/ui/academy.gd` (`open_guide`), `godot/art/ui/hm_*.webp`, `server/index.ts`, `server/smoke.ts`, `shared/i18n/*` («Yeni oyun», «{n} oyunçu»).
- **Deploy:** server deploy lazımdır (oyunçu sayı üçün).
