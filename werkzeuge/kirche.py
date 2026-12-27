"""Bauteile für die Wahrzeichen: Fenster, Maßwerk, Pfeiler, Gesimse, Dächer, freistehende Giebel und Farben."""
import math
import numpy as np
import shapely
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient
from geo import *
from lettern import inschrift

# stein.gdshader erkennt Backstein (auch TUFF), Ziegel, Kupfer und Glas am Farbton
BACKSTEIN, TUFF, WEISS, GRAU, SAND, CREME = '#C09D84', '#CDAE94', '#F3EEE3', '#CFC8B8', '#CDBF9E', '#EADFC6'
ROTDACH, LANGDACH, KUPFER, GLAS, GOLD, DUNKEL, HOLZ, EISEN = '#D0532E', '#8F5F4E', '#74B59C', '#2F3F52', '#E2A52C', '#2B2724', '#4A3226', '#56616B'
VERWITTERT, SOCKEL, STEIN, UNTERDACH = '#A99C86', '#C2B7A3', '#C0B79B', '#5F564C'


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


def wand(p, q):
    """Rahmen einer Wand von p nach q und ihre Länge"""
    return Rahmen(p, (q[0] - p[0], q[1] - p[1])), math.dist(p, q)


def versetzt(R, a, n=0.):
    return Rahmen(R.p(a, n, 0)[:2], R.u[:2])


def dach(m, punkte, farbe=ROTDACH):
    """Konvexe Dachfläche, zeigt unabhängig von der Reihenfolge nach oben. Von unten sieht man dunkles Holz."""
    p = np.array(punkte, float)
    if np.cross(p, np.roll(p, -1, 0)).sum(0)[2] < 0:
        p = p[::-1]
    m.flaeche(p, farbe)
    m.flaeche(np.roll(p[::-1], 1, 0), UNTERDACH)  # gleicher erster Punkt, damit beide Seiten gleich zerlegt werden


def platte(m, punkte, z, farbe, unten=False):
    """Waagerechte Fläche mit beliebigem Umriss"""
    for t in shapely.constrained_delaunay_triangles(Polygon(punkte)).geoms:
        p = [(x, y, z) for x, y in list(orient(t).exterior.coords)[:3]]
        m.flaeche(p[::-1] if unten else p, farbe)


def stange(m, p, q, r, farbe=EISEN):
    """Dünner Stab zwischen zwei Punkten"""
    p, q = np.array(p, float), np.array(q, float)
    d = q - p
    s = np.cross(d, (0, 0, 1) if abs(d[0]) + abs(d[1]) > .01 else (1, 0, 0))
    s = s * r / np.linalg.norm(s)
    t = np.cross(s, d) / np.linalg.norm(d)
    e = (s, t, -s, -t)
    for i in range(4):
        m.flaeche([p + e[i], q + e[i], q + e[i - 3], p + e[i - 3]], farbe)


def blechdach(m, mf, a, b, c, d, n, farbe):
    """Dachfläche aus Blech: Traufe von a nach b, oben von d nach c, dazu n Bahnen mit Stehfalzen"""
    dach(m, [a, b, c, d], farbe)
    a, b, c, d = (np.array(p, float) + (0, 0, .02) for p in (a, b, c, d))
    for i in range(n + 1):
        stange(mf, a + (b - a) * i / n, d + (c - d) * i / n, .035, farbe)


def relief(m, R, umriss, n, farbe):
    """Flache Verzierung mit beliebigem Umriss, steht um n vor der Wand"""
    if sum(a * y - b * z for (a, z), (b, y) in zip(umriss, umriss[1:] + umriss[:1])) < 0:
        umriss = umriss[::-1]
    lochwand(m, R, umriss, [], n, farbe)
    for (a, z), (b, y) in zip(umriss, umriss[1:] + umriss[:1]):
        m.flaeche([R.p(a, 0, z), R.p(b, 0, y), R.p(b, n, y), R.p(a, n, z)], farbe)


def wulst(m, R, punkte, breite, n, farbe):
    """Streifen entlang [(a, z), …] mit Seitenflächen"""
    p = np.array(punkte, float)
    d = np.gradient(p, axis=0)
    q = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None] * breite / 2
    relief(m, R, [tuple(x) for x in p - q] + [tuple(x) for x in (p + q)[::-1]], n, farbe)


def pyramide(m, R, a, n, b, t, z0, z1, farbe):
    e = [R.p(a - b, n + t, z0), R.p(a + b, n + t, z0), R.p(a + b, n - t, z0), R.p(a - b, n - t, z0)]
    for i in range(4):
        m.flaeche([e[i], e[(i + 1) % 4], R.p(a, n, z1)], farbe)


def bogenrund(b, z0, z1, n=8):
    """Umriss mit Rundbogen"""
    r = b / 2
    return [(-r, z0), (r, z0)] + [(r * math.cos(math.pi * i / n), z1 - r + r * math.sin(math.pi * i / n)) for i in range(n + 1)]


def langrund(b, z0, z1, n=5):
    """Umriss, der oben und unten rund ist"""
    r = b / 2
    return [(r * math.cos(w), z0 + r + r * math.sin(w)) for w in (math.pi + math.pi * i / n for i in range(n + 1))] + [(r * math.cos(w), z1 - r + r * math.sin(w)) for w in (math.pi * i / n for i in range(n + 1))]


def oval(b, h, z, k=16):
    return [(b / 2 * math.cos(2 * math.pi * i / k), z + h / 2 * math.sin(2 * math.pi * i / k)) for i in range(k)]


def spiegeln(punkte):
    return [(-a, z) for a, z in punkte[::-1]]


def kielbogen(a0, z0, a1, z1, n=6):
    """Halber Kielbogen vom hohen zum tiefen Ende, an beiden Enden senkrecht"""
    return [(a0 + (a1 - a0) * (1 - math.cos(math.pi * i / n)) / 2, z0 + (z1 - z0) * i / n) for i in range(n + 1)]


def krone(m, R, punkte, n0, n1, farbe):
    """Abdeckung einer Mauerkrone, punkte nach wachsendem a"""
    for (a, z), (b, y) in zip(punkte, punkte[1:]):
        m.flaeche([R.p(a, n1, z), R.p(b, n1, y), R.p(b, n0, y), R.p(a, n0, z)], farbe)


def scheibenwand(m, R, umriss, dicke, farbe, rand=STEIN, vor=.1, oben=None):
    """Freistehender Giebel: Vorder- und Rückseite und die Kante dazwischen (ohne Unterkante). oben: Farbe der Abdeckung"""
    lochwand(m, R, umriss, [], 0, farbe)
    hinten = Rahmen(R.p(0, -dicke, 0)[:2], -R.u[:2])
    lochwand(m, hinten, [(-a, z) for a, z in umriss[::-1]], [], 0, farbe)
    for (a, z), (b, y) in zip(umriss[1:], umriss[2:] + umriss[:1]):
        f = oben if oben and b < a - .04 else rand
        m.flaeche([R.p(a, vor, z), R.p(a, -dicke, z), R.p(b, -dicke, y), R.p(b, vor, y)], f)
        m.flaeche([R.p(b, vor, y), R.p(b, 0, y), R.p(a, 0, z), R.p(a, vor, z)], f)
    band(m, R, umriss[1:] + umriss[:1], .09, vor, oben or rand)


def kreuzblume(m, R, a, n, z, s=1., farbe=VERWITTERT):
    for b, t, z0, z1 in ((.10, .10, 0, 2.0), (.19, .19, .28, .42), (.62, .14, 1.12, 1.42), (.14, .62, 1.12, 1.42), (.30, .30, 1.05, 1.5), (.17, .17, 1.85, 2.15)):
        quader(m, R, a - b * s, a + b * s, n - t * s, n + t * s, z + z0 * s, z + z1 * s, farbe, boden=True)


def knauf(m, R, a, n, z, s=1., farbe=VERWITTERT):
    """Schlanke Kreuzblume: Sockel, Blattkranz und Knopf auf einem Stiel"""
    x, y, _ = R.p(a, n, 0)
    drehkoerper(m, x, y, [(r * s, z + h * s) for r, h in ((.05, -.06), (.24, 0), (.24, .16), (.09, .3), (.09, .45), (.25, .62), (.21, .92), (.09, 1.1), (.08, 1.45), (.17, 1.54), (.15, 1.72), (.02, 1.78))], 6, farbe)


def kugelkreuz(m, x, y, z, s=1., stab=1.):
    """Kupferspitze mit vergoldeter Kugel und Kreuz auf einem Dachfirst"""
    drehkoerper(m, x, y, [(.30 * s, z - .5), (.10 * s, z + stab)], 6, KUPFER)
    kugel(m, x, y, z + stab + .28 * s, .32 * s, GOLD, 8, 5)
    R = an(x, y, 90)
    for b, z0, z1 in ((.035, .5, 2.0), (.42, 1.42, 1.50)):
        quader(m, R, -b * s, b * s, -.035 * s, .035 * s, z + stab + z0 * s, z + stab + z1 * s, GOLD, boden=True)
