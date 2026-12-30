"""The things that stand on the map tiles, in the look of the painted buildings (art/buildings: faceted, lit from the
left, a soft shadow to the right): forest, mountains, fruit trees, deer, fish, pearl, village, mines, quarries.

  python3 scripts/make-map-pieces.py            -> godot/art/map/baked/<piece>.webp and their sizes in atlas.json

A small renderer: triangles, one colour each, a z-buffer, the map's own 2:1 view. One unit = one tile edge."""
import json, math
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'godot/art/map/baked'
TW, UP = 36.0, 44.0  # board pixels: half a tile's width, one unit of height
SCALE, SS = 4, 3  # picture pixels per board pixel, samples per picture pixel
LIGHT = np.array([-.42, 1.0, .62]); LIGHT /= np.linalg.norm(LIGHT)
CW, CH = 96, 100  # canvas in board pixels, the tile's centre at (48, 70)
CX, CY = 48, 70


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


class Scene:
    def __init__(self, seed):
        self.t, self.r = [], np.random.default_rng(seed)

    def tri(self, a, b, c, col, glow=0.0, flat=False):
        self.t.append((np.array([a, b, c], float), rgb(col) if isinstance(col, str) else np.array(col, float), glow, flat))

    def quad(self, a, b, c, d, col):
        self.tri(a, b, c, col); self.tri(a, c, d, col)

    def jit(self, col, k=.05):
        return np.clip(rgb(col) * (1 + self.r.normal(0, k)), 0, 255)

    def ring(self, c, r, n, turn=0.0, wob=0.0, sx=1.0, sz=1.0):
        return [np.array([c[0] + math.cos(turn + 2 * math.pi * i / n) * r * sx * (1 + self.r.uniform(-wob, wob)), c[1],
                          c[2] + math.sin(turn + 2 * math.pi * i / n) * r * sz * (1 + self.r.uniform(-wob, wob))]) for i in range(n)]

    def cone(self, c, r, h, n, col, turn=0.0, wob=0.0, k=.05):
        base = self.ring(c, r, n, turn, wob)
        tip = np.array([c[0], c[1] + h, c[2]])
        for i in range(n):
            self.tri(base[i], base[(i + 1) % n], tip, self.jit(col, k))
            self.tri(base[i], base[(i + 1) % n], np.array(c, float), self.jit(col, k) * .6)

    def limb(self, p, q, r0, r1, n, col, k=.04):
        """A tapered beam from p to q"""
        p, q = np.array(p, float), np.array(q, float)
        d = (q - p) / np.linalg.norm(q - p)
        u = np.cross(d, [0, 1, 0] if abs(d[1]) < .9 else [1, 0, 0]); u /= np.linalg.norm(u)
        v = np.cross(d, u)
        A, B = ([c + (u * math.cos(2 * math.pi * (i + .5) / n) + v * math.sin(2 * math.pi * (i + .5) / n)) * r for i in range(n)] for c, r in ((p, r0), (q, r1)))
        for i in range(n):
            j = (i + 1) % n
            self.quad(A[i], A[j], B[j], B[i], self.jit(col, k))
            self.tri(A[i], A[j], p, self.jit(col, k)); self.tri(B[i], B[j], q, self.jit(col, k))

    def box(self, c, s, col, turn=0.0, k=.03, top=None):
        x, y, z = (v / 2 for v in s)
        cs, sn = math.cos(turn), math.sin(turn)
        P = [np.array([c[0] + a * x * cs - b * z * sn, c[1] + h * 2 * y, c[2] + a * x * sn + b * z * cs]) for h in (0, 1) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for i in range(4):
            j = (i + 1) % 4
            self.quad(P[i], P[j], P[j + 4], P[i + 4], self.jit(col, k))
        self.quad(*P[4:], self.jit(top or col, k))

    def ball(self, c, r, col, wob=0.0, sub=1, squash=1.0, k=.05, floor=None):
        """A faceted ball (an icosahedron cut finer), knocked out of shape by wob"""
        g = (1 + 5 ** .5) / 2
        V = [np.array(v, float) for v in ((-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1))]
        F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
        T = [tuple(V[i] / np.linalg.norm(V[i]) for i in f) for f in F]
        for _ in range(sub):
            N = []
            for a, b, d in T:
                m = [(p + q) / np.linalg.norm(p + q) for p, q in ((a, b), (b, d), (d, a))]
                N += [(a, m[0], m[2]), (b, m[1], m[0]), (d, m[2], m[1]), tuple(m)]
            T = N
        off = {}

        def at(p):
            key = tuple(np.round(p, 4))
            if key not in off:
                off[key] = 1 + self.r.uniform(-wob, wob)
            q = np.array(c, float) + p * off[key] * r * np.array([1, squash, 1])
            if floor is not None:
                q[1] = max(q[1], floor)
            return q
        for f in T:
            self.tri(*(at(p) for p in f), self.jit(col, k))

    # ---------- things ----------
    def spruce(self, x, z, h, col='3f7a35'):
        self.limb((x, 0, z), (x, h * .25, z), .035, .03, 6, '6b4526')
        n = 8
        for i, (y, r, hh) in enumerate(((.14, .30, .40), (.34, .24, .36), (.54, .175, .30), (.72, .11, .28))):
            self.cone((x, h * y, z), h * r, h * hh, n, col if i % 2 else '478840', self.r.uniform(0, 1), .10, .07)

    def apple_tree(self, x, z, h):
        self.limb((x, 0, z), (x + .01, h * .45, z), .055, .04, 6, '70482a')
        for dx, dy, dz, r in ((0, .70, 0, .27), (-.17, .60, .10, .19), (.17, .60, -.08, .19), (.06, .57, .16, .18), (0, .86, -.02, .17)):
            self.ball((x + dx * h, h * dy, z + dz * h), h * r, '5a9e35', .10, 1, .92, .07)
        for _ in range(26):
            a, y = self.r.uniform(-.5, 2.1), self.r.uniform(.50, .92)
            rr = (.33 - abs(y - .68) * .42) * h
            self.ball((x + math.cos(a) * rr, h * y, z + math.sin(a) * rr), .028, 'd8301f', 0, 0)

    def bush(self, x, z, r, col='4d8a36'):
        self.ball((x, r * .5, z), r, col, .12, 1, .8, .07, 0)

    def rock(self, x, z, r, col='9a968d', squash=.8, y=0.0):
        self.ball((x, y + r * squash * .45, z), r, col, .20, 1, squash, .06, y)

    def nugget(self, x, y, z, r):
        self.ball((x, y, z), r, 'f7c531', .18, 0, 1, .10)

    def peak(self, x, z, r, h, n=9, col='8d7d6b', snow=.68, gold=0, green=True):
        """A faceted mountain: rings that narrow upwards on a ragged ridge, snow on the head, grass at the foot"""
        levels = [(0, 1.0), (.16, .84), (.36, .62), (.56, .42), (.74, .25), (.88, .12)]
        R = []
        phase = self.r.uniform(0, 6)
        ridge = [1 + .16 * math.cos(3 * 2 * math.pi * i / n + phase) + self.r.uniform(-.07, .07) for i in range(n)]
        for li, (y, k) in enumerate(levels):
            ring = []
            for i in range(n):
                a = 2 * math.pi * (i + .5 * (li % 2)) / n
                q = r * k * (ridge[i] if li else 1.0) * (1 + self.r.uniform(-.05, .05))
                ring.append(np.array([x + math.cos(a) * q, h * (y + (self.r.uniform(-.035, .035) if li else 0)), z + math.sin(a) * q]))
            R.append(ring)
        tip = np.array([x, h, z])
        def shade(p):
            m = np.mean(p, 0)[1] / h
            if m > snow + self.r.uniform(-.05, .04):
                return self.jit('f3f6fa', .02)
            if green and m < .13:
                return self.jit('7b9a45', .06)
            return self.jit(col, .07) * (0.93 + .14 * m)
        for li in range(len(R) - 1):
            A, B = R[li], R[li + 1]
            for i in range(n):
                j = (i + 1) % n
                fs = ((A[i], A[j], B[i]), (A[j], B[j], B[i])) if li % 2 == 0 else ((A[i], A[j], B[j]), (A[i], B[j], B[i]))
                for f in fs:
                    self.tri(*f, shade(f))
        for i in range(n):
            f = (R[-1][i], R[-1][(i + 1) % n], tip)
            self.tri(*f, shade(f))
        for _ in range(gold):
            a, y = self.r.uniform(-.35, 1.9), self.r.uniform(.14, .55)
            q = r * np.interp(y, [l[0] for l in levels], [l[1] for l in levels]) * 1.0
            for _ in range(3):
                self.nugget(x + math.cos(a) * q + self.r.uniform(-.03, .03), h * y + self.r.uniform(-.02, .04), z + math.sin(a) * q + self.r.uniform(-.03, .03), self.r.uniform(.035, .06))

    def hut(self, x, z, w, d, h, turn, wall='d9c7a0', roof='b98a45'):
        self.box((x, 0, z), (w, h, d), wall, turn)
        cs, sn = math.cos(turn), math.sin(turn)
        P = lambda a, y, b: np.array([x + a * cs - b * sn, y, z + a * sn + b * cs])
        W, D, o = w / 2 + .05, d / 2 + .06, h * .78
        n = 5
        for s in (-1, 1):  # the roof in planks
            for i in range(n):
                a, b = -D + 2 * D * i / n, -D + 2 * D * (i + 1) / n
                self.quad(P(s * W, h * .92, a), P(s * W, h * .92, b), P(0, h + o, b), P(0, h + o, a), self.jit(roof, .06))
        for s in (-1, 1):
            self.tri(P(-w / 2, h, s * d / 2), P(w / 2, h, s * d / 2), P(0, h + o * .9, s * d / 2), self.jit(wall, .03))
        e = d / 2 + .006
        self.quad(P(-.055, 0, e), P(.055, 0, e), P(.055, h * .72, e), P(-.055, h * .72, e), rgb('4a2d18'))
        for a in (-w / 2, w / 2):
            for b in (-d / 2, d / 2):
                self.limb(P(a, 0, b), P(a, h, b), .018, .018, 4, '6d4626')

    def cart(self, x, z, load='gold', turn=0.0):
        self.box((x, .05, z), (.20, .10, .15), '7a4e2b', turn, .05)
        for dx in (-.06, .06):
            for dz in (-.08, .08):
                a, b = x + dx * math.cos(turn) - dz * math.sin(turn), z + dx * math.sin(turn) + dz * math.cos(turn)
                self.limb((a - .012 * -math.sin(turn), .04, b - .012 * math.cos(turn)), (a + .012 * -math.sin(turn), .04, b + .012 * math.cos(turn)), .04, .04, 8, '3d2a1c')
        for _ in range(9):
            p = (x + self.r.uniform(-.07, .07), .16 + self.r.uniform(0, .035), z + self.r.uniform(-.05, .05))
            self.nugget(*p, .036) if load == 'gold' else self.ball(p, .038, 'b9b5ab', .15, 0)

    def mine(self, x, z, s):
        """The mouth of a mine in a rock, facing the lower left"""
        for dx, dz, r in ((0, -.10, .30), (-.20, -.04, .20), (.20, -.06, .20), (.02, -.22, .26)):
            self.rock(x + dx * s, z + dz * s, r * s, '8b7a67', 1.05)
        f = z + .23 * s
        self.box((x, 0, f - .05 * s), (.25 * s, .29 * s, .08 * s), '1f140d', 0, 0)
        for dx in (-.14, .14):
            self.box((x + dx * s, 0, f), (.05 * s, .30 * s, .06 * s), '8a5a30')
        self.box((x, .29 * s, f), (.38 * s, .055 * s, .07 * s), '9c6a3a')

    def block(self, x, y, z, s, turn=0.0):
        self.box((x, y, z), (s, s * .8, s), 'b4b0a6', turn, .05, 'cbc7bd')

    # ---------- camera ----------
    def render(self, shadow=True):
        k = SCALE * SS
        W, H = CW * k, CH * k
        col, zb, al = np.zeros((H, W, 3)), np.full((H, W), -1e9), np.zeros((H, W), bool)
        sh = np.zeros((H, W), np.uint8)
        view = np.array([.612, .5, .612])
        for P, c, glow, flat in self.t:
            S = np.stack([(CX + (P[:, 0] - P[:, 2]) * TW) * k, (CY + (P[:, 0] + P[:, 2]) * TW / 2 - P[:, 1] * UP) * k], 1)
            D = P @ view
            n = np.cross(P[1] - P[0], P[2] - P[0]); ln = np.linalg.norm(n)
            if ln < 1e-9:
                continue
            n /= ln
            if n @ view < 0:
                n = -n
            lit = 1.0 if flat else .56 + .56 * max(0, n @ LIGHT) + .07 * n[1]
            tint = np.array([1.03, 1.0, .95]) if lit > .92 else np.array([.94, .98, 1.08])
            cc = c if flat else np.clip(c * lit * tint, 0, 255)
            if shadow and not flat:
                G = P - np.outer(np.maximum(P[:, 1], 0) / LIGHT[1], LIGHT)
                Q = np.stack([(CX + (G[:, 0] - G[:, 2]) * TW) * k, (CY + (G[:, 0] + G[:, 2]) * TW / 2) * k], 1)
                cv2.fillConvexPoly(sh, cv2.convexHull(Q.round().astype(np.int32)), 255)
            x0, x1 = max(0, int(S[:, 0].min())), min(W - 1, int(S[:, 0].max()) + 1)
            y0, y1 = max(0, int(S[:, 1].min())), min(H - 1, int(S[:, 1].max()) + 1)
            if x1 < x0 or y1 < y0:
                continue
            X, Y = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
            (ax, ay), (bx, by), (dx, dy) = S
            den = (by - dy) * (ax - dx) + (dx - bx) * (ay - dy)
            if abs(den) < 1e-9:
                continue
            u = ((by - dy) * (X - dx) + (dx - bx) * (Y - dy)) / den
            v = ((dy - ay) * (X - dx) + (ax - dx) * (Y - dy)) / den
            w = 1 - u - v
            dep = u * D[0] + v * D[1] + w * D[2]
            zz = zb[y0:y1 + 1, x0:x1 + 1]
            m = (u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6) & (dep > zz)
            zz[m] = dep[m]
            col[y0:y1 + 1, x0:x1 + 1][m] = cc
            al[y0:y1 + 1, x0:x1 + 1][m] = True
        # creases: a little darker where the depth jumps (the painted buildings have it too)
        far = cv2.erode(np.where(al, zb, -3).astype(np.float32), np.ones((k // 2 * 2 + 1,) * 2))
        edge = al & (zb - far > .10)
        col[edge] *= .84
        a = al.astype(np.float32)
        s = cv2.GaussianBlur(sh.astype(np.float32) / 255, (0, 0), k * .5) * (.33 if shadow else 0)
        out_a = a + s * (1 - a)
        prem = col * a[..., None] + np.array([14, 24, 16]) * (s * (1 - a))[..., None]
        small = cv2.resize(np.dstack([prem, out_a * 255]), (CW * SCALE, CH * SCALE), interpolation=cv2.INTER_AREA)
        al2 = small[..., 3:]
        small[..., :3] = np.where(al2 > 0, small[..., :3] * 255 / np.maximum(al2, 1e-6), 0)
        return Image.fromarray(small.clip(0, 255).round().astype(np.uint8), 'RGBA')


def forest(sparse):
    s = Scene(4)
    spots = [(-.30, -.27, .74), (.02, -.36, .84), (-.34, .05, .70), (.30, -.24, .76), (-.05, -.05, .92), (.28, .08, .74), (-.12, .28, .72), (.12, .30, .58)]
    if sparse:
        spots = [(-.36, -.26, .72), (-.04, -.40, .80), (.32, -.32, .70)]
    for i, (x, z, h) in enumerate(spots):
        s.spruce(x, z, h, '3f7a35' if i % 3 else '4c8c3c')
    if not sparse:
        s.bush(-.36, .30, .075); s.bush(.38, .27, .065); s.rock(.20, .42, .05)
    return s


def fruit(small):
    s = Scene(7)
    if small:
        s.apple_tree(.0, -.10, .78)
    else:
        s.apple_tree(-.22, -.14, .84); s.apple_tree(.24, .02, .72)
        for x, z in ((-.12, .26), (.02, .32), (-.02, .24)):
            s.ball((x, .025, z), .028, 'd8301f', 0, 0)
    return s


def mountain(gold):
    s = Scene(12)
    s.peak(.0, -.10, .52, 1.12, 10, '8f8171', .56)
    s.peak(-.27, .16, .27, .55, 8, '988a78', 2, 0)
    s.peak(.28, .12, .25, .46, 8, '86786a', 2, 0)
    if gold:
        for x, y, z in ((-.10, .30, .32), (.12, .22, .38), (.24, .42, .10), (-.27, .30, .33), (.30, .16, .33), (.02, .55, .18)):
            for _ in range(5):
                s.nugget(x + s.r.uniform(-.05, .05), y + s.r.uniform(-.04, .05), z + s.r.uniform(-.02, .05), s.r.uniform(.035, .062))
    else:
        s.rock(.02, .40, .07); s.rock(-.12, .42, .045)
    return s


def deer():
    """A red deer looking to the lower left"""
    s = Scene(3)
    fur, dark, pale = 'a5682f', '5a361b', 'e9d3a8'
    B = lambda a, y, b: (-.707 * 0 + b, y, a)  # a: forward (lower left), b: to its left side
    s.limb(B(-.24, .40, 0), B(-.02, .39, 0), .095, .105, 8, fur); s.limb(B(-.02, .39, 0), B(.20, .42, 0), .105, .10, 8, fur)
    s.ball(B(.20, .42, 0), .10, fur, .03, 1); s.ball(B(-.24, .41, 0), .095, fur, .03, 1); s.ball(B(-.335, .44, 0), .035, pale, .05, 0)
    for a, b in ((.20, .055), (.20, -.055), (-.24, .055), (-.24, -.055)):
        s.limb(B(a, .38, b), B(a - .015, .20, b), .042, .024, 6, fur); s.limb(B(a - .015, .20, b), B(a + .005, .035, b), .024, .018, 6, fur)
        s.limb(B(a + .005, .04, b), B(a + .015, 0, b), .022, .026, 6, dark)
    s.limb(B(.20, .45, 0), B(.33, .66, 0), .075, .048, 8, fur); s.ball(B(.34, .69, 0), .058, fur, .02, 1)
    s.limb(B(.35, .69, 0), B(.47, .65, 0), .047, .027, 7, fur); s.ball(B(.475, .65, 0), .025, dark, 0, 0)
    for e in (-1, 1):
        s.limb(B(.31, .72, e * .04), B(.29, .76, e * .125), .026, .006, 5, 'b97a3d')
        s.ball(B(.375, .708, e * .046), .012, '1b100a', 0, 0)
        p = [B(.32, .74, e * .025), B(.27, .86, e * .10), B(.29, .97, e * .15), B(.34, 1.07, e * .13)]
        for i in range(3):
            s.limb(p[i], p[i + 1], .018 - i * .003, .015 - i * .003, 5, 'dcc08c')
        s.limb(p[1], B(.38, .91, e * .12), .013, .005, 5, 'dcc08c'); s.limb(p[2], B(.22, 1.05, e * .19), .012, .005, 5, 'dcc08c'); s.limb(p[2], B(.40, .99, e * .19), .012, .005, 5, 'dcc08c')
    s.bush(-.26, .10, .05, '6f9a3d'); s.bush(.28, -.18, .045, '6f9a3d')
    return s


def one_fish(s, x, y, z, k, tilt, col):
    """A fish seen from its side: its length runs along the picture (from +z,-x to -z,+x)"""
    f = np.array([-.707, 0, .707]); up = np.array([0, 1, 0]); side = np.array([.707, 0, .707])
    d = f * math.cos(tilt) + up * math.sin(tilt); u = up * math.cos(tilt) - f * math.sin(tilt)
    P = lambda a, b, c=0: np.array([x, y, z]) + (d * a + u * b + side * c) * k
    prof = [(.30, .012), (.24, .06), (.13, .10), (0, .115), (-.13, .085), (-.24, .035)]
    n = 10
    R = [[P(a, math.sin(2 * math.pi * i / n) * r, math.cos(2 * math.pi * i / n) * r * .55) for i in range(n)] for a, r in prof]
    for A, B in zip(R, R[1:]):
        for i in range(n):
            j = (i + 1) % n
            low = math.sin(2 * math.pi * (i + .5) / n) < -.35
            s.quad(A[i], A[j], B[j], B[i], s.jit('f0ead6' if low else col, .06))
    s.tri(P(-.21, 0), P(-.38, .12), P(-.32, 0), s.jit('e07a2f')); s.tri(P(-.21, 0), P(-.38, -.12), P(-.32, 0), s.jit('e07a2f'))
    s.tri(P(.08, .10), P(-.12, .09), P(-.09, .175), s.jit('e07a2f')); s.tri(P(.06, -.03, .07), P(-.06, -.09, .10), P(-.05, -.01, .08), s.jit('e07a2f'))
    s.ball(P(.205, .022, .035), .016 * k, '14202a', 0, 0)


def fish():
    s = Scene(5)
    one_fish(s, -.02, .20, .0, 1.0, .28, '5fa9bf'); one_fish(s, .20, .10, .22, .72, .10, '78b9c4')
    for x, z, r in ((-.02, .02, .34), (.20, .24, .22)):  # rings on the water
        for q, a in ((r, 'e8f6f8'),):
            A, B = s.ring((x, 0, z), q, 28), s.ring((x, 0, z), q * .90, 28)
            for i in range(28):
                j = (i + 1) % 28
                if i % 7 != 6:
                    for t in ((A[i], A[j], B[j]), (A[i], B[j], B[i])):
                        s.tri(*t, a, 0, True)
    return s


def pearl():
    s = Scene(6)
    n = 9
    def shell(y, lift, col, inner):
        hinge = np.array([-.13, y, -.13])
        pts = []
        for i in range(n + 1):
            a = math.pi * (-.25 + .5 * 0) + (i / n) * math.pi * 1.0 - math.pi * .25 * 0
            r = .30 * (1 + (.05 if i % 2 else -.02))
            fx, fz = math.cos(a - math.pi / 4 + 0) , math.sin(a - math.pi / 4)
            fwd = (fx + fz) / 2 ** .5
            pts.append(hinge + np.array([.13, 0, .13]) + np.array([fx * r, max(0, fwd * r + .10) * lift, fz * r]))
        for i in range(n):
            m = (pts[i] + pts[i + 1]) / 2 * .45 + hinge * .55 + np.array([0, -.05 if lift < .5 else .02, 0])
            s.tri(pts[i], pts[i + 1], m, s.jit(col, .05)); s.tri(pts[i], m, hinge, s.jit(inner, .04)); s.tri(pts[i + 1], m, hinge, s.jit(inner, .04))
    shell(.02, .06, 'f3d9cf', 'e8b9b4'); shell(.07, 1.45, 'f7e4da', 'eec5bd')
    s.ball((.06, .13, .06), .088, 'fdfbf4', 0, 2, 1, .01)
    s.bush(-.30, .12, .045, 'd4614e'); s.rock(.26, -.16, .06, '8fa0a3')
    return s


def village():
    s = Scene(9)
    s.hut(-.22, -.16, .30, .34, .24, 0, 'd8c49b', 'c39a4e'); s.hut(.22, -.20, .28, .30, .22, math.pi / 2 * -1 + math.pi / 2, 'cdb78c', 'b5873f')
    s.hut(.02, .22, .26, .28, .20, 0, 'd8c49b', 'c9a255')
    s.bush(-.36, .22, .06); s.bush(.36, .12, .06)
    s.limb((.24, 0, .30), (.24, .12, .30), .05, .05, 8, '9a968d')
    for i in range(3):
        s.limb((-.30 + i * .07, .03, .34), (-.24 + i * .07, .03, .40), .022, .022, 6, '8a5a30')
    return s


def goldmine(lv):
    s = Scene(20 + lv)
    s.mine(.12, .14, .86 + .10 * lv); s.cart(.10, .47, 'gold', math.pi / 2)
    if lv > 1:
        s.cart(-.17, .40, 'gold', math.pi / 2)
        for _ in range(9):
            s.nugget(.33 + s.r.uniform(-.06, .06), .03 + s.r.uniform(0, .05), .38 + s.r.uniform(-.05, .05), .04)
    if lv > 2:  # the winding tower
        for a, b in ((-.11, -.11), (.11, -.11), (.11, .11), (-.11, .11)):
            s.limb((-.30 + a, 0, .16 + b), (-.30 + a * .35, .62, .16 + b * .35), .022, .018, 4, '8a5a30')
        for y in (.20, .42):
            q = .11 * (1 - y / .62 * .65)
            for a, b, c, d in ((-q, q, q, q), (q, -q, q, q)):
                s.limb((-.30 + a, y, .16 + b), (-.30 + c, y, .16 + d), .013, .013, 4, '9c6a3a')
        s.limb((-.335, .67, .195), (-.265, .67, .125), .095, .095, 12, '5a3a20')
    return s


def quarry(lv):
    s = Scene(30 + lv)
    for x, z, r, q in ((.10, .06, .25, 1.15), (.29, .16, .17, 1.0), (.20, -.10, .20, 1.3)):
        s.rock(x, z, r, 'a29e95', q)
    s.limb((.08, .02, .40), (.24, .34, .26), .017, .017, 5, '8a5a30')  # pickaxe
    s.limb((.17, .37, .33), (.24, .34, .26), .010, .024, 5, '6f7a83'); s.limb((.24, .34, .26), (.32, .28, .20), .024, .008, 5, '6f7a83')
    spots = [(.36, 0, .40, .11)]
    if lv > 1:
        spots += [(-.22, 0, .30, .13), (-.07, 0, .38, .13), (-.145, .104, .34, .12)]
    if lv > 2:
        spots += [(-.36, 0, .20, .13), (-.29, .104, .25, .12), (-.215, .20, .30, .11), (-.09, 0, .22, .13)]
    for b in spots:
        s.block(*b)
    if lv > 2:  # the crane
        s.limb((-.30, 0, .0), (-.30, .72, .0), .032, .026, 6, '8a5a30'); s.limb((-.36, .66, .06), (-.06, .82, -.24), .026, .020, 5, '9c6a3a'); s.limb((-.30, .42, 0), (-.19, .73, -.11), .018, .016, 5, '8a5a30')
        s.limb((-.09, .80, -.21), (-.09, .55, -.21), .008, .008, 4, 'd9c08c'); s.block(-.09, .45, -.21, .12, .3)
    return s


PIECES = {
    'forest': lambda: forest(False), 'forest_lumber': lambda: forest(True), 'fruit': lambda: fruit(False), 'fruit_small': lambda: fruit(True),
    'mountain': lambda: mountain(False), 'mountain_gold': lambda: mountain(True), 'animal': deer, 'fish': fish, 'pearl': pearl, 'village': village,
    **{f'b_goldmine_{i}': (lambda i=i: goldmine(i)) for i in (1, 2, 3)}, **{f'b_quarry_{i}': (lambda i=i: quarry(i)) for i in (1, 2, 3)},
}

# how big each stands on its tile (1 = as modelled); the pictures keep their pixels
SIZE = {'forest': .84, 'forest_lumber': .86, 'fruit': .86, 'fruit_small': .86, 'fish': .76, 'pearl': .72, 'animal': .80, 'mountain': .94, 'mountain_gold': .94, **{f'b_{b}_{i}': .8 for b in ('goldmine', 'quarry') for i in (1, 2, 3)}}

if __name__ == '__main__':
    path = OUT / 'atlas.json'
    raw = path.read_text()
    atlas = json.loads(raw)
    for name, make in PIECES.items():
        im = make().render(name != 'fish')
        a = np.asarray(im)[..., 3] > 3
        ys, xs = np.where(a.any(1))[0], np.where(a.any(0))[0]
        x0, x1, y0, y1 = (int(v) for v in (xs[0] // SCALE, xs[-1] // SCALE + 1, ys[0] // SCALE, ys[-1] // SCALE + 1))
        im.crop((x0 * SCALE, y0 * SCALE, x1 * SCALE, y1 * SCALE)).save(OUT / f'{name}.webp', 'WEBP', quality=93, method=6)
        k = SIZE.get(name, 1)
        atlas['pieces'][name] = {'h': round((y1 - y0) * k, 2), 'ox': round((CX - x0) * k, 2), 'oy': round((CY - y0) * k, 2), 'team': False, 'w': round((x1 - x0) * k, 2)}
        print(name, atlas['pieces'][name])
    path.write_text(json.dumps(atlas, ensure_ascii=False, separators=(',', ':') if '": ' not in raw[:300] else None, indent=None if '\n' not in raw.strip() else len(raw.split('\n')[1]) - len(raw.split('\n')[1].lstrip())))
