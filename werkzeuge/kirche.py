"""Bauteile für die Kirchen: Fenster, Maßwerk, Pfeiler, Gesimse und Farben. Benutzt von dom.py und ulrich.py."""
import math
import numpy as np
import shapely
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from geo import *

# stein.gdshader erkennt Backstein (auch TUFF), Ziegel, Kupfer und Glas am Farbton
BACKSTEIN, TUFF, WEISS, GRAU, SAND, CREME = '#C09D84', '#CDAE94', '#F3EEE3', '#CFC8B8', '#CDBF9E', '#EADFC6'
ROTDACH, LANGDACH, KUPFER, GLAS, GOLD, DUNKEL, HOLZ, EISEN = '#D0532E', '#8F5F4E', '#74B59C', '#2F3F52', '#E2A52C', '#2B2724', '#4A3226', '#56616B'
VERWITTERT, SOCKEL = '#A99C86', '#C2B7A3'


def an(x, y, richtung):
    """Rahmen an einer Wand: Nullpunkt bei (x, y), schaut nach richtung (Grad, 0 = Osten, 90 = Norden)"""
    w = math.radians(richtung)
    return Rahmen((x, y), (-math.sin(w), math.cos(w)))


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


def lochwand(m, R, aussen, loecher, n, farbe):
    """Beliebiger Umriss mit Öffnungen"""
    for t in shapely.constrained_delaunay_triangles(Polygon(aussen, loecher)).geoms:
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
