#!/usr/bin/env python3
"""Mancanağı olmayan dörd dəstin mancanaq şəkli: Hitt dəstinin maşını + həmin dəstin öz döyüşçüsü (Ramil, 23 dekabr 2026).

  python3 scripts/make-weak-catapults.py   → godot/art/soldiers/{aztec,inca,zulu,mali}_catapult.webp + soldier-art.json "cloth"
"""
import json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / 'godot/art/soldiers'


def cut(img, polygons=(), ellipses=()):
    m = Image.new('L', (1024, 1024))
    d = ImageDraw.Draw(m)
    for p in polygons:
        d.polygon([(x * 4, y * 4) for x, y in p], fill=255)
    for e in ellipses:
        d.ellipse([v * 4 for v in e], fill=255)
    m = m.resize((256, 256), Image.LANCZOS)
    out = Image.new('RGBA', (256, 256))
    out.paste(img, (0, 0), m)
    return out


def biggest(img):
    """Only the largest connected piece: no crumbs of the pole's ropes"""
    a = np.array(img)
    lab, n = ndimage.label(a[..., 3] > 40)
    keep = lab == 1 + int(np.argmax(ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))))
    a[~ndimage.binary_dilation(keep, iterations=2)] = 0
    return Image.fromarray(a)


def load(name):
    return Image.open(ART / f'{name}.webp').convert('RGBA')


# the man of each set without his flag pole: left of the pole, and the shield that hangs over it
MEN = {
    'aztec': ('aztec_warrior', [[(0, 0), (136, 0), (136, 256), (0, 256)]], [(103, 121, 148, 195)]),
    'inca': ('inca_warrior', [[(0, 0), (136, 0), (136, 256), (0, 256)], [(112, 130), (147, 124), (147, 190), (112, 196)]], []),
    'zulu': ('zulu_warrior', [[(0, 0), (135, 0), (135, 256), (0, 256)]], [(103, 121, 147, 200)]),
    'mali': ('mali_warrior', [[(0, 0), (136, 0), (136, 256), (0, 256)]], [(102, 118, 149, 196)]),
}

if __name__ == '__main__':
    hitt = load('hittite_catapult')
    machine = cut(hitt, [[(0, 0), (97, 0), (97, 188), (121, 188), (121, 226), (110, 230), (110, 256), (0, 256)]])
    pole = cut(hitt, [[(184, 0), (256, 0), (256, 256), (184, 256)]])
    data = json.loads((ROOT / 'shared/soldier-art.json').read_text(encoding='utf-8'))
    for name, (src, polys, ells) in MEN.items():
        man = biggest(cut(load(src), polys, ells))
        man = man.crop(man.getbbox())
        k = 180 / man.height
        man = man.resize((round(man.width * k), 180), Image.LANCZOS)
        out = pole.copy()
        out.alpha_composite(machine)
        out.alpha_composite(man, (max(0, 183 - man.width), 244 - 180))
        out.save(ART / f'{name}_catapult.webp', quality=92, method=6)
        data['cloth'][f'{name}_catapult'] = data['cloth']['hittite_catapult']
    lines = [f'{json.dumps(k)}:{json.dumps(v, ensure_ascii=False, separators=(",", ":"))}' for k, v in data.items()]
    (ROOT / 'shared/soldier-art.json').write_text('{\n' + ',\n'.join(lines) + '\n}\n', encoding='utf-8')
