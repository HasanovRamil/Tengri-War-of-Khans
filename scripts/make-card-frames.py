"""Gemini kart çərçivələri -> godot/art/ui/lp_card_<nadirlik>.webp (nine-slice üçün).

İstifadə: python3 scripts/make-card-frames.py standard.png rare.png epic.png legendary.png
Gemini şəkli: ağ fonda düzbucaqlı çərçivə, içi düz magenta (#FF00FF), bəzək yalnız künclərdə.
- Ağ fon kənardan sel ilə tapılır və şəffaf edilir; Əfsanəvinin parıltısı ağdan "ayrılaraq" yarı-şəffaf qalır.
- İçdəki magenta (və kənarındakı çəhrayı haşiyə) nadirliyin tünd rəngi ilə doldurulur: kartın fonu olur.
- Şəkil kəsilir və W enində saxlanılır; çap edilən rəqəmlər (künc ölçüsü, iç pəncərənin yeri)
  godot/scripts/collection.gd-dəki CARD_ART_* sabitlərinə yazılır."""
import sys, numpy as np, cv2
from PIL import Image

NAMES = ["standard", "rare", "epic", "legendary"]
FILL = {"standard": (52, 47, 42), "rare": (24, 38, 62), "epic": (44, 28, 62), "legendary": (66, 44, 20)}
W = 512


def frame(path, fill):
    im = np.array(Image.open(path).convert("RGB")).astype(np.int16)
    h, w, _ = im.shape
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    # magenta: the inside window, the part connected to the centre
    mag = ((r - g) > 70) & ((b - g) > 70) & (r > 120) & (b > 120)
    n, lab = cv2.connectedComponents(mag.astype(np.uint8))
    inner = lab == lab[h // 2, w // 2]
    # the window's box, then grow it a few px over the pinkish rim
    ys, xs = np.where(inner)
    win = [xs.min(), ys.min(), xs.max(), ys.max()]
    grow = cv2.dilate(inner.astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    pink = grow & (((r - g) > 25) & ((b - g) > 25))
    fillm = inner | pink
    # the white background: whitish pixels flooded from the border
    whitish = (im.min(2) > 200).astype(np.uint8)
    n, lab = cv2.connectedComponents(whitish)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(edge))
    # un-mix from white: a = how far from white; colour = (c - (1-a)*255) / a
    a = (255 - im.min(2)).astype(np.float32) / 255.0
    a = np.clip(a * 1.6, 0, 1)
    alpha = np.where(bg, a, 1.0)
    safe = np.maximum(alpha, 1e-3)[..., None]
    rgb = np.where(bg[..., None], (im - (1 - safe) * 255) / safe, im)
    rgb = np.clip(rgb, 0, 255)
    rgb[fillm] = fill
    alpha[fillm] = 1.0
    out = np.dstack([rgb.astype(np.uint8), (alpha * 255).astype(np.uint8)])
    img = Image.fromarray(out, "RGBA")
    # crop to what is visible (faint glow under 4% is dropped)
    a8 = np.array(img)[..., 3]
    ys, xs = np.where(a8 > 10)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    img = img.crop(box)
    s = W / img.width
    img = img.resize((W, round(img.height * s)), Image.LANCZOS)
    inset = [round((win[0] - box[0]) * s), round((win[1] - box[1]) * s),
             round((box[2] - 1 - win[2]) * s), round((box[3] - 1 - win[3]) * s)]
    return img, inset


if __name__ == "__main__":
    paths = sys.argv[1:5]
    assert len(paths) == 4, __doc__
    for name, p in zip(NAMES, paths):
        img, inset = frame(p, FILL[name])
        img.save("godot/art/ui/lp_card_%s.webp" % name, "WEBP", quality=92, method=6)
        print(name, img.size, "window inset l,t,r,b =", inset)
