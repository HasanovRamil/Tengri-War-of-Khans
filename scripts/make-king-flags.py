"""The flag of every ruler who has his own portrait -> godot/art/king_flags/<roster id>.webp (96x72), and
shared/soldier-art.json "flags": which flag each ruler's soldiers carry. A ruler still without a portrait takes the
flag of a ruler of the same state and age; with none, the game uses the state's flag (godot/art/flags).
Run after new files in godot/art/kings, then scripts/sync-shared.ts."""
import importlib.util, json
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('soldier_art', ROOT / 'scripts/make-soldier-art.py')
sa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sa)
OUT = ROOT / 'godot/art/king_flags'
W, H = 96, 72


# a banner hung in the middle of its pole: only half of it lies right of the pole
# the Mughals' pennant and Ibrahim's tricolour do not fit the oblong cloth: their men carry the flag of the state
SKIP = {'rome.septimi-sever', 'afshar.ibrahim-sah-efsar', 'macedon.i-antiqon-birgoz'}
# rulers with an older picture name (rulers.json "portrait") whose flag is not the one of their state
OWN = set('''china.qin-si-huanq china.han-vudi england.viktoriya england.boyuk-alfred england.etelstan france.napoleon
    france.sarlman france.xlodviq georgia.ii-irakli georgia.i-teymuraz japan.toyotomi-hideyosi japan.tokuqava-ieyasu
    mongols.hulaku-xan mongols.qazan-xan ottoman.fatih-sultan-mehmed ottoman.ii-beyazid ottoman.osman-qazi
    ottoman.orxan-qazi ottoman.i-murad ottoman.yildirim-beyazid ottoman.i-mehmed-celebi ottoman.ii-murad
    ottoman.iii-selim poland.iii-yan-sobieski russia.i-pyotr russia.ii-yekaterina russia.iv-ivan russia.ryurik
    russia.oleq spain.izabella-i'''.split())
# the flag of these states is the one in the portraits of their rulers, and drawn better: only the rulers in OWN,
# and those who had a flag of their own already, get another one
STATE = set('avar europeanHuns gokturk goldenHorde greatHuns ottoman safavid seljuk sparta timurid vikings mughal maratha'.split())
# drawn by hand (96x72): a triangular or hanging flag that cannot be pulled straight into the soldiers' oblong cloth
HAND = ROOT / 'scripts/king-flags'


def flag(path):
    """The cloth pulled straight. Tails and fringes at the fly are left off, of a tall hanging banner the upper part is taken."""
    img = np.asarray(Image.open(path).convert('RGBA'))
    alpha = img[..., 3] > 110
    x, r, top, bot = sa.cloth(alpha, sa.pole_right(alpha))
    n = len(top)
    top, bot = np.array(top), np.array(bot)
    tall = np.median(bot - top)
    # solid columns: as high as the cloth is at the pole, and without gaps
    ref = np.median((bot - top)[3:max(6, n // 3)])
    fill = np.array([alpha[top[i]:bot[i] + 1, x + i].mean() * min(1, (bot[i] - top[i]) / ref) for i in range(n)])
    good = np.where(fill > .86)[0]
    last = int(good[-1]) if len(good) else n - 1
    while last > n * .45 and fill[max(0, last - 4):last + 1].min() < .8:
        last -= 1
    rgb = img[..., :3].copy()
    hole = (img[..., 3] < 200).astype(np.uint8)
    rgb = cv2.inpaint(rgb, hole & cv2.dilate(1 - hole, np.ones((15, 15), np.uint8)), 3, cv2.INPAINT_TELEA).astype(np.float32)
    # hung from a crossbar: start below the bar and its loops
    bar = 0
    rows = np.array([alpha[y, x + 3:x + last - 2].mean() for y in range(int(np.median(top)), int(np.median(top)) + 22)])
    if rows[:12].min() < .85:
        bar = int(np.where(rows < .93)[0][-1]) + 2
    out = np.zeros((H, W, 3), np.float32)
    for i in range(W):
        k = int(round(2 + i / (W - 1) * (last - 4)))
        a, b = top[k] + 2 + bar, bot[k] - 2
        if tall > 1.12 * n:
            b = min(b, a + int(last * .85))
        ys = np.linspace(a, max(a + 4, b), H)
        y0 = np.floor(ys).astype(int)
        t = (ys - y0)[:, None]
        col = rgb[:, x + k]
        out[:, i] = col[y0] * (1 - t) + col[np.minimum(y0 + 1, len(col) - 1)] * t
    return Image.fromarray(out.astype(np.uint8)), n


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    data = json.loads(sa.DATA.read_text())
    rulers = {r['id']: r for r in json.loads((ROOT / 'shared/roster.json').read_text())['rulers']}
    flags = {}
    want = [i for ids in data['sets'].values() for i in ids]
    # rulers whose men wear a borrowed set carry their own flag too
    want += [i for i, r in rulers.items() if i not in set(want) and (i in data['borrow'] or r['civId'] in data['borrow'])]
    want += sorted(OWN - set(want))
    had = data.get('flags', {})
    for i in want:
        if rulers[i]['civId'] in STATE and i not in OWN and had.get(i) != i:
            continue
        if (rulers[i]['portrait'] == i or i in OWN) and i not in SKIP:
            hand = HAND / f'{i}.png'
            img, n = (Image.open(hand).convert('RGB'), 100) if hand.exists() else flag(ROOT / f"godot/art/kings/{rulers[i]['portrait']}.webp")
            img.save(OUT / f'{i}.webp', 'WEBP', lossless=True, quality=100, method=6)
            flags[i] = i
            if not 60 < n < 140:
                print('look at the flag of', i, n)
    for ids in data['sets'].values():
        for i in ids:
            if i not in flags and not rulers[i]['legacy'] and rulers[i]['civId'] not in STATE:
                near = [j for j in ids if flags.get(j) == j and rulers[j]['civId'] == rulers[i]['civId']]
                if near:
                    flags[i] = min(near, key=lambda j: abs(ids.index(j) - ids.index(i)))
    for f in OUT.glob('*.webp'):
        if f.stem not in flags.values():
            f.unlink()
    data['flags'] = dict(sorted(flags.items()))
    sa.write(data)
    print(len(set(flags.values())), 'flags,', len(flags), 'rulers;', len(want) - len(flags), 'carry the flag of their state')
