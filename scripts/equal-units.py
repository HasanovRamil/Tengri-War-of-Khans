#!/usr/bin/env python3
"""Hamıda eyni əsgərlər, eyni güc: dövlətlərin fərqi görünüşdədir (Ramil, 23 dekabr 2026: "heç biri bir-birindən xüsusi
güclə fərqlənməsin, hər kəs öz bacarığı ilə udsun").

  python3 scripts/equal-units.py && npx tsx scripts/sync-shared.ts

- civs.json "units" və "unitCost" boşalır: hər dövlətin əsgəri units.json-dakı standart rəqəm və qiymətdədir.
- Artıq doğru olmayan "Güclü tərəflər" / zəif tərəf cümlələri 12 dildə boşalır (ekran boş sətri göstərmir).
- "added": tarixi mənbələrdə olmayan əsgərlər; kartda "bərabərlik üçün əlavə edilib" qeydi çıxır (army_view.gd → side_note).
- "addedNot": bu hökmdarların dövründə mancanaq artıq var idi.
Kralların 11-ci əsgəri: scripts/build-roster.py → STANDARD. Safe to run again."""
import json
from pathlib import Path

S = Path(__file__).resolve().parent.parent / 'shared'
# mancanaq e.ə. 399-da Sirakuzada icad olunub, daş atanı ilk dəfə 332-də Tir mühasirəsində yazılıb
NO_CATAPULT = 'aztec inca zulu mali saka greatHuns egypt babylon assyria hittite'.split()
NO_SHIP = 'aztec inca zulu mali saka greatHuns gokturk uyghur karakhanid hephthalite europeanHuns'.split()
NO_BOAT = ['zulu']  # astekin kanoesi, inkanın qamış qayığı var idi
ERA = {'egypt': ['egypt.vii-kleopatra', 'egypt.i-ptolemey']}

# "Güclü tərəflər"in hansı cümləsi (0-2) yalnız indi silinən rəqəmi deyirdi
STALE = {
    'europeanHuns': [0, 1], 'greatHuns': [0, 1], 'ottoman': [0, 1], 'safavid': [0, 2], 'gokturk': [0], 'seljuk': [0], 'timurid': [0],
    'goldenHorde': [0], 'bulgar': [0], 'avar': [0, 1], 'saka': [0], 'persia': [0], 'macedon': [2], 'rome': [2], 'france': [0, 2],
    'mughal': [1], 'maratha': [2], 'russia': [1], 'prussia': [1, 2], 'england': [2], 'mongols': [1], 'japan': [1], 'akkoyunlu': [1],
    'karakoyunlu': [0], 'afshar': [0], 'ghaznavid': [0], 'khazar': [1], 'uyghur': [2], 'karakhanid': [2], 'mamluk': [0],
    'hephthalite': [0], 'eldiguzid': [2], 'egypt': [0], 'poland': [0, 2], 'lithuania': [0, 2], 'hungary': [1], 'ayyubid': [0],
    'byzantium': [1], 'sassanid': [0], 'babylon': [2], 'assyria': [1], 'hittite': [0], 'austria': [2], 'sweden': [2], 'portugal': [1],
    'netherlands': [1], 'georgia': [2], 'zulu': [0, 2], 'inca': [2], 'aztec': [0], 'sparta': [1, 2], 'vikings': [0, 2],
}
KEEP_WEAKNESS = {'safavid', 'seljuk', 'mughal'}  # bunlar əsgər rəqəmi deyil


def main():
    p = S / 'civs.json'
    civs = json.loads(p.read_text(encoding='utf-8'))
    for cid, c in civs.items():
        c['units'] = {}
        c.pop('unitCost', None)
        for i in STALE.get(cid, []):
            c['strengths'][i] = ''
        if cid not in KEEP_WEAKNESS:
            c['weakness'] = ''
        added = (['catapult'] if cid in NO_CATAPULT else []) + (['boat'] if cid in NO_BOAT else []) + (['ship', 'bigShip'] if cid in NO_SHIP else [])
        if added:
            c['added'] = added
        if cid in ERA:
            c['addedNot'] = ERA[cid]
    p.write_text(json.dumps(civs, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    for f in (S / 'i18n').glob('*.json'):
        d = json.loads(f.read_text(encoding='utf-8'))
        for cid, r in d['data']['civs'].items():
            for i in STALE.get(cid, []):
                r[5 + i] = ''
            if cid not in KEEP_WEAKNESS:
                r[8] = ''
        f.write_text(json.dumps(d, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
