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
    'aztec': {'rider': 'runner', 'horseArcher': 'runnerJavelin', 'catapult': 'slinger'},
    'inca': {'rider': 'runner', 'horseArcher': 'bola', 'catapult': 'slinger'},
    'zulu': {'archer': 'javelin', 'rider': 'runner', 'horseArcher': 'runnerJavelin', 'catapult': 'fireSpear'},
    'mali': {'catapult': 'fireArcher'},
    'afshar': {'catapult': 'cannon'}, 'mughal': {'catapult': 'cannon'}, 'safavid': {'catapult': 'cannon'}, 'sparta': {'catapult': 'ballista'},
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
russia.i-vladimir | archer | Kiyev Oxçusu | Kyiv Archer | Киевский лучник | Kiev Okçusu | Kiewer Bogenschütze | Archer de Kiev | Arquero de Kiev | Arqueiro de Kiev | Pemanah Kiev | 基辅弓箭手 | キエフの弓兵 | 키이우 궁수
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
england.etelstan | archer | Anqlosakson Oxçusu | Anglo-Saxon Archer | Англосаксонский лучник | Anglosakson Okçusu | Angelsächsischer Bogenschütze | Archer anglo-saxon | Arquero anglosajón | Arqueiro anglo-saxão | Pemanah Anglo-Saxon | 盎格鲁-撒克逊弓箭手 | アングロサクソン弓兵 | 앵글로색슨 궁수
england.ii-henri | archer | İngilis Arbaletçisi | English Crossbowman | Английский арбалетчик | İngiliz Arbaletçisi | Englischer Armbrustschütze | Arbalétrier anglais | Ballestero inglés | Besteiro inglês | Prajurit busur silang Inggris | 英格兰弩手 | イングランド弩兵 | 잉글랜드 석궁병
england.i-ricard-sirurek | warrior | İngilis Piyada Cəngavəri | English Foot Knight | Английский пеший рыцарь | İngiliz Yaya Şövalyesi | Englischer Fußritter | Chevalier anglais à pied | Caballero inglés a pie | Cavaleiro inglês a pé | Ksatria Inggris berjalan kaki | 英格兰步行骑士 | イングランド徒歩騎士 | 잉글랜드 도보 기사
england.torpaqsiz-con | warrior | İngilis Piyada Cəngavəri (Torpaqsız Con) | English Foot Knight | Английский пеший рыцарь | İngiliz Yaya Şövalyesi | Englischer Fußritter | Chevalier anglais à pied | Caballero inglés a pie | Cavaleiro inglês a pé | Ksatria Inggris berjalan kaki | 英格兰步行骑士 | イングランド徒歩騎士 | 잉글랜드 도보 기사
england.iii-ricard | archer | York Oxçusu | York Archer | Йоркский лучник | York Okçusu | Yorker Bogenschütze | Archer d'York | Arquero de York | Arqueiro de York | Pemanah York | 约克弓箭手 | ヨークの弓兵 | 요크 궁수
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
egypt.xufu | | Giza Qoruyucusu | Giza Guard | Страж Гизы | Giza Muhafızı | Wächter von Gizeh | Garde de Gizeh | Guardia de Guiza | Guarda de Gizé | Penjaga Giza | 吉萨卫士 | ギザの衛兵 | 기자 수호병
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
'''
# the painting of a ruler's own soldier: one made earlier for his state (its kind), or the one of another ruler whose men
# dressed alike (royal_*); a ruler with a painting of his own (art/soldiers/royal_<ruler>.webp) needs no line here
_S = """
greathuns_mete_xan whistlingArcher|ottoman_qanuni_sultan_suleyman sipahi|ottoman_yavuz_sultan_selim janissary|safavid_sah_ismayil qizilbash
safavid_sah_abbas qorchu|safavid_sah_tehmasib tufangchi|seljuk_alp_arslan malazgirdArcher|seljuk_meliksah ghulam|seljuk_togrul_bey turkmenRaider
timurid_emir_teymur elephant|timurid_xelil_sultan fireCamel|mughal_ekber elephant|mughal_ovrengzib barqandaz|mughal_cehangir mansabdarCav
mongols_xubilay baatur|mongols_ogedey mingghan|gokturk_bilge_xaqan boru|gokturk_bumin_xaqan ironFoot|gokturk_mugan_xaqan tarkhanArcher
greathuns_panu hunArmored|europeanhuns_uldin lassoRider|europeanhuns_rua lassoRider|afshar_adil_sah jazayerchi|sparta_i_leonid spartan
sparta_i_kleomen skirit|vikings_boyuk_knud huskarl|vikings_harald_hardrada berserker|vikings_sumuksuz_ivar ulfhednar
europeanhuns_karaton royal_europeanhuns_attila|mongols_mongke royal_mongols_cingiz_xan|mongols_tolu royal_mongols_cingiz_xan
persia_ii_dara royal_persia_ii_kir|egypt_i_ahmose royal_egypt_ii_ramses|egypt_i_tutmos royal_egypt_ii_ramses
ayyubid_ez_zahir_qazi royal_ayyubid_selaheddin|ayyubid_el_esref_musa royal_ayyubid_selaheddin|ayyubid_el_adil royal_ayyubid_selaheddin
macedon_i_demetri_poliorket royal_macedon_boyuk_isgender|macedon_i_antiqon_birgoz royal_macedon_ii_filipp|macedon_iii_aminta royal_macedon_ii_filipp
rome_vespasian royal_rome_avqust|rome_kaliqula royal_rome_avqust|poland_iii_ziqmund_vaza royal_poland_iii_yan_sobieski
poland_ii_avqust_guclu royal_poland_iii_yan_sobieski|sassanid_v_behram_gur royal_sassanid_i_xosrov_enusirevan
aztec_aksayakatl royal_aztec_ahuitsotl|aztec_uitsiliuitl royal_aztec_ahuitsotl|russia_i_yelizaveta royal_russia_i_pyotr
"""
ROYAL = {'royal_' + a: b for a, b in (x.split() for l in _S.strip().splitlines() for x in l.split('|'))}

RENAME, TEXTS = {}, {}
for _l in _R.strip().splitlines():
    _p = [x.strip() for x in _l.split('|')]
    assert len(_p) == 14, (len(_p), _l)
    RENAME[_p[0]] = {'name': _p[2], 'look': _p[1]}
    TEXTS[_p[0]] = dict(zip(LANGS, _p[3:]))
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
    out = {}
    for k, v in d.items():
        out[k] = v
        if k == 'fleets':
            out['names'] = {s: {t: W[w] for t, w in m.items()} for s, m in SHOWN.items()}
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
