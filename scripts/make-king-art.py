"""Gemini hökmdar şəkli -> godot/art/kings/<civ>_<n>.webp (256, şəffaf, itkisiz) və godot/art/portraits/<civ>_<n>.webp (256, dairəvi).
Fon (#c3ced6 ətrafında açıq boz-mavi) və ayaq altındakı kölgə silinir; hökmdar, bayraq, dirək və daş təpəcik qalır."""
import sys, numpy as np, cv2
from PIL import Image, ImageDraw, ImageFilter

def cutout(path):
    im = np.array(Image.open(path).convert('RGB')).astype(np.int16)
    h, w, _ = im.shape
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    mx, mn = im.max(2), im.min(2)
    # fon və kölgə: az doymuş, mavimtıl-boz (b >= r), orta-açıq
    bgish = ((mx - mn) < 34) & (b >= r - 4) & (mx > 120)
    # fondan açıq ağ (məs. Hollandiya bayrağının ağ zolağı) fon deyil: kölgə fondan tünd olur, açıq olmur
    corner = np.concatenate([im[:8, :8].reshape(-1, 3), im[:8, -8:].reshape(-1, 3), im[-8:, -8:].reshape(-1, 3)])
    bgmax = int(np.median(corner.max(1)))
    bgish &= mx <= bgmax + 12
    mask = np.zeros((h + 2, w + 2), np.uint8)
    cand = np.where(bgish, 0, 1).astype(np.uint8)
    # kənarlardan sel: yalnız fona bitişik fon rəngli piksellər silinir
    flood = cand.copy()
    for x in range(w):
        for y in (0, h - 1):
            if flood[y, x] == 0: cv2.floodFill(flood, mask, (x, y), 2)
    for y in range(h):
        for x in (0, w - 1):
            if flood[y, x] == 0: cv2.floodFill(flood, mask, (x, y), 2)
    alpha = np.where(flood == 2, 0, 255).astype(np.uint8)
    # kiçik deşikləri və adacıqları təmizlə
    n, lab, st, _ = cv2.connectedComponentsWithStats((alpha > 0).astype(np.uint8))
    keep = np.zeros(n, bool)
    keep[1:] = st[1:, cv2.CC_STAT_AREA] > 400
    alpha = np.where(keep[lab], 255, 0).astype(np.uint8)
    alpha = cv2.erode(alpha, np.ones((2, 2), np.uint8))
    alpha = cv2.GaussianBlur(alpha, (3, 3), 0)
    rgba = np.dstack([im.astype(np.uint8), alpha])
    return Image.fromarray(rgba, 'RGBA')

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
    src, kpath, ppath = sys.argv[1:4]
    c = cutout(src)
    fit(c).save(kpath, 'WEBP', lossless=True, quality=100, method=6)  # oyun yalnız webp oxuyur
    portrait(c).save(ppath, 'WEBP', quality=90)
