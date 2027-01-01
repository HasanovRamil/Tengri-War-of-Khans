"""Shared soldier pictures (Gemini, 1024 px, one soldier beside a flag pole) -> godot/art/soldiers/.

  python3 scripts/make-soldier-art.py <folder with <set>_<type>.webp|png>

Writes <set>_<type>.webp (256 px, transparent), for the sets that several countries share also
<set>_<type>.tint.webp (alpha = how much of the pixel is the coat, red = its light), and the outline of the
flag cloth of every picture into shared/soldier-art.json ("cloth"). The game puts the ruler's own flag on
that cloth and dyes the coat in the country's colour (godot/scripts/soldier_art.gd)."""
import importlib.util, json, sys, tempfile
from multiprocessing import Pool
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('king_art', ROOT / 'scripts/make-king-art.py')
king = importlib.util.module_from_spec(spec)
spec.loader.exec_module(king)
OUT = ROOT / 'godot/art/soldiers'
DATA = ROOT / 'shared/soldier-art.json'
SIZE = 256


# rulers' own soldiers (royal_*) with legs of a horse, camel or wheels to see the ground between
MOUNTED = tuple('royal_' + x for x in (
    'macedon_boyuk_isgender france_napoleon france_sarlman mongols_cingiz_xan europeanhuns_attila egypt_ii_ramses ayyubid_selaheddin mali_mansa_musa poland_iii_yan_sobieski sassanid_i_xosrov_enusirevan '
    'ottoman_osman_qazi goldenhorde_batu_xan bulgar_krum persia_i_dara persia_kserks rome_i_konstantin maratha_i_baji_rao russia_ii_yekaterina china_tayzong_tan '
    'akkoyunlu_uzun_hesen karakoyunlu_cahan_sah ghaznavid_qezneli_mahmud khwarazm_celaleddin_menguberdi mamluk_sultan_baybars lithuania_vitovt hungary_matyas_korvin '
    'byzantium_i_yustinian sassanid_i_sapur safavid_sah_ismayil seljuk_alp_arslan greathuns_mete_xan '
    'ottoman_ii_ebdulhemid safavid_sah_abbas safavid_ii_sah_abbas safavid_ii_sah_ismayil safavid_sam_mirze safavid_mehemmed_xudabende safavid_iii_abbas gokturk_bilge_xaqan gokturk_bumin_xaqan gokturk_mugan_xaqan gokturk_qutluq_ilteris gokturk_qapagan_xaqan gokturk_isbara_xaqan gokturk_taspar_xaqan gokturk_illig_xaqan seljuk_meliksah seljuk_togrul_bey seljuk_i_qilinc_arslan seljuk_cagri_bey seljuk_selcuq_bey seljuk_sultan_sencer '
    'seljuk_i_rukneddin seljuk_ii_qilinc_arslan seljuk_i_mehemmed_teper seljuk_berkyaruq seljuk_i_qiyaseddin_keyxosrov timurid_emir_teymur timurid_ulug_bey timurid_sahrux bulgar_i_simeon bulgar_ii_ivan_asen bulgar_i_boris bulgar_kaloyan bulgar_i_petar avar_bayan_i '
    'spain_ferdinand_araqonlu '
    'france_hugo_kapet france_xi_ludovik egypt_i_ptolemey poland_i_ziqmund_qoca assyria_i_tiqlatpalasar hittite_iii_hattusili '
    'goldenhorde_batu_xan goldenhorde_toxtamis goldenhorde_berke goldenhorde_ehmed_xan goldenhorde_canibey goldenhorde_edige goldenhorde_mongke_teymur goldenhorde_tudamengu goldenhorde_uruz_xan '
    'georgia_i_vaqtanq_qorqasali georgia_i_teymuraz russia_i_pavel '
    'mongols_xubilay mongols_ogedey mongols_mongke mongols_qazan_xan mongols_guyuk mongols_tolu mongols_toregene_xatun akkoyunlu_qara_yuluq_osman akkoyunlu_qara_osman_oglu_eli_bey akkoyunlu_elvend_mirze akkoyunlu_murad_bey karakoyunlu_qara_yusif karakoyunlu_bayram_xoca karakoyunlu_pirbudaq karakoyunlu_heseneli karakoyunlu_qara_mehemmed ghaznavid_i_mesud ghaznavid_alptekin ghaznavid_medud ghaznavid_iii_mesud khazar_yosef_xaqan khazar_busir_xaqan khazar_barcil uyghur_qutluq_bilge_kul_xaqan uyghur_moyun_cor uyghur_bogu_xaqan '
    'mughal_ekber afshar_sahrux_sah afshar_ibrahim_sah_efsar uyghur_alp_qutluq uyghur_idiqut_baurchuk uyghur_baoyi_xaqan karakhanid_tamgac_bugra_xan karakhanid_yusif_qedir_xan karakhanid_eli_arslan_xan karakhanid_i_ibrahim_tamgac karakhanid_mahmud_bugra karakhanid_bilge_kul_qedir_xan khwarazm_ilarslan mamluk_qutuz mamluk_qaytbay mamluk_secereddurr '
    'bulgar_asparux bulgar_omurtag macedon_perdikka macedon_i_demetri_poliorket mughal_babur mughal_sah_cahan mughal_cehangir mughal_humayun mughal_behadur_sah mughal_ferruxsiyer maratha_sambhaji maratha_madhavrao_i maratha_i_sahu '
    'europeanhuns_rua europeanhuns_ernek europeanhuns_uldin europeanhuns_oktar europeanhuns_ellak europeanhuns_dengizik europeanhuns_karaton greathuns_panu greathuns_kiyuk_laosan greathuns_uculyu greathuns_juncen ottoman_qanuni_sultan_suleyman ottoman_iv_murad ottoman_ii_beyazid ottoman_ii_selim ottoman_iii_mehmed ottoman_yildirim_beyazid').split())


# a man standing on a wide patch of sand
SAND = ('france19Standard_catapult',)
STEEL = ('france15Standard_militia', 'france15Standard_spearman', 'france15Standard_warrior', 'france19Standard_archer', 'polandHusarStandard_archer')


def flatten(path, folder):
    """A studio with a strong gradient or a bright spot behind the man: divide it out, so the cut-out meets one even colour"""
    im = np.asarray(Image.open(path).convert('RGB')).astype(np.float64)
    h, w, _ = im.shape
    y, x = np.mgrid[0:h, 0:w] / h * 2 - 1
    basis = np.stack([x ** i * y ** j for i in range(7) for j in range(7 - i)], -1)
    # the backdrop is smooth: no edges near, pale and a little blue
    blur = cv2.GaussianBlur(im, (0, 0), 2)
    edge = np.abs(cv2.Laplacian(blur, cv2.CV_64F)).max(2)
    m = (edge < .8) & (im.min(2) > 165) & (im.max(2) - im.min(2) < 40) & (im[..., 2] > im[..., 0] - 2)
    m = cv2.erode(m.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0
    for _ in range(4):
        ys, xs = np.where(m)
        pick = np.random.default_rng(0).choice(len(ys), min(40000, len(ys)), replace=False)
        k = np.linalg.lstsq(basis[ys[pick], xs[pick]], im[ys[pick], xs[pick]], rcond=None)[0]
        bg = basis @ k
        m &= np.abs(im - bg).max(2) < 9
    # outside of what was measured the surface must not run away
    bg = np.clip(bg, im[m].min(0), im[m].max(0))
    out = np.clip(im * (np.array([195, 206, 214]) / bg), 0, 255).astype(np.uint8)
    path = Path(folder) / f'{path.stem}.png'
    Image.fromarray(out).save(path)
    return path


def clear_ground(path, img):
    """What the cut-out leaves of the studio floor and the shadow: the backdrop's own hue, only lighter or darker"""
    im = np.asarray(Image.open(path).convert('RGB')).astype(np.float32)
    a = np.asarray(img).copy()
    ratio = im / np.median(im[:40].reshape(-1, 3), 0)
    spread, light = ratio.max(2) - ratio.min(2), ratio.mean(2)
    m = (spread < .06) & (light > .55) & (light < 1.25)
    m[:int(len(m) * .66)] = False
    # sand under the feet
    floor = (spread < .16) & (light > .7) & (np.arange(len(m))[:, None] > len(m) * .9)
    if path.stem in SAND:
        floor |= (spread < .3) & (light > .62) & (im[..., 0] > im[..., 2]) & (np.arange(len(m))[:, None] > len(m) * .82)
    m |= floor
    m = cv2.morphologyEx((m & (a[..., 3] > 0)).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    clear = cv2.dilate((a[..., 3] == 0).astype(np.uint8), np.ones((7, 7), np.uint8)) > 0
    keep = np.zeros(n, bool)
    for c in range(1, n):
        keep[c] = st[c, cv2.CC_STAT_AREA] > 120 and (st[c, cv2.CC_STAT_AREA] > 900 or clear[lab == c].any())
    gone = cv2.dilate(keep[lab].astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    a[..., 3] = np.where(gone & ((spread < .1) | floor), 0, a[..., 3])
    n, lab, st, _ = cv2.connectedComponentsWithStats((a[..., 3] > 0).astype(np.uint8))
    small = np.zeros(n, bool)
    small[1:] = st[1:, cv2.CC_STAT_AREA] < 700
    a[..., 3] = np.where(small[lab], 0, a[..., 3])
    return Image.fromarray(a, 'RGBA')


def clear_holes(path, img):
    """The studio still seen through closed gaps (between pole and flag, spokes, bow and arm): flat patches of its own colour"""
    im = np.asarray(Image.open(path).convert('RGB')).astype(np.int16)
    a = np.asarray(img).copy()
    dist = np.abs(im - np.array([195, 206, 214])).max(2)
    n, lab, st, _ = cv2.connectedComponentsWithStats(((dist < 22) & (a[..., 3] > 0)).astype(np.uint8), connectivity=4)
    gone = np.zeros(dist.shape, bool)
    for c in range(1, n):
        if st[c, cv2.CC_STAT_AREA] >= 60:
            m = lab == c
            r, _, b = im[m].mean(0)
            # polished steel can be as pale as the studio: on armoured men only the gap at the flag is opened
            if path.stem in STEEL and st[c, cv2.CC_STAT_HEIGHT] < 3 * st[c, cv2.CC_STAT_WIDTH]:
                continue
            if dist[m].mean() < 11.5 and b - r > 6 and im[m].std(0).max() < 8.5:
                gone |= m
    for _ in range(3):
        gone |= (cv2.dilate(gone.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0) & (dist < 45)
    a[..., 3] = np.where(gone, 0, a[..., 3])
    return Image.fromarray(a, 'RGBA')


def pole_right(alpha):
    """x just right of the standing pole: the thin band (12-40 px) that runs down below the flag"""
    h, w = alpha.shape
    ys = np.where(alpha.any(1))[0]
    lo, hi = ys[0] + int((ys[-1] - ys[0]) * .50), ys[0] + int((ys[-1] - ys[0]) * .88)
    share = alpha[lo:hi].mean(0)
    x = w - 1
    while x > 0 and share[x] < .85:
        x -= 1
    return x + 1


def cloth(alpha, x0):
    """The flag: the biggest piece right of the pole, as (left, right, tops, bottoms)"""
    a = alpha.copy()
    a[:, :x0 + 1] = False
    n, lab, st, _ = cv2.connectedComponentsWithStats(a.astype(np.uint8), connectivity=4)
    m = (lab == 1 + np.argmax(st[1:, cv2.CC_STAT_AREA])).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8)) > 0
    xs = np.where(m.sum(0) > 6)[0]
    l, r = int(xs[0]), int(xs[-1])
    top = [int(np.where(m[:, x])[0][0]) if m[:, x].any() else 0 for x in range(l, r + 1)]
    bot = [int(np.where(m[:, x])[0][-1]) if m[:, x].any() else 0 for x in range(l, r + 1)]
    return l, r, top, bot


def masthead_cloth(alpha):
    """A ship's flag: right of the highest point of the picture, down to the first row where nothing is left of it"""
    y0 = int(np.where(alpha.any(1))[0][0])
    row = np.where(alpha[y0 + 2])[0]
    x0 = int(row[0])
    while alpha[y0 + 2, x0]:
        x0 += 1
    a = alpha.copy()
    a[:, :x0 + 1] = False
    n = a[:, x0 + 1:x0 + 12].sum(1)
    first = y0 + int(np.where(n[y0:] > 7)[0][0])
    last = first
    while n[last + 1] > 3:
        last += 1
    a[:first] = False
    a[last + 14:] = False
    return cloth(a, x0)


def coat(img, x0):
    """The strong blue coat of a shared set, left of the pole"""
    a = np.asarray(img).astype(np.float32)
    hsv = cv2.cvtColor((a[..., :3] / 255).astype(np.float32), cv2.COLOR_RGB2HSV)
    hue, sat, val = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    m = ((hue > 195) & (hue < 240) & (sat > .38) & (a[..., 3] > 100)).astype(np.uint8)
    m[:, max(0, x0 - 6):] = 0
    n, lab, st, _ = cv2.connectedComponentsWithStats(m)
    keep = np.zeros(n, bool)
    keep[1:] = st[1:, cv2.CC_STAT_AREA] > 12
    w = cv2.GaussianBlur(keep[lab].astype(np.float32), (3, 3), 0)
    if keep.sum() == 0:
        return None
    ref = np.percentile(val[keep[lab]], 90)
    out = np.zeros(a.shape, np.uint8)
    out[..., :3] = np.clip(val / ref, 0, 1)[..., None] * 255
    out[..., 3] = np.clip(w, 0, 1) * 255
    return Image.fromarray(out, 'RGBA')


def write(data):
    lines = [f'{json.dumps(k)}:{json.dumps(v, ensure_ascii=False, separators=(",", ":"))}' for k, v in data.items()]
    DATA.write_text('{\n' + ',\n'.join(lines) + '\n}\n')


def one(job):
    path, tint, folder = job
    path = flatten(path, folder)
    img = king.cutout(path)
    # a drawn sword is as grey as the floor, so men on foot are left as the first cut made them
    if path.stem in MOUNTED or path.stem.split('_')[1] in ('rider', 'horseArcher', 'catapult', 'boat', 'ship', 'bigShip') or path.stem in ('persia_archer', 'persia_spearman'):
        img = clear_ground(path, img)
    img = clear_holes(path, img)
    img = king.fit(img, SIZE)
    alpha = np.asarray(img)[..., 3] > 110
    # on these the man or the machine hides the lower pole, so its flag is found from the top like a ship's
    if path.stem.split('_')[1] in ('boat', 'ship', 'bigShip') or path.stem in ('greatHunsLegendary_catapult', 'europeanHunsLegendary_catapult', 'ottomanRare_catapult',
                                                                                 'ottomanLateRare_catapult', 'ottomanLateStandard_catapult', 'safavidEpic_catapult', 'safavidRare_catapult', 'safavidStandard_catapult', 'gokturkRare_catapult', 'spain18Standard_catapult',
                'georgiaLateRare_catapult', 'georgiaLateStandard_catapult', 'chinaQinLegendary_catapult', 'chinaHanEpic_catapult',
                'zuluEpic_catapult'):
        x0 = 0
        l, r, top, bot = masthead_cloth(alpha)
    else:
        x0 = pole_right(alpha)
        l, r, top, bot = cloth(alpha, x0)
    name = path.stem
    img.save(OUT / f'{name}.webp', 'WEBP', lossless=True, quality=100, method=6)
    if tint:
        t = coat(img, x0)
        if t is not None:
            t.save(OUT / f'{name}.tint.webp', 'WEBP', lossless=True, quality=100, method=6)
    return name, {'x': l, 'top': top, 'bottom': bot}


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    data = json.loads(DATA.read_text())
    shared = {k.split('.')[0] for k in data['coats']}
    tmp = tempfile.mkdtemp()
    jobs = [(p, p.stem.split('_')[0] in shared, tmp) for p in sorted(Path(sys.argv[1]).iterdir()) if p.suffix in ('.webp', '.png')]
    with Pool(2) as pool:
        for name, c in pool.map(one, jobs):
            data['cloth'][name] = c
            if not (25 < len(c['top']) < 130):
                print('look at the flag of', name, len(c['top']))
    data['cloth'] = dict(sorted(data['cloth'].items()))
    write(data)
    print(len(jobs), 'pictures')
