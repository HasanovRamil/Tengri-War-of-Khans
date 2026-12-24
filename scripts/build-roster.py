"""Build shared/roster.json from the ruler catalogue PDF's extract (docs/roster/pdf-extract.json) and the
602-ruler list by rarity (docs/roster/rarity-602.json, 2026-12-20).

The 602 list is the source of who is in the game and of every ruler's rarity (4 rarities, the shop's
"legendary" list must name its Legendaries). It drops 5 rulers the catalogue had twice under two spellings
(MERGED: an owner of the dropped id owns the kept ruler) and adds 249 rulers the catalogue has no 11th unit
for: they lead with one of their state's own soldiers, as the catalogue's cannons and ships already do.

The catalogue PDF ("292 Hökmdar Üzrə Ayrı-Ayrı 11-ci Xüsusi Əsgər Kataloqu", 358 rows) is the source of the catalogue rulers'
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
ALIASES = {'atilla': 'attila', 'mindauqas': 'mindaugas', 'tamgacbugraxan': 'hesenbugraxan'}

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
# the 602 list (2026-12-20): every ruler's rarity, and the rulers the catalogue has no row for
LIST = json.loads((ROOT / 'docs/roster/rarity-602.json').read_text())['rulers']
LEGENDARY = set(json.loads((ROOT / 'shared/store.json').read_text())['shop'].get('legendary', []))
# the catalogue's rulers written twice (the 602 list's notes): dropped id -> the id that stays
MERGED = {
    'ghaznavid.mesud-i': 'ghaznavid.i-mesud',              # Məsud I = I Məsud
    'netherlands.i-vilhelm-oranjli': 'netherlands.susqun-vilhelm',  # I Vilhelm Oranjlı = Susqun Vilhelm
    'lithuania.jogaila': 'poland.ii-vladislav-yagello',    # Jogaila = II Vladislav Yagello
    'uyghur.baga-tarkan': 'uyghur.alp-qutluq',             # Tun Bağa Tarkan = Alp Qutluq Bilgə Xaqan
    'gokturk.qara-curin': 'gokturk.tardu',                 # Qara Çurin = Tardu's own name
}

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
# Catalogue soldiers whose words read as a ship or a siege engine ("dəniz", "mühasirə") but who are men that
# fight on land: they keep their own name and fight as foot, riders or archers (range given where it differs)
LAND = {
    'europeanHuns.ernek': {},              # Qara dəniz Akınçısı: a horse archer
    'eldiguzid.mehemmed-cahan-pehlevan': {},  # Eldəniz Atlı Oxçusu ("Eldəniz", not "dəniz"): a horse archer
    'assyria.sinxerib': {'range': 2},      # Mühasirə Oxçusu: an archer
    'seljuk.i-elaeddin-keyqubad': {},      # Alanya Dənizçisi
    'mamluk.barsbay': {},                  # Kipr Dənizçisi
    'portugal.ii-juan': {},                # Arkebuzçu Dənizçisi: an arquebusier
    'netherlands.oranjli-moris': {},       # Dəniz Piyadası: marines
    'vikings.erik-qirmizi': {},            # Qrenlandiya Dənizçisi
    'mali.abu-bakr-ii': {},                # Atlantik Qayıqçısı
    'ayyubid.turansah': {},                # Nil Qayıqçısı
    'aztec.ii-montesuma': {},              # Göl Qayıqçısı
}

def unique_of(r, civ, rid=''):
    pdf = {'hp': r['hp'], 'attack': r['attack'], 'defense': r['defense'], 'move': r['move'], 'range': LAND.get(rid, {}).get('range', range_of(r['role'], r['unit']))}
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
        'rarity': RARITY[r['rarity']],  # the 602 list's, below
        'legacy': f'{leg[0]}:{leg[1]}' if leg else None,
        'portrait': f'{leg[0]}_{leg[1] - 1}' if leg else None,
        'unique': unique_of(r, civ, rid),
    })

# ---- the 602 list: rarities, the 5 doubles out, the new rulers in (each after its state's catalogue rulers) ----
cat_civ = {}  # the 602 list's state names -> game state: the state most of its catalogue rulers are in
votes = collections.defaultdict(collections.Counter)
by_norm = collections.defaultdict(list)
for r in rulers:
    by_norm[norm(r['name'])].append(r)
for x in LIST:
    for r in by_norm.get(norm(x['name']), []):
        votes[x['state']][r['civId']] += 1
for st in {x['state'] for x in LIST}:
    if not votes[st]:
        sys.exit(f'602 list: no game state for {st!r}')
    cat_civ[st] = votes[st].most_common(1)[0][0]
if len(set(cat_civ.values())) != len(cat_civ):
    sys.exit('602 list: two of its states are one game state')
old_by_id = {r['id']: r for r in rulers}
for gone, kept in MERGED.items():
    if gone not in old_by_id or kept not in old_by_id:
        sys.exit(f'MERGED: {gone} -> {kept} is not two catalogue rulers')
order = list(dict.fromkeys(r['civId'] for r in rulers))
matched, added = set(), collections.defaultdict(list)
for x in LIST:
    civ = cat_civ[x['state']]
    hit = [r for r in by_norm.get(norm(x['name']), []) if r['civId'] == civ and r['id'] not in MERGED]
    if len(hit) > 1:
        sys.exit(f'602 list: {x["name"]} matches {len(hit)} catalogue rulers')
    if hit:
        r = hit[0]
        if r['id'] in matched:
            sys.exit(f'602 list: {r["id"]} twice')
        matched.add(r['id'])
        r['rarity'] = x['rarity']
        continue
    rid = f"{civ}.{slug(x['name'])}"
    if rid in seen:
        sys.exit(f'602 list: new ruler {x["name"]} has the id of a catalogue ruler ({rid})')
    seen.add(rid)
    added[civ].append({'id': rid, 'civId': civ, 'name': x['name'], 'rarity': x['rarity'], 'legacy': None, 'portrait': None, 'unique': None})
left = [r['id'] for r in rulers if r['id'] not in matched and r['id'] not in MERGED]
if left:
    sys.exit(f'602 list: catalogue rulers it does not name: {left}')
rulers = [r for civ in order for r in [x for x in rulers if x['civId'] == civ and x['id'] not in MERGED] + added.pop(civ, [])]
if added:
    sys.exit(f'602 list: rulers of states the catalogue has not: {list(added)}')
if len(rulers) != len(LIST):
    sys.exit(f'602 list: {len(LIST)} rows, {len(rulers)} rulers')
legendary_ids = {r['id'] for r in rulers if r['rarity'] == 'legendary'}
if legendary_ids != LEGENDARY:
    sys.exit('shared/store.json shop.legendary must name the 602 list\'s Legendaries: add ' + str(sorted(legendary_ids - LEGENDARY)) + ', drop ' + str(sorted(LEGENDARY - legendary_ids)))

# ---- portraits: a ruler painted on his own (godot/art/kings/<ruler id>.webp, the flag of his own reign) ----
KINGS = ROOT / 'godot/art/kings'
ids = {r['id'] for r in rulers}
for f in KINGS.glob('*.*.webp'):
    if f.stem not in ids:
        sys.exit(f'godot/art/kings/{f.name}: no ruler has this id')
for r in rulers:
    if (KINGS / f"{r['id']}.webp").exists():
        r['portrait'] = r['id']

# ---- the 11th units as soldiers of the engine (shared/units.json, keys "royal_*") ----
# Each ruler's own soldier is a unit type of its own, so both engines (TS and Godot) read it from the same
# tables as every other soldier: stats, cost, class (cavalry / foot / archers / pikes), look and barracks.
# Cost depends on the class only, never on rarity.
def unit_id(rid):
    return 'royal_' + re.sub(r'[^a-z0-9]+', '_', rid.lower())

def classes(u, rid=''):
    t = (u['role'] + ' ' + u['name']).lower()
    land = rid in LAND
    naval = not land and any(k in t for k in ('gəmi', 'dəniz', 'donanma', 'qayıq', 'uzunqayıq'))
    siege = not land and u['range'] >= 3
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
    'naval': {'wood': 5, 'gold': 3}, 'siege': {'wood': 4, 'stone': 2, 'gold': 3}, 'elephant': {'food': 3, 'gold': 3},
    'cav': {'food': 3, 'gold': 3}, 'archer': {'food': 2, 'wood': 2, 'gold': 2}, 'foot': {'food': 3, 'gold': 3},
}

# One standard for every ruler's own soldier (Ramil, 23 Dec 2026: all equal, only the looks differ): the same numbers
# for its kind, no trait, and kinds of about the same worth (hp x (attack+2) x (defense+2) x reach, 288-312;
# the pike has less health: it strikes riders twice as hard)
STANDARD = {
    'foot': (15, 3, 2, 1, 1), 'pike': (13, 3, 2, 1, 1), 'archer': (12, 3, 2, 1, 2), 'cav': (12, 3, 2, 2, 1), 'horseArcher': (13, 3, 1, 2, 2),
    'elephant': (16, 4, 1, 1, 1), 'siege': (12, 3, 1, 1, 3),
}

# What the man really fights with, where the catalogue's words do not say it (a musketeer shoots, whatever his
# regiment is called) and where two rulers lead the same soldier: he fights the same way for both.
# 'gun' and 'archer' shoot 2 tiles, 'pike' is good against riders, 'cav' / 'horseArcher' ride, 'foot' fights hand to hand
FIGHTS = {
    **dict.fromkeys((
        'france.xiv-ludovik', 'france.iii-napoleon', 'prussia.boyuk-fridrix', 'prussia.i-fridrix', 'prussia.ii-fridrix-vilhelm',
        'prussia.iii-fridrix-vilhelm', 'russia.i-pyotr', 'russia.i-aleksandr', 'japan.meyci', 'spain.iii-karl', 'spain.iv-karl',
        'spain.xii-alfonso', 'england.viktoriya', 'england.oliver-kromvel', 'austria.ii-iosif', 'austria.vi-karl',
        'sweden.qustav-adolf', 'sweden.xii-karl', 'sweden.xi-karl', 'sweden.xiv-karl-yohan', 'sweden.kristina',
        'netherlands.oranjli-moris', 'ottoman.i-ebdulhemid', 'poland.stefan-batory'), 'gun'),
    'persia.ii-kir': 'archer', 'sassanid.i-erdesir': 'archer',          # Ölümsüzlər: the bow, as for their other rulers
    **dict.fromkeys(('egypt.ii-ramses', 'egypt.i-ahmose', 'egypt.i-tutmos'), 'horseArcher'),  # Firon arabası: painted with a bow
    'safavid.sah-abbas': 'cav',                                          # Qorçu: the shah's mounted guard
    'china.yonqle': 'pike', 'china.sun-taizu': 'pike', 'zulu.dingane': 'pike',    # Od nizəçisi, İmpi
    'aztec.tisok': 'foot', 'aztec.cimalpopoka': 'foot',                  # Qartal döyüşçüsü
    # the historian's list (24 Dec 2026): 'kind' or 'kind:figure on the map'
    **dict.fromkeys((
        'europeanHuns.ernek', 'europeanHuns.munzuq', 'greatHuns.uculyu', 'seljuk.ii-qilinc-arslan', 'goldenHorde.edige',
        'avar.yuqrus', 'mughal.humayun', 'japan.date-masamune', 'akkoyunlu.elvend-mirze', 'karakoyunlu.heseneli',
        'uyghur.qutluq-bilge-kul-xaqan', 'karakhanid.eli-arslan-xan', 'khwarazm.sultansah', 'hephthalite.khingila',
        'egypt.tutanxamon', 'hungary.bela-iv', 'saka.zarina',), 'horseArcher'),
    **dict.fromkeys((
        'europeanHuns.oktar', 'europeanHuns.ellak', 'europeanHuns.dengizik', 'greatHuns.panu', 'greatHuns.kiyuk-laosan',
        'greatHuns.guclu', 'greatHuns.ixsil', 'ottoman.yildirim-beyazid', 'safavid.ii-sah-ismayil', 'safavid.ii-sah-abbas',
        'safavid.ii-tehmasib', 'safavid.sam-mirze', 'gokturk.isbara-xaqan', 'gokturk.tardu', 'seljuk.i-qilinc-arslan',
        'seljuk.i-rukneddin', 'seljuk.i-mehemmed-teper', 'seljuk.sultan-sencer', 'timurid.ebu-seid', 'timurid.miransah',
        'timurid.bediuzzaman-mirze', 'goldenHorde.canibey', 'bulgar.i-simeon', 'bulgar.omurtag', 'bulgar.i-boris',
        'macedon.perdikka', 'macedon.i-arxelay', 'macedon.iii-aminta', 'mughal.sah-cahan', 'mughal.behadur-sah', 'maratha.i-sahu',
        'maratha.balaji-visvanath', 'france.sarlman', 'russia.iii-ivan', 'russia.i-vladimir', 'akkoyunlu.qara-osman-oglu-eli-bey',
        'akkoyunlu.murad-bey', 'karakoyunlu.bayram-xoca', 'karakoyunlu.pirbudaq', 'afshar.ibrahim-sah-efsar', 'ghaznavid.medud',
        'ghaznavid.behram-sah', 'ghaznavid.alptekin', 'khazar.barcil', 'uyghur.moyun-cor', 'uyghur.idiqut-baurchuk',
        'karakhanid.satuq-bugra-xan', 'karakhanid.i-ibrahim-tamgac', 'karakhanid.mahmud-bugra', 'karakhanid.semsulmulk-nesr',
        'khwarazm.ilarslan', 'khwarazm.qutbeddin-mehemmed', 'mamluk.aybek', 'hephthalite.lakhana', 'eldiguzid.semseddin-eldeniz',
        'eldiguzid.muzaffereddin-ozbek', 'poland.kazimir-iii-boyuk', 'lithuania.algirdas', 'lithuania.kestutis', 'hungary.ziqmund',
        'ayyubid.el-efzel', 'ayyubid.es-salih-eyyub', 'byzantium.viii-mixail-paleoloq', 'byzantium.ii-nikifor-foka',
        'sassanid.ii-yezdegird', 'assyria.i-tiqlatpalasar', 'georgia.i-vaqtanq-qorqasali', 'georgia.i-teymuraz', 'mali.sakura',
        'saka.tomris', 'jerusalem.brienli-ioann',), 'cav'),
    **dict.fromkeys((
        'ottoman.fatih-sultan-mehmed',), 'gun:janissary'),
    **dict.fromkeys((
        'ottoman.i-murad', 'timurid.huseyn-bayqara', 'goldenHorde.berdibey', 'bulgar.malamir', 'spain.izabella-i', 'england.v-henri',
        'england.etelstan', 'ghaznavid.ibrahimi-qeznevi', 'eldiguzid.nusreteddin-ebu-bekr', 'egypt.vii-kleopatra',
        'sassanid.ii-sapur', 'sassanid.ii-xosrov-perviz', 'babylon.belsassar', 'austria.i-ferdinand', 'vikings.harald-hardrada',
        'vikings.sumuksuz-ivar',), 'foot'),
    **dict.fromkeys((
        'safavid.sultan-huseyn', 'prussia.fridrix-vilhelm-i', 'austria.ii-leopold', 'sweden.xiv-karl-yohan', 'portugal.i-mariya',
        'netherlands.oranjli-moris', 'georgia.ii-irakli',), 'gun'),
    **dict.fromkeys((
        'gokturk.bumin-xaqan', 'gokturk.qutluq-ilteris', 'gokturk.taspar-xaqan',), 'cav:boru'),
    **dict.fromkeys((
        'persia.i-kambiz', 'macedon.kassandr', 'england.iii-ricard', 'egypt.xufu', 'egypt.coser', 'hittite.i-suppiluliuma',
        'hittite.i-mursili', 'hittite.i-hattusili', 'hittite.tudhaliya-i', 'hittite.telipinu', 'hittite.ii-suppiluliuma',
        'portugal.i-sebastiao', 'zulu.senzangakona', 'inca.viracocha', 'sparta.iv-agis',), 'pike'),
    **dict.fromkeys((
        'persia.artakserks-i', 'egypt.menkaure', 'egypt.akhenaton', 'portugal.i-pedro', 'inca.atahualpa', 'inca.manko-kapak',
        'aztec.acamapichtli',), 'archer'),
    **dict.fromkeys((
        'japan.tokuqava-ieyasu', 'japan.tokuqava-iemitsu',), 'foot:samurai'),
}
LOOK = {'gun': 'grenadier', 'archer': 'archer', 'horseArcher': 'horseArcher', 'cav': 'rider', 'pike': 'spearman', 'foot': 'warrior'}
ROLE = {'gun': 'Tüfəngçi', 'archer': 'Oxçu', 'horseArcher': 'Atlı oxçu', 'cav': 'Süvari', 'pike': 'Nizəçi', 'foot': 'Piyada'}
CLASSES = {'foot': ('foot',), 'pike': ('foot', 'pikes'), 'archer': ('archers',), 'cav': ('cavalry', 'meleeCavalry'), 'horseArcher': ('cavalry', 'archers'), 'elephant': ('cavalry',)}

def standard(units, uid, u, kind, rid):
    said = FIGHTS.get(rid)
    if said:
        said, _, look = said.partition(':')
        kind = 'archer' if said == 'gun' else said
        units['looks'][uid], u['role'] = look or LOOK[said], ROLE[said]
    elif kind in ('cav', 'foot', 'archer'):
        rides, shoots = kind == 'cav', u['range'] >= 2
        kind = ('horseArcher' if shoots else 'cav') if rides else 'archer' if shoots else 'pike' if uid in units['pikes'] else 'foot'
    if kind in STANDARD:
        for k, v in zip(('hp', 'attack', 'defense', 'move', 'range'), STANDARD[kind]):
            units['base'][uid][k] = u[k] = v
        units['cost'][uid] = COST[{'horseArcher': 'cav', 'pike': 'foot'}.get(kind, kind)]
    if kind in CLASSES:
        for t in ('cavalry', 'meleeCavalry', 'lancers', 'foot', 'archers', 'pikes'):
            units[t] = [x for x in units[t] if x != uid]
            if t in CLASSES[kind]:
                units[t].append(uid)
    units['traits'].pop(uid, None)

def renamed(units, rid, uid):
    """A ruler whose 11th has a name of its own age: its figure too, and it is no longer his state's own soldier"""
    x = _names.RENAME.get(rid)
    if x:
        if x['look']:
            units['looks'][uid] = x['look']
        units['baseOf'].pop(uid, None)

def write_units(rulers):
    path = ROOT / 'shared/units.json'
    units = json.loads(path.read_text())
    # drop the previous generation
    units.setdefault('baseOf', {})
    for table in ('base', 'names', 'cost', 'looks', 'barracksUnitLevel', 'shipPortLevel', 'cargo', 'traits', 'baseOf'):
        units[table] = {k: v for k, v in units[table].items() if not k.startswith('royal_')}
    for table in ('cavalry', 'meleeCavalry', 'lancers', 'foot', 'archers', 'pikes'):
        units[table] = [k for k in units[table] if not k.startswith('royal_')]
    for r in rulers:
        u = r['unique']
        uid = unit_id(r['id'])
        r['unitType'] = uid
        own = u.get('basedOn')
        if own:
            # the state's own soldier: its class, look, trait and painting (units.json "baseOf")
            kind = _soldier_into(units, uid, own, u)
            renamed(units, r['id'], uid)
            standard(units, uid, u, kind, r['id'])
            continue
        c = classes({**u, 'name': u.get('was', u['name'])}, r['id'])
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
        renamed(units, r['id'], uid)
        standard(units, uid, u, kind, r['id'])
    text = json.dumps(units, ensure_ascii=False, indent=2) + '\n'
    if '--check' in sys.argv:
        if path.read_text() != text:
            sys.exit('shared/units.json royal units are out of date: run python3 scripts/build-roster.py')
    else:
        path.write_text(text)

# ---- the 10+1 army (approved 2026-12-19): ten common soldiers and one that is the ruler's own ----
# Every state already has a cannon (Osmanlı: Şahi topu) and three ships among its ten common soldiers, and gives
# some common soldiers a name of its own (Osmanlı warrior = Azab). A catalogue 11th that is a cannon or siege
# engine, a ship, or one of the state's common soldiers under a longer name (Şahi Mühasirə Topu, Varna Azabı)
# is only a name, not a soldier of his own. Such a ruler leads instead with one of his state's own soldiers
# (civs.json "army", the soldiers the "Hökmdar məlumatı" sheet shows: Fatih → Dəli): the one of his old level
# when he has one, else the one his state's other such rulers use least. The catalogue's unit stays under `pdf`.
units_tbl = json.loads((ROOT / 'shared/units.json').read_text())
COMMON = ('warrior', 'spearman', 'archer', 'rider', 'horseArcher', 'catapult', 'boat', 'ship', 'bigShip', 'militia')
CLASS_LISTS = ('cavalry', 'meleeCavalry', 'lancers', 'foot', 'archers', 'pikes')

def is_soldier(a):
    """A state's own soldier that fights on land (not a ship, a cannon or a siege engine)"""
    b = units_tbl['base'].get(a)
    if not b or b.get('naval') or b.get('range', 1) >= 3:
        return False
    if units_tbl['looks'].get(a) in ('catapult', 'ship'):
        return False
    return a == 'elephant' or any(a in units_tbl[t] for t in CLASS_LISTS)

def common_names(civ):
    c = civs.get(civ, {})
    names = [v['az'] for k, v in c.get('unitNames', {}).items() if k in COMMON]
    if c.get('shipName'):
        names.append(c['shipName'])
    return [n.lower() for n in names]

def plain_reason(r):
    """Why a ruler's catalogue 11th is not his own ("" = it is)"""
    u = r['unique']
    if u is None:
        return 'yeni'
    c = classes(u, r['id'])
    if c['siege']:
        return 'top'
    if c['naval']:
        return 'gəmi'
    nm = u['name'].lower()
    if any(n in nm or nm in n for n in common_names(r['civId'])):
        return 'adi'
    return ''

def role_of(a):
    if a == 'elephant':
        return 'Döyüş fili'
    cav, arch = a in units_tbl['cavalry'], a in units_tbl['archers']
    if cav:
        return 'Atlı oxçu' if arch else 'Süvari'
    if arch:
        return 'Oxçu'
    if a in units_tbl['pikes']:
        return 'Nizəçi'
    return 'Piyada'

def soldier_name(civ, a):
    un = civs[civ].get('unitNames', {}).get(a)
    return un['az'] if un else units_tbl['names'].get(a, a)

# the common soldiers were renamed after the 11ths were dealt out: the deal goes on by the name of that day,
# or a new word for a soldier would hand a ruler another one
DEALT_AS = {'fireLance': 'Od nizəsi', 'shieldArchers': 'Qalxan və ox', 'catapult': 'Mancanaq / Top'}

def dealt_name(civ, a):
    return soldier_name(civ, a) if a not in DEALT_AS or a in civs[civ].get('unitNames', {}) else DEALT_AS[a]

def _soldier_into(units, uid, a, u):
    base = {k: u[k] for k in ('hp', 'attack', 'defense', 'move', 'range')}
    units['base'][uid] = base
    units['names'][uid] = u['name']
    member = {t: a in units[t] for t in CLASS_LISTS}
    kind = 'elephant' if a == 'elephant' else 'cav' if member['cavalry'] else 'archer' if member['archers'] else 'foot'
    units['cost'][uid] = COST[kind]
    units['looks'][uid] = units['looks'].get(a, a)
    units['barracksUnitLevel'][uid] = 2
    if a in units['traits']:
        units['traits'][uid] = units['traits'][a]
    units['baseOf'][uid] = a
    for t in CLASS_LISTS:
        if member[t]:
            units[t].append(uid)
    return kind

used = collections.Counter()
REPLACED, ADDED = [], []
plain = {r['id']: plain_reason(r) for r in rulers if r['civId'] in civs}  # a state not on the map yet: not playable
# a new ruler of a state not on the map yet (Qüds): its own company of the state's catalogue soldier he shares
# with fewest (the state has no "army" to take one from)
for r in rulers:
    if r['unique'] is None and r['civId'] not in civs:
        mates = [x for x in rulers if x['civId'] == r['civId'] and x['unique'] and 'basedOn' not in x['unique'] and '(' not in x['unique']['name']]
        if not mates:
            sys.exit(f"{r['id']}: no catalogue soldier of its state to lead with")
        pick = min(mates, key=lambda x: (used[('cat', x['id'])], rulers.index(x)))
        used[('cat', pick['id'])] += 1
        u = dict(pick['unique'])
        u.pop('pdf', None)
        u['name'] = f"{u['name']} ({r['name']})"
        r['unique'] = u
# every 11th keeps a name of its own (shop and collection tell them apart by it)
taken = {r['unique']['name'].lower() for r in rulers if not plain.get(r['id'])}
for r in rulers:
    why = plain.get(r['id'])
    if not why:
        continue
    own = [a for a in civs[r['civId']].get('army', []) if is_soldier(a)]
    if not own:
        sys.exit(f"{r['id']}: its 11th is only a {why}, and its state has no soldier of its own to lead with")
    lvl = int(r['legacy'].split(':')[1]) if r['legacy'] else 0
    army = civs[r['civId']]['army']
    free = lambda a: dealt_name(r['civId'], a).lower() not in taken
    # a state's soldier that only repeats a common soldier's name (Ağır döyüş arabası) is the last choice
    plainish = lambda a: any(n in dealt_name(r['civId'], a).lower() for n in common_names(r['civId']))
    if lvl and army[lvl - 1] in own and free(army[lvl - 1]) and not plainish(army[lvl - 1]):
        pick = army[lvl - 1]
    else:
        pick = min(own, key=lambda a: (plainish(a), not free(a), used[(r['civId'], a)], own.index(a)))
    used[(r['civId'], pick)] += 1
    name = soldier_name(r['civId'], pick)
    dealt = dealt_name(r['civId'], pick)
    if dealt.lower() in taken:
        # every soldier of the state is someone's 11th already: this ruler's own company of them
        name, dealt = f"{name} ({r['name']})", f"{dealt} ({r['name']})"
    taken.add(dealt.lower())
    b = balance({k: units_tbl['base'][pick].get(k, 1) for k in ('hp', 'attack', 'defense', 'move', 'range')})
    r['unique'] = {'name': name, 'role': role_of(pick), **b, 'basedOn': pick}
    if why == 'yeni':
        ADDED.append((r['id'], name))
        continue
    src_row = next(x for x in src['rulers'] if civ_of[x['faction']] == r['civId'] and f"{r['civId']}.{slug(x['name'])}" == r['id'])
    r['unique']['pdf'] = {'name': src_row['unit'], **{k: src_row[k] for k in ('hp', 'attack', 'defense', 'move')}}
    REPLACED.append((r['id'], src_row['unit'], why, r['unique']['name']))

# ---- names that fit the man and his age (scripts/soldier-names.py): no Strelets for Ryurik, no redcoats in 1066 ----
import importlib.util
_spec = importlib.util.spec_from_file_location('soldier_names', ROOT / 'scripts/soldier-names.py')
_names = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_names)
if set(_names.RENAME) - {r['id'] for r in rulers}:
    sys.exit('soldier-names.py renames rulers who are not here: ' + str(sorted(set(_names.RENAME) - {r['id'] for r in rulers})))
for r in rulers:
    if r['id'] in _names.RENAME:
        r['unique']['was'] = r['unique']['name']
        r['unique']['name'] = _names.RENAME[r['id']]['name']
    u, a = r['unique'], r['unique'].get('basedOn')
    look = _names.RENAME.get(r['id'], {}).get('look') or units_tbl['looks'].get(a, a)
    # a man with a gun is no "Oxçu" and no "Nizəçi"
    if a and u['range'] >= 2 and a not in units_tbl['cavalry']:
        u['role'] = 'Tüfəngçi' if look in ('teppo', 'guard', 'grenadier', 'janissary') else 'Oxçu'
twice = [n for n, k in collections.Counter(r['unique']['name'].lower() for r in rulers).items() if k > 1]
if twice:
    sys.exit(f'two rulers lead with the same soldier: {twice}')
write_units(rulers)
for r in rulers:
    r['name'] = _names.RULER_NAMES.get(r['id'], r['name'])
for r in rulers:
    r['unique'].pop('was', None)

out = {
    '_doc': 'Generated by scripts/build-roster.py from docs/roster/pdf-extract.json (the ruler catalogue PDF). Do not edit by hand.',
    'civs': {fac: civ for fac, civ in civ_of.items()},
    # dropped ids of rulers the catalogue had twice: whoever owns one owns the ruler it points to
    'merged': MERGED,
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
    for rid, was, why, now in REPLACED:
        print(f'  {rid}: {was} ({why}) -> {now}')
    print(f"{len(REPLACED)} rulers lead with their state's own soldier instead of a cannon, a ship or a common soldier")
    print(f"{len(ADDED)} new rulers (602 list) lead with their state's own soldier; {len(MERGED)} doubles merged")
    print(f"{len(rulers)} rulers in {len(civ_of)} states: {dict(c)}; {sum(1 for r in rulers if r['legacy'])} carry an old id; {sum(1 for r in rulers if 'pdf' in r['unique'])} units balanced or renamed")
    for rar in ('standard', 'rare', 'epic', 'legendary'):
        ps = [power(r['unique']) for r in rulers if r['rarity'] == rar]
        print(f'  {rar}: power {min(ps)}..{max(ps)}, mean {sum(ps) / len(ps):.1f}')
