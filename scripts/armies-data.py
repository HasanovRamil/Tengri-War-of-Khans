#!/usr/bin/env python3
"""Hökmdar orduları 10 / 11 / 12 (plan: "Tengri-esger-adlari-10-11-12.pdf", 1 dekabr 2026; Monqol 3-cü = Baaturlar).

Writes the armies into the shared tables (run once after editing this file, then sync-shared):
  python3 scripts/armies-data.py && npx tsx scripts/sync-shared.ts

- shared/units.json: every new soldier (stats, cost, kind lists, barracks level, look, trait),
  "foot" / "archers" / "pikes" lists, "traits" and "looks"
- shared/civs.json: each state's "army" [10th, 11th, 12th] and its own names for common units ("unitNames")
- shared/i18n/{en,ru,tr}.json: data.units names

Rule (engine): ruler 1 has the 9 common soldiers + army[0], ruler 2 + army[1], ruler 3 + army[2].
No support units (healers, banners): every soldier fights.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), '..')

# kind: foot | pike | archer (foot, shoots) | cav (melee rider) | lancer (melee rider with the charge)
#       | hcav (horse archer) | elephant | siege | naval
# traits: openField (+1 hücum açıq çöldəki düşmənə), forest (+1 meşədəki düşmənə), vsCav (+1 atlıya),
#         vsFoot (+1 piyadaya), vsCity (+1 şəhərdəki düşmənə), enemyLand (+1 düşmən torpağında),
#         pierce (düşmənin müdafiəsi -1), vsElephant (filə 2 qat), cityDef (+1 müdafiə öz şəhərində),
#         mountainDef (+1 müdafiə dağda)
NEW = {
    # id: (az, en, ru, tr, hp, atk, def, move, range, kind, look, trait)
    'deli': ('Dəli', 'Deli', 'Дели', 'Deli', 11, 3, 1, 3, 1, 'cav', 'kipchak', 'enemyLand'),
    'sipahi': ('Sipahi', 'Sipahi', 'Сипахи', 'Sipahi', 13, 3, 3, 2, 1, 'lancer', 'ghulam', 'openField'),
    'turkmenRaider': ('Türkmən axıncısı', 'Turkmen raider', 'Туркменский налётчик', 'Türkmen akıncısı', 10, 2, 1, 3, 1, 'cav', 'kipchak', 'enemyLand'),
    'malazgirdArcher': ('Malazgird atlı oxçusu', 'Manzikert horse archer', 'Манцикертский конный лучник', 'Malazgirt atlı okçusu', 12, 3, 2, 2, 2, 'hcav', 'keshik', 'openField'),
    'tufangchi': ('Tüfəngçi', 'Tufangchi musketeer', 'Туфенгчи', 'Tüfekçi', 11, 3, 1, 1, 2, 'archer', 'teppo', ''),
    'qorchu': ('Qorçu mühafizəçisi', 'Qurchi guard', 'Гвардия курчи', 'Korucu muhafızı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', 'cityDef'),
    'tarkhanArcher': ('Tarxan atlı oxçusu', 'Tarkhan horse archer', 'Тархан — конный лучник', 'Tarkan atlı okçusu', 11, 3, 1, 2, 2, 'hcav', 'keshik', ''),
    'ironFoot': ('Dəmirçi piyadası', 'Blacksmith infantry', 'Пехота кузнецов', 'Demirci piyadesi', 12, 3, 2, 1, 1, 'foot', 'legionary', 'pierce'),
    'whistlingArcher': ('Fit oxlu atlı oxçu', 'Whistling-arrow horse archer', 'Конный лучник со свистящими стрелами', 'Islıklı oklu atlı okçu', 10, 2, 1, 2, 2, 'hcav', 'horseArcher', 'openField'),
    'chanyuGuard': ('Şanyü mühafizəçisi', "Chanyu's guard", 'Гвардия шаньюя', 'Şanyü muhafızı', 13, 3, 2, 2, 1, 'cav', 'ghulam', 'cityDef'),
    'hunArmored': ('Hun zirehli atlısı', 'Hun armoured rider', 'Гуннский латный всадник', 'Hun zırhlı atlısı', 13, 3, 3, 2, 1, 'lancer', 'boru', ''),
    'lassoRider': ('Kəməndçi atlı', 'Lasso rider', 'Всадник с арканом', 'Kementçi atlı', 10, 2, 1, 2, 1, 'cav', 'kipchak', 'pierce'),
    'germanAlly': ('German müttəfiq piyadası', 'Germanic allied infantry', 'Германская союзная пехота', 'Germen müttefik piyadesi', 12, 2, 3, 1, 1, 'foot', 'warrior', 'vsCav'),
    'logadGuard': ('Loqad mühafizəsi', 'Logades guard', 'Гвардия логадов', 'Logad muhafızı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', 'openField'),
    'fireCamel': ('Od dəvəsi', 'Fire camel', 'Огненный верблюд', 'Ateş devesi', 8, 4, 0, 2, 1, 'cav', 'kipchak', 'vsElephant'),
    'tavachi': ('Tavaçi qvardiyası', 'Tavachi guard', 'Гвардия тавачи', 'Tavacı muhafızı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'bahadur': ('Bahadur', 'Bahadur', 'Багатур', 'Bahadır', 13, 3, 2, 2, 1, 'cav', 'boru', 'openField'),
    'steppeArcher': ('Çöl atlı oxçusu', 'Steppe horse archer', 'Степной конный лучник', 'Bozkır atlı okçusu', 11, 3, 1, 2, 2, 'hcav', 'horseArcher', 'openField'),
    'mingghan': ('Minqan ağır atlısı', 'Mingghan heavy rider', 'Тяжёлый всадник мингана', 'Minkan ağır atlısı', 13, 3, 3, 2, 1, 'lancer', 'boru', ''),
    'baatur': ('Monqol Baaturları', 'Mongol Baaturs', 'Монгольские багатуры', 'Moğol Baturları', 13, 3, 3, 1, 1, 'foot', 'warrior', 'pierce'),
    'barqandaz': ('Bərqəndaz tüfəngçi', 'Barqandaz musketeer', 'Баркандаз-стрелок', 'Berkendaz tüfekçi', 11, 3, 1, 1, 2, 'archer', 'teppo', ''),
    'mansabdarCav': ('Mənsəbdar zirehli atlısı', 'Mansabdar armoured rider', 'Латный всадник мансабдара', 'Mansabdar zırhlı atlısı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'turkmenRider': ('Türkmən atlısı', 'Turkmen rider', 'Туркменский всадник', 'Türkmen atlısı', 11, 3, 1, 2, 1, 'cav', 'kipchak', 'openField'),
    'beyOglanlari': ('Bəy oğlanları', "Bey's sons", 'Беевы сыновья', 'Bey oğlanları', 12, 3, 2, 1, 1, 'foot', 'warrior', 'cityDef'),
    'akkoyunluArmored': ('Ağqoyunlu zirehli atlısı', 'Aq Qoyunlu armoured rider', 'Латный всадник Ак-Коюнлу', 'Akkoyunlu zırhlı atlısı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'karakoyunluArcher': ('Qaraqoyunlu oxçusu', 'Kara Koyunlu archer', 'Лучник Кара-Коюнлу', 'Karakoyunlu okçusu', 11, 3, 2, 1, 2, 'archer', 'archer', 'cityDef'),
    'turkmenBeyRider': ('Türkmən bəy atlısı', 'Turkmen bey rider', 'Туркменский бей-всадник', 'Türkmen bey atlısı', 13, 3, 2, 2, 1, 'cav', 'boru', 'openField'),
    'hindRegiment': ('Hind alayı', 'Hindu regiment', 'Индийский полк', 'Hint alayı', 12, 3, 2, 1, 1, 'foot', 'warrior', 'vsCav'),
    'khaganGuard': ('Xaqan qvardiyası', "Khagan's guard", 'Гвардия кагана', 'Kağan muhafızı', 13, 3, 3, 1, 1, 'foot', 'legionary', 'cityDef'),
    'uyghurArmored': ('Uyğur zirehli atlısı', 'Uyghur armoured rider', 'Уйгурский латный всадник', 'Uygur zırhlı atlısı', 13, 3, 2, 2, 1, 'cav', 'boru', ''),
    'khaganArchers': ('Xaqan oxçu qvardiyası', "Khagan's archer guard", 'Лучная гвардия кагана', 'Kağan okçu muhafızı', 11, 3, 1, 1, 2, 'archer', 'archer', 'cityDef'),
    'sogdianGuard': ('Soğdi karvan mühafizəçisi', 'Sogdian caravan guard', 'Согдийский караванный страж', 'Soğd kervan muhafızı', 13, 3, 2, 2, 1, 'cav', 'kipchak', 'openField'),
    'bughraGuard': ('Buğra xan mühafizəçisi', "Bughra Khan's guard", 'Гвардия Богра-хана', 'Buğra Han muhafızı', 12, 3, 2, 1, 1, 'foot', 'janissary', 'cityDef'),
    'naffat': ('Nəffat (naft atan)', 'Naffatun (naphtha thrower)', 'Наффат (метатель нефти)', 'Neffat (neft atan)', 9, 3, 0, 1, 2, 'archer', 'archer', 'vsCity'),
    'bahriMamluk': ('Bəhri məmlükü', 'Bahri Mamluk', 'Бахрит-мамлюк', 'Bahri Memlük', 12, 3, 2, 2, 2, 'hcav', 'keshik', ''),
    'jazayerchi': ('Cəzayirçi', 'Jazayerchi', 'Джазаерчи', 'Cezayirci', 11, 3, 2, 1, 2, 'archer', 'teppo', 'vsCity'),
    'nasaqchi': ('Nəsəqçi qvardiyası', 'Nasaqchi guard', 'Гвардия насакчи', 'Nesakçı muhafızı', 13, 3, 3, 2, 1, 'lancer', 'qizilbash', ''),
    'hephHeavy': ('Eftalit ağır atlısı', 'Hephthalite heavy rider', 'Эфталитский тяжёлый всадник', 'Eftalit ağır atlısı', 13, 3, 2, 2, 1, 'cav', 'boru', ''),
    'atabegGhulam': ('Atabəy qulamı', "Atabeg's ghulam", 'Гулям атабека', 'Atabey gulamı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'nakhchivanDef': ('Naxçıvan qala müdafiəçisi', 'Nakhchivan fortress defender', 'Защитник крепости Нахчыван', 'Nahçıvan kale savunucusu', 12, 2, 3, 1, 1, 'foot', 'legionary', 'cityDef'),
    'praetorian': ('Pretorian', 'Praetorian', 'Преторианец', 'Praetoryen', 13, 3, 3, 1, 1, 'foot', 'legionary', 'cityDef'),
    'ballista': ('Ballista', 'Ballista', 'Баллиста', 'Balista', 8, 4, 0, 1, 3, 'siege', 'catapult', 'vsCity'),
    'hetairoi': ('Hetayr atlısı', 'Companion cavalry', 'Гетайры', 'Hetayroi atlısı', 13, 3, 2, 2, 1, 'lancer', 'lancer', ''),
    'hypaspist': ('Hipaspist', 'Hypaspist', 'Гипаспист', 'Hipaspist', 13, 3, 3, 1, 1, 'foot', 'phalanx', 'vsCav'),
    'camelArcher': ('Dəvəli oxçu', 'Camel archer', 'Лучник на верблюде', 'Deveci okçu', 11, 3, 1, 2, 2, 'hcav', 'horseArcher', 'vsCav'),
    'achChariot': ('Əhəməni döyüş arabası', 'Achaemenid chariot', 'Колесница Ахеменидов', 'Ahameniş savaş arabası', 13, 3, 2, 2, 1, 'cav', 'rider', 'openField'),
    'sagaris': ('Saqaris baltaçısı', 'Sagaris axeman', 'Воин с сагарисом', 'Sagaris baltacısı', 12, 3, 1, 1, 1, 'foot', 'warrior', 'pierce'),
    'sakaArmored': ('Saka zirehli atlısı', 'Saka armoured rider', 'Сакский латный всадник', 'Saka zırhlı atlısı', 13, 3, 3, 2, 1, 'lancer', 'boru', ''),
    'cuirassier': ('Kirasir', 'Cuirassier', 'Кирасир', 'Kirasiyer', 13, 3, 2, 2, 1, 'cav', 'conquistador', 'vsFoot'),
    'horseArtillery': ('Atlı topçu', 'Horse artillery', 'Конная артиллерия', 'Atlı topçu', 10, 3, 1, 2, 2, 'siege', 'catapult', 'vsCity'),
    'redcoat': ('Qırmızı mundirli', 'Redcoat', 'Красный мундир', 'Kırmızı ceketli', 11, 3, 2, 1, 2, 'archer', 'grenadier', 'cityDef'),
    'highlander': ('Şotland dağlısı', 'Highlander', 'Шотландский горец', 'İskoç dağlısı', 12, 4, 2, 1, 1, 'foot', 'warrior', 'mountainDef'),
    'strelets': ('Strelets', 'Streltsy', 'Стрелец', 'Strelets', 11, 3, 2, 1, 2, 'archer', 'teppo', ''),
    'preobrazhensky': ('Preobrajenski qvardiyası', 'Preobrazhensky Guard', 'Преображенский полк', 'Preobrajenski muhafızı', 12, 3, 2, 1, 2, 'archer', 'guard', ''),
    'arquebusier': ('Arkebuzçu', 'Arquebusier', 'Аркебузир', 'Arkebuzcu', 11, 3, 2, 1, 2, 'archer', 'teppo', ''),
    'tercio': ('Tersio pikineri', 'Tercio pikeman', 'Пикинёр терции', 'Tercio mızrakçısı', 12, 2, 3, 1, 1, 'pike', 'spearman', ''),
    'deathHussar': ('Ölü başı husarı', 'Death\'s Head hussar', 'Гусар «Мёртвая голова»', 'Ölü kafa hafif süvarisi', 11, 3, 1, 3, 1, 'cav', 'cossack', 'enemyLand'),
    'prussianCuirassier': ('Prussiya kirasiri', 'Prussian cuirassier', 'Прусский кирасир', 'Prusya kirasiyeri', 13, 3, 2, 2, 1, 'cav', 'conquistador', 'vsFoot'),
    'fireLance': ('Od nizəsi', 'Fire lance', 'Огненное копьё', 'Ateş mızrağı', 12, 4, 2, 1, 1, 'foot', 'warrior', ''),
    'fireArrowCart': ('Od oxu arabası', 'Fire-arrow cart', 'Повозка огненных стрел', 'Ateş oku arabası', 9, 4, 0, 1, 3, 'siege', 'catapult', 'vsFoot'),
    'sohei': ('Sohei rahib döyüşçü', 'Sōhei warrior monk', 'Монах-воин сохэй', 'Sohei savaşçı keşiş', 12, 3, 2, 1, 1, 'foot', 'samurai', 'vsCav'),
    'mavala': ('Mavala dağ piyadası', 'Mavala hill infantry', 'Горная пехота мавала', 'Mavala dağ piyadesi', 10, 2, 2, 2, 1, 'foot', 'warrior', 'mountainDef'),
    'peshwaGuard': ('Peşva qvardiyası', "Peshwa's guard", 'Гвардия пешвы', 'Peşva muhafızı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', 'cityDef'),
    'medjay': ('Medjay', 'Medjay', 'Меджаи', 'Medjay', 11, 3, 1, 1, 2, 'archer', 'archer', 'openField'),
    'pharaohChariot': ('Fironun ağır arabası', "Pharaoh's heavy chariot", 'Тяжёлая колесница фараона', 'Firavunun ağır arabası', 13, 3, 2, 2, 1, 'cav', 'rider', 'openField'),
    'nubianArcher': ('Nubiya oxçusu', 'Nubian archer', 'Нубийский лучник', 'Nubya okçusu', 11, 3, 2, 1, 2, 'archer', 'archer', 'forest'),
    'wingedHussar': ('Qanadlı husar', 'Winged hussar', 'Крылатый гусар', 'Kanatlı hafif süvari', 13, 3, 2, 2, 1, 'lancer', 'lancer', ''),
    'pancerni': ('Pansirni atlısı', 'Pancerni rider', 'Панцирный всадник', 'Pancerni atlısı', 13, 3, 3, 2, 1, 'cav', 'ghulam', ''),
    'hungarianHussar': ('Macar husarı', 'Hungarian hussar', 'Венгерский гусар', 'Macar hafif süvarisi', 11, 3, 1, 3, 1, 'cav', 'cossack', ''),
    'blackArmyArq': ('Qara ordu arkebuzçusu', 'Black Army arquebusier', 'Аркебузир Чёрной армии', 'Kara ordu arkebuzcusu', 11, 3, 2, 1, 2, 'archer', 'teppo', ''),
    'blackArmyHeavy': ('Qara ordu ağır atlısı', 'Black Army heavy rider', 'Тяжёлый всадник Чёрной армии', 'Kara ordu ağır atlısı', 13, 3, 3, 2, 1, 'lancer', 'conquistador', ''),
    'mamlukCav': ('Məmlük atlısı', 'Mamluk rider', 'Мамлюкский всадник', 'Memlük atlısı', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'kurdishRider': ('Kürd atlısı', 'Kurdish rider', 'Курдский всадник', 'Kürt atlısı', 11, 3, 1, 2, 1, 'cav', 'kipchak', 'openField'),
    'trebuchet': ('Trebuşet ustası', 'Trebuchet crew', 'Расчёт требушета', 'Mancınık ustası', 8, 5, 0, 1, 3, 'siege', 'catapult', 'vsCity'),
    'ironSword': ('Dəmir qılınclı piyada', 'Iron-sword infantry', 'Пехота с железными мечами', 'Demir kılıçlı piyade', 12, 3, 2, 1, 1, 'foot', 'warrior', 'pierce'),
    'hittiteSpear': ('Hitt nizəçisi', 'Hittite spearman', 'Хеттский копейщик', 'Hitit mızrakçısı', 12, 2, 3, 1, 1, 'pike', 'spearman', ''),
    'fidalgo': ('Fidalqo cəngavəri', 'Fidalgo knight', 'Рыцарь-фидалгу', 'Fidalgo şövalyesi', 13, 3, 2, 2, 1, 'lancer', 'conquistador', ''),
    'carrack': ('Karaka', 'Carrack', 'Каррака', 'Karaka', 12, 3, 2, 2, 2, 'naval', 'ship', ''),
    'marine': ('Dəniz piyadası', 'Marine', 'Морской пехотинец', 'Deniz piyadesi', 11, 3, 2, 1, 2, 'archer', 'grenadier', ''),
    'geuzen': ('Geuzen gəmisi', 'Sea Beggars ship', 'Корабль гёзов', 'Geuzen gemisi', 9, 3, 1, 3, 2, 'naval', 'ship', ''),
    'mauriceFoot': ('Moris nizami piyadası', 'Maurice drilled infantry', 'Пехота Морица', 'Maurice nizami piyadesi', 13, 3, 3, 1, 1, 'pike', 'spearman', ''),
    'monaspa': ('Monaspa', 'Monaspa', 'Монаспа', 'Monaspa', 13, 3, 3, 2, 1, 'lancer', 'ghulam', ''),
    'georgianArcher': ('Gürcü dağ oxçusu', 'Georgian mountain archer', 'Грузинский горный лучник', 'Gürcü dağ okçusu', 11, 3, 1, 1, 2, 'archer', 'archer', 'mountainDef'),
    'whiteShield': ('Ağ qalxanlı veteran alay', 'White-shield veteran regiment', 'Полк ветеранов с белыми щитами', 'Ak kalkanlı gazi alay', 12, 3, 2, 1, 1, 'foot', 'warrior', 'vsCav'),
    'uthulwana': ('Uthulwana alayı', 'uThulwana regiment', 'Полк уТулвана', 'uThulwana alayı', 12, 4, 2, 2, 1, 'foot', 'warrior', ''),
    'varangian': ('Varyaq qvardiyası', 'Varangian Guard', 'Варяжская гвардия', 'Varank muhafızı', 12, 4, 2, 1, 1, 'foot', 'warrior', 'pierce'),
    'klibanophoros': ('Klibanofor', 'Klibanophoros', 'Клибанофор', 'Klibanofor', 13, 3, 3, 1, 1, 'lancer', 'boru', ''),
    'dromon': ('Dromon (Yunan atəşi)', 'Dromon (Greek fire)', 'Дромон (греческий огонь)', 'Dromon (Grek ateşi)', 12, 3, 2, 2, 2, 'naval', 'ship', ''),
    'clibanarii': ('Klibanari', 'Clibanarii', 'Клибанарии', 'Klibanari', 13, 3, 3, 2, 1, 'lancer', 'boru', ''),
    'babylonGuard': ('Babil kral mühafizəçisi', 'Babylonian royal guard', 'Вавилонская царская стража', 'Babil kral muhafızı', 12, 2, 3, 1, 1, 'foot', 'legionary', 'cityDef'),
    'slinger': ('Sapandçı', 'Slinger', 'Пращник', 'Sapancı', 11, 3, 1, 1, 2, 'archer', 'archer', ''),
    'babylonChariot': ('Babil döyüş arabası', 'Babylonian chariot', 'Вавилонская колесница', 'Babil savaş arabası', 13, 3, 2, 2, 1, 'cav', 'rider', 'openField'),
    'assyrianChariot': ('Assur ağır arabası', 'Assyrian heavy chariot', 'Тяжёлая ассирийская колесница', 'Asur ağır arabası', 13, 3, 2, 2, 1, 'cav', 'rider', 'openField'),
    'shieldArchers': ('Qalxanlı oxçu cütü', 'Shield-and-bow pair', 'Пара щитоносец-лучник', 'Kalkanlı okçu çifti', 12, 2, 2, 1, 2, 'archer', 'archer', ''),
    'assyrianRam': ('Assur taranı', 'Assyrian ram', 'Ассирийский таран', 'Asur koçbaşı', 12, 5, 1, 1, 1, 'siege', 'catapult', 'vsCity'),
    'pandur': ('Pandur', 'Pandur', 'Пандур', 'Pandur', 10, 2, 1, 2, 2, 'archer', 'archer', 'forest'),
    'habsburgCuirassier': ('Habsburq kirasiri', 'Habsburg cuirassier', 'Габсбургский кирасир', 'Habsburg kirasiyeri', 13, 3, 2, 2, 1, 'cav', 'conquistador', 'vsFoot'),
    'carolean': ('Karolin', 'Carolean', 'Каролинер', 'Karolin', 13, 3, 3, 1, 1, 'foot', 'grenadier', ''),
    'hakkapeliitta': ('Hakkapelitta', 'Hakkapeliitta', 'Хаккапелит', 'Hakkapeliitta', 13, 3, 2, 2, 1, 'cav', 'cossack', 'openField'),
    'regimentalGun': ('Yüngül alay topu', 'Regimental gun', 'Полковая пушка', 'Hafif alay topu', 10, 3, 1, 2, 2, 'siege', 'catapult', 'vsCity'),
    'tontigi': ('Tontiqi', 'Tontigi', 'Тонтиги', 'Tontigi', 13, 3, 2, 2, 1, 'cav', 'rider', ''),
    'desertCamel': ('Səhra dəvəlisi', 'Desert camel rider', 'Пустынный всадник на верблюде', 'Çöl deve süvarisi', 11, 3, 1, 2, 1, 'cav', 'kipchak', 'openField'),
    'poisonArcher': ('Mali zəhərli ox oxçusu', 'Mali poison-arrow archer', 'Малийский лучник с ядовитыми стрелами', 'Mali zehirli ok okçusu', 11, 3, 2, 1, 2, 'archer', 'archer', 'pierce'),
    'incaVeteran': ('Inka veteranı', 'Inca veteran', 'Инкский ветеран', 'İnka gazisi', 13, 3, 3, 1, 1, 'foot', 'warrior', 'mountainDef'),
    'antisuyu': ('Antisuyu oxçusu', 'Antisuyu archer', 'Лучник Антисуйу', 'Antisuyu okçusu', 11, 3, 1, 1, 2, 'archer', 'archer', 'forest'),
    'huaraca': ('Huaraca sapandçısı', 'Huaraca slinger', 'Пращник-уарака', 'Huaraca sapancısı', 11, 3, 2, 1, 2, 'archer', 'archer', ''),
    'jaguar': ('Yaquar döyüşçüsü', 'Jaguar warrior', 'Воин-ягуар', 'Jaguar savaşçısı', 13, 3, 2, 2, 1, 'foot', 'warrior', 'forest'),
    'eagleWarrior': ('Qartal döyüşçüsü', 'Eagle warrior', 'Воин-орёл', 'Kartal savaşçısı', 11, 3, 1, 2, 2, 'archer', 'archer', ''),
    'otomi': ('Otomi döyüşçüsü', 'Otomí warrior', 'Воин-отоми', 'Otomi savaşçısı', 13, 3, 3, 1, 1, 'foot', 'warrior', ''),
    'skirit': ('Skirit', 'Skiritai', 'Скирит', 'Skirit', 11, 3, 1, 2, 1, 'foot', 'warrior', 'forest'),
    'hippeis': ('Hippeis kral mühafizəsi', 'Hippeis royal guard', 'Царская стража гиппеев', 'Hippeis kral muhafızı', 13, 3, 3, 1, 1, 'foot', 'phalanx', 'cityDef'),
    'huskarl': ('Huskarl', 'Huscarl', 'Хускарл', 'Huskarl', 13, 3, 3, 1, 1, 'foot', 'warrior', ''),
    'ulfhednar': ('Ulfhednar', 'Úlfheðnar', 'Ульфхеднар', 'Ulfhednar', 11, 4, 1, 2, 1, 'foot', 'warrior', 'pierce'),
    # Sakalar (yeni dövlət, Massagetlərdən ayrıldı)
    # Tuna Bulqar, Avar, Litva (Massagetlərin yerinə, 12 dekabr 2026)
    'slavAlly': ('Slavyan müttəfiq piyadası', 'Slavic allied infantry', 'Славянская союзная пехота', 'Slav müttefik piyadesi', 12, 2, 2, 1, 1, 'foot', 'warrior', 'forest'),
    'boyarCav': ('Bolyar ağır atlısı', 'Bolyar heavy rider', 'Тяжёлый всадник-боляр', 'Bolyar ağır atlısı', 13, 3, 3, 2, 1, 'lancer', 'boru', ''),
    'avarLancer': ('Avar zirehli nizəli atlısı', 'Avar armoured lancer', 'Аварский латный копейщик', 'Avar zırhlı mızraklı atlısı', 13, 3, 3, 2, 1, 'lancer', 'boru', 'openField'),
    'lithuanianRider': ('Litva yüngül atlısı', 'Lithuanian light rider', 'Литовский лёгкий всадник', 'Litvanya hafif atlısı', 11, 3, 1, 3, 1, 'cav', 'kipchak', 'openField'),
    'samogitian': ('Jemayt piyadası', 'Samogitian infantry', 'Жемайтская пехота', 'Jemayt piyadesi', 12, 3, 2, 1, 1, 'foot', 'warrior', 'forest'),
    'tigraxauda': ('Tiqraxauda oxçusu', 'Tigraxauda archer', 'Лучник тиграхауда', 'Tigrahauda okçusu', 11, 3, 1, 1, 2, 'archer', 'archer', 'openField'),
    'sakaLancer': ('Saka nizəli atlısı', 'Saka lancer', 'Сакский копейщик-всадник', 'Saka mızraklı atlısı', 13, 3, 2, 2, 1, 'lancer', 'kipchak', ''),
    'goldenWarrior': ('Qızıl döyüşçü', 'Golden warrior', 'Золотой воин', 'Altın savaşçı', 13, 3, 3, 2, 1, 'cav', 'boru', 'openField'),
}

# state → [10th, 11th, 12th]; a name of its own for a shared unit: (type, az, en, ru, tr)
ARMY = {
    'ottoman': ['janissary', 'deli', 'sipahi'],
    'seljuk': ['ghulam', 'turkmenRaider', 'malazgirdArcher'],
    'safavid': ['qizilbash', 'tufangchi', 'qorchu'],
    'gokturk': ['boru', 'tarkhanArcher', 'ironFoot'],
    'greatHuns': ['whistlingArcher', 'chanyuGuard', 'hunArmored'],
    'europeanHuns': ['lassoRider', 'germanAlly', 'logadGuard'],
    'timurid': ['elephant', 'fireCamel', 'tavachi'],
    'goldenHorde': ['kipchak', 'bahadur', 'steppeArcher'],
    'mongols': ['keshik', 'mingghan', 'baatur'],
    'mughal': ['elephant', 'barqandaz', 'mansabdarCav'],
    'akkoyunlu': ['turkmenRider', 'beyOglanlari', 'akkoyunluArmored'],
    'karakoyunlu': ['kipchak', 'karakoyunluArcher', 'turkmenBeyRider'],
    'ghaznavid': ['elephant', 'ghulam', 'hindRegiment'],
    'khazar': ['kipchak', 'khaganGuard', 'steppeArcher'],
    'uyghur': ['uyghurArmored', 'khaganArchers', 'sogdianGuard'],
    'karakhanid': ['ghulam', 'bughraGuard', 'steppeArcher'],
    'khwarazm': ['kipchak', 'ghulam', 'steppeArcher'],
    'mamluk': ['ghulam', 'naffat', 'bahriMamluk'],
    'afshar': ['zamburak', 'jazayerchi', 'nasaqchi'],
    'hephthalite': ['sakaArcher', 'hephHeavy', 'elephant'],
    'eldiguzid': ['atabegGhulam', 'nakhchivanDef', 'steppeArcher'],
    'rome': ['legionary', 'praetorian', 'ballista'],
    'macedon': ['phalanx', 'hetairoi', 'hypaspist'],
    'persia': ['immortal', 'camelArcher', 'achChariot'],
    'saka': ['tigraxauda', 'sakaLancer', 'goldenWarrior'],
    'france': ['guard', 'cuirassier', 'horseArtillery'],
    'england': ['longbowman', 'redcoat', 'highlander'],
    'russia': ['cossack', 'strelets', 'preobrazhensky'],
    'spain': ['conquistador', 'arquebusier', 'tercio'],
    'prussia': ['grenadier', 'deathHussar', 'prussianCuirassier'],
    'china': ['chukonu', 'fireLance', 'fireArrowCart'],
    'japan': ['samurai', 'teppo', 'sohei'],
    'maratha': ['bargir', 'mavala', 'peshwaGuard'],
    'egypt': ['medjay', 'pharaohChariot', 'nubianArcher'],
    'poland': ['cossack', 'wingedHussar', 'pancerni'],
    'hungary': ['hungarianHussar', 'blackArmyArq', 'blackArmyHeavy'],
    'ayyubid': ['mamlukCav', 'kurdishRider', 'trebuchet'],
    'hittite': ['boru', 'ironSword', 'hittiteSpear'],
    'portugal': ['arquebusier', 'fidalgo', 'carrack'],
    'netherlands': ['marine', 'geuzen', 'mauriceFoot'],
    'georgia': ['monaspa', 'kipchak', 'georgianArcher'],
    'zulu': ['phalanx', 'whiteShield', 'uthulwana'],
    'byzantium': ['varangian', 'klibanophoros', 'dromon'],
    'sassanid': ['immortal', 'elephant', 'clibanarii'],
    'babylon': ['babylonGuard', 'slinger', 'babylonChariot'],
    'assyria': ['assyrianChariot', 'shieldArchers', 'assyrianRam'],
    'austria': ['grenadier', 'pandur', 'habsburgCuirassier'],
    'sweden': ['carolean', 'hakkapeliitta', 'regimentalGun'],
    'mali': ['tontigi', 'desertCamel', 'poisonArcher'],
    'inca': ['incaVeteran', 'antisuyu', 'huaraca'],
    'aztec': ['jaguar', 'eagleWarrior', 'otomi'],
    'sparta': ['spartan', 'skirit', 'hippeis'],
    'vikings': ['berserker', 'huskarl', 'ulfhednar'],
    'bulgar': ['steppeArcher', 'slavAlly', 'boyarCav'],
    'avar': ['steppeArcher', 'slavAlly', 'avarLancer'],
    'lithuania': ['lithuanianRider', 'samogitian', 'steppeArcher'],
}

CHARIOT = [('rider', 'Döyüş arabası', 'Chariot', 'Колесница', 'Savaş arabası'), ('horseArcher', 'Araba oxçusu', 'Chariot archer', 'Колесничий лучник', 'Araba okçusu')]
RUNNER = [('rider', 'Qaçan döyüşçü', 'Runner', 'Бегущий воин', 'Koşucu savaşçı'), ('horseArcher', 'Qaçan nizə atan', 'Running javelin thrower', 'Бегущий метатель дротиков', 'Koşan cirit atıcı')]
NAMES = {
    'ottoman': [('warrior', 'Azab', 'Azab', 'Азап', 'Azap'), ('spearman', 'Mızraqlı azab', 'Azab spearman', 'Азап-копейщик', 'Mızraklı azap'),
                ('rider', 'Timarlı sipahi', 'Timariot sipahi', 'Тимариот-сипахи', 'Tımarlı sipahi'), ('horseArcher', 'Akıncı', 'Akinji', 'Акынджи', 'Akıncı'),
                ('catapult', 'Şahi topu', 'Şahi cannon', 'Пушка шахи', 'Şahi topu'), ('boat', 'Kayık', 'Kayık', 'Каюк', 'Kayık'), ('bigShip', 'Baştarda', 'Bastarda', 'Баштарда', 'Baştarda')],
    'egypt': CHARIOT, 'hittite': CHARIOT + [('boru', 'Ağır döyüş arabası', 'Heavy chariot', 'Тяжёлая колесница', 'Ağır savaş arabası')], 'babylon': CHARIOT,
    'zulu': RUNNER + [('phalanx', 'İmpi', 'Impi', 'Импи', 'İmpi')], 'aztec': RUNNER,
    'inca': [RUNNER[0], ('horseArcher', 'Bola atan', 'Bola thrower', 'Метатель бола', 'Bola atıcı')],
    'goldenHorde': [('steppeArcher', 'Ordu atlı oxçusu', 'Horde horse archer', 'Ордынский конный лучник', 'Ordu atlı okçusu')],
    'khazar': [('kipchak', 'Arsiya ağır atlısı', 'Arsiya heavy rider', 'Тяжёлый всадник арсии', 'Arsiya ağır atlısı'), ('steppeArcher', 'Xəzər atlı oxçusu', 'Khazar horse archer', 'Хазарский конный лучник', 'Hazar atlı okçusu')],
    'karakoyunlu': [('kipchak', 'Türkmən basqınçısı', 'Turkmen raider', 'Туркменский налётчик', 'Türkmen akıncısı')],
    'karakhanid': [('ghulam', 'Qaraxani qulamı', 'Karakhanid ghulam', 'Караханидский гулям', 'Karahanlı gulamı'), ('steppeArcher', 'Qaraxani atlı oxçusu', 'Karakhanid horse archer', 'Караханидский конный лучник', 'Karahanlı atlı okçusu')],
    'khwarazm': [('kipchak', 'Qanqlı-Qıpçaq atlısı', 'Kangly-Kipchak rider', 'Канглы-кыпчакский всадник', 'Kanglı-Kıpçak atlısı'), ('steppeArcher', 'Türkmən atlı oxçusu', 'Turkmen horse archer', 'Туркменский конный лучник', 'Türkmen atlı okçusu')],
    'mamluk': [('ghulam', 'Məmlük saray atlısı', 'Mamluk palace rider', 'Дворцовый мамлюк', 'Memlük saray atlısı')],
    'hephthalite': [('sakaArcher', 'Eftalit atlı oxçusu', 'Hephthalite horse archer', 'Эфталитский конный лучник', 'Eftalit atlı okçusu')],
    'eldiguzid': [('steppeArcher', 'Eldəniz atlı oxçusu', 'Eldiguzid horse archer', 'Конный лучник Ильдегизидов', 'İldeniz atlı okçusu')],
    'georgia': [('kipchak', 'Qıpçaq müttəfiq atlısı', 'Kipchak allied rider', 'Кыпчакский союзный всадник', 'Kıpçak müttefik atlısı')],
    'bulgar': [('steppeArcher', 'Bulqar atlı oxçusu', 'Bulgar horse archer', 'Булгарский конный лучник', 'Bulgar atlı okçusu')],
    'avar': [('steppeArcher', 'Avar atlı oxçusu', 'Avar horse archer', 'Аварский конный лучник', 'Avar atlı okçusu')],
    'lithuania': [('steppeArcher', 'Lipka tatar atlı oxçusu', 'Lipka Tatar horse archer', 'Конный лучник липков', 'Lipka Tatar atlı okçusu')],
    'sassanid': [('immortal', 'Ölümsüzlər (Zhayedan)', 'Immortals (Zhayedan)', 'Бессмертные (Жайедан)', 'Ölümsüzler (Zhayedan)')],
}

KIND_LISTS = {
    'foot': ['foot', 'pike'], 'archers': ['archer', 'hcav'], 'pikes': ['pike'],
    'cavalry': ['cav', 'lancer', 'hcav', 'elephant'], 'meleeCavalry': ['cav', 'lancer'], 'lancers': ['lancer'],
}
COST = {
    'foot': {'food': 2, 'gold': 2}, 'pike': {'food': 2, 'wood': 1, 'gold': 1}, 'archer': {'food': 2, 'wood': 1, 'gold': 2},
    'cav': {'food': 3, 'gold': 2}, 'lancer': {'food': 3, 'gold': 3}, 'hcav': {'food': 3, 'wood': 1, 'gold': 2},
    'siege': {'wood': 3, 'stone': 1, 'gold': 2}, 'naval': {'wood': 5, 'gold': 2},
}


def load(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def save(p, d):
    with open(os.path.join(ROOT, p), 'w', encoding='utf-8') as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
        f.write('\n')


def main():
    units = load('shared/units.json')
    civs = load('shared/civs.json')
    i18n = {l: load('shared/i18n/%s.json' % l) for l in ['en', 'ru', 'tr']}
    old_foot = ['warrior', 'spearman', 'janissary', 'legionary', 'phalanx', 'guard', 'grenadier', 'samurai', 'teppo', 'spartan', 'berserker']
    old_archers = ['archer', 'horseArcher', 'sakaArcher', 'immortal', 'longbowman', 'chukonu', 'keshik']
    old_pikes = ['spearman', 'janissary', 'phalanx', 'guard']
    # the engines kept these three lists in code; spartan and berserker were not in the list (kept out)
    units['foot'] = units.get('foot') or [x for x in old_foot if x not in ('spartan', 'berserker')]
    units['archers'] = units.get('archers') or old_archers
    units['pikes'] = units.get('pikes') or old_pikes
    units.setdefault('traits', {})
    units.setdefault('looks', {})
    units.setdefault('naval', [])
    # which slot a unit fills decides its barracks level: 11th → 2, 12th → 3
    slot = {}
    for army in ARMY.values():
        for i, ut in enumerate(army):
            slot[ut] = min(slot.get(ut, 9), i)
    for uid, (az, en, ru, tr, hp, atk, de, mv, rg, kind, look, trait) in NEW.items():
        st = {'hp': hp, 'attack': atk, 'defense': de, 'move': mv, 'range': rg}
        if kind == 'naval':
            st['naval'] = True
        units['base'][uid] = st
        units['names'][uid] = az
        units['cost'][uid] = COST[kind]
        for lst, kinds in KIND_LISTS.items():
            arr = units[lst]
            if kind in kinds and uid not in arr:
                arr.append(uid)
            if kind not in kinds and uid in arr:
                arr.remove(uid)
        units['looks'][uid] = look
        if trait:
            units['traits'][uid] = trait
        else:
            units['traits'].pop(uid, None)
        if kind == 'naval':
            units['cargo'][uid] = 2
            units['shipPortLevel'][uid] = 2
        # the ruler decides who may train them; every one of them comes from a level-2 barracks
        units['barracksUnitLevel'][uid] = 2
        for l, nm in (('en', en), ('ru', ru), ('tr', tr)):
            i18n[l]['data']['units'][uid] = nm
    for cid, army in ARMY.items():
        if cid not in civs:
            print('no such state yet:', cid)
            continue
        for ut in army:
            assert ut in units['base'], (cid, ut)
        civs[cid]['army'] = army
        if cid in NAMES:
            civs[cid]['unitNames'] = {t: {'az': a, 'en': e, 'ru': r, 'tr': tr} for t, a, e, r, tr in NAMES[cid]}
    for cid in civs:
        if cid not in ARMY:
            print('state without an army:', cid)
    save('shared/units.json', units)
    save('shared/civs.json', civs)
    for l in i18n:
        save('shared/i18n/%s.json' % l, i18n[l])
    print('%d new soldiers, %d states' % (len(NEW), len(ARMY)))


if __name__ == '__main__':
    main()
