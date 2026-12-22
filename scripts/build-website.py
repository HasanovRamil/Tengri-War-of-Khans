#!/usr/bin/env python3
"""Build the website's own images and data from the game's art (python3 scripts/build-website.py).

The website (website/) no longer loads anything from GitHub: it gets small, watermarked copies made here.
  website/img/logo.webp, logo-full.webp, favicon.png, apple-touch-icon.png  the newest brand art (godot/art/brand), favicon on a clear background
  website/img/hero.webp                                                     the hero background (store/itch-background.jpg)
  website/img/kings/<civ>.webp                                              ruler cards: 320 px, watermarked
  website/img/shots/<n>.webp                                                game screenshots: 1280 px, watermarked
  website/data/kingdoms.json                                                the kingdoms shown on the site

Only rulers drawn in the new art style are shown (OLD_STYLE lists the kingdoms still waiting for new art:
take a kingdom out of that list once its godot/art/kings/<civ>.webp is redrawn, then run this again).
Screenshots: every .png/.jpg in store/website-shots/ (outside website/, so the originals are never served) if it has any, else store/itch-screenshots/.
Needs Pillow. `python3 scripts/build-website.py --data` writes only website/data/kingdoms.json (names in every language), `--rulers` only website/img/rulers/.
"""
import json
import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:  # --data needs no Pillow
    Image = ImageDraw = ImageFont = None

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
OUT = os.path.join(ROOT, 'website')
IMG = os.path.join(OUT, 'img')

# kingdoms whose ruler art is still in the old style (smaller, plainer figures): not shown until redrawn
OLD_STYLE = {
    'afshar', 'akkoyunlu', 'ayyubid', 'babylon', 'egypt', 'ghaznavid', 'hephthalite', 'hungary',
    'karakoyunlu', 'khwarazm', 'mongols', 'persia', 'poland', 'prussia', 'saka', 'spain',
}
LOGO = None
MARK = 'TENGRI WAR OF KHANS'


def font(size):
    for f in ('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', '/Library/Fonts/Arial Bold.ttf', 'C:/Windows/Fonts/arialbd.ttf'):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def fit(im, width):
    return im if im.width <= width else im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def watermark(im, logo, text_size, text_alpha, logo_share, logo_alpha):
    """A copy taken from the site is no use to anyone: "TENGRI WAR OF KHANS" in diagonal rows over the whole
    picture and the TENGRI medallion large in the middle"""
    im = im.convert('RGBA')
    w, h = im.size
    # the rows of text, drawn on a larger square, turned 30 degrees and cut back to the picture
    side = int((w * w + h * h) ** 0.5) + 2
    layer = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    f = font(text_size)
    tw, th = d.textbbox((0, 0), MARK, font=f)[2:]
    step_x, step_y = tw + text_size * 2, th * 3
    for row, y in enumerate(range(0, side, step_y)):
        for x in range(-tw + (row % 2) * step_x // 2, side, step_x):
            d.text((x, y), MARK, font=f, fill=(255, 255, 255, text_alpha), stroke_width=1, stroke_fill=(0, 0, 0, text_alpha // 2))
    layer = layer.rotate(30, resample=Image.BICUBIC)
    layer = layer.crop(((side - w) // 2, (side - h) // 2, (side - w) // 2 + w, (side - h) // 2 + h))
    # only over the picture itself, never floating over its transparent background
    from PIL import ImageChops
    layer.putalpha(ImageChops.multiply(layer.getchannel('A'), im.getchannel('A')))
    out = Image.alpha_composite(im, layer)
    # the medallion
    size = int(min(w, h) * logo_share)
    m = logo.resize((size, round(size * logo.height / logo.width)), Image.LANCZOS)
    a = m.getchannel('A').point(lambda v: v * logo_alpha // 255)
    m.putalpha(a)
    out.alpha_composite(m, ((w - m.width) // 2, (h - m.height) // 2))
    out.putalpha(ImageChops.lighter(im.getchannel('A'), out.getchannel('A')))
    return out


def save(im, path, quality=72):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, 'WEBP', quality=quality, method=6)


def main():
    # brand: the newest logo (medallion) and the full TENGRI logo
    medal = Image.open(os.path.join(ROOT, 'godot/art/brand/icon_fg_432.png')).convert('RGBA')
    medal = medal.crop(medal.getbbox())
    global LOGO
    LOGO = medal
    save(fit(medal, 160), os.path.join(IMG, 'logo.webp'), 85)
    full = Image.open(os.path.join(ROOT, 'godot/art/brand/splash.png')).convert('RGBA')
    save(fit(full.crop(full.getbbox()), 560), os.path.join(IMG, 'logo-full.webp'), 85)
    # favicon: the medallion alone on a clear background (no dark square)
    side = max(medal.size)
    square = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    square.paste(medal, ((side - medal.width) // 2, (side - medal.height) // 2), medal)
    square.resize((64, 64), Image.LANCZOS).save(os.path.join(IMG, 'favicon.png'))
    square.resize((180, 180), Image.LANCZOS).save(os.path.join(IMG, 'apple-touch-icon.png'))

    hero = Image.open(os.path.join(ROOT, 'store/itch-background.jpg')).convert('RGB')
    save(fit(hero, 1920), os.path.join(IMG, 'hero.webp'), 70)

    # kingdoms: only the new art style, as small watermarked cards
    civs = json.load(open(os.path.join(ROOT, 'shared/civs.json'), encoding='utf-8'))
    kings_dir = os.path.join(IMG, 'kings')
    os.makedirs(kings_dir, exist_ok=True)
    for f in os.listdir(kings_dir):
        os.remove(os.path.join(kings_dir, f))
    shown = []
    for cid, c in civs.items():
        src = os.path.join(ROOT, 'godot/art/kings', f'{cid}.webp')
        if cid in OLD_STYLE or not os.path.exists(src):
            continue
        im = fit(Image.open(src).convert('RGBA'), 320)
        save(watermark(im, LOGO, 13, 160, 0.6, 140), os.path.join(kings_dir, f'{cid}.webp'), 74)
        shown.append(cid)
    write_kingdoms(civs, shown)
    ruler_cards(civs)

    # screenshots
    src_dir = os.path.join(ROOT, 'store', 'website-shots')
    if not (os.path.isdir(src_dir) and any(f.lower().endswith(('.png', '.jpg', '.jpeg')) for f in os.listdir(src_dir))):
        src_dir = os.path.join(ROOT, 'store/itch-screenshots')
    shots_dir = os.path.join(IMG, 'shots')
    os.makedirs(shots_dir, exist_ok=True)
    for f in os.listdir(shots_dir):
        os.remove(os.path.join(shots_dir, f))
    files = sorted(f for f in os.listdir(src_dir) if f.lower().endswith(('.png', '.jpg', '.jpeg')))
    for i, f in enumerate(files, 1):
        im = fit(Image.open(os.path.join(src_dir, f)).convert('RGB'), 1280)
        save(watermark(im, LOGO, max(18, im.width // 45), 70, 0.45, 110), os.path.join(shots_dir, f'{i}.webp'), 72)
    print(f'logo, hero, {len(shown)} kingdoms ({len(OLD_STYLE)} waiting for new art), {len(files)} screenshots from {os.path.relpath(src_dir, ROOT)}')


def ruler_cards(civs):
    """website/img/rulers/<civ>_<level>.webp: the three main rulers of each kingdom for their own pages
    (server/site-pages.ts), watermarked like the cards; kingdoms in OLD_STYLE get a page without a picture"""
    global LOGO
    if LOGO is None:
        LOGO = Image.open(os.path.join(ROOT, 'godot/art/brand/icon_fg_432.png')).convert('RGBA')
        LOGO = LOGO.crop(LOGO.getbbox())
    out = os.path.join(IMG, 'rulers')
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        os.remove(os.path.join(out, f))
    n = 0
    for cid in civs:
        for level in (1, 2, 3):
            src = os.path.join(ROOT, 'godot/art/kings', f'{cid}_{level - 1}.webp')
            if cid in OLD_STYLE or not os.path.exists(src):
                continue
            im = fit(Image.open(src).convert('RGBA'), 320)
            save(watermark(im, LOGO, 13, 160, 0.6, 140), os.path.join(out, f'{cid}_{level}.webp'), 74)
            n += 1
    print(f'{n} ruler pictures')


# the site's languages besides Azerbaijani (the game's own: godot/scripts/app.gd LANGS, website/i18n.js)
LANGS = ('tr', 'en', 'ru')


def write_kingdoms(civs, ids):
    """website/data/kingdoms.json: each kingdom in Azerbaijani, and in "t" its name, short name, ruler and title in
    the other languages, from the game's own translations (shared/i18n/<lang>.json data.civs: name, short, title, king)"""
    tables = {}
    for lang in LANGS:
        with open(os.path.join(ROOT, 'shared/i18n', f'{lang}.json'), encoding='utf-8') as fh:
            tables[lang] = json.load(fh).get('data', {}).get('civs', {})
    out = []
    for cid in ids:
        c = civs[cid]
        k = {'id': cid, 'name': c.get('name', cid), 'short': c.get('short') or c.get('name') or cid,
             'king': c.get('king', ''), 'title': c.get('title', ''), 'group': c.get('group', ''), 't': {}}
        for lang, tb in tables.items():
            r = tb.get(cid)
            if r and len(r) > 3:
                k['t'][lang] = {'name': r[0], 'short': r[1], 'title': r[2], 'king': r[3]}
        out.append(k)
    path = _mk(os.path.join(OUT, 'data', 'kingdoms.json'))
    with open(path, 'w', encoding='utf-8') as fh:
        json.dump(out, fh, ensure_ascii=False, separators=(',', ':'))
    return out


def data_only():
    """--data: only website/data/kingdoms.json again, for the kingdoms whose cards are already built (no images)"""
    with open(os.path.join(ROOT, 'shared/civs.json'), encoding='utf-8') as fh:
        civs = json.load(fh)
    kings_dir = os.path.join(IMG, 'kings')
    ids = [cid for cid in civs if os.path.exists(os.path.join(kings_dir, f'{cid}.webp'))]
    write_kingdoms(civs, ids)
    print(f'{len(ids)} kingdoms in {len(LANGS) + 1} languages')


def _mk(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    return path


if __name__ == '__main__':
    if '--rulers' in sys.argv[1:]:
        with open(os.path.join(ROOT, 'shared/civs.json'), encoding='utf-8') as civ_file:
            sys.exit(ruler_cards(json.load(civ_file)))
    sys.exit(data_only() if '--data' in sys.argv[1:] else main())
