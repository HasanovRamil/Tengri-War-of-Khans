#!/usr/bin/env python3
"""Xüsusi əsgərlərin standart sətirləri + türk hökmdarlarının öz başlanğıc araşdırması (13 dekabr 2026).

  python3 scripts/unit-standard.py && npx tsx scripts/sync-shared.ts

Standart (can/hücum/müdafiə), PR #134-ün balansının üstündən:
  piyada: adi 12/3/2, ağır 13/3/3, zərbə 12/4/2; atıcı piyada 11/3/1, zirehli 11/3/2
  atlı: yüngül 11/3/1, orta 13/3/2, ağır 13/3/3; atlı oxçu 11/3/1; xüsusi döyüş gəmisi 12/3/2
Qəsdən fərqli qalanlar: fil, spartalı, samuray, berserk, mühasirə maşınları və s.
Dövlətlərin təsvirdə yazılmayan gizli əsas əsgər bonusları çıxır (Çin və Mali qalır: ən zəif ordulardır).
3-cü hökmdar dövlətin bugünkü başlanğıcını saxlayır (kompüter rəqibləri onunla oynayır); 1-ci və 2-ci öz tarixi işi ilə başlayır.
Safe to run again. units.json-u birbaşa dəyişir və scripts/armies-data.py-dəki rəqəmləri ona uyğunlaşdırır
(PR #134-ün dəyişdiyi 36 əsgər də daxil), ki armies-data.py yenidən işləsə balansı geri qaytarmasın.
"""
import json
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), '..')

STANDARD = {
    'hindRegiment': (12, 3, 2),
    'grenadier': (13, 3, 3), 'hypaspist': (13, 3, 3), 'mauriceFoot': (13, 3, 3), 'otomi': (13, 3, 3),
    'carolean': (13, 3, 3), 'incaVeteran': (13, 3, 3),
    'teppo': (11, 3, 1), 'tufangchi': (11, 3, 1), 'barqandaz': (11, 3, 1), 'georgianArcher': (11, 3, 1), 'tigraxauda': (11, 3, 1),
    'preobrazhensky': (12, 3, 2),
    'avarLancer': (13, 3, 3), 'mingghan': (13, 3, 3), 'klibanophoros': (13, 3, 3),
    'assyrianChariot': (13, 3, 2), 'sakaLancer': (13, 3, 2), 'conquistador': (13, 3, 2), 'sogdianGuard': (13, 3, 2),
    'hetairoi': (13, 3, 2), 'wingedHussar': (13, 3, 2), 'hakkapeliitta': (13, 3, 2), 'jaguar': (13, 3, 2), 'qizilbash': (13, 3, 2),
    'turkmenRider': (11, 3, 1), 'desertCamel': (11, 3, 1), 'lithuanianRider': (11, 3, 1), 'tarkhanArcher': (11, 3, 1),
    'hungarianHussar': (11, 3, 1),
    'ulfhednar': (11, 4, 1),
    'carrack': (12, 3, 2),
    'pandur': (10, 2, 1),
}

# dövlət -> əsas əsgər -> silinəcək gizli bonus açarları
HIDDEN = {
    'gokturk': {'rider': ['hp', 'defense']},
    'ottoman': {'rider': ['hp']},
    'seljuk': {'archer': ['defense']},
    'maratha': {'archer': ['defense']},
    'eldiguzid': {'archer': ['defense']},
    'rome': {'catapult': ['hp']},
    'assyria': {'catapult': ['hp']},
}

# dövlət -> [1-ci, 2-ci, 3-cü] hökmdarın başlanğıc araşdırması (None = dövlətin startTech-i)
RULER_START = {
    'europeanHuns': ['archery', 'tore', None],        # Uldin: hun yayı (→ mürəkkəb yay); Rua: Roma və Bizansdan xərac
    'bulgar': ['farming', 'tore', None],              # Asparux: Tuna boyunda dövlət qurur; Tervel: Bizansla ittifaq
    'avar': ['tore', 'archery', None],                # Avraam: Frank himayəsi; II Bayan: Balkan yürüşləri (→ mühasirə yolu)
    'akkoyunlu': ['writing', None, None],             # Sultan Yaqub: Təbriz sarayı, elm
    'karakoyunlu': ['mountaineering', None, 'writing'],  # İsgəndər bəy: Qafqaz yürüşləri; Cahan şah: Göy məscid, Həqiqi şeirləri (15 dekabr)
    'afshar': ['mining', 'walls', None],              # 1: mədən (ordu yenidən qurulur); 2: Xorasanın müdafiəsi (15 dekabr)
    'ghaznavid': [None, 'mountaineering', None],      # Səbüktəkin: dağlıq Qəznə əmirliyi
    'karakhanid': ['tore', 'writing', None],          # Satuq Buğra: ilk türk müsəlman xanı; Tamğac: Səmərqənd mədrəsələri
    'khwarazm': ['tore', None, None],                 # Atsız: Xarəzmin müstəqilliyi
    'mamluk': ['archery', 'writing', None],           # Qutuz: Eyn Calut oxçuları (→ mürəkkəb yay); Qalavun: xəstəxana
    'hephthalite': ['mountaineering', None, None],    # Mihirakula: Pəncabdan Kəşmirə
    # 15 dekabr: yalnız dövlətin oyunda artıq olan başqa özəlliyi Atçılıq qədər uyğundursa
    'lithuania': [None, 'hillForts', None],           # Gediminas: Vilnüs qalası (Təpə qalaları dövlətin öz özəlliyidir)
    'ayyubid': ['walls', None, None],                 # əl-Kamil: Dimyatın müdafiəsi
    'sassanid': [None, 'immortals', None],            # I Şapur: Ölümsüzlər (dövlətin öz elit oxçusu)
    'hungary': [None, None, 'writing'],               # Matyaş Korvin: Buda kitabxanası (Korvina)
}


def load(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def save(p, d, indent=2):
    with open(os.path.join(ROOT, p), 'w', encoding='utf-8') as f:
        json.dump(d, f, ensure_ascii=False, indent=indent)
        f.write('\n')


def main():
    units = load('shared/units.json')
    civs = load('shared/civs.json')
    techs = load('shared/techs.json')
    tech_ids = {t['id'] for t in techs['common']} | {t['id'] for t in techs['unique']}
    for uid, (hp, atk, de) in STANDARD.items():
        b = units['base'][uid]
        b['hp'], b['attack'], b['defense'] = hp, atk, de
    for civ, per in HIDDEN.items():
        ov = civs[civ]['units']
        for ut, keys in per.items():
            for k in keys:
                ov.get(ut, {}).pop(k, None)
            if ut in ov and not ov[ut]:
                del ov[ut]
    for civ, starts in RULER_START.items():
        for lvl, st in zip(civs[civ]['levels'], starts):
            if st:
                assert st in tech_ids, st
                lvl['startTech'] = st
            else:
                lvl.pop('startTech', None)
    save('shared/units.json', units)
    save('shared/civs.json', civs)

    # armies-data.py: NEW-dəki can/hücum/müdafiə units.json ilə eyni olsun
    p = os.path.join(ROOT, 'scripts/armies-data.py')
    src = open(p, encoding='utf-8').read()

    def fix(m):
        uid = m.group(1)
        b = units['base'].get(uid)
        if not b:
            return m.group(0)
        return '%s%d, %d, %d, ' % (m.group(2), b['hp'], b['attack'], b['defense'])

    src = re.sub(r"(?m)^    '(\w+)': (\('[^']*', '[^']*', '[^']*', '[^']*', )\d+, \d+, \d+, ", lambda m: "    '%s': %s" % (m.group(1), fix(m)), src)
    open(p, 'w', encoding='utf-8').write(src)


if __name__ == '__main__':
    main()
