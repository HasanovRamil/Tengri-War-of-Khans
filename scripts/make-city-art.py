"""Tengri — şəhər şəkilləri: Səlcuqlu, Böyük Hun, Teymurilər; adi şəhər və paytaxt, 1–12 səviyyə.
İzometrik low-poly, işıq yuxarı-soldan. Sıfırdan çəkilir (nümunə/lisenziya yoxdur).

  python3 scripts/make-city-art.py            -> godot/art/map/city/<civ>_<city|capital>_<NN>.webp (oyun üçün, torpaqsız)
  python3 scripts/make-city-art.py --preview  -> /tmp/city-preview/ (torpaq xanası ilə, 512x512)

Lazım: rsvg-convert, Pillow.
"""
import math, os, subprocess, sys, tempfile

K = 22.0            # bir dünya vahidi = 22 px
CX, CY = 256, 330   # xananın mərkəzi (5,5) ekranda
W = H = 512

def proj(p):
    i, j, z = p
    return (CX + (i - j) * K, CY + ((i + j) / 2 - 5) * K - z * K)

def hex2rgb(h):
    h = h.lstrip('#'); return tuple(int(h[k:k+2], 16) for k in (0, 2, 4))

def rgb2hex(c):
    return '#%02x%02x%02x' % tuple(max(0, min(255, int(round(v)))) for v in c)

def shade(col, f):
    return rgb2hex(tuple(v * f for v in hex2rgb(col)))

def mix(a, b, t):
    A, B = hex2rgb(a), hex2rgb(b)
    return rgb2hex(tuple(A[k] * (1 - t) + B[k] * t for k in range(3)))

_L = (0.35, 0.8, 1.0); _n = math.sqrt(sum(v*v for v in _L)); L = tuple(v/_n for v in _L)
V = (1, 1, 1)

def sub(a, b): return tuple(a[k]-b[k] for k in range(3))
def cross(a, b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def dot(a, b): return sum(a[k]*b[k] for k in range(3))
def norm(a):
    n = math.sqrt(dot(a, a)) or 1; return tuple(v/n for v in a)
def centroid(pts): return tuple(sum(p[k] for p in pts)/len(pts) for k in range(3))

class Face:
    def __init__(self, pts, col, normal=None, cull=True, opacity=1.0, flat=False):
        self.pts, self.col, self.normal, self.cull, self.op, self.flat = pts, col, normal, cull, opacity, flat

def part_faces(faces):
    """Normalları obyektin mərkəzinə görə xaricə çevir."""
    allp = [p for f in faces for p in f.pts]
    c = centroid(allp)
    for f in faces:
        if f.normal is None:
            n = norm(cross(sub(f.pts[1], f.pts[0]), sub(f.pts[2], f.pts[0])))
            if dot(n, n) < 1e-9 and len(f.pts) > 3:
                n = norm(cross(sub(f.pts[2], f.pts[0]), sub(f.pts[3], f.pts[0])))
            if dot(n, sub(centroid(f.pts), c)) < 0: n = tuple(-v for v in n)
            f.normal = n
    return faces

def render_face(f):
    n = f.normal
    d = dot(n, V)
    if f.cull and d <= 1e-6: return ''
    lam = dot(n, L)
    if not f.cull: lam = abs(lam)
    fac = 1.0 if f.flat else 0.62 + 0.42 * max(0.0, lam)
    col = shade(f.col, fac)
    pts = ' '.join('%.1f,%.1f' % proj(p) for p in f.pts)
    op = '' if f.op >= 1 else ' fill-opacity="%.2f"' % f.op
    return '<polygon points="%s" fill="%s" stroke="%s" stroke-width="0.6" stroke-linejoin="round"%s/>' % (pts, col, col, op)

# ---------- primitivlər ----------
def box(x, y, z, w, d, h, col, top=None):
    a = [(x, y, z), (x+w, y, z), (x+w, y+d, z), (x, y+d, z)]
    b = [(p[0], p[1], z+h) for p in a]
    fs = [Face(b, top or col), Face(a[::-1], col)]
    for k in range(4):
        fs.append(Face([a[k], a[(k+1) % 4], b[(k+1) % 4], b[k]], col))
    return part_faces(fs)

def ring(cx, cy, z, r, n, off=None):
    off = math.pi/4 - math.pi/n if off is None else off
    return [(cx + r*math.cos(off + 2*math.pi*k/n), cy + r*math.sin(off + 2*math.pi*k/n), z) for k in range(n)]

def frustum(cx, cy, z, r1, r2, h, col, n=16, cap=True, cols=None):
    a = ring(cx, cy, z, r1, n); b = ring(cx, cy, z+h, r2, n)
    fs = [Face(a[::-1], col)]
    if cap and r2 > 0.001: fs.append(Face(b, col))
    for k in range(n):
        c = cols[k % len(cols)] if cols else col
        if r2 > 0.001:
            fs.append(Face([a[k], a[(k+1) % n], b[(k+1) % n], b[k]], c))
        else:
            fs.append(Face([a[k], a[(k+1) % n], (cx, cy, z+h)], c))
    return part_faces(fs)

def cyl(cx, cy, z, r, h, col, n=16, **kw): return frustum(cx, cy, z, r, r, h, col, n, **kw)
def cone(cx, cy, z, r, h, col, n=16, **kw): return frustum(cx, cy, z, r, 0, h, col, n, **kw)

def dome(cx, cy, z, r, col, n=16, bands=4, ribbed=False, hscale=1.0):
    fs = []
    rings = []
    for b in range(bands+1):
        ph = (math.pi/2) * b / bands
        rr = r * math.cos(ph); zz = z + r * hscale * math.sin(ph)
        rings.append(ring(cx, cy, zz, rr, n) if b < bands else None)
    top = (cx, cy, z + r*hscale)
    fs.append(Face(rings[0][::-1], col))
    for b in range(bands):
        A = rings[b]; B = rings[b+1]
        for k in range(n):
            c = shade(col, 0.88) if (ribbed and k % 2) else col
            if B is None:
                fs.append(Face([A[k], A[(k+1) % n], top], c))
            else:
                fs.append(Face([A[k], A[(k+1) % n], B[(k+1) % n], B[k]], c))
    return part_faces(fs)

def pyramid(x, y, z, w, d, h, col):
    a = [(x, y, z), (x+w, y, z), (x+w, y+d, z), (x, y+d, z)]
    ap = (x+w/2, y+d/2, z+h)
    fs = [Face(a[::-1], col)] + [Face([a[k], a[(k+1) % 4], ap], col) for k in range(4)]
    return part_faces(fs)

def flag(x, y, z, length, height, col, pole_h, pole_col='#6b4425', tail=False):
    parts = [box(x-0.05, y-0.05, z, 0.1, 0.1, pole_h, pole_col)]
    t = z + pole_h
    if tail:   # at quyruğu tuğ
        pts = [(x, y, t-0.1), (x+0.25, y+0.05, t-0.5), (x+0.1, y+0.05, t-1.2), (x-0.12, y, t-0.6)]
        parts.append([Face(pts, col, normal=(0, 1, 0), cull=False)])
        parts.append(cone(x, y, t-0.05, 0.12, 0.3, '#e9b949', n=6))
    else:
        pts = [(x, y, t-0.05), (x+length, y+0.12, t-0.05-height*0.45), (x, y, t-0.05-height)]
        parts.append([Face(pts, col, normal=(0, 1, 0), cull=False)])
        parts.append(cone(x, y, t-0.06, 0.09, 0.25, '#e9b949', n=6))
    return parts

def decal_j(x0, x1, y, z0, z1, col):     # +j üzünə (sol-ön) yapışan düzbucaq
    return [Face([(x0, y+0.01, z0), (x1, y+0.01, z0), (x1, y+0.01, z1), (x0, y+0.01, z1)], col, normal=(0, 1, 0))]

def decal_i(x, y0, y1, z0, z1, col):     # +i üzünə (sağ-ön)
    return [Face([(x+0.01, y0, z0), (x+0.01, y1, z0), (x+0.01, y1, z1), (x+0.01, y0, z1)], col, normal=(1, 0, 0))]

def arch_j(x0, x1, y, z0, z1, col):      # tağ formalı qapı (+j üzündə)
    xm = (x0+x1)/2; hw = (x1-x0)/2; zs = z1 - hw
    pts = [(x0, y+0.012, z0), (x1, y+0.012, z0), (x1, y+0.012, zs)]
    for k in range(1, 6):
        a = math.pi * k / 6
        pts.append((xm + hw*math.cos(a), y+0.012, zs + hw*0.9*math.sin(a) + (0.25*hw if k == 3 else 0)))
    pts.append((x0, y+0.012, zs))
    return [Face(pts, col, normal=(0, 1, 0))]

def arch_i(x, y0, y1, z0, z1, col):
    ym = (y0+y1)/2; hw = (y1-y0)/2; zs = z1 - hw
    pts = [(x+0.012, y1, z0), (x+0.012, y0, z0), (x+0.012, y0, zs)]
    for k in range(1, 6):
        a = math.pi * k / 6
        pts.append((x+0.012, ym - hw*math.cos(a), zs + hw*0.9*math.sin(a) + (0.25*hw if k == 3 else 0)))
    pts.append((x+0.012, y1, zs))
    return [Face(pts, col, normal=(1, 0, 0))]

class Obj:
    def __init__(self, ci, cj, parts, z=0.0, shadow=None):
        self.key = ci + cj + 0.001*z
        self.parts = parts
        self.shadow = shadow   # (ci, cj, rx, ry)

# ---------- ümumi səhnə ----------
GOLD = '#e9b949'

def ground(pave_r, pave_col, edge_col):
    out = []
    top = [(0, 0, 0), (10, 0, 0), (10, 10, 0), (0, 10, 0)]
    out.append(render_face(Face(top, '#a5cf5e', normal=(0, 0, 1), flat=True)))
    # yan üzlər
    out.append(render_face(Face([(10, 0, 0), (10, 10, 0), (10, 10, -0.9), (10, 0, -0.9)], '#7d5532', normal=(1, 0, 0), flat=True)))
    out.append(render_face(Face([(0, 10, 0), (10, 10, 0), (10, 10, -0.9), (0, 10, -0.9)], '#9a6b3f', normal=(0, 1, 0), flat=True)))
    # yuxarı-sol kənar işığı
    p0, p1, p2 = proj((0, 10, 0)), proj((0, 0, 0)), proj((10, 0, 0))
    out.append('<polyline points="%.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="none" stroke="#c4e483" stroke-width="2"/>' % (*p0, *p1, *p2))
    if pave_r > 0:
        a, b = 5 - pave_r, 5 + pave_r
        out.append(render_face(Face([(a, a, 0.01), (b, a, 0.01), (b, b, 0.01), (a, b, 0.01)], edge_col, normal=(0, 0, 1), flat=True)))
        a2, b2 = a + 0.22, b - 0.22
        out.append(render_face(Face([(a2, a2, 0.02), (b2, a2, 0.02), (b2, b2, 0.02), (a2, b2, 0.02)], pave_col, normal=(0, 0, 1), flat=True)))
    return out

def shadow_svg(s):
    ci, cj, rx, ry = s
    x, y = proj((ci + 0.25, cj + 0.25, 0))
    return '<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="#1d1733" fill-opacity="0.16"/>' % (x, y, rx*K*1.25, ry*K*0.66)

def render(objs, ground_svg, title=None):
    body = list(ground_svg)
    for o in objs:
        if o.shadow: body.append(shadow_svg(o.shadow))
    for o in sorted(objs, key=lambda o: o.key):
        for p in o.parts:
            for f in p:
                s = render_face(f)
                if s: body.append(s)
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">%s</svg>' % (W, H, W, H, ''.join(body))

# ---------- planlaşdırma ----------
GRID = [1.4, 3.2, 5.0, 6.8, 8.6]
EDGE = [(6.8, 8.6), (8.6, 6.8), (3.2, 8.6), (8.6, 3.2), (1.4, 6.8), (6.8, 1.4),
        (5.0, 8.6), (8.6, 5.0), (1.4, 3.2), (3.2, 1.4), (1.4, 5.0), (5.0, 1.4)]
CORNERS = [(1.4, 1.4), (1.4, 8.6), (8.6, 1.4), (8.6, 8.6)]
LEVELS = 12
HOUSES = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 12]
BIG    = [0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5, 7]
TOWERS = [0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3]
TREES  = [0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3]
SC  = [0.60, 0.64, 0.68, 0.72, 0.78, 0.83, 0.87, 0.91, 0.95, 0.98, 1.0, 1.0]
MON = [0.48, 0.53, 0.58, 0.63, 0.68, 0.73, 0.78, 0.84, 0.9, 0.95, 1.0, 1.06]

def towers_n(s): return TOWERS[s-1]

def tree(ci, cj, h=1.5):
    P = [box(ci-0.07, cj-0.07, 0, 0.14, 0.14, 0.35, '#7a4d24'),
         cone(ci, cj, 0.25, 0.42, h*0.75, '#3f8f45', n=8),
         cone(ci, cj, 0.25+h*0.4, 0.3, h*0.6, '#4fa552', n=8)]
    return Obj(ci, cj, P, shadow=(ci, cj, 0.45, 0.45))

TREE_POS = [(8.9, 8.2), (8.2, 8.9), (9.1, 9.1)]

def sp(p, sc): return (5 + (p[0]-5)*sc, 5 + (p[1]-5)*sc)

# ---------- SƏLCUQLU ----------
class Seljuk:
    key, name, team = 'seljuk', 'Səlcuqlu', '#16a085'
    wall, wall2, cream, turq, brick = '#dba660', '#cf9750', '#f2e2bb', '#22b3a2', '#c4824a'
    pave, edge = '#eadbb4', '#cdb98e'

    def house(self, ci, cj, k, big):
        w = 1.25; h = 1.65 if big else (0.85 if k % 2 else 1.0)
        x, y = ci - w/2, cj - w/2
        col = self.wall if k % 2 == 0 else self.wall2
        P = [box(x, y, 0, w, w, h, col),
             box(x-0.04, y-0.04, h, w+0.08, w+0.08, 0.12, self.cream)]
        P.append(arch_j(x+0.42, x+0.82, y+w, 0, 0.58, self.team))
        P.append(decal_i(x+w, y+0.45, y+0.8, 0.45, 0.7, '#7a4d24'))
        if big:
            P.append(arch_j(x+0.47, x+0.77, y+w, 1.0, 1.4, '#7a4d24'))
            P.append(pyramid(x+0.25, y+0.25, h+0.12, 0.75, 0.75, 0.45, self.turq))
        return Obj(ci, cj, P, shadow=(ci, cj, 0.85, 0.85))

    def tower(self, ci, cj, capital=False):
        r = 0.62; h = 3.4 if capital else 2.7
        P = [cyl(ci, cj, 0, r, h, self.brick, n=8),
             cyl(ci, cj, h*0.55, r+0.04, 0.16, self.cream, n=8),
             cyl(ci, cj, h, r+0.1, 0.18, self.cream, n=8),
             cone(ci, cj, h+0.18, r+0.1, 1.0, self.turq, n=8)]
        P.append(arch_j(ci-0.18, ci+0.18, cj+r*0.92, 0, 0.6, '#6e4320'))
        if capital:
            P += flag(ci, cj, h+1.1, 1.5, 0.95, self.team, 1.3)
            P.append(cyl(ci, cj, h+0.95, 0.12, 0.12, GOLD, n=6))
        else:
            P.append(cyl(ci, cj, h+1.12, 0.07, 0.12, GOLD, n=6))
        return Obj(ci, cj, P, shadow=(ci, cj, 0.7, 0.7))

    def center(self, s, sc):
        o = []
        if s < 5:   # quyu
            o.append(Obj(5, 5, [cyl(5, 5, 0, 0.45, 0.35, '#bfb6a3', n=10),
                                [Face(ring(5, 5, 0.36, 0.34, 10), '#3f92d6', normal=(0, 0, 1))],
                                box(4.62, 4.98, 0.35, 0.06, 0.06, 0.7, '#6b4425'), box(5.32, 4.98, 0.35, 0.06, 0.06, 0.7, '#6b4425'),
                                box(4.62, 4.96, 1.05, 0.76, 0.1, 0.1, '#6b4425')], shadow=(5, 5, 0.5, 0.5)))
        else:
            fx = 5 if s < 8 else 5.9
            o.append(Obj(fx, fx, [cyl(fx, fx, 0, 0.85, 0.3, self.cream, n=8),
                                  [Face(ring(fx, fx, 0.31, 0.7, 8), '#5cb8e8', normal=(0, 0, 1))],
                                  cyl(fx, fx, 0.3, 0.16, 0.5, self.cream, n=8),
                                  cyl(fx, fx, 0.8, 0.3, 0.1, self.turq, n=8)], shadow=(fx, fx, 0.9, 0.9)))
            if s >= 8:   # kümbet
                k = 4.1
                o.append(Obj(k, k, [cyl(k, k, 0, 0.85, 1.7, self.wall, n=8),
                                    cyl(k, k, 1.7, 0.92, 0.15, self.cream, n=8),
                                    cone(k, k, 1.85, 0.92, 1.1, self.turq, n=8),
                                    arch_j(k-0.25, k+0.25, k+0.8, 0, 0.9, self.team)], shadow=(k, k, 0.9, 0.9)))
        return o

    def monument(self, s, m):
        """Paytaxt: böyük kərpic məscid + firuzəyi qübbə + minarə + portal; böyükdə kümbet."""
        o = []
        hw = 1.7*m; x0, y0 = 5-hw, 5-hw; w = 2*hw; h = 1.6*m + 0.3
        # minarə arxada
        mi = (x0+w-0.3*m, y0+0.3*m)
        mh = 3.2*m + 1.2
        o.append(Obj(mi[0]-0.6, mi[1]+0.6, [cyl(*mi, 0, 0.36*m+0.06, mh, self.brick, n=10),
                                           cyl(*mi, mh*0.6, 0.48*m+0.06, 0.15, self.cream, n=10),
                                           cyl(*mi, mh, 0.42*m+0.06, 0.22, self.turq, n=10),
                                           cone(*mi, mh+0.22, 0.4*m+0.06, 0.7*m+0.2, self.turq, n=10),
                                           cyl(*mi, mh+0.9*m+0.2, 0.06, 0.25, GOLD, n=6)]))
        base = [box(x0, y0, 0, w, w, h, self.wall),
                box(x0-0.05, y0-0.05, h, w+0.1, w+0.1, 0.14, self.cream)]
        for t in range(3):
            base.append(arch_j(x0+w*(0.15+0.28*t), x0+w*(0.15+0.28*t)+0.32*m+0.1, y0+w, 0.1, 0.9*m+0.1, '#8a5a2b'))
        base.append(arch_i(x0+w, y0+w*0.35, y0+w*0.65, 0.1, 0.9*m+0.2, '#8a5a2b'))
        o.append(Obj(5, 5, base, z=0, shadow=(5, 5, hw+0.4, hw+0.4)))
        dr = 1.15*m
        o.append(Obj(5, 5, [cyl(5, 5, h+0.14, dr*0.95, 0.4*m, self.cream, n=16),
                            dome(5, 5, h+0.14+0.4*m, dr, self.turq, n=16, bands=4, hscale=1.05),
                            cyl(5, 5, h+0.14+0.4*m+dr*1.05, 0.08, 0.35, GOLD, n=6)], z=h))
        # portal (pishtak) ön-sol üzdə
        pw = 1.5*m; px = 5 - pw/2; py = y0 + w - 0.05
        ph = h + 0.9*m
        o.append(Obj(5, y0+w+0.2, [box(px, py, 0, pw, 0.45, ph, self.cream),
                                  decal_j(px+0.12, px+pw-0.12, py+0.45, 0.12, ph-0.15, self.turq),
                                  arch_j(px+pw*0.3, px+pw*0.7, py+0.45, 0, ph*0.72, '#2b5f73'),
                                  box(px-0.04, py-0.04, ph, pw+0.08, 0.53, 0.1, GOLD)]))
        if s >= 8:
            k = (x0+0.3, y0+0.3)
            o.append(Obj(k[0]-0.3, k[1]-0.3, [cyl(*k, 0, 0.55, 1.5, self.wall, n=8),
                                              cone(*k, 1.5, 0.62, 0.9, self.turq, n=8)]))
        if s >= 11:
            k2 = (x0+0.25, y0+w-0.25)
            o.append(Obj(k2[0]+0.3, k2[1]-0.3, [cyl(*k2, 0, 0.55, 1.5, self.wall, n=8),
                                                cone(*k2, 1.5, 0.62, 0.9, self.turq, n=8)]))
        return o

# ---------- BÖYÜK HUN ----------
class GreatHun:
    key, name, team = 'greathun', 'Böyük Hun', '#8e44ad'
    felt, roof, wood, dwood, red, tail = '#f4efe2', '#e7ddc5', '#9a663a', '#6b4425', '#c0392b', '#2b2620'
    pave, edge = '#d7c49a', '#bea777'

    def yurt(self, ci, cj, r, k=0, band=None, roofcol=None, top=GOLD):
        h = r*0.8
        P = [cyl(ci, cj, 0, r, h, self.felt, n=16),
             cyl(ci, cj, h*0.55, r+0.02, 0.14, band or self.team, n=16)]
        # qapı — kameraya baxan üzdə
        a = math.pi/4; dx, dy = math.cos(a), math.sin(a)
        rr = r*math.cos(math.pi/16)+0.01; hw = r*0.22
        cxd, cyd = ci + rr*dx, cj + rr*dy
        P.append([Face([(cxd - hw*dy, cyd + hw*dx, 0), (cxd + hw*dy, cyd - hw*dx, 0),
                        (cxd + hw*dy, cyd - hw*dx, h*0.78), (cxd - hw*dy, cyd + hw*dx, h*0.78)], self.red, normal=(dx, dy, 0))])
        P.append(cone(ci, cj, h, r+0.1, r*0.55, roofcol or self.roof, n=16))
        P.append(cyl(ci, cj, h+r*0.5, r*0.16, 0.08, top, n=8))
        return P

    def house(self, ci, cj, k, big):
        r = 0.78 if big else 0.6 + 0.04*(k % 2)
        return Obj(ci, cj, self.yurt(ci, cj, r, k), shadow=(ci, cj, r+0.15, r+0.15))

    def tower(self, ci, cj, capital=False):
        h = 2.6 if capital else 2.1; s = 0.55
        P = []
        for (dx, dy) in [(-s, -s), (s, -s), (-s, s), (s, s)]:
            P.append(box(ci+dx-0.06, cj+dy-0.06, 0, 0.12, 0.12, h, self.dwood))
        P.append(box(ci-s-0.15, cj-s-0.15, h, 2*s+0.3, 2*s+0.3, 0.16, self.wood))
        P.append(box(ci-s-0.15, cj+s+0.07, h+0.16, 2*s+0.3, 0.08, 0.3, self.dwood))
        P.append(box(ci+s+0.07, cj-s-0.15, h+0.16, 0.08, 2*s+0.3, 0.3, self.dwood))
        P.append(pyramid(ci-s-0.2, cj-s-0.2, h+0.5, 2*s+0.4, 2*s+0.4, 0.55, self.team))
        for (dx, dy) in [(-s, -s), (s, -s), (-s, s), (s, s)]:
            P.append(box(ci+dx-0.05, cj+dy-0.05, h+0.16, 0.1, 0.1, 0.36, self.dwood))
        if capital:
            P += flag(ci, cj, h+1.05, 1.6, 1.0, self.team, 1.4, pole_col=self.dwood)
        else:
            P += flag(ci+0.0, cj, h+1.05, 0, 0, self.tail, 1.2, pole_col=self.dwood, tail=True)
        return Obj(ci, cj, P, shadow=(ci, cj, 0.75, 0.75))

    def cart(self, ci, cj):
        P = [box(ci-0.5, cj-0.3, 0.22, 1.0, 0.6, 0.3, self.wood),
             box(ci+0.5, cj-0.04, 0.25, 0.7, 0.08, 0.06, self.dwood)]
        for dx in (-0.25, 0.25):
            P.append([Face([(ci+dx+0.22*math.cos(t*math.pi/4), cj+0.31, 0.22+0.22*math.sin(t*math.pi/4)) for t in range(8)], self.dwood, normal=(0, 1, 0))])
        P.append(box(ci-0.4, cj-0.25, 0.52, 0.8, 0.5, 0.25, '#e2d6bb'))
        return Obj(ci, cj, P, shadow=(ci, cj, 0.6, 0.4))

    def campfire(self, ci, cj, big=False):
        r = 0.45 if big else 0.32
        P = []
        for t in range(7):
            a = 2*math.pi*t/7
            P.append(box(ci+r*math.cos(a)-0.07, cj+r*math.sin(a)-0.07, 0, 0.14, 0.14, 0.1, '#9a9488'))
        P.append(cone(ci, cj, 0.05, r*0.7, 0.55, '#f39c12', n=5))
        P.append(cone(ci, cj, 0.05, r*0.4, 0.75, '#f7d154', n=5))
        return Obj(ci, cj, P)

    def center(self, s, sc):
        o = []
        if s < 5:
            o.append(self.campfire(5, 5))
        else:
            # daş qurbangah + böyük ocaq
            o.append(self.campfire(5.6, 5.6, True))
            o.append(Obj(4.4, 4.4, [box(3.9, 3.9, 0, 1.0, 1.0, 0.45, '#a59d8c'), box(4.0, 4.0, 0.45, 0.8, 0.8, 0.12, '#c2baa8')], shadow=(4.4, 4.4, 0.7, 0.7)))
            if s >= 8:   # müqəddəs kurqan və tuğlar
                o.append(Obj(4.2, 5.8, [frustum(4.2, 5.8, 0, 0.95, 0.35, 0.7, '#8fae58', n=12)] +
                             flag(4.2, 5.8, 0.7, 0, 0, self.tail, 1.4, pole_col=self.dwood, tail=True), shadow=(4.2, 5.8, 1.0, 1.0)))
                o.append(Obj(5.8, 4.2, [frustum(5.8, 4.2, 0, 0.8, 0.3, 0.55, '#8fae58', n=12)] +
                             flag(5.8, 4.2, 0.55, 0.9, 0.6, self.team, 1.3, pole_col=self.dwood)))
        return o

    def extras(self, s, sc):
        o = []
        if s >= 4: o.append(self.cart(*sp((5.6, 8.0), sc)))
        if s >= 7: o.append(self.cart(*sp((8.0, 5.6), sc)))
        return o

    def monument(self, s, m):
        """Paytaxt Lunçen: hündür taxta səki üstündə böyük xan yurdu, bayraqlar."""
        o = []
        hw = 1.8*m; ph = 0.35 + 0.25*m
        plat = [box(5-hw, 5-hw, 0, 2*hw, 2*hw, ph, self.wood, top='#b78452'),
                box(5-0.45*m, 5+hw, 0, 0.9*m, 0.35, ph*0.5, self.dwood)]
        o.append(Obj(5, 5, plat, shadow=(5, 5, hw+0.3, hw+0.3)))
        r = 1.25*m + 0.1
        big = self.yurt(5, 5, r, band=GOLD, roofcol=self.team, top=GOLD)
        # yurdu səkinin üstünə qaldır
        lifted = []
        for p in big:
            for f in p: f.pts = [(q[0], q[1], q[2]+ph) for q in f.pts]
            lifted.append(p)
        o.append(Obj(5, 5, lifted, z=ph))
        # künclərdə bayraqlar
        for (dx, dy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)]:
            fx, fy = 5 + dx*(hw-0.2), 5 + dy*(hw-0.2)
            if dx == dy == 1 and s < 8: continue
            o.append(Obj(fx, fy, flag(fx, fy, ph, 0.9*m+0.3, 0.6*m+0.2, self.team, 1.6*m+0.8, pole_col=self.dwood), z=ph))
        if s >= 8:   # iki kiçik yurd səkinin yanında
            for (a, b) in [(5-hw+0.55, 5+hw-0.55), (5+hw-0.55, 5-hw+0.55)][:1 if s < 11 else 2]:
                y = self.yurt(a, b, 0.42, band=GOLD)
                for p in y:
                    for f in p: f.pts = [(q[0], q[1], q[2]+ph) for q in f.pts]
                o.append(Obj(a, b, y, z=ph))
        return o

# ---------- TEYMURİLƏR ----------
class Timurid:
    key, name, team = 'timurid', 'Teymurilər', '#7f8c8d'
    wall, wall2, cream, cobalt, turq = '#dcbf90', '#cfae7c', '#f1e3c4', '#2457a8', '#2fb3c4'
    pave, edge = '#ece0c4', '#cbb88f'

    def house(self, ci, cj, k, big):
        w = 1.25; h = 1.6 if big else (0.9 if k % 2 else 0.8)
        x, y = ci - w/2, cj - w/2
        col = self.wall if k % 2 == 0 else self.wall2
        P = [box(x, y, 0, w, w, h, col),
             box(x-0.03, y-0.03, h, w+0.06, w+0.06, 0.1, self.cream),
             box(x+0.02, y+w-0.02, h-0.25, w-0.04, 0.03, 0.12, self.turq)]
        P.append(arch_j(x+0.42, x+0.82, y+w, 0, 0.6, self.cobalt))
        P.append(decal_i(x+w, y+0.45, y+0.8, 0.42, 0.68, '#6e4a26'))
        if big:
            P.append(arch_j(x+0.47, x+0.77, y+w, 0.95, 1.35, '#6e4a26'))
            P.append(cyl(ci, cj, h+0.1, 0.38, 0.12, self.cream, n=12))
            P.append(dome(ci, cj, h+0.22, 0.38, self.turq, n=12, bands=3, ribbed=True, hscale=1.1))
        return Obj(ci, cj, P, shadow=(ci, cj, 0.85, 0.85))

    def minaret(self, ci, cj, h, r, capital=False):
        P = []
        seg = 5; sh = h/seg
        for t in range(seg):
            col = [self.cobalt, self.turq, self.cream][t % 3] if t < seg-1 else self.cobalt
            P.append(frustum(ci, cj, t*sh, r*(1-0.04*t), r*(1-0.04*(t+1)), sh, col, n=12))
        rt = r*(1-0.04*seg)
        P.append(cyl(ci, cj, h, rt+0.16, 0.14, self.cream, n=12))
        P.append(cyl(ci, cj, h+0.14, rt*0.9, 0.42, self.turq, n=12))
        P.append(dome(ci, cj, h+0.56, rt*0.95, self.turq, n=12, bands=3, hscale=1.2))
        P.append(cyl(ci, cj, h+0.56+rt*1.1, 0.05, 0.25, GOLD, n=6))
        return P

    def tower(self, ci, cj, capital=False):
        h = 3.1 if capital else 2.5
        P = self.minaret(ci, cj, h, 0.48)
        if capital:
            P += flag(ci, cj, h+1.25, 1.5, 0.95, self.team, 1.3, pole_col='#5b4a36')
            P += [cyl(ci, cj, h+1.2, 0.12, 0.12, GOLD, n=6)]
        return Obj(ci, cj, P, shadow=(ci, cj, 0.6, 0.6))

    def center(self, s, sc):
        o = []
        if s < 5:
            o.append(Obj(5, 5, [box(4.55, 4.55, 0, 0.9, 0.9, 0.22, self.cream),
                                [Face([(4.68, 4.68, 0.23), (5.32, 4.68, 0.23), (5.32, 5.32, 0.23), (4.68, 5.32, 0.23)], '#3f92d6', normal=(0, 0, 1))]]))
        else:
            # hovuz (hauz)
            hx = 5 if s < 8 else 5.75
            o.append(Obj(hx, hx, [box(hx-0.9, hx-0.9, 0, 1.8, 1.8, 0.2, self.cream),
                                  [Face([(hx-0.75, hx-0.75, 0.21), (hx+0.75, hx-0.75, 0.21), (hx+0.75, hx+0.75, 0.21), (hx-0.75, hx+0.75, 0.21)], '#4fa7df', normal=(0, 0, 1))]],
                         shadow=None))
            if s >= 8:   # çarsu (günbəzli bazar)
                c = 4.15
                o.append(Obj(c, c, [box(c-0.85, c-0.85, 0, 1.7, 1.7, 1.2, self.wall),
                                    box(c-0.88, c-0.88, 1.2, 1.76, 1.76, 0.1, self.cream),
                                    arch_j(c-0.3, c+0.3, c+0.85, 0, 0.9, self.cobalt),
                                    arch_i(c+0.85, c-0.3, c+0.3, 0, 0.9, self.cobalt),
                                    cyl(c, c, 1.3, 0.6, 0.2, self.cream, n=12),
                                    dome(c, c, 1.5, 0.62, self.turq, n=12, bands=3, ribbed=True, hscale=1.1)],
                             shadow=(c, c, 1.0, 1.0)))
        return o

    def monument(self, s, m):
        """Paytaxt Səmərqənd: Registan — nəhəng kaşılı portal (piştaq), qabırğalı firuzəyi qübbə, minarələr."""
        o = []
        hw = 1.75*m; x0, y0 = 5-hw, 5-hw; w = 2*hw; h = 1.3*m + 0.35
        base = [box(x0, y0, 0, w, w, h, self.wall),
                box(x0-0.04, y0-0.04, h, w+0.08, w+0.08, 0.12, self.cream),
                box(x0, y0+w-0.02, h-0.35, w, 0.03, 0.2, self.cobalt),
                box(x0+w-0.02, y0, h-0.35, 0.03, w, 0.2, self.cobalt)]
        for t in range(3):
            base.append(arch_i(x0+w, y0+w*(0.12+0.3*t), y0+w*(0.12+0.3*t)+0.3*m+0.12, 0.1, 0.8*m+0.15, self.cobalt))
        o.append(Obj(5, 5, base, shadow=(5, 5, hw+0.4, hw+0.4)))
        dr = 1.1*m
        dc = (5-0.25*m, 5-0.25*m)
        o.append(Obj(5, 5, [cyl(*dc, h+0.12, dr*0.85, 0.75*m, self.turq, n=16, cols=[self.turq, self.cobalt]),
                            dome(*dc, h+0.12+0.75*m, dr, self.turq, n=16, bands=5, ribbed=True, hscale=1.3),
                            cyl(*dc, h+0.12+0.75*m+dr*1.3, 0.07, 0.35, GOLD, n=6)], z=h))
        # piştaq ön-sol üzdə
        pw = 2.0*m; px = 5 - pw/2; py = y0 + w - 0.05; ph = h + 1.5*m
        o.append(Obj(5, y0+w+0.25, [box(px, py, 0, pw, 0.5, ph, self.cobalt, top=self.cream),
                                   decal_j(px+0.1, px+pw-0.1, py+0.5, ph-0.32, ph-0.1, self.turq),
                                   decal_j(px+0.1, px+0.22, py+0.5, 0, ph-0.32, self.turq),
                                   decal_j(px+pw-0.22, px+pw-0.1, py+0.5, 0, ph-0.32, self.turq),
                                   arch_j(px+pw*0.22, px+pw*0.78, py+0.5, 0, ph*0.78, '#1d3566'),
                                   arch_j(px+pw*0.36, px+pw*0.64, py+0.5, 0, ph*0.45, '#e9b949')]))
        # portalın yanında iki minarə
        mh = 2.2*m + 0.9
        for mx in (px - 0.1, px + pw + 0.1):
            o.append(Obj(mx, py+0.3, self.minaret(mx, py+0.3, mh, 0.22*m+0.1)))
        if s >= 11:
            mx, my = x0+0.3, y0+0.3
            o.append(Obj(mx-0.5, my-0.5, self.minaret(mx, my, mh+0.6, 0.22*m+0.1)))
        if s >= 8:   # arxada ikinci mədrəsə qübbəsi
            c2 = (x0+w-0.5, y0+0.5)
            o.append(Obj(c2[0]-0.4, c2[1]-0.4, [cyl(*c2, h+0.12, 0.5, 0.4, self.cobalt, n=12),
                                                dome(*c2, h+0.52, 0.55, self.turq, n=12, bands=4, ribbed=True, hscale=1.25)], z=h))
        return o

# ---------- şəhər ----------
def city(N, s, capital, with_ground=True):
    sc = SC[s-1]
    objs = []
    nh = HOUSES[s-1]
    big_n = BIG[s-1]
    slots = EDGE[:nh]
    for k, p in enumerate(slots):
        ci, cj = sp(p, sc)
        objs.append(N.house(ci, cj, k, big=(k >= nh - big_n)))
    nt = towers_n(s)
    if capital: nt = max(nt, 1)
    for t in range(nt):
        ci, cj = sp(CORNERS[t], sc)
        objs.append(N.tower(ci, cj, capital=(capital and t == 0)))
    if capital:
        objs += N.monument(s, MON[s-1])
    else:
        objs += N.center(s, sc)
    if hasattr(N, 'extras'):
        objs += N.extras(s, sc)
    for t in range(TREES[s-1]):
        objs.append(tree(*TREE_POS[t]))
    pr = 4.6*sc
    pave, edge = N.pave, N.edge
    if capital: edge = '#d6a93a'
    return render(objs, ground(pr, pave, edge) if with_ground else [])

CIVS = {'seljuk': Seljuk, 'greatHuns': GreatHun, 'timurid': Timurid}
SPRITE_W = 224   # oyunda xana 64 px; kamera yaxınlaşanda da kəskin qalsın


def _png(svg, path, w=512):
    with tempfile.NamedTemporaryFile('w', suffix='.svg', delete=False) as f:
        f.write(svg)
    subprocess.run(['rsvg-convert', '-w', str(w), '-h', str(w), f.name, '-o', path], check=True)
    os.unlink(f.name)


def make_sprites(out):
    """Oyun üçün: torpaqsız. Kiçik şəhərlər bir az iri çəkilir (oxunsun deyə), sonra hər şəkil
    xananın mərkəzi şəklin tam ortasında qalacaq kimi kəsilir. Bütün şəkillərdə 1 xana = SPRITE_W px,
    ona görə oyun şəkli ölçüsünə görə çəkir (map2d.gd → CITY_ART_W)."""
    global K
    from PIL import Image
    os.makedirs(out, exist_ok=True)
    k = SPRITE_W / 440.0          # 10 vahidlik romb 440 px idi
    n = 0
    for cid, N in CIVS.items():
        for capital in (False, True):
            for s in range(1, LEVELS + 1):
                K = 22.0 * (1.0 / SC[s-1]) ** 0.85
                name = '%s_%s_%02d.png' % (cid, 'capital' if capital else 'city', s)
                tmp = os.path.join(tempfile.gettempdir(), name)
                _png(city(N(), s, capital, with_ground=False), tmp)
                im = Image.open(tmp)
                x0, y0, x1, y1 = im.getbbox()
                hw = max(CX - x0, x1 - CX) + 2
                hh = max(CY - y0, y1 - CY) + 2
                im = im.crop((CX - hw, CY - hh, CX + hw, CY + hh))
                im.resize((max(2, round(im.width * k)), max(2, round(im.height * k))), Image.LANCZOS).save(os.path.join(out, name[:-4] + '.webp'), 'WEBP', lossless=True, quality=100, method=6)
                os.unlink(tmp)
                n += 1
    K = 22.0
    print('sprites:', n, '-> 1 tile =', SPRITE_W, 'px')


if __name__ == '__main__':
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if '--preview' in sys.argv:
        out = '/tmp/city-preview'
        for cid, N in CIVS.items():
            for capital in (False, True):
                d = os.path.join(out, cid, 'capital' if capital else 'city')
                os.makedirs(d, exist_ok=True)
                for s in range(1, LEVELS + 1):
                    _png(city(N(), s, capital), os.path.join(d, '%02d.png' % s))
        print('preview ->', out)
    else:
        make_sprites(os.path.join(root, 'godot', 'art', 'map', 'city'))
