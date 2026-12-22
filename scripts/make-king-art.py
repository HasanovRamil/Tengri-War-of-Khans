"""Gemini hökmdar şəkli -> godot/art/kings/<civ>_<n>.webp (256, şəffaf, itkisiz) və godot/art/portraits/<civ>_<n>.webp (256, dairəvi).
Kataloq hökmdarı üçün yalnız birinci: godot/art/kings/<roster id>.webp; sonra scripts/build-roster.py onu "portrait" kimi yazır.
Fon (#c3ced6 ətrafında açıq boz-mavi) və ayaq altındakı kölgə silinir; hökmdar, bayraq, dirək və daş təpəcik qalır."""
import sys, numpy as np, cv2
from PIL import Image, ImageDraw, ImageFilter

def _flood(cand):
    """Kənara bitişik namizəd piksellər (cand: bool)"""
    n, lab = cv2.connectedComponents(cand.astype(np.uint8), connectivity=4)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    keep = np.zeros(n, bool); keep[edge] = True; keep[0] = False
    return keep[lab]

def _background(im):
    """Fonun rəngi hər pikseldə (yumşaq qradiyent): kənardan tutulan fona 2-ci dərəcəli səth"""
    h, w, _ = im.shape
    corner = np.concatenate([im[:12, :12].reshape(-1, 3), im[:12, -12:].reshape(-1, 3)])
    seed = _flood(np.abs(im - np.median(corner, 0)).max(2) < 16)
    ys, xs = np.where(seed)
    pick = np.random.default_rng(0).choice(len(ys), min(20000, len(ys)), replace=False)
    f = lambda y, x: np.stack([np.ones_like(x), x, y, x * y, x * x, y * y], -1)
    k = np.linalg.lstsq(f(ys[pick] / h, xs[pick] / w), im[ys[pick], xs[pick]].astype(np.float64), rcond=None)[0]
    gy, gx = np.mgrid[0:h, 0:w]
    return f(gy / h, gx / w) @ k

def cutout(path):
    im = np.array(Image.open(path).convert('RGB')).astype(np.int16)
    h, w, _ = im.shape
    dist = np.abs(im - _background(im)).max(2)
    mx, mn = im.max(2), im.min(2)
    # ayaq altındakı kölgə: yalnız şəklin aşağısında, az doymuş mavimtıl-boz, fondan tünd
    low = np.arange(h)[:, None] > h * 0.82
    shadow = low & ((mx - mn) < 34) & (im[..., 2] >= im[..., 0] - 4) & (mx > 120) & (mx < 226)
    # dar yarıqlardan ağ bayrağın içinə sızmasın: namizəd sahə "açılır" (opening)
    cand = cv2.morphologyEx(((dist < 11) | shadow).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) > 0
    gone = _flood(cand)
    # qapalı boşluqlar (yayın içi, dirəklə bayraq arası, qolun altı): fonla eyni, hamar sahə
    n, lab, st, _ = cv2.connectedComponentsWithStats(((dist < 8) & ~gone).astype(np.uint8), connectivity=4)
    for c in range(1, n):
        if st[c, cv2.CC_STAT_AREA] >= 90:
            m = lab == c
            if dist[m].mean() < 4.0:
                gone |= m
    gone = cv2.morphologyEx(gone.astype(np.uint8), cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8)) > 0
    # kənarda qalan yarımfon piksellər (haşiyə): 3 piksel içəri, yalnız fona yaxın rənglər
    for _ in range(3):
        gone |= (cv2.dilate(gone.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & (dist < 34)
    alpha = np.where(gone, 0, 255).astype(np.uint8)
    # kiçik adacıqları təmizlə
    n, lab, st, _ = cv2.connectedComponentsWithStats((alpha > 0).astype(np.uint8))
    keep = np.zeros(n, bool)
    keep[1:] = st[1:, cv2.CC_STAT_AREA] > 400
    alpha = np.where(keep[lab], 255, 0).astype(np.uint8)
    alpha = cv2.erode(alpha, np.ones((3, 3), np.uint8))
    alpha = cv2.GaussianBlur(alpha, (3, 3), 0)
    return Image.fromarray(np.dstack([im.astype(np.uint8), alpha]), 'RGBA')

def fit(img, size=256, pad=2):
    bb = img.getbbox(); img = img.crop(bb)
    s = (size - 2 * pad) / max(img.size)
    img = img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.alpha_composite(img, ((size - img.width) // 2, size - pad - img.height))
    return out

def portrait(cut, size=256):
    a = np.array(cut)[..., 3]
    h, w = a.shape
    fig = a[:, : int(w * 0.56)] > 0          # hökmdar solda, dirək sağda
    ys = np.where(fig.any(1))[0]; top, bot = ys[0], ys[-1]
    fh = bot - top
    head = fig[top: top + int(fh * 0.32)]
    xs = np.where(head.any(0))[0]; cx = (xs[0] + xs[-1]) / 2
    side = int(fh * 0.62)
    x0 = int(cx - side / 2); y0 = int(top - fh * 0.03)
    crop = Image.fromarray(np.array(cut)).crop((x0, y0, x0 + side, y0 + side)).resize((size, size), Image.LANCZOS)
    S = size * 4
    bg = Image.new('RGBA', (size, size), (27, 36, 62, 255))
    bg.alpha_composite(crop)
    m = Image.new('L', (S, S), 0); ImageDraw.Draw(m).ellipse((8, 8, S - 8, S - 8), fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0)); out.paste(bg, (0, 0), m)
    ring = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(ring).ellipse((8, 8, S - 8, S - 8), outline=(232, 192, 78, 255), width=22)
    out.alpha_composite(ring.resize((size, size), Image.LANCZOS))
    return out

if __name__ == '__main__':
    src, kpath = sys.argv[1:3]
    c = cutout(src)
    fit(c).save(kpath, 'WEBP', lossless=True, quality=100, method=6)  # oyun yalnız webp oxuyur
    if len(sys.argv) > 3:
        portrait(c).save(sys.argv[3], 'WEBP', quality=90)
