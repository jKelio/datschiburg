"""Basilika St. Ulrich und Afra mit der evangelischen Ulrichskirche davor. Grundriss, Dächer und Höhen folgen dem amtlichen 3D-Modell
(LoD2), die Hauben von Turm und Laterne dem Oberflächenmodell (DOM20, beide Bayerische Vermessungsverwaltung, CC BY 4.0).
Giebel, Fenster und Portale sind aus freien Fotos ausgemessen.
wahrzeichen.py schreibt daraus st_ulrich.glb. x = Osten, y = Norden, z = Höhe über dem Rathausplatz, alles in Metern.
Wände laufen gegen den Uhrzeigersinn um das Gebäude, außen liegt also immer rechts."""
from kirche import *

FUSS = 2.0  # tiefster Punkt des Geländes am Milchberg, bis dort reichen alle Wände
FIRST, TRAUFE = 47.9, 36.3
STEIN, TURMSTEIN, PUTZGRAU, ZIEGELROT, RINNE, BLECH = '#C0B79B', '#ABA48E', '#B4ABA2', '#C65434', '#4B4540', '#7C7F7C'
UHRROT, TOR, TUER = '#B23A2C', '#3A332E', '#5E2F28'
BLECHGRUEN, BLECHDUNKEL, UNTERDACH = '#4B7A68', '#3F444A', '#5F564C'


# ---------------------------------------------------------------- Helfer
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


def zifferblatt(m, R, a, z, r, n, rot=UHRROT):
    """Goldene Ziffern auf dunklem Ring, die Mitte rot"""
    F = versetzt(R, a, n)
    koerper(m, F, ring(0, z, r * 1.06, 24), -n, 0, GOLD)
    scheibe(m, F, 0, z, r, .03, '#23262B', 24)
    scheibe(m, F, 0, z, r * .60, .06, rot, 20)
    for k in range(12):
        w = math.pi * k / 6
        x, y = math.cos(w), math.sin(w)
        m.flaeche([F.p(r * (i * x - j * y), .06, z + r * (i * y + j * x)) for i, j in ((.66, -.055), (.94, -.075), (.94, .075), (.66, .055))], GOLD)
    for w, l, b in ((math.radians(140), .46, .06), (math.radians(65), .78, .045)):
        x, y = math.cos(w), math.sin(w)
        m.flaeche([F.p(r * (i * x - j * y), .09, z + r * (i * y + j * x)) for i, j in ((-.18, -b), (l, -b * .4), (l, b * .4), (-.18, b))], GOLD)


# ---------------------------------------------------------------- gotische Wände
def gotisch(m, mf, R, a, b, z0, zk, z1, bahnen=3, schraege=.62, tief=.55, riegel=None, saum=.26):
    """Fenster in einer schrägen Laibung mit Steinsaum. Liefert die Öffnung für die Wand."""
    F = versetzt(R, a)
    aussen = spitz(b + 2 * schraege, z0 - .55, zk, z1 + 1.15 * schraege)
    innen = spitz(b + .2, z0 - .05, zk, z1 + .14)
    laibung(m, F, spitz(b + 2 * (schraege + saum), z0 - .55 - saum, zk, z1 + 1.2 * (schraege + saum)), .04, aussen, .04, STEIN)
    for i in range(len(aussen)):
        k = (i + 1) % len(aussen)
        m.flaeche([F.p(aussen[i][0], .04, aussen[i][1]), F.p(aussen[k][0], .04, aussen[k][1]), F.p(innen[k][0], -tief, innen[k][1]), F.p(innen[i][0], -tief, innen[i][1])], WEISS if i else STEIN)
    masswerk(m, F, b, z0, z1, bahnen, .10, STEIN, zk, -tief - .04, eisen=False)
    for i in range(1, int((zk - z0) / 1.3) + 1):
        tafel(mf, F, -b / 2, b / 2, z0 + 1.3 * i - .03, z0 + 1.3 * i + .03, -tief + .06, EISEN)
    if riegel:
        w = b / bahnen
        tafel(m, F, -b / 2, b / 2, riegel - .13, riegel + .13, -tief + .12, STEIN)
        for i in range(bahnen):
            c = (i + .5) * w - b / 2
            band(m, F, [(c + x, z) for x, z in spitz(w, 0, riegel - .85, riegel - .1, 3)[2:]], .12, -tief + .11, STEIN)
    return [(a + x, z) for x, z in aussen]


def mauer(m, mf, p, q, z1, fenster=(), z0=FUSS, farbe=WEISS, loecher=()):
    """Wand von p nach q. fenster: (Ort, Breite, Sohlbank, Kämpfer, Spitze, Bahnen, weitere Angaben), Ort = x oder y oder None für die Mitte"""
    R, l = wand(p, q)
    auf = list(loecher)
    for ort, b, sohle, kaempfer, spitze, bahnen, *mehr in fenster:
        k = 0 if abs(R.u[0]) > abs(R.u[1]) else 1
        a = l / 2 if ort is None else (ort - p[k]) / R.u[k]
        auf.append(gotisch(m, mf, R, a, b, sohle, kaempfer, spitze, bahnen, **(mehr[0] if mehr else {})))
    lochwand(m, R, [(0, z0), (l, z0), (l, z1), (0, z1)], auf, 0, farbe)
    return R, l


def traufe(m, R, a0, a1, z, vor=.42):
    """Steingesims mit Dachrinne darüber"""
    leiste(m, R, a0, a1, z - .62, .5, vor * .62, STEIN)
    quader(m, R, a0, a1, .1, vor, z - .12, z + .04, RINNE, boden=True)


def strebe(m, R, a, b, stufen, oben, sims=None, haube=None, sockel=None):
    """Strebepfeiler: stufen = [(Tiefe, Höhe)] von unten nach oben, oben = Höhe des Anschlusses an der Wand, haube = Größe der Kreuzblume darauf"""
    z, h, p = FUSS, b / 2, R.p
    for i, (t, z1) in enumerate(stufen):
        letzte = i + 1 == len(stufen)
        t2 = 0. if letzte else stufen[i + 1][0]
        z2 = oben if letzte else z1 + (t - t2) * 1.3
        quader(m, R, a - h, a + h, -.3, t, z, z1, WEISS, deckel=False)
        z = z1
        if letzte and haube is not None:
            pfeilerhaube(m, R, a, h, t, z1, oben, haube)
            continue
        m.flaeche([p(a - h, t, z1), p(a + h, t, z1), p(a + h, t2, z2), p(a - h, t2, z2)], VERWITTERT)
        for s in (1, -1):
            d = [p(a + s * h, t, z1), p(a + s * h, t2, z1), p(a + s * h, t2, z2)]
            m.flaeche(d if s > 0 else d[::-1], WEISS)
        quader(m, R, a - h - .08, a + h + .08, t - .2, t + .12, z1 - .16, z1 + .02, VERWITTERT, boden=True)
    if sims:
        quader(m, R, a - h - .12, a + h + .12, -.2, stufen[0][0] + .14, sims, sims + .24, STEIN, boden=True)
    if sockel:
        quader(m, R, a - h - .07, a + h + .07, -.2, stufen[0][0] + .07, FUSS, *sockel)


def pfeilerhaube(m, R, a, h, t, z1, oben, blume):
    """Vorn ein kleines Satteldach, dahinter ein geschwungenes Dach bis hinauf zur Wand, darunter eine Abtreppung aus Haustein"""
    p, g, f, hoch = R.p, VERWITTERT, h + .2, 1.8 * h
    v, w = [[p(a - f, n, z1), p(a + f, n, z1), p(a, n, z1 + hoch)] for n in (t + .12, t * .55)]
    for d in (v, w[::-1], [v[0], v[2], w[2], w[0]], [v[2], v[1], w[1], w[2]], [v[0], w[0], w[1], v[1]]):
        m.flaeche(d, g)
    if blume:
        knauf(m, R, a, t - .2, z1 + hoch - .06, blume)
    bahn, k = [(n * t - .1 * (n == 0), z1 + z * (oben - z1)) for n, z in ((1, .06), (.62, .2), (.3, .56), (0, 1))], h + .13
    linie = lambda n: np.interp(n, [e[0] for e in bahn[::-1]], [e[1] for e in bahn[::-1]])
    for s in (1, -1):
        seite = lambda x, n, z: p(a + s * x, n, z)
        for (n, z), (o, y) in zip(bahn, bahn[1:]):
            m.flaeche([seite(k, n, z - .14), seite(k, o, y - .14), seite(k, o, y), seite(k, n, z)][::s], g)
            m.flaeche([seite(h, n, z - .14), seite(h, o, y - .14), seite(k, o, y - .14), seite(k, n, z - .14)][::s], g)
        rand = [(t, z1)] + bahn
        for (n, z), (o, y) in zip(rand, rand[1:]):
            m.flaeche([seite(h, n, z), seite(h, -.1, z1 - .01), seite(h, o, y)][::s], WEISS)
        for i in range(6):
            n, o = t * (i + 1) / 6, t * i / 6
            m.flaeche([seite(h + .02, n, linie(n) - .4), seite(h + .02, o, linie(n) - .4), seite(h + .02, o, linie(o)), seite(h + .02, n, linie(n))][::s], g)
    for (n, z), (o, y) in zip(bahn, bahn[1:]):
        m.flaeche([p(a - k, n, z), p(a + k, n, z), p(a + k, o, y), p(a - k, o, y)], '#8F8979')


def dienst(m, R, a):
    """Gotische Konsole mit Baldachin zwischen den Fenstern des Obergadens"""
    f = '#B7A58A'
    koerper(m, R, [(a - .42, 29.4), (a, 28.6), (a + .42, 29.4)], 0, .5, f)
    quader(m, R, a - .42, a + .42, 0, .5, 29.4, 31.1, f)
    koerper(m, R, [(a - .52, 31.1), (a + .52, 31.1), (a, 32.0)], 0, .58, f)
    quader(m, R, a - .24, a + .24, 0, .34, 31.4, 35.3, f)
    quader(m, R, a - .38, a + .38, 0, .44, 33.0, 33.25, f, boden=True)
    for s in (-1, 1):
        koerper(m, R, [(a + s * .17 - .07, 35.3), (a + s * .17 + .07, 35.3), (a + s * .24, 35.75)], 0, .34, f)


# ---------------------------------------------------------------- Ziergiebel
def ziergiebel(m, mf, R, west=None):
    """Spätgotischer Giebel mit sieben Pfosten und Kielbögen, a = 0 in der Achse. west = Öffnung des großen Westfensters"""
    z0 = 36.9
    felder = [kielbogen(.18, 48.4, 1.84, 46.2), kielbogen(2.16, 45.5, 3.84, 43.2), kielbogen(4.16, 42.5, 5.84, 40.2), kielbogen(6.16, 39.5, 7.8, 37.1)]
    rechts = [q for f in felder[::-1] for q in f[::-1]] + [(.18, 48.8)]
    unten = FUSS if west else z0
    umriss = [(-7.85, unten), (7.85, unten)] + rechts + spiegeln(rechts)
    lochwand(m, R, umriss, [west] if west else [], 0, WEISS)
    hinten = Rahmen(R.p(0, -.55, 0)[:2], -R.u[:2])
    lochwand(m, hinten, [(-7.85, z0), (7.85, z0)] + rechts + spiegeln(rechts), [], 0, WEISS)
    for f in felder:
        for g in (f, spiegeln(f)):
            krone(m, R, g, -.62, .20, VERWITTERT)
            band(m, R, [(a, z - .10) for a, z in g], .24, .20, VERWITTERT)

    def schraege(a):  # über der Westfassade steigt ein Gesims bis zur Mitte an
        return 40.25 - .80 * abs(a) if west else z0

    for a, zf in ((0, 49.1), (-2, 46.1), (2, 46.1), (-4, 43.1), (4, 43.1), (-6, 40.1), (6, 40.1)):
        quader(m, R, a - .18, a + .18, -.4, .26, schraege(a), zf, STEIN)
        quader(m, R, a - .36, a + .36, -.36, .44, zf - .12, zf + .14, VERWITTERT, boden=True)
        if a:
            quader(m, R, a - .20, a + .20, -.18, .24, zf + .14, zf + 2.2, VERWITTERT)
            koerper(m, R, [(a - .30, zf + 2.12), (a + .30, zf + 2.12), (a, zf + 2.95)], -.26, .32, VERWITTERT)
        else:
            kreuzblume(m, R, 0, 0, zf, 1. if west else 1.35)
    for s in (1, -1):
        for a, z, b, y in ((1.82, 45.4, .18, 43.9), (.18, 42.4, 1.82, 41.0), (3.82, 42.3, 2.18, 41.0), (1.82, 39.2, .18, 37.7), (2.18, 39.2, 3.82, 37.7), (5.82, 39.1, 4.18, 37.7)):
            if y > schraege((a + b) / 2) - .3:
                band(m, R, [(s * x, h) for x, h in kielbogen(a, z, b, y)], .17, .10, STEIN)
        F = versetzt(R, s * .92)
        if not west:
            scheibe(m, F, 0, 46.6, .46, .08, STEIN, 8)
            scheibe(m, F, 0, 46.6, .24, .12, WEISS, 8)
            quader(m, R, s * 8.05 - .32, s * 8.05 + .32, -.5, .5, 36.5, 37.5, VERWITTERT)
            kreuzblume(m, R, s * 8.05, 0, 37.4, .85)
        for a, z, offen in ((1, 40.15, 1), (3, 38.5, 1), (5, 36.8, 1)) if west else ((1, 42.5, 1), (3, 42.5, 0), (1, 39.45, 1), (3, 39.45, 1), (5, 39.45, 0)):
            F = versetzt(R, s * a)
            if west:  # kleine Luken mit verzahntem Rahmen
                tafel(m, F, -.24, .24, z, z + 1.2, .05, STEIN)
                tafel(m, F, -.34, .34, z + .2, z + .55, .05, STEIN)
                tafel(m, F, -.34, .34, z + .75, z + 1.0, .05, STEIN)
                blatt(m, F, spitz(.28, z + .2, z + .75, z + .98, 3), .09, DUNKEL)
                continue
            blatt(m, F, spitz(1.02, z, z + 1.05, z + 1.75, 4), .07, STEIN)
            blatt(m, F, spitz(.58, z + .22, z + .98, z + 1.42, 4), .11, DUNKEL if offen else '#E6DFD0')
            leiste(m, F, -.6, .6, z - .06, .16, .16, VERWITTERT)
    if west:
        for s in (1, -1):
            g = [(0, 40.25), (s * 5.8, schraege(5.8))][::s]
            band(m, R, g, .34, .16, STEIN)
            krone(m, R, [(a, z + .17) for a, z in g], 0, .16, STEIN)
            for i in range(28):  # gestufte Unterkante
                a, b = sorted((s * .207 * i, s * .207 * (i + 1)))
                tafel(mf, R, a, b, schraege(.207 * (i + 1)) - .36, schraege(.207 * i) - .15, .11, STEIN)
        tafel(m, R, -.5, .5, 38.95, 39.42, .05, '#B9AF97')
        schrift(mf, R, '1889', 39.05, .27, .08, '#5A5348')
    else:
        quader(m, R, -8.3, 8.3, 0, .30, 36.45, 36.72, STEIN, boden=True)
        quader(m, R, -8.4, 8.4, 0, .46, 36.72, 36.95, VERWITTERT, boden=True)


# ---------------------------------------------------------------- Turm
def turm(m, mf):
    """Turm von Elias Holls Vorgängern bis zur Zwiebel: unten quadratisch, dann zwei achteckige Geschosse"""
    cx, cy = 187.1, -820.6
    for x, z0, z1, f in ((192.8, FUSS, 37.5, WEISS), (191.9, 37.4, 46.6, TURMSTEIN)):  # über den Dächern springt die Ostseite zurück
        unten = [(181.2, -815.9), (181.2, -825.3), (x, -825.3), (x, -815.9)]
        for p, q in zip(unten, unten[1:] + unten[:1]):
            tafel(m, wand(p, q)[0], 0, math.dist(p, q), z0, z1, 0, f)
    dach(m, [(193.0, -825.4, 37.4), (193.0, -815.8, 37.4), (191.9, -815.8, 38.2), (191.9, -825.4, 38.2)], RINNE)
    for p, q in zip(unten, unten[1:] + unten[:1]):
        R, l = wand(p, q)
        leiste(m, R, 0, l, 39.0, .2, .1, TURMSTEIN)
        for a in (-3.05, 0, 3.05):
            F = versetzt(R, l / 2 + a)
            for z, offen in ((39.9, a == 0), (43.1, a == 0)):
                tafel(m, F, -1., 1., z, z + 2.9, .04, WEISS)
                turmfenster(m, F, z + .2, z + 2.6, offen, .06)
        leiste(m, R, -.35, l + .35, 46.6, .4, .35, TURMSTEIN)
    m.flaeche([(x, y, 47.0) for x, y in ((180.9, -825.6), (192.2, -825.6), (192.2, -815.6), (180.9, -815.6))], TURMSTEIN)

    h = 4.8
    for w in (0, 90, 180, 270):
        R = an(cx + h * math.cos(math.radians(w)), cy + h * math.sin(math.radians(w)), w)
        tafel(m, R, -h, h, 47.0, 58.7, 0, WEISS)
        for a, b in ((-h - .14, -3.93), (-1.95, -1.05), (1.05, 1.95), (3.93, h + .14)):
            quader(m, R, a, b, -.1, .14, 47.0, 57.0, TURMSTEIN)
        quader(m, R, -h - .14, h + .14, -.1, .14, 47.0, 47.9, TURMSTEIN)
        for a in (-2.94, 0, 2.94):
            F = versetzt(R, a)
            turmfenster(m, F, 48.1, 50.9, a == 0, 0)
            if a:
                turmfenster(m, F, 53.0, 55.9, True, 0)
            else:  # Schallfenster mit Mittelsäule
                blatt(m, F, bogenrund(1.94, 53.0, 56.3), .04, TURMSTEIN)
                for s in (-.46, .46):
                    blatt(m, versetzt(F, s), bogenrund(.76, 53.3, 55.6, 6), .08, DUNKEL)
                quader(m, F, -.09, .09, .05, .22, 53.3, 55.2, '#E9E2D0')
                leiste(m, F, -1., 1., 53.0, .2, .2, TURMSTEIN)
            leiste(m, F, -.96, .96, 56.35, .22, .14, TURMSTEIN)
            for k in range(5):
                tafel(mf, F, -.8 + .36 * k, -.64 + .36 * k, 56.08, 56.34, .08, '#7F775F')
        leiste(m, R, -h - .3, h + .3, 56.95, .22, .3, TURMSTEIN)
        tafel(m, R, -h - .05, h + .05, 57.17, 58.0, .05, WEISS)
        for z, t in ((57.95, .22), (58.2, .42), (58.45, .62)):
            leiste(m, R, -h - t, h + t, z, .26, t, TURMSTEIN)
    e = h + .62
    m.flaeche([(cx - e, cy - e, 58.71), (cx + e, cy - e, 58.71), (cx + e, cy + e, 58.71), (cx - e, cy + e, 58.71)], '#5E8F7E')
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):  # Kupferhauben über den vier Ecken
        ecken, c = [(5.05, 1.6), (5.05, 4.3), (4.3, 5.05), (1.6, 5.05)], (3.4, 3.4)
        stufen = [(1., 58.72), (1.04, 59.), (1.03, 59.4), (.95, 59.85), (.78, 60.25), (.52, 60.55), (.30, 60.85), (.16, 61.3), (.07, 61.9)]
        lagen = [[(cx + sx * (c[0] + (x - c[0]) * f), cy + sy * (c[1] + (y - c[1]) * f), z) for x, y in ecken] for f, z in stufen]
        for u, o in zip(lagen, lagen[1:]):
            for i in range(4):
                k = (i + 1) % 4
                f = [u[i], u[k], o[k], o[i]]
                m.flaeche(f if sx * sy > 0 else f[::-1], KUPFER)
        kugel(m, cx + sx * c[0], cy + sy * c[1], 62.1, .20, KUPFER, 6, 4)

    r = lambda flach: flach / math.cos(math.pi / 8)
    ring8 = lambda profil, farbe: drehkoerper(m, cx, cy, [(r(f), z) for f, z in profil], 8, farbe, math.pi / 8)
    for h, z0, z1, breit in ((4.62, 58.7, 69.8, .74), (4.05, 70.9, 78.1, .66)):
        s = h * math.tan(math.pi / 8)
        for k in range(8):
            w = 45 * k
            R = an(cx + h * math.cos(math.radians(w)), cy + h * math.sin(math.radians(w)), w)
            tafel(m, R, -s, s, z0, z1, 0, WEISS)
            for e in (1, -1):
                a, b = sorted((e * (s + .058), e * (s - breit)))
                quader(m, R, a, b, -.1, .14, z0, z1, TURMSTEIN)
            if z0 < 60:
                gerade = k % 2 == 0
                rundfenster(m, R, 69.0, .62)
                if gerade:
                    leiste(m, R, -s, s, 58.7, .7, .2, TURMSTEIN)
                    rundfenster(m, R, 61.5)
                    zifferblatt(m, R, 0, 65.35, 1.58, .17, '#9C2A26')
                else:
                    turmfenster(m, R, 63.8, 66.9, True, 0)
            else:
                leiste(m, R, -s, s, 77.7, .4, .2, TURMSTEIN)
                for r_, n, f in ((.40, .05, TURMSTEIN), (.24, .09, DUNKEL)):  # Vierpass
                    for x, y in ((.33, 0), (-.33, 0), (0, .33), (0, -.33)):
                        scheibe(m, R, x, 77.2 + y, r_, n, f, 8)
                    scheibe(m, R, 0, 77.2, r_, n, f, 8)
                if k % 2 == 0:
                    koerper(m, R, [(-.85, 73.75), (.85, 73.75), (0, 74.45)], 0, .22, WEISS)
                    blatt(m, R, bogenrund(1.25, 70.9, 73.65), .04, TURMSTEIN)
                    blatt(m, R, bogenrund(.8, 70.9, 73.35), .08, DUNKEL)
                else:
                    blatt(m, R, bogenrund(1.2, 71.9, 74.6), .04, TURMSTEIN)
                    blatt(m, R, bogenrund(.72, 72.2, 74.3), .08, DUNKEL)
    ring8([(4.5, 69.7), (4.76, 69.75), (4.95, 69.9), (4.95, 70.15), (5.25, 70.4), (5.25, 70.65), (5.42, 70.7), (5.42, 70.9), (4.0, 70.9)], TURMSTEIN)
    h = 5.24
    s = h * math.tan(math.pi / 8)
    for k in range(8):  # Umgang mit Steinbrüstung
        w = 45 * k
        R = an(cx + h * math.cos(math.radians(w)), cy + h * math.sin(math.radians(w)), w)
        f = '#B3AB97'
        tafel(m, R, -s, s, 71.08, 72.18, -.06, '#766E62')
        hinten = Rahmen(R.p(0, -.2, 0)[:2], -R.u[:2])
        tafel(m, hinten, -s, s, 70.9, 72.42, 0, f)
        quader(m, R, -s - .04, s + .04, -.2, .10, 70.9, 71.1, f)
        quader(m, R, -s - .04, s + .04, -.24, .12, 72.18, 72.42, f, boden=True)
        for a, b in ((-s - .04, .26), (-.14, .28), (s - .22, .26)):
            quader(m, R, a, a + b, -.2, .08, 71.08, 72.2, f)
        for a in (-s / 2 - .03, s / 2 + .03):
            b = s / 2 - .22
            for i in range(2):
                c = a + (i - .5) * b
                band(m, R, [(c - b / 2, 71.1), (c + b / 2, 72.18)], .13, -.01, f)
                band(m, R, [(c - b / 2, 72.18), (c + b / 2, 71.1)], .13, -.01, f)
    ring8([(3.95, 78.0), (4.19, 78.05), (4.35, 78.2), (4.35, 78.6), (4.65, 78.9), (4.65, 79.15), (4.85, 79.25)], TURMSTEIN)
    ring8([(4.85, 79.25), (5.0, 79.3), (5.0, 79.48), (4.7, 79.6)], '#39453F')
    # Umriss der Zwiebel aus Foto und amtlichem Oberflächenmodell, beide stimmen auf 0,2 m überein
    ring8([(4.62, 79.6), (4.85, 80.5), (5.08, 81.4), (5.22, 82.3), (5.20, 83.1), (5.02, 83.9), (4.72, 84.8), (4.28, 85.6), (3.75, 86.25), (3.15, 86.8), (2.50, 87.25), (1.90, 87.65), (1.45, 88.1), (1.08, 88.7), (.75, 89.35), (.50, 90.05), (.32, 90.9), (.22, 91.7), (.14, 92.7)], KUPFER)
    kugel(m, cx, cy, 93.2, .56, GOLD, 12, 8)
    R = an(cx, cy, 90)
    quader(m, R, -.06, .06, -.06, .06, 93.6, 97.95, GOLD)
    quader(m, R, -.8, .8, -.06, .06, 94.97, 95.1, GOLD, boden=True)
    kugel(m, cx, cy, 95.75, .14, GOLD, 6, 4)
    for a, z, b, h in ((-.05, 96.75, .5, .24), (.33, 96.95, .22, .3), (-.42, 97.05, .3, .42)):  # Wetterhahn
        koerper(m, R, [(a + b * x, z + h * y) for x, y in ((-1, 0), (0, -1), (1, 0), (0, 1))], -.04, .04, GOLD)


def turmfenster(m, R, z0, z1, offen, n):
    """Langer Rahmen mit runden Enden, blind oder mit einer Schallöffnung darin"""
    blatt(m, R, langrund(1.16, z0, z1), n + .04, TURMSTEIN)
    blatt(m, R, langrund(.68, z0 + .24, z1 - .24), n + .08, WEISS)
    if offen:
        blatt(m, R, bogenrund(.68, z0 + .85, z1 - .24, 6), n + .11, DUNKEL)
    for z in (z0 + .62, z1 - .82):
        for s in (-1, 1):
            tafel(m, R, s * .46 - .19, s * .46 + .19, z, z + .2, n + .13, TURMSTEIN)


def rundfenster(m, R, z, r=.70):
    scheibe(m, R, 0, z, r, .05, TURMSTEIN, 14)
    scheibe(m, R, 0, z, r * .65, .09, DUNKEL, 12)


# ---------------------------------------------------------------- Langhaus
ACHSEN = [116.9 + 7.78 * i for i in range(7)]  # Fenster des Obergadens
NORDTOR = 3.7, 7.7, 11.0, 12.9  # Breite, Schwelle, Kämpfer, Spitze


def langhaus(m, nord, sued):
    # Obergaden
    for y, richtung, mf in ((-823.4, -1, nord), (-839.1, 1, sued)):
        p, q = [(112.8, y), (167.1, y)][::richtung]
        R, l = mauer(m, mf, p, q, TRAUFE, [(x, 2.75, 29.5, 31.6, 33.9, 4, {'schraege': .5, 'tief': .5}) for x in ACHSEN], 27.5)
        traufe(m, R, 0, l, TRAUFE)
        leiste(m, R, 0, l, 28.72, .2, .12, STEIN)
        for x in ACHSEN[:-1]:
            dienst(m, R, abs(x + 3.89 - p[0]))
        e = y - .4 * richtung
        dach(m, [(112.9, e, TRAUFE), (112.9, -831.2, FIRST), (175.1, -831.2, FIRST), (166.5, e, TRAUFE)])
    for x in (121., 134., 149., 162.):  # kleine Dachluken
        for s in (1, -1):
            R = an(x, -831.2 + s * 6.1, s * 90)
            quader(m, R, -.45, .45, -1.2, .35, 38.6, 39.5, VERWITTERT)
            tafel(m, R, -.3, .3, 38.95, 39.4, .38, DUNKEL)

    # nördliches Seitenschiff mit dem Portal im ersten Joch
    vorhalle(m, nord)
    R, l = wand((167.1, -816.), (112.8, -816.))
    tor = [(l - 4.9 + a, z) for a, z in spitz(*NORDTOR, 9)]
    gross = {'schraege': .60, 'tief': .55}
    mauer(m, nord, (167.1, -816.), (112.8, -816.), 21.7, [(125.6, 2.55, 11.6, 17., 19.2, 4, gross), (133.45, 2.55, 11.6, 17., 19.2, 4, gross), (141.3, 2.55, 11.6, 17., 19.2, 4, gross), (117.7, 2.6, 15.0, 17.1, 19.2, 4, gross)], loecher=[tor])
    traufe(m, R, 0, l + .2, 21.6)
    leiste(m, R, 18.5, l - 7.6, 10.75, .24, .14, STEIN)
    tafel(m, R, 18.5, l - 7.7, FUSS, 8.1, .06, SOCKEL)
    for x in (121.58, 129.5, 137.4, 145.3):
        strebe(m, R, 167.1 - x, 1.25, [(2.25, 15.4), (2.0, 18.7)], 20.9, 10.75, haube=1.1, sockel=(8.2, '#9A9484'))
    tafel(nord, R, 167.1 - 121.58 - .33, 167.1 - 121.58 + .33, 9.3, 10.3, 2.28, '#7A6A4E')
    quader(m, R, l - 1.15, l - 1.01, 0, .16, 7.4, 20.9, '#5C8A76')
    dach(m, [(113.2, -815.6, 21.5), (113.2, -823.4, 28.8), (167.1, -823.4, 28.8), (167.1, -815.6, 21.5)])

    # südliches Seitenschiff: Portal, Sakristeiturm, Simpertuskapelle
    suedportal(m, sued)
    R, l = mauer(m, sued, (129.3, -851.1), (133.9, -851.1), 25.4)
    for a in (1.8, 2.7):
        blatt(m, versetzt(R, a), bogenrund(.85, 22.75, 24.75, 5), .04, STEIN)
        blatt(m, versetzt(R, a), bogenrund(.55, 22.95, 24.55, 5), .08, GLAS)
    for p, q in (((129.3, -845.9), (129.3, -851.1)), ((133.9, -851.1), (133.9, -845.9))):
        S, k = mauer(m, sued, p, q, 25.4)
        for a in (1.6, 2.7, 3.8):
            a = a if p[0] < 130 else k - a
            blatt(m, versetzt(S, a), bogenrund(.92, 22.75, 24.75, 5), .04, STEIN)
            blatt(m, versetzt(S, a), bogenrund(.6, 22.95, 24.55, 5), .08, GLAS)
        leiste(m, S, -.1, k + .1, 21.6, .2, .12, STEIN)
        leiste(m, S, -.1, k + .1, 10.6, .24, .14, STEIN)
    leiste(m, R, -.1, l + .1, 21.6, .2, .12, STEIN)
    leiste(m, R, -.1, l + .1, 10.6, .24, .14, STEIN)
    S, k = wand((133.9, -845.9), (129.3, -845.9))
    tafel(m, S, 0, k, 20., 25.4, 0, WEISS)
    x0, x1, y0, y1 = 128.9, 134.3, -851.5, -845.5
    for e in ([(x0, y0), (x1, y0)], [(x1, y0), (x1, y1)], [(x1, y1), (x0, y1)], [(x0, y1), (x0, y0)]):
        S, k = wand(*e)
        quader(m, S, 0, k, -.4, 0, 25.25, 25.45, RINNE, boden=True)
        dach(m, [(*e[0], 25.45), (*e[1], 25.45), (131.6, -848.5, 26.9)], BLECH)
    strebe(m, wand((129.3, -845.9), (129.3, -851.1))[0], 2.15, 2.1, [(.6, 14.3), (.4, 19.0)], 19.9, 10.6)

    R, l = mauer(m, sued, (133.9, -848.9), (166.9, -848.9), 20.4, [(141.2, 2.3, 12.6, 16.8, 18.7, 4), (149.1, 2.3, 15.4, 16.9, 18.7, 4), (156.9, 2.3, 15.4, 16.9, 18.7, 4), (149.1, 1.5, 9.3, 11.6, 12.9, 3, {'schraege': .35}), (156.9, 1.5, 9.3, 11.6, 12.9, 3, {'schraege': .35})])
    traufe(m, R, 0, l, 20.3)
    leiste(m, R, 0, l, 11.0 - 3.2, .22, .12, STEIN)
    S, k = wand((166.9, -848.9), (166.9, -846.8))
    m.flaeche([S.p(0, 0, FUSS), S.p(k, 0, FUSS), S.p(k, 0, 22.2), S.p(0, 0, 20.4)], WEISS)
    dach(m, [(113.2, -847.3, 21.2), (133.95, -847.3, 21.2), (133.95, -839.1, 28.8), (113.2, -839.1, 28.8)])
    dach(m, [(133.85, -849.3, 20.2), (166.95, -849.3, 20.2), (166.95, -839.1, 28.8), (133.85, -839.1, 28.8)])


def vorhalle(m, mf):
    """Nordportal: tiefes Gewände, davor eine kleine gotische Vorhalle auf zwei Säulen. Die Ecken dazwischen hängen frei, die mittlere springt spitz vor."""
    f, hell, dunkel = '#B39B74', '#CDB68B', '#8A7658'
    R = an(117.7, -816., 90)
    tor = spitz(*NORDTOR, 9)
    lochwand(m, R, [(-2.8, FUSS), (2.8, FUSS), (2.8, 14.3), (-2.8, 14.3)], [tor], .08, f)
    laibung(m, R, tor, .08, tor, 0, f)
    b, zk, z1, n = trichter(m, R, *NORDTOR, 1.4, 3, f)
    blatt(m, R, spitz(b, 7.7, zk, z1, 9), n, dunkel)
    halb = kielbogen(0, 12.1, 1.22, 11.2, 5)
    tuer = [(-1.22, 7.7), (1.22, 7.7)] + halb[::-1] + [(-a, z) for a, z in halb[1:]]
    lochwand(m, R, tuer, [], n + .05, TOR)
    band(m, R, tuer[1:] + tuer[:1], .2, n + .1, hell)
    tafel(m, R, -.03, .03, 7.7, 11.9, n + .08, '#1E1A17')
    for s in (-1, 1):
        for z, h in ((8.0, 1.4), (9.6, 1.6)):
            tafel(mf, R, s * .6 - .42, s * .6 + .42, z, z + h, n + .08, '#4A413A')
        for a, t, r in ((2.02, .26, .09), (2.32, .34, .12), (2.62, .26, .09)):  # Dienste neben dem Portal
            quader(m, R, s * a - r, s * a + r, .05, t, 7.7, 12.5, hell)
            quader(m, R, s * a - r - .06, s * a + r + .06, .05, t + .08, 7.7, 8.15, f)
            quader(m, R, s * a - r - .07, s * a + r + .07, .05, t + .08, 12.1, 12.5, f, boden=True)
    for t, z, a in ((3.75, 7.56, 3.3), (3.4, 7.7, 3.0)):
        quader(m, R, -3.2, a, 0, t, FUSS, z, '#A39A8A')
    ecken = [(120.15, -816.), (120.1, -814.75), (118.95, -814.4), (117.75, -813.05), (116.55, -814.4), (115.4, -814.75), (115.35, -816.)]
    platte(m, ecken, 13.1, dunkel, unten=True)
    platte(m, ecken, 14.35, f)
    for p, q in zip(ecken, ecken[1:]):
        S, l = wand(p, q)
        c, breit = l / 2, l - .26
        scheitel = 12.4 + .32 * breit
        rund = [(c - a, z) for a, z in stich(breit, 0, 12.4, scheitel, 6)[2:]]
        vorn = [(0, 12.4)] + rund + [(l, 12.4), (l, 14.3), (0, 14.3)]
        lochwand(m, S, vorn, [], 0, hell)
        lochwand(m, Rahmen(S.p(l, -.18, 0)[:2], -S.u[:2]), [(l - a, z) for a, z in vorn], [], 0, dunkel)
        for (a, z), (e, y) in zip(rund, rund[1:]):
            m.flaeche([S.p(a, 0, z), S.p(a, -.18, z), S.p(e, -.18, y), S.p(e, 0, y)], f)
        band(m, S, rund, .12, .06, f)
        for a in (0, l):  # geschweifte Rippen, sie treffen sich über dem Bogenscheitel
            rippe = kielbogen(a, 14.25, c, scheitel + .08, 6)
            band(m, S, rippe, .13, .08, f)
            for e, z in rippe[2:5]:
                quader(mf, S, e - .06, e + .06, 0, .19, z - .05, z + .09, dunkel, boden=True)
        quader(m, S, 0, l, -.12, .15, 14.25, 14.42, f, boden=True)
        quader(m, S, 0, l, -.12, .11, 15.12, 15.3, f, boden=True)
        k = max(2, round(l / .62))
        for i in range(k):
            a, w = (i + .5) * l / k, l / k
            band(m, S, ring(a, 14.77, .29, 8), .08, .04, f, True)
            for s in (-1, 1):
                band(m, S, [(a - w / 2, 14.77 - s * .35), (a + w / 2, 14.77 + s * .35)], .07, .02, f)
    for i, (x, y) in enumerate(ecken[1:-1]):
        S = an(x, y, 90)
        if i % 2:  # Säule, oben eine Fiale
            drehkoerper(m, x, y, [(.34, 7.7), (.34, 8.1), (.21, 8.25), (.21, 11.0), (.30, 11.08), (.30, 11.3), (.21, 11.4), (.21, 12.1), (.32, 12.3), (.32, 12.5)], 8, hell)
            pyramide(m, S, 0, 0, .16, .16, 15.7, 16.6, f)
        else:  # Zapfen, oben eine Kreuzblume
            drehkoerper(m, x, y, [(.02, 11.95), (.13, 12.1), (.20, 12.3), (.14, 12.45), (.25, 12.65), (.25, 12.8)], 8, f)
            pyramide(m, S, 0, 0, .16, .16, 15.7, 15.95, f)
            kreuzblume(m, S, 0, 0, 15.5, .48, f)
        quader(m, S, -.16, .16, -.16, .16, 12.4, 15.7, f)
        for z in (13.25, 14.2, 15.1):
            quader(m, S, -.24, .24, -.24, .24, z, z + .16, f, boden=True)


def suedportal(m, mf):
    """Südportal: flacher Bogen in einer tiefen Nische, darüber das Maßwerkfenster, davor die Freitreppe, daneben das Kriegerdenkmal"""
    f, stufe = '#C4B9A2', '#B5AC9C'
    p, q = (112.8, -846.9), (129.3, -846.9)
    x, d = 117.55 - p[0], 126.0 - p[0]
    nische = stich(3.6, 7.1, 12.9, 13.95, 10)
    innen = [(-1.1, 7.1), (1.1, 7.1), (1.1, 9.1), (.95, 9.5), (.53, 9.78), (0, 9.95), (-.53, 9.78), (-.95, 9.5), (-1.1, 9.1)]
    R, l = mauer(m, mf, p, q, 21.4, [(117.55, 2.75, 14.75, 16.7, 19., 4, {'schraege': .42, 'tief': .6, 'saum': .22})], loecher=[[(x + a, z) for a, z in nische], [(d + a, z) for a, z in innen]])
    traufe(m, R, 0, l, 21.3)
    for a, b in ((0, x - 2.65), (x + 2.65, l)):
        leiste(m, R, a, b, 10.6, .24, .14, STEIN)
    for a, b in ((0, x - 2.65), (x + 2.65, d - 1.35), (d + 1.35, l)):
        quader(m, R, a, b, 0, .1, FUSS, 7., SOCKEL)
    F = versetzt(R, x)
    laibung(m, F, nische, .06, nische, -1.1, f)
    laibung(m, F, stich(4.0, 6.9, 12.95, 14.25, 10), .06, nische, .06, f)
    lochwand(m, F, nische, [], -1.1, '#B7AD99')
    halb = kielbogen(0, 12.55, 1.46, 11.75, 5)
    tuer = [(-1.46, 7.1), (1.46, 7.1)] + halb[::-1] + [(-a, z) for a, z in halb[1:]]
    lochwand(m, F, tuer, [], -1.03, TOR)
    band(m, F, tuer[1:] + tuer[:1], .26, -.98, f)
    tafel(m, F, -.03, .03, 7.1, 12.35, -1.0, '#1E1A17')
    for s in (-1, 1):
        for z, h in ((7.4, 1.7), (9.4, 1.9)):
            tafel(mf, F, s * .73 - .5, s * .73 + .5, z, z + h, -1.0, '#4A413A')
        quader(m, F, s * 1.7 - .08, s * 1.7 + .08, -1.1, -.7, 7.1, 12.8, f)
        a = s * 2.2  # Fialen neben dem Portal, unten ein Bündel von Diensten
        quader(m, F, a - .42, a + .42, 0, .55, FUSS, 7.55, f)
        for e, t in ((-.25, .34), (0, .44), (.25, .34)):
            quader(m, F, a + e - .09, a + e + .09, 0, t, 7.5, 10.4, f)
        koerper(m, F, [(a - .30, 10.3), (a + .30, 10.3), (a + .42, 10.95), (a - .42, 10.95)], 0, .5, f)
        quader(m, F, a - .13, a + .13, 0, .26, 10.9, 14.7, f)
        for z, h, b, t in ((12.7, .3, .32, .44), (13.6, .16, .22, .34), (14.6, .2, .26, .38), (16., .15, .18, .30)):
            quader(m, F, a - b, a + b, 0, t, z, z + h, f, boden=True)
        quader(m, F, a - .10, a + .10, 0, .22, 14.8, 16.3, f)
        pyramide(m, F, a, .11, .10, .11, 16.3, 16.8, f)
        for v in (0, 1.85):  # hängende Zierbögen vor dem Fenster, dazwischen Kreuzblumen
            band(m, F, [(s * (v + (.8 - v) * math.sin(w)), 14.22 + .68 * (1 - math.cos(w))) for w in np.linspace(0, math.pi / 2, 6)], .13, .16, f)
        for b, t, z, y in ((.05, .20, 14.85, 15.7), (.13, .26, 15.1, 15.25), (.21, .32, 15.5, 15.72)):
            quader(m, F, s * .8 - b, s * .8 + b, 0, t, z, y, f, boden=True)
    # Freitreppe: oben sieben Stufen, Absatz, unten noch einmal sieben
    for k in range(7):
        quader(m, F, -2.1 - .1 * k, 2.15 + .1 * k, 0, .45 + .33 * k, FUSS, 7.08 - .137 * k, stufe)
    for k in range(8):
        quader(m, F, -2.85, 2.95, 0, 3.6 + .32 * k, FUSS, 6.25 - .165 * k, stufe)
        quader(m, F, 2.9, 3.85, 2.2, 3.6 + .32 * k, FUSS, 6.25 - .165 * k, stufe)
    for a, b in ((-1.8, -2.7), (1.85, 3.7), (-.1, -.1), (.15, .15)):
        for u, o in (((a, .35, 7.05), ((a + 2 * b) / 3, 2.45, 6.22)), ((b, 3.5, 6.22), (b, 5.65, 5.05))):
            u, o, h = np.array(F.p(*u)), np.array(F.p(*o)), np.array((0, 0, .95))
            for i, j in ((u, u + h), (o, o + h), (u + h, o + h)):
                stange(mf, i, j, .03)
    # Stützmauer vor dem Denkmal, das Gelände fällt dort zur Straße hin ab
    for a, b, t, n in ((8.65, 8.95, 2.2, 3.8), (8.65, l, 3.7, 4.1)):
        quader(m, R, a, b, t, n, FUSS, 6.08, '#A79F8F')
        quader(m, R, a - .05, b, t, n + .07, 6.08, 6.2, '#8F8779', boden=True)
    # Kriegerdenkmal: Nische unter einem Kielbogen, daneben die Namenstafeln
    D = versetzt(R, d)
    haube = [(1.42, 7.1), (1.42, 9.25), (1.22, 9.52), (.8, 9.78), (.35, 9.95), (0, 10.25), (-.35, 9.95), (-.8, 9.78), (-1.22, 9.52), (-1.42, 9.25), (-1.42, 7.1)]
    lochwand(m, D, haube + [innen[0]] + innen[:0:-1], [], .32, f)
    for (a, z), (b, y) in zip(haube, haube[1:]):
        m.flaeche([D.p(a, .32, z), D.p(a, 0, z), D.p(b, 0, y), D.p(b, .32, y)], f)
    laibung(m, D, innen, .32, innen, -.45, f)
    lochwand(m, D, innen, [], -.45, '#A89D88')
    knauf(m, D, 0, .16, 10.15, .48, f)
    quader(m, D, -1.5, 1.5, 0, .95, FUSS, 7.12, f)
    quader(m, D, -1.09, 1.09, -.4, .55, 7.1, 7.58, f)
    reiter(mf, D, 7.58, '#CFC5AF', '#7F7462')
    for s in (-1, 1):
        for k in range(6):
            scheibe(mf, D, s * 1.26, 7.42 + .31 * k, .11, .35, '#A89D88', 8)
    for a, b in ((-2.06, .85), (1.5, .78), (2.3, .78)):
        T = versetzt(D, a)
        blatt(m, T, bogenrund(b, 7.15, 9.1), .12, '#A59A88')
        quader(mf, T, -.13, .13, 0, .08, 9.33, 9.39, '#4A4640', boden=True)
        quader(mf, T, -.03, .03, 0, .08, 9.22, 9.5, '#4A4640', boden=True)
        for k in range(11):
            tafel(mf, T, -b * .38, b * .38, 7.35 + .13 * k, 7.39 + .13 * k, .14, '#8C8170')
    strebe(m, R, 121.65 - p[0], 1.45, [(2.1, 10.6), (1.95, 16.7), (1.65, 18.9)], 20.6, 10.6, haube=1.1, sockel=(7., SOCKEL))
    quader(m, R, .75, .89, 0, .16, 7., 20.6, RINNE)


# Pferd und Reiter nach einem Foto des Reliefs abgezeichnet: (nach rechts, nach oben) in Metern
PFERD = [(-.28, .02), (-.18, .02), (-.20, .15), (-.19, .33), (-.18, .48), (-.14, .60), (-.03, .59), (.13, .66), (.28, .70), (.37, .65), (.43, .51), (.44, .38), (.42, .23), (.37, .06), (.43, .05), (.48, .23), (.54, .40), (.61, .44),
         (.66, .28), (.67, .15), (.65, .03), (.74, .03), (.73, .18), (.75, .35), (.70, .48), (.63, .61), (.65, .78), (.66, .87), (.70, .70), (.72, .54), (.86, .53), (.85, .70), (.82, .84), (.77, .96), (.67, 1.03), (.58, 1.06), (.48, 1.08), (.31, 1.08),
         (.24, 1.10), (.22, 1.16), (.16, 1.17), (.16, 1.25), (.17, 1.36), (.13, 1.45), (.09, 1.50), (.10, 1.56), (.09, 1.63), (.03, 1.67), (-.05, 1.67), (-.10, 1.62), (-.11, 1.56), (-.08, 1.54), (-.05, 1.48), (-.02, 1.45), (-.03, 1.37), (-.02, 1.29),
         (-.06, 1.22), (-.17, 1.22), (-.21, 1.19), (-.26, 1.12), (-.37, 1.22), (-.49, 1.31), (-.61, 1.35), (-.74, 1.32), (-.82, 1.34), (-.80, 1.29), (-.78, 1.22), (-.82, 1.05), (-.84, .96), (-.81, .90), (-.74, .89), (-.66, .94), (-.58, 1.00),
         (-.52, .94), (-.47, .85), (-.42, .75), (-.37, .65), (-.31, .53), (-.27, .40), (-.25, .25), (-.27, .13)]
REITER = [(-.15, .57), (.06, .57), (.06, .70), (.03, .85), (.13, 1.00), (.16, 1.25), (.17, 1.36), (.13, 1.45), (.09, 1.50), (-.02, 1.46), (-.03, 1.37), (-.02, 1.29), (-.06, 1.22), (-.17, 1.22), (-.20, 1.15), (-.04, 1.13), (-.08, 1.02), (-.05, .87), (-.03, .68), (-.15, .61)]


def reiter(m, R, z, farbe, dunkel):
    """Relief in zwei Schichten: das Pferd und davor der Reiter"""
    k = 1.2
    for umriss, n in ((PFERD, -.05), (REITER, .06)):
        u = [(k * a, z + k * h) for a, h in umriss]
        lochwand(m, R, u, [], n, farbe)
        for (a, h), (b, y) in zip(u, u[1:] + u[:1]):
            m.flaeche([R.p(a, n, h), R.p(a, -.45, h), R.p(b, -.45, y), R.p(b, n, y)], farbe)
    for n, breit, zug in ((-.42, .04, ((.64, 1.72), (.20, 1.25))), (-.42, .04, ((-.44, .59), (-.78, .16))), (-.03, .025, ((-.18, 1.17), (-.42, .98), (-.62, .97), (-.78, 1.02))),
                          (-.03, .025, ((-.82, 1.05), (-.70, 1.08), (-.62, 1.30))), (.08, .03, ((-.10, 1.57), (.10, 1.57))), (-.03, .03, ((-.12, .82), (.24, .80), (.24, 1.05)))):
        band(m, R, [(k * a, z + k * h) for a, h in zug], breit, n, dunkel)


# ---------------------------------------------------------------- Westfront
def westfront(m, mf):
    R = an(112.8, -831.2, 180)
    fenster = gotisch(m, mf, R, 0, 3.2, 25.3, 33.6, 37.0, 6, .62, .7, riegel=30.3)
    ziergiebel(m, mf, R, fenster)
    for s in (1, -1):  # Seitenschiffe, Treppentürme und Pfeiler, südlich gespiegelt
        y = lambda d: -831.2 + s * d
        ende, hoch = (15.2, 22.05) if s > 0 else (15.7, 21.8)
        d = [(-s * 7.85, FUSS), (-s * ende, FUSS), (-s * ende, hoch), (-s * 7.85, 28.95)]
        blatt(m, R, d if s < 0 else d[::-1], 0, WEISS)
        krone(m, R, sorted([(-s * ende, hoch), (-s * 7.85, 28.95)]), -.5, .15, VERWITTERT)
        band(m, R, sorted([(-s * ende, hoch - .12), (-s * 7.85, 28.83)]), .24, .15, VERWITTERT)
        S, l = wand(*((113.3, y(ende)), (113.3, y(7.85)))[::-s])  # Rückseite über dem Dach
        a, b = (28.95, hoch)[::s]
        blatt(m, S, [(0, a - 1.2), (l, b - 1.2), (l, b), (0, a)], 0, WEISS)
        turm_ = [(115.2, y(7.8)), (114.1, y(9.1)), (112.2, y(9.1)), (111.2, y(8.0)), (111.2, y(6.2)), (112.8, y(5.6))][::s]
        for p, q in zip(turm_, turm_[1:]):
            S, l = wand(p, q)
            tafel(m, S, 0, l, FUSS, 36.9, 0, WEISS)
            quader(m, S, -.05, l + .05, -.1, .24, 36.55, 36.9, STEIN, boden=True)
        S, l = wand(*((112.2, y(9.1)), (111.2, y(8.0)))[::s])
        for z in (22.5, 28.6, 33.4):
            tafel(m, S, l / 2 - .14, l / 2 + .14, z, z + .75, .04, DUNKEL)
        # geschwungene Kupferhaube, ihr First läuft schräg von der Kreuzblume zum Giebel
        aussen, innen, hinten = (111.5, y(7.0), 39.2), (112.9, y(5.5), 39.3), (115.2, y(5.5), 39.3)
        lagen = []
        for g, h in ((0, 0), (.30, .12), (.58, .36), (.80, .68), (1, 1)):
            unten = [(113. + (px - 113.) * 1.1, y(7.2) + (py - y(7.2)) * 1.1) for px, py in turm_]
            lagen.append([(e[0] + (o[0] - e[0]) * g, e[1] + (o[1] - e[1]) * g, 36.9 + (o[2] - 36.9) * h) for e, o in zip(unten, ([aussen] * 5 + [innen])[::s])])
        for u, o in zip(lagen, lagen[1:]):
            for i in range(5):
                m.flaeche([u[i], u[i + 1], o[i + 1], o[i]][:3 if math.dist(o[i], o[i + 1]) < .01 else 4], KUPFER)
            dach(m, [u[0 if s > 0 else 5], o[0 if s > 0 else 5], hinten], KUPFER)
        dach(m, [aussen, innen, hinten], KUPFER)
        kreuzblume(m, an(*aussen[:2], 180), 0, 0, 39.0, .55)
        strebe(m, an(111.2, y(7.1), 180), 0, 1.75, [(1.4, 29.9)], 31.5)
        W = an(112.8, y(ende), 135 if s > 0 else -135)
        strebe(m, W, 0, 1.45, [(2.1, 10.7), (1.95, 15.4), (1.7, 18.8)], 20.8, 10.7, haube=1.1)


# ---------------------------------------------------------------- Querhaus und Chor
def querhaus(m, nord, sued):
    schlank = {'schraege': .64, 'tief': .55}
    # Norden: die Schauseite zum Ulrichsplatz
    R, l = mauer(m, nord, (182.4, -805.9), (167.1, -805.9), 36.9, [(178.4, 1.65, 24.4, 32.8, 34.6, 3, schlank), (171.9, 1.65, 19.4, 32.8, 34.6, 3, schlank), (171.8, 1.3, 11.8, 13.4, 14.5, 2, {'schraege': .35})])
    leiste(m, R, 0, l, 16.6, .24, .14, STEIN)
    for x in (167.85, 175.2, 181.6):
        strebe(m, R, 182.4 - x, 1.35, [(1.75, 27.4), (1.2, 33.7)], 35.7, 16.6, haube=0)
    ziergiebel(m, nord, an(175.1, -805.9, 90))
    R, l = mauer(m, nord, (167.1, -805.9), (167.1, -823.4), TRAUFE, [(-813.6, 1.65, 23.5, 32.2, 34.0, 3, schlank)])
    traufe(m, R, .5, l, TRAUFE)
    # Süden: zwei Fenster, daneben die Wand mit der Sonnenuhr
    R, l = mauer(m, sued, (166.9, -846.8), (183.7, -846.8), 36.9, [(173.0, 1.65, 18.2, 32.0, 34.3, 3, schlank), (177.2, 1.65, 18.2, 32.0, 34.3, 3, schlank)])
    strebe(m, R, 1.0, 1.5, [(2.1, 26.5), (1.6, 33.2)], 35.4, 12.3, haube=0)
    ziergiebel(m, sued, an(175.1, -846.8, -90))
    R, l = mauer(m, sued, (166.9, -839.1), (166.9, -846.8), TRAUFE)
    traufe(m, R, 0, l - .5, TRAUFE)
    # Dach mit den Kehlen zu Langhaus, Chor und Nordkapelle
    dach(m, [(166.5, -806.4, TRAUFE), (175.1, -806.4, FIRST), (175.1, -831.2, FIRST), (166.5, -823.0, TRAUFE)])
    dach(m, [(166.5, -846.3, TRAUFE), (175.1, -846.3, FIRST), (175.1, -831.2, FIRST), (166.5, -839.5, TRAUFE)])
    ost = lambda x: FIRST - 1.42 * (x - 175.1)
    dach(m, [(175.1, -806.4, FIRST), (175.1, -811.7, FIRST), (177.0, -811.7, 45.2), (182.33, -806.4, ost(182.33))])
    dach(m, [(175.1, -811.7, FIRST), (175.1, -831.2, FIRST), (181.55, -825.1, ost(181.55)), (181.55, -815.9, ost(181.55)), (177.0, -811.7, 45.2)])
    dach(m, [(175.1, -831.2, FIRST), (175.1, -846.3, FIRST), (181.3, -846.3, ost(181.3)), (181.3, -837.15, ost(181.3))])


def suedkapelle(m, mf):
    """Anbau südlich des Chors mit der großen Sonnenuhr und dem Treppenturm daneben"""
    R, l = mauer(m, mf, (183.7, -846.8), (192.3, -846.8), 36.0)
    quader(m, R, 0, l, .02, .4, 35.72, 35.98, RINNE, boden=True)
    sonnenuhr(m, mf, versetzt(R, 186.1 - 183.7))
    quader(m, R, 5.92, 6.08, 0, .2, 12, 35.8, RINNE)
    # Ostgiebel
    S = an(192.3, -846.8, 0)
    schmal = {'schraege': .5, 'tief': .6}
    auf = [gotisch(m, mf, S, 3.4, 1.15, 23.2, 31.4, 33.0, 2, **schmal), gotisch(m, mf, S, 3.4, 1.1, 14.6, 18.2, 19.6, 2, **schmal)]
    lochwand(m, S, [(0, FUSS), (8.3, FUSS), (8.3, 36.5), (9.65, 39.07), (6.1, 44.2), (0, 36.0)], auf, 0, WEISS)
    blatt(m, versetzt(S, 4.75), spitz(1.3, 37.0, 38.3, 39.3), .05, STEIN)
    blatt(m, versetzt(S, 4.75), spitz(.85, 37.25, 38.25, 38.95), .09, DUNKEL)
    tafel(m, S, 4.52, 5.08, 39.55, 40.1, .05, STEIN)
    tafel(m, S, 4.64, 4.96, 39.67, 39.98, .09, DUNKEL)
    for a, z in ((5.7, 41.0), (7.3, 38.7)):
        scheibe(m, S, a, z, .42, .05, STEIN, 8)
        scheibe(m, S, a, z, .26, .09, DUNKEL, 8)
    W, _ = wand((181.3, -837.15), (181.3, -844.5))
    blatt(m, W, [(0, 38.9), (7.35, 38.9), (3.55, 44.2)], 0, WEISS)
    dach(m, [(181.2, -840.7, 44.15), (192.3, -840.7, 44.15), (192.3, -846., 37.46), (181.2, -846., 37.46)])
    dach(m, [(183.7, -846., 37.46), (192.3, -846., 37.46), (192.3, -847.2, 35.95), (183.7, -847.2, 35.95)])
    # Kleiner Aufbau mit Pultdach zwischen Südgiebel und Kapellendach. Er fehlt im amtlichen Modell, die Fotos zeigen ihn deutlich.
    blatt(m, an(181.4, -846.5, -90), [(0, 36.5), (2.3, 36.5), (2.3, 40.03), (0, 41.55)], 0, WEISS)
    blatt(m, an(183.7, -846.5, 0), [(0, 36.4), (2.47, 39.95), (0, 40.03)], 0, '#BC8872')
    blatt(m, an(181.4, -842.7, 180), [(0, 41.55), (1.8, 38.9), (3.8, 38.9), (3.8, 41.55)], 0, WEISS)
    dach(m, [(181.3, -846.65, 41.6), (184.0, -846.65, 39.83), (184.0, -844.0, 39.83), (181.3, -842.7, 41.6)])
    quader(m, an(184.0, -845.3, 0), -1.38, 1.3, -.35, 0, 39.53, 39.82, RINNE, boden=True)
    dach(m, [(181.2, -840.7, 44.15), (192.3, -840.7, 44.15), (192.3, -837.15, 39.07), (181.2, -837.15, 39.07)])
    strebe(m, an(192.3, -846.8, -45), 0, 1.9, [(1.5, 22.9)], 24.3, 12.3)
    # Treppenturm mit Lichtschlitzen
    ecken = [(192.3, -840.3), (193.1, -840.3), (194.0, -839.4), (194.0, -838.5)]
    for p, q in zip(ecken, ecken[1:]):
        S, l = wand(p, q)
        tafel(m, S, 0, l, FUSS, 36.9, 0, WEISS)
        quader(m, S, -.06, l + .06, -.1, .25, 36.5, 36.95, STEIN, boden=True)
        dach(m, [(*S.p(-.06, .3, 0)[:2], 36.95), (*S.p(l + .06, .3, 0)[:2], 36.95), (192.4, -838.6, 38.6)], RINNE)
    S, l = wand(*ecken[1:3])
    for k in range(8):
        tafel(m, S, l / 2 - .16, l / 2 + .16, 15.6 + 2.65 * k, 16.4 + 2.65 * k, .04, DUNKEL)
    # niedrige Sakristei am Hang
    for p, q, z0, z1 in (((178., -846.8), (178., -852.7), 19.7, 15.9), ((178., -852.7), (190.4, -852.7), 15.9, 15.9), ((190.4, -852.7), (190.4, -846.8), 15.9, 19.7)):
        S, l = wand(p, q)
        blatt(m, S, [(0, FUSS), (l, FUSS), (l, z1), (0, z0)], 0, WEISS)
    S, l = wand((178., -852.7), (190.4, -852.7))
    for a in (2.4, 6.2, 10.):
        blatt(m, versetzt(S, a), bogenrund(1.5, 9.2, 12.4), .04, STEIN)
        blatt(m, versetzt(S, a), bogenrund(1.05, 9.5, 12.1), .08, GLAS)
    S = an(190.4, -849.4, 0)
    blatt(m, S, oval(.8, 1.2, 16.9), .04, STEIN)
    blatt(m, S, oval(.5, .9, 16.9), .08, DUNKEL)
    dach(m, [(177.7, -853.1, 15.7), (190.7, -853.1, 15.7), (190.7, -846.8, 19.8), (177.7, -846.8, 19.8)])


def sonnenuhr(m, mf, R):
    """Aufgemalte Sonnenuhr: Schriftband mit den Stunden, darüber ein Sonnengesicht, darin der Spruch „Wirket, solange es Tag ist“"""
    rot, falte, gold, tinte, zs = '#A05D51', '#7A4238', '#D9B368', '#5B5650', 31.2
    kreis = lambda r, w: (r * math.cos(math.radians(w)), zs + r * math.sin(math.radians(w)))
    band(m, R, [kreis(2.68, 163 + 214 * i / 28) for i in range(29)], .65, .03, rot)
    for umriss, n, f in (([(-2.62, 31.6), (-2.1, 31.75), (-2.1, 32.3), (-2.5, 32.1)], .05, falte), ([(-2.68, 31.95), (-2., 32.15), (-1.95, 32.95), (-2.62, 32.75)], .07, rot),
                         ([(2.05, 31.9), (2.6, 31.75), (2.6, 32.4), (2., 32.55)], .05, falte), ([(1.95, 32.45), (2.6, 32.3), (2.62, 33.), (2.72, 33.7), (2.35, 33.42), (1.95, 33.62), (1.9, 33.)], .07, rot)):
        lochwand(m, R, umriss, [], n, f)  # aufgerollte Enden
    for text, w in (('VII', 182), ('VIII', 204), ('IX', 221), ('X', 239), ('XI', 253), ('XII', 268), ('I', 281), ('II', 294), ('III', 308), ('IIII', 324), ('V', 343), ('VI', 365)):
        schrift(m, R, text, kreis(2.88, w)[1], .4, .06, '#F1E6D6', kreis(2.88, w)[0], w + 90)
    scheibe(m, R, 0, 32.2, 1.1, .03, '#93A7BD', 24)
    for k in range(16):  # abwechselnd gerade und geflammte Strahlen
        strahl = [(.58, -.17), (.82, -.10 + .12 * (k % 2)), (1.07, .10 * (k % 2)), (.82, .10 + .12 * (k % 2)), (.58, .17)]
        lochwand(m, R, [(r * math.cos(w), 32.2 + r * math.sin(w)) for r, w in ((r, math.pi * k / 8 + e) for r, e in strahl)], [], .05, gold)
    scheibe(m, R, 0, 32.2, .64, .08, '#DDB55F', 20)
    for zug in (((-.32, 32.36), (-.2, 32.42), (-.08, 32.36)), ((.08, 32.36), (.2, 32.42), (.32, 32.36)), ((-.04, 32.34), (-.09, 32.06), (.06, 32.06)), ((-.17, 31.86), (0, 31.80), (.17, 31.86))):
        band(mf, R, zug, .045, .11, tinte)
    for a in (-.2, .2):
        scheibe(mf, R, a, 32.32, .05, .11, tinte, 6)
    for i, c in enumerate('1601 1990'):
        schrift(mf, R, c, 33.62 + .012 * (16 - (i - 4) ** 2), .27, .05, tinte, .24 * (i - 4), -5 * (i - 4))
    scheibe(mf, R, 0, 33.95, .07, .05, tinte, 4)
    for text, z in (('WIRKET-', 30.5), ('SOLANGE ES', 29.85), ('TAG IST', 29.2)):
        schrift(mf, R, text, z, .43, .05, tinte)
    spitze = R.p(-.55, .95, 29.3)  # Schattenstab mit zwei Streben
    for a, z in ((-.9, 31.4), (-1.75, 29.6), (.35, 29.5)):
        stange(mf, R.p(a, 0, z), spitze, .025)
    band(mf, R, [(-.88, 31.3), (-.8, 23.3)], .03, .05, tinte)


# Striche der Zeichen in einem Feld von 1 x 1
STRICHE = {
    'W': [((0, 1), (.25, 0), (.5, .8), (.75, 0), (1, 1))], 'I': [((.5, 0), (.5, 1))], 'R': [((0, 0), (0, 1), (.8, .9), (.8, .6), (0, .5), (.9, 0))], 'K': [((0, 1), (0, 0)), ((.85, 1), (0, .45), (.9, 0))],
    'E': [((.8, 1), (0, 1), (0, 0), (.8, 0)), ((0, .5), (.65, .5))], 'T': [((0, 1), (1, 1)), ((.5, 1), (.5, 0))], 'S': [((.85, .9), (.1, .95), (.1, .55), (.85, .45), (.85, .05), (.05, .1))], 'O': [((.1, .1), (.9, .1), (.9, .9), (.1, .9), (.1, .1))],
    'L': [((0, 1), (0, 0), (.8, 0))], 'A': [((0, 0), (.45, 1), (.9, 0)), ((.2, .35), (.7, .35))], 'N': [((0, 0), (0, 1), (.9, 0), (.9, 1))], 'G': [((.9, .85), (.1, .95), (.1, .05), (.9, .05), (.9, .45), (.5, .45))],
    'V': [((0, 1), (.5, 0), (1, 1))], 'X': [((0, 0), (1, 1)), ((0, 1), (1, 0))], '-': [((.1, .5), (.9, .5))],
    '1': [((.3, .8), (.55, 1), (.55, 0))], '6': [((.8, 1), (.1, .6), (.1, 0), (.8, 0), (.8, .45), (.1, .45))], '0': [((.1, 0), (.8, 0), (.8, 1), (.1, 1), (.1, 0))], '9': [((.1, 0), (.8, .4), (.8, 1), (.1, 1), (.1, .55), (.8, .55))],
    '8': [((.1, 0), (.85, 0), (.85, .5), (.1, .5), (.1, 0)), ((.17, .5), (.17, 1), (.78, 1), (.78, .5))],
}


def schrift(m, R, text, z, h, n, farbe, a=0., dreh=0.):
    """Großbuchstaben und Ziffern, mittig um a, Grundlinie bei z, gedreht um dreh Grad"""
    breit = [h * {'I': .42, ' ': .55, 'W': 1.1, '1': .62}.get(c, .82) for c in text]
    x, y, i = math.cos(math.radians(dreh)), math.sin(math.radians(dreh)), -sum(breit) / 2
    for c, b in zip(text, breit):
        for zug in STRICHE.get(c, ()):
            p = [(i + .12 * h + u * (b - .24 * h), v * h) for u, v in zug]
            band(m, R, [(a + u * x - v * y, z + u * y + v * x) for u, v in p], h * .13, n, farbe)
        i += b


def chor(m, mf):
    ecken = [(203.0, -838.5), (207.1, -834.4), (207.1, -828.3), (203.0, -824.1)]
    hoch = (13.4, 31.8, 34.1, 3, {'riegel': 24.2, 'schraege': .60, 'tief': .6})
    seiten = [((194.0, -838.5), ecken[0], [(195.38, 1.75, *hoch[:4], {**hoch[4], 'schraege': .30, 'saum': .14}), (200.1, 2.05, *hoch)])]
    seiten += [(p, q, [(None, 2.05, *hoch)]) for p, q in zip(ecken, ecken[1:])]
    seiten.append((ecken[3], (192.8, -824.1), [(200.1, 2.05, *hoch)]))
    for p, q, fenster in seiten:
        R, l = mauer(m, mf, p, q, 36.4, fenster)
        traufe(m, R, -.1, l + .1, 36.4, .46)
        leiste(m, R, 0, l, 12.35, .26, .16, STEIN)
        tafel(m, R, 0, l, FUSS, 8.0, .05, SOCKEL)
    stufen = [(1.95, 27.3), (1.45, 33.6)]
    for x, y, w in ((197.4, -838.5, -90), (197.4, -824.1, 90), (*ecken[0], -67.5), (*ecken[1], -22.5), (*ecken[2], 22.5), (*ecken[3], 67.5)):
        strebe(m, an(x, y, w), 0, 1.42, stufen, 35.7, 12.35, haube=0)
    f, k = (199.9, -831.25, FIRST), [(203.2, -838.95), (207.55, -834.6), (207.55, -828.1), (203.2, -823.65)]
    z = 36.4
    dach(m, [(175.1, -831.2, FIRST), f, (*k[3], z), (183.2, -823.65, z)])
    for p, q in zip(k, k[1:]):
        dach(m, [f, (*p, z), (*q, z)])
    s = lambda y: FIRST - (y + 831.2) / (-838.95 + 831.2) * (FIRST - z)
    dach(m, [(175.1, -831.2, FIRST), (181.25, -837.15, s(-837.15)), (192.35, -837.15, s(-837.15)), (192.35, -831.2, FIRST)])
    dach(m, [(192.35, -831.2, FIRST), (192.35, -838.95, z), (*k[0], z), f])
    kugelkreuz(m, 199.9, -831.25, FIRST, 1.6, 2.2)
    G = an(198.95, -836.1, -90)  # kleines Dachfenster
    quader(m, G, -.45, .45, -1.3, .15, 40.4, 41.25, '#8F8979')
    tafel(m, G, -.33, .33, 40.62, 41.12, .18, GLAS)
    # Treppentürmchen in der Ecke zwischen Chor und Turm
    drehkoerper(m, 194.1, -823.3, [(1.05, FUSS), (1.05, 37.0)], 10, WEISS)
    drehkoerper(m, 194.1, -823.3, [(1.05, 36.8), (1.25, 37.0), (1.25, 37.2), (1.35, 37.7), (1.2, 38.4), (.7, 39.0), (.25, 39.6), (.06, 40.4)], 10, KUPFER, cols=[STEIN, STEIN] + [KUPFER] * 5)
    S = an(194.1 + 1.0 * math.cos(math.radians(36)), -823.3 + 1.0 * math.sin(math.radians(36)), 36)
    for i in range(7):
        tafel(m, S, -.13, .13, 16.5 + 2.9 * i, 17.2 + 2.9 * i, .06, DUNKEL)


def nordkapelle(m, mf):
    """Kapelle nordöstlich am Turm, mit achteckiger Ostkapelle, Treppenturm und niedrigem Anbau"""
    ecken = [(192.8, -816.2), (195.0, -814.0), (195.0, -809.4), (191.7, -806.0), (182.2, -806.0)]
    hoch = (32.8, 34.5, 3, {'schraege': .60, 'tief': .55})
    fenster = [[(None, .95, 20.6, *hoch[:3], {'schraege': .35, 'saum': .2})], [(None, 1.5, 23.2, *hoch)], [(None, 1.55, 20.6, *hoch)], [(188.95, 1.65, 20.6, *hoch), (184.1, 1.65, 20.6, *hoch), (184.0, 1.2, 11.7, 13.5, 14.7, 2, {'schraege': .35})]]
    for p, q, f in zip(ecken, ecken[1:], fenster):
        R, l = mauer(m, mf, p, q, 36.6, f)
        traufe(m, R, -.1, l + .1 if q[0] > 183 else l - 1.1, 36.55, .46)
        leiste(m, R, 0, l, 16.6, .24, .14, STEIN)
    for x, y, w in ((186.25, -806.0, 90), (*ecken[3], 67.5), (*ecken[2], 22.5), (*ecken[1], -22.5)):
        strebe(m, an(x, y, w), 0, 1.38, [(1.75, 27.4), (1.25, 33.7)], 35.7, 16.6, haube=0)
    g, z = (189.8, -811.7, 45.2), 36.5
    k = [(191.95, -817.8), (195.45, -814.2), (195.45, -809.2), (191.95, -805.55)]
    dach(m, [(177.0, -811.7, 45.2), g, (*k[3], z), (183.15, -805.55, z)])
    dach(m, [(177.0, -811.7, 45.2), g, (*k[0], z), (183.15, -817.8, z)])
    for p, q in zip(k, k[1:]):
        dach(m, [g, (*p, z), (*q, z)])
    kugelkreuz(m, *g, 1.1, 1.3)
    # achteckige Ostkapelle
    cx, cy, r = 197.9, -811.6, 3.75
    bogen_ = [(195.0, cy - r)] + [(cx + r * math.cos(w), cy + r * math.sin(w)) for w in (math.radians(-90 + 45 * i) for i in range(5))] + [(195.0, cy + r)]
    for i, (p, q) in enumerate(zip(bogen_, bogen_[1:])):
        R, l = wand(p, q)
        tafel(m, R, 0, l, FUSS, 16.2, 0, WEISS)
        leiste(m, R, -.03, l + .03, 15.6, .6, .22, STEIN)
        leiste(m, R, 0, l, 10.2, .2, .08, STEIN)
        if 0 < i < 5:
            blatt(m, versetzt(R, l / 2), bogenrund(.8, 11.2, 14.8, 5), .04, STEIN)
            blatt(m, versetzt(R, l / 2), bogenrund(.5, 11.5, 14.5, 5), .08, GLAS)
        a, b = [(cx + (x - cx) * 1.1 if x > 195.01 else x, cy + (y - cy) * 1.1, 16.15) for x, y in (p, q)]
        dach(m, [a, b, (max(195., min(p[0], q[0], 197.4)), cy, 20.8)] if p[0] > 195.01 and q[0] > 195.01 else [a, b] + [(197.4, cy, 20.8), (195.0, cy, 20.8)][::1 if p[0] < q[0] else -1])
    # Lücke zwischen Apsis und Chor
    p, q = (197.0, -823.9), (197.0, -815.0)
    R, l = wand(p, q)
    tafel(m, R, 0, l, FUSS, 11.4, 0, WEISS)
    dach(m, [(197.3, -824.0, 11.3), (197.3, -815.0, 11.3), (192.8, -815.0, 13.4), (192.8, -824.0, 13.4)])
    # runder Treppenturm mit Zwiebel vor dem Querhaus
    x, y = 180.1, -805.0
    drehkoerper(m, x, y, [(2.2, FUSS), (2.2, 18.3), (2.45, 18.4), (2.45, 18.8), (2.6, 18.9), (2.6, 19.1)], 14, WEISS, cols=[WEISS, STEIN, STEIN, STEIN, RINNE])
    drehkoerper(m, x, y, [(2.35, 19.1), (2.62, 19.7), (2.60, 20.5), (2.2, 21.4), (1.5, 22.1), (.8, 22.8), (.35, 23.6), (.12, 24.5)], 14, KUPFER)
    kugel(m, x, y, 24.7, .24, GOLD, 8, 5)
    for w in (60, 100, 140):
        for h in (9.5, 13.0, 16.3):
            S = an(x + 2.16 * math.cos(math.radians(w)), y + 2.16 * math.sin(math.radians(w)), w)
            tafel(m, S, -.16, .16, h, h + .8, .06, DUNKEL)
    drehkoerper(m, x, y, [(2.2, 10.9), (2.32, 11.0), (2.32, 11.2), (2.2, 11.3)], 14, STEIN)


# ---------------------------------------------------------------- evangelische Ulrichskirche
def evangelisch(m, mf):
    F = an(158.85, -773.5, 90)  # Fassade, a wächst nach Westen
    g, w, fuge = PUTZGRAU, '#F4F1EA', '#CFC9BE'
    # Kirchenschiff
    west, ost = ((149.6, -775.1), (146.7, -816.0)), ((164.7, -816.0), (167.7, -775.1))
    for (p, q), z in ((west, 16.1), (ost, 16.6)):
        R, l = wand(p, q)
        tafel(m, R, 0, l, FUSS, z, 0, g)
        leiste(m, R, 0, l, z - .95, .3, .12, w)
        leiste(m, R, 0, l, z - .65, .4, .26, w)
        quader(m, R, -.03, l, .1, .42, z - .28, z - .1, RINNE, boden=True)
        for y, b, z0, z1 in ((-785.6, 1.1, 12.3, 14.9), (-791.8, 1.6, 10.3, 14.6), (-797.9, 1.6, 10.3, 14.6), (-804.0, 1.6, 10.3, 14.6)) if q == west[1] else ((-781., 1.6, 10.3, 14.6), (-787.5, 1.6, 10.3, 14.6), (-794., 1.6, 10.3, 14.6), (-800.5, 1.6, 10.3, 14.6)):
            S = versetzt(R, (y - p[1]) / R.u[1])
            barockfenster(m, mf, S, b, z0, z1, w)
    dach(m, [(149.1, -775.1, 15.75), (146.2, -816.5, 15.75), (149.8, -821.3, 18.6), (152.5, -775.1, 18.6)], ZIEGELROT)
    dach(m, [(152.5, -775.1, 18.6), (149.8, -821.3, 18.6), (156.0, -821.3, 26.8), (158.9, -775.1, 26.8)], ZIEGELROT)
    dach(m, [(168.2, -775.1, 16.25), (165.2, -816.5, 16.25), (162.3, -821.3, 19.0), (165.1, -775.1, 19.0)], ZIEGELROT)
    dach(m, [(165.1, -775.1, 19.0), (162.3, -821.3, 19.0), (156.0, -821.3, 26.8), (158.9, -775.1, 26.8)], ZIEGELROT)
    for a, z, b, y in ((152.0, 18.15, 152.5, 18.6), (152.5, 18.6, 158.9, 26.8), (165.7, 18.25, 165.1, 19.0), (165.1, 19.0, 158.9, 26.8)):
        dach(m, [(a, -775.1, z), (b, -775.1, y), (b, -774.0, y), (a, -774.0, z)], ZIEGELROT)
    tafel(m, wand((150.0, -775.1), (149.6, -775.1))[0], 0, .4, FUSS, 16.1, 0, g)
    # Fassade zum Ulrichsplatz
    quader(m, F, -8.95, 8.95, -1.6, 0, FUSS, 17.75, g)
    for z, h, t in ((17.45, .15, .14), (17.6, .28, .30), (17.88, .27, .50)):
        quader(m, F, -8.95 - t, 8.95 + t, -1.6 - t * .5, t, z, z + h, w, boden=True)
    quader(m, F, -9.48, 9.48, -1.87, .53, 18.14, 18.19, KUPFER, boden=True)
    for a in (-6.45, -3.23, 0, 3.23, 6.50):
        barockfenster(m, mf, versetzt(F, a), 1.55, 12.75, 17.2, w, ohren=True)
    for a in (-3.3, 3.3):
        S = versetzt(F, a)
        tafel(m, S, -.83, .83, 9.52, 11.15, .05, w)
        for s in (-1, 1):
            tafel(m, S, s * .83 - .1, s * .83 + .1, 10.85, 11.15, .05, w)
            tafel(m, S, s * .83 - .1, s * .83 + .1, 9.52, 9.8, .05, w)
        tafel(m, S, -.59, .59, 9.76, 10.9, .09, '#3B434A')
        for k in range(-2, 3):
            band(mf, S, [(k * .24 - .2, 9.76), (k * .24 + .2, 10.9)], .03, .12, EISEN)
            band(mf, S, [(k * .24 + .2, 9.76), (k * .24 - .2, 10.9)], .03, .12, EISEN)
    for a in (-6.65, 6.65):  # Seitentüren
        S = versetzt(F, a)
        quader(m, S, -.88, .88, 0, .12, 7.4, 10.3, w)
        tafel(m, S, -.6, .6, 7.4, 9.95, .15, TUER)
        tafel(mf, S, -.03, .03, 7.4, 9.95, .18, '#2A1B17')
        quader(m, S, -1.15, 1.15, 0, .35, 10.3, 10.5, w, boden=True)
        koerper(m, S, stich(2.2, 10.5, 10.55, 11.15, 8), 0, .28, w, w)
        koerper(m, S, stich(1.6, 10.55, 10.6, 10.95, 6), .2, .32, '#DAD5CB')
    portal_evangelisch(m, mf, F)
    # geschweifter Giebel
    rechts = [(7.5, 18.15), (7.42, 18.7), (7.3, 18.95), (7.65, 19.35), (7.76, 19.85), (7.6, 20.35), (7.2, 20.72), (6.55, 20.98), (5.9, 21.0), (5.6, 20.95), (5.1, 21.12), (4.75, 21.45), (4.45, 21.95), (4.33, 22.4), (4.3, 22.95)]
    scheibenwand(m, F, [(-7.5, 18.15)] + rechts + spiegeln(rechts)[:-1], .55, g, w, .12, KUPFER)
    for s in (-1, 1):
        relief(m, versetzt(F, s * 6.55), oval(2.34, 2.02, 19.82), .16, w)
        for r, n, f in ((.84, .19, fuge), (.77, .22, w), (.58, .25, fuge), (.51, .28, w), (.33, .31, fuge), (.27, .34, w)):
            blatt(m, versetzt(F, s * 6.55), oval(2.42 * r, 2.1 * r, 19.82), n, f)
        wulst(m, F, [(s * a, z) for a, z in ((6.4, 20.83), (5.69, 20.8), (5.01, 20.97), (4.6, 21.34), (4.27, 21.89), (4.16, 22.5))], .27, .17, w)
        koerper(m, F, ring(s * 4.43, 22.5, .42, 14), -.5, .20, w)
        for r, n, f in ((.27, .23, fuge), (.16, .26, w)):
            scheibe(m, F, s * 4.43, 22.5, r, n, f, 14)
        quader(m, F, s * 6.55 - .85, s * 6.55 + .85, 0, .2, 18.15, 18.85, w)
        # Postament mit Kugel an der Ecke
        quader(m, F, s * 8.47 - .5, s * 8.47 + .5, -1.1, -.1, 18.15, 19.0, w)
        quader(m, F, s * 8.47 - .62, s * 8.47 + .62, -1.22, .02, 19.0, 19.2, w, boden=True)
        x, y, _ = F.p(s * 8.47, -.6, 0)
        drehkoerper(m, x, y, [(.24, 19.2), (.13, 19.45), (.13, 19.55)], 8, '#A9A297')
        kugel(m, x, y, 19.88, .36, '#A9A297', 10, 6)
        # Ovalfenster
        S = versetzt(F, s * 3.18)
        tafel(m, S, -.80, .80, 19.75, 22.05, .06, w)
        for e in (-1, 1):
            tafel(m, S, e * .80 - .12, e * .80 + .12, 21.6, 22.05, .06, w)
            tafel(m, S, e * .80 - .12, e * .80 + .12, 19.75, 20.05, .06, w)
        blatt(m, S, oval(1.3, 2.05, 20.85), .10, '#D8D3CA')
        blatt(m, S, oval(1.05, 1.8, 20.85), .13, '#6E3B2F')
        blatt(m, S, [(a, z) for a, z in oval(1.05, 1.8, 20.85) if z > 20.8], .16, GLAS)
    # Uhr in einer Kartusche
    rand = [(1.26, 18.2), (1.26, 18.4), (1.1, 18.52), (1.07, 18.7), (1.14, 18.9), (1.32, 19.03), (1.46, 19.01), (1.55, 19.25), (1.43, 19.4), (1.45, 19.58), (1.57, 19.95), (1.64, 20.39), (1.6, 20.7), (1.48, 21.08), (1.26, 21.36), (1.05, 21.45), (.8, 21.44), (.6, 21.3), (.55, 21.12), (.46, 21.02), (.34, 21.04), (.22, 21.12)]
    relief(m, F, rand + spiegeln(rand), .14, w)
    for s in (-1, 1):
        koerper(m, F, ring(s * .89, 21.1, .31, 14), 0, .20, w)
        scheibe(m, F, s * .89, 21.1, .22, .23, '#D8D3CA', 12)
        koerper(m, F, ring(s * .89, 21.1, .09, 8), .2, .30, w)
    zifferblatt(m, F, 0, 19.72, 1.17, .18)
    laterne(m, mf, F, g, w, fuge)
    # Freitreppe
    for k in range(6):
        quader(m, F, -9.0 - .1 * k, 9.5 + .25 * k, 0, .8 + .38 * k, FUSS, 7.42 - .16 * k, '#A8A092')
    anbauten(m, mf, g, w)


def laterne(m, mf, F, g, w, fuge):
    """Obergesims, Schwünge und die sechseckige Laterne, die mit einer Kante nach Norden vor die Fassade tritt.
    Darunter eine geschweifte Konsole mit einer Muschel. Formen aus dem Foto, die Höhe aus dem Oberflächenmodell."""
    for z, h, t, f in ((22.93, .30, .22, w), (23.23, .57, .06, g), (23.80, .13, .20, w), (23.93, .29, .42, w), (24.22, .04, .45, KUPFER)):
        quader(m, F, -4.47 - t, 4.47 + t, -.6, t, z, z + h, f, boden=True)
    # gefächerte Schweife neben der Laterne, vier Federn übereinander
    schwung = [(4.54, 24.25), (4.54, 24.66), (4.46, 24.69), (4.33, 24.85), (3.89, 24.92), (3.83, 25.07), (3.88, 25.21), (4.02, 25.29), (3.88, 25.48), (3.58, 25.50), (3.51, 25.63), (3.54, 25.72), (3.68, 25.86),
               (3.52, 26.02), (3.30, 26.02), (3.26, 26.08), (3.30, 26.22), (3.38, 26.31), (3.27, 26.40), (2.78, 26.41), (2.59, 26.45), (2.35, 26.55), (2.1, 26.8)]
    scheibenwand(m, F, [(-4.54, 24.25)] + schwung + spiegeln(schwung)[:-1], .5, w, w, .12, KUPFER)
    for s in (-1, 1):
        rand = [(3.83, 24.70), (3.27, 24.93), (2.84, 25.2), (2.47, 25.55), (2.155, 25.91), (1.9, 26.34), (1.75, 26.75)]
        lochwand(m, F, [(s * a, z) for a, z in [(1.5, 24.7)] + rand + [(1.5, 26.75)]], [], .04, g)
        for zug in ([(3.75, 25.14), (3.4, 25.15), (2.9, 25.39), (2.47, 25.76), (2.155, 26.14), (1.9, 26.53), (1.79, 26.83)], [(3.42, 25.68), (3.18, 25.64), (2.84, 25.78), (2.47, 26.01), (2.155, 26.33), (1.83, 26.86)],
                    [(3.2, 26.16), (2.96, 26.11), (2.47, 26.31), (2.155, 26.54), (1.87, 26.89)], rand):
            band(m, F, [(s * a, z) for a, z in zug], .08, .07, fuge)
        for r, n, f in ((.33, .22, w), (.22, .25, fuge), (.12, .28, w)):
            scheibe(m, F, s * 2.1, 27.0, r, n, f, 12)
        koerper(m, F, ring(s * 2.1, 27.0, .33, 12), -.5, .21, w)

    cx, cy, halb, vorn, seite = 158.85, -774.15, 1.75, 1.75, .86  # halbe Breite, Abstand der vorderen Kante und der Seitenkanten von der Mitte
    lage = lambda b, v, s, z: [(cx + x, cy + y, z) for x, y in ((b, -s), (b, s), (0, v), (-b, s), (-b, -s), (0, -v))]

    def mantel(lagen, farbe):
        for u, o in zip(lagen, lagen[1:]):
            for i in range(6):
                k = (i + 1) % 6
                m.flaeche([u[i], u[k], o[k], o[i]], farbe)

    def gesims(profil, farbe):
        """Umlaufendes Profil: Abstand von der Wand, Höhe"""
        mantel([lage(halb + t, vorn + 1.12 * t, seite + .61 * t, z) for t, z in profil], farbe)

    # Konsole: unten schmal an der Wand, oben so breit wie die Laterne
    konsole = [(.46, 21.15), (.55, 21.41), (.68, 21.72), (.95, 22.1), (1.17, 22.37), (1.385, 22.64), (1.6, 22.84), (1.75, 22.95)]
    v, s = vorn + cy + 773.5, seite + cy + 773.5
    kante = lambda h: [(-h, 0), (-h, s * h / halb), (0, v * h / halb), (h, s * h / halb), (h, 0)]
    for (h0, z0), (h1, z1) in zip(konsole, konsole[1:]):
        for (a, n), (b, o), (c, p), (d, q) in zip(kante(h0), kante(h0)[1:], kante(h1)[1:], kante(h1)):
            m.flaeche([F.p(a, n, z0), F.p(b, o, z0), F.p(c, p, z1), F.p(d, q, z1)], g)
    m.flaeche([F.p(a, n, konsole[0][1]) for a, n in kante(konsole[0][0])][::-1], g)

    def tiefe(a, z):
        h = np.interp(z, [q[1] for q in konsole], [q[0] for q in konsole])
        return max(0., v * h / halb - abs(a) * (v - s) / halb) if abs(a) < h else 0.

    def feder(a0, z0, a1, z1, r, w0, kappe, hoch):
        """Muschelblatt mit rundem Ende, das sich an die Konsole schmiegt: Fuß, Mitte der Rundung, Halbmesser, Breite am Fuß"""
        reihen = []
        for q, e in [(i / 5, 0) for i in range(6)] + [(1, .45), (1, .75), (1, .93), (1, 1)]:
            da, dz = (a1 - a0) * 1.4 * max(q, .1) ** .4, (z1 - z0) * .85 * max(q, .1) ** -.15
            l = math.hypot(da, dz)
            a, z = a0 + (a1 - a0) * q ** 1.4 + da / l * r * kappe * e, z0 + (z1 - z0) * q ** .85 + dz / l * r * kappe * e
            b = max(.02, (w0 + (r - w0) * q ** 1.2) * math.sqrt(1 - e * e))
            reihen.append([F.p(x, tiefe(x, y) + hoch + n, y) for x, y, n in ((a - dz / l * b * k, z + da / l * b * k, n) for k, n in ((-1, -.04), (-.78, .09), (0, .02), (.78, .09), (1, -.04)))])
        for u, o in zip(reihen, reihen[1:]):
            for i in range(4):
                m.flaeche([u[i], o[i], o[i + 1]], w)
                m.flaeche([u[i], o[i + 1], u[i + 1]], w)

    feder(0, 21.5, 0, 22.5, .39, .06, .72, .06)
    for s_ in (1, -1):
        feder(s_ * .07, 21.5, s_ * .60, 22.44, .21, .04, .9, .04)
        feder(s_ * .10, 21.48, s_ * .74, 22.17, .19, .04, .9, .02)
        feder(s_ * .13, 21.46, s_ * .55, 21.73, .10, .04, .9, .0)
        koerper(m, F, ring(s_ * .17, 21.27, .15, 10), .05, .36, w)
        koerper(m, F, ring(s_ * .19, 21.46, .20, 12), .05, .44, w)
        koerper(m, F, ring(s_ * .19, 21.46, .085, 8), .4, .54, w)

    # zwei Geschosse, Gesimse und Haube
    gesims([(0, 22.93), (.22, 22.93), (.22, 23.23)], w)
    gesims([(.06, 23.23), (.06, 23.80)], g)
    gesims([(.06, 23.80), (.20, 23.80), (.20, 23.93), (.42, 23.93), (.42, 24.22)], w)
    gesims([(.42, 24.22), (.45, 24.22), (.45, 24.26), (.1, 24.32)], KUPFER)
    gesims([(.1, 24.28), (.1, 24.55), (0, 24.63)], w)
    gesims([(0, 24.6), (0, 27.25)], g)
    gesims([(0, 27.2), (.1, 27.27), (.1, 27.42), (.32, 27.55), (.32, 27.8)], w)
    gesims([(.32, 27.8), (-.05, 27.9)], KUPFER)
    gesims([(-.05, 27.85), (-.05, 31.0)], g)
    gesims([(-.05, 30.93), (.1, 30.98), (.1, 31.15), (.14, 31.2), (.14, 31.5), (.22, 31.55), (.22, 31.75), (.39, 31.92), (.39, 32.15)], w)
    gesims([(.39, 32.15), (.1, 32.26)], KUPFER)
    laenge = math.hypot(halb, vorn - seite) / 2
    grad = math.degrees(math.atan2(vorn - seite, halb))
    for x, y, w_, h in ((halb / 2, (vorn + seite) / 2, 90 - grad, laenge), (-halb / 2, (vorn + seite) / 2, 90 + grad, laenge), (-halb, 0, 180, seite), (-halb / 2, -(vorn + seite) / 2, 270 - grad, laenge), (halb / 2, -(vorn + seite) / 2, 270 + grad, laenge), (halb, 0, 0, seite)):
        S = an(cx + x, cy + y, w_)
        for z0, z1 in ((25.16, 26.7), (28.86, 30.48)) if y > .1 else ((28.86, 30.48),):
            blatt(m, S, bogenrund(.55, z0, z1, 6), .04, '#3A2A26')
            for i in range(5):
                tafel(mf, S, -.255, .255, z0 + .1 + .25 * i, z0 + .17 + .25 * i, .08, '#6B4C42')
            leiste(m, S, -.45, .45, z0 - .16, .16, .2, w)
            koerper(m, S, [(-.10, z1 - .05), (.10, z1 - .05), (.2, z1 + .42), (-.2, z1 + .42)], 0, .16, w)
            for s_ in (-1, 1):
                quader(m, S, s_ * .40 - .13, s_ * .40 + .13, 0, .10, z1 - .45, z1 - .25, w, boden=True)
        if y > .1:  # vor den vorderen Schallfenstern hängt je eine kleine Glocke
            drehkoerper(mf, *S.p(0, .2, 0)[:2], [(.02, 29.68), (.19, 29.7), (.17, 29.82), (.1, 29.92), (.01, 29.96)], 8, '#5E8272')
        for s_ in (-1, 1):  # Pfeiler an den Kanten
            for z0, z1, t, n in ((27.88, 28.3, .05, .12), (28.3, 30.42, 0, .06), (30.42, 30.98, .06, .13)):
                a, b = sorted((s_ * (h + .04 + t), s_ * (h - .30 - t)))
                quader(m, S, a, b, -.15, n, z0, z1, w, boden=True)
    haube = [(1.92, 32.22), (1.98, 32.56), (2.02, 33.1), (2.02, 33.45), (1.99, 33.8), (1.87, 34.19), (1.73, 34.4), (1.58, 34.6), (1.35, 34.85), (.94, 35.17), (.67, 35.42), (.45, 35.66), (.33, 35.88), (.21, 36.09), (.13, 36.28), (.10, 36.5), (.055, 37.78)]
    mantel([lage(b, b, .49 * b, z) for b, z in haube], KUPFER)
    for u, o in zip(haube[:11], haube[1:11]):  # auf jeder Seite eine Naht in der Mitte
        for i in range(6):
            p, q = ((np.array(lage(b, b, .49 * b, z)[i]) + lage(b, b, .49 * b, z)[(i + 1) % 6]) / 2 for b, z in (u, o))
            stange(mf, p, q, .03, '#5B9A84')
    kugel(m, cx, cy, 38.03, .28, GOLD, 12, 8)
    R = an(cx, cy, 90)
    quader(m, R, -.035, .035, -.035, .035, 38.25, 39.62, GOLD)
    quader(m, R, -.36, .36, -.035, .035, 39.14, 39.21, GOLD, boden=True)
    for a, z in ((-.38, 39.175), (.38, 39.175), (0, 39.66)):
        kugel(m, *R.p(a, 0, 0)[:2], z, .065, GOLD, 6, 4)


def barockfenster(m, mf, R, b, z0, z1, rahmen, ohren=False):
    """Hohes Rundbogenfenster mit weißem Rahmen und Bleisprossen"""
    tafel(m, R, -b / 2 - .24, b / 2 + .24, z0 - .1, z1 + .32, .05, rahmen)
    if ohren:
        for s in (-1, 1):
            tafel(m, R, s * (b / 2 + .24) - .1, s * (b / 2 + .24) + .1, z1 - .5, z1 + .32, .05, rahmen)
    blatt(m, R, bogenrund(b, z0, z1), .09, GLAS)
    leiste(m, R, -b / 2 - .34, b / 2 + .34, z0 - .24, .16, .2, rahmen)
    for i in range(1, 4):
        a = b * (i / 4 - .5)
        tafel(mf, R, a - .02, a + .02, z0, z1 - b / 2 + math.sqrt(b * b / 4 - a * a) - .02, .12, EISEN)
    for i in range(1, int((z1 - z0) / .5)):
        z = z0 + .5 * i
        r = b / 2 if z < z1 - b / 2 else math.sqrt(max(0., b * b / 4 - (z - z1 + b / 2) ** 2))
        tafel(mf, R, -r, r, z - .02, z + .02, .12, EISEN)


def portal_evangelisch(m, mf, F):
    f, d = '#C0B6A6', '#A79D8D'
    tafel(m, F, -1.95, 1.95, 7.4, 11.2, .10, f)
    blatt(m, F, bogenrund(2.5, 7.4, 10.9, 10), .16, d)
    blatt(m, F, bogenrund(2.05, 7.4, 10.66, 10), .20, DUNKEL)
    tafel(m, F, -1.02, 1.02, 7.4, 9.6, .22, TUER)
    for k in range(-2, 3):  # Gitter im Bogenfeld
        band(mf, F, [(0, 9.75), (.98 * math.sin(k * .55), 9.72 + .9 * math.cos(k * .55))], .04, .23, '#A8853C')
    band(mf, F, [(.6 * math.sin(k * .3), 9.72 + .55 * math.cos(k * .3)) for k in range(-5, 6)], .04, .23, '#A8853C')
    tafel(m, F, -1.02, 1.02, 9.55, 9.75, .26, f)
    for s in (-1, 1):
        for z, h in ((7.6, .8), (8.55, .85)):
            tafel(mf, F, s * .5 - .36, s * .5 + .36, z, z + h, .25, '#74413A')
        x, y, _ = F.p(s * 1.62, .32, 0)
        drehkoerper(m, x, y, [(.27, 7.4), (.27, 7.75), (.19, 7.85), (.17, 10.7), (.26, 10.85), (.26, 11.05)], 8, f)
        quader(m, F, s * 1.62 - .3, s * 1.62 + .3, 0, .62, 11.05, 11.7, f, boden=True)
        # Hälften des gesprengten Giebels
        bogen_ = [(s * a, z) for a, z in ((2.2, 12.0), (1.85, 12.35), (1.4, 12.6), (.95, 12.72))][::-s]
        wulst(m, F, bogen_, .24, .55, f)
        lochwand(m, F, sorted([(s * 2.1, 12.0), (s * .9, 12.0)]) + [(a, z) for a, z in bogen_[::-1]], [], .3, d)
    tafel(m, F, -1.4, 1.4, 11.05, 11.7, .30, f)
    quader(m, F, -2.25, 2.25, 0, .62, 11.7, 12.0, f, boden=True)
    quader(m, F, -.55, .55, 0, .5, 12.0, 12.95, f)
    quader(m, F, -.72, .72, 0, .62, 12.95, 13.1, f, boden=True)
    tafel(mf, F, -.38, .38, 12.15, 12.8, .53, d)


def anbauten(m, mf, g, w):
    """Niedrige Anbauten auf der Westseite: Vorraum mit Kupferdach und kleinem Barockgiebel, Sakristei, Treppenhaus in der Ecke"""
    ecken = [(149.1, -783.4), (145.3, -783.4), (144.8, -792.9), (148.5, -792.9)]
    for p, q in zip(ecken, ecken[1:]):
        R, l = wand(p, q)
        tafel(m, R, 0, l, FUSS, 10.4, 0, g)
        leiste(m, R, 0, l, 10.1, .3, .18, w)
    blechdach(m, mf, (144.92, -783.75, 10.35), (144.45, -793.1, 10.35), (148.5, -793.1, 12.3), (149.05, -783.75, 12.3), 15, BLECHGRUEN)
    R, l = wand(*ecken[:2])
    N = versetzt(R, l / 2)
    giebel = [(1.7, 10.4), (1.7, 11.6), (1.35, 11.8), (1.3, 12.4), (1.55, 12.7), (.9, 13.2), (0, 13.75)]
    scheibenwand(m, N, [(-1.7, 10.4)] + giebel + spiegeln(giebel)[1:-1], .4, g, w, .1, KUPFER)
    leiste(m, N, -1.9, 1.9, 10.4, .3, .3, w)
    leiste(m, N, -1.7, 1.7, 12.4, .22, .24, w)
    scheibe(m, N, 0, 11.6, .55, .08, w, 14)
    scheibe(m, N, 0, 11.6, .36, .12, '#8C857C', 12)
    barockfenster(m, mf, N, .8, 7.9, 9.5, w)
    R, l = wand(*ecken[1:3])
    tafel(m, R, 1.1, 2.3, 7.0, 9.65, .05, w)
    tafel(m, R, 1.25, 2.15, 7.0, 9.45, .09, '#5B3A2C')
    for a in (4.8, 7.4):
        barockfenster(m, mf, versetzt(R, a), .85, 7.9, 9.5, w)
    # lange, flache Sakristei
    ecken = [(148.4, -793.0), (146.6, -793.0), (145.9, -808.9)]
    for p, q in zip(ecken, ecken[1:]):
        R, l = wand(p, q)
        tafel(m, R, 0, l, FUSS, 10.0, 0, g)
    blechdach(m, mf, (146.2, -792.8, 9.9), (145.5, -808.9, 9.9), (147.3, -808.9, 10.9), (148.5, -792.8, 10.9), 24, BLECHDUNKEL)
    tafel(m, R, 6.8, 8.6, 7.2, 9.45, .05, w)
    tafel(m, R, 7.0, 8.4, 7.2, 9.3, .09, '#3B2A25')
    for a in (4.4, 12.2):
        tafel(m, R, a - .5, a + .5, 8.8, 9.4, .05, w)
        tafel(m, R, a - .42, a + .42, 8.88, 9.32, .09, GLAS)
    # kleiner Anbau mit steilem Kupferdach und Gitterfenster, davor eine kurze Treppe
    ecken = [(147.3, -807.1), (143.4, -807.1), (143.4, -808.9)]
    R, l = wand(*ecken[:2])
    blatt(m, R, [(0, FUSS), (l, FUSS), (l, 10.65), (0, 12.95)], 0, g)
    tafel(m, R, 2.35, 3.25, 8.0, 9.85, .05, '#3B2A25')
    for k in range(4):
        quader(m, R, 2.0, l, 0, .35 + .32 * k, FUSS, 8.0 - .2 * k, '#8F887C')
    R, l = wand(*ecken[1:])
    tafel(m, R, 0, l, FUSS, 10.65, 0, g)
    tafel(m, R, .28, 1.52, 8.75, 9.95, .05, '#3B2A25')
    tafel(m, R, .36, 1.44, 8.83, 9.87, .09, DUNKEL)
    for k in range(4):
        band(mf, R, [(.36 + .27 * k, 8.83), (.63 + .27 * k, 9.87)], .025, .12, EISEN)
        band(mf, R, [(.36 + .27 * k, 9.87), (.63 + .27 * k, 8.83)], .025, .12, EISEN)
    blechdach(m, mf, (143.1, -806.85, 10.5), (143.1, -808.9, 10.5), (147.4, -808.9, 13.0), (147.4, -806.85, 13.0), 3, BLECHGRUEN)
    # Treppenhaus mit Walmdach, der First liegt am Seitenschiff
    ecken = [(148.2, -808.9), (140.2, -808.9), (140.2, -816.0)]
    for p, q in zip(ecken, ecken[1:]):
        R, l = wand(p, q)
        tafel(m, R, 0, l, FUSS, 13.7, 0, g)
        quader(m, R, 0, l, .05, .35, 13.4, 13.58, RINNE, boden=True)
        for a in (2.2, 5.6) if l > 7.5 else (3.4,):
            S = versetzt(R, a)
            blatt(m, S, bogenrund(1.0, 10.1, 12.1, 6), .04, w)
            blatt(m, S, bogenrund(.7, 10.3, 11.95, 6), .08, GLAS)
    first = (148.2, -816.0, 19.2), (145.4, -816.0, 19.2)
    dach(m, [(148.2, -808.5, 13.45), (139.8, -808.5, 13.45), first[1], first[0]], ZIEGELROT)
    dach(m, [(139.8, -808.5, 13.45), (139.8, -816.0, 13.45), first[1]], ZIEGELROT)
    R = an(139.4, -814.3, 90)
    quader(m, R, -.9, .8, -1.7, 0, FUSS, 12.9, '#6A635A')
    quader(m, R, -.9, .95, -1.7, .15, 12.9, 13.1, BLECHDUNKEL, boden=True)


# ---------------------------------------------------------------- alles zusammen
def ulrich():
    m = Netz()
    fein = {name: Netz() for name in ('nord', 'sued', 'west', 'ost', 'evangelisch', 'turm')}
    langhaus(m, fein['nord'], fein['sued'])
    westfront(m, fein['west'])
    querhaus(m, fein['ost'], fein['sued'])
    suedkapelle(m, fein['sued'])
    chor(m, fein['ost'])
    nordkapelle(m, fein['ost'])
    turm(m, fein['turm'])
    evangelisch(m, fein['evangelisch'])
    for n in (m, *fein.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Ulrich': {'Stein': m}, **{f'Ulrich_{k}_fein': {'Stein': n} for k, n in fein.items()}}
