"""The Göktürk flag: the golden wolf head on the blue sky (scripts/king-flags/art/gokturk-wolf.svg, needs rsvg-convert).
Repaints godot/art/flags/gokturk.webp and the cloth in every picture that carries it: the state's rulers
(godot/art/kings) and its soldiers (godot/art/soldiers, where the cloth is comes from shared/soldier-art.json).
The old mark is lifted off the cloth and its folds stay. Runs once per picture: without a green mark nothing changes."""
import importlib.util, io, json, subprocess
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('soldier_art', ROOT / 'scripts/make-soldier-art.py')
sa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sa)
ART = ROOT / 'godot/art'
FILL = .84  # height of the wolf on the cloth


def wolf(h):
    png = subprocess.run(['rsvg-convert', '-h', str(h * 4), ROOT / 'scripts/king-flags/art/gokturk-wolf.svg'], check=True, capture_output=True).stdout
    im = Image.open(io.BytesIO(png)).convert('RGBA')
    im = im.crop(im.getbbox())
    return np.asarray(im).astype(np.float32)


def lift(rgb, area):
    """Take the green wolf off: the cloth's blue grows over it"""
    r, g, b = (rgb[..., i].astype(int) for i in range(3))
    m = (area & (g > b + 6) & (g > r + 12)).astype(np.uint8)
    if m.sum() < 40:
        return None
    k = max(5, int(area.any(0).sum() * .07) | 1)
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((k * 2 + 1, k * 2 + 1), np.uint8))
    m = cv2.dilate(m, np.ones((5, 5), np.uint8)) & cv2.erode(area.astype(np.uint8), np.ones((3, 3), np.uint8))
    out = cv2.inpaint(rgb.astype(np.uint8), m, 5, cv2.INPAINT_TELEA).astype(np.float32)
    soft = cv2.GaussianBlur(out, (0, 0), 2)
    return np.where(m[..., None] > 0, soft, out)


def paint(rgb, x0, top, bot):
    """The wolf laid on the cloth, following its upper and lower edge, darker in the folds"""
    n, mid = len(top), len(top) // 2
    high = float(np.median(np.array(bot) - np.array(top)))
    w = wolf(256)
    wh, ww = w.shape[:2]
    size = min(high * FILL, n * .86 * wh / ww)
    wide = size * ww / wh
    light = cv2.GaussianBlur(rgb.mean(2), (0, 0), 1.5)
    ref = np.median([light[(top[i] + bot[i]) // 2, x0 + i] for i in range(n)])
    S = 4  # samples per pixel
    for i in range(n):
        for y in range(top[i] + 1, bot[i]):
            acc = np.zeros(4, np.float32)
            for a in range(S):
                for b in range(S):
                    fx = i + (a + .5) / S - mid
                    fy = ((y + (b + .5) / S - top[i]) / max(1, bot[i] - top[i]) - .5) * high
                    u, v = int((fx / wide + .5) * ww), int((fy / size + .5) * wh)
                    if 0 <= u < ww and 0 <= v < wh:
                        p = w[v, u]
                        acc += np.array([p[0] * p[3], p[1] * p[3], p[2] * p[3], p[3]], np.float32)
            if acc[3] > 0:
                al = acc[3] / 255 / S / S
                shade = np.clip((light[y, x0 + i] / ref) ** 1.1, .62, 1.18)
                rgb[y, x0 + i] = rgb[y, x0 + i] * (1 - al) + np.clip(acc[:3] / acc[3] * shade, 0, 255) * al


def cloth_mask(shape, x0, top, bot):
    m = np.zeros(shape, bool)
    for i in range(len(top)):
        m[top[i]:bot[i] + 1, x0 + i] = True
    return m


def do(path, where):
    im = np.asarray(Image.open(path).convert('RGBA')).astype(np.float32).copy()
    x0, top, bot = where(im[..., 3] > 110)
    rgb = lift(im[..., :3], cloth_mask(im.shape[:2], x0, top, bot))
    if rgb is None:
        return False
    paint(rgb, x0, top, bot)
    im[..., :3] = rgb
    Image.fromarray(im.clip(0, 255).astype(np.uint8), 'RGBA').save(path, 'WEBP', lossless=True, quality=100, method=6, exact=False)
    return True


def king_cloth(alpha):
    x, _, top, bot = sa.cloth(alpha, sa.pole_right(alpha))
    return x, list(map(int, top)), list(map(int, bot))


if __name__ == '__main__':
    cloths = json.loads(sa.DATA.read_text())['cloth']
    f = ART / 'flags/gokturk.webp'
    im = np.asarray(Image.open(f).convert('RGB')).astype(np.float32)
    h, w = im.shape[:2]
    rgb = lift(im, np.ones((h, w), bool))
    if rgb is not None:
        paint(rgb, 0, [0] * w, [h - 1] * w)
        Image.fromarray(rgb.clip(0, 255).astype(np.uint8)).save(f, 'WEBP', quality=92, method=6)
    n = 0
    for p in sorted((ART / 'kings').glob('gokturk[._]*.webp')):
        n += do(p, king_cloth)
    for p in sorted(ART.glob('soldiers/gokturk*.webp')) + sorted(ART.glob('soldiers/royal_gokturk*.webp')):
        c = cloths.get(p.stem)
        if c:
            n += do(p, lambda _a, c=c: (int(c['x']), list(map(int, c['top'])), list(map(int, c['bottom']))))
        else:
            print('no cloth known:', p.name)
    print(n, 'pictures repainted')
