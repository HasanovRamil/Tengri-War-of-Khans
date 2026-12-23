#!/usr/bin/env python3
"""Əsgərin qiyməti gücünə görə (15 dekabr 2026, Ramilin qərarı: "gücə görə qiymət", pay-to-win olmasın).

  python3 scripts/unit-pricing.py [--dry] && npx tsx scripts/sync-shared.ts

Güc (V) = can × (hücum+2) × (müdafiə+2) × (1 + 0,25·(hərəkət−1) + 0,3·(məsafə−1)).
Qiymət (C) çəkili: ət 1, taxta 1, daş 1,2, qızıl 1,5.

Hər xüsusi əsgər və dövlətə görə dəyişdirilmiş adi əsgər öz rolundakı adi əsgərlə müqayisə olunur
(piyada, nizəçi, oxçu, atlı, atlı oxçu, mühasirə, fil). Hədəf qiymət = rolun qiyməti × (V / rolun V-si)^0,9:
güclü əsgər bahalı, zəif əsgər ucuz. 0,9 xüsusi əsgəri bir az sərfəli saxlayır (çeşid almağa dəyər).
Qiymət yalnız fərq 12%-dən çoxdursa dəyişir. Əlavə qiymət əvvəl qızıla, sonra əsas resursa gedir
(piyada/atlı/fil: ət, oxçu/mühasirə: taxta), azalma da əvvəl qızıldan.

- Xüsusi əsgər (bütün dövlətlərdə eyni statla): units.json → cost.
- Dövlət əsgərin statını dəyişibsə (civs.json → units): civs.json → unitCost (o dövlət üçün).
Gəmilər, kral, sərkərdə və mühafizəçi toxunulmur. Yenidən işlətmək təhlükəsizdir.
"""
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), '..')
W = {'food': 1.0, 'wood': 1.0, 'stone': 1.2, 'gold': 1.5}
EXP = 0.9
TOL = 0.12
COMMON = ['warrior', 'spearman', 'archer', 'rider', 'horseArcher', 'catapult', 'elephant']
SKIP = {'king', 'commander', 'militia'}


def load(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def save(p, d):
    with open(os.path.join(ROOT, p), 'w', encoding='utf-8') as f:
        json.dump(d, f, ensure_ascii=False, indent=2)
        f.write('\n')


def val(st):
    mf = 1 + 0.25 * (st.get('move', 1) - 1) + 0.3 * (st.get('range', 1) - 1)
    return st['hp'] * (st['attack'] + 2) * (st['defense'] + 2) * mf


def weight(c):
    return sum(W[k] * v for k, v in c.items())


def main():
    dry = '--dry' in sys.argv
    U = load('shared/units.json')
    C = load('shared/civs.json')
    base, cost, looks = U['base'], U['cost'], U['looks']
    cav, pikes = set(U['cavalry']), set(U['pikes'])
    siege = {'catapult', 'zamburak'} | {k for k, v in looks.items() if v == 'catapult'}

    def naval(ut):
        return bool(base.get(ut, {}).get('naval'))

    def role(ut, st):
        if ut == 'elephant' or looks.get(ut) == 'elephant':
            return 'elephant'
        if ut in siege:
            return 'catapult'
        if ut in cav:
            return 'horseArcher' if st.get('range', 1) >= 2 else 'rider'
        if ut in pikes:
            return 'spearman'
        if st.get('range', 1) >= 2:
            return 'archer'
        return 'warrior'

    def price(ut, st, current):
        r = role(ut, st)
        target = weight(cost[r]) * (val(st) / val(base[r])) ** EXP
        now = weight(current)
        if abs(now / target - 1) <= TOL:
            return None
        prim = 'wood' if r in ('archer', 'catapult') else 'food'
        c = {k: v for k, v in current.items() if v}
        turn = 0
        while weight(c) < target - 0.75:
            k = 'gold' if turn % 2 == 0 else prim
            c[k] = c.get(k, 0) + 1
            turn += 1
        while weight(c) > target + 0.75:
            if c.get('gold', 0) > 0:
                c['gold'] -= 1
            elif c.get('stone', 0) > 0:
                c['stone'] -= 1
            elif c.get(prim, 0) > 1:
                c[prim] -= 1
            else:
                break
        c = {k: v for k, v in c.items() if v}
        order = ['food', 'wood', 'stone', 'gold']
        return {k: c[k] for k in order if k in c}

    changes = []
    # 1) special soldiers, with their own stats
    for ut, st in base.items():
        if ut in COMMON or ut in SKIP or naval(ut) or ut not in cost or ut.startswith('royal_'):  # royal: build-roster.py STANDARD
            continue
        new = price(ut, st, cost[ut])
        if new and new != cost[ut]:
            changes.append(('*', ut, cost[ut], new))
            cost[ut] = new
    # 2) a state's own stats for a soldier: its own price
    for cid, cv in C.items():
        ov = cv.get('units', {})
        own = cv.get('unitCost', {})
        for ut, o in ov.items():
            if ut in SKIP or naval(ut) or ut not in base:
                continue
            if not any(k in o for k in ('hp', 'attack', 'defense', 'move', 'range')):
                continue
            st = dict(base[ut])
            st.update(o)
            new = price(ut, st, cost[ut])
            if new is None or new == cost[ut]:
                if ut in own:
                    del own[ut]
                continue
            if own.get(ut) != new:
                changes.append((cid, ut, own.get(ut, cost[ut]), new))
                own[ut] = new
        if own:
            cv['unitCost'] = dict(sorted(own.items()))
        elif 'unitCost' in cv:
            del cv['unitCost']
    for who, ut, old, new in changes:
        print(f'{who:13s} {ut:20s} {old} -> {new}')
    print(len(changes), 'changes')
    if not dry:
        save('shared/units.json', U)
        save('shared/civs.json', C)


if __name__ == '__main__':
    main()
