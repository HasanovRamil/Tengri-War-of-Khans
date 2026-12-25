#!/usr/bin/env python3
"""The names a soldier goes by, so that the word always fits the man in the picture (Ramil, 22 Dec 2026: a ram must not be
called a catapult, a musketeer must not be called an archer, Ryurik must not lead Strelets).

  python3 scripts/soldier-names.py      writes shared/soldier-art.json "names" (set or state -> soldier -> name in 12
                                        languages) and the rulers' renamed 11th soldiers into shared/i18n/*.json

RENAME (the rulers' own soldiers whose catalogue name is of another age) is read by scripts/build-roster.py."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LANGS = 'en ru tr de fr es pt id zh ja ko'.split()


def words(text):
    out = {}
    for line in text.strip().splitlines():
        p = [x.strip() for x in line.split('|')]
        assert len(p) == 13, line
        out[p[0]] = dict(zip(['az'] + LANGS, p[1:]))
    return out


# key | az | en | ru | tr | de | fr | es | pt | id | zh | ja | ko
W = words('''
catapult | Mancanaq | Catapult | Катапульта | Mancınık | Katapult | Catapulte | Catapulta | Catapulta | Katapel | 投石机 | 投石機 | 투석기
cannon | Top | Cannon | Пушка | Top | Kanone | Canon | Cañón | Canhão | Meriam | 火炮 | 大砲 | 대포
ballista | Ballista | Ballista | Баллиста | Balista | Balliste | Baliste | Balista | Balista | Balista | 弩炮 | バリスタ | 발리스타
slinger | Sapandçı | Slinger | Пращник | Sapancı | Schleuderer | Frondeur | Hondero | Fundibulário | Pengumban | 投石兵 | 投石兵 | 투석병
fireArcher | Odlu oxçu | Fire archer | Лучник с огненными стрелами | Ateşli okçu | Feuerbogenschütze | Archer à flèches de feu | Arquero de fuego | Arqueiro de fogo | Pemanah api | 火箭弓手 | 火矢の弓兵 | 불화살 궁수
fireSpear | Odlu nizə atan | Fire spear thrower | Метатель огненных копий | Ateşli mızrak atıcı | Feuerspeerwerfer | Lanceur de javelots enflammés | Lanzador de lanzas de fuego | Lançador de lanças de fogo | Pelempar tombak api | 火矛投手 | 火槍投げ | 불창 투척병
musketeer | Tüfəngçi | Musketeer | Мушкетёр | Tüfekçi | Musketier | Mousquetaire | Mosquetero | Mosqueteiro | Musketir | 火枪兵 | 銃兵 | 총병
rifleman | Tüfəngçi | Rifleman | Стрелок | Tüfekçi | Schütze | Fusilier | Fusilero | Fuzileiro | Penembak senapan | 步枪兵 | 小銃兵 | 소총병
horseMusket | Atlı tüfəngçi | Mounted musketeer | Конный стрелок | Atlı tüfekçi | Berittener Schütze | Mousquetaire à cheval | Mosquetero a caballo | Mosqueteiro montado | Musketir berkuda | 骑马火枪兵 | 騎馬銃兵 | 기마 총병
crossbow | Arbaletçi | Crossbowman | Арбалетчик | Arbaletçi | Armbrustschütze | Arbalétrier | Ballestero | Besteiro | Prajurit busur silang | 弩手 | 弩兵 | 석궁병
horseCrossbow | Atlı arbaletçi | Mounted crossbowman | Конный арбалетчик | Atlı arbaletçi | Berittener Armbrustschütze | Arbalétrier à cheval | Ballestero a caballo | Besteiro montado | Prajurit busur silang berkuda | 骑马弩手 | 騎馬弩兵 | 기마 석궁병
javelin | Nizə atan | Javelin thrower | Метатель копий | Mızrak atıcı | Speerwerfer | Lanceur de javelot | Lanzador de jabalinas | Lançador de dardos | Pelempar lembing | 标枪兵 | 投槍兵 | 투창병
bayonet | Süngülü piyada | Bayonet infantry | Пехотинец со штыком | Süngülü piyade | Bajonett-Infanterist | Fantassin à baïonnette | Infante con bayoneta | Infante com baioneta | Infanteri bayonet | 刺刀步兵 | 銃剣歩兵 | 총검 보병
axeman | Berdışlı piyada | Bardiche infantry | Бердышник | Teberli piyade | Berdyschträger | Fantassin à bardiche | Infante con bardiche | Infante com bardiche | Prajurit kapak panjang | 长柄斧兵 | 長柄斧兵 | 장병도끼병
warrior | Piyada | Infantryman | Пехотинец | Piyade | Infanterist | Fantassin | Infante | Infante | Infanteri | 步兵 | 歩兵 | 보병
rider | Atlı | Cavalryman | Кавалерист | Süvari | Kavallerist | Cavalier | Jinete | Cavaleiro | Kavaleri | 骑兵 | 騎兵 | 기병
chariot | Döyüş arabası | Chariot | Колесница | Savaş arabası | Streitwagen | Char | Carro | Carro de guerra | Kereta perang | 战车 | 戦車 | 전차
chariotArcher | Araba oxçusu | Chariot archer | Колесничий лучник | Araba okçusu | Streitwagen-Bogenschütze | Archer sur char | Arquero en carro | Arqueiro em carro de guerra | Pemanah kereta perang | 战车弓手 | 戦車弓兵 | 전차 궁수
runner | Qaçan döyüşçü | Runner | Бегущий воин | Koşucu savaşçı | Läufer | Coureur | Corredor | Corredor | Pelari | 快跑兵 | 走兵 | 전령
runnerJavelin | Qaçan nizə atan | Javelin runner | Метатель дротиков | Koşan cirit atıcı | Speerläufer | Coureur au javelot | Corredor con jabalinas | Corredor de azagaia | Pelari lembing | 标枪快跑兵 | 投槍走兵 | 투창 전령
bola | Bola atan | Bola thrower | Метатель бола | Bola atıcı | Bolawerfer | Lanceur de bolas | Lanzador de boleadoras | Lançador de boleadeiras | Pelempar bola | 流星索投手 | ボーラ投げ | 볼라 투척병
''')
# one ruler's common soldier that has another name than his set's or his state's (the historian's list, 24 Dec 2026)
RULER = words('''
alp | Türkmən atlısı (Alp) | Turkmen rider (Alp) | Туркменский всадник (алп) | Türkmen atlısı (Alp) | Turkmenischer Reiter (Alp) | Cavalier turkmène (Alp) | Jinete turcomano (Alp) | Cavaleiro turcomano (Alp) | Kavaleri Turkmen (Alp) | 土库曼骑兵（阿尔普） | トルクメン騎兵（アルプ） | 투르크멘 기병 (알프)
jinete | Xineta Atlısı | Jinete rider | Всадник-хинет | Jineta atlısı | Jinete-Reiter | Cavalier genétaire | Jinete a la jineta | Ginete | Kavaleri Jinete | 希内特轻骑兵 | ヒネーテ軽騎兵 | 히네테 경기병
magyar | Macar Atlı Oxçusu | Hungarian horse archer | Венгерский конный лучник | Macar atlı okçusu | Ungarischer Bogenreiter | Archer monté hongrois | Arquero a caballo húngaro | Arqueiro a cavalo húngaro | Pemanah berkuda Hongaria | 匈牙利骑射手 | ハンガリーの弓騎兵 | 헝가리 궁기병
turcopole | Turkopol (atlı oxçu) | Turcopole (horse archer) | Туркопол (конный лучник) | Türkopol (atlı okçu) | Turkopole (Bogenreiter) | Turcopole (archer monté) | Turcópolo (arquero a caballo) | Turcópolo (arqueiro a cavalo) | Turcopole (pemanah berkuda) | 特科波骑射手 | トゥルコポル（弓騎兵） | 투르코폴 (궁기병)
cog | Qalera / Koq | Galley / Cog | Галера / Когг | Kadırga / Kog | Galeere / Kogge | Galère / Cogue | Galera / Coca | Galé / Coca | Galai / Kog | 桨帆船 / 柯克船 | ガレー船 / コグ船 | 갤리선 / 코그선
frigate | Freqat | Frigate | Фрегат | Firkateyn | Fregatte | Frégate | Fragata | Fragata | Fregat | 护卫舰 | フリゲート | 프리깃함
''')
OWN = {
    'ottoman.osman-qazi': {'rider': 'alp'},
    **dict.fromkeys(('spain.izabella-i', 'spain.ferdinand-araqonlu'), {'horseArcher': 'jinete'}),
    **dict.fromkeys(('hungary.i-istvan', 'hungary.i-andre', 'hungary.i-laslo', 'hungary.kalman', 'hungary.bela-iii'), {'horseArcher': 'magyar'}),
    **dict.fromkeys(('portugal.i-afonso', 'portugal.i-pedro', 'portugal.i-juan', 'portugal.i-dinis'), {'ship': 'cog'}),
    'portugal.i-mariya': {'ship': 'frigate'},
    **dict.fromkeys(('jerusalem.iv-balduin-maskali-kral', 'jerusalem.i-balduin', 'jerusalem.ii-balduin', 'jerusalem.iii-balduin', 'jerusalem.fulk',
                     'jerusalem.amalrik', 'jerusalem.luzinyanli-qay', 'jerusalem.qodfrua-bulyonlu', 'jerusalem.melisenda', 'jerusalem.sibilla',
                     'jerusalem.brienli-ioann'), {'horseArcher': 'turcopole'}),
}
# whose picture such a soldier takes: a bow in the hand, not his set's crossbow
WEAR = {'magyar': 'rus', 'turcopole': 'byzantium'}
GUNS = {'archer': 'musketeer', 'horseArcher': 'horseMusket', 'catapult': 'cannon'}
CHARIOTS = {'rider': 'chariot', 'horseArcher': 'chariotArcher'}
# what the pictures of a set (or of a state with its own painted soldiers) show, where it is not what the common word says
SHOWN = {
    'knight': {'horseArcher': 'horseCrossbow'},
    'renaissance': GUNS,
    'polrus': {'archer': 'musketeer', 'spearman': 'axeman', 'catapult': 'cannon'},
    'tricorne': {**GUNS, 'spearman': 'bayonet'},
    'century19': {**GUNS, 'archer': 'rifleman', 'spearman': 'bayonet'},
    'lateottoman': {**GUNS, 'archer': 'rifleman', 'spearman': 'bayonet', 'warrior': 'warrior', 'rider': 'rider'},
    'qing': {'catapult': 'cannon'}, 'samurai': {'catapult': 'cannon'}, 'chinahan': {'archer': 'crossbow'}, 'rome': {'catapult': 'ballista'},
    'egypt': CHARIOTS, 'babylon': CHARIOTS, 'assyria': CHARIOTS, 'hittite': CHARIOTS,
    'aztec': {'rider': 'runner', 'horseArcher': 'runnerJavelin'},
    'inca': {'rider': 'runner', 'horseArcher': 'bola'},
    'zulu': {'archer': 'javelin', 'rider': 'runner', 'horseArcher': 'runnerJavelin'},
    'afshar': {'catapult': 'cannon'}, 'mughal': {'catapult': 'cannon'}, 'safavid': {'catapult': 'cannon'}, 'safavidLegendary': {'catapult': 'cannon'}, 'sparta': {'catapult': 'ballista'},
}

# ruler | the figure on the map (units.json "looks", '' = as it was) | the name in 12 languages
_R = '''
france.iv-filipp | rider | Fransa Cəngavər Alayı | French Knights | Французские рыцари | Fransız Şövalyeleri | Französische Ritter | Chevaliers de France | Caballeros franceses | Cavaleiros franceses | Ksatria Prancis | 法兰西骑士 | フランス騎士 | 프랑스 기사단
france.hugo-kapet | rider | Fransa Cəngavəri | French Knight | Французский рыцарь | Fransız Şövalyesi | Französischer Ritter | Chevalier français | Caballero francés | Cavaleiro francês | Ksatria Prancis | 法兰西骑士 | フランス騎士 | 프랑스 기사
france.xi-ludovik | rider | Jandarm Cəngavəri | Gendarme Knight | Жандарм-рыцарь | Jandarm Şövalyesi | Gendarm-Ritter | Gendarme d'ordonnance | Gendarme a caballo | Gendarme montado | Ksatria Gendarme | 敕令骑士 | ジャンダルム騎士 | 장다름 기사
france.filipp-avqust | archer | Kral Arbaletçisi | Royal Crossbowman | Королевский арбалетчик | Kraliyet Arbaletçisi | Königlicher Armbrustschütze | Arbalétrier royal | Ballestero real | Besteiro real | Prajurit busur silang kerajaan | 王室弩手 | 王の弩兵 | 왕실 석궁병
france.ix-ludovik | archer | Kral Arbaletçisi (IX Lüdovik) | Royal Crossbowman | Королевский арбалетчик | Kraliyet Arbaletçisi | Königlicher Armbrustschütze | Arbalétrier royal | Ballestero real | Besteiro real | Prajurit busur silang kerajaan | 王室弩手 | 王の弩兵 | 왕실 석궁병
france.xlodviq | warrior | Frank Balta Atanı | Frankish Axe Thrower | Франкский метатель топоров | Frank Balta Atıcısı | Fränkischer Axtwerfer | Lanceur de francisque | Lanzador de hachas franco | Lançador de machados franco | Pelempar kapak Frank | 法兰克掷斧兵 | フランクの投げ斧兵 | 프랑크 투척도끼병
france.vii-karl | archer | Fransa Sərbəst Oxçusu | French Free Archer | Французский вольный лучник | Fransız Serbest Okçusu | Französischer Freischütze | Franc-archer | Arquero franco | Franco-arqueiro | Pemanah bebas Prancis | 法兰西自由弓手 | フランス自由射手 | 프랑스 자유궁수
france.xiii-ludovik | teppo | Kral Müşketyoru | King's Musketeer | Королевский мушкетёр | Kralın Silahşoru | Musketier des Königs | Mousquetaire du roi | Mosquetero del rey | Mosqueteiro do rei | Musketir raja | 国王火枪手 | 王の銃士 | 국왕의 총사
france.xiv-ludovik | | Fransa Qvardiyası | French Guards | Французская гвардия | Fransız Muhafızları | Französische Garde | Gardes françaises | Guardias franceses | Guardas franceses | Garda Prancis | 法兰西卫队 | フランス衛兵隊 | 프랑스 근위대
france.lui-filipp | | Milli Qvardiya | National Guard | Национальная гвардия | Ulusal Muhafız | Nationalgarde | Garde nationale | Guardia Nacional | Guarda Nacional | Garda Nasional | 国民自卫军 | 国民衛兵 | 국민방위대
russia.yaroslav-mudrik | rider | Drujina Atlısı | Druzhina Horseman | Конный дружинник | Drujina Atlısı | Druschina-Reiter | Cavalier de la droujina | Jinete de la druzhina | Cavaleiro da drujina | Penunggang Druzhina | 德鲁日纳骑兵 | ドルジーナ騎兵 | 드루지나 기병
russia.dmitri-donskoy | rider | Drujina Atlısı (Dmitri Donskoy) | Druzhina Horseman | Конный дружинник | Drujina Atlısı | Druschina-Reiter | Cavalier de la droujina | Jinete de la druzhina | Cavaleiro da drujina | Penunggang Druzhina | 德鲁日纳骑兵 | ドルジーナ騎兵 | 드루지나 기병
russia.aleksandr-nevski | archer | Novqorod Oxçusu | Novgorod Archer | Новгородский лучник | Novgorod Okçusu | Nowgoroder Bogenschütze | Archer de Novgorod | Arquero de Nóvgorod | Arqueiro de Novgorod | Pemanah Novgorod | 诺夫哥罗德弓箭手 | ノヴゴロドの弓兵 | 노브고로드 궁수
russia.ryurik | archer | Varyaq Oxçusu | Varangian Archer | Варяжский лучник | Varyag Okçusu | Warägischer Bogenschütze | Archer varègue | Arquero varego | Arqueiro varegue | Pemanah Varangia | 瓦良格弓箭手 | ヴァリャーグの弓兵 | 바랑인 궁수
russia.oleq | archer | Varyaq Oxçusu (Oleq) | Varangian Archer | Варяжский лучник | Varyag Okçusu | Warägischer Bogenschütze | Archer varègue | Arquero varego | Arqueiro varegue | Pemanah Varangia | 瓦良格弓箭手 | ヴァリャーグの弓兵 | 바랑인 궁수
russia.i-nikolay | teppo | Rus Yegeri | Russian Jäger | Русский егерь | Rus Avcı Eri | Russischer Jäger | Chasseur russe | Cazador ruso | Caçador russo | Jäger Rusia | 俄罗斯猎兵 | ロシア猟兵 | 러시아 엽병
russia.i-aleksandr | grenadier | Pavlovski Qrenadiri | Pavlovsky Grenadier | Павловский гренадер | Pavlovski Grenadiyeri | Pawlowsk-Grenadier | Grenadier Pavlovski | Granadero Pávlovski | Granadeiro Pavlovski | Grenadier Pavlovsky | 巴甫洛夫掷弹兵 | パヴロフスキー擲弾兵 | 파블롭스키 척탄병
russia.ii-aleksandr | teppo | Sibir Atıcısı | Siberian Rifleman | Сибирский стрелок | Sibirya Nişancısı | Sibirischer Schütze | Tirailleur sibérien | Tirador siberiano | Atirador siberiano | Penembak Siberia | 西伯利亚步枪兵 | シベリア小銃兵 | 시베리아 소총병
russia.ii-yekaterina | | Don Kazakı | Don Cossack | Донской казак | Don Kazağı | Donkosak | Cosaque du Don | Cosaco del Don | Cossaco do Don | Kosak Don | 顿河哥萨克 | ドン・コサック | 돈 카자크
china.sui-yandi | warrior | Sui Zirehli Piyadası | Sui Armoured Infantry | Латная пехота Суй | Sui Zırhlı Piyadesi | Gepanzerte Sui-Infanterie | Infanterie cuirassée Sui | Infantería acorazada Sui | Infantaria couraçada Sui | Infanteri berzirah Sui | 隋朝甲士 | 隋の甲兵 | 수나라 갑사
china.honvu-min | | Min Od Nizəçisi | Ming Fire Lancer | Минский копейщик с огненным копьём | Ming Ateş Mızrakçısı | Ming-Feuerlanzenträger | Lancier de feu Ming | Lancero de fuego Ming | Lanceiro de fogo Ming | Prajurit tombak api Ming | 明朝火枪兵 | 明の火槍兵 | 명나라 화창병
china.yonqle | | Min Od Nizəçisi (Yonqle) | Ming Fire Lancer | Минский копейщик с огненным копьём | Ming Ateş Mızrakçısı | Ming-Feuerlanzenträger | Lancier de feu Ming | Lancero de fuego Ming | Lanceiro de fogo Ming | Prajurit tombak api Ming | 明朝火枪兵 | 明の火槍兵 | 명나라 화창병
china.sun-taizu | | Sun Od Nizəçisi | Song Fire Lancer | Сунский копейщик с огненным копьём | Song Ateş Mızrakçısı | Song-Feuerlanzenträger | Lancier de feu Song | Lancero de fuego Song | Lanceiro de fogo Song | Prajurit tombak api Song | 宋朝火枪兵 | 宋の火槍兵 | 송나라 화창병
china.nurhaci | warrior | Səkkiz Bayraq Piyadası | Eight Banners Infantry | Пехота Восьми знамён | Sekiz Sancak Piyadesi | Infanterie der Acht Banner | Infanterie des Huit Bannières | Infantería de las Ocho Banderas | Infantaria das Oito Bandeiras | Infanteri Delapan Panji | 八旗步兵 | 八旗歩兵 | 팔기군 보병
china.tsyanlun | warrior | Səkkiz Bayraq Piyadası (Tsyanlun) | Eight Banners Infantry | Пехота Восьми знамён | Sekiz Sancak Piyadesi | Infanterie der Acht Banner | Infanterie des Huit Bannières | Infantería de las Ocho Banderas | Infantaria das Oito Bandeiras | Infanteri Delapan Panji | 八旗步兵 | 八旗歩兵 | 팔기군 보병
china.kansi | archer | Mançu Oxçusu | Manchu Archer | Маньчжурский лучник | Mançu Okçusu | Mandschu-Bogenschütze | Archer mandchou | Arquero manchú | Arqueiro manchu | Pemanah Manchu | 满洲弓箭手 | 満州弓兵 | 만주 궁수
china.yoncjen | archer | Mançu Oxçusu (Yonçjen) | Manchu Archer | Маньчжурский лучник | Mançu Okçusu | Mandschu-Bogenschütze | Archer mandchou | Arquero manchú | Arqueiro manchu | Pemanah Manchu | 满洲弓箭手 | 満州弓兵 | 만주 궁수
japan.qodaiqo | archer | Samuray Oxçusu | Samurai Archer | Самурай-лучник | Samuray Okçu | Samurai-Bogenschütze | Archer samouraï | Arquero samurái | Arqueiro samurai | Pemanah Samurai | 武士弓手 | 弓侍 | 사무라이 궁수
spain.x-alfonso-mudrik | rider | Kastiliya Cəngavəri | Castilian Knight | Кастильский рыцарь | Kastilya Şövalyesi | Kastilischer Ritter | Chevalier castillan | Caballero castellano | Cavaleiro castelhano | Ksatria Kastila | 卡斯蒂利亚骑士 | カスティーリャ騎士 | 카스티야 기사
spain.ii-karl | | İspan Kirasiri | Spanish Cuirassier | Испанский кирасир | İspanyol Zırhlı Süvarisi | Spanischer Kürassier | Cuirassier espagnol | Coracero español | Couraceiro espanhol | Kavaleri zirah Spanyol | 西班牙胸甲骑兵 | スペイン胸甲騎兵 | 스페인 흉갑기병
spain.iv-karl | grenadier | İspan Xətt Piyadası | Spanish Line Infantry | Испанская линейная пехота | İspanyol Hat Piyadesi | Spanische Linieninfanterie | Infanterie de ligne espagnole | Infantería de línea española | Infantaria de linha espanhola | Infanteri lini Spanyol | 西班牙线列步兵 | スペイン戦列歩兵 | 스페인 전열보병
spain.xii-alfonso | grenadier | İspan Xətt Piyadası (XII Alfonso) | Spanish Line Infantry | Испанская линейная пехота | İspanyol Hat Piyadesi | Spanische Linieninfanterie | Infanterie de ligne espagnole | Infantería de línea española | Infantaria de linha espanhola | Infanteri lini Spanyol | 西班牙线列步兵 | スペイン戦列歩兵 | 스페인 전열보병
spain.ii-izabella | teppo | Kasador Atıcısı | Cazador Rifleman | Стрелок-касадор | Cazador Nişancısı | Cazador-Schütze | Chasseur espagnol | Cazador | Caçador espanhol | Penembak Cazador | 西班牙猎兵 | カサドール猟兵 | 카사도르 소총병
england.i-edvard | warrior | Uels Piyadası | Welsh Infantry | Валлийская пехота | Galler Piyadesi | Walisische Infanterie | Infanterie galloise | Infantería galesa | Infantaria galesa | Infanteri Wales | 威尔士步兵 | ウェールズ歩兵 | 웨일스 보병
england.i-vilyam-fateh | archer | Norman Oxçusu | Norman Archer | Нормандский лучник | Norman Okçusu | Normannischer Bogenschütze | Archer normand | Arquero normando | Arqueiro normando | Pemanah Norman | 诺曼弓箭手 | ノルマン弓兵 | 노르만 궁수
england.ii-henri | archer | İngilis Arbaletçisi | English Crossbowman | Английский арбалетчик | İngiliz Arbaletçisi | Englischer Armbrustschütze | Arbalétrier anglais | Ballestero inglés | Besteiro inglês | Prajurit busur silang Inggris | 英格兰弩手 | イングランド弩兵 | 잉글랜드 석궁병
england.i-ricard-sirurek | warrior | İngilis Piyada Cəngavəri | English Foot Knight | Английский пеший рыцарь | İngiliz Yaya Şövalyesi | Englischer Fußritter | Chevalier anglais à pied | Caballero inglés a pie | Cavaleiro inglês a pé | Ksatria Inggris berjalan kaki | 英格兰步行骑士 | イングランド徒歩騎士 | 잉글랜드 도보 기사
england.torpaqsiz-con | warrior | İngilis Piyada Cəngavəri (Torpaqsız Con) | English Foot Knight | Английский пеший рыцарь | İngiliz Yaya Şövalyesi | Englischer Fußritter | Chevalier anglais à pied | Caballero inglés a pie | Cavaleiro inglês a pé | Ksatria Inggris berjalan kaki | 英格兰步行骑士 | イングランド徒歩騎士 | 잉글랜드 도보 기사
england.vii-henri | warrior | Kral Yeomeni | Yeoman of the Guard | Йомен гвардии | Kraliyet Muhafızı Yeoman | Leibgardist der Yeomen | Yeoman de la garde | Yeoman de la Guardia | Yeoman da Guarda | Yeoman Pengawal | 王室卫士 | ヨーマン衛士 | 요먼 근위병
england.oliver-kromvel | warrior | Yeni Ordu Piyadası | New Model Army Infantry | Пехота армии нового образца | Yeni Model Ordu Piyadesi | Infanterie der New Model Army | Infanterie de la New Model Army | Infantería del Nuevo Ejército | Infantaria do Novo Exército | Infanteri Tentara Model Baru | 新模范军步兵 | ニューモデル軍歩兵 | 신모범군 보병
england.i-ceyms | teppo | İngilis Müşketyoru | English Musketeer | Английский мушкетёр | İngiliz Tüfekçisi | Englischer Musketier | Mousquetaire anglais | Mosquetero inglés | Mosqueteiro inglês | Musketir Inggris | 英格兰火枪兵 | イングランド銃兵 | 잉글랜드 총병
poland.ii-vladislav-yagello | | Qrunvald Atlısı | Grunwald Horseman | Грюнвальдский всадник | Grunwald Atlısı | Grunwald-Reiter | Cavalier de Grunwald | Jinete de Grunwald | Cavaleiro de Grunwald | Penunggang kuda Grunwald | 格伦瓦德骑兵 | グルンヴァルト騎兵 | 그룬발트 기병
poland.iv-kazimir-yagellon | rider | Polşa Cəngavəri | Polish Knight | Польский рыцарь | Leh Şövalyesi | Polnischer Ritter | Chevalier polonais | Caballero polaco | Cavaleiro polonês | Ksatria Polandia | 波兰骑士 | ポーランド騎士 | 폴란드 기사
hungary.i-istvan | | Macar Yüngül Atlısı | Hungarian Light Horseman | Венгерский лёгкий всадник | Macar Hafif Atlısı | Ungarischer leichter Reiter | Cavalier léger hongrois | Jinete ligero húngaro | Cavaleiro leve húngaro | Kavaleri ringan Hungaria | 匈牙利轻骑兵 | ハンガリー軽騎兵 | 헝가리 경기병
hungary.bela-iii | rider | Macar Yüngül Atlısı (Béla III) | Hungarian Light Horseman | Венгерский лёгкий всадник | Macar Hafif Atlısı | Ungarischer leichter Reiter | Cavalier léger hongrois | Jinete ligero húngaro | Cavaleiro leve húngaro | Kavaleri ringan Hungaria | 匈牙利轻骑兵 | ハンガリー軽騎兵 | 헝가리 경기병
hungary.arpad | rider | Macar Axıncısı | Magyar Raider | Мадьярский налётчик | Macar Akıncısı | Magyarischer Plünderer | Pillard magyar | Incursor magiar | Saqueador magiar | Penyerbu Magyar | 马扎尔劫掠骑兵 | マジャル襲撃騎兵 | 마자르 습격기병
hungary.i-laslo | archer | Macar Oxçusu | Hungarian Archer | Венгерский лучник | Macar Okçusu | Ungarischer Bogenschütze | Archer hongrois | Arquero húngaro | Arqueiro húngaro | Pemanah Hungaria | 匈牙利弓箭手 | ハンガリー弓兵 | 헝가리 궁수
hungary.kalman | rider | Macar Cəngavəri | Hungarian Knight | Венгерский рыцарь | Macar Şövalyesi | Ungarischer Ritter | Chevalier hongrois | Caballero húngaro | Cavaleiro húngaro | Ksatria Hungaria | 匈牙利骑士 | ハンガリー騎士 | 헝가리 기사
hungary.boyuk-layos | archer | Macar Arbaletçisi | Hungarian Crossbowman | Венгерский арбалетчик | Macar Arbaletçisi | Ungarischer Armbrustschütze | Arbalétrier hongrois | Ballestero húngaro | Besteiro húngaro | Prajurit busur silang Hungaria | 匈牙利弩手 | ハンガリー弩兵 | 헝가리 석궁병
hungary.karl-robert | archer | Macar Arbaletçisi (Karl Robert) | Hungarian Crossbowman | Венгерский арбалетчик | Macar Arbaletçisi | Ungarischer Armbrustschütze | Arbalétrier hongrois | Ballestero húngaro | Besteiro húngaro | Prajurit busur silang Hungaria | 匈牙利弩手 | ハンガリー弩兵 | 헝가리 석궁병
byzantium.ii-feodosi | warrior | Palatin Piyadası | Palatine Infantry | Палатинская пехота | Palatin Piyadesi | Palatin-Infanterie | Infanterie palatine | Infantería palatina | Infantaria palatina | Infanteri Palatini | 帕拉丁步兵 | パラティニ歩兵 | 팔라티니 보병
byzantium.irina | warrior | Taqma Piyadası | Tagma Infantry | Пехота тагмы | Tagma Piyadesi | Tagma-Infanterie | Infanterie des tagmata | Infantería de los tagmata | Infantaria dos tagmata | Infanteri Tagma | 塔格玛步兵 | タグマ歩兵 | 타그마 보병
egypt.narmer | archer | Nil Oxçusu | Nile Archer | Нильский лучник | Nil Okçusu | Nil-Bogenschütze | Archer du Nil | Arquero del Nilo | Arqueiro do Nilo | Pemanah Nil | 尼罗河弓箭手 | ナイルの弓兵 | 나일 궁수
egypt.i-ptolemey | rider | Ptolemey Atlısı | Ptolemaic Horseman | Всадник Птолемея | Ptolemaios Atlısı | Ptolemäischer Reiter | Cavalier ptolémaïque | Jinete ptolemaico | Cavaleiro ptolomaico | Penunggang kuda Ptolemaik | 托勒密骑兵 | プトレマイオス騎兵 | 프톨레마이오스 기병
austria.i-maksimilian | warrior | Landsknext Alayı | Landsknecht Regiment | Полк ландскнехтов | Landsknecht Alayı | Landsknecht-Regiment | Régiment de lansquenets | Regimiento de lansquenetes | Regimento de lansquenetes | Resimen Landsknecht | 国土佣仆团 | ランツクネヒト連隊 | 란츠크네히트 연대
austria.ii-rudolf | warrior | Landsknext | Landsknecht | Ландскнехт | Landsknecht | Landsknecht | Lansquenet | Lansquenete | Lansquenete | Landsknecht | 国土佣仆 | ランツクネヒト | 란츠크네히트
austria.i-leopold | | Xorvat Yüngül Piyadası | Croatian Light Infantry | Хорватская лёгкая пехота | Hırvat Hafif Piyadesi | Kroatische leichte Infanterie | Infanterie légère croate | Infantería ligera croata | Infantaria ligeira croata | Infanteri ringan Kroasia | 克罗地亚轻步兵 | クロアチア軽歩兵 | 크로아티아 경보병
austria.i-rudolf | archer | Avstriya Arbaletçisi | Austrian Crossbowman | Австрийский арбалетчик | Avusturya Arbaletçisi | Österreichischer Armbrustschütze | Arbalétrier autrichien | Ballestero austriaco | Besteiro austríaco | Prajurit busur silang Austria | 奥地利弩手 | オーストリア弩兵 | 오스트리아 석궁병
sweden.qustav-adolf | warrior | İsveç Sarı Alayı | Swedish Yellow Regiment | Шведский Жёлтый полк | İsveç Sarı Alayı | Schwedisches Gelbes Regiment | Régiment jaune suédois | Regimiento Amarillo sueco | Regimento Amarelo sueco | Resimen Kuning Swedia | 瑞典黄色团 | スウェーデン黄色連隊 | 스웨덴 황색 연대
sweden.kristina | warrior | İsveç Mavi Alayı | Swedish Blue Regiment | Шведский Синий полк | İsveç Mavi Alayı | Schwedisches Blaues Regiment | Régiment bleu suédois | Regimiento Azul sueco | Regimento Azul sueco | Resimen Biru Swedia | 瑞典蓝色团 | スウェーデン青色連隊 | 스웨덴 청색 연대
sweden.xiv-erik | rider | Fin Atlısı | Finnish Horseman | Финский всадник | Fin Atlısı | Finnischer Reiter | Cavalier finlandais | Jinete finlandés | Cavaleiro finlandês | Penunggang kuda Finlandia | 芬兰骑兵 | フィンランド騎兵 | 핀란드 기병
sweden.iii-qustav | | Fin Draqunu | Finnish Dragoon | Финский драгун | Fin Dragonu | Finnischer Dragoner | Dragon finlandais | Dragón finlandés | Dragão finlandês | Dragoon Finlandia | 芬兰龙骑兵 | フィンランド竜騎兵 | 핀란드 용기병
sweden.i-oskar | | İsveç Husarı | Swedish Hussar | Шведский гусар | İsveç Hussarı | Schwedischer Husar | Hussard suédois | Húsar sueco | Hussardo sueco | Hussar Swedia | 瑞典骠骑兵 | スウェーデン軽騎兵 | 스웨덴 후사르
portugal.i-juan | archer | Portuqal Arbaletçisi | Portuguese Crossbowman | Португальский арбалетчик | Portekiz Arbaletçisi | Portugiesischer Armbrustschütze | Arbalétrier portugais | Ballestero portugués | Besteiro português | Prajurit busur silang Portugal | 葡萄牙弩手 | ポルトガル弩兵 | 포르투갈 석궁병
portugal.i-dinis | archer | Portuqal Arbaletçisi (I Dinis) | Portuguese Crossbowman | Португальский арбалетчик | Portekiz Arbaletçisi | Portugiesischer Armbrustschütze | Arbalétrier portugais | Ballestero portugués | Besteiro português | Prajurit busur silang Portugal | 葡萄牙弩手 | ポルトガル弩兵 | 포르투갈 석궁병
netherlands.susqun-vilhelm | | Geuzen Piyadası | Geuzen Infantry | Пехота гёзов | Geuzen Piyadesi | Geusen-Infanterie | Infanterie des Gueux | Infantería de los mendigos | Infantaria dos mendigos | Infanteri Geuzen | 乞丐军步兵 | ゴイセン歩兵 | 고이센 보병
ottoman.ii-mahmud | teppo | Mənsurə Əsgəri | Mansure Soldier | Солдат армии Мансуре | Mansure Askeri | Mansure-Soldat | Soldat de la Mansure | Soldado de la Mansure | Soldado da Mansure | Prajurit Mansure | 曼苏尔新军 | マンスーレ兵 | 만수레 병사
ottoman.ebdulmecid | rider | Nizamiyyə Atlısı | Nizamiye Cavalryman | Кавалерист Низамие | Nizamiye Süvarisi | Nizamiye-Kavallerist | Cavalier de la Nizamiye | Jinete de la Nizamiye | Cavaleiro da Nizamiye | Kavaleri Nizamiye | 尼扎米耶骑兵 | ニザミエ騎兵 | 니자미예 기병
ottoman.ebduleziz | rider | Nizamiyyə Atlısı (Əbdüləziz) | Nizamiye Cavalryman | Кавалерист Низамие | Nizamiye Süvarisi | Nizamiye-Kavallerist | Cavalier de la Nizamiye | Jinete de la Nizamiye | Cavaleiro da Nizamiye | Kavaleri Nizamiye | 尼扎米耶骑兵 | ニザミエ騎兵 | 니자미예 기병
ottoman.orxan-qazi | | Yaya Oxçusu | Yaya Archer | Лучник-яя | Yaya Okçusu | Yaya-Bogenschütze | Archer yaya | Arquero yaya | Arqueiro yaya | Pemanah Yaya | 亚亚弓箭手 | ヤヤ弓兵 | 야야 궁수
ottoman.i-ebdulhemid | | Qapıqulu Piyadası | Kapikulu Infantry | Пехота капыкулу | Kapıkulu Piyadesi | Kapıkulu-Infanterie | Infanterie kapıkulu | Infantería kapıkulu | Infantaria kapıkulu | Infanteri Kapikulu | 卡皮库鲁步兵 | カプクル歩兵 | 카프쿨루 보병
mongols.xubilay | | Monqol Ağır Baaturları | Mongol Heavy Baaturs | Тяжёлые монгольские баатуры | Moğol Ağır Bahadırları | Schwere mongolische Baatur | Baatars mongols lourds | Baátures mongoles pesados | Baatures mongóis pesados | Baatur berat Mongol | 蒙古重装勇士 | モンゴル重装バートル | 몽골 중장 바투르
zulu.saka-zulu | | Fasimba Alayı | Fasimba Regiment | Полк Фасимба | Fasimba Alayı | Fasimba-Regiment | Régiment Fasimba | Regimiento Fasimba | Regimento Fasimba | Resimen Fasimba | 法辛巴团 | ファシンバ連隊 | 파심바 연대
zulu.mpande | | Uthulwana Kəşfiyyatçısı | Uthulwana Scout | Разведчик Утульвана | Uthulwana Gözcüsü | Uthulwana-Späher | Éclaireur uThulwana | Explorador uThulwana | Batedor uThulwana | Pengintai Uthulwana | 乌图尔瓦纳侦察兵 | ウトゥルワナ斥候 | 우툴와나 정찰병
assyria.iii-tiqlatpalasar | | Qalxanlı Oxçu Alayı | Shielded Archers | Лучники со щитоносцами | Kalkanlı Okçu Alayı | Schildgedeckte Bogenschützen | Archers à pavois | Arqueros con escudero | Arqueiros com escudeiro | Pemanah berperisai | 盾护弓手 | 大盾の弓兵隊 | 방패 궁수대
europeanHuns.ernek | | Hun Atlı Oxçusu | Hun Horse Archer | Гуннский конный лучник | Hun Atlı Okçusu | Hunnischer Bogenreiter | Archer monté hun | Arquero a caballo huno | Arqueiro a cavalo huno | Pemanah berkuda Hun | 匈人骑射手 | フン族の弓騎兵 | 훈족 궁기병
europeanHuns.munzuq | | Hun Atlı Oxçusu (Münzuq) | Hun Horse Archer | Гуннский конный лучник | Hun Atlı Okçusu | Hunnischer Bogenreiter | Archer monté hun | Arquero a caballo huno | Arqueiro a cavalo huno | Pemanah berkuda Hun | 匈人骑射手 | フン族の弓騎兵 | 훈족 궁기병
europeanHuns.oktar | | Hun Süvarisi | Hun Cavalryman | Гуннский всадник | Hun Süvarisi | Hunnischer Reiter | Cavalier hun | Jinete huno | Cavaleiro huno | Kavaleri Hun | 匈人骑兵 | フン族の騎兵 | 훈족 기병
europeanHuns.ellak | | Hun Zadəgan Süvarisi | Hun Noble Horseman | Гуннский знатный всадник | Hun Soylu Süvarisi | Hunnischer Adelsreiter | Cavalier noble hun | Jinete noble huno | Cavaleiro nobre huno | Kavaleri bangsawan Hun | 匈人贵族骑兵 | フン族の貴族騎兵 | 훈족 귀족 기병
europeanHuns.dengizik | | Bittuqur Atlısı | Bittugur Horseman | Всадник биттугуров | Bittugur Atlısı | Bittugurischer Reiter | Cavalier bittugure | Jinete bitugur | Cavaleiro bitugur | Kavaleri Bittugur | 比图古尔骑兵 | ビットゥグル騎兵 | 비투구르 기병
greatHuns.panu | | Zirehli Hun Süvarisi | Armoured Xiongnu Horseman | Латный всадник хунну | Zırhlı Hun Süvarisi | Gepanzerter Xiongnu-Reiter | Cavalier xiongnu cuirassé | Jinete xiongnu acorazado | Cavaleiro xiongnu couraçado | Kavaleri zirah Xiongnu | 匈奴铁甲骑兵 | 匈奴の重装騎兵 | 흉노 철갑 기병
greatHuns.kiyuk-laosan | | Hun Yüngül Atlısı | Xiongnu Light Horseman | Лёгкий всадник хунну | Hun Hafif Atlısı | Leichter Xiongnu-Reiter | Cavalier léger xiongnu | Jinete ligero xiongnu | Cavaleiro ligeiro xiongnu | Kavaleri ringan Xiongnu | 匈奴轻骑兵 | 匈奴の軽騎兵 | 흉노 경기병
greatHuns.guclu | | Zirehli Hun Süvarisi (Guçlu) | Armoured Xiongnu Horseman | Латный всадник хунну | Zırhlı Hun Süvarisi | Gepanzerter Xiongnu-Reiter | Cavalier xiongnu cuirassé | Jinete xiongnu acorazado | Cavaleiro xiongnu couraçado | Kavaleri zirah Xiongnu | 匈奴铁甲骑兵 | 匈奴の重装騎兵 | 흉노 철갑 기병
greatHuns.ixsil | | Zirehli Hun Süvarisi (İxşil) | Armoured Xiongnu Horseman | Латный всадник хунну | Zırhlı Hun Süvarisi | Gepanzerter Xiongnu-Reiter | Cavalier xiongnu cuirassé | Jinete xiongnu acorazado | Cavaleiro xiongnu couraçado | Kavaleri zirah Xiongnu | 匈奴铁甲骑兵 | 匈奴の重装騎兵 | 흉노 철갑 기병
greatHuns.uculyu | | Hun Atlı Oxçusu (Uçulyu) | Hun Horse Archer | Гуннский конный лучник | Hun Atlı Okçusu | Hunnischer Bogenreiter | Archer monté hun | Arquero a caballo huno | Arqueiro a cavalo huno | Pemanah berkuda Hun | 匈人骑射手 | フン族の弓騎兵 | 훈족 궁기병
ottoman.fatih-sultan-mehmed | | Yeniçəri (Fatih Sultan Mehmed) | Janissary | Янычар | Yeniçeri | Janitschar | Janissaire | Jenízaro | Janízaro | Yanisari | 耶尼切里 | イェニチェリ | 예니체리
ottoman.i-murad | | Yaya Piyadası | Yaya Infantry | Пехота яя | Yaya Piyadesi | Yaya-Infanterie | Infanterie yaya | Infantería yaya | Infantaria yaya | Infanteri Yaya | 亚亚步兵 | ヤヤ歩兵 | 야야 보병
ottoman.yildirim-beyazid | | Sipahi (Yıldırım Bəyazid) | Sipahi | Сипахи | Sipahi | Sipahi | Sipahi | Sipahi | Sipahi | Sipahi | 西帕希 | スィパーヒー | 시파히
safavid.ii-sah-ismayil | | Qorçu Süvarisi | Qurchi Horseman | Конный курчи | Korçu Süvarisi | Qurtschi-Reiter | Cavalier qurtchi | Jinete qurchi | Cavaleiro qurchi | Kavaleri Qurchi | 库尔奇骑兵 | コルチ騎兵 | 쿠르치 기병
safavid.ii-sah-abbas | | Səfəvi Qulam Süvarisi | Safavid Ghulam Horseman | Сефевидский конный гулям | Safevi Gulam Süvarisi | Safawidischer Ghulam-Reiter | Cavalier ghulam safavide | Jinete gulam safávida | Cavaleiro ghulam safávida | Kavaleri Ghulam Safawi | 萨法维古拉姆骑兵 | サファヴィー朝グラーム騎兵 | 사파비 굴람 기병
safavid.sultan-huseyn | | Səfəvi Cəzayirçisi | Safavid Jazayerchi | Сефевидский джазаирчи | Safevi Cezayirci | Safawidischer Dschazairtschi | Jazayerchi safavide | Jazayerchi safávida | Jazayerchi safávida | Jazayerchi Safawi | 萨法维重火枪兵 | サファヴィー朝の重銃兵 | 사파비 자자이르치
safavid.ii-tehmasib | | Qorçu Süvarisi (II Təhmasib) | Qurchi Horseman | Конный курчи | Korçu Süvarisi | Qurtschi-Reiter | Cavalier qurtchi | Jinete qurchi | Cavaleiro qurchi | Kavaleri Qurchi | 库尔奇骑兵 | コルチ騎兵 | 쿠르치 기병
safavid.sam-mirze | | Qızılbaş Atlısı | Qizilbash Horseman | Кызылбашский всадник | Kızılbaş Atlısı | Kizilbasch-Reiter | Cavalier qizilbash | Jinete kizilbash | Cavaleiro qizilbash | Kavaleri Qizilbash | 红头军骑兵 | キジルバシュ騎兵 | 키질바시 기병
gokturk.bumin-xaqan | | Böri (Fuli) Qvardiyası | Böri (Fuli) Guard | Гвардия «Бёри» (фули) | Böri (Fuli) Muhafızı | Böri-Garde (Fuli) | Garde Böri (Fuli) | Guardia Böri (Fuli) | Guarda Böri (Fuli) | Pengawal Böri (Fuli) | 附离狼卫 | 附離（狼）近衛 | 부리 근위대
gokturk.qutluq-ilteris | | Böri (Fuli) Qvardiyası (Qutluq İlteriş) | Böri (Fuli) Guard | Гвардия «Бёри» (фули) | Böri (Fuli) Muhafızı | Böri-Garde (Fuli) | Garde Böri (Fuli) | Guardia Böri (Fuli) | Guarda Böri (Fuli) | Pengawal Böri (Fuli) | 附离狼卫 | 附離（狼）近衛 | 부리 근위대
gokturk.isbara-xaqan | | Göytürk Zirehli Atlısı | Göktürk Armoured Horseman | Латный всадник тюрков | Göktürk Zırhlı Atlısı | Gepanzerter Göktürk-Reiter | Cavalier cuirassé göktürk | Jinete acorazado göktürk | Cavaleiro couraçado göktürk | Kavaleri zirah Göktürk | 突厥甲骑 | 突厥の重装騎兵 | 돌궐 철갑 기병
gokturk.tardu | | Göytürk Zirehli Atlısı (Tardu) | Göktürk Armoured Horseman | Латный всадник тюрков | Göktürk Zırhlı Atlısı | Gepanzerter Göktürk-Reiter | Cavalier cuirassé göktürk | Jinete acorazado göktürk | Cavaleiro couraçado göktürk | Kavaleri zirah Göktürk | 突厥甲骑 | 突厥の重装騎兵 | 돌궐 철갑 기병
gokturk.taspar-xaqan | | Böri (Fuli) Qvardiyası (Taspar Xaqan) | Böri (Fuli) Guard | Гвардия «Бёри» (фули) | Böri (Fuli) Muhafızı | Böri-Garde (Fuli) | Garde Böri (Fuli) | Guardia Böri (Fuli) | Guarda Böri (Fuli) | Pengawal Böri (Fuli) | 附离狼卫 | 附離（狼）近衛 | 부리 근위대
seljuk.i-qilinc-arslan | | Anadolu Türkmən Atlısı | Anatolian Turkmen Horseman | Анатолийский туркменский всадник | Anadolu Türkmen Atlısı | Anatolischer Turkmenenreiter | Cavalier turkmène d'Anatolie | Jinete turcomano de Anatolia | Cavaleiro turcomano da Anatólia | Kavaleri Turkmen Anatolia | 安纳托利亚土库曼骑兵 | アナトリアのトルクメン騎兵 | 아나톨리아 투르크멘 기병
seljuk.i-rukneddin | | Səlcuqlu Qulam Süvarisi | Seljuk Ghulam Horseman | Сельджукский конный гулям | Selçuklu Gulam Süvarisi | Seldschukischer Ghulam-Reiter | Cavalier ghulam seldjoukide | Jinete gulam selyúcida | Cavaleiro ghulam seljúcida | Kavaleri Ghulam Seljuk | 塞尔柱古拉姆骑兵 | セルジュークのグラーム騎兵 | 셀주크 굴람 기병
seljuk.ii-qilinc-arslan | | Türkmən Atlı Oxçusu (II Qılınc Arslan) | Turkmen Horse Archer | Туркменский конный лучник | Türkmen Atlı Okçusu | Turkmenischer Bogenreiter | Archer monté turkmène | Arquero a caballo turcomano | Arqueiro a cavalo turcomano | Pemanah berkuda Turkmen | 土库曼骑射手 | トルクメンの弓騎兵 | 투르크멘 궁기병
seljuk.i-mehemmed-teper | | Səlcuqlu Saray Qulamı | Seljuk Palace Ghulam | Сельджукский дворцовый гулям | Selçuklu Saray Gulamı | Seldschukischer Palast-Ghulam | Ghulam du palais seldjoukide | Gulam de palacio selyúcida | Ghulam do palácio seljúcida | Ghulam istana Seljuk | 塞尔柱宫廷古拉姆 | セルジューク宮廷グラーム | 셀주크 궁정 굴람
seljuk.sultan-sencer | | Xorasan Qulam Süvarisi | Khorasan Ghulam Horseman | Хорасанский конный гулям | Horasan Gulam Süvarisi | Ghulam-Reiter aus Chorasan | Cavalier ghulam du Khorassan | Jinete gulam de Jorasán | Cavaleiro ghulam de Khorasan | Kavaleri Ghulam Khorasan | 呼罗珊古拉姆骑兵 | ホラーサーンのグラーム騎兵 | 호라산 굴람 기병
timurid.ebu-seid | | Çağatay Ağır Atlısı (Əbu Səid) | Chagatai Heavy Horseman | Чагатайский тяжёлый всадник | Çağatay Ağır Atlısı | Schwerer Tschagatai-Reiter | Cavalier lourd djaghataï | Jinete pesado chagatai | Cavaleiro pesado chagatai | Kavaleri berat Chagatai | 察合台重骑兵 | チャガタイ重騎兵 | 차가타이 중기병
timurid.huseyn-bayqara | | Teymuri Saray Qorçusu | Timurid Palace Guard | Тимуридский дворцовый страж | Timurlu Saray Korçusu | Timuridische Palastwache | Garde du palais timouride | Guardia de palacio timúrida | Guarda do palácio timúrida | Pengawal istana Timuriyah | 帖木儿宫廷卫士 | ティムール朝宮廷衛兵 | 티무르 궁정 근위병
timurid.miransah | | Çağatay Ağır Atlısı (Miranşah) | Chagatai Heavy Horseman | Чагатайский тяжёлый всадник | Çağatay Ağır Atlısı | Schwerer Tschagatai-Reiter | Cavalier lourd djaghataï | Jinete pesado chagatai | Cavaleiro pesado chagatai | Kavaleri berat Chagatai | 察合台重骑兵 | チャガタイ重騎兵 | 차가타이 중기병
timurid.bediuzzaman-mirze | | Çağatay Ağır Atlısı | Chagatai Heavy Horseman | Чагатайский тяжёлый всадник | Çağatay Ağır Atlısı | Schwerer Tschagatai-Reiter | Cavalier lourd djaghataï | Jinete pesado chagatai | Cavaleiro pesado chagatai | Kavaleri berat Chagatai | 察合台重骑兵 | チャガタイ重騎兵 | 차가타이 중기병
goldenHorde.canibey | | Cuçi Ulusu Ağır Süvarisi | Jochid Heavy Cavalryman | Тяжёлый всадник улуса Джучи | Cuci Ulusu Ağır Süvarisi | Schwerer Reiter des Ulus Dschotschi | Cavalier lourd de l'oulous de Djötchi | Jinete pesado del ulus de Jochi | Cavaleiro pesado do ulus de Jochi | Kavaleri berat Ulus Jochi | 术赤兀鲁思重骑兵 | ジョチ・ウルス重騎兵 | 주치 울루스 중기병
goldenHorde.berdibey | | Orda Keşiyi | Horde Keshig | Кешик Орды | Orda Keşiği | Keschig der Horde | Kechig de la Horde | Keshig de la Horda | Keshig da Horda | Keshig Horde | 汗国怯薛 | オルダのケシク | 오르다 케식
goldenHorde.edige | | Manqıt Atlı Oxçusu | Manghit Horse Archer | Мангытский конный лучник | Mangıt Atlı Okçusu | Mangitischer Bogenreiter | Archer monté manghit | Arquero a caballo manguit | Arqueiro a cavalo manguit | Pemanah berkuda Manghit | 曼格特骑射手 | マンギトの弓騎兵 | 망기트 궁기병
bulgar.i-simeon | | Bolyar Ağır Atlısı (I Simeon) | Boyar Heavy Horseman | Тяжёлый всадник-болярин | Bolyar Ağır Atlısı | Schwerer Bojarenreiter | Cavalier lourd boyard | Jinete pesado boyardo | Cavaleiro pesado boiardo | Kavaleri berat Boyar | 波雅尔重骑兵 | ボリャール重騎兵 | 볼랴르 중기병
bulgar.omurtag | | Bolyar Ağır Atlısı (Omurtag) | Boyar Heavy Horseman | Тяжёлый всадник-болярин | Bolyar Ağır Atlısı | Schwerer Bojarenreiter | Cavalier lourd boyard | Jinete pesado boyardo | Cavaleiro pesado boiardo | Kavaleri berat Boyar | 波雅尔重骑兵 | ボリャール重騎兵 | 볼랴르 중기병
bulgar.i-boris | | Bulqar Yüngül Süvarisi | Bulgar Light Horseman | Болгарский лёгкий всадник | Bulgar Hafif Süvarisi | Leichter bulgarischer Reiter | Cavalier léger bulgare | Jinete ligero búlgaro | Cavaleiro ligeiro búlgaro | Kavaleri ringan Bulgar | 保加尔轻骑兵 | ブルガルの軽騎兵 | 불가르 경기병
bulgar.malamir | | Bulqar Slavyan Piyadası (Malamir) | Bulgarian Slavic Infantry | Славянская пехота болгар | Bulgar Slav Piyadesi | Slawische Infanterie der Bulgaren | Infanterie slave bulgare | Infantería eslava búlgara | Infantaria eslava búlgara | Infanteri Slavia Bulgar | 保加尔斯拉夫步兵 | ブルガルのスラヴ歩兵 | 불가르 슬라브 보병
avar.yuqrus | | Avar Atlı Oxçusu (Teodor) | Avar Horse Archer | Аварский конный лучник | Avar Atlı Okçusu | Awarischer Bogenreiter | Archer monté avar | Arquero a caballo ávaro | Arqueiro a cavalo ávaro | Pemanah berkuda Avar | 阿瓦尔骑射手 | アヴァールの弓騎兵 | 아바르 궁기병
persia.i-kambiz | | Sparabara Piyadası | Sparabara Infantry | Пехота спарабара | Sparabara Piyadesi | Sparabara-Infanterie | Infanterie sparabara | Infantería sparabara | Infantaria sparabara | Infanteri Sparabara | 斯帕拉巴拉盾兵 | スパラバラ歩兵 | 스파라바라 보병
persia.artakserks-i | | Ölümsüzlər (Artakserks I) | Immortals | Бессмертные | Ölümsüzler | Unsterbliche | Immortels | Inmortales | Imortais | Abadi | 不死军 | 不死隊 | 불사대
macedon.perdikka | | Makedon Zadəgan Süvarisi | Macedonian Noble Horseman | Македонский знатный всадник | Makedon Soylu Süvarisi | Makedonischer Adelsreiter | Cavalier noble macédonien | Jinete noble macedonio | Cavaleiro nobre macedônio | Kavaleri bangsawan Makedonia | 马其顿贵族骑兵 | マケドニアの貴族騎兵 | 마케도니아 귀족 기병
macedon.kassandr | | Makedon Falanqası | Macedonian Phalanx | Македонская фаланга | Makedon Falanksı | Makedonische Phalanx | Phalange macédonienne | Falange macedonia | Falange macedônia | Falang Makedonia | 马其顿方阵 | マケドニア式ファランクス | 마케도니아 팔랑크스
macedon.i-arxelay | | Makedon Zadəgan Süvarisi (I Arxelay) | Macedonian Noble Horseman | Македонский знатный всадник | Makedon Soylu Süvarisi | Makedonischer Adelsreiter | Cavalier noble macédonien | Jinete noble macedonio | Cavaleiro nobre macedônio | Kavaleri bangsawan Makedonia | 马其顿贵族骑兵 | マケドニアの貴族騎兵 | 마케도니아 귀족 기병
macedon.iii-aminta | | Makedon Zadəgan Süvarisi (III Aminta) | Macedonian Noble Horseman | Македонский знатный всадник | Makedon Soylu Süvarisi | Makedonischer Adelsreiter | Cavalier noble macédonien | Jinete noble macedonio | Cavaleiro nobre macedônio | Kavaleri bangsawan Makedonia | 马其顿贵族骑兵 | マケドニアの貴族騎兵 | 마케도니아 귀족 기병
mughal.humayun | | Çağatay Atlı Oxçusu | Chagatai Horse Archer | Чагатайский конный лучник | Çağatay Atlı Okçusu | Tschagataischer Bogenreiter | Archer monté djaghataï | Arquero a caballo chagatai | Arqueiro a cavalo chagatai | Pemanah berkuda Chagatai | 察合台骑射手 | チャガタイの弓騎兵 | 차가타이 궁기병
mughal.sah-cahan | | Əhədi Süvarisi | Ahadi Horseman | Всадник ахади | Ahadi Süvarisi | Ahadi-Reiter | Cavalier ahadi | Jinete ahadi | Cavaleiro ahadi | Kavaleri Ahadi | 阿哈迪骑兵 | アハディー騎兵 | 아하디 기병
mughal.behadur-sah | | Mənsəbdar Atlısı (Bəhadur şah) | Mansabdar rider | Всадник-мансабдар | Mansabdar atlısı | Mansabdar-Reiter | Cavalier mansabdar | Jinete mansabdar | Cavaleiro mansabdar | Penunggang Mansabdar | 曼萨布达尔骑兵 | マンサブダール騎兵 | 만사브다르 기병
maratha.i-sahu | | Siləhdar Süvarisi | Shiledar Horseman | Всадник силедар | Siledar Süvarisi | Schiledar-Reiter | Cavalier shiledar | Jinete shiledar | Cavaleiro shiledar | Kavaleri Shiledar | 西勒达尔骑兵 | シレダール騎兵 | 실레다르 기병
maratha.balaji-visvanath | | Bargir Atlısı (Balaji Vişvanath) | Bargir rider | Всадник баргир | Bargir atlısı | Bargir-Reiter | Cavalier bargir | Jinete bargir | Cavaleiro bargir | Penunggang Bargir | 巴吉尔骑兵 | バルギール騎兵 | 바르기르 기병
france.sarlman | | Skara Süvarisi | Scara Horseman | Всадник скары | Skara Süvarisi | Scara-Reiter | Cavalier de la scara | Jinete de la scara | Cavaleiro da scara | Kavaleri Scara | 斯卡拉骑兵 | スカラ騎兵 | 스카라 기병
prussia.fridrix-vilhelm-i | | Potsdam Nəhəngləri | Potsdam Giants | Потсдамские великаны | Potsdam Devleri | Lange Kerls | Géants de Potsdam | Gigantes de Potsdam | Gigantes de Potsdam | Raksasa Potsdam | 波茨坦巨人团 | ポツダム巨人連隊 | 포츠담 거인 연대
russia.iii-ivan | | Moskva Pomestye Süvarisi | Muscovite Pomestie Horseman | Московский поместный всадник | Moskova Pomestye Süvarisi | Moskauer Pomestje-Reiter | Cavalier pomestié moscovite | Jinete pomestie moscovita | Cavaleiro pomestie moscovita | Kavaleri Pomestie Moskwa | 莫斯科封地骑兵 | モスクワの封地騎兵 | 모스크바 봉토 기병
russia.i-vladimir | | Kiyev Drujina Süvarisi | Kyiv Druzhina Horseman | Киевский конный дружинник | Kiev Drujina Süvarisi | Kiewer Druschina-Reiter | Cavalier de la droujina de Kiev | Jinete de la druzhina de Kiev | Cavaleiro da drujina de Kiev | Kavaleri Druzhina Kyiv | 基辅亲兵骑兵 | キエフの従士騎兵 | 키이우 드루지나 기병
japan.tokuqava-ieyasu | | Hatamoto Samurayı (Tokuqava İeyasu) | Hatamoto Samurai | Самурай-хатамото | Hatamoto Samurayı | Hatamoto-Samurai | Samouraï hatamoto | Samurái hatamoto | Samurai hatamoto | Samurai Hatamoto | 旗本武士 | 旗本武士 | 하타모토 사무라이
japan.tokuqava-iemitsu | | Hatamoto Samurayı | Hatamoto Samurai | Самурай-хатамото | Hatamoto Samurayı | Hatamoto-Samurai | Samouraï hatamoto | Samurái hatamoto | Samurai hatamoto | Samurai Hatamoto | 旗本武士 | 旗本武士 | 하타모토 사무라이
japan.date-masamune | | Date Tüfəngli Atlısı | Date Mounted Gunner | Конный стрелок Датэ | Date Tüfekli Atlısı | Berittener Schütze der Date | Mousquetaire à cheval des Date | Arcabucero a caballo Date | Arcabuzeiro montado Date | Penembak berkuda Date | 伊达骑马铁炮兵 | 伊達騎馬鉄砲隊 | 다테 기마 철포병
spain.izabella-i | | Santa Hermandad Piyadası | Santa Hermandad Infantry | Пехота Санта-Эрмандад | Santa Hermandad Piyadesi | Infanterie der Santa Hermandad | Infanterie de la Santa Hermandad | Infantería de la Santa Hermandad | Infantaria da Santa Hermandad | Infanteri Santa Hermandad | 圣兄弟会步兵 | サンタ・エルマンダー歩兵 | 산타 에르만다드 보병
england.v-henri | | İngilis Piyada Cəngavəri (V Henri) | English Foot Knight | Английский пеший рыцарь | İngiliz Yaya Şövalyesi | Englischer Fußritter | Chevalier anglais à pied | Caballero inglés a pie | Cavaleiro inglês a pé | Ksatria Inggris berjalan kaki | 英格兰步行骑士 | イングランド徒歩騎士 | 잉글랜드 도보 기사
england.etelstan | | Fyrd Qalxan Divarı (Etelstan) | Fyrd Shield Wall | Стена щитов фирда | Fyrd Kalkan Duvarı | Schildwall des Fyrd | Mur de boucliers du fyrd | Muro de escudos del fyrd | Muralha de escudos do fyrd | Tembok perisai Fyrd | 费尔德盾墙 | フィルドの盾の壁 | 퓌르드 방패벽
england.iii-ricard | | İngilis Bilmeni | English Billman | Английский билльмен | İngiliz Bilmeni | Englischer Billman | Billman anglais | Alabardero inglés de bill | Alabardeiro inglês de bill | Prajurit bill Inggris | 英格兰钩镰兵 | イングランドのビル兵 | 잉글랜드 빌병
akkoyunlu.qara-osman-oglu-eli-bey | | Türkmən Atlısı (Qara Osman oğlu Əli bəy) | Turkmen rider | Туркменский всадник | Türkmen atlısı | Turkmenischer Reiter | Cavalier turkmène | Jinete turcomano | Cavaleiro turcomano | Penunggang Turkmen | 土库曼骑兵 | トゥルクメン騎兵 | 투르크멘 기병
akkoyunlu.elvend-mirze | | Ağqoyunlu Atlı Oxçusu | Aq Qoyunlu Horse Archer | Конный лучник Ак-Коюнлу | Akkoyunlu Atlı Okçusu | Bogenreiter der Aq Qoyunlu | Archer monté aq qoyunlu | Arquero a caballo aq qoyunlu | Arqueiro a cavalo aq qoyunlu | Pemanah berkuda Aq Qoyunlu | 白羊骑射手 | 白羊朝の弓騎兵 | 백양 궁기병
akkoyunlu.murad-bey | | Ağqoyunlu Atlısı (Murad bəy) | Aq Qoyunlu rider | Всадник Ак-Коюнлу | Akkoyunlu atlısı | Aq-Qoyunlu-Reiter | Cavalier aq qoyunlu | Jinete aq qoyunlu | Cavaleiro aq qoyunlu | Penunggang Aq Qoyunlu | 白羊骑兵 | アク・コユンル騎兵 | 아크코윤루 기병
karakoyunlu.bayram-xoca | | Qaraqoyunlu Türkmən Atlısı | Qara Qoyunlu Turkmen Horseman | Туркменский всадник Кара-Коюнлу | Karakoyunlu Türkmen Atlısı | Turkmenenreiter der Qara Qoyunlu | Cavalier turkmène qara qoyunlu | Jinete turcomano qara qoyunlu | Cavaleiro turcomano qara qoyunlu | Kavaleri Turkmen Qara Qoyunlu | 黑羊土库曼骑兵 | 黒羊朝のトルクメン騎兵 | 흑양 투르크멘 기병
karakoyunlu.pirbudaq | | Türkmən Bəy Atlısı (Pirbudaq) | Turkmen bey rider | Туркменский бей | Türkmen bey atlısı | Turkmenischer Bey-Reiter | Cavalier de bey turkmène | Jinete del bey turcomano | Cavaleiro do bei turcomano | Penunggang bey Turkmen | 土库曼贝伊骑兵 | トゥルクメンのベイ騎兵 | 투르크멘 베이 기병
karakoyunlu.heseneli | | Qaraqoyunlu Atlı Oxçusu | Qara Qoyunlu Horse Archer | Конный лучник Кара-Коюнлу | Karakoyunlu Atlı Okçusu | Bogenreiter der Qara Qoyunlu | Archer monté qara qoyunlu | Arquero a caballo qara qoyunlu | Arqueiro a cavalo qara qoyunlu | Pemanah berkuda Qara Qoyunlu | 黑羊骑射手 | 黒羊朝の弓騎兵 | 흑양 궁기병
afshar.ibrahim-sah-efsar | | Əfşar Süvarisi | Afshar Horseman | Афшарский всадник | Afşar Süvarisi | Afscharen-Reiter | Cavalier afchar | Jinete afshar | Cavaleiro afshar | Kavaleri Afshar | 阿夫沙尔骑兵 | アフシャール騎兵 | 아프샤르 기병
ghaznavid.medud | | Qəznəli Qulam Süvarisi | Ghaznavid Ghulam Horseman | Газневидский конный гулям | Gazneli Gulam Süvarisi | Ghaznawidischer Ghulam-Reiter | Cavalier ghulam ghaznévide | Jinete gulam gaznávida | Cavaleiro ghulam gaznévida | Kavaleri Ghulam Ghaznawi | 伽色尼古拉姆骑兵 | ガズナ朝グラーム騎兵 | 가즈나 굴람 기병
ghaznavid.ibrahimi-qeznevi | | Qəznəli Saray Qulamı | Ghaznavid Palace Ghulam | Газневидский дворцовый гулям | Gazneli Saray Gulamı | Ghaznawidischer Palast-Ghulam | Ghulam du palais ghaznévide | Gulam de palacio gaznávida | Ghulam do palácio gaznévida | Ghulam istana Ghaznawi | 伽色尼宫廷古拉姆 | ガズナ朝宮廷グラーム | 가즈나 궁정 굴람
ghaznavid.behram-sah | | Qəznəli Qulam Süvarisi (Bəhram şah) | Ghaznavid Ghulam Horseman | Газневидский конный гулям | Gazneli Gulam Süvarisi | Ghaznawidischer Ghulam-Reiter | Cavalier ghulam ghaznévide | Jinete gulam gaznávida | Cavaleiro ghulam gaznévida | Kavaleri Ghulam Ghaznawi | 伽色尼古拉姆骑兵 | ガズナ朝グラーム騎兵 | 가즈나 굴람 기병
ghaznavid.alptekin | | Türk Qulam Süvarisi | Turkic Ghulam Horseman | Тюркский конный гулям | Türk Gulam Süvarisi | Türkischer Ghulam-Reiter | Cavalier ghulam turc | Jinete gulam turco | Cavaleiro ghulam turco | Kavaleri Ghulam Turk | 突厥古拉姆骑兵 | テュルクのグラーム騎兵 | 튀르크 굴람 기병
khazar.barcil | | Xəzər Ağır Süvarisi | Khazar Heavy Horseman | Хазарский тяжёлый всадник | Hazar Ağır Süvarisi | Schwerer Chasarenreiter | Cavalier lourd khazar | Jinete pesado jázaro | Cavaleiro pesado cazar | Kavaleri berat Khazar | 可萨重骑兵 | ハザール重騎兵 | 하자르 중기병
uyghur.qutluq-bilge-kul-xaqan | | Doqquz Oğuz Atlı Oxçusu | Toquz Oghuz Horse Archer | Конный лучник токуз-огузов | Dokuz Oğuz Atlı Okçusu | Bogenreiter der Toquz Oghuz | Archer monté des Toquz Oghuz | Arquero a caballo de los Toquz Oghuz | Arqueiro a cavalo dos Toquz Oghuz | Pemanah berkuda Toquz Oghuz | 九姓乌古斯骑射手 | トクズ・オグズの弓騎兵 | 토쿠즈 오구즈 궁기병
uyghur.moyun-cor | | Uyğur Süvarisi | Uyghur Horseman | Уйгурский всадник | Uygur Süvarisi | Uigurischer Reiter | Cavalier ouïghour | Jinete uigur | Cavaleiro uigur | Kavaleri Uighur | 回鹘骑兵 | ウイグル騎兵 | 위구르 기병
uyghur.idiqut-baurchuk | | İdiqut Uyğur Süvarisi | Idiqut Uyghur Horseman | Уйгурский всадник идыкута | İdikut Uygur Süvarisi | Uigurischer Reiter des Idiqut | Cavalier ouïghour de l'Idiqut | Jinete uigur del Idiqut | Cavaleiro uigur do Idiqut | Kavaleri Uighur Idiqut | 亦都护回鹘骑兵 | イディクートのウイグル騎兵 | 이디쿠트 위구르 기병
karakhanid.satuq-bugra-xan | | Yəğma Atlısı | Yaghma Horseman | Всадник ягма | Yağma Atlısı | Yaghma-Reiter | Cavalier yaghma | Jinete yagma | Cavaleiro yaghma | Kavaleri Yaghma | 样磨骑兵 | ヤグマ騎兵 | 야그마 기병
karakhanid.eli-arslan-xan | | Qaraxani Atlı Oxçusu (Əli Arslan xan) | Karakhanid Horse Archer | Караханидский конный лучник | Karahanlı Atlı Okçusu | Karachanidischer Bogenreiter | Archer monté karakhanide | Arquero a caballo karajánida | Arqueiro a cavalo caracânida | Pemanah berkuda Karakhaniyah | 喀喇汗骑射手 | カラハン朝の弓騎兵 | 카라한 궁기병
karakhanid.i-ibrahim-tamgac | | Qaraxani Qulam Süvarisi | Karakhanid Ghulam Horseman | Караханидский конный гулям | Karahanlı Gulam Süvarisi | Karachanidischer Ghulam-Reiter | Cavalier ghulam karakhanide | Jinete gulam karajánida | Cavaleiro ghulam caracânida | Kavaleri Ghulam Karakhaniyah | 喀喇汗古拉姆骑兵 | カラハン朝グラーム騎兵 | 카라한 굴람 기병
karakhanid.mahmud-bugra | | Çigil Atlısı | Chigil Horseman | Чигильский всадник | Çiğil Atlısı | Tschigil-Reiter | Cavalier tchigil | Jinete chigil | Cavaleiro chigil | Kavaleri Chigil | 奇吉尔骑兵 | チギル騎兵 | 치길 기병
karakhanid.semsulmulk-nesr | | Qaraxani Qulam Süvarisi (Şəmsülmülk Nəsr) | Karakhanid Ghulam Horseman | Караханидский конный гулям | Karahanlı Gulam Süvarisi | Karachanidischer Ghulam-Reiter | Cavalier ghulam karakhanide | Jinete gulam karajánida | Cavaleiro ghulam caracânida | Kavaleri Ghulam Karakhaniyah | 喀喇汗古拉姆骑兵 | カラハン朝グラーム騎兵 | 카라한 굴람 기병
khwarazm.ilarslan | | Xarəzm Qulam Süvarisi | Khwarazmian Ghulam Horseman | Хорезмский конный гулям | Harezm Gulam Süvarisi | Choresmischer Ghulam-Reiter | Cavalier ghulam khwarezmien | Jinete gulam corasmio | Cavaleiro ghulam corásmio | Kavaleri Ghulam Khwarazm | 花剌子模古拉姆骑兵 | ホラズムのグラーム騎兵 | 호라즘 굴람 기병
khwarazm.sultansah | | Türkmən Atlı Oxçusu (Sultanşah) | Turkmen Horse Archer | Туркменский конный лучник | Türkmen Atlı Okçusu | Turkmenischer Bogenreiter | Archer monté turkmène | Arquero a caballo turcomano | Arqueiro a cavalo turcomano | Pemanah berkuda Turkmen | 土库曼骑射手 | トルクメンの弓騎兵 | 투르크멘 궁기병
khwarazm.qutbeddin-mehemmed | | Xarəzm Saray Qulamı | Khwarazmian Palace Ghulam | Хорезмский дворцовый гулям | Harezm Saray Gulamı | Choresmischer Palast-Ghulam | Ghulam du palais khwarezmien | Gulam de palacio corasmio | Ghulam do palácio corásmio | Ghulam istana Khwarazm | 花剌子模宫廷古拉姆 | ホラズム宮廷グラーム | 호라즘 궁정 굴람
mamluk.aybek | | Müizziyyə Məmlükü | Mu'izziyya Mamluk | Мамлюк-муиззия | Muizziye Memlükü | Mu'izziyya-Mamluk | Mamelouk mu'izzi | Mameluco mu'izzí | Mameluco mu'izzi | Mamluk Mu'izziyya | 穆仪齐马穆鲁克 | ムイッズィーヤ・マムルーク | 무이지야 맘루크
hephthalite.khingila | | Eftalit Atlı Oxçusu (Khingila) | Hephthalite Horse Archer | Эфталитский конный лучник | Eftalit Atlı Okçusu | Hephthalitischer Bogenreiter | Archer monté hephtalite | Arquero a caballo heftalita | Arqueiro a cavalo heftalita | Pemanah berkuda Heftalit | 嚈哒骑射手 | エフタルの弓騎兵 | 에프탈 궁기병
hephthalite.lakhana | | Eftalit Ağır Atlısı (Lakhana) | Hephthalite Heavy Horseman | Эфталитский тяжёлый всадник | Eftalit Ağır Atlısı | Schwerer Hephthalitenreiter | Cavalier lourd hephtalite | Jinete pesado heftalita | Cavaleiro pesado heftalita | Kavaleri berat Heftalit | 嚈哒重骑兵 | エフタル重騎兵 | 에프탈 중기병
eldiguzid.semseddin-eldeniz | | Atabəy Qulam Süvarisi | Atabeg Ghulam Horseman | Конный гулям атабеков | Atabey Gulam Süvarisi | Ghulam-Reiter des Atabegs | Cavalier ghulam de l'atabeg | Jinete gulam del atabeg | Cavaleiro ghulam do atabegue | Kavaleri Ghulam Atabeg | 阿塔贝格古拉姆骑兵 | アタベクのグラーム騎兵 | 아타베그 굴람 기병
eldiguzid.nusreteddin-ebu-bekr | | Atabəy Saray Qulamı | Atabeg Palace Ghulam | Дворцовый гулям атабеков | Atabey Saray Gulamı | Palast-Ghulam des Atabegs | Ghulam du palais de l'atabeg | Gulam de palacio del atabeg | Ghulam do palácio do atabegue | Ghulam istana Atabeg | 阿塔贝格宫廷古拉姆 | アタベク宮廷グラーム | 아타베그 궁정 굴람
eldiguzid.muzaffereddin-ozbek | | Atabəy Ağır Süvarisi | Atabeg Heavy Horseman | Тяжёлый всадник атабеков | Atabey Ağır Süvarisi | Schwerer Reiter des Atabegs | Cavalier lourd de l'atabeg | Jinete pesado del atabeg | Cavaleiro pesado do atabegue | Kavaleri berat Atabeg | 阿塔贝格重骑兵 | アタベクの重騎兵 | 아타베그 중기병
egypt.xufu | | Misir Qalxanlı Nizəçisi | Egyptian Shield Spearman | Египетский копейщик со щитом | Mısır Kalkanlı Mızrakçısı | Ägyptischer Speerträger mit Schild | Lancier égyptien au bouclier | Lancero egipcio con escudo | Lanceiro egípcio com escudo | Prajurit tombak berperisai Mesir | 埃及持盾矛兵 | エジプトの盾槍兵 | 이집트 방패 창병
egypt.menkaure | | Misir Oxçusu | Egyptian Archer | Египетский лучник | Mısır Okçusu | Ägyptischer Bogenschütze | Archer égyptien | Arquero egipcio | Arqueiro egípcio | Pemanah Mesir | 埃及弓箭手 | エジプトの弓兵 | 이집트 궁수
egypt.coser | | Misir Nizəçisi | Egyptian Spearman | Египетский копейщик | Mısır Mızrakçısı | Ägyptischer Speerträger | Lancier égyptien | Lancero egipcio | Lanceiro egípcio | Prajurit tombak Mesir | 埃及矛兵 | エジプトの槍兵 | 이집트 창병
egypt.tutanxamon | | Firon Arabası (Tutanxamon) | Pharaoh's chariot | Колесница фараона | Firavun arabası | Streitwagen des Pharaos | Char du pharaon | Carro del faraón | Carro do faraó | Kereta perang Firaun | 法老战车 | ファラオの戦車 | 파라오의 전차
egypt.akhenaton | | Medjay (Akhenaton) | Medjay | Меджаи | Medjay | Medjay | Medjay | Medjay | Medjay | Medjay | 麦杰 | メジャイ | 메자이
egypt.vii-kleopatra | | Qalatiya Qvardiyası | Galatian Guard | Галатская гвардия | Galat Muhafızı | Galatische Garde | Garde galate | Guardia gálata | Guarda gálata | Pengawal Galatia | 加拉太卫队 | ガラティア人近衛 | 갈라티아 근위대
poland.kazimir-iii-boyuk | | Polşa Cəngavəri (Kazimir III Böyük) | Polish Knight | Польский рыцарь | Leh Şövalyesi | Polnischer Ritter | Chevalier polonais | Caballero polaco | Cavaleiro polonês | Ksatria Polandia | 波兰骑士 | ポーランド騎士 | 폴란드 기사
lithuania.algirdas | | Litva Boyar Süvarisi | Lithuanian Boyar Horseman | Литовский боярский всадник | Litvanya Boyar Süvarisi | Litauischer Bojarenreiter | Cavalier boyard lituanien | Jinete boyardo lituano | Cavaleiro boiardo lituano | Kavaleri Boyar Lituania | 立陶宛波雅尔骑兵 | リトアニアのボヤール騎兵 | 리투아니아 보야르 기병
lithuania.kestutis | | Litva Boyar Süvarisi (Kęstutis) | Lithuanian Boyar Horseman | Литовский боярский всадник | Litvanya Boyar Süvarisi | Litauischer Bojarenreiter | Cavalier boyard lituanien | Jinete boyardo lituano | Cavaleiro boiardo lituano | Kavaleri Boyar Lituania | 立陶宛波雅尔骑兵 | リトアニアのボヤール騎兵 | 리투아니아 보야르 기병
hungary.bela-iv | | Kuman Atlı Oxçusu | Cuman Horse Archer | Половецкий конный лучник | Kuman Atlı Okçusu | Kumanischer Bogenreiter | Archer monté couman | Arquero a caballo cumano | Arqueiro a cavalo cumano | Pemanah berkuda Kuman | 库曼骑射手 | クマンの弓騎兵 | 쿠만 궁기병
hungary.ziqmund | | Macar Banderium Cəngavəri | Hungarian Banderium Knight | Венгерский рыцарь бандерии | Macar Banderium Şövalyesi | Ungarischer Banderium-Ritter | Chevalier hongrois du banderium | Caballero húngaro del banderium | Cavaleiro húngaro do banderium | Ksatria Banderium Hongaria | 匈牙利旗队骑士 | ハンガリーのバンデリウム騎士 | 헝가리 반데리움 기사
ayyubid.el-efzel | | Əyyubi Həlqə Atlısı | Ayyubid Halqa Horseman | Айюбидский всадник халка | Eyyubi Halka Atlısı | Ayyubidischer Halqa-Reiter | Cavalier de la halqa ayyoubide | Jinete halqa ayubí | Cavaleiro halqa aiúbida | Kavaleri Halqa Ayyubiyah | 阿尤布哈勒卡骑兵 | アイユーブ朝ハルカ騎兵 | 아이유브 할카 기병
ayyubid.es-salih-eyyub | | Salihiyyə Məmlükü | Salihiyya Mamluk | Мамлюк-салихия | Salihiye Memlükü | Salihiyya-Mamluk | Mamelouk salihi | Mameluco salihí | Mameluco salihi | Mamluk Salihiyya | 萨利希马穆鲁克 | サーリヒーヤ・マムルーク | 살리히야 맘루크
byzantium.viii-mixail-paleoloq | | Allagion Atlısı | Allagion Horseman | Всадник аллагиона | Allagion Atlısı | Allagion-Reiter | Cavalier de l'allagion | Jinete del allagion | Cavaleiro do allagion | Kavaleri Allagion | 阿拉吉翁骑兵 | アラギオン騎兵 | 알라기온 기병
byzantium.ii-nikifor-foka | | Katafrakt | Cataphract | Катафракт | Katafrakt | Kataphrakt | Cataphracte | Catafracto | Catafracto | Katafrak | 具装骑兵 | カタフラクト | 카타프락트
sassanid.ii-sapur | | Puştiqban Qvardiyası | Pushtigban Guard | Гвардия пуштигбан | Puştigban Muhafızı | Puschtigban-Garde | Garde pushtigban | Guardia pushtigban | Guarda pushtigban | Pengawal Pushtigban | 普什提格班卫队 | プシュティグバーン近衛 | 푸슈티그반 근위대
sassanid.ii-yezdegird | | Asvaran Süvarisi | Aswaran Horseman | Всадник асваран | Asvaran Süvarisi | Aswaran-Reiter | Cavalier asvaran | Jinete asvaran | Cavaleiro asvaran | Kavaleri Aswaran | 阿斯瓦兰骑兵 | アスワーラーン騎兵 | 아스와란 기병
sassanid.ii-xosrov-perviz | | Deyləm Piyadası | Daylamite Infantry | Дейлемитская пехота | Deylem Piyadesi | Dailamitische Infanterie | Infanterie daylamite | Infantería dailamita | Infantaria dailamita | Infanteri Dailam | 德莱木步兵 | ダイラム歩兵 | 다일람 보병
babylon.belsassar | | Babil Saray Qvardiyası | Babylonian Palace Guard | Вавилонская дворцовая гвардия | Babil Saray Muhafızı | Babylonische Palastwache | Garde du palais babylonien | Guardia de palacio babilónica | Guarda do palácio babilônico | Pengawal istana Babilonia | 巴比伦宫廷卫队 | バビロニアの宮廷衛兵 | 바빌로니아 궁정 근위대
assyria.i-tiqlatpalasar | | Assur Arabası (I Tiqlatpalasar) | Assyrian chariot | Колесница Ассирии | Asur arabası | Assyrischer Streitwagen | Char assyrien | Carro asirio | Carro de guerra assírio | Kereta perang Asiria | 亚述战车 | アッシリアの戦車 | 아시리아 전차
hittite.i-suppiluliuma | | Meşedi | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
hittite.i-mursili | | Meşedi (I Murşili) | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
hittite.i-hattusili | | Meşedi (I Hattusili) | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
hittite.tudhaliya-i | | Meşedi (Tudhaliya I) | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
hittite.telipinu | | Meşedi (Telipinu) | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
hittite.ii-suppiluliuma | | Meşedi (II Şuppiluliuma) | Meshedi Guard | Страж-мешеди | Meşedi | Meschedi-Leibwächter | Garde meshedi | Guardia meshedi | Guarda meshedi | Pengawal Meshedi | 梅舍迪卫士 | メシェディ近衛 | 메셰디 근위병
austria.i-ferdinand | | Landsknext (I Ferdinand) | Landsknecht | Ландскнехт | Landsknecht | Landsknecht | Lansquenet | Lansquenete | Lansquenete | Landsknecht | 国土佣仆 | ランツクネヒト | 란츠크네히트
austria.ii-leopold | | Qrenadir (II Leopold) | Grenadier | Гренадер | Grenadiyer | Grenadier | Grenadier | Granadero | Granadeiro | Grenadier | 掷弹兵 | 擲弾兵 | 척탄병
sweden.xiv-karl-yohan | | İsveç Yageri | Swedish Jäger | Шведский егерь | İsveç Avcı Eri | Schwedischer Jäger | Chasseur suédois | Cazador sueco | Caçador sueco | Jäger Swedia | 瑞典猎兵 | スウェーデン猟兵 | 스웨덴 예거
portugal.i-sebastiao | | Portuqal Terço Piyadası | Portuguese Terço Infantry | Португальская пехота терсио | Portekiz Terço Piyadesi | Portugiesische Terço-Infanterie | Infanterie du terço portugais | Infantería de tercio portuguesa | Infantaria de terço portuguesa | Infanteri Terço Portugal | 葡萄牙方阵步兵 | ポルトガルのテルソ歩兵 | 포르투갈 테르수 보병
portugal.i-pedro | | Portuqal Arbaletçisi (I Pedro) | Portuguese Crossbowman | Португальский арбалетчик | Portekiz Arbaletçisi | Portugiesischer Armbrustschütze | Arbalétrier portugais | Ballestero portugués | Besteiro português | Prajurit busur silang Portugal | 葡萄牙弩手 | ポルトガル弩兵 | 포르투갈 석궁병
portugal.i-mariya | | Portuqal Qrenadiri | Portuguese Grenadier | Португальский гренадер | Portekiz Grenadieri | Portugiesischer Grenadier | Grenadier portugais | Granadero portugués | Granadeiro português | Grenadir Portugal | 葡萄牙掷弹兵 | ポルトガルの擲弾兵 | 포르투갈 척탄병
netherlands.oranjli-moris | | Moris Xətt Piyadası | Maurice's Line Infantry | Линейная пехота Морица | Maurits Hat Piyadesi | Linieninfanterie des Moritz | Infanterie de ligne de Maurice | Infantería de línea de Mauricio | Infantaria de linha de Maurício | Infanteri baris Maurits | 莫里斯线列步兵 | マウリッツの戦列歩兵 | 마우리츠 전열보병
georgia.i-vaqtanq-qorqasali | | İberiya Ağır Atlısı | Iberian Heavy Horseman | Иберийский тяжёлый всадник | İberya Ağır Atlısı | Schwerer iberischer Reiter | Cavalier lourd ibère | Jinete pesado de la Iberia caucásica | Cavaleiro pesado da Ibéria caucasiana | Kavaleri berat Iberia Kaukasus | 高加索伊比利亚重骑兵 | カフカス・イベリアの重騎兵 | 캅카스 이베리아 중기병
georgia.ii-irakli | | Gürcü Tüfəngçisi | Georgian Musketeer | Грузинский стрелок | Gürcü Tüfekçisi | Georgischer Musketier | Mousquetaire géorgien | Mosquetero georgiano | Mosqueteiro georgiano | Musketir Georgia | 格鲁吉亚火枪兵 | グルジアの銃兵 | 조지아 총병
georgia.i-teymuraz | | Kaxeti Atlısı | Kakhetian Horseman | Кахетинский всадник | Kaheti Atlısı | Kachetischer Reiter | Cavalier de Kakhétie | Jinete de Kajetia | Cavaleiro da Caquécia | Kavaleri Kakheti | 卡赫季骑兵 | カヘティ騎兵 | 카헤티 기병
zulu.senzangakona | | Amabutho Döyüşçüsü | Amabutho Warrior | Воин амабуто | Amabutho Savaşçısı | Amabutho-Krieger | Guerrier amabutho | Guerrero amabutho | Guerreiro amabutho | Pejuang Amabutho | 阿马布托战士 | アマブト戦士 | 아마부토 전사
mali.sakura | | Farari Süvarisi | Farari Horseman | Всадник фарари | Farari Süvarisi | Farari-Reiter | Cavalier farari | Jinete farari | Cavaleiro farari | Kavaleri Farari | 法拉里骑兵 | ファラリ騎兵 | 파라리 기병
inca.viracocha | | İnka Qalxanlı Nizəçisi | Inca Shield Spearman | Инкский копейщик со щитом | İnka Kalkanlı Mızrakçısı | Inka-Speerträger mit Schild | Lancier inca au bouclier | Lancero inca con escudo | Lanceiro inca com escudo | Prajurit tombak berperisai Inka | 印加持盾矛兵 | インカの盾槍兵 | 잉카 방패 창병
inca.atahualpa | | Huaraca Sapandçısı (Atahualpa) | Huaraca slinger | Пращник-уарака | Huaraca sapancısı | Huaraca-Schleuderer | Frondeur huaraca | Hondero huaraca | Fundibulário huaraca | Pengumban Huaraca | 瓦拉卡投石兵 | ワラカ投石兵 | 와라카 투석병
inca.manko-kapak | | Huaraca Sapandçısı (Manko Kapak) | Huaraca slinger | Пращник-уарака | Huaraca sapancısı | Huaraca-Schleuderer | Frondeur huaraca | Hondero huaraca | Fundibulário huaraca | Pengumban Huaraca | 瓦拉卡投石兵 | ワラカ投石兵 | 와라카 투석병
aztec.acamapichtli | | Atlatl Atıcısı | Atlatl Thrower | Метатель атлатля | Atlatl Atıcısı | Atlatl-Werfer | Lanceur à l'atlatl | Lanzador de atlatl | Lançador de atlatl | Pelempar atlatl | 阿特拉特尔投矛兵 | アトラトル投槍兵 | 아틀라틀 투창병
sparta.iv-agis | | Spartalı Hoplit (IV Agis) | Spartan hoplite | Спартанский гоплит | Spartalı hoplit | Spartanischer Hoplit | Hoplite spartiate | Hoplita espartano | Hoplita espartano | Hoplit Sparta | 斯巴达重装步兵 | スパルタの重装歩兵 | 스파르타 호플리테스
vikings.harald-hardrada | | Hirdman | Hirdman | Хирдман | Hirdman | Hirdmann | Hirdman | Hirdman | Hirdman | Hirdman | 王室亲兵 | ヒルドの戦士 | 히르드 전사
vikings.sumuksuz-ivar | | Qalxan Divarı Döyüşçüsü | Shield Wall Warrior | Воин стены щитов | Kalkan Duvarı Savaşçısı | Schildwall-Krieger | Guerrier du mur de boucliers | Guerrero del muro de escudos | Guerreiro da muralha de escudos | Pejuang tembok perisai | 盾墙战士 | 盾の壁の戦士 | 방패벽 전사
saka.tomris | | Massaget Zirehli Atlısı | Massagetan Armoured Horseman | Латный всадник массагетов | Massaget Zırhlı Atlısı | Gepanzerter Massageten-Reiter | Cavalier cuirassé massagète | Jinete acorazado masageta | Cavaleiro couraçado masságeta | Kavaleri zirah Massagetae | 马萨格泰甲骑 | マッサゲタイの重装騎兵 | 마사게타이 철갑 기병
saka.zarina | | Saka Atlı Oxçusu | Saka Horse Archer | Сакский конный лучник | Saka Atlı Okçusu | Sakischer Bogenreiter | Archer monté saka | Arquero a caballo saka | Arqueiro a cavalo saka | Pemanah berkuda Saka | 塞种骑射手 | サカの弓騎兵 | 사카 궁기병
jerusalem.brienli-ioann | | Səlibçi Cəngavəri | Crusader Knight | Рыцарь-крестоносец | Haçlı Şövalyesi | Kreuzritter | Chevalier croisé | Caballero cruzado | Cavaleiro cruzado | Ksatria Salib | 十字军骑士 | 十字軍騎士 | 십자군 기사
'''
# the painting of a ruler's own soldier: one made earlier for his state (its kind), or the one of another ruler whose men
# dressed alike (royal_*); a ruler with a painting of his own (art/soldiers/royal_<ruler>.webp) needs no line here
_S = """
greathuns_mete_xan whistlingArcher|ottoman_qanuni_sultan_suleyman sipahi|ottoman_yavuz_sultan_selim janissary|safavid_sah_ismayil qizilbash
safavid_sah_abbas qorchu|safavid_sah_tehmasib tufangchi|seljuk_alp_arslan malazgirdArcher|seljuk_meliksah ghulam|seljuk_togrul_bey turkmenRaider
timurid_emir_teymur elephant|timurid_xelil_sultan fireCamel|mughal_ekber elephant|mughal_ovrengzib barqandaz|mughal_cehangir mansabdarCav
mongols_xubilay baatur|mongols_ogedey mingghan|gokturk_bilge_xaqan boru|gokturk_mugan_xaqan tarkhanArcher
greathuns_panu hunArmored|europeanhuns_uldin lassoRider|europeanhuns_rua lassoRider|afshar_adil_sah jazayerchi|sparta_i_leonid spartan
sparta_i_kleomen skirit|vikings_boyuk_knud huskarl
europeanhuns_karaton royal_europeanhuns_attila|mongols_mongke royal_mongols_cingiz_xan|mongols_tolu royal_mongols_cingiz_xan
persia_ii_dara royal_persia_ii_kir|egypt_i_ahmose royal_egypt_ii_ramses|egypt_i_tutmos royal_egypt_ii_ramses
ayyubid_ez_zahir_qazi royal_ayyubid_selaheddin|ayyubid_el_esref_musa royal_ayyubid_selaheddin|ayyubid_el_adil royal_ayyubid_selaheddin
macedon_i_demetri_poliorket royal_macedon_boyuk_isgender|macedon_i_antiqon_birgoz royal_macedon_ii_filipp
rome_vespasian royal_rome_avqust|rome_kaliqula royal_rome_avqust|poland_iii_ziqmund_vaza royal_poland_iii_yan_sobieski
poland_ii_avqust_guclu royal_poland_iii_yan_sobieski|sassanid_v_behram_gur royal_sassanid_i_xosrov_enusirevan
aztec_aksayakatl royal_aztec_ahuitsotl|aztec_uitsiliuitl royal_aztec_ahuitsotl|russia_i_yelizaveta royal_russia_i_pyotr
gokturk_bumin_xaqan boru|gokturk_qutluq_ilteris boru|gokturk_taspar_xaqan boru|greathuns_guclu hunArmored|greathuns_ixsil hunArmored
ottoman_fatih_sultan_mehmed janissary|ottoman_yildirim_beyazid sipahi|safavid_sam_mirze qizilbash|safavid_sultan_huseyn tufangchi
seljuk_i_rukneddin ghulam|seljuk_i_mehemmed_teper ghulam|seljuk_sultan_sencer ghulam|seljuk_i_qilinc_arslan turkmenRaider
mughal_behadur_sah mansabdarCav|sparta_iv_agis spartan|vikings_harald_hardrada huskarl|vikings_sumuksuz_ivar huskarl
egypt_tutanxamon royal_egypt_ii_ramses|bulgar_i_simeon royal_bulgar_krum|bulgar_omurtag royal_bulgar_krum
england_v_henri royal_england_i_ricard_sirurek|mamluk_aybek royal_mamluk_sultan_baybars|ayyubid_es_salih_eyyub royal_ayyubid_selaheddin
macedon_kassandr royal_macedon_ii_filipp|prussia_fridrix_vilhelm_i royal_prussia_boyuk_fridrix|persia_artakserks_i royal_persia_ii_kir
byzantium_ii_nikifor_foka royal_byzantium_i_yustinian
japan_tokuqava_ieyasu samurai_warrior|japan_tokuqava_iemitsu samurai_warrior
"""
ROYAL = {'royal_' + a: b for a, b in (x.split() for l in _S.strip().splitlines() for x in l.split('|'))}

RENAME, TEXTS = {}, {}
for _l in _R.strip().splitlines():
    _p = [x.strip() for x in _l.split('|')]
    assert len(_p) == 14, (len(_p), _l)
    RENAME[_p[0]] = {'name': _p[2], 'look': _p[1]}
    TEXTS[_p[0]] = dict(zip(LANGS, _p[3:]))
# rulers whose catalogue name did not say which man he is (the id stays: owners and pictures hang on it)
RULER_NAMES = {
    'seljuk.i-rukneddin': 'Rüknəddin II Süleymanşah', 'china.ven-di': 'Sui Ven-di',
    'karakhanid.tamgac-bugra-xan': 'Həsən Buğra xan',   # 1075-1103; İbrahim Tamğaç is another ruler of the list
    # men who never ruled, or a rank taken for a name: a ruler of the same state in their place (24 Dec 2026)
    'safavid.sam-mirze': 'II Süleyman', 'khazar.barcil': 'II Harun', 'avar.yuqrus': 'Teodor', 'mali.abu-bakr-ii': 'Məhəmməd ibn Qu',
}
# a common word that named a thing instead of the man, or two things at once: units.json "names"
COMMON = {'catapult': W['catapult'], 'shieldArchers': dict(zip(['az'] + LANGS, ['Qalxanlı oxçu', 'Shielded archer', 'Лучник со щитоносцем', 'Kalkanlı okçu', 'Schildgedeckter Bogenschütze', 'Archer à pavois', 'Arquero con escudero', 'Arqueiro com escudeiro', 'Pemanah berperisai', '盾护弓手', '大盾の弓兵', '방패 궁수']))}
COMMON['fireLance'] = dict(zip(['az'] + LANGS, ['Od nizəçisi', 'Fire lancer', 'Копейщик с огненным копьём', 'Ateş mızrakçısı', 'Feuerlanzenträger', 'Lancier de feu', 'Lancero de fuego', 'Lanceiro de fogo', 'Prajurit tombak api', '火枪长矛兵', '火槍兵', '화창병']))


def main():
    import importlib.util
    spec = importlib.util.spec_from_file_location('art', ROOT / 'scripts/make-soldier-art.py')
    art = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(art)
    d = json.loads(art.DATA.read_text())
    d.pop('names', None)
    d.pop('royal', None)
    d.pop('wear', None)
    out = {}
    for k, v in d.items():
        out[k] = v
        if k == 'fleets':
            out['names'] = {s: {t: W[w] for t, w in m.items()} for s, m in SHOWN.items()}
            out['names'] |= {rid: {t: RULER[w] for t, w in m.items()} for rid, m in OWN.items()}
            out['wear'] = {rid: {t: WEAR[w] for t, w in m.items() if w in WEAR} for rid, m in OWN.items() if set(m.values()) & set(WEAR)}
            out['royal'] = ROYAL
    art.write(out)
    known = json.loads((ROOT / 'shared/roster.json').read_text())['rulers']
    lost = set(ROYAL) - {r['unitType'] for r in known}
    assert not lost, lost
    p = ROOT / 'shared/units.json'
    u = json.loads(p.read_text())
    for t, w in COMMON.items():
        u['names'][t] = w['az']
    p.write_text(json.dumps(u, ensure_ascii=False, indent=2) + '\n')
    import re
    for lang in LANGS:
        p = ROOT / f'shared/i18n/{lang}.json'
        raw = p.read_text()
        j = json.loads(raw)
        t = j['data']['units']
        for w in COMMON:
            t[w] = COMMON[w][lang]
        for rid, x in TEXTS.items():
            t['royal_' + re.sub(r'[^a-z0-9]+', '_', rid.lower())] = x[lang]
        style = {'indent': 1} if raw.startswith('{\n "') else {'indent': 2} if raw.startswith('{\n  "') else {'separators': (',', ':')} if '":"' in raw[:400] else {}
        p.write_text(json.dumps(j, ensure_ascii=False, **style) + ('\n' if raw.endswith('\n') else ''))


if __name__ == '__main__':
    main()
