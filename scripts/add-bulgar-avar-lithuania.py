#!/usr/bin/env python3
"""Massagetlər çıxır (tarixən Saka qoludur, Sakalar qalır), yerinə üç tarixi Avropa dövləti gəlir:
Tuna Bulqar xanlığı, Avar xaqanlığı, Litva Böyük Knyazlığı (12 dekabr 2026).

  python3 scripts/add-bulgar-avar-lithuania.py && python3 scripts/armies-data.py && npx tsx scripts/sync-shared.ts

Tomris oyunda qalır: Madiyin yerinə Sakaların 2-ci hökmdarıdır (portreti massagetae_*-dən saka_1-ə keçir).
Safe to run again. Orduları (army, unitNames, yeni əsgərlər) scripts/armies-data.py yazır.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), '..')


def load(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def save(p, d, indent=2):
    with open(os.path.join(ROOT, p), 'w', encoding='utf-8') as f:
        json.dump(d, f, ensure_ascii=False, indent=indent)
        f.write('\n')


CIVS = {
    'bulgar': {
        'id': 'bulgar', 'group': 'turk', 'name': 'Tuna Bulqar Xanlığı', 'short': 'Bulqarlar', 'color': '#a04000',
        'king': 'Krum', 'title': 'Xan', 'startTech': 'horsemanship', 'style': 'military',
        'uniqueTechs': {'walls': 'hillForts', 'armor': 'decimalArmy'},
        'units': {'rider': {'hp': 11, 'attack': 3}, 'ship': {'hp': 8}},
        'shipName': 'Tuna qayığı',
        'strengths': ['Atlılar güclü (can 11, hücum 3)', 'Krumun zərbəsi: hökmdarlara qarşı +2 hücum', 'Kəndlərdən +3 qızıl'],
        'weakness': 'Zəif donanma',
        'kingHunter': True, 'villageReward': 3,
        'cityNames': ['Pliska', 'Preslav', 'Madara', 'Drastar', 'Varna', 'Serdika', 'Develt', 'Mesembriya'],
        'levels': [
            {'level': 1, 'title': 'Tunaya gəliş', 'hero': 'Asparux', 'text': 'Bizansı Onqalda yendi, 681-də dövləti qurdu'},
            {'level': 2, 'title': 'Bizansın Sezarı', 'hero': 'Tervel', 'text': '718-də ərəblərin Konstantinopol mühasirəsini qırdı'},
            {'level': 3, 'title': 'Pliska qələbəsi', 'hero': 'Krum', 'text': '811-də imperator Nikeforun ordusunu məhv etdi'},
        ],
    },
    'avar': {
        'id': 'avar', 'group': 'turk', 'name': 'Avar Xaqanlığı', 'short': 'Avarlar', 'color': '#5f7d3b',
        'king': 'Bayan', 'title': 'Xaqan', 'startTech': 'horsemanship', 'style': 'maneuver',
        'uniqueTechs': {'siege': 'siegeEngineers', 'roads': 'nomadMarch'},
        'units': {'lancer': {'hp': 13}, 'horseArcher': {'attack': 3}, 'ship': {'hp': 7, 'attack': 1}},
        'shipName': 'Monoksil',
        'strengths': ['Üzəngi: nizəli atlılar dözümlü (can 13)', 'Atlı oxçular güclü (hücum 3)', 'Mühasirə mühəndisləri: mancanaq +2 hücum'],
        'weakness': 'Zəif donanma',
        'villageReward': 3,
        'cityNames': ['Hrinq', 'Mursa', 'Sopiane', 'Savariya', 'Skarbantiya', 'Arrabona', 'Brigetio', 'Kibala'],
        'levels': [
            {'level': 1, 'title': 'Qərbə köç', 'hero': 'Kandik', 'text': 'Avarları qərbə apardı, Bizansla ilk ittifaq'},
            {'level': 2, 'title': 'Pannoniya xaqanı', 'hero': 'Bayan I', 'text': '568-də Pannoniyanı tutdu, Sirmiumu aldı'},
            {'level': 3, 'title': 'Balkan yürüşləri', 'hero': 'Bayan II', 'text': 'Avar və slavyan ordusu ilə Balkanlara yürüş'},
        ],
    },
    'lithuania': {
        'id': 'lithuania', 'group': 'world', 'name': 'Litva Böyük Knyazlığı', 'short': 'Litva', 'color': '#7b1f3a',
        'king': 'Vitovt', 'title': 'Böyük knyaz', 'startTech': 'horsemanship', 'style': 'maneuver',
        'uniqueTechs': {'walls': 'hillForts'},
        'units': {'rider': {'move': 3}, 'warrior': {'hp': 11}, 'ship': {'hp': 8}},
        'shipName': 'Neman qayığı',
        'strengths': ['Yüngül atlılar sürətli (hərəkət 3)', 'Təpə qalaları: divar və şəhərlər +1 müdafiə', 'Döyüşçülər dözümlü (can 11)'],
        'weakness': 'Zəif donanma',
        'cityNames': ['Vilnüs', 'Trakay', 'Kernave', 'Kaunas', 'Qrodno', 'Novoqrudok', 'Lida', 'Merkine'],
        'levels': [
            {'level': 1, 'title': 'Litva kralı', 'hero': 'Mindauqas', 'text': 'Torpaqları birləşdirdi, 1253-də tac qoydu'},
            {'level': 2, 'title': 'Vilnüs paytaxt', 'hero': 'Gediminas', 'text': 'Vilnüsü paytaxt etdi, dövləti şərqə genişləndirdi'},
            {'level': 3, 'title': 'Qrünvald', 'hero': 'Vitovt', 'text': '1410-da Tevton ordeninə qalib, Lipka tatarları ordusunda'},
        ],
    },
}

# order: the two Turkic states take Massagetlər's place, Litva after Lehistan
AFTER = {'bulgar': 'massagetae', 'avar': 'bulgar', 'lithuania': 'poland'}

RULERS = {
    'bulgar': {'az': ['Asparux', 'Tervel', 'Krum'], 'en': ['Asparukh', 'Tervel', 'Krum'],
               'ru': ['Аспарух', 'Тервел', 'Крум'], 'tr': ['Asparuh', 'Tervel', 'Kurum']},
    'avar': {'az': ['Kandik', 'Bayan I', 'Bayan II'], 'en': ['Kandik', 'Bayan I', 'Bayan II'],
             'ru': ['Кандих', 'Баян I', 'Баян II'], 'tr': ['Kandik', 'I. Bayan', 'II. Bayan']},
    'lithuania': {'az': ['Mindauqas', 'Gediminas', 'Vitovt'], 'en': ['Mindaugas', 'Gediminas', 'Vytautas'],
                  'ru': ['Миндовг', 'Гедимин', 'Витовт'], 'tr': ['Mindaugas', 'Gediminas', 'Vytautas']},
}

COMMANDERS = {
    'bulgar': {'az': 'Boyla', 'en': 'Boila', 'ru': 'Боила', 'tr': 'Boyla'},
    'avar': {'az': 'Tudun', 'en': 'Tudun', 'ru': 'Тудун', 'tr': 'Tudun'},
    'lithuania': {'az': 'Voyevoda', 'en': 'Voivode', 'ru': 'Воевода', 'tr': 'Voyvoda'},
}

# data.civs: name, short, title, king, ship, 3 strengths, weakness, then title/hero/text for each level
I18N = {
    'bulgar': {
        'en': ['Danube Bulgar Khanate', 'Bulgars', 'Khan', 'Krum', 'Danube boat',
               'Strong riders (health 11, attack 3)', "Krum's blow: +2 attack against rulers", '+3 gold from villages', 'Weak navy',
               'To the Danube', 'Asparukh', 'Beat Byzantium at Ongal, founded the state in 681',
               'Caesar of Byzantium', 'Tervel', 'Broke the Arab siege of Constantinople in 718',
               'Victory at Pliska', 'Krum', "Destroyed Emperor Nikephoros' army in 811"],
        'ru': ['Дунайское Булгарское ханство', 'Булгары', 'Хан', 'Крум', 'Дунайская ладья',
               'Сильные всадники (здоровье 11, атака 3)', 'Удар Крума: +2 атаки против правителей', '+3 золота за деревни', 'Слабый флот',
               'На Дунай', 'Аспарух', 'Разбил Византию при Онгале, в 681 году основал государство',
               'Кесарь Византии', 'Тервел', 'В 718 году снял арабскую осаду Константинополя',
               'Победа при Плиске', 'Крум', 'В 811 году уничтожил войско императора Никифора'],
        'tr': ['Tuna Bulgar Hanlığı', 'Bulgarlar', 'Han', 'Kurum', 'Tuna kayığı',
               'Güçlü atlılar (can 11, saldırı 3)', 'Kurum darbesi: hükümdarlara karşı +2 saldırı', 'Köylerden +3 altın', 'Zayıf donanma',
               "Tuna'ya geliş", 'Asparuh', "Bizans'ı Ongal'da yendi, 681'de devleti kurdu",
               "Bizans'ın Sezar'ı", 'Tervel', "718'de Arapların Konstantinopolis kuşatmasını kırdı",
               'Pliska zaferi', 'Kurum', "811'de imparator Nikeforos'un ordusunu yok etti"],
    },
    'avar': {
        'en': ['Avar Khaganate', 'Avars', 'Khagan', 'Bayan', 'Monoxylon',
               'Stirrups: hardy lancers (health 13)', 'Strong horse archers (attack 3)', 'Siege engineers: catapults +2 attack', 'Weak navy',
               'March to the west', 'Kandik', 'Led the Avars west, first alliance with Byzantium',
               'Khagan of Pannonia', 'Bayan I', 'Took Pannonia in 568 and captured Sirmium',
               'Balkan campaigns', 'Bayan II', 'Campaigns into the Balkans with Avar and Slavic troops'],
        'ru': ['Аварский каганат', 'Авары', 'Каган', 'Баян', 'Моноксил',
               'Стремя: стойкие копейщики (здоровье 13)', 'Сильные конные лучники (атака 3)', 'Осадные инженеры: катапульты +2 атаки', 'Слабый флот',
               'Поход на запад', 'Кандих', 'Увёл авар на запад, первый союз с Византией',
               'Каган Паннонии', 'Баян I', 'В 568 году занял Паннонию, взял Сирмий',
               'Балканские походы', 'Баян II', 'Походы на Балканы с аварским и славянским войском'],
        'tr': ['Avar Kağanlığı', 'Avarlar', 'Kağan', 'Bayan', 'Monoksil',
               'Üzengi: dayanıklı mızraklı atlılar (can 13)', 'Güçlü atlı okçular (saldırı 3)', 'Kuşatma mühendisleri: mancınık +2 saldırı', 'Zayıf donanma',
               'Batıya göç', 'Kandik', "Avarları batıya götürdü, Bizans'la ilk ittifak",
               'Pannonya kağanı', 'I. Bayan', "568'de Pannonya'yı aldı, Sirmium'u ele geçirdi",
               'Balkan seferleri', 'II. Bayan', 'Avar ve Slav ordusuyla Balkanlara seferler'],
    },
    'lithuania': {
        'en': ['Grand Duchy of Lithuania', 'Lithuania', 'Grand Duke', 'Vytautas', 'Neman boat',
               'Fast light riders (move 3)', 'Hill forts: walls and cities +1 defence', 'Hardy warriors (health 11)', 'Weak navy',
               'King of Lithuania', 'Mindaugas', 'United the lands, crowned in 1253',
               'Vilnius the capital', 'Gediminas', 'Made Vilnius the capital, pushed the state east',
               'Grunwald', 'Vytautas', 'Beat the Teutonic Order in 1410, Lipka Tatars in his army'],
        'ru': ['Великое княжество Литовское', 'Литва', 'Великий князь', 'Витовт', 'Неманская ладья',
               'Быстрые лёгкие всадники (ход 3)', 'Городища: стены и города +1 защита', 'Стойкие воины (здоровье 11)', 'Слабый флот',
               'Король Литвы', 'Миндовг', 'Объединил земли, коронован в 1253 году',
               'Вильнюс — столица', 'Гедимин', 'Сделал Вильнюс столицей, расширил государство на восток',
               'Грюнвальд', 'Витовт', 'В 1410 году разбил Тевтонский орден, липки в его войске'],
        'tr': ['Litvanya Büyük Dükalığı', 'Litvanya', 'Büyük dük', 'Vytautas', 'Neman kayığı',
               'Hızlı hafif atlılar (hareket 3)', 'Tepe kaleleri: sur ve şehirler +1 savunma', 'Dayanıklı savaşçılar (can 11)', 'Zayıf donanma',
               'Litvanya kralı', 'Mindaugas', "Toprakları birleştirdi, 1253'te taç giydi",
               'Başkent Vilnius', 'Gediminas', "Vilnius'u başkent yaptı, devleti doğuya genişletti",
               'Grunwald', 'Vytautas', "1410'da Töton Şövalyelerini yendi, ordusunda Lipka Tatarları"],
    },
}


def insert_after(d, new_key, value, after):
    if new_key in d:
        d[new_key] = value
        return d
    out = {}
    placed = False
    for k, v in d.items():
        out[k] = v
        if k == after:
            out[new_key] = value
            placed = True
    if not placed:
        out[new_key] = value
    return out


SAKA_L2 = {'level': 2, 'title': 'Kirin qalibi', 'hero': 'Tomris', 'text': 'Massagetlərin kraliçası, e.ə. 530-da Kiri məğlub etdi'}
SAKA_L2_I18N = {
    'en': ['Victor over Cyrus', 'Tomyris', 'Queen of the Massagetae, defeated Cyrus in 530 BC'],
    'ru': ['Победительница Кира', 'Томирис', 'Царица массагетов, в 530 году до н. э. разбила Кира'],
    'tr': ["Kiros'un galibi", 'Tomris', "Massagetlerin kraliçesi, MÖ 530'da Kiros'u yendi"],
}
SAKA_L2_RULER = {'az': 'Tomris', 'en': 'Tomyris', 'ru': 'Томирис', 'tr': 'Tomris'}


def main():
    civs = load('shared/civs.json')
    civs['saka']['levels'][1] = SAKA_L2
    for cid, civ in CIVS.items():
        old = civs.get(cid, {})
        # keep what armies-data.py wrote (army, unitNames) when run again
        for k in ('army', 'unitNames'):
            if k in old:
                civ = {**civ, k: old[k]}
        civs = insert_after(civs, cid, civ, AFTER[cid])
    civs.pop('massagetae', None)
    save('shared/civs.json', civs)

    rulers = load('shared/rulers.json')
    for cid, r in RULERS.items():
        rulers = insert_after(rulers, cid, r, AFTER[cid])
    rulers.pop('massagetae', None)
    for lang, name in SAKA_L2_RULER.items():
        rulers['saka'][lang][1] = name
    save('shared/rulers.json', rulers)

    com = load('shared/commanders.json')
    for cid, c in COMMANDERS.items():
        com = insert_after(com, cid, c, AFTER[cid])
    com.pop('massagetae', None)
    save('shared/commanders.json', com, 1)

    doc = load('shared/doctrines.json')
    doc.pop('massagetae', None)
    save('shared/doctrines.json', doc, 1)

    for lang in ('en', 'ru', 'tr'):
        d = load('shared/i18n/%s.json' % lang)
        cv = d['data']['civs']
        for cid in CIVS:
            assert len(I18N[cid][lang]) == 18, (cid, lang)
            cv = insert_after(cv, cid, I18N[cid][lang], AFTER[cid])
        cv.pop('massagetae', None)
        cv['saka'][12:15] = SAKA_L2_I18N[lang]
        d['data']['civs'] = cv
        save('shared/i18n/%s.json' % lang, d)
    print('massagetae out; bulgar, avar, lithuania in')


if __name__ == '__main__':
    main()
