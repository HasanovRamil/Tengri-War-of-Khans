# itch.io səhifəsi: yeni dizayn, devlog və məhsullar

Hamısı hazırdır, amma itch.io-da heç nə dəyişməyib. Sən baxıb "olar" deyəndən sonra yerləşdirilir.
Devlog yeni dizayn (PR 55 və 56) Windows/Mac/veb versiyasına çıxandan sonra paylaşılmalıdır, yoxsa oyunçular yazılanı oyunda görməz.
Şəkillər bu qovluqdadır: `cover-630x500.png`, `banner-960x300.png`, `background-1920x1080.jpg`, `screenshots/` (9 şəkil).

---

## 1. Oyun səhifəsi (Edit game)

**Title:** Tengri: War of Khans (dəyişmir)
**Short description / tagline:** Free browser strategy: Turkic khaganates vs. world empires, 54 civilizations (dəyişmir)
**Cover image:** `cover-630x500.png`
**Genre / Tags:** indiki kimi qalır (4X, Hex Based, Historical...). Yalnız **Low-poly** tag-ı əlavə et.
**Pricing:** indiki "Name your own price" qalır (sub-product satışı üçün ödəniş açıq olmalıdır).
**Screenshots:** `screenshots/` qovluğundakı 9 şəkil, bu sırayla:
1. 1-yurt-home (yeni ana menyu, yurd)
2. 2-map (xəritə)
3. 3-research (araşdırma ağacı)
4. 4-turn-draw (sıra püşkü)
5. 5-collection (hökmdar kolleksiyası)
6. 6-ruler (hökmdar kartı)
7. 7-qut-shop (Qut mağazası)
8. 8-online-lobby (onlayn gözləmə otağı)
9. 9-diplomacy (diplomatiya)

Qeyd: 2-map köhnə üst paneldən çəkilib (xəritənin özü eynidir). Oyun ekranının yeni HUD-la yaxşı şəkli olanda onu dəyişərik.

### Theme (Edit theme)
İndiki tema göy-qızılıdır (`#0E1229` fon, `#E9B949` düymə). Yeni dizayna görə:

| | Rəng |
|---|---|
| Background | `#1E1610` (tünd qəhvəyi) |
| Inner column | `#2B2017` |
| Text | `#EADCC4` (krem) |
| Link | `#4FB3AA` (firuzəyi, loqonun lenti) |
| Button | `#C8913F` (tunc) |
| Header image | `banner-960x300.png` (ortada) |
| Background image | `background-1920x1080.jpg`, "Repeat: no", "Position: top" |
| Font | Header: "Cinzel" və ya "Merriweather"; body: "Lato" |

### Description (səhifənin mətni, ingiliscə)

Hazırkı mətnini əsas götürdüm, yalnız köhnəlmiş yerləri dəyişdim: "rulers are one-time purchases, no ads" yerinə Qut və kolleksiya, "Android coming soon" saxlanıb, yeni yurd görünüşü əlavə olunub. Qalan hissələr (dillər, AI Disclosure, fayllar) olduğu kimi qalır.

```html
<h2>Lead the steppe. Outplan every empire.</h2>
<p>Attila or Suleiman? Genghis Khan or Caesar? Pick a ruler, raise his army and conquer the map in a turn-based strategy game about the Turkic khaganates and the great empires of history.</p>
<p><strong>▶ Free to play in your browser, no download needed. Click Run game above.</strong></p>

<h3>⛺ New: the yurt update</h3>
<p>Every menu has been redrawn in a warm low-poly style: a felt yurt with carpets, chests and a door open to the steppe. New logo, new home screen, a ruler collection, daily rewards and a shop. Read the devlog below.</p>

<h3>⚔ Everyone moves in the same turn</h3>
<p>All players plan their moves at the same time, then the round plays out live on the map, in the turn order drawn at the start of the match. No waiting for the others, just outthink them.</p>

<h3>👑 54 civilizations, 3 historical rulers each</h3>
<p>Attila, Modu Chanyu, Bilge Khagan, Alp Arslan, Timur, Mehmed the Conqueror, Shah Ismail, Tomyris, Alexander, Caesar, Basil II, Napoleon and many more, each with his own portrait and strengths. Collect them in three rarities: Standard, Rare and Epic.</p>

<h3>🛡 Every ruler leads his own army</h3>
<p>10, 11 or 12 unit types per ruler, with signature units such as the Janissary, Qizilbash, Legionary, Samurai, war elephants and the camel-mounted Zamburak.</p>

<h3>🏰 Build an empire, take their capitals</h3>
<p>Farms, hunting lodges, lumber camps, quarries, gold mines and ports, upgraded to level 3 and worked by your villagers. Then march on Constantinople.</p>

<h3>📜 Research in six directions</h3>
<p>The tree branches out from your ruler: Land, Horse, Forest, Mountain, Sea and State.</p>

<h3>Also inside</h3>
<ul>
<li>Diplomacy in three modes: classic, alliances from the start, or no alliances at all, only war</li>
<li>Fog of war, generals, and rebellion when your king falls</li>
<li>Play against the computer, pass-and-play with 2 to 8 players on one device, or online with friends: share a 6-digit room code</li>
<li>Daily streak, weekly leaderboard, achievements and an Academy for new players</li>
</ul>

<h3>🪙 What's free?</h3>
<p>The game is free, and so is every match mode. <strong>Qut</strong> is the in-game currency: you earn it by playing (25 Qut for every online win, 5 for a loss, plus levels, daily streak, weekly leaderboard and achievements) and spend it on chests and Epic rulers. If you want more, Qut packs are sold right here on itch. No subscriptions, and no ads on PC and in the browser.</p>

<h3>💻 Platforms</h3>
<p>Browser, Windows and macOS. One account for all platforms: your rulers, Qut and online games are the same everywhere. Android version coming soon to Google Play.</p>

<p>Languages: English, Azərbaycanca, Türkçe, Русский</p>

<h3>Azərbaycanca</h3>
<p>Tengri: Xaqanların Savaşı — türk xaqanlıqları və dünya imperiyaları haqqında növbəli strategiya oyunu. 54 xalq, hər birində 3 tarixi hökmdar və öz ordusu. Yeni yurd görünüşü, hökmdar kolleksiyası və gündəlik mükafatlar. Brauzerdə pulsuz oyna, yükləməyə ehtiyac yoxdur.</p>
<h3>Türkçe</h3>
<p>Tengri: Kağanların Savaşı — Türk kağanlıkları ve dünya imparatorlukları hakkında sıra tabanlı strateji oyunu. 54 millet, her birinde 3 tarihî hükümdar ve kendi ordusu. Yeni otağ görünümü, hükümdar koleksiyonu ve günlük ödüller. Tarayıcıda ücretsiz oyna, indirmene gerek yok.</p>
```

---

## 2. Profil (birinci) səhifə: ramilhasanov00.itch.io

Edit profile → **Theme**: yuxarıdakı rənglər + `banner-960x300.png` başlıq kimi.
**Bio:**
> Solo developer from Azerbaijan. Making TENGRI: War of Khans, a turn-based strategy game about the Turkic khaganates.

Oyunu profildə birinci yerdə saxla (Edit profile → reorder).

---

## 3. Devlog

**Title:** The yurt update: a new look for TENGRI
**Type:** Major update · **Cover:** `screenshots/1-yurt-home.png`

> Salam, khans!
>
> TENGRI has moved into a yurt. Every menu has been redrawn in a warm, low-poly style: wooden panels, felt walls, carpets and a door that opens onto the steppe.
>
> **What's new**
> - **New logo and app icon**: the wolf of Tengri under the sun, with crossed bows.
> - **New home screen**: New game, Online game and Continue in the middle, Shop, Collection, Leaderboard and Academy below.
> - **Collection**: the rulers of all 54 civilizations in three rarities: Standard, Rare and Epic.
> - **Qut**: one currency for everything. Earn it by playing (25 Qut for every online win and 5 for a loss, plus levels, daily streak, weekly leaderboard, achievements and optional videos on Android) or buy it in six packs.
> - **Shop**: chests, the weekly Epic rotation and free rewards.
> - **Daily streak** with a gift every day for 7 days.
> - **Online**: the waiting room now shows the map size and settings; quick preset phrases instead of free chat; a mailbox for invites and rewards.
> - **Academy**: short lessons for new players.
>
> Your account works on Windows, Mac, the web and Android, so your rulers and Qut go with you.
>
> Thank you for playing. Tell us what you think in the comments!

**Azərbaycanca (yoxlamaq üçün tərcümə):**
> Salam, xanlar! TENGRI yurda köçdü: bütün menyular isti, low-poly üslubda yenidən çəkildi. Yeni loqo və ikon; yeni ana ekran; 54 xalqın hökmdarlarından kolleksiya (Standart, Nadir, Epik); hər şey üçün bir valyuta, Qut (oynayaraq qazanılır və ya 6 paketlə alınır); sandıqlar, həftəlik Epik seçim və pulsuz mükafatlar; 7 günlük gündəlik zəncir; onlaynda yeni gözləmə otağı, hazır ifadələr və poçt qutusu; yeni oyunçular üçün Akademiya. Hesab Windows, Mac, veb və Android-də eynidir.

---

## 4. Məhsullar (Sub-products & DLC)

`qut-products.csv`-də 12 sətir: 6 Qut paketi × 2 bazar (world və high). **External ID dəqiq eyni yazılmalıdır**, server onu yoxlayır.

| External ID | Name | Price |
|---|---|---|
| qut_500 | 500 Qut | $0.99 |
| qut_500_high | 500 Qut | $1.49 |
| qut_1200 | 1,200 Qut | $1.99 |
| qut_1200_high | 1,200 Qut | $2.99 |
| qut_3000 | 3,000 Qut | $4.99 |
| qut_3000_high | 3,000 Qut | $7.49 |
| qut_7000 | 7,000 Qut | $9.99 |
| qut_7000_high | 7,000 Qut | $14.99 |
| qut_15000 | 15,000 Qut | $19.99 |
| qut_15000_high | 15,000 Qut | $29.98 |
| qut_40000 | 40,000 Qut | $49.99 |
| qut_40000_high | 40,000 Qut | $74.99 |

- Redeem URL: `https://api.ocaq.net/ramilisaugur/api/store/itch-redeem` (server/QURULMA.md, addım 2). itch secret göstərəcək, o `server/.env`-də `ITCH_SECRET`-ə gedir; onu chat-a yazma.
- Əgər itch $0.99 qəbul etməsə (minimum $1 ola bilər), $1.00 yaz: server qiyməti yoxlamır, yalnız External ID-ni.
- Köhnə `store/itch-products.csv`-də hökmdarların birbaşa satışı da var (448 sətir). Yeni dizaynda hökmdarlar Qut ilə alınır, ona görə indi yalnız Qut paketlərini əlavə etməyi təklif edirəm.
