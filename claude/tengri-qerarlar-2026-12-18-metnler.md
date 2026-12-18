# Tengri qərarları, 2026-12-18: bütün mətnlər sadə dildə

## Ramilin istəyi: «oyunda bütün mətnlər anlaşılmır, hamısını dəyiş, hər dil üçün»
- **Araşdırmalar (109, 4 dildə):** hər izah tam cümlədir və nə verdiyini oyun dilində deyir, rəqəmlər koddan (`rules.ts`, `turn.ts`, `shared/*.json`) yoxlandı. Seçim (bir araşdırma digərini bağlayır) izaha yazılmır, çünki araşdırma ağacı onu ayrıca göstərir. 8 ad dəyişdi: Bıçqı → Mişar, Dərin şaxta → Dərin mədən, Tor → Balıq toru, Tələ → Tələlər, Ovçu itləri → Ov itləri, Xəfiyyə → Xəfiyyələr, Qam-şaman → Şamanlar, İttifaq Ticarəti → İttifaq ticarəti. Tarixi adlar qalır, izahın əvvəlində nə olduğu deyilir (məs. «Törə — qədim türklərin dövlət qanunları»).
- **Rejimlər:** «Bir telefonda / Bir kompüterdə» → «Dostlarla bir telefonda / kompüterdə» (EN Pass and play, TR «Tek telefonda / bilgisayarda birlikte», RU «Вместе на телефоне / компьютере»). Oyun qurma ekranının başında hər rejim üçün qısa izah qutusu var (kompüterə qarşı, dostlarla bir cihazda, onlayn).
- **Onlayn oyun növü:** «Hamıya açıq / Gizli» → «Açıq oyun / Gizli oyun», bölmə adı «Kim qoşula bilər». Açıq oyun «Açıq oyunlar» siyahısında görünür, hər kəs qoşula bilər. Gizli oyun heç bir siyahıda görünmür, yalnız 6 rəqəmli otaq kodunu alan dostlar qoşulur. «Dəvət kodu» → «Otaq kodu».
- **Oyun bələdçisi (16 dərs):** bütün dərslər yenidən yazıldı, dəqiq qaydalarla (qışla səviyyələri, şəhər yeri = səviyyə + 1, sərkərdə 4-cü səviyyədən, zəbt qaydası, bazar 3→1, Elçilik/Andlaşma). Təlimin son mətni də düzəldi («Ox atma» → «Oxçuluq»).
- **Terminlər bütün dillərdə eyni:** xalq/krallıq → dövlət (EN nation, TR devlet, RU держава); «Online» → «Onlayn»; «bot» → «kompüter»; «Takas» → «Mübadilə»; «Doktrina» → «Döyüş üslubu»; «Komandan» → «Sərkərdə»; «Sv {n}» → «Səviyyə {n}»; «cavab −n» → «geri zərbə −n»; EN round → turn; RU hamısı «вы» formasında; TR hamısı «sen» formasında.
- **Binalar:** «Odunçu» → «Odunçu daxması», «Balıqçılıq» → «Balıqçı daxması» (EN Fishing hut, TR Oduncu/Balıkçı kulübesi, RU Рыбацкая хижина). Qışlanın EN/TR/RU adı yox idi, əlavə olundu. Körpü düyməsi EN-də «Pier» idi → «Bridge».
- **Xətalar düzəldi:** bina panelində «Sv 2 üçün Araşdırma → … (Hərbi qol)» ipucu araşdırmanın adını tərcüməsiz, budağı isə yanlış adla göstərirdi; indi araşdırma ağacındakı ad və budaq göstərilir. Ərazi adı «Tarla» (açıq yer) tarla binası ilə qarışırdı → «Çöl». Dövlət üstünlüklərində «yan-yana dəstələr güclənir» → «yanında 2 öz əsgəri olan əsgər +1 hücum, +1 müdafiə alır»; «Dağ qalaları: şəhərlər +1 müdafiə» → «şəhərlərin müdafiəsi əlavə yarım qat artır» (kodda +0,5 qatdır). Asan çətinlikdə «az qazanır» → «45% az qazanır».
- **Açar qaydası:** Azərbaycanca mətn açardır. Dəyişən açarlar kodda (TS + GDScript) da dəyişdi; server və TS mühərrikinin göndərdiyi köhnə mətnlər cədvəldə ləqəb kimi saxlanılıb ki, köhnə server və saxlanmış oyunlar da tərcümə olunsun.
- **Fayllar:** `shared/i18n/*`, `shared/techs.json`, `shared/buildings.json`, `shared/civs.json`, `shared/game.json`, `godot/scripts/{setup,home,online,lobby,account,game,profile,store_screen,layout}.gd`, `godot/scripts/ui/{academy,tutorial,tile_panel,screens,ruler_sheet,army_view,ui_kit}.gd`, `godot/engine/turn.gd`, `src/game/{turn,describe}.ts`, `server/index.ts`, `server/privacy-consent.ts`.
- **Deploy:** serverin göndərdiyi bir neçə mətn dəyişib, birləşəndən sonra deploy lazımdır. Qaydalar dəyişməyib.
- **Növbəti:** rejimləri və açıq/gizli oyunu izah edən video (ayrıca tapşırıq).

## Qısa adlar (PR: claude/short-names)

Ramil "Dostlarla bir telefonda" adını uzun bildi və "Bir cihazda" seçdi. Eyni qayda ilə digər uzun adlar da qısaldıldı: ad qısa olur, izah kiçik yazıda və ya kartda qalır.

- Rejim: "Dostlarla bir telefonda" / "Dostlarla bir kompüterdə" → **Bir cihazda** (TR Tek cihazda, EN Pass & Play, RU Одно устройство). Telefon və kompüter üçün artıq ayrı ad yoxdur (`Layout.one_device()`).
- Əsgər adları (`shared/units.json` + tərcümələr): 52 ad ≤20 hərfə endirildi, məs. "Mali zəhərli ox oxçusu" → "Zəhərli oxçu", "Zənburək (dəvə topu)" → "Zənburək", "Avar zirehli nizəli atlısı" → "Avar nizəli atlısı". Mötərizədəki izahlar adlardan çıxdı.
- Dövlətə xas əsgər adları (`civs.json` `unitNames`): 15 ad, əsasən rusca "конный лучник" → "лучник".
- Gəmilər: İngiltərə "Kral donanması gəmisi" → "Kral gəmisi", Bizans "Dromon (yunan atəşi)" → "Dromon".
- Araşdırmalar: "Mühasirə mühəndisləri" → "Mühasirə ustaları" (TR Kuşatma ustaları), TR "İmparatorluk Muhafızları" → "İmparator muhafızı", RU "Железные инструменты" → "Железные орудия".
- Düymə və başlıqlar: "Dövlətimi / hökmdarımı dəyiş" → "Dövləti dəyiş", "Otaq ayarlarını dəyiş" → "Otaq ayarları", "Dostu oyuna dəvət et" → "Dost dəvət et", "Təklifi geri götür" → "Geri götür", "Tələb (ultimatum)" → "Tələb", "Sənə gələn təkliflər" → "Gələn təkliflər", "Göndərdiyim gözləyən təkliflər" → "Göndərdiklərim", "Cavab gözləyən istəklər" → "Gözləyən istəklər", "Onlayn oyunlara qayıt" → "Onlayn oyunlar", "Yerini kompüterə ver" → "Kompüterə ver", "Başqa hökmdarlar üçün mağazaya keç" → "Daha çox hökmdar"; EN "Against the computer" → "Vs Computer".
- Qaydalar və rəqəmlər dəyişməyib.
