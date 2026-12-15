#!/usr/bin/env python3
"""Android adaptive icon and the boot splash, made from the existing logo (godot/art/ui/logo.webp), unchanged.

Why: without its own adaptive icon, Android took the whole square godot/icon.png as the icon's foreground
and the launcher's mask cut its edges ("ENGR"). Here the whole logo sits inside the part every launcher
shows (the middle 72 of 108 dp), on the icon's own navy. The boot splash used the 512 px square icon at
its own size; now it is the logo alone on a transparent square, stretched to the screen (stretch_mode Keep).

    python3 scripts/make-android-icon.py
Output: godot/art/brand/icon_fg_432.png, icon_bg_432.png, splash.png
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

root = Path(__file__).resolve().parent.parent / "godot"
out = root / "art" / "brand"
out.mkdir(parents=True, exist_ok=True)
logo = Image.open(root / "art" / "ui" / "logo.webp").convert("RGBA")

LOGO_H = 270  # of 432: inside the 264-288 px that every mask keeps, so TENGRI is never cut


def radial(n, c_in, c_out, cy=0.45, r=0.75):
    im = Image.new("RGB", (n, n), c_out)
    px = im.load()
    for y in range(n):
        for x in range(n):
            t = min(1.0, (((x - n / 2) / n) ** 2 + ((y - n * cy) / n) ** 2) ** 0.5 / r)
            px[x, y] = tuple(int(c_in[i] * (1 - t) + c_out[i] * t) for i in range(3))
    return im


# adaptive background: the icon's own navy, a little lighter in the middle
radial(432, (22, 44, 84), (8, 18, 36)).save(out / "icon_bg_432.png")

# adaptive foreground: the whole logo, centred
fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
w = round(logo.width * LOGO_H / logo.height)
fg.alpha_composite(logo.resize((w, LOGO_H), Image.LANCZOS), ((432 - w) // 2, (432 - LOGO_H) // 2 + 2))
fg.save(out / "icon_fg_432.png")

# boot splash: the logo at its own size on a 900 px transparent square with a soft sky glow;
# stretch_mode Keep fits the square to the screen (a 1080 px wide phone shows the logo ~615 px wide)
S = 900
sp = Image.new("RGBA", (S, S), (0, 0, 0, 0))
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse((150, 150, S - 150, S - 150), fill=110)
g = Image.new("RGBA", (S, S), (58, 79, 158, 0))
g.putalpha(glow.filter(ImageFilter.GaussianBlur(110)))
sp.alpha_composite(g)
sp.alpha_composite(logo, ((S - logo.width) // 2, (S - logo.height) // 2))
sp.save(out / "splash.png", optimize=True)
print("ok:", ", ".join(p.name for p in sorted(out.glob("*.png"))))
