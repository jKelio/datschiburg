"""Texturen der Menschen: Haut, Kleidung und Haare aus den freien Daten von MakeHuman (CC0).
python figurbilder.py <MPFB data> <Pakete> [../assets/figur]   im Ordner werkzeuge, danach --import. Nötig sind numpy und pillow, gut 2 min.

Heraus kommen farbe.webp und relief.jpg mit je SPALTEN × ZEILEN Blättern, die Godot als Texture2DArray einliest. Ihre Nummern
schreibt figuren.py in COLOR.a, gelesen werden sie in figur.gdshaderinc.
  farbe.rgb   Bild geteilt durch seine mittlere Farbe, mal STUFE: Hautton, Haar- und Kleiderfarbe kommen aus dem Spiel
  farbe.a     Haut: Brauen und Haaransatz, im Auge die Iris. Haare und Wimpern: Deckung
  relief.rg   Normale (OpenGL), relief.b  Verschattung in Falten und Nähten
Von der Haut kommt nur mit, was neben der Kleidung zu sehen ist: Kopf, Hals, Arme und Hände (STUECKE)."""
import os
import sys
from concurrent.futures import ProcessPoolExecutor
os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')  # die Blätter rechnen schon nebeneinander
import numpy as np

SPALTEN, ZEILEN, FELD, STUFE = 4, 11, 1024, .25
GLATT = 255  # Nummer für alles ohne eigenes Blatt
# Mensch: Haut, Brauen und ihre Stärke
HAEUTE = {
    'spieler': ('young_caucasian_male2', 'eyebrow012', 1.4), 'frau1': ('young_caucasian_female', 'eyebrow001', 1.2), 'frau2': ('young_asian_female', 'eyebrow003', 1.2),
    'frau3': ('middleage_caucasian_female', 'eyebrow009', 1.1), 'frau4': ('old_caucasian_female', 'eyebrow001', .9), 'frau5': ('young_african_female', 'eyebrow003', 1.3),
    'mann1': ('young_caucasian_male', 'eyebrow008', 1.2), 'mann2': ('middleage_caucasian_male', 'eyebrow009', 1.5), 'mann3': ('old_caucasian_male', 'eyebrow012', 1.2),
    'mann4': ('old_caucasian_male', 'eyebrow009', 1.1), 'mann5': ('middleage_african_male', 'eyebrow008', 1.4)}
# Ausschnitte der Hauttextur (u, v, Breite, Höhe) und wo sie auf dem Blatt liegen (Bildpunkte x, y von oben links, Breite, Höhe)
STUECKE = {
    'kopf': ((.635, .143, .365, .681), (0, 0, 548, 1024)), 'haende': ((.355, .006, .414, .197), (553, 0, 466, 222)), 'hals': ((.200, .792, .361, .188), (553, 226, 370, 193)),
    'arm_r': ((.003, .727, .221, .172), (553, 423, 190, 148)), 'arm_l': ((.537, .727, .221, .172), (747, 423, 190, 148)), 'hoehlen': ((.006, .541, .151, .098), (553, 575, 155, 100)),
    'mund': ((.752, .006, .178, .136), (712, 575, 109, 84))}
AUGE, WIMPERN = (860, 575, 160, 160), (553, 740, 256, 256)  # Bild eines Auges und die Wimpern
# Kleidung: Stück aus den Paketen, dazu je Insel des Netzes, was von seinem Bild bleibt: farbe, grau (nur hell und dunkel) oder glatt.
# Dahinter Kontrast und Stärke des eigenen Reliefs. falten = (Stück, Insel, Stärke), von dem die Falten kommen, wenn das eigene Relief keine hat
KLEIDER = {
    'male_casualsuit02': dict(inseln={0: ('farbe', .85, 1.), 886: ('glatt', 0, 0)}, falten=[(886, 'male_casualsuit03', 0, .8)]),
    'male_casualsuit03': dict(inseln={0: ('glatt', 0, 1.)}),
    'male_casualsuit05': dict(inseln={236: ('grau', .8, 1.), 0: ('grau', .8, 1.), 1545: ('glatt', 0, 1.)}),
    'male_casualsuit06': dict(inseln={0: ('glatt', 0, 1.)}),
    'female_casualsuit01': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit06', 0, .8)]),
    'female_elegantsuit01': dict(inseln={395: ('glatt', 0, 1.)}),
    'namuhekam_male_polo_shirt': dict(inseln={0: ('glatt', 0, 0), 64: ('glatt', 0, 0), 867: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit06', 0, .9), (64, 'male_casualsuit06', 0, .9), (867, 'male_casualsuit06', 0, .9)]),
    'toigo_fisherman_sweater': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit03', 0, .7)]),
    'toigo_male_suit_3': dict(inseln={1831: ('grau', .5, 1.), 1065: ('glatt', 0, .5), 390: ('grau', .8, 1.), 6268: ('grau', .5, 1.)}, falten=[(1831, 'male_casualsuit03', 0, .55), (6268, 'male_casualsuit02', 0, .7)]),
    'toigo_female_suit_2': dict(inseln={1831: ('grau', .5, 1.), 1065: ('glatt', 0, .5)}, falten=[(1831, 'male_casualsuit03', 0, .5)]),
    'toigo_basic_tucked_t-shirt': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit06', 0, .8)]),
    'toigo_shift_dress': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit06', 0, .45)]),
    'toigo_wool_pants': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit02', 0, .85)]),
    'toigo_harem_pants': dict(inseln={0: ('glatt', 0, 0)}, falten=[(0, 'male_casualsuit02', 0, .8)]),
    'toigo_female_suit': dict(inseln={3549: ('grau', .5, 1.)}),
    'toigo_long_full_skirt': dict(inseln={0: ('farbe', .6, 0)}),
    'toigo_tiered_skirt': dict(inseln={0: ('grau', .3, 0)}),
    'shoes02': dict(inseln={0: ('grau', .7, 0), 4: ('grau', .7, 0)}, tief=.0012), 'shoes01': dict(inseln={0: ('grau', .8, 1.), 717: ('grau', .8, 1.)}),
    'toigo_ankle_boots_female': dict(inseln={0: ('grau', .8, 1.), 1042: ('grau', .8, 1.)}), 'fedora01': dict(inseln={0: ('grau', .3, 1.)}, tief=.0006)}
GLEICH = {'toigo_ankle_boots_male': 'toigo_ankle_boots_female'}  # dasselbe Netz, dasselbe Blatt
HAARE = {'short01': .75, 'short02': .8, 'short03': .75, 'short04': .75, 'bob01': .6, 'bob02': .8, 'ponytail01': .75, 'braid01': .45,
         'long01': .7, 'toigo_blunt_bob_with_bangs': .8}  # Frisuren und wie viel vom Kontrast bleibt, manche Bilder haben gemalten Glanz
GLEICH['toigo_curled_under_bob'] = 'toigo_blunt_bob_with_bangs'
BLAETTER = list(HAEUTE) + list(KLEIDER) + list(HAARE)


def blatt(name):
    """Nummer des Blatts zu einem Menschen, Kleidungsstück oder einer Frisur"""
    name = GLEICH.get(name, name)
    return BLAETTER.index(name) if name in BLAETTER else GLATT


def hautlage(t):
    """UV der Hauttextur auf dem Blatt, t = (Flächen, 3, 2), v zeigt nach oben. Was nicht zu den Ausschnitten gehört, zeigt auf ein Stück Wange"""
    m = t.mean(1)
    out = np.empty_like(t)
    out[:] = _wo(np.array((.80, .40)), *STUECKE['kopf'])
    for quelle, ziel in STUECKE.values():
        w = (m[:, 0] > quelle[0]) & (m[:, 0] < quelle[0] + quelle[2]) & (m[:, 1] > quelle[1]) & (m[:, 1] < quelle[1] + quelle[3])
        out[w] = _wo(t[w], quelle, ziel)
    return out


def _wo(p, quelle, ziel):
    q = (p - np.array(quelle[:2])) / np.array(quelle[2:])
    return np.stack([(ziel[0] + q[..., 0] * ziel[2]) / FELD, 1 - (ziel[1] + (1 - q[..., 1]) * ziel[3]) / FELD], -1)


def feldlage(p, feld):
    """Punkte (0 bis 1, v nach oben) in ein Feld (x, y, Breite, Höhe) des Blatts legen"""
    return _wo(np.asarray(p, float), (0, 0, 1, 1), feld)


# ---------------------------------------------------------------- Rechnen mit Bildern
def linear(c):
    return np.where(c <= .04045, c / 12.92, ((np.maximum(c, 0) + .055) / 1.055) ** 2.4).astype(np.float32)


def kodiert(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-7) ** (1 / 2.4) - .055).astype(np.float32)


def grau(c):
    return c @ np.array((.2126, .7152, .0722), np.float32)


def unscharf(a, weite):
    """Gaußfilter mit gespiegelten Rändern"""
    r = int(weite * 3) + 1
    k = np.exp(-.5 * (np.arange(-r, r + 1) / weite) ** 2).astype(np.float32)
    k /= k.sum()
    for achse in 0, 1:
        b = np.pad(a, [(r, r) if i == achse else (0, 0) for i in range(a.ndim)], mode='reflect' if a.shape[achse] > r else 'edge')
        s = np.concatenate([np.zeros_like(b.take([0], achse)), b], achse)
        if weite > 3:  # breite Filter aus drei Mittelungen
            for _ in range(3):
                n = (int(weite) if weite > 12 else round((4 * weite ** 2 + 1) ** .5)) | 1
                c = np.cumsum(np.pad(a, [(n // 2 + 1, n // 2) if i == achse else (0, 0) for i in range(a.ndim)], mode='edge'), achse, dtype=np.float64)
                a = ((c.take(range(n, c.shape[achse]), achse) - c.take(range(0, c.shape[achse] - n), achse)) / n).astype(np.float32)
            continue
        aus = np.zeros_like(a)
        for i, g in enumerate(k):
            aus += g * b.take(range(i, i + a.shape[achse]), achse)
        a = aus
    return a


def umkreis(da, weit):
    return unscharf(da.astype(np.float32), weit / 2) > .02


def fuellen(a, da):
    """Farben über den Rand der Maske hinaus fortsetzen, sonst ziehen kleine Bildstufen den Hintergrund herein"""
    a = a if a.ndim == 3 else a[..., None]
    w = da.astype(np.float32)[..., None]
    aus, rest = a * w, 1 - w
    for weite in 1.5, 4, 11, 40:
        g = unscharf(w, weite)
        n = np.clip(g * 12, 0, 1) * rest
        aus += unscharf(a * w, weite) / np.maximum(g, 1e-4) * n
        rest = rest - n
    return aus + a[da].mean(0) * rest


def aus_hoehe(h, meter):
    """Normale aus einer Höhe in Metern, meter = Größe eines Bildpunkts"""
    gy, gx = np.gradient(h)
    n = np.stack([-gx / meter, gy / meter, np.ones_like(h)], -1)  # v zeigt nach oben, die Zeilen zählen nach unten
    return (n / np.linalg.norm(n, axis=-1, keepdims=True)).astype(np.float32)


def raster(t, w, kante):
    """Dreiecke t (F, 3, 2) in UV mit den Werten w (F, 3, K) ausmalen. Liefert Bild und Maske"""
    bild, da = np.zeros((kante, kante, w.shape[2]), np.float32), np.zeros((kante, kante), bool)
    p = np.stack([t[..., 0] * kante, (1 - t[..., 1]) * kante], -1)
    for (a, b, c), x in zip(p, w):
        n = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(n) < 1e-9:
            continue
        x0, y0 = np.maximum(np.floor(np.minimum(np.minimum(a, b), c) - .5).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c) + .5).astype(int), kante)
        if x1 <= x0 or y1 <= y0:
            continue
        gx, gy = np.arange(x0, x1) + .5, (np.arange(y0, y1) + .5)[:, None]
        v = ((gx - a[0]) * (c[1] - a[1]) - (gy - a[1]) * (c[0] - a[0])) / n
        u = ((b[0] - a[0]) * (gy - a[1]) - (b[1] - a[1]) * (gx - a[0])) / n
        g = np.stack([1 - v - u, v, u], -1)
        innen = g.min(-1) > -.02
        if innen.any():
            bild[y0:y1, x0:x1][innen] = g[innen] @ x
            da[y0:y1, x0:x1] |= innen
    return bild, da


def einheit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def inseln(n, f):
    """Nummer der zusammenhängenden Insel für jeden Punkt, wie in figuren.py"""
    k = np.arange(n)
    while True:
        m = k.copy()
        for a, b in ((0, 1), (1, 2), (2, 0)):
            np.minimum.at(m, f[:, a], k[f[:, b]])
            np.minimum.at(m, f[:, b], k[f[:, a]])
        m = m[m]
        if (m == k).all():
            return k
        k = m


# ---------------------------------------------------------------- Bilder der Pakete
class Schrank:
    def __init__(s, ordner, pakete):
        import makehuman
        from PIL import Image
        s.mh, s.Image, s.pakete = makehuman, Image, pakete
        s.d = makehuman.Daten(ordner, pakete)
        s.eich = s.d.koerper(.5, .5)
        s.eich[:, 1] -= s.eich[:makehuman.HAUT, 1].min()
        s.flaechen = {}

    def bild(s, pfad, kante=FELD, modus='RGBA'):
        return np.asarray(s.Image.open(pfad).convert(modus).resize((kante, kante), s.Image.LANCZOS), np.float32) / 255

    def textur(s, stueck, art, kante=FELD):
        """Bild eines Stücks laut seiner .mhmat (diffuse, normalmap, aomap, bump) oder None"""
        pfad = s.d.stuecke[stueck]
        zeilen = lambda p: [z.split() for z in open(p, encoding='utf-8', errors='replace') if z.strip()]
        mat = [z[1] for z in zeilen(pfad) if z[0] == 'material'][0]
        mat = os.path.join(os.path.dirname(pfad), mat)
        for z in zeilen(mat):
            if z[0] == art + 'Texture' and os.path.exists(os.path.join(os.path.dirname(mat), z[1])):
                return s.bild(os.path.join(os.path.dirname(mat), z[1]), kante)

    def flaeche(s, stueck, insel, kante):
        """Je Bildpunkt eines Kleidungsstücks Ort, Normale und die Richtungen von u und v am Eichkörper"""
        if (stueck, insel) not in s.flaechen:
            k = s.d.kleid(stueck)
            p, f, t = s.d.anpassen(k, s.eich), s.mh.dreiecke(k['f']), k['uv'][s.mh.dreiecke(k['fuv'])]
            w = inseln(len(p), f)[f[:, 0]] == insel
            f, t = f[w], t[w]
            e1, e2 = p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]
            n = np.zeros_like(p)
            for i in range(3):
                np.add.at(n, f[:, i], np.cross(e1, e2))
            n = einheit(n)
            a, b = t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]
            det = a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]
            det = np.where(abs(det) < 1e-12, 1e-12, det)[:, None]
            du, dv = einheit((e1 * b[:, 1:] - e2 * a[:, 1:]) / det), einheit((e2 * a[:, :1] - e1 * b[:, :1]) / det)
            x, da = raster(t, np.concatenate([p[f], n[f], np.repeat(du[:, None], 3, 1), np.repeat(dv[:, None], 3, 1)], 2), kante)
            s.flaechen[stueck, insel] = x, da
        return s.flaechen[stueck, insel]

    def normale(s, stueck, kante=FELD):
        r = s.textur(stueck, 'normalmap', kante)
        if r is None:
            return None
        n = r[..., :3] * 2 - 1
        n[r[..., 3] < .5] = (0, 0, 1)
        n[..., 2] = np.maximum(n[..., 2], .2)
        return einheit(n)

    def falten(s, ziel, insel, quelle, quellinsel):
        """Falten eines Kleidungsstücks auf ein anderes übertragen: Jeder Bildpunkt sucht die nächste Stelle des anderen am selben
        Körper und nimmt von dort mit, wie sich der Stoff neigt"""
        KANTE = 512
        q, dq = s.flaeche(quelle, quellinsel, KANTE)
        z, dz = s.flaeche(ziel, insel, KANTE)
        r = s.normale(quelle, KANTE)
        dq = dq & ((np.arange(KANTE) + 2 * np.arange(KANTE)[:, None]) % 4 == 0)
        x = q[dq]
        neigung = (x[:, 6:9] * r[dq][:, :1] + x[:, 9:12] * r[dq][:, 1:2]) / r[dq][:, 2:]
        ort = lambda a: np.concatenate([a[:, :3], einheit(a[:, 3:6]) * .05], 1).astype(np.float32)
        a, b, y = ort(x), ort(z[dz]), z[dz]
        aa, nah, weit = (a * a).sum(1), np.empty(len(b), int), np.empty(len(b), np.float32)
        for i in range(0, len(b), 1500):
            d = aa - 2 * b[i:i + 1500] @ a.T
            nah[i:i + 1500] = d.argmin(1)
            weit[i:i + 1500] = np.sqrt(np.maximum(d.min(1) + (b[i:i + 1500] ** 2).sum(1), 0))
        neigung = neigung[nah] * np.exp(-(weit / .06) ** 2)[:, None]
        n = np.zeros((KANTE, KANTE, 2), np.float32)
        n[dz] = np.stack([(neigung * y[:, 6:9]).sum(1), (neigung * y[:, 9:12]).sum(1)], 1)
        n = unscharf(fuellen(n, dz), 1.6)
        return np.stack([np.asarray(s.Image.fromarray(n[..., i]).resize((FELD, FELD), s.Image.BICUBIC)) for i in (0, 1)], -1), np.asarray(s.Image.fromarray(dz).resize((FELD, FELD)))


# ---------------------------------------------------------------- Blätter
def haut(s, mensch):
    ordner, braue, stark = HAEUTE[mensch]
    ordner = os.path.join(s.pakete, 'makehuman_system_assets', 'inhalt', 'skins', ordner)
    quelle = s.Image.open(os.path.join(ordner, [d for d in os.listdir(ordner) if d.endswith('.png')][0])).convert('RGB')
    B, H = quelle.size
    c = np.ones((FELD, FELD, 3), np.float32) * .5
    for (u, v, b, h), (x, y, w, z) in STUECKE.values():
        c[y:y + z, x:x + w] = np.asarray(quelle.resize((w, z), s.Image.LANCZOS, (u * B, (1 - v - h) * H, (u + b) * B, (1 - v) * H)), np.float32) / 255
    c = linear(c)
    # Gesicht und Schädel nach den Orten am Eichkörper
    f, ft = (s.mh.dreiecke([x[k] for k in s.d.haut]) for x in (s.d.f, s.d.fuv))
    ort, da = raster(hautlage(s.d.uv[ft]), s.eich[f], FELD)
    x, y, z = abs(ort[..., 0]), ort[..., 1], ort[..., 2]
    wange = da & (y > 1.525) & (y < 1.55) & (x > .025) & (x < .045) & (z > .1)
    stirn = da & (y > 1.60) & (y < 1.625) & (x < .035) & (z > .12)
    ton = np.median(np.concatenate([c[wange], c[stirn]]), 0)
    r = c / ton
    r = grau(r)[..., None] * (r / np.maximum(grau(r), 1e-3)[..., None]) ** .55  # die Fotos haben einen Farbstich
    r = np.where(r > 1.2, 1.2 + .8 * np.tanh((r - 1.2) / .8), r)  # helle Handflächen
    # Haaransatz: Was am Schädel dunkler ist als die Stirn, sind Haare. Die Haut darunter bekommt ihre Farbe zurück
    schaedel = da & (y > np.interp(z, (-.08, .0, .06, .12, .16), (1.47, 1.50, 1.585, 1.625, 1.638))) & ~((x > .068) & (y < 1.60) & (z > -.01))
    weich = np.clip(unscharf(schaedel.astype(np.float32), 5) * 2 - .6, 0, 1) * schaedel
    hell = grau(r)
    ansatz = np.clip((1.0 - hell) / (1.0 - np.percentile(hell[schaedel], 4)), 0, 1) * weich
    ansatz = np.clip(ansatz * 1.5, 0, 1)
    glatt = fuellen(r, da & ~schaedel & (y > 1.4))
    r = r * (1 - weich[..., None]) + glatt * weich[..., None]
    # Brauen liegen als Netz vor dem Gesicht, jeder Punkt hängt an drei Punkten der Haut
    k = s.d.kleid(braue)
    uvp = np.zeros((len(s.d.v), 2))
    uvp[f.reshape(-1)] = s.d.uv[ft.reshape(-1)]
    p = np.einsum('ijk,ij->ik', uvp[k['ref']], k['gew'])
    haare = s.textur(braue, 'diffuse', 512)[..., 3]
    lage, db = raster(hautlage(p[s.mh.dreiecke(k['f'])]), k['uv'][s.mh.dreiecke(k['fuv'])], FELD)
    i, j = np.clip(((1 - lage[..., 1]) * 512).astype(int), 0, 511), np.clip((lage[..., 0] * 512).astype(int), 0, 511)
    brauen = unscharf(haare, .8)[i, j] * db * stark
    a = np.maximum(ansatz, np.clip(brauen, 0, .95))
    r = fuellen(r, umkreis(da, 5))  # daneben stehen Reste des großen Bilds
    # Poren und Fältchen aus dem Bild
    hell = np.log(np.maximum(grau(r), .02))
    n = aus_hoehe((hell - unscharf(hell, 7)) * .00035 * da, .00053)
    relief = np.dstack([n[..., :2] * .5 + .5, np.ones((FELD, FELD), np.float32)])
    # Auge von vorn, dahinter in a die Iris, und die Wimpern
    x, y, w, z = AUGE
    q = s.Image.open(os.path.join(s.pakete, 'makehuman_system_assets', 'inhalt', 'eyes', 'materials', 'grey_eye.png')).convert('RGB')
    m, rad = np.array((.7035, .2945)) * q.size[0], .238 * q.size[0]
    auge = linear(np.asarray(q.resize((w, z), s.Image.LANCZOS, (m[0] - rad, m[1] - rad, m[0] + rad, m[1] + rad)), np.float32) / 255)
    gy, gx = np.mgrid[0:z, 0:w]
    ab = np.hypot((gx + .5) / w * 2 - 1, (gy + .5) / z * 2 - 1)
    iris = np.clip((.485 - ab) / .03 + .5, 0, 1)
    weiss = auge / np.median(auge[(ab > .6) & (ab < .85)], 0)
    r[y:y + z, x:x + w] = weiss * (1 - iris[..., None]) + (grau(auge) / grau(auge)[(ab > .25) & (ab < .42)].mean() * iris)[..., None]
    a[y:y + z, x:x + w] = iris
    relief[y:y + z, x:x + w] = (.5, .5, 1)
    x, y, w, z = WIMPERN
    a[y:y + z, x:x + w] = s.textur('eyelashes01' if 'female' in ordner else 'eyelashes02', 'diffuse', w)[..., 3]
    r[y:y + z, x:x + w] = 1
    return np.dstack([kodiert(r * STUFE), a]), relief


def kleid(s, name):
    e = KLEIDER[name]
    k = s.d.kleid(name)
    p, f, t = s.d.anpassen(k, s.eich), s.mh.dreiecke(k['f']), k['uv'][s.mh.dreiecke(k['fuv'])]
    nr = inseln(len(p), f)[f[:, 0]]
    bild, normal, ao = linear(s.textur(name, 'diffuse')[..., :3]), s.normale(name), s.textur(name, 'aomap')
    c, n, schatten, alle = np.ones((FELD, FELD, 3), np.float32), np.zeros((FELD, FELD, 2), np.float32), np.ones((FELD, FELD), np.float32), np.zeros((FELD, FELD), bool)
    for insel, (art, kontrast, tief) in e['inseln'].items():
        w = nr == insel
        _, da = raster(t[w], np.zeros((w.sum(), 3, 1)), FELD)
        alle |= da
        if art != 'glatt':
            r = bild / np.median(bild[da], 0)
            if art == 'grau':
                r = np.repeat(np.minimum(grau(bild)[..., None] / np.median(grau(bild)[da]), 6.), 3, 2)
            c[da] = np.maximum(r[da], .004) ** kontrast
        if normal is not None and tief:
            n[da] = (normal[..., :2] / normal[..., 2:])[da] * tief
        if ao is not None:
            schatten[da] = np.clip(ao[..., 0][da] / max(np.percentile(ao[..., 0][da], 80), .1), .55, 1)
    for insel, quelle, qi, stark in e.get('falten', []):
        x, da = s.falten(name, insel, quelle, qi)
        n[da] += x[da] * stark
    c, n = fuellen(c, alle), fuellen(n, alle)
    if 'tief' in e:  # Relief aus dem Bild, wenn keins dabei ist
        h = np.log(np.maximum(grau(c), .02))
        n += (lambda m: m[..., :2] / m[..., 2:])(aus_hoehe(unscharf(h - unscharf(h, 12), 1.) * e['tief'], .0005))
    # In Falten ist es dunkler: Dort laufen die Neigungen aufeinander zu
    weich = unscharf(n, 3.)
    mulde = np.gradient(weich[..., 0], axis=1) - np.gradient(weich[..., 1], axis=0)
    schatten = fuellen(schatten, alle)[..., 0] * np.clip(1 - 9 * np.maximum(-mulde, 0), .55, 1)
    m = einheit(np.dstack([n, np.ones((FELD, FELD), np.float32)]))
    return np.dstack([kodiert(c * STUFE), np.ones((FELD, FELD), np.float32)]), np.dstack([m[..., :2] * .5 + .5, schatten])


def haar(s, name):
    b = s.textur(name, 'diffuse').copy()
    netze = [s.d.kleid(n) for n in [name] + [n for n, ziel in GLEICH.items() if ziel == name]]
    netz = np.any([raster(t, np.zeros((len(t), 3, 1)), FELD)[1] for t in (k['uv'][s.mh.dreiecke(k['fuv'])] for k in netze)], axis=0)
    b[..., 3] *= umkreis(netz, 8)  # daneben steht zum Teil Schrift
    da = (b[..., 3] > .6) & (unscharf(netz.astype(np.float32), 2) > .9)
    c = linear(b[..., :3])
    g = grau(c)
    r = g / np.median(g[da])
    tief = unscharf(np.where(da, r, 0.), 60) / np.maximum(unscharf(da.astype(np.float32), 60), .02)
    r = np.clip(r / np.clip(tief, .2, 4) ** .85, .12, 3.5) ** HAARE[name]  # gemalten Glanz und Farbverläufe zurücknehmen
    r = fuellen(np.repeat(r[..., None], 3, 2), da)  # die Farbe kommt ganz aus dem Spiel
    h = np.log(np.maximum(grau(r), .05))
    n = aus_hoehe((unscharf(h, .7) - unscharf(h, 6)) * .0006, .0006)
    return np.dstack([kodiert(r * STUFE), b[..., 3]]), np.dstack([n[..., :2] * .5 + .5, np.clip(.75 + .25 * unscharf(grau(r), 1.), .5, 1)])


def _anfang(*ordner):
    global _schrank
    _schrank = Schrank(*ordner)


def _blatt(name):
    acht = lambda a: (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    a, b = (haut if name in HAEUTE else kleid if name in KLEIDER else haar)(_schrank, name)
    return name, acht(a), acht(b)


def main():
    ordner, pakete, *rest = sys.argv[1:]
    ziel = rest[0] if rest else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'figur')
    namen = [n for n in BLAETTER if not rest[1:] or n in rest[1:]]
    assert len(BLAETTER) <= SPALTEN * ZEILEN, len(BLAETTER)
    farbe, relief = np.zeros((ZEILEN * FELD, SPALTEN * FELD, 4), np.uint8), np.zeros((ZEILEN * FELD, SPALTEN * FELD, 3), np.uint8)
    from PIL import Image
    farbe[...], relief[...] = (137, 137, 137, 255), (128, 128, 255)
    if rest[1:]:  # mit Namen: nur diese Blätter ersetzen
        farbe[:], relief[:] = (np.asarray(Image.open(os.path.join(ziel, n)).convert(m)) for n, m in (('farbe.webp', 'RGBA'), ('relief.jpg', 'RGB')))
    with ProcessPoolExecutor(min(max(1, (os.cpu_count() or 4) - 2), len(namen)), initializer=_anfang, initargs=(ordner, pakete)) as werker:
        for name, a, b in werker.map(_blatt, namen):
            i = BLAETTER.index(name)
            y, x = i // SPALTEN * FELD, i % SPALTEN * FELD
            farbe[y:y + FELD, x:x + FELD], relief[y:y + FELD, x:x + FELD] = a, b
    Image.fromarray(farbe, 'RGBA').save(os.path.join(ziel, 'farbe.webp'), quality=90, method=2, alpha_quality=90, exact=True)
    Image.fromarray(relief, 'RGB').save(os.path.join(ziel, 'relief.jpg'), quality=86, subsampling=0)
    for d in 'farbe.webp', 'relief.jpg':
        print(d, os.path.getsize(os.path.join(ziel, d)) // 1024, 'KB')


if __name__ == '__main__':
    main()
