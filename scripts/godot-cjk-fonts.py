"""Make godot/fonts/NotoSans{SC,JP,KR}.ttf: Google's variable Noto Sans SC/JP/KR (SIL OFL 1.1) cut down to the
characters of the game's Chinese, Japanese and Korean texts plus each language's common set, so a player's
name in those scripts shows too. Run again after the texts change:
    python3 -m pip install fonttools
    python3 scripts/godot-cjk-fonts.py              (downloads the full fonts once into /tmp/noto-cjk)
    python3 scripts/godot-cjk-fonts.py --check      (fails if a text has a character the fonts lack)
"""
import glob, json, os, sys, urllib.request
from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
SRC = '/tmp/noto-cjk'
LANG = {'SC': 'zh', 'JP': 'ja', 'KR': 'ko'}
URL = 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosans{0}/NotoSans{1}%5Bwght%5D.ttf'


def texts(lang):
    """Every character of the game's texts in one language"""
    s = set()

    def walk(o, take):
        if isinstance(o, str):
            if take:
                s.update(o)
        elif isinstance(o, list):
            for v in o:
                walk(v, take)
        elif isinstance(o, dict):
            for k, v in o.items():
                walk(v, take or k == lang)

    walk(json.load(open(f'{ROOT}/shared/i18n/{lang}.json', encoding='utf8')), True)
    for p in glob.glob(f'{ROOT}/shared/*.json'):
        walk(json.load(open(p, encoding='utf8')), False)
    for p in glob.glob(f'{ROOT}/godot/scripts/*.gd'):  # the update bar and the soldiers' voice line
        for line in open(p, encoding='utf8'):
            if f'"{lang}":' in line:
                s.update(line)
    return {c for c in s if ord(c) > 0x2E7F}  # letters, digits and symbols come from the game's own fonts


def table(enc, rows):
    s = set()
    for a in rows:
        for b in range(0xA1, 0xFF):
            try:
                s.update(bytes([a, b]).decode(enc))
            except UnicodeDecodeError:
                pass
    return s


COMMON = {
    'SC': table('gb2312', range(0xA1, 0xAA)) | table('gb2312', range(0xB0, 0xD8)),  # GB2312 level 1: 3755 hanzi
    'JP': table('euc_jp', range(0xA1, 0xA9)) | table('euc_jp', range(0xB0, 0xD0)) | {chr(c) for c in range(0x3040, 0x3100)},
    'KR': table('euc_kr', range(0xA1, 0xAD)) | table('euc_kr', range(0xB0, 0xC9)) | {chr(c) for c in range(0x3130, 0x3190)},
}
BASE = {chr(c) for c in range(0x3000, 0x3040)} | {chr(c) for c in range(0xFF01, 0xFF5F)}

bad = 0
for region, lang in LANG.items():
    out = f'{ROOT}/godot/fonts/NotoSans{region}.ttf'
    want = texts(lang)
    if '--check' in sys.argv:
        have = TTFont(out).getBestCmap()
        miss = sorted(c for c in want if ord(c) not in have and not (0x1F000 <= ord(c) or 0xFE00 <= ord(c) <= 0xFE0F))
        if miss:
            bad += 1
            print(f'{region}: the {lang} texts use characters the font lacks: {"".join(miss)}')
        continue
    os.makedirs(SRC, exist_ok=True)
    full = f'{SRC}/NotoSans{region}.ttf'
    if not os.path.exists(full):
        urllib.request.urlretrieve(URL.format(region.lower(), region), full)
    f = TTFont(full)
    cmap = f.getBestCmap()
    chars = {c for c in want | COMMON[region] | BASE if ord(c) > 0x2E7F and ord(c) in cmap}
    opts = subset.Options()
    opts.layout_features = ['*']
    opts.name_IDs = ['*']
    opts.notdef_outline = True
    opts.hinting = False
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=[ord(c) for c in chars])
    sub.subset(f)
    f.save(out)
    print(f'{region}: {len(chars)} characters, {os.path.getsize(out) // 1024} KB')
if '--check' in sys.argv:
    print('the fonts cover every Chinese, Japanese and Korean text' if not bad else 'run: python3 scripts/godot-cjk-fonts.py')
sys.exit(1 if bad else 0)
