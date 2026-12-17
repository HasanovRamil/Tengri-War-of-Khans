# Tengri qərarları — 2026-12-17

## Düşmən bütün tikililəri dağıda bilir: yol və körpünün də canı var

- **Nə idi:** tarla, bağ, ovçu, odunçu, daş ocağı, qızıl mədəni, balıqçılıq, qışla, bazar və limanın artıq canı vardı və düşmən onları dağıda bilirdi. Yol və körpü isə toxunulmaz idi.
- **İndi:** yolun 5, körpünün 10 canı var (`shared/buildings.json`: `roadHp`, `bridgeHp`). Düşmən yolu dağıdır, körpünü yandırır. Şəhər mərkəzi və divar (qala) əvvəlki kimi vurulmur, yalnız tutulur.
- **Kim vura bilər:** yolu üstündə dayanan piyada/atlı (binalar kimi); körpünü sahildən və ya yanındakı gəmidən; oxçu, atlı oxçu, mancanaq və döyüş gəmiləri uzaqdan. Körpünün üstündə kimsə dayanarkən (düşmən də, öz əsgəri də) körpü vurulmur: suda qalan əsgər olmur.
- **Zərbə:** binalardakı düstur. Taxta körpü tarla kimi yanır (3 qat), yol daş ocağı kimi (2 qat). Mancanaq 2 qat, Hunlar +50% və hər basqında +2 qızıl.
- **Dağılanda:** yol silinir (bazar karvanı və yol sürəti ilə birlikdə). Körpü yanırsa xana yenə dayaz sudur: piyada keçə bilmir, gəmi keçə bilir. Şəhər inkişafı itmir (yol inkişaf vermirdi).
- **Sağalma:** üstündə düşmən yoxdursa hər tur +2. "Təmir et" düyməsi xanadakı hər şeyi (bina + yol/körpü) birlikdə təmir edir, yol taxta ilə.
- **Kompüter:** düşmən körpüsünü görəndə yandırır; adi yolu yalnız gedəcək yeri olmayanda (irəli getdikdən sonra) dağıdır, yoxsa hücumu ləngiyərdi. Öz zədəli yol və körpüsünü təmir edir. Kompüter özü yol tikmir, ona görə `difficulty.ts` nəticələri dəyişmədi.
- **Ekran:** zədəli yol/körpünün üstündə can zolağı (solda yol rəngli işarə ilə), düşmən xanasında "Körpünü yandır" / "Yolu dağıt", öz xanasında "Körpü zədələnib: 4/10" və təmir. Şəkillər: `tengri-ui/tikili-cani/`, test: `godot/tests/raid_shots.tscn`.
- **Fayllar:** `src/game/{types,rules,turn,ai,view,describe}.ts`, `godot/engine/{rules,turn,ai}.gd`, `godot/scripts/{map2d,state_view,game}.gd`, `godot/scripts/ui/tile_panel.gd`, `shared/buildings.json`, `shared/i18n/*`. Testlər: `scripts/rules-test.ts`, `scripts/conformance.ts` (insan oyunçular indi yol və körpü tikir, düşmən vurur).
- **Deploy:** qayda dəyişikliyidir, onlayn oyunda yalnız server deploy-dan sonra işləyir.

# Tengri qərarları, 2026-12-17

## Gözləmə otağı 1 saatdan sonra özü bağlanır (Ramilin qərarı)
- Ramil: "online oyunlarda 1 saatdan çox gözləmədə qalan oyunu bağla". "Gözləyən" oyun = hələ başlanmayan oyun (status `lobby`, siyahıdakı "Gözləyən" süzgəci, "Gözləmə otağı" ekranı). Başlamış oyunlara bu qayda toxunmur: orada qoşulmayan oyunçunun yerini 5 dəqiqədən sonra kompüter götürür (əvvəlki qayda).
- Əvvəl başlanmayan otaq 24 saatdan sonra silinirdi, yoxlama 10 dəqiqədə bir idi. İndi otaq yaradılandan 1 saat sonra bağlanır, yoxlama dəqiqədə bir (`LOBBY_MAX_MS`, `LOBBY_CHECK_MS`; testdə `LOBBY_MAX_SECONDS`). Server başlayanda da vaxtı keçmiş otaqlar dərhal bağlanır.
- Bağlanan otaq: yaddaşdan və diskdən silinir, açıq oyunlar siyahısından və "Oyunlarım"dan çıxır, kod artıq qoşmur, dostlara göndərilən dəvətlər silinir. Otaqda oturanlar otağı açanda 410 alır: "Oyun {m} dəqiqə ərzində başlamadığı üçün bağlandı" (bu məlumat RAM-da bir gün qalır, sonra sadəcə "Oyun tapılmadı").
- Server oyun xülasəsində `closesIn` (ms) göndərir. Gözləmə otağında "⏳ Oyun başlamasa, {m} dəqiqə sonra bağlanacaq", siyahıda "Oyunçular gözlənilir · {m} dəq sonra bağlanır". Bağlanan otaqda səbəb və "Onlayn oyunlara qayıt" düyməsi çıxır, sorğu dayanır.
- Testlər: `server/lobby-expiry.ts` (`npm test` indi smoke + bu), `godot/tests/online_shots.gd` gözləmə otağında vaxtı yoxlayır.
- Fayllar: `server/index.ts`, `server/lobby-expiry.ts`, `server/package.json`, `godot/scripts/lobby.gd`, `godot/scripts/online.gd`, `shared/i18n/*.json` (+ `godot/shared`). Server dəyişikliyidir: birləşəndən sonra deploy lazımdır. Deploy-dan sonra 1 saatdan köhnə başlanmamış otaqlar dərhal bağlanacaq.

## Ayarlar düyməsi rahat basılır, ayarlar bir pəncərədədir (Ramilin istəyi)
- Səbəb: telefonda yuxarı zolağın sağındakı dişli 40 px idi (1080 px ekranda 60 piksel, təxminən 23 dp), barmaqla tez-tez boşa basılırdı. Dişlinin açdığı menyu (Səs, Ayarlar, Əsas menyu, Bağla) və onun arxasındakı ayarlar pəncərəsi Ramilə xoş gəlmirdi.
- Düymə: telefonda dişli 46 px çəkilir, düymə özü 64 px enində və sıra hündürlüyündədir. Toxunma sahəsi (`scripts/ui/hit_button.gd`, `touch_pad`) yuxarıda ekranın kənarına, sağda ekranın sağ kənarına, aşağıda run zolağının üstünə qədər uzanır: 79×95 px (1080 px ekranda 118×142 piksel, 48 dp-dən çox). Kompüter görünüşü (geniş ekran) dəyişmədi.
- Pəncərə: dişli indi birbaşa bir "Ayarlar" pəncərəsi açır (aralıq menyu yoxdur). Başlıqda qızılı halqada dişli, başlıq, dairəvi ✕, altında almazlı qızılı xətt. Kartlar: Səs (başlığında hamısı üçün bir açar, altında Effektlər / Musiqi / Səs cavabı), Yazı ölçüsü (beş "A" bir sırada), Dil (2×2). Altında oyunun öz düymələri: Əsas menyu, onlayn oyunda Təslim ol. Ən altda qızılı "Davam et" oyuna qaytarır. Ana səhifədə eyni pəncərə açılır, oyun düymələri olmadan, aşağıda "Bağla".
- Açarlar pəncərəni bağlamadan yerində dəyişir. Yazı ölçüsü və dil dəyişəndə əvvəlki kimi ekran yenidən qurulur.
- Fayllar: `godot/scripts/ui/ui_kit.gd` (`open_settings`, `_card`, `_switch`, `_switch_row`, `_close_button`, `_ornament_rule`, `picture_button`-un `icon` parametri), `godot/scripts/ui/hit_button.gd`, `godot/scripts/game.gd` (`_open_menu`), yeni test `godot/tests/settings_shots.tscn` (CI-yə əlavə olundu).
- Yalnız tətbiqdir: qaydalar, server, conformance dəyişmir, deploy lazım deyil. Real telefonda hələ yoxlanmayıb.

## Söküntü pulsuz deyil, qızıl dağı qızıl qalır, meşə birbaşa qırılır (Ramilin istəyi)
- Ramil: qızıl dağında mədəni dağıdanda dağ daş dağına dönürdü. Səbəb: `demolish` binanın altındakı resursu həmişə silirdi. İndi qızıl filizi, balıq və mirvari yerində qalır (`buildings.json` → `keepOnDemolish`); meyvə və heyvan isə əvvəlki kimi binayla gedir. Talanla yanan bina resursu onsuz da silmirdi.
- Ramil: "dağıtmaq istədiyim hər şey məndən nəsə alsın". Binanı sökmək indi tikinti qiymətinin yarısıdır, yuxarı yuvarlaqlaşdırılır (məs. tarla 1 taxta, qızıl mədəni 2 taxta + 1 daş, odunçu 1 ət, qışla 2 taxta + 1 daş). Resurs çatmasa "Dağıt" düyməsi sönükdür. Şəhərin artımını aparması əvvəlki kimi qalır.
- Ramil: meşəni odunçu tikmədən birbaşa qırmaq olsun. Yeni əmr `clearForest`: öz torpağında, üstündə bina olmayan meşə (şəhər yox) 2 ətə qırılır və tarla olur; meşədəki heyvan da gedir, yol qalır. Araşdırma lazım deyil. Düşmən meşədə dayanıbsa olmur. Müştəridə "Meşəni qır" düyməsi və təsdiq pəncərəsi var.
- Kompüter (AI) nə sökür, nə meşə qırır: balans (`difficulty.ts`) dəyişmir.
- Fayllar: `shared/buildings.json`, `src/game/{rules,turn,types,describe,replay}.ts`, `godot/engine/{rules,turn}.gd`, `godot/scripts/{game,sound}.gd`, `godot/scripts/ui/tile_panel.gd`, i18n, `scripts/rules-test.ts`, `scripts/conformance.ts`, yeni `godot/tests/demolish_shots.tscn`. Qayda dəyişikliyidir: birləşəndən sonra server deploy lazımdır.

## Oyundan təsadüfən çıxanda turun əmrləri itmir (Ramilin istəyi)
- Ramil: "birinin əli dəydi, səhvən oyundan çıxdı; oyuna girəndə turun əvvəlində etdikləri sıfırlanır". İndi qayıdan oyunçu bu turda verdiyi əmrləri yerində görür, altda "Bu turun əmrləri bərpa olundu: {n}" yazılır.
- Kompüterə qarşı və bir telefonda: əmrlər əvvəl 1,5 san gecikmə ilə yazılırdı, tətbiq bu vaxtda bağlananda (telefon arxa plana keçəndə, pəncərə bağlananda) son əmrlər itirdi. İndi tətbiq arxa plana keçəndə, fokusu itirəndə, bağlananda və oyun ekranı bağlananda gözləyən yazı dərhal edilir. "Geri" də yadda saxlanır (əvvəl geri alınan əmr qayıdırdı).
- Tur oynanarkən çıxanda: "Turu bitir"də yazılan qeyd qalır, tur qayıdanda yenidən oynanır; replay vaxtı çıxanda növbəti tur əmrsiz yazılır. Əvvəl bu hallarda tur nailiyyətlər üçün iki dəfə sayıla, bir telefonda isə əmrlər başqa oyunçuya keçə bilərdi.
- Onlayn: əmrlərin qaralaması serverdə artıq saxlanırdı, amma oyun ekranı yenidən açılanda göstərilmirdi. İndi ilk yükləmədə server qaralaması plana qoyulur (göndərilməyibsə və xalqı kompüter idarə etmirsə). Server dəyişmədi, deploy lazım deyil.
- Fayllar: `godot/scripts/game.gd` (`_save`, `_flush_save`, `_notification`, `_restore_orders`, `undo`, `load_online`), `shared/i18n/*.json` (+ `godot/shared`). Testlər: yeni `godot/tests/keep_orders.tscn` (CI-yə əlavə olundu), `godot/tests/online_shots.gd` (2-ci turda əmr, çıxıb qayıtmaq).

## Tur vaxtına 5 və 7 dəqiqə əlavə olundu (Ramilin istəyi)
- Onlayn oyun yaradanda tur vaxtı seçimləri: 1, 3, **5**, **7**, 10 dəqiqə, 24 saat, Limitsiz. Seçimlər iki sıraya düşür (telefon ölçülü ekran şəklində yoxlandı).
- Server `turnSeconds`-u istənilən müsbət ədəd kimi qəbul edir, ona görə serverdə dəyişiklik yoxdur, deploy lazım deyil.
- Fayllar: `godot/scripts/net.gd` (`TURN_TIMES`: 300 və 420 saniyə), `shared/i18n/{en,tr,ru}.json` (+ `godot/shared`).

## Admin paneldən hesab silmək (Ramilin istəyi)
- Ramil: "Admin panelə elə bir şey gətir ki, hesabları silə bilim, amma «Dəqiq silmək istəyirsən?» yazısı gəlsin". İstifadəçinin kartında "🗑 Hesabı sil" düyməsi var. Basanda ayrıca pəncərə açılır: "Dəqiq silmək istəyirsən?", hesabın adı, istifadəçi adı və e-poçtu, nə baş verəcəyi və "Bunu geri qaytarmaq olmaz". Fokus "Ləğv et"dədir, silmək üçün "Bəli, hesabı sil" basılmalıdır.
- Server: `POST /api/admin/users/:id/delete`, yalnız admin. Bədəndə `confirm` hesabın öz id-si olmalıdır, yoxdursa heç nə silinmir. Admin hesabı silinmir (düymə də görünmür).
- Silmə oyunçunun özünün "Hesabı sil" etdiyi eyni `deleteUser`-dir: hesab, giriş, alınmış və hədiyyə hökmdarlar gedir; lobbidən çıxır (host başqasına keçir, boş lobbi silinir); davam edən oyunda imperiyanı kompüter oynayır, yerində "Silinmiş oyunçu" yazılır; dost siyahıları və dəvətlər təmizlənir. Bitmiş oyunların nəticə cədvəli olduğu kimi qalır. E-poçt və istifadəçi adı yenidən qeydiyyat üçün boşalır.
- `deleteUser` indi RAM-dan çıxmış (2 saat boş qalan) bitməmiş oyunları da diskdən tapır (`gamesOf`), gözləyən e-poçt kodlarını da silir.
- Geri qaytarmaq olmur: `users.json` dərhal yenidən yazılır, serverdə ehtiyat nüsxə yoxdur.
- Fayllar: `server/index.ts`, `server/admin.html`, yeni `server/admin-delete.ts` (`npm test`-ə əlavə olundu). Server dəyişikliyidir: birləşəndən sonra deploy lazımdır.
