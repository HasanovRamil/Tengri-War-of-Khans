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
