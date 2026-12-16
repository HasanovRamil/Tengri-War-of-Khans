"""Trims the rendered pieces and writes them for Godot (called by bake.mjs).

python3 compose.py <render dir> <godot/art>

A piece in a player's colour is one PNG: the black render on top, the white render below it, each in
its own half (the shader reads the second half at UV.y + 0.5). atlas.json says, for every piece, its
size and where the tile centre (or a unit's feet) is inside it, in board pixels (a tile is 72 wide).
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

src = Path(sys.argv[1])
art = Path(sys.argv[2])
jobs = json.loads((src / "jobs.json").read_text())
S = jobs["scale"]
bx, by, _, _ = jobs["box"]
PAD = 2  # transparent pixels around each piece (filtering)
GAP = 8  # between the two halves of a team piece (mipmaps)

out = art / "map" / "baked"
out.mkdir(parents=True, exist_ok=True)
written = set()


def import_file(pic: Path) -> None:
    """Godot import settings: mipmaps on (the map is zoomed out a lot); kept when they exist (uids)"""
    imp = pic.with_name(pic.name + ".import")
    if imp.exists():
        imp.write_text(imp.read_text().replace("mipmaps/generate=false", "mipmaps/generate=true"))
    else:
        imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\nmipmaps/generate=true\n')


def save(im: Image.Image, pic: Path) -> None:
    """Every game picture is lossless webp (as small as it gets, pixel for pixel the render)"""
    im.save(pic, "WEBP", lossless=True, quality=100, method=6)
    import_file(pic)
    written.add(pic.name)


def bbox(*ims):
    boxes = [im.getchannel("A").getbbox() for im in ims]
    boxes = [b for b in boxes if b]
    if not boxes:
        return (0, 0, 1, 1)
    x0 = min(b[0] for b in boxes) - PAD
    y0 = min(b[1] for b in boxes) - PAD
    x1 = max(b[2] for b in boxes) + PAD
    y1 = max(b[3] for b in boxes) + PAD
    w, h = ims[0].size
    return (max(0, x0), max(0, y0), min(w, x1), min(h, y1))


atlas = {}
for j in jobs["list"]:
    n = j["name"]
    if j["team"]:
        b = Image.open(src / f"{n}.black.png").convert("RGBA")
        w = Image.open(src / f"{n}.white.png").convert("RGBA")
        box = bbox(b, w)
        b, w = b.crop(box), w.crop(box)
        half = b.size[1] + GAP
        im = Image.new("RGBA", (b.size[0], half * 2), (0, 0, 0, 0))
        im.paste(b, (0, 0))
        im.paste(w, (0, half))
    else:
        im = Image.open(src / f"{n}.png").convert("RGBA")
        box = bbox(im)
        im = im.crop(box)
    save(im, out / f"{n}.webp")
    pw, ph = box[2] - box[0], box[3] - box[1]
    atlas[n] = {
        "w": round(pw / S, 3),
        "h": round(ph / S, 3),
        "ox": round(-bx - box[0] / S, 3),
        "oy": round(-by - box[1] / S, 3),
        "team": j["team"],
    }

faces = {}
for civ in jobs["faces"]:
    im = Image.open(src / f"face_{civ}.png").convert("RGBA")
    save(im, out / f"face_{civ}.webp")
    faces[civ] = True

(out / "atlas.json").write_text(json.dumps({"scale": S, "pieces": atlas, "faces": sorted(faces), "faceSpots": jobs["faceSpots"]}, indent=0, sort_keys=True))

# pieces that are gone
for old in [*out.glob("*.png"), *out.glob("*.webp")]:
    if old.name not in written:
        old.unlink()
        old.with_name(old.name + ".import").unlink(missing_ok=True)

icons = art / "icons"
icons.mkdir(parents=True, exist_ok=True)
for name in jobs["icons"]:
    save(Image.open(src / f"icon_{name}.png").convert("RGBA"), icons / f"{name}.webp")
print(f"baked {len(atlas)} map pieces, {len(faces)} faces, {len(jobs['icons'])} icons")
