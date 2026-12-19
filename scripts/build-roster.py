"""Build shared/roster.json from the ruler catalogue PDF's extract (docs/roster/pdf-extract.json).

The PDF ("292 Hökmdar Üzrə Ayrı-Ayrı 11-ci Xüsusi Əsgər Kataloqu", 358 rows) is the source of every ruler's
rarity and 11th unit. Names and rarities are copied; ids are made (stable: <civId>.<slug of the name>) and each
PDF state is matched to the game's state by its rulers' names. The 11th units' stats are brought into one power
band (approved: rarity is fame, not strength) and a repeated unit name gets its state's name in front; such a
unit keeps the PDF's original under `pdf`.
legacy = the old "civId:level" id of the same ruler (shared/rulers.json), so owners can be moved over.

    python3 scripts/build-roster.py           # writes shared/roster.json
    python3 scripts/build-roster.py --check   # fails if shared/roster.json is out of date
"""
import json, re, sys, unicodedata, collections, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
src = json.loads((ROOT / 'docs/roster/pdf-extract.json').read_text())
old = json.loads((ROOT / 'shared/rulers.json').read_text())
civs = json.loads((ROOT / 'shared/civs.json').read_text())

# states the PDF names that are not in the game yet
NEW_CIVS = {'Qüds Krallığı [YENİ]': 'jerusalem'}
# spellings that differ between the PDF and the game
ALIASES = {'atilla': 'attila', 'mindauqas': 'mindaugas'}

def norm(s):
    s = s.lower().replace('ı', 'i').replace('ə', 'e')
    s = unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode()
    s = re.sub(r'[^a-z0-9]', '', s)
    return ALIASES.get(s, s)

def slug(s):
    s = s.lower().replace('ı', 'i').replace('ə', 'e')
    s = unicodedata.normalize('NFKD', s).encode('ascii', 'ignore').decode()
    return re.sub(r'[^a-z0-9]+', '-', s).strip('-')

old_by_name = {}
for civ, names in old.items():
    for i, n in enumerate(names['az']):
        old_by_name.setdefault(norm(n), []).append((civ, i + 1))

def legacy_of(name, civ=None, loose=True):
    """The old (civId, level) of this ruler: an exact name first, then (loose) one name inside the other"""
    k = norm(name)
    for exact in (True, False) if loose else (True,):
        for key, hits in old_by_name.items():
            if key == k if exact else (len(k) > 3 and len(key) > 3 and (key in k or k in key)):
                for c, lv in hits:
                    if civ is None or c == civ:
                        return c, lv
    return None

# match each PDF state to a game state: the state most of its rulers come from
by_faction = collections.defaultdict(list)
for r in src['rulers']:
    by_faction[r['faction']].append(r)
civ_of = {}
for fac, rs in by_faction.items():
    if fac in NEW_CIVS:
        civ_of[fac] = NEW_CIVS[fac]
        continue
    votes = collections.Counter(l[0] for r in rs if (l := legacy_of(r['name'], loose=False))) or collections.Counter(l[0] for r in rs if (l := legacy_of(r['name'])))
    if not votes:
        sys.exit(f'no game state found for PDF state {fac!r}')
    civ_of[fac] = votes.most_common(1)[0][0]
if len(set(civ_of.values())) != len(civ_of):
    sys.exit('two PDF states map to the same game state: ' + str(collections.Counter(civ_of.values()).most_common(3)) + ' ' + str([f for f,c in civ_of.items() if collections.Counter(civ_of.values())[c]>1]))

RARITY = {'Standart': 'standard', 'Nadir': 'rare', 'Epik': 'epic'}

# ---- balance (approved 2026-12-19: rarity is fame, never strength) ----
# Every 11th unit is brought into one power band, whatever its rarity:
#   power = hp + 3 x attack + 3 x defense + 3 x move + 3 x (range - 1), kept within BAND.
# A unit keeps what makes it itself: its strongest trait (relative to a plain soldier) is never cut, the
# others give way first; a weak unit grows in its strongest trait first. Range comes from the role.
BAND = (32, 34)
PLAIN = {'hp': 11, 'attack': 2.5, 'defense': 2, 'move': 1.5}
STEP = {'hp': 1, 'attack': 3, 'defense': 3, 'move': 3}
FLOOR = {'hp': 10, 'attack': 2, 'defense': 1, 'move': 1}
CEIL = {'hp': 18, 'attack': 5, 'defense': 4, 'move': 3}

def range_of(role, name):
    t = (role + ' ' + name).lower()
    if any(k in t for k in ('artilleriya', 'topçu', 'mühasirə', 'mancanaq', ' topu')):
        return 3
    if any(k in t for k in ('oxçu', 'tüfəng', 'arbalet', 'yay', 'muşket', 'atıcı', 'uzaqmənzilli')):
        return 2
    return 1

def power(u):
    return u['hp'] + 3 * u['attack'] + 3 * u['defense'] + 3 * u['move'] + 3 * (u['range'] - 1)

def balance(u):
    """Into the band. Cuts go hp → defense → move → attack (never below FLOOR), never on the unit's own trait;
    growth goes to hp (up to 12) first, then the unit's own trait; then hp brings it to the band's middle."""
    u = dict(u)
    rel = lambda k: (u[k] - PLAIN[k]) / STEP[k] * (1 if k == 'hp' else 3)
    keep = max(STEP, key=lambda k: (rel(k), STEP[k]))
    floor = FLOOR
    for _ in range(40):
        p = power(u)
        if p > BAND[1]:
            able = [k for k in ('hp', 'defense', 'move', 'attack') if k != keep and u[k] > floor[k]]
            fits = [k for k in able if p - STEP[k] >= BAND[0]]
            k = (fits or able or [keep])[0]
            if u[k] <= FLOOR[k]:
                break
            u[k] -= 1
        elif p < BAND[0]:
            grow = [k for k in ('hp', keep, 'attack', 'defense') if u[k] < (12 if k == 'hp' and k != keep else CEIL[k]) and p + STEP[k] <= BAND[1]]
            if not grow:
                break
            u[grow[0]] += 1
        else:
            break
    # every unit as near the middle as hp allows, so no rarity sits higher in the band than another
    mid = (BAND[0] + BAND[1]) // 2
    while power(u) > mid and u['hp'] > FLOOR['hp'] and keep != 'hp':
        u['hp'] -= 1
    while power(u) < mid and u['hp'] < CEIL['hp']:
        u['hp'] += 1
    return u

# the same name for two different 11th units: each gets its state's name in front (the PDF's names stay the
# base; a state adjective is a historical fact, not an invention)
STATE_ADJ = {
    'europeanHuns': 'Hun', 'greatHuns': 'Böyük Hun', 'gokturk': 'Göytürk', 'goldenHorde': 'Qızıl Orda', 'bulgar': 'Bulqar',
    'avar': 'Avar', 'lithuania': 'Litva', 'poland': 'Polşa', 'hungary': 'Macar', 'georgia': 'Gürcü', 'khazar': 'Xəzər',
    'uyghur': 'Uyğur', 'karakhanid': 'Qaraxanlı', 'khwarazm': 'Xarəzm', 'saka': 'Saka', 'hephthalite': 'Eftalit',
    'byzantium': 'Bizans', 'russia': 'Rus', 'ottoman': 'Osmanlı', 'safavid': 'Səfəvi', 'seljuk': 'Səlcuqlu',
    'timurid': 'Teymuri', 'mongols': 'Monqol', 'jerusalem': 'Qüds', 'austria': 'Avstriya', 'sweden': 'İsveç',
    'maratha': 'Maratha', 'eldiguzid': 'Atabəy',
}
def unique_of(r, civ):
    pdf = {'hp': r['hp'], 'attack': r['attack'], 'defense': r['defense'], 'move': r['move'], 'range': range_of(r['role'], r['unit'])}
    b = balance(pdf)
    name = r['unit']
    if unit_names[name] > 1:
        adj = STATE_ADJ.get(civ)
        if not adj:
            sys.exit(f'no state adjective for {civ} (repeated unit name {name!r})')
        name = f'{adj} {name}'
    out = {'name': name, 'role': r['role'], **b}
    if b != pdf or name != r['unit']:
        out['pdf'] = {'name': r['unit'], **{k: pdf[k] for k in ('hp', 'attack', 'defense', 'move')}}
    return out

unit_names = collections.Counter(r['unit'] for r in src['rulers'])
rulers, seen = [], set()
for r in src['rulers']:
    civ = civ_of[r['faction']]
    rid = f"{civ}.{slug(r['name'])}"
    if rid in seen:
        sys.exit(f'duplicate ruler id {rid}')
    seen.add(rid)
    leg = legacy_of(r['name'], civ, loose=False)
    rulers.append({
        'id': rid,
        'civId': civ,
        'name': r['name'],
        'rarity': RARITY[r['rarity']],
        'legacy': f'{leg[0]}:{leg[1]}' if leg else None,
        'portrait': f'{leg[0]}_{leg[1] - 1}' if leg else None,
        'unique': unique_of(r, civ),
    })

# ---- the 11th units as soldiers of the engine (shared/units.json, keys "royal_*") ----
# Each ruler's own soldier is a unit type of its own, so both engines (TS and Godot) read it from the same
# tables as every other soldier: stats, cost, class (cavalry / foot / archers / pikes), look and barracks.
# Cost depends on the class only, never on rarity.
def unit_id(rid):
    return 'royal_' + re.sub(r'[^a-z0-9]+', '_', rid.lower())

def classes(u):
    t = (u['role'] + ' ' + u['name']).lower()
    naval = any(k in t for k in ('gəmi', 'dəniz', 'donanma', 'qayıq', 'uzunqayıq'))
    siege = u['range'] >= 3
    elephant = 'fil' in t.split() or 'fili' in t
    cav = not naval and not siege and (elephant or any(k in t for k in ('atlı', 'süvari', 'dəvə', 'araba', 'kazak', 'hussar', 'husar', 'kirasir', 'cəngavər', 'lansier', 'sipahi', 'keşik', 'çapar', 'akınçı', 'axıncı', 'mamlük')))
    pike = not naval and not cav and any(k in t for k in ('nizə', 'hoplit', 'falanqa', 'pika', 'tersio'))
    archer = not naval and not siege and u['range'] >= 2
    foot = not naval and not siege and not cav
    return {'naval': naval, 'siege': siege, 'cav': cav, 'elephant': elephant, 'pike': pike, 'archer': archer, 'foot': foot}

def look_of(c):
    if c['naval']: return 'ship'
    if c['siege']: return 'catapult'
    if c['elephant']: return 'elephant'
    if c['cav']: return 'horseArcher' if c['archer'] else 'rider'
    if c['archer']: return 'archer'
    if c['pike']: return 'spearman'
    return 'warrior'

COST = {
    'naval': {'wood': 5, 'gold': 3}, 'siege': {'wood': 4, 'stone': 2, 'gold': 3}, 'elephant': {'food': 4, 'gold': 3},
    'cav': {'food': 3, 'gold': 3}, 'archer': {'food': 2, 'wood': 2, 'gold': 2}, 'foot': {'food': 3, 'gold': 2},
}

def write_units(rulers):
    path = ROOT / 'shared/units.json'
    units = json.loads(path.read_text())
    # drop the previous generation
    for table in ('base', 'names', 'cost', 'looks', 'barracksUnitLevel', 'shipPortLevel', 'cargo'):
        units[table] = {k: v for k, v in units[table].items() if not k.startswith('royal_')}
    for table in ('cavalry', 'meleeCavalry', 'foot', 'archers', 'pikes'):
        units[table] = [k for k in units[table] if not k.startswith('royal_')]
    for r in rulers:
        u = r['unique']
        uid = unit_id(r['id'])
        r['unitType'] = uid
        c = classes(u)
        base = {'hp': u['hp'], 'attack': u['attack'], 'defense': u['defense'], 'move': u['move'], 'range': u['range']}
        if c['naval']:
            base['naval'] = True
        units['base'][uid] = base
        units['names'][uid] = u['name']
        kind = 'naval' if c['naval'] else 'siege' if c['siege'] else 'elephant' if c['elephant'] else 'cav' if c['cav'] else 'archer' if c['archer'] else 'foot'
        units['cost'][uid] = COST[kind]
        units['looks'][uid] = look_of(c)
        units['barracksUnitLevel'][uid] = 2
        if c['naval']:
            units['shipPortLevel'][uid] = 2
            units['cargo'][uid] = 2
        if c['cav']:
            units['cavalry'].append(uid)
            if not c['archer']:
                units['meleeCavalry'].append(uid)
        if c['foot']:
            units['foot'].append(uid)
        if c['archer']:
            units['archers'].append(uid)
        if c['pike']:
            units['pikes'].append(uid)
    text = json.dumps(units, ensure_ascii=False, indent=2) + '\n'
    if '--check' in sys.argv:
        if path.read_text() != text:
            sys.exit('shared/units.json royal units are out of date: run python3 scripts/build-roster.py')
    else:
        path.write_text(text)

write_units(rulers)

out = {
    '_doc': 'Generated by scripts/build-roster.py from docs/roster/pdf-extract.json (the ruler catalogue PDF). Do not edit by hand.',
    'civs': {fac: civ for fac, civ in civ_of.items()},
    'rulers': rulers,
}
text = json.dumps(out, ensure_ascii=False, indent=1) + '\n'
dest = ROOT / 'shared/roster.json'
if '--check' in sys.argv:
    if not dest.exists() or dest.read_text() != text:
        sys.exit('shared/roster.json is out of date: run python3 scripts/build-roster.py')
    print('shared/roster.json is up to date')
else:
    dest.write_text(text)
    c = collections.Counter(r['rarity'] for r in rulers)
    print(f"{len(rulers)} rulers in {len(civ_of)} states: {dict(c)}; {sum(1 for r in rulers if r['legacy'])} carry an old id; {sum(1 for r in rulers if 'pdf' in r['unique'])} units balanced or renamed")
    for rar in ('standard', 'rare', 'epic'):
        ps = [power(r['unique']) for r in rulers if r['rarity'] == rar]
        print(f'  {rar}: power {min(ps)}..{max(ps)}, mean {sum(ps) / len(ps):.1f}')
