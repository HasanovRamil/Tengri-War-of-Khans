"""Gold icons in the style of the game's speaker/note icons: a warm gold gradient (light on top),
a thin lighter rim at the top, a dark navy shadow to the lower right. Drawn at 4x and scaled down.
python3 icons.py OUTDIR"""
import math, sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

N = 1024          # drawing size
OUT = 128         # file size
TOP = (246, 230, 192)
BOT = (196, 145, 62)
SHADOW = (17, 12, 40)


def blank():
    return Image.new("L", (N, N), 0)


def render(mask: Image.Image) -> Image.Image:
    """mask (L, 255 = shape) -> the finished RGBA icon at OUT px"""
    bbox = mask.getbbox()
    y0, y1 = (bbox[1], bbox[3]) if bbox else (0, N)
    grad = Image.new("RGB", (N, N))
    gd = ImageDraw.Draw(grad)
    for y in range(N):
        t = min(1.0, max(0.0, (y - y0) / max(1, y1 - y0)))
        t = t ** 0.9
        c = tuple(int(TOP[i] + (BOT[i] - TOP[i]) * t) for i in range(3))
        gd.line([(0, y), (N, y)], fill=c)
    # a darker rim inside the edge, a light line on the upper edges
    inner = mask.filter(ImageFilter.MinFilter(17))
    rim = ImageChops.subtract(mask, inner)
    dark = Image.new("RGB", (N, N), (150, 98, 30))
    face = Image.composite(dark, grad, rim)
    up = ImageChops.subtract(mask, ImageChops.offset(mask, 0, 10))
    up = ImageChops.multiply(up, rim.filter(ImageFilter.MaxFilter(9)))
    light = Image.new("RGB", (N, N), (255, 244, 214))
    face = Image.composite(light, face, up.point(lambda v: int(v * 0.8)))
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    sh = ImageChops.offset(mask, 22, 30).filter(ImageFilter.GaussianBlur(10)).point(lambda v: int(v * 0.75))
    shadow = Image.new("RGBA", (N, N), SHADOW + (0,))
    shadow.putalpha(sh)
    img.alpha_composite(shadow)
    f = face.convert("RGBA")
    f.putalpha(mask)
    img.alpha_composite(f)
    return img.resize((OUT, OUT), Image.LANCZOS)


def cut(mask, other):
    return ImageChops.subtract(mask, other)


def poly(pts, width=0):
    m = blank()
    d = ImageDraw.Draw(m)
    if width:
        d.line(pts, fill=255, width=width, joint="curve")
    else:
        d.polygon(pts, fill=255)
    return m


def ellipse(box, width=0):
    m = blank()
    d = ImageDraw.Draw(m)
    if width:
        d.ellipse(box, outline=255, width=width)
    else:
        d.ellipse(box, fill=255)
    return m


def rrect(box, r):
    m = blank()
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m


def arc(box, a0, a1, width):
    m = blank()
    ImageDraw.Draw(m).arc(box, a0, a1, fill=255, width=width)
    return m


def union(*ms):
    out = blank()
    for m in ms:
        out = ImageChops.lighter(out, m)
    return out


def yurt():
    # a yurt: the wide low dome, the smoke ring on top, the short round wall with its lattice, the door
    dome = ellipse((110, 230, 914, 700))
    dome = cut(dome, rrect((0, 520, N, N), 0))
    crown = rrect((440, 205, 584, 270), 30)
    wall = rrect((150, 500, 874, 850), 50)
    band = rrect((100, 492, 924, 548), 28)
    body = union(dome, crown, wall, band)
    body = cut(body, poly([(130, 568), (894, 568)], 18))
    # radial roof ribs from the crown
    for x1 in (230, 370, 654, 794):
        body = cut(body, poly([(512, 262), (x1, 492)], 16))
    door = rrect((428, 620, 596, 850), 26)
    body = cut(body, door)
    for x in (250, 340, 684, 774):
        body = cut(body, poly([(x - 38, 620), (x + 38, 800)], 15))
        body = cut(body, poly([(x + 38, 620), (x - 38, 800)], 15))
    return body


def bubble():
    b = rrect((120, 160, 904, 700), 170)
    tail = poly([(260, 640), (420, 660), (230, 880)])
    return union(b, tail)


def complaint():
    m = bubble()
    m = cut(m, rrect((468, 260, 556, 500), 40))
    m = cut(m, ellipse((462, 540, 562, 640)))
    return m


def coupon():
    t = rrect((90, 270, 934, 754), 60)
    t = cut(t, ellipse((40, 452, 160, 572)))
    t = cut(t, ellipse((864, 452, 984, 572)))
    for y in range(300, 740, 64):
        t = cut(t, rrect((674, y, 698, y + 34), 10))
    # a five-pointed star on the left part
    cx, cy, R, r = 390, 512, 170, 72
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rad = R if i % 2 == 0 else r
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return cut(t, poly(pts))


def voice():
    # a round steppe helmet with a spike and a ball on top, a brim, and two sound arcs
    dome = ellipse((130, 290, 610, 770))
    dome = cut(dome, rrect((0, 560, N, N), 0))
    spike = poly([(355, 130), (385, 130), (420, 320), (320, 320)])
    ball = ellipse((330, 90, 410, 170))
    brim = rrect((100, 540, 640, 620), 36)
    cheek_l = poly([(140, 600), (300, 600), (285, 740), (190, 810)])
    cheek_r = poly([(440, 600), (600, 600), (550, 810), (455, 740)])
    nose = rrect((346, 600, 394, 740), 20)
    helm = union(dome, spike, ball, brim, cheek_l, cheek_r, nose)
    helm = cut(helm, poly([(170, 470), (570, 470)], 14))
    a1 = arc((540, 330, 820, 710), -48, 48, 52)
    a2 = arc((500, 210, 940, 830), -48, 48, 52)
    return union(helm, a1, a2)


def globe():
    g = ellipse((140, 140, 884, 884))
    lines = union(
        ellipse((140, 140, 884, 884), 0).point(lambda v: 0),
        ellipse((330, 150, 694, 874), 34),
        poly([(512, 150), (512, 874)], 34),
        poly([(150, 512), (874, 512)], 34),
        arc((160, 20, 864, 470), 30, 150, 30),
        arc((160, 554, 864, 1004), 210, 330, 30),
    )
    g = cut(g, lines)
    return g


def info():
    c = ellipse((130, 130, 894, 894))
    c = cut(c, ellipse((452, 250, 572, 370)))
    c = cut(c, rrect((452, 430, 572, 770), 40))
    return c


def mail():
    e = rrect((110, 250, 914, 774), 60)
    flap = poly([(130, 290), (512, 560), (894, 290)], 44)
    return cut(e, flap)


def flag():
    pole = rrect((220, 120, 290, 900), 30)
    cloth = poly([(280, 170), (820, 200), (720, 380), (840, 560), (280, 540)])
    knob = ellipse((205, 90, 305, 190))
    return union(pole, cloth, knob)


def leaf(cx, cy, ang, L=150, W=62):
    m = Image.new("L", (N, N), 0)
    e = Image.new("L", (L * 2, L * 2), 0)
    ImageDraw.Draw(e).ellipse((L - L // 2 - 10, L - W // 2, L + L // 2 + 10, L + W // 2), fill=255)
    e = e.rotate(ang, resample=Image.BICUBIC)
    m.paste(e, (int(cx - L), int(cy - L)), e)
    return m


def award():
    # a laurel wreath (two branches of leaves along a stem) around a star
    parts = []
    R = 330
    c = (512, 500)
    for side in (-1, 1):
        a0, a1 = (95, 235) if side < 0 else (-55, 85)
        parts.append(arc((c[0] - R, c[1] - R, c[0] + R, c[1] + R), a0, a1, 24))
        for k in range(7):
            # from the bottom up the side: left branch angles grow, right ones shrink
            deg = (100 + k * 20) if side < 0 else (80 - k * 20)
            a = math.radians(deg)
            px, py = c[0] + R * math.cos(a), c[1] + R * math.sin(a)
            tang = deg + 90 if side < 0 else deg - 90
            for out in (1, -1):
                n = 1.0 if out > 0 else -1.0
                ox, oy = math.cos(a) * 46 * n, math.sin(a) * 46 * n
                th = tang + (-28 * out if side < 0 else 28 * out)
                parts.append(leaf(px + ox + 30 * math.cos(math.radians(th)), py + oy + 30 * math.sin(math.radians(th)), -th, 120, 52))
    wreath = union(*parts)
    cx, cy, Rs, r = 512, 470, 200, 86
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rad = Rs if i % 2 == 0 else r
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return union(wreath, poly(pts))


ICONS = {
    "i_yurt": yurt, "i_complaint": complaint, "i_coupon": coupon, "i_voice": voice,
    "i_globe": globe, "i_info": info, "i_mail": mail, "i_flag": flag, "i_award": award,
}

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in ICONS.items():
        render(fn()).save(os.path.join(out, name + ".png"))
        print(name)
