# Round state flags (192 px webp) for the states whose old flag looked like a country's flag today.
# Every design is a historical banner or emblem of the state, never a modern national flag:
#   python3 scripts/make-flags.py            → assets/flags/<id>.webp and godot/art/flags/<id>.webp
# Needs rsvg-convert (librsvg) and Pillow. The other states keep their painted flags.
import io
import math
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
C, R = 96, 80  # centre and field radius (the gold rim sits outside it)


def ring(field: str, body: str) -> str:
    """The round frame of every flag: field + its mark, a soft highlight, a dark line and the gold rim."""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 192 192">
<defs>
 <clipPath id="f"><circle cx="{C}" cy="{C}" r="{R}"/></clipPath>
 <radialGradient id="hl" cx="0.35" cy="0.3" r="0.8"><stop offset="0" stop-color="#fff" stop-opacity="0.14"/><stop offset="1" stop-color="#000" stop-opacity="0.12"/></radialGradient>
 <linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f0c35c"/><stop offset="1" stop-color="#d9a23d"/></linearGradient>
</defs>
<circle cx="{C}" cy="{C}" r="94" fill="#8f6418"/>
<circle cx="{C}" cy="{C}" r="91" fill="url(#gold)"/>
<circle cx="{C}" cy="{C}" r="{R + 3}" fill="#8f5a22"/>
<g clip-path="url(#f)"><rect width="192" height="192" fill="{field}"/>{body}<circle cx="{C}" cy="{C}" r="{R}" fill="url(#hl)"/></g>
</svg>"""


def crescent(cx: float, cy: float, r: float, ink: str, field: str, turn: float = 0) -> str:
    dx, dy = math.cos(math.radians(turn)) * r * 0.32, math.sin(math.radians(turn)) * r * 0.32
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{ink}"/><circle cx="{cx + dx}" cy="{cy + dy}" r="{r * 0.82}" fill="{field}"/>'


def crown(cx: float, cy: float, s: float, ink: str) -> str:
    """An open royal crown: a band and three points with pearls"""
    p = [(-1, 0.55), (-1, -0.35), (-0.55, 0.05), (0, -0.6), (0.55, 0.05), (1, -0.35), (1, 0.55)]
    pts = " ".join(f"{cx + x * s:.1f},{cy + y * s:.1f}" for x, y in p)
    pearls = "".join(f'<circle cx="{cx + x * s:.1f}" cy="{cy + y * s - s * 0.12:.1f}" r="{s * 0.13:.1f}" fill="{ink}"/>' for x, y in [(-1, -0.35), (0, -0.6), (1, -0.35)])
    return f'<polygon points="{pts}" fill="{ink}"/>{pearls}<rect x="{cx - s:.1f}" y="{cy + s * 0.6:.1f}" width="{2 * s:.1f}" height="{s * 0.28:.1f}" fill="{ink}"/>'


def pattee(cx: float, cy: float, s: float, ink: str) -> str:
    """A cross pattée: four arms that widen outwards"""
    arm = f"M{-0.1 * s} 0 L{-0.3 * s} {-s} L{0.3 * s} {-s} L{0.1 * s} 0 Z"
    a = "".join(f'<path d="{arm}" transform="translate({cx} {cy}) rotate({r})" fill="{ink}"/>' for r in (0, 90, 180, 270))
    return a + f'<circle cx="{cx}" cy="{cy}" r="{s * 0.24}" fill="{ink}"/>'


def eagle2(ink: str) -> str:
    """A double-headed eagle, wings spread"""
    body = "M88 78 L104 78 L106 118 L116 142 L96 134 L76 142 L86 118 Z"
    wing = "M102 86 L152 60 L148 76 L158 78 L148 90 L156 96 L140 102 L142 110 L104 112 Z"
    neck = "M98 82 L108 58 L116 60 L104 86 Z"
    mirror = 'transform="translate(192 0) scale(-1 1)"'
    head = f'<circle cx="114" cy="54" r="9" fill="{ink}"/><path d="M121 50 L132 54 L121 58 Z" fill="{ink}"/>'
    return (f'<path d="{body}" fill="{ink}"/><path d="{wing}" fill="{ink}"/><path d="{wing}" {mirror} fill="{ink}"/>'
            f'<path d="{neck}" fill="{ink}"/><path d="{neck}" {mirror} fill="{ink}"/>{head}<g {mirror}>{head}</g>')


def winged_sun(ink: str, disc: str) -> str:
    """The winged sun disc over Egyptian temple gates"""
    wing = "M84 96 Q60 80 24 82 Q40 92 30 96 Q46 102 34 108 Q60 110 84 104 Z"
    mirror = 'transform="translate(192 0) scale(-1 1)"'
    return f'<path d="{wing}" fill="{ink}"/><path d="{wing}" {mirror} fill="{ink}"/><circle cx="96" cy="96" r="17" fill="{disc}"/>'


def swords(ink: str) -> str:
    """Two crossed swords"""
    blade = f'<rect x="93" y="36" width="6" height="92" fill="{ink}"/><path d="M93 36 L96 26 L99 36 Z" fill="{ink}"/><rect x="80" y="126" width="32" height="7" fill="{ink}"/><rect x="92" y="133" width="8" height="18" fill="{ink}"/><circle cx="96" cy="154" r="6" fill="{ink}"/>'
    return f'<g transform="rotate(35 96 96)">{blade}</g><g transform="rotate(-35 96 96)">{blade}</g>'


def rose(cx: float, cy: float) -> str:
    """The Tudor rose: red outer petals, white inner petals, a gold heart, green barbs"""
    out = ""
    for i in range(5):
        a = math.radians(i * 72 - 90 + 36)
        out += f'<path d="M{cx} {cy} L{cx + math.cos(a - 0.2) * 52:.1f} {cy + math.sin(a - 0.2) * 52:.1f} L{cx + math.cos(a + 0.2) * 52:.1f} {cy + math.sin(a + 0.2) * 52:.1f} Z" fill="#2e7d32"/>'
    for r, col in ((40, "#c62828"), (25, "#f5f5f5")):
        for i in range(5):
            a = math.radians(i * 72 - 90)
            out += f'<circle cx="{cx + math.cos(a) * r * 0.55:.1f}" cy="{cy + math.sin(a) * r * 0.55:.1f}" r="{r * 0.52:.1f}" fill="{col}"/>'
    return out + f'<circle cx="{cx}" cy="{cy}" r="9" fill="#f1c40f"/>'


def flower(cx: float, cy: float, ink: str, field: str) -> str:
    """A five-petal blossom crest (mon), as on samurai banners"""
    out = "".join(f'<circle cx="{cx + math.cos(math.radians(i * 72 - 90)) * 24:.1f}" cy="{cy + math.sin(math.radians(i * 72 - 90)) * 24:.1f}" r="17" fill="{ink}"/>' for i in range(5))
    return out + f'<circle cx="{cx}" cy="{cy}" r="9" fill="{field}"/><circle cx="{cx}" cy="{cy}" r="44" fill="none" stroke="{ink}" stroke-width="5"/>'


def arrows(ink: str) -> str:
    """Seven arrows in a fan, bound together: the union of the Dutch provinces"""
    out = ""
    for i in range(7):
        a = -36 + i * 12
        out += (f'<g transform="rotate({a} 96 128)"><rect x="94" y="56" width="4" height="78" fill="{ink}"/>'
                f'<path d="M96 46 L104 62 L88 62 Z" fill="{ink}"/><path d="M96 126 L104 140 L96 134 L88 140 Z" fill="{ink}"/></g>')
    return out + f'<rect x="80" y="112" width="32" height="8" rx="2" fill="{ink}"/>'


def tug(ink: str) -> str:
    """A tug (sülde): a trident-tipped pole with a horsetail tassel"""
    return (f'<rect x="93" y="40" width="6" height="118" fill="{ink}"/>'
            f'<path d="M96 22 L102 42 L90 42 Z M80 32 L86 48 L80 48 Z M112 32 L112 48 L106 48 Z" fill="{ink}"/>'
            f'<rect x="78" y="46" width="36" height="5" fill="{ink}"/>'
            f'<path d="M96 56 Q76 70 80 108 Q88 92 96 112 Q104 92 112 108 Q116 70 96 56 Z" fill="{ink}"/>')


def pennant(ink: str) -> str:
    """The Bhagwa dhwaj: a plain saffron swallow-tailed flag on a pole"""
    return (f'<rect x="56" y="36" width="6" height="124" fill="#e0c28a"/>'
            f'<path d="M62 42 L146 56 L116 82 L146 108 L62 120 Z" fill="{ink}"/>')


def shield(ink: str, field: str) -> str:
    """A round Macedonian bronze shield: rings and a ring of bosses"""
    bosses = "".join(f'<circle cx="{96 + math.cos(math.radians(i * 30)) * 42:.1f}" cy="{96 + math.sin(math.radians(i * 30)) * 42:.1f}" r="5" fill="{ink}"/>' for i in range(12))
    return (f'<circle cx="96" cy="96" r="54" fill="none" stroke="{ink}" stroke-width="6"/>{bosses}'
            f'<circle cx="96" cy="96" r="26" fill="{ink}"/><circle cx="96" cy="96" r="14" fill="{field}"/><circle cx="96" cy="96" r="6" fill="{ink}"/>')


def iyi(ink: str) -> str:
    """The IYI sign of the Danube Bulgar khans (on stones and tiles at Pliska): two bars and a fork between them"""
    return (f'<rect x="50" y="48" width="14" height="96" fill="{ink}"/><rect x="128" y="48" width="14" height="96" fill="{ink}"/>'
            f'<path d="M72 48 L86 48 L96 80 L106 48 L120 48 L103 98 L103 144 L89 144 L89 98 Z" fill="{ink}"/>')


def gediminas(ink: str) -> str:
    """The Columns of Gediminas: a three-towered gate, the mark of the grand dukes of Lithuania"""
    return (f'<rect x="50" y="122" width="92" height="14" fill="{ink}"/>'
            f'<rect x="88" y="60" width="16" height="64" fill="{ink}"/><rect x="78" y="48" width="36" height="14" fill="{ink}"/>'
            f'<rect x="56" y="82" width="14" height="42" fill="{ink}"/><rect x="50" y="72" width="26" height="12" fill="{ink}"/>'
            f'<rect x="122" y="82" width="14" height="42" fill="{ink}"/><rect x="116" y="72" width="26" height="12" fill="{ink}"/>')


def rings3(ink: str) -> str:
    return "".join(f'<circle cx="{x}" cy="{y}" r="20" fill="none" stroke="{ink}" stroke-width="9"/>' for x, y in ((72, 78), (120, 78), (96, 120)))


FLAGS = {
    # the alem: the upturned gold crescent on top of Ottoman banners and tugs (no star: that is today's flag)
    "ottoman": ("#9b1b1b", crescent(96, 104, 46, "#f1c40f", "#9b1b1b", -90) + '<rect x="92" y="138" width="8" height="30" fill="#f1c40f"/>'),
    # a samurai war banner (nobori) with a blossom crest
    "japan": ("#1a2a5e", flower(96, 96, "#f5f5f5", "#1a2a5e")),
    # the black-and-gold imperial standard, reversed: gold eagle on black
    "russia": ("#1c1c1c", eagle2("#f1c40f")),
    # Gustav Adolf's blue-and-gold war banner: crossed swords
    "sweden": ("#123f7a", swords("#f1c40f")),
    # the Dutch Republic: orange of the Princes of Orange and the bundle of seven arrows
    "netherlands": ("#e8740c", arrows("#ffffff")),
    # the Jagiellonian royal crown
    "poland": ("#7f1d1d", crown(96, 96, 40, "#f1c40f")),
    # the Tudor rose
    "england": ("#f3ead2", rose(96, 96)),
    # the Bolnisi cross of the Georgian kings, gold on wine red
    "georgia": ("#5d0f2a", pattee(96, 96, 56, "#f1c40f")),
    # the Mughals were Timurids: Timur's three rings, gold on green
    "mughal": ("#1b5e20", rings3("#f1c40f")),
    # the winged sun disc, lapis wings and a red sun on gold
    "egypt": ("#e3b23c", winged_sun("#173a7a", "#b71c1c")),
    # a Macedonian round shield
    "macedon": ("#7f0000", shield("#f1c40f", "#7f0000")),
    # the Habsburg colours: black over gold
    "austria": ("#f1c40f", '<rect width="192" height="96" fill="#1c1c1c"/>'),
    # the white tug of the Mongol khans on the blue of Eternal Heaven
    "mongols": ("#0d47a1", tug("#ffffff")),
    # the Bhagwa dhwaj on dark ground
    "maratha": ("#3e2723", pennant("#ff8f00")),
    # the cross of the Order of Christ on the sails of Portuguese ships
    "portugal": ("#0d3b75", pattee(96, 96, 58, "#ffffff") + pattee(96, 96, 46, "#c62828")),
    # a tamga in white on slate: an arch over a bar
    # the IYI sign of the Bulgar khans, gold on dark red
    "bulgar": ("#7f1d0d", iyi("#f1c40f")),
    # a gold horsetail tug of the khagan on steppe green
    "avar": ("#3d5228", tug("#f1c40f")),
    # the Columns of Gediminas, gold on red (the grand dukes' mark, not today's flag)
    "lithuania": ("#8e1b2e", gediminas("#f1c40f")),
    "hephthalite": ("#455a64", '<path d="M56 128 L56 92 Q56 52 96 52 Q136 52 136 92 L136 128" fill="none" stroke="#eceff1" stroke-width="12"/><rect x="90" y="76" width="12" height="76" fill="#eceff1"/><rect x="44" y="140" width="104" height="12" fill="#eceff1"/>'),
}


def main() -> None:
    if not shutil.which("rsvg-convert"):
        sys.exit("rsvg-convert is missing (apt install librsvg2-bin)")
    only = sys.argv[1:] or list(FLAGS)
    for civ in only:
        field, body = FLAGS[civ]
        png = subprocess.run(["rsvg-convert", "-w", "192", "-h", "192"], input=ring(field, body).encode(), capture_output=True, check=True).stdout
        im = Image.open(io.BytesIO(png)).convert("RGBA")
        for out in (ROOT / "assets" / "flags", ROOT / "godot" / "art" / "flags"):
            if not out.is_dir():
                continue
            im.save(out / f"{civ}.webp", "WEBP", quality=92, method=6)
        print("made", civ)


if __name__ == "__main__":
    main()
