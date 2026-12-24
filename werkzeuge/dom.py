"""Augsburger Dom: Baukörper aus dem amtlichen 3D-Modell (LoD2, Bayerische Vermessungsverwaltung, CC BY 4.0), dazu Türme, Portale,
Pfeiler und Fenster von Hand nach freien Fotos. wahrzeichen.py schreibt daraus dom.glb.
Gerechnet wird in Achskoordinaten: x entlang des Langhauses nach Osten, y nach Norden, z über dem Domfuß, alles in Metern.
Auszug aus der amtlichen Kachel neu schreiben: python dom.py ../daten/lod2/640_5358.gml"""
import json, math, os, re, sys
import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon
from shapely.geometry.polygon import orient
from geo import *

ACHSE, URSPRUNG, FUSS = math.radians(18.43), (-147.0, 408.5), 1.5  # Richtung des Firsts, Schnitt mit dem Westquerhaus, Höhe des Domfußes
AUSZUG = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'daten', 'dom.json')
TEILE = {'DEBY_LOD2_2565388': 'dom', 'DEBY_LOD2_2567345': 'sakristei', 'DEBY_LOD2_2567369': 'anbau'}
# Backstein im Westen, weißer Putz im Osten. stein.gdshader erkennt Backstein (auch TUFF), Ziegel, Kupfer und Glas am Farbton.
BACKSTEIN, TUFF, WEISS, GRAU, SAND, CREME = '#C09D84', '#CDAE94', '#F3EEE3', '#CFC8B8', '#CDBF9E', '#EADFC6'
ROTDACH, LANGDACH, KUPFER, GLAS, GOLD, DUNKEL, HOLZ, EISEN = '#D0532E', '#8F5F4E', '#74B59C', '#2F3F52', '#E2A52C', '#2B2724', '#4A3226', '#56616B'
VERWITTERT, SOCKEL = '#A99C86', '#C2B7A3'


# ---------------------------------------------------------------- amtliche Flächen
def auszug(gml):
    """Dom, Sakristei und Anbau aus der Kachel lesen und in Achskoordinaten ablegen"""
    e0, n0, dreh = 640566.823, 5359049.318, ((0.99798338, 0.02471939), (-0.02478216, 0.99981858))  # wie Lod2Import.to_local
    aus = {}
    for t in open(gml, encoding='utf8').read().split('<cityObjectMember>')[1:]:
        name = TEILE.get(re.search(r'gml:id="([^"]+)"', t)[1])
        if not name:
            continue
        aus[name] = []
        for art, inhalt in re.findall(r'<bldg:(RoofSurface|WallSurface)[ >](.*?)</bldg:\1>', t, re.S):
            for poly in re.findall(r'<gml:Polygon.*?</gml:Polygon>', inhalt, re.S):
                ringe = []
                for ring in re.findall(r'<gml:posList[^>]*>([^<]*)<', poly):
                    q = np.array(ring.split(), float).reshape(-1, 3)[:-1] - (e0, n0, 486.5 + FUSS)
                    q[:, :2] = q[:, :2] @ np.array(dreh).T - URSPRUNG
                    c, s = math.cos(ACHSE), math.sin(ACHSE)
                    q[:, :2] = q[:, :2] @ np.array(((c, -s), (s, c)))
                    ringe.append(q.round(2).tolist())
                aus[name].append([art[0], ringe])
    assert set(aus) == set(TEILE.values()), 'In dieser Kachel fehlt ein Teil des Doms'
    json.dump(aus, open(AUSZUG, 'w'), separators=(',', ':'))
    print({k: len(v) for k, v in aus.items()}, 'Flächen')


def amtlich(m, art, ringe, farbe):
    """Ebenes Vieleck mit Löchern in Dreiecke zerlegen"""
    p = [np.array(r, float) for r in ringe]
    a = p[0]
    n = np.cross(a, np.roll(a, -1, 0)).sum(0)
    if np.linalg.norm(n) < 1e-6:
        return
    n /= np.linalg.norm(n)
    e = np.cross((0, 0, 1.) if abs(n[2]) < .9 else (0, 1., 0), n)
    e /= np.linalg.norm(e)
    ebene = np.stack([e, np.cross(n, e)], 1)
    flach = [r @ ebene for r in p]
    f = Polygon(flach[0], flach[1:])
    alle, dazu = np.concatenate(flach), np.concatenate(p)
    for t in shapely.constrained_delaunay_triangles(f if f.is_valid else f.buffer(0)).geoms:
        ecken = np.array(orient(t).exterior.coords)[:3]
        m.flaeche([dazu[((alle - q) ** 2).sum(1).argmin()] for q in ecken], farbe)


WAENDE = []  # Normale, Abstand vom Nullpunkt, Ausdehnung entlang der Wand und in der Höhe


def wand_merken(ringe):
    p = np.array(ringe[0], float)
    n = np.cross(p, np.roll(p, -1, 0)).sum(0)[:2]
    if np.linalg.norm(n) > .5:
        n /= np.linalg.norm(n)
        a = p[:, 1] * n[0] - p[:, 0] * n[1]
        WAENDE.append((n, (p[:, :2] @ n).mean(), a.min(), a.max(), p[:, 2].min(), p[:, 2].max()))


def baukoerper(m):
    teile = json.load(open(AUSZUG))
    for art, ringe in teile['dom'] + teile['sakristei'] + teile['anbau']:
        if art == 'W':
            wand_merken(ringe)
    for art, ringe in teile['dom']:
        p = np.array(ringe[0], float)
        x, y, z = p.mean(0)
        oben = p[:, 2].max()
        if oben > 40.3 and abs(y) > 6:
            continue  # beide Türme entstehen von Hand, der südliche ist im amtlichen Modell acht Meter zu hoch
        if art == 'W' and p[:, 2].min() > 1 and oben < 21.2 and max(UMGANG.distance(Point(q[:2])) for q in p) < .4:
            continue  # die Außenwand des Chorumgangs auch
        if art == 'W' and (55.95 < x < 64.5 and abs(y + 23.7) < .1 or 57.9 < x < 65.5 and abs(y - 23.9) < .2):
            continue  # und die Wände vor beiden Portalen
        if y < -20.9 and (-7.4 < x < -5.2 or 6.2 < x < 8.45):
            continue  # die Pfeiler am Querhaus sind in Wahrheit gestuft
        kapelle = 11 < x < 26 and y > 19.7
        if art == 'R':
            laterne = kapelle and math.hypot(x - 18.7, y - 25.9) < 2.2 and oben > 19
            nord = 8 < x < 24 and 7 < y < 19.6
            farbe = KUPFER if laterne else LANGDACH if abs(y) < 7.6 and 1 < x < 56.6 and z > 21 or nord else ROTDACH
            farbe = GRAU if oben < 2.5 else farbe
            ringe = [dach_stutzen(ringe[0])] + ringe[1:]
        else:
            farbe = CREME if kapelle else BACKSTEIN if x < 55.95 else WEISS
        amtlich(m, art, ringe, farbe)
    tafel(m, an(48.75, 19.4, 90), -2.25, 2.35, 0, 14.4, 0, BACKSTEIN)  # letztes Stück Seitenschiff, hängt amtlich am Nordturm
    for name, wand, dach in (('sakristei', WEISS, ROTDACH), ('anbau', BACKSTEIN, LANGDACH)):
        for art, ringe in teile[name]:
            if art == 'W':  # beide Häuser stehen amtlich höher als der Dom, im Spiel zieht city.gd nur Punkte bei z = 0 in den Boden
                tief = min(q[2] for q in ringe[0])
                ringe = [[(q[0], q[1], 0. if q[2] < tief + .05 and tief < 3 else q[2]) for q in r] for r in ringe]
            amtlich(m, art, ringe, dach if art == 'R' else wand)


# ---------------------------------------------------------------- Formen in der Wandebene, a = waagerecht, z = Höhe
def an(x, y, richtung):
    """Rahmen an einer Wand: Nullpunkt bei (x, y), schaut nach richtung (Grad, 0 = Osten, 90 = Norden)"""
    w = math.radians(richtung)
    return Rahmen((x, y), (-math.sin(w), math.cos(w)))


def an_wand(x, y, richtung, z):
    """Wie an(), aber genau in der Ebene der äußersten amtlichen Wand, die dort in der Höhe z steht. Sonst flimmern Fenster oder schweben."""
    w, bester = math.radians(richtung), None
    for n, d, a0, a1, z0, z1 in WAENDE:
        vor = d - n[0] * x - n[1] * y
        if n[0] * math.cos(w) + n[1] * math.sin(w) > .97 and a0 < n[0] * y - n[1] * x < a1 and z0 < z < z1 and abs(vor) < .8 and (not bester or vor > bester[0]):
            bester = vor, n
    assert bester, f'keine Wand bei {x}, {y}'
    vor, n = bester
    return an(x + n[0] * vor, y + n[1] * vor, math.degrees(math.atan2(n[1], n[0])))


def spitz(b, z0, zk, z1, n=7):
    """Umriss eines Spitzbogens [(a, z)], gegen den Uhrzeigersinn ab unten links. zk = Kämpfer, z1 = Spitze"""
    r, h = b / 2, z1 - zk
    c = (h * h - r * r) / (2 * r)
    w = math.atan2(h, c)
    rechts = [((r + c) * math.cos(w * i / n) - c, zk + (r + c) * math.sin(w * i / n)) for i in range(n + 1)]
    return [(-r, z0), (r, z0)] + rechts + [(-a, z) for a, z in rechts[-2::-1]]


def stich(b, z0, zk, z1, n=8):
    """Umriss mit flachem Bogen"""
    h = z1 - zk
    r = (b * b / 4 + h * h) / (2 * h)
    w = math.asin(b / 2 / r)
    return [(-b / 2, z0), (b / 2, z0)] + [(r * math.sin(w - 2 * w * i / n), z1 - r + r * math.cos(w - 2 * w * i / n)) for i in range(n + 1)]


def blatt(m, R, umriss, n, farbe, a=0.):
    """Konvexer Umriss als Fläche"""
    m.flaeche([R.p(a + x, n, z) for x, z in umriss], farbe)


def band(m, R, punkte, breite, n, farbe, zu=False):
    """Schmaler Streifen entlang [(a, z), …]"""
    p = np.array(punkte, float)
    d = np.roll(p, -1, 0) - np.roll(p, 1, 0) if zu else np.gradient(p, axis=0)
    q = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None] * breite / 2
    for i in range(len(p) - (not zu)):
        k = (i + 1) % len(p)
        m.flaeche([R.p(x, n, z) for x, z in (p[i] - q[i], p[k] - q[k], p[k] + q[k], p[i] + q[i])], farbe)


def ring(a, z, r, k=14):
    return [(a + r * math.cos(2 * math.pi * i / k), z + r * math.sin(2 * math.pi * i / k)) for i in range(k)]


def koerper(m, R, umriss, n0, n1, farbe, seiten=None):
    """Konvexer Umriss, von der Tiefe n0 bis n1 nach vorn gezogen; seiten: Farbe der schrägen Kanten"""
    blatt(m, R, umriss, n1, farbe)
    m.flaeche([R.p(x, n0, z) for x, z in umriss][::-1], farbe)
    for (a, z), (b, y) in zip(umriss, umriss[1:] + umriss[:1]):
        m.flaeche([R.p(a, n0, z), R.p(b, n0, y), R.p(b, n1, y), R.p(a, n1, z)], seiten if seiten and abs(a - b) > .02 and abs(z - y) > .02 else farbe)


def lochwand(m, R, aussen, loch, n, farbe):
    for t in shapely.constrained_delaunay_triangles(Polygon(aussen, [loch])).geoms:
        blatt(m, R, list(orient(t).exterior.coords)[:3], n, farbe)


def laibung(m, R, a, na, b, nb, farbe):
    """Fläche zwischen zwei gleich langen Umrissen, sichtbar von der Mitte der Öffnung aus"""
    for i in range(len(a)):
        k = (i + 1) % len(a)
        m.flaeche([R.p(a[i][0], na, a[i][1]), R.p(a[k][0], na, a[k][1]), R.p(b[k][0], nb, b[k][1]), R.p(b[i][0], nb, b[i][1])], farbe)


def trichter(m, R, b, z0, zk, z1, tief, stufen, farbe):
    """Portal, das nach innen in Stufen enger wird. Liefert Breite, Kämpfer, Spitze und Tiefe der Rückwand."""
    a, n, schritt = spitz(b, z0, zk, z1, 9), 0., tief / stufen
    for i in range(stufen):
        laibung(m, R, a, n, a, n - schritt, farbe)
        n -= schritt
        if i < stufen - 1:
            b, zk, z1 = b - .46, zk - .02, z1 - .30
            c = spitz(b, z0, zk, z1, 9)
            laibung(m, R, a, n, c, n, farbe)
            a = c
    return b, zk, z1, n


def masswerk(m, R, b, z0, z1, bahnen=3, rand=.30, farbe=GRAU, zk=None, n=0., glas=GLAS, eisen=True):
    """Gotisches Fenster: Gewände, Glas, Stäbe, Spitzbögen je Bahn, darüber Kreise"""
    zk = zk or z1 - b * .95
    blatt(m, R, spitz(b + 2 * rand, z0 - rand * .5, zk, z1 + rand * 1.4), n + .04, farbe)
    blatt(m, R, spitz(b, z0, zk, z1), n + .08, glas)
    w, steg = b / bahnen, .10 + .012 * b
    if eisen:
        for i in range(1, int((zk - z0) / 1.1) + 1):
            tafel(m, R, -b / 2, b / 2, z0 + 1.1 * i - .03, z0 + 1.1 * i + .03, n + .10, EISEN)
    for i in range(1, bahnen):
        tafel(m, R, i * w - b / 2 - steg / 2, i * w - b / 2 + steg / 2, z0, zk, n + .13, farbe)
    for i in range(bahnen):
        c = (i + .5) * w - b / 2
        band(m, R, [(c + a, z) for a, z in spitz(w, 0, zk - .15 * w, zk + .85 * w, 4)[2:]], steg, n + .13, farbe)
    h = z1 - zk
    if bahnen >= 4:  # zwei große Kreise nebeneinander, einer darüber
        for a, z, r in ((-.21 * b, zk + .36 * h, .155 * b), (.21 * b, zk + .36 * h, .155 * b), (0, zk + .68 * h, .125 * b)):
            band(m, R, ring(a, z, r), steg, n + .13, farbe, True)
            for k in range(4):
                x, y = math.cos(k * math.pi / 2 + .785), math.sin(k * math.pi / 2 + .785)
                band(m, R, [(a + r * x, z + r * y), (a + r * .42 * x, z + r * .42 * y)], steg, n + .12, farbe)
    elif b > 1.5:
        band(m, R, ring(0, zk + .56 * h, .20 * b, 12), steg, n + .13, farbe, True)


def schlitz(m, R, a, z0, z1, b, farbe=None):
    """Kleine dunkle Öffnung mit Rundbogen"""
    if farbe:
        bogen(m, R, a, b + .36, z0 - .12, z1 + .2, .04, farbe, 6)
    bogen(m, R, a, b, z0, z1, .08, DUNKEL, 6)


def fries(m, R, a0, a1, z, breit, farbe, n=.06, steg=.11, spitze=False):
    """Reihe kleiner Bögen unter einem Gesims"""
    k = max(1, round((a1 - a0) / breit))
    w = (a1 - a0) / k
    for i in range(k):
        c = a0 + (i + .5) * w
        band(m, R, [(c + a, y) for a, y in spitz(w, 0, z, z + w * (.80 if spitze else .5), 2 if spitze else 3)[2:]], steg, n, farbe)


def giebelchen(m, R, b, t, z0, farbe=WEISS, h=2.5):
    """Dreizackiger Aufsatz auf einem Strebepfeiler: in der Mitte ein steiler Giebel, daneben zwei kleine"""
    for a, w, hoch, vor in ((-b * .36, b * .30, h * .52, 0.), (b * .36, b * .30, h * .52, 0.), (0, b * .46, h, .06)):
        koerper(m, R, [(a - w / 2, z0), (a + w / 2, z0), (a + w / 2, z0 + hoch * .50), (a, z0 + hoch), (a - w / 2, z0 + hoch * .50)], -t, vor, farbe, '#C0694B')


def pfeiler(m, R, b, t, z1, farbe=WEISS, kappe=1.6, dach=GRAU):
    """Strebepfeiler, oben nach hinten abgeschrägt"""
    quader(m, R, -b / 2, b / 2, -.3, t, 0, z1, farbe, deckel=False)
    p = R.p
    m.flaeche([p(-b / 2, t, z1), p(b / 2, t, z1), p(b / 2, -.1, z1 + kappe), p(-b / 2, -.1, z1 + kappe)], dach)
    for s in (1, -1):
        d = [p(s * b / 2, t, z1), p(s * b / 2, -.1, z1), p(s * b / 2, -.1, z1 + kappe)]
        m.flaeche(d if s > 0 else d[::-1], farbe)


def leiste(m, R, a0, a1, z, h=.22, t=.16, farbe=SAND):
    quader(m, R, a0, a1, 0, t, z, z + h, farbe, boden=True)


# ---------------------------------------------------------------- Türme
def turm(m, x0, x1, y0, y1, uhrseite):
    """Einer der beiden romanischen Türme: Tuff und Backstein, vier Giebel, darüber der Spitzhelm aus Kupfer"""
    traufe, giebel, spitze = 40.5, 47.2, 61.4
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    seiten = [(-90, cx, y0, x1 - x0), (0, x1, cy, y1 - y0), (90, cx, y1, x1 - x0), (180, x0, cy, y1 - y0)]
    for w, x, y, b in seiten:
        R, h = an(x, y, w), b / 2
        tafel(m, R, -h, h, 0, traufe, 0, TUFF)
        tafel(m, R, -h, h, 33.1, 36.0, .02, BACKSTEIN)
        schlitz(m, R, -.2, 22.4, 23.5, .35)
        for a in (-.92, .92):
            schlitz(m, R, a, 26.3, 28.2, .95, BACKSTEIN)
        leiste(m, R, -h, h, 29.1, .18, .10, TUFF)
        tafel(m, R, -.75, .75, 29.7, 31.9, .03, BACKSTEIN)
        for a in (-1.3, 1.3):
            schlitz(m, R, a, 29.7, 32.0, 1.05, BACKSTEIN)
        fries(m, R, -2.6, 2.6, 32.3, .74, SAND)
        band(m, R, [(-2.6, 29.4), (-2.6, 32.3)], .14, .06, SAND)
        band(m, R, [(2.6, 29.4), (2.6, 32.3)], .14, .06, SAND)
        leiste(m, R, -h, h, 32.95, .16, .10, TUFF)
        if w == uhrseite:
            uhr(m, R, 0, 34.45, 1.28, .06, '#26362F')
        for a in (-1.18, 0, 1.18):  # Schallarkaden
            schlitz(m, R, a, 36.1, 38.3, 1.06, BACKSTEIN)
        for a in (-.59, .59):
            quader(m, R, a - .09, a + .09, .02, .20, 36.1, 37.5, '#E9E2D0')
            quader(m, R, a - .17, a + .17, .0, .26, 37.5, 37.78, '#E9E2D0', boden=True)
        for z in (38.75, 39.6):
            fries(m, R, -h + .1, h - .1, z, .66, SAND, steg=.09)
        leiste(m, R, -h, h, 40.2, .3, .16, SAND)
        # Giebel mit Zwillingsfenstern und steigendem Bogenfries
        blatt(m, R, [(-h, traufe), (h, traufe), (0, giebel)], .02, TUFF)
        for a in (-.42, .42):
            schlitz(m, R, a, 41.9, 43.3, .62)
        schlitz(m, R, 0, 44.3, 45.2, .42)
        leiste(m, R, -h + .5, h - .5, 41.1, .14, .08, SAND)
        for s in (1, -1):
            band(m, R, [(s * (h - .55) * (1 - t), traufe + .1 + (giebel - traufe - .75) * t) for t in (0, .5, 1)][::s], .20, .07, SAND)
        # Helm: je Seite zwei Flächen, die sich an der Giebelspitze treffen
        o, vor = (cx, cy, spitze), .28
        g = R.p(0, vor, giebel + .15)
        for s in (1, -1):
            e = R.p(s * (h + .22), vor - .06, traufe - .15)
            f = [e, o, g] if s > 0 else [e, g, o]
            m.flaeche(f, KUPFER)
        for s in (1, -1):  # Ortgang des Giebels, von unten sichtbar
            e, k = R.p(s * (h + .22), vor - .06, traufe - .15), R.p(s * h, 0, traufe - .15)
            f = [e, g, R.p(0, 0, giebel + .02), k]
            m.flaeche(f if s > 0 else f[::-1], '#4C8A76')
        q = R.p(0, vor, 0)
        drehkoerper(m, q[0], q[1], [(.10, giebel), (.07, giebel + .7), (.17, giebel + .85), (0, giebel + 1.15)], 5, '#35564A')
        q = R.p(h + .2, vor, 0)
        quader(m, an(q[0], q[1], w + 45), -.07, .07, -.2, .85, traufe - .22, traufe - .08, '#4C8A76', boden=True)
    drehkoerper(m, cx, cy, [(.32, spitze - 1.6), (.09, spitze + 2.2)], 8, '#35424A')
    kugel(m, cx, cy, spitze + 2.6, .52, GOLD, 10, 6)
    R = an(cx, cy, uhrseite)
    quader(m, R, -.06, .06, -.06, .06, spitze + 3.0, spitze + 5.9, GOLD)
    quader(m, R, -.62, .62, -.05, .05, spitze + 4.7, spitze + 4.84, GOLD, boden=True)


# ---------------------------------------------------------------- Ostchor
def bogenlinie():
    """Außenwand des Chorumgangs von der Südseite um den Chor herum zur Nordseite"""
    return LineString([(80.0, -19.1), (84.6, -19.1), (88.5, -18.1), (91.4, -16.8), (93.8, -14.9), (97.1, -11.1), (101., -4.6), (100.9, 5.9), (98.2, 11.5), (96.1, 12.9), (94.2, 15.9), (89.7, 18.1), (87.8, 18.6), (80.6, 18.6)])


UMGANG = bogenlinie()
ECKEN = [UMGANG.interpolate(i / 16, normalized=True).coords[0] for i in range(17)]  # gleichmäßig verteilt, dort stehen die Pfeiler


def dach_stutzen(ring):
    """Dachflächen über dem Umgang so beschneiden, dass sie an der Außenwand zwischen den Pfeilern enden"""
    p = np.array(ring, float)
    if p[:, 0].max() < 80.5 or not 19 < p[:, 2].min() < 21.5:
        return ring
    e = np.linalg.lstsq(np.c_[p[:, :2], np.ones(len(p))], p[:, 2], rcond=None)[0]  # Ebene des Daches
    seiten = [shapely.box(0, -60, 81.4, -19), shapely.box(0, -19.1, 82, 18.6), shapely.box(0, 18.5, 81.4, 60)]
    f = Polygon(p[:, :2]).buffer(0).intersection(shapely.union_all([*seiten, Polygon(ECKEN).buffer(.02, join_style='mitre')]))
    return [(x, y, e[0] * x + e[1] * y + e[2]) for x, y in orient(f).exterior.coords[:-1]] if f.geom_type == 'Polygon' else ring


def umgang(m):
    """Kapellenkranz: sehr hohe Fenster zwischen Strebepfeilern, jeder zweite Pfeiler mit Giebelaufsatz"""
    p = [np.array(e) for e in ECKEN]
    n = len(p) - 1
    for a, b in zip(p, p[1:]):
        R, l = Rahmen((a + b) / 2, b - a), np.linalg.norm(b - a) / 2
        tafel(m, R, -l, l, 0, 20.05, 0, WEISS)
        quader(m, R, -l - .1, l + .1, -.9, .32, 19.7, 20.08, WEISS, boden=True)
        for s in (-.62, .62):
            tafel(m, R, s * l - .13, s * l + .13, 18.6, 19.3, .03, DUNKEL)
        leiste(m, R, -l, l, 5.75, .28, .22, GRAU)
        masswerk(m, R, 2.0, 6.3, 17.9, 3, .22)
    for i in range(n + 1):
        d = p[min(i + 1, n)] - p[max(i - 1, 0)]
        w = math.degrees(math.atan2(-d[0], d[1]))
        R = an(*p[i], w)
        if i % 2 == 0 and 0 < i < n:
            pfeiler(m, R, 1.30, 1.75, 19.6, kappe=.4)
            giebelchen(m, an(*R.p(0, 1.60, 0)[:2], w), 1.30, 1.6, 19.6, h=3.0)
            tafel(m, R, -.45, .45, 7.6, 12.6, 1.78, VERWITTERT)  # verwitterte Baldachine mit Figuren
            koerper(m, R, [(-.26, 8.6), (.26, 8.6), (.20, 10.6), (0, 11.2), (-.20, 10.6)], 1.75, 2.0, VERWITTERT)
        elif 0 < i < n:
            pfeiler(m, R, .80, 1.25, 16.6, kappe=2.0)
            koerper(m, R, [(-.34, 11.0), (.34, 11.0), (.34, 15.2), (0, 16.4), (-.34, 15.2)], 1.2, 1.36, VERWITTERT)


def hochchor(m):
    for s in (-1, 1):
        mitte = 75 if s < 0 else 84.2  # im Norden reicht das Dach der Seitenräume bis an die Traufe, frei steht nur das letzte Joch
        R = an_wand(mitte, s * 6.9, s * 90, 31)
        f = -s  # auf der Nordseite läuft a nach Westen
        for x in ((62.5, 68.5, 74.5, 80.5, 85.6) if s < 0 else (84.2,)):
            masswerk(m, an_wand(x, s * 6.9, s * 90, 29), 1.3, 27.5, 30.4, 2, .16, eisen=False)
        a, b = sorted((f * ((58.2 if s < 0 else 80.3) - mitte), f * (88.2 - mitte)))
        fries(m, R, a, b, 31.1, .62, '#8FA3BD', spitze=True)
    for x0, y0, x1, y1 in ((88.3, -6.9, 95.5, -3.2), (95.5, -3.2, 95.5, 3.5), (95.3, 3.5, 88.0, 6.9)):
        d = np.array((x1 - x0, y1 - y0))
        R, l = an_wand((x0 + x1) / 2, (y0 + y1) / 2, math.degrees(math.atan2(-d[0], d[1])), 30), np.linalg.norm(d) / 2
        fries(m, R, -l + .2, l - .2, 31.1, .62, '#8FA3BD', spitze=True)
        if x0 == x1:
            masswerk(m, R, 4.9, 21.2, 30.5, 4, .30, zk=25.9)
        else:
            masswerk(m, R, 1.7, 26.9, 30.3, 2, .18, eisen=False)
    for x, y, w in ((95.5, -3.2, -32), (95.4, 3.5, 32), (88.3, -6.9, -77), (88.0, 6.9, 77)):
        R = an(x, y, w)
        pfeiler(m, R, 1.05, 1.5, 28.2, kappe=2.4, dach=ROTDACH)
    masswerk(m, an_wand(56.25, -8.6, 180, 24.5), .95, 23.2, 25.8, 1, .12, SAND, eisen=False)


def chorsued(m):
    """Südseite des Chors mit dem Südportal"""
    for x in (69.0, 75.25):
        R = an_wand(x, -21.2, -90, 11)
        masswerk(m, R, 2.7, 6.3, 15.4, 3, .34)
        blatt(m, R, stich(3.3, 16.9, 18.7, 19.65), .04, GRAU)
        blatt(m, R, stich(2.8, 17.1, 18.6, 19.4), .08, GLAS)
        for a in (-.47, .47):
            tafel(m, R, a - .06, a + .06, 17.1, 19.2, .12, GRAU)
        leiste(m, R, -2.05, 2.05, 5.75, .28, .22, GRAU)
    for x in (57.05, 65.75, 72.1, 78.4):
        giebelchen(m, an(x, -23.66, -90), 1.9, 2.2, 19.9, h=3.0)
    quader(m, an(57.0, -23.72, -90), -1.0, 1.0, -3.4, 0, 0, 20.0, WEISS)
    R = an(61.5, -23.75, -90)
    quader(m, R, -3.6, -2.8, -.6, .02, 16.6, 20.2, WEISS)
    quader(m, R, 2.85, 3.15, -.6, .02, 16.6, 19.95, WEISS)
    # Vorhalle: Bogen, dahinter die beiden Türen, darüber Figurenfries, Kupferdach und Brüstung
    b, z0, zk, z1 = 6.3, 2.3, 9.2, 13.2
    lochwand(m, R, [(-4.4, 0), (4.4, 0), (4.4, 16.6), (-4.4, 16.6)], spitz(b, z0, zk, z1, 9), 0, WEISS)
    band(m, R, spitz(b + .35, z0, zk, z1 + .25, 9)[1:] + [(-(b + .35) / 2, z0)], .40, .10, VERWITTERT)
    bt, zt, zs, n = trichter(m, R, b, z0, zk, z1, 2.3, 5, '#B9A88C')
    blatt(m, R, spitz(bt, z0, zt, zs, 9), n, '#A8977C')
    portaltueren(m, R, bt, z0, 8.2, zt, zs, n)
    for a in (-3.95, 3.95):  # Nischen mit Figuren
        for z in (4.2, 9.6):
            koerper(m, R, [(-.42 + a, z), (.42 + a, z), (.42 + a, z + 2.7), (a, z + 3.6), (-.42 + a, z + 2.7)], 0, .12, '#B9A88C')
            koerper(m, R, [(a - .22, z + .5), (a + .22, z + .5), (a + .16, z + 2.0), (a, z + 2.4), (a - .16, z + 2.0)], .1, .32, VERWITTERT)
    tafel(m, R, -4.45, 4.45, 13.75, 16.6, .10, '#D9CFBA')
    fries(m, R, -4.4, 4.4, 15.6, .72, VERWITTERT, .16, .12, True)
    for i in range(11):
        a = (i - 5) * .78
        koerper(m, R, [(a - .17, 14.0), (a + .17, 14.0), (a + .13, 15.0), (a, 15.45), (a - .13, 15.0)], .1, .34, '#8E826C')
    quader(m, R, -5.4, 5.4, -2.6, .42, 16.55, 16.78, KUPFER, boden=True)
    for i in range(10):
        a = -3.15 + .7 * i
        quader(m, R, a - .13, a + .13, -.35, -.12, 16.78, 17.65, WEISS)
    quader(m, R, -3.4, 3.4, -.42, -.06, 17.65, 17.9, WEISS, boden=True)
    for x in (59.7, 63.2):
        F = an_wand(x, -21.2, -90, 18)
        blatt(m, F, stich(2.5, 17.0, 18.6, 19.5), .04, GRAU)
        blatt(m, F, stich(2.1, 17.1, 18.5, 19.3), .08, GLAS)
        tafel(m, F, -.06, .06, 17.1, 19.2, .12, GRAU)
    for i in range(5):
        quader(m, R, -4.9 - .1 * i, 4.9 + .1 * i, -.2, .45 + .42 * i, 0, 2.3 - .22 * i, '#C9C2B2')


def portaltueren(m, R, b, z0, zt, zk, z1, n):
    """Rückwand eines Portals: zwei dunkle Türen, Mittelpfeiler, darüber das Bogenfeld mit Figurenreihen"""
    w = (b - .5) / 2
    for s in (1, -1):
        c = s * (w / 2 + .20)
        tafel(m, R, c - w / 2, c + w / 2, z0, zt, n + .04, HOLZ)
        for a in (-w / 4, w / 4):
            tafel(m, R, c + a - .03, c + a + .03, z0, zt, n + .07, '#33221A')
    quader(m, R, -.20, .20, n, n + .35, z0, zt, '#C9BCA2')
    koerper(m, R, [(-.17, z0 + 2.2), (.17, z0 + 2.2), (.13, z0 + 3.6), (0, z0 + 4.0), (-.13, z0 + 3.6)], n + .3, n + .6, VERWITTERT)
    halb = lambda z: b / 2 * math.sqrt(max(0., 1 - max(0., (z - zk) / (z1 - zk)) ** 1.5)) - .25
    for z in np.arange(zt + .15, z1 - 1.1, 1.15):
        h = halb(z + .9)
        if h < .4:
            break
        quader(m, R, -h, h, n, n + .16, z, z + .14, '#C9BCA2', boden=True)
        k = max(2, int(2 * h / .42))
        for i in range(k):
            a = -h + (i + .5) * 2 * h / k
            koerper(m, R, [(a - .13, z + .14), (a + .13, z + .14), (a + .10, z + .70), (a, z + .90), (a - .10, z + .70)], n, n + .14, '#C9BCA2')


def chornord(m):
    """Nordseite des Chors mit dem Nordportal"""
    for x in (68.9, 76.05):
        R = an_wand(x, 22.0, 90, 15)
        blatt(m, R, spitz(4.0, 11.2, 14.7, 18.6), .03, GRAU)
        masswerk(m, R, 2.5, 11.8, 17.6, 3, .34, n=.03)
        for a in (-2.7, 2.7):
            tafel(m, R, a - .16, a + .16, 19.1, 20.1, .04, DUNKEL)
        A = an_wand(x - (.5 if x < 70 else .1), 23.8, 90, 6)
        blatt(m, A, stich(3.5, 5.3, 7.4, 8.6), .05, GRAU)
        blatt(m, A, stich(2.9, 5.55, 7.3, 8.3), .10, GLAS)
        for a in (-.48, .48):
            tafel(m, A, a - .07, a + .07, 5.55, 8.15, .14, GRAU)
        fries(m, A, -2.9, 2.9, 8.72, .55, GRAU, .07, .08)
        leiste(m, A, -2.95, 2.95, 4.9, .24, .20, GRAU)
        for a in (-2.4, -.8, .8, 2.4):
            tafel(m, A, a - .10, a + .10, 1.2, 4.9, .06, GRAU)
    for x, b, z, h in ((66.0, 1.35, 20.6, 2.6), (72.45, 1.7, 22.4, 3.2), (79.6, 1.7, 20.6, 2.6), (57.5, 1.35, 20.6, 2.6)):
        R = an(x, 24.35, 90)
        quader(m, R, -b / 2, b / 2, -2.6, 0, 0, z, WEISS)
        giebelchen(m, R, b, 1.6, z, h=h)
        for z0, z1 in ((5.2, 9.6), (10.6, 18.6)):
            for a in (-b * .3, b * .3):
                tafel(m, R, a - .07, a + .07, z0, z1, .05, GRAU)
            fries(m, R, -b * .42, b * .42, z1, b * .42, GRAU, .05, .10, True)
    R = an(72.45, 24.35, 90)
    bogen(m, R, 0, .95, 20.4, 22.3, .04, '#B98C4E')
    R = an(61.75, 23.95, 90)
    b, z0, zk, z1 = 5.2, 2.1, 7.6, 12.4
    lochwand(m, R, [(-3.7, 0), (3.7, 0), (3.7, 13.4), (-3.7, 13.4)], spitz(b, z0, zk, z1, 9), 0, WEISS)
    band(m, R, spitz(b + .4, z0, zk, z1 + .35, 9)[1:] + [(-(b + .4) / 2, z0)], .46, .14, GRAU)
    for i in range(1, 7):  # Krabben auf dem Bogen
        for s in (1, -1):
            a, z = spitz(b + 1.0, z0, zk, z1 + .75, 7)[2 + i]
            koerper(m, R, [(s * a - .17, z - .17), (s * a + .17, z - .17), (s * a + .17, z + .17), (s * a - .17, z + .17)], .05, .30, GRAU)
    bt, zt, zs, n = trichter(m, R, b, z0, zk, z1, 1.75, 4, '#C3BAA8')
    blatt(m, R, spitz(bt, z0, zt, zs, 9), n, '#B4AA97')
    portaltueren(m, R, bt, z0, 7.6, zt, zs, n)
    # Schauwand darüber: fünf Bahnen mit Figuren unter einem weit vorspringenden Bogendach
    breit, unten, k, oben = 6.5, 13.4, 18.3, 21.55
    runde = spitz(breit, unten, k, oben, 10)
    laibung(m, R, runde, 0, runde, -1.5, WEISS)
    blatt(m, R, runde, -1.5, '#E4DDCD')
    lochwand(m, R, [(-3.7, 13.4 - .001)] + [(3.7, 13.4 - .001), (3.7, 18.3)] + spitz(7.4, 0, 18.3, 22.0, 10)[3:-1] + [(-3.7, 18.3)], [(a, max(z, 13.41)) for a, z in runde], 0, WEISS)
    for i in range(5):
        a = (i - 2) * 1.22
        hoch = 20.0 - .55 * abs(i - 2)
        blatt(m, R, spitz(1.02, 13.9, hoch - .9, hoch), -1.44, '#B7AE9C', a)
        band(m, R, [(a + x, z) for x, z in spitz(1.10, 13.9, hoch - .9, hoch + .08, 4)[1:]] + [(a - .55, 13.9)], .13, -1.38, '#D8D0BF')
        koerper(m, R, [(a - .22, 15.4), (a + .22, 15.4), (a + .17, 16.9), (a, 17.35), (a - .17, 16.9)], -1.44, -1.1, '#C9C0AE')
        koerper(m, R, [(a - .28, 14.95), (a + .28, 14.95), (a + .28, 15.4), (a - .28, 15.4)], -1.44, -1.0, '#C9C0AE')
    aussen, innen = spitz(7.5, 0, 18.3, 22.05, 10)[2:], spitz(6.5, 0, 18.3, 21.55, 10)[2:]
    for i in range(len(aussen) - 1):  # Bleidach
        (a, z), (c, y), (e, x), (g, w) = aussen[i], aussen[i + 1], innen[i], innen[i + 1]
        m.flaeche([R.p(a, .55, z), R.p(a, -2.2, z), R.p(c, -2.2, y), R.p(c, .55, y)], '#8D9DAB')
        m.flaeche([R.p(e, .55, x), R.p(a, .55, z), R.p(c, .55, y), R.p(g, .55, w)], '#E9E3D6')
        m.flaeche([R.p(e, 0, x), R.p(e, .55, x), R.p(g, .55, w), R.p(g, 0, w)], WEISS)
    for u in ([(-1.3, 21.75), (1.3, 21.75), (.42, 23.0), (-.42, 23.0)], [(-.42, 23.0), (.42, 23.0), (.10, 24.9), (-.10, 24.9)]):
        koerper(m, R, u, -.4, .5, WEISS, '#8D9DAB')
    q = R.p(0, .05, 0)
    drehkoerper(m, q[0], q[1], [(.13, 24.8), (.10, 25.6), (.42, 25.85), (.10, 26.2), (.24, 26.4), (0, 26.8)], 6, GRAU)
    for i in range(2):
        quader(m, R, -3.6 - .2 * i, 3.6 + .2 * i, -.2, .55 + .45 * i, 0, 2.1 - .2 * i, '#C9C2B2')


# ---------------------------------------------------------------- Langhaus, Westquerhaus und Westchor
def langhaus(m):
    mitten = [10.4, 15.9, 21.2, 26.55, 31.9, 37.3]
    for i, x in enumerate(mitten):
        R = an_wand(x, -21.3, -90, 9)
        l = 2.05
        if i != 2:
            quader(m, R, -l, l, -.1, .14, 0, 3.0, SOCKEL)
        leiste(m, R, -l, l, 12.35, .30, .22, SAND)
        if i == 2:
            continue
        leiste(m, R, -l, l, 5.95, .24, .16, SAND)
        masswerk(m, R, 2.7 if i == 0 else 2.2, 6.5, 11.7, 3, .22, SAND)
    masswerk(m, an_wand(41.35, -21.25, -90, 9), 1.3, 6.5, 11.4, 2, .18, SAND)
    # Südportal des Langhauses: Vorbau zwischen zwei Pfeilern mit Pultdach
    R = an(21.2, -23.0, -90)
    lochwand(m, R, [(-2.1, 0), (2.1, 0), (2.1, 11.6), (-2.1, 11.6)], spitz(3.2, 2.35, 6.5, 9.6, 9), 0, BACKSTEIN)
    band(m, R, spitz(3.4, 2.35, 6.5, 9.75, 9)[1:] + [(-1.7, 2.35)], .28, .06, SAND)
    b, zk, z1, n = trichter(m, R, 3.2, 2.35, 6.5, 9.6, 1.5, 3, SAND)
    blatt(m, R, spitz(b, 2.35, zk, z1, 9), n, '#B9A88C')
    tafel(m, R, -b / 2 + .1, b / 2 - .1, 2.35, 6.1, n + .04, HOLZ)
    tafel(m, R, -.04, .04, 2.35, 6.1, n + .07, '#33221A')
    fries(m, R, -1.2, 1.2, 6.6, .8, '#E1D7BF', n + .10, .12, True)
    p = R.p
    m.flaeche([p(-2.3, .35, 11.5), p(2.3, .35, 11.5), p(2.3, -1.8, 13.1), p(-2.3, -1.8, 13.1)], ROTDACH)
    # Treppengiebel über den Pfeilern, dazwischen die Kehlen der Sägezahndächer
    for x, z in ((13.2, 17.4), (18.55, 17.4), (23.9, 17.4), (29.2, 17.4), (34.55, 17.4), (39.95, 17.4), (45.4, 17.4)):
        for y, w in ((-21.30, -90),):
            R = an(x, y, w)
            for a, h, b in ((0, 1.25, .62), (-.78, .55, .5), (.78, .55, .5), (-1.42, -.35, .5), (1.42, -.35, .5)):
                quader(m, R, a - b / 2, a + b / 2, -.45, .10, z - 2.4, z + h, BACKSTEIN)
                quader(m, R, a - b / 2 - .08, a + b / 2 + .08, -.52, .17, z + h, z + h + .16, ROTDACH, boden=True)
            schlitz(m, R, 0, z - 1.0, z + .2, .34)
    for s in (-1, 1):  # Obergaden
        for i in range(8) if s < 0 else range(3, 8):  # im Norden steht vorn die Marienkapelle davor
            R = an_wand(10.55 + 5.35 * i, s * 6.95, s * 90, 19.5)
            blatt(m, R, stich(1.9, 18.5, 20.2, 20.9), .03, SAND)
            blatt(m, R, stich(1.5, 18.6, 20.1, 20.7), .07, GLAS)
            tafel(m, R, -.05, .05, 18.6, 20.6, .10, SAND)


def westteil(m):
    R = an_wand(.5, -20.6, -90, 12)  # Südgiebel des Querhauses mit dem großen Fenster
    masswerk(m, R, 5.3, 7.1, 18.8, 6, .42, SAND, zk=13.9)
    band(m, R, spitz(7.4, 0, 14.0, 20.6, 10)[2:], .42, .05, '#A97F66')
    leiste(m, R, -5.7, 5.7, 6.35, .26, .18, GRAU)
    for s in (1, -1):
        quader(m, R, *sorted((s * 1.05, s * 5.7)), -.1, .16, 0, 3.0, SOCKEL)
    tafel(m, R, -1.05, 1.05, 0, 5.3, .06, SAND)
    blatt(m, R, stich(1.4, 2.2, 4.6, 4.95), .10, '#7A4E2C')
    tafel(m, R, -.03, .03, 2.2, 4.9, .13, '#53331C')
    for a in (-2.2, 2.2):
        schlitz(m, R, a, 22.8, 24.2, .55, SAND)
    band(m, R, [(0, 24.6), (0, 28.6)], .24, .05, '#9E745C')
    band(m, R, [(-1.15, 27.2), (1.15, 27.2)], .22, .06, '#9E745C')
    band(m, R, [(-.8, 28.0), (.8, 28.0)], .20, .06, '#9E745C')
    for a, b, z in ((-3.4, -2.0, 21.0), (-2.0, 2.2, 21.5), (2.2, 3.3, 21.0)):
        leiste(m, R, a, b, z, .15, .10, '#8E6F5C')
    for a in (-2.0, 2.2):
        quader(m, R, a - .07, a + .07, 0, .10, 21.0, 21.65, '#8E6F5C')
    for x in (-6.3, 7.25):  # Pfeiler in drei Stufen, die oberen beiden mit Ziegeln gedeckt
        P = an(x, -20.7, -90)
        quader(m, P, -1.0, 1.0, -.6, .13, 0, 23.3, BACKSTEIN)
        for t, z, kappe, dach in ((2.25, 11.2, .45, GRAU), (1.62, 16.6, .95, ROTDACH), (.98, 21.9, 1.2, ROTDACH)):
            pfeiler(m, P, 1.96, t, z, BACKSTEIN, kappe, dach)
            quader(m, P, -1.06, 1.06, t - .15, t + .12, z - .10, z + .04, dach, boden=True)
        quader(m, P, -1.05, 1.05, 0, 2.42, 0, 3.0, SOCKEL)
        leiste(m, P, -1.06, 1.06, 6.35, .26, 2.36, GRAU)
    for x, y, w, b in ((-14.45, -.1, 180, 1.9), (-12.85, -4.29, -135, 1.8), (-12.95, 4.58, 141, 1.8)):  # Westchor
        masswerk(m, an_wand(x, y, w, 14), b, 8.6, 19.6, 3, .22, SAND)
    for y in (-9.35, -12.4, -15.45, -18.75):
        masswerk(m, an_wand(-12.35, y, 180, 7), 1.3, 4.2, 9.0, 2, .16, SAND)
    masswerk(m, an_wand(-9.4, -20.75, -90, 9), 1.7, 6.2, 12.4, 2, .2, SAND)
    masswerk(m, an_wand(-7.1, 13., 180, 18), 2.2, 15.4, 20.2, 3, .2, SAND)
    masswerk(m, an_wand(-7.1, -14., 180, 20.5), 2.0, 19.3, 21.6, 2, .15, SAND, eisen=False)
    for w, x, y in ((90, 21.6, 32.8), (90, 15.55, 32.8), (0, 25.45, 28.9)):  # Marienkapelle
        R = an_wand(x, y, w, 8)
        bogen(m, R, 0, 1.9, 4.2, 9.6, .05, '#F6F0E0')
        bogen(m, R, 0, 1.5, 4.4, 9.3, .10, GLAS)
        tafel(m, R, -.05, .05, 4.4, 9.1, .14, '#F6F0E0')


def sakristei(m):
    """Weißes Haus vor dem Südturm"""
    def fenster(x, y, w, z0, z1, b, rund=False):
        R = an_wand(x, y, w, z0)
        if rund:
            bogen(m, R, 0, b + .34, z0 - .14, z1 + .16, .04, GRAU)
            bogen(m, R, 0, b, z0, z1, .08, GLAS)
        else:
            tafel(m, R, -b / 2 - .14, b / 2 + .14, z0 - .14, z1 + .14, .04, GRAU)
            tafel(m, R, -b / 2, b / 2, z0, z1, .08, GLAS)
        for a in (-b / 4, b / 4):
            tafel(m, R, a - .025, a + .025, z0, z1 - (.2 if rund else 0), .11, EISEN)
        tafel(m, R, -b / 2, b / 2, (z0 + z1) / 2 - .03, (z0 + z1) / 2 + .03, .11, EISEN)
    for x in (44.4, 47.6, 50.2, 52.6, 54.8):
        fenster(x, -29.86, -90, 6.2, 7.5, .95)
    for x in (49.0, 52.8, 54.7):
        fenster(x, -29.86, -90, 3.4, 5.0, .85, True)
    for y in (-28.4, -26.3):
        fenster(56.05, y, 0, 6.2, 7.5, .95)
        fenster(56.05, y, 0, 3.2, 4.8, .85, True)
    R = an_wand(46.2, -29.9, -90, 3)
    blatt(m, R, stich(1.3, 1.7, 3.9, 4.2), .06, GRAU)
    blatt(m, R, stich(1.05, 1.7, 3.75, 4.0), .10, HOLZ)
    quader(m, R, -1.0, 1.0, 0, .85, 4.45, 4.57, '#4F5A5E', boden=True)


# ---------------------------------------------------------------- alles zusammen
def dom():
    m = Netz()
    baukoerper(m)
    turm(m, 50.3, 58.6, -20.3, -12.7, -90)
    turm(m, 50.9, 57.9, 14.1, 20.8, 90)
    umgang(m)
    hochchor(m)
    chorsued(m)
    chornord(m)
    langhaus(m)
    westteil(m)
    sakristei(m)
    c, s = math.cos(ACHSE), math.sin(ACHSE)  # aus Achskoordinaten nach Osten und Norden drehen
    m.v = [(URSPRUNG[0] + x * c - y * s, z, -(URSPRUNG[1] + x * s + y * c)) for x, z, y in ((x, z, -t) for x, z, t in m.v)]
    m.n = [(x * c - y * s, z, -(x * s + y * c)) for x, z, y in ((x, z, -t) for x, z, t in m.n)]
    return {'Dom': {'Stein': m}}


if __name__ == '__main__':
    auszug(sys.argv[1])
