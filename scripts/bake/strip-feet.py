"""Takes the baked disc (owner's colour + white/gold rim) from under the little units' feet: the game
draws a light there that says mine / ally / enemy, and a red disc inside an ally's white light read as
an enemy. Run from the repo root after `npm run bake`; running it twice changes nothing."""
import glob
import json

from PIL import Image

DIR = "godot/art/map/baked/"
pieces = json.load(open(DIR + "atlas.json", encoding="utf8"))["pieces"]
S = 3  # pixels per board pixel
for path in sorted(glob.glob(DIR + "u_*_a.webp")):
    info = pieces[path.replace("\\", "/").split("/")[-1][:-5]]
    im = Image.open(path).convert("RGBA")
    px = im.load()
    # the colour-black render on top, the colour-white one in the lower half of the picture
    half = im.height // 2
    cx, cy = info["ox"] * S, info["oy"] * S
    for y in range(int(cy - 5.2 * S), min(int(cy + 5.6 * S), half)):
        for x in range(im.width):
            if y < 0 or ((x + 0.5 - cx) / (13.8 * S)) ** 2 + ((y + 0.5 - cy) / (5.2 * S)) ** 2 > 1:
                continue
            b, w = px[x, y], px[x, y + half]
            team = max(0, w[0] - b[0], w[1] - b[1], w[2] - b[2]) / 255
            if b[3] < 110 or team > 0.85 or max(b[:3]) > 150:
                col = (0, 0, 0, 0)  # shadow, disc or rim
            elif team > 0.02:
                k = 1 - team  # the edge of a leg or a hull: keep only its own part
                col = tuple(min(255, round(v / k)) for v in b[:3]) + (round(b[3] * k),)
                if max(col[:3]) > 130:
                    col = (0, 0, 0, 0)  # disc meeting its rim
            else:
                continue
            px[x, y] = px[x, y + half] = col
    im.save(path, "WEBP", lossless=True, quality=100, method=6)
