#!/usr/bin/env python3
"""Sakalar: a state of its own, split from Massagetlər (which keeps Tomris and its old name without "Saka-Turan").
Run once: python3 scripts/add-saka.py (safe to run again)."""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), '..')


def load(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def save(p, d):
    with open(os.path.join(ROOT, p), 'w', encoding='utf-8') as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
        f.write('\n')


SAKA = {
    'id': 'saka', 'group': 'turk', 'name': 'Saka Xaqanlığı', 'short': 'Sakalar', 'color': '#c79a2e',
    'king': 'Alp Ər Tonqa', 'title': 'Xaqan', 'startTech': 'archery', 'style': 'attack',
    'uniqueTechs': {'archery': 'compositeBow', 'armor': 'goldenArmor'},
    'units': {'archer': {'attack': 3}, 'horseArcher': {'hp': 11}, 'ship': {'hp': 8}},
    'shipName': 'Saka qayığı',
    'strengths': ['Oxçular güclü (hücum 3)', 'Qızıl zireh: atlılar dözümlü', 'Kəndlərdən +3 qızıl'],
    'weakness': 'Zəif donanma', 'villageReward': 3,
    'cityNames': ['Kəng', 'İssık', 'Fərqanə', 'Şaş', 'Xotən', 'Almalıq', 'Tarbaqatay', 'Sırdərya'],
    'levels': [
        {'level': 1, 'title': 'Skunxa', 'hero': 'Skunxa', 'text': 'Sivri börklü sakaların başçısı, Daraya qarşı'},
        {'level': 2, 'title': 'Madiy', 'hero': 'Madiy', 'text': 'Midiyaya yürüş, Ön Asiyada 28 il'},
        {'level': 3, 'title': 'Alp Ər Tonqa', 'hero': 'Alp Ər Tonqa', 'text': 'Dastanların Turan xaqanı'},
    ],
}
I18N = {
    'en': ['Saka Khaganate', 'Saka', 'Khagan', 'Alp Er Tunga', 'Saka boat', 'Strong archers (attack 3)', 'Golden armour: hardy riders', '+3 gold from villages', 'Weak navy',
           'Skunkha', 'Skunkha', 'Chief of the pointed-hat Saka, against Darius', 'Madyes', 'Madyes', 'March on Media, 28 years in the Near East', 'Alp Er Tunga', 'Alp Er Tunga', 'Khagan of Turan in the epics'],
    'ru': ['Сакский каганат', 'Саки', 'Каган', 'Алп Эр Тонга', 'Сакская лодка', 'Сильные лучники (атака 3)', 'Золотой доспех: стойкие всадники', '+3 золота за деревни', 'Слабый флот',
           'Скунха', 'Скунха', 'Вождь саков в остроконечных шапках, против Дария', 'Мадий', 'Мадий', 'Поход на Мидию, 28 лет в Передней Азии', 'Алп Эр Тонга', 'Алп Эр Тонга', 'Каган Турана из эпоса'],
    'tr': ['Saka Kağanlığı', 'Sakalar', 'Kağan', 'Alp Er Tunga', 'Saka kayığı', 'Güçlü okçular (saldırı 3)', 'Altın zırh: dayanıklı atlılar', "Köylerden +3 altın", 'Zayıf donanma',
           'Skunha', 'Skunha', "Sivri börklü Sakaların başbuğu, Dara'ya karşı", 'Madyes', 'Madyes', "Med'e sefer, Ön Asya'da 28 yıl", 'Alp Er Tunga', 'Alp Er Tunga', "Destanlardaki Turan kağanı"],
}
RULERS = {'az': ['Skunxa', 'Madiy', 'Alp Ər Tonqa'], 'en': ['Skunkha', 'Madyes', 'Alp Er Tunga'], 'ru': ['Скунха', 'Мадий', 'Алп Эр Тонга'], 'tr': ['Skunha', 'Madyes', 'Alp Er Tunga']}
COMMANDER = {'az': 'Tarxan', 'en': 'Tarkhan', 'ru': 'Тархан', 'tr': 'Tarkan'}


def main():
    civs = load('shared/civs.json')
    m = civs['massagetae']
    m['name'] = 'Massagetlər'
    m['strengths'] = [s for s in m['strengths']]
    if 'saka' not in civs:
        # keep the order: Sakalar right after Massagetlər
        out = {}
        for k, v in civs.items():
            out[k] = v
            if k == 'massagetae':
                out['saka'] = SAKA
        civs = out
    else:
        civs['saka'] = SAKA
    save('shared/civs.json', civs)
    rulers = load('shared/rulers.json')
    rulers['saka'] = RULERS
    save('shared/rulers.json', rulers)
    com = load('shared/commanders.json')
    com['saka'] = COMMANDER
    save('shared/commanders.json', com)
    for l in ['en', 'ru', 'tr']:
        d = load('shared/i18n/%s.json' % l)
        civ = d['data']['civs']
        civ['saka'] = I18N[l]
        civ['massagetae'][0] = {'en': 'Massagetae', 'ru': 'Массагеты', 'tr': 'Massagetler'}[l]
        save('shared/i18n/%s.json' % l, d)
    print('saka added')


if __name__ == '__main__':
    main()
