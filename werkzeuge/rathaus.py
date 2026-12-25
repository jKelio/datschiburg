"""Augsburger Rathaus (Elias Holl, 1615 bis 1620).

Grundriss und Dächer nach dem amtlichen Gebäudemodell, Höhen der Hauben und des Firsts nach dem amtlichen Oberflächenmodell,
Fenster, Gesimse und Zierrat an freien Fotos ausgemessen. Die unteren Geschosse der Südseite zeigt kein freies Foto, sie sind
nach Nord- und Ostseite ergänzt.

Maße im Achsenkreuz des Baus: a von Nord nach Süd, t von West nach Ost, beide ab der Nordwestecke, z über dem Rathausplatz.
An den Wänden zählt x ab der Symmetrieachse, von außen gesehen nach rechts, und n nach außen."""
from kirche import *

FUSS = -8.5
PUTZ, HAUSTEIN, FUGE, WETTER = '#F2EEE3', '#BFB79C', '#8E8770', '#B4AC99'
RAHMEN, TUER, BLECH, PATINA, HAUPTDACH, PLATTEN = '#3A322D', '#332B27', '#59645F', '#7C9F96', '#8A5B4A', '#8B8478'
MARMOR, ROTMARMOR, OBELISK, GITTER, ROHR, TUERMARMOR = '#DDD4C8', '#CFB3A6', '#8C97A3', '#4A4F55', '#5B5F63', '#CBBCAE'
GELB, ADLER, ROT, ZIRBEL = '#DDA63C', '#17191F', '#8C2420', '#5E8F7D'

ECKE, U = np.array((31.28, -1.95)), np.array((.05542, -.99846))
V = np.array((-U[1], U[0]))
VOR_W, VOR_N = .13, .19  # so weit stehen die Mittelrisalite vor
RISALIT, TURM = 9.87, 4.6  # halbe Breiten der Risalite im Westen und Osten, im Norden und Süden
ACHSEN, SEITEN, TURMACHSE, FLANKE = (1.46, 4.38, 7.30), (11.10, 14.07, 17.05, 20.05), 2.10, (6.31, 9.36, 12.30, 15.23)

# Fensterreihen: Breite, Unter- und Oberkante des Glases, Rahmen seitlich und oben, Höhe und halbe Breite der Bank,
# Verdachung über dem Glas von, bis, halbe Breite, Höhe des Dreiecksgiebels, Scheiben übereinander, starke Riegel
REIHEN = {
    'unteres': (1.36, 4.60, 5.92, .20, .19, .18, .98, .19, .42, 1.07, 0, 3, ()),
    'osten': (1.34, 4.36, 5.70, .17, .18, .17, .88, .18, .40, .98, 0, 3, ()),
    'erstes': (1.38, 8.80, 11.60, .215, .37, .20, 1.02, .37, .68, 1.21, 0, 6, (9.75, 10.68)),
    'zweites': (1.37, 14.30, 17.45, .22, .39, .20, 1.02, .39, .65, 1.24, .58, 6, (14.95, 16.25)),
    'mezzanin': (1.35, 21.00, 22.40, .20, .15, .24, .99, .15, .53, 1.20, 0, 4, ()),
    'mitte': (1.47, 8.70, 11.75, .22, .40, .20, 1.02, .40, .63, 1.24, .58, 6, (9.70, 10.70)),
    'saal': (1.46, 14.18, 18.77, .25, .22, .24, 1.04, .55, .83, 1.18, 0, 9, (15.10, 16.95)),
    'attika': (1.48, 25.17, 26.72, .20, .38, .20, 1.00, .38, .56, 1.05, 0, 4, ()),
    'dachgeschoss': (1.48, 29.91, 31.47, .20, .37, .20, 1.00, .37, .70, 1.10, 0, 4, ()),
    'giebel_unten': (1.40, 25.62, 27.08, .20, .36, .20, .98, .36, .58, 1.05, 0, 4, ()),
    'giebel_oben': (1.40, 30.13, 31.50, .20, .36, .20, .98, .36, .62, 1.05, 0, 4, ()),
    'turm_unten': (1.49, 25.58, 27.03, .20, .39, .21, 1.02, .39, .73, 1.18, 0, 4, ()),
    'turm_oben': (1.49, 30.10, 31.53, .20, .57, .23, 1.02, .57, .93, 1.18, 0, 4, ()),
    'turm_seite': (1.40, 30.00, 31.55, .20, .20, .20, .95, .20, .50, 1.10, 0, 4, ()),
}
# Gesimse als Profil [(Ausladung, Höhe), …] von unten nach oben
SOCKEL = [(.16, FUSS), (.16, .30), (.11, .34), (.11, .92), (.17, .95), (.17, 1.04), (0, 1.12)]
GURT = [(0, 7.33), (.10, 7.36), (.12, 7.46), (.27, 7.54), (.27, 7.64), (0, 7.70)]
HAUPTGESIMS = [(.05, 23.28), (.12, 23.32), (.14, 23.48), (.42, 23.62), (.46, 23.72), (.74, 23.82), (.82, 24.04), (-.05, 24.32)]
TRAUFE = [(.04, 32.50), (.14, 32.55), (.16, 32.72), (.50, 32.90), (.56, 33.00), (.92, 33.12), (1.0, 33.36), (-.05, 33.52)]
TURMGESIMS = [(.04, 33.03), (.10, 33.08), (.12, 33.35), (.34, 33.55), (.38, 33.68), (.50, 33.80), (.54, 34.04), (0, 34.10)]
# Zwiebelhaube: Radius bis zur Kante des Achtecks und Höhe
HAUBE = [(4.80, 45.0), (4.98, 45.7), (5.0, 46.4), (4.90, 47.1), (4.62, 47.8), (4.15, 48.4), (3.5, 48.95), (2.6, 49.55), (1.80, 50.15), (1.2, 50.85),
         (.80, 51.7), (.48, 52.65), (.25, 53.75), (.13, 55.1), (.08, 57.1)]
FIRST = 22.75, 42.95  # a und Höhe
# Doppeladler in Zentimetern: seitlich ab der Mitte, Höhe ab der Unterkante des goldenen Felds
ADLERUMRISS = '''-211,348 -207,319 -189,298 -134,271 -164,269 -209,285 -206,268 -195,254 -188,252 -186,266 -174,245 -125,237 -141,228 -166,225 -159,202 -144,201
-100,213 -124,194 -151,183 -145,163 -117,170 -75,199 -98,165 -125,145 -107,138 -94,140 -75,156 -51,192 -58,168 -78,133 -71,134 -44,190 -62,115 -48,100
-36,120 -32,116 -17,143 -22,105 -40,91 -28,84 -19,89 -14,102 -11,98 -18,77 -32,65 -49,66 -54,83 -63,76 -64,61 -47,54 -66,43 -74,33 -74,24 -58,9 -55,30
-44,40 -45,20 -30,15 -34,32 -8,73 -9,49 -24,31 -20,26 -6,31 -15,12 -15,0 12,0 14,12 5,35 15,27 25,34 17,36 11,45 9,75 14,59 34,34 30,14 43,19 45,38
56,27 58,11 74,27 68,41 49,53 64,62 63,78 55,83 50,69 36,65 19,76 14,90 14,101 26,84 34,85 41,94 21,110 19,143 33,115 38,119 48,100 62,115 45,190
69,134 75,132 80,134 58,169 51,192 72,160 89,143 101,138 117,140 128,148 96,172 77,193 75,202 101,180 128,167 150,166 166,174 172,182 123,197 101,215
167,204 180,207 193,218 199,235 155,229 124,239 177,248 193,255 202,265 209,290 165,271 140,269 135,273 197,307 211,328 214,346 211,353 175,325
134,310 177,342 195,366 202,395 195,413 175,381 150,355 123,339 153,372 158,382 156,391 132,355 95,321 91,305 102,294 101,287 92,276 73,271 62,282
40,279 36,294 46,332 64,355 74,382 38,366 1,290 -35,365 -71,382 -61,355 -45,335 -39,319 -34,283 -38,277 -58,282 -71,271 -81,271 -100,286 -100,292
-89,303 -95,322 -136,361 -153,388 -155,379 -149,368 -119,337 -150,355 -195,409 -201,379 -191,358 -171,335 -132,308 -156,313'''


def ort(a, t):
    return ECKE + U * a + V * t


def rahmen(p, richtung):
    """Rahmen mit Nullpunkt bei (a, t), x läuft nach richtung (a, t)"""
    return Rahmen(ort(*p), U * richtung[0] + V * richtung[1])


def zug(*punkte):
    return [ort(*p) for p in punkte]


WEST, OST = rahmen((22.70, 0), (1, 0)), rahmen((22.70, 34.74), (-1, 0))
NORD, SUED = rahmen((.09, 17.43), (-.18, -34.74)), rahmen((45.37, 17.37), (.16, 34.74))
# Grundriss, von der Nordwestecke aus nach Süden: außen liegt immer rechts
UMRISS = [(0, 0), (12.83, 0), (12.83, -.13), (32.57, -.13), (32.57, 0), (45.29, 0), (45.35, 12.77), (45.54, 12.77), (45.58, 21.97), (45.39, 21.97),
          (45.45, 34.74), (32.57, 34.74), (32.57, 34.87), (12.83, 34.87), (12.83, 34.74), (.18, 34.74), (.115, 22.03), (-.075, 22.03), (-.12, 12.83), (.066, 12.83)]


# ---------------------------------------------------------------- Bauteile
def rechteck(x, b, z0, z1):
    return [(x - b / 2, z0), (x + b / 2, z0), (x + b / 2, z1), (x - b / 2, z1)]


def schieben(x, umriss):
    return [(x + a, z) for a, z in umriss]


def kasten(m, R, x0, x1, n0, n1, z0, z1, farbe, oben=None, unten=True):
    """Quader an der Wand, ohne Rückseite"""
    p = R.p
    m.flaeche([p(x0, n1, z0), p(x1, n1, z0), p(x1, n1, z1), p(x0, n1, z1)], farbe)
    kante(m, R, x1, n0, n1, z0, z1, farbe, True)
    kante(m, R, x0, n0, n1, z0, z1, farbe, False)
    m.flaeche([p(x0, n1, z1), p(x1, n1, z1), p(x1, n0, z1), p(x0, n0, z1)], oben or farbe)
    if unten:
        m.flaeche([p(x0, n0, z0), p(x1, n0, z0), p(x1, n1, z0), p(x0, n1, z0)], farbe)


def kante(m, R, x, n0, n1, z0, z1, farbe, rechts):
    """Schmale Fläche quer zur Wand, schaut nach rechts oder links"""
    a, b = (n1, n0) if rechts else (n0, n1)
    m.flaeche([R.p(x, a, z0), R.p(x, b, z0), R.p(x, b, z1), R.p(x, a, z1)], farbe)


def simsstueck(m, R, x0, x1, profil, farbe=HAUSTEIN, oben=None):
    """Gesims zwischen x0 und x1, an beiden Enden geschlossen"""
    for i, ((n0, z0), (n1, z1)) in enumerate(zip(profil, profil[1:])):
        m.flaeche([R.p(x0, n0, z0), R.p(x1, n0, z0), R.p(x1, n1, z1), R.p(x0, n1, z1)], oben if oben and i == len(profil) - 2 else farbe)
    for x, richtung in ((x1, -1), (x0, 1)):
        stirn(m, lambda n, z: R.p(x, n, z), profil, farbe, richtung)


def stirn(m, punkt, profil, farbe, richtung):
    """Schließt das Ende eines Gesimses, punkt(n, z) liefert die Stelle im Raum"""
    grund = [(min(n for n, z in profil), profil[-1][1]), (min(n for n, z in profil), profil[0][1])]
    ring = [p for i, p in enumerate(profil + grund) if p not in (profil + grund)[:i]]
    for t in shapely.constrained_delaunay_triangles(Polygon(ring)).geoms:
        m.flaeche([punkt(n, z) for n, z in list(orient(t).exterior.coords)[:3]][::richtung], farbe)


def profilzug(m, pfad, profil, farbe=HAUSTEIN, zu=False, oben=None, enden=1.):
    """Gesims entlang eines Linienzugs im Grundriss [(Ost, Nord), …], außen liegt rechts, Ecken auf Gehrung.
    enden = Ausladung des ersten und letzten Stücks im Verhältnis zu den übrigen"""
    p = [np.array(q, float)[:2] for q in pfad]
    k = len(p)
    d = [p[(i + 1) % k] - p[i] for i in range(k)]
    e = [np.array((q[1], -q[0])) / max(np.linalg.norm(q), 1e-9) for q in d]
    s = [(e[i - 1] + e[i]) / (1 + e[i - 1] @ e[i]) if zu or 0 < i < k - 1 else e[min(i, k - 2)] for i in range(k)]
    if enden != 1:
        s[0], s[1], s[-2], s[-1] = e[0] * enden, e[0] * enden + e[1], e[-3] + e[-2] * enden, e[-2] * enden
    q = lambda i, n, z: (*(p[i] + s[i] * n), z)
    for i in range(k if zu else k - 1):
        j = (i + 1) % k
        for h, ((n0, z0), (n1, z1)) in enumerate(zip(profil, profil[1:])):
            m.flaeche([q(i, n0, z0), q(j, n0, z0), q(j, n1, z1), q(i, n1, z1)], oben if oben and h == len(profil) - 2 else farbe)
    if not zu:
        stirn(m, lambda n, z: q(k - 1, n, z), profil, farbe, -1)
        stirn(m, lambda n, z: q(0, n, z), profil, farbe, 1)


def sims(z0, z1, n=.28):
    """Profil einer Fensterverdachung"""
    h = z1 - z0
    return [(0, z0), (n, z0 + .60 * h), (n, z1 - .04), (0, z1)]


def dreiecksgiebel(m, R, x, b, z, h, n=.28, farbe=HAUSTEIN, feld=HAUSTEIN, grund=.08, boden=False):
    """Kleiner Dreiecksgiebel über Fenster oder Tür, b = halbe Breite, grund = Tiefe des Felds"""
    p = R.p
    if boden:
        m.flaeche([p(x - b, 0, z), p(x + b, 0, z), p(x + b, n, z), p(x - b, n, z)], farbe)
        m.flaeche([p(x - b * .74, n, z), p(x + b * .74, n, z), p(x + b * .74, grund, z), p(x - b * .74, grund, z)], farbe)
    m.flaeche([p(x - b * .74, grund, z), p(x + b * .74, grund, z), p(x, grund, z + h * .74)], feld)
    for s in (-1, 1):
        aussen, innen, o, u = (x + s * b, z), (x + s * b * .74, z), (x, z + h), (x, z + h * .70)
        for f in ([p(aussen[0], n, z), p(o[0], n, o[1]), p(u[0], n, u[1]), p(innen[0], n, z)],
                  [p(aussen[0], n, z), p(aussen[0], 0, z), p(o[0], 0, o[1]), p(o[0], n, o[1])],
                  [p(innen[0], n, z), p(u[0], n, u[1]), p(u[0], grund, u[1]), p(innen[0], grund, z)]):
            m.flaeche(f[::s], farbe)


def eckquader(m, R, x, s, z0, z1, n=0., breit=(.93, .81), h=.46, rand=0., kanten=-99.):
    """Eckquaderung ab der Kante x in Richtung s, abwechselnd breit und schmal, rand = Überstand an der Kante.
    Bis zur Höhe kanten haben die Quader Seitenflächen, weiter oben sieht man sie nicht."""
    v, zahl = n + .055, max(1, round((z1 - z0) / h))
    h = (z1 - z0) / zahl
    tafel(m, R, *sorted((x - s * rand, x + s * min(breit))), z0, z1, n + .02, FUGE)
    for k in range(zahl):
        c = x + s * breit[k % 2]
        lo, hi = z0 + k * h + .02, z0 + (k + 1) * h - .02
        tafel(m, R, *sorted((x - s * rand, c)), lo, hi, v, HAUSTEIN)
        if lo < kanten:
            kante(m, R, c, n, v, lo, hi, HAUSTEIN, s > 0)


def gitter(mf, R, x0, x1, z0, z1, n, weite=.27, raute=True, stark=.028):
    """Eisengitter, schräg oder gerade"""
    b, h = x1 - x0, z1 - z0
    if raute:
        for i in range(1, int((b + h) / weite) + 1):
            c = i * weite - .5 * ((b + h) % weite)
            p, q = (min(c, b), max(0, c - b)), (max(0, c - h), min(c, h))
            for (e, f), (g, k) in ((p, q), ((b - p[0], p[1]), (b - q[0], q[1]))):
                band(mf, R, [(x0 + e, z0 + f), (x0 + g, z0 + k)], stark, n, GITTER)
    else:
        for i in range(1, round(b / weite)):
            x = x0 + b * i / round(b / weite)
            tafel(mf, R, x - stark / 2, x + stark / 2, z0, z1, n, GITTER)
        for i in range(1, round(h / weite)):
            z = z0 + h * i / round(h / weite)
            tafel(mf, R, x0, x1, z - stark / 2, z + stark / 2, n + .01, GITTER)


def korb(mf, R, x0, x1, z0, z1, vor=.24):
    """Korbgitter, das vor der Wand steht"""
    gitter(mf, R, x0, x1, z0, z1, vor)
    for x in (x0, x1):
        for z in (z0, z1):
            stange(mf, R.p(x, .02, z), R.p(x, vor, z), .016, GITTER)
        for i in range(6):
            z, d = z0 + (z1 - z0) * (i + .5) / 6, (-1) ** i * (z1 - z0) / 12
            f = [R.p(x, vor, z - d - .014), R.p(x, .02, z + d - .014), R.p(x, .02, z + d + .014), R.p(x, vor, z - d + .014)]
            mf.flaeche(f[::1 if x > x0 else -1], GITTER)


class Mauer:
    """Eine ebene Wand: Fenster melden ihre Öffnung an, wand() schneidet sie aus"""

    def __init__(s, m, mf, R, n=0.):
        s.m, s.mf, s.R, s.loecher = m, mf, versetzt(R, 0, n), []

    def oeffnung(s, umriss, tief=.26, vor=.07, innen=GLAS, farbe=HAUSTEIN):
        s.loecher.append(umriss)
        laibung(s.m, s.R, umriss, vor, umriss, -tief, farbe)
        blatt(s.m, s.R, umriss, -tief, innen)

    def wand(s, x0, x1, z0, z1, farbe=PUTZ):
        lochwand(s.m, s.R, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], s.loecher, 0, farbe)

    def einfassung(s, x, umriss, halb, z0, z1, n=.07, farbe=HAUSTEIN):
        """Rechteckiger Rahmen um eine Öffnung, halb = halbe Breite außen. Reicht er nur bis zur Unterkante, bleibt er dort offen."""
        aussen = [(x - halb, z0), (x + halb, z0), (x + halb, z1), (x - halb, z1)]
        if z0 < umriss[0][1] - .01:
            lochwand(s.m, s.R, aussen, [umriss], n, farbe)
        else:
            lochwand(s.m, s.R, [aussen[0], umriss[0], *umriss[:1:-1], umriss[1], *aussen[1:]], [], n, farbe)
        if z0 < 13:  # weiter oben sieht man die schmalen Seiten nicht
            for q in (-1, 1):
                kante(s.m, s.R, x + q * halb, 0, n, z0, z1, farbe, q > 0)

    def bogenring(s, x, b, z0, z1, breit, n=.07, farbe=HAUSTEIN):
        """Rahmen, der dem Rundbogen folgt"""
        innen, aussen = (schieben(x, bogenrund(b + 2 * w, z0, z1 + w)) for w in (0, breit))
        laibung(s.m, s.R, aussen, n, innen, n, farbe)
        laibung(s.m, s.R, aussen[::-1], n, aussen[::-1], 0, farbe)

    def sprossen(s, x, b, z0, z1, felder, riegel=(), tief=.26, rund=False):
        """Scheibe mit Fensterkreuz: Mittelpfosten und starke Riegel, von nahem auch die dünnen Sprossen. felder = Scheiben übereinander.
        Der Rahmen ist der Rand der Öffnung, der ringsum stehen bleibt."""
        blatt(s.m, s.R, schieben(x, bogenrund(b - .13, z0 + .06, z1 - .065, 6 if b < 1.2 else 8)) if rund else rechteck(x, b - .13, z0 + .06, z1 - .06), .015 - tief, GLAS)
        n, h = .035 - tief, z1 - z0
        t = lambda netz, x0, x1, u, o, v=0.: tafel(netz, s.R, *sorted((x0, x1)), u, o, n + v, RAHMEN)
        gerade = z1 - b / 2 if rund else z1
        t(s.m, x - .045, x + .045, z0, z1 - .01)
        for z in (*riegel, *([gerade] if rund else [])):
            t(s.m, x - b / 2, x + b / 2, z - .05, z + .05, .008)
        for q in (-1, 1):
            t(s.mf, x + q * b / 4 - .014, x + q * b / 4 + .014, z0, gerade + (b * .42 if rund else 0), .004)
        for i in range(1, felder):
            z = z0 + h * i / felder
            if z < gerade and all(abs(z - r) > .14 for r in riegel):
                t(s.mf, x - b / 2, x + b / 2, z - .013, z + .013, .004)

    def bank(s, x, halb, z0, z1, n=.16):
        kasten(s.m, s.R, x - halb, x + halb, 0, n, z0, z1, HAUSTEIN)

    def verdachung(s, x, halb, z0, z1, giebel=0., n=.28):
        simsstueck(s.m, s.R, x - halb, x + halb, sims(z0, z1, n))
        if giebel:
            dreiecksgiebel(s.m, s.R, x, halb + .06, z1 - .02, giebel, n + .02)

    def fenster(s, x, reihe, vergittert=False):
        """Fenster nach der Tabelle REIHEN"""
        b, z0, z1, breit, sturz, bank, halb, von, bis, weit, giebel, felder, riegel = REIHEN[reihe]
        umriss = rechteck(x, b, z0, z1)
        s.oeffnung(umriss, innen=RAHMEN)
        s.einfassung(x, umriss, b / 2 + breit, z0, z1 + sturz)
        s.bank(x, halb, z0 - bank, z0)
        s.verdachung(x, weit, z1 + von, z1 + bis, giebel)
        s.sprossen(x, b, z0, z1, felder, riegel)
        if vergittert:
            gitter(s.mf, s.R, x - b / 2, x + b / 2, z0, z1, -.05, .23)

    def bogenfenster(s, x, b, z0, z1, halb, unten, oben, riegel=(), felder=8, ring=False):
        """Fenster mit Rundbogen in einem rechteckigen Rahmen (von unten bis oben) oder mit Bogenring"""
        umriss = schieben(x, bogenrund(b, z0, z1, 6 if b < 1.2 else 8))
        s.oeffnung(umriss, innen=RAHMEN)
        if ring:
            s.bogenring(x, b, z0, z1, halb - b / 2)
        else:
            s.einfassung(x, umriss, halb, unten, oben)
        s.sprossen(x, b, z0, z1, felder, riegel, rund=True)

    def kellerfenster(s, x, z0=1.24, z1=2.65, b=1.45, breit=.155, art='korb'):
        umriss = rechteck(x, b, z0, z1)
        s.oeffnung(umriss)
        s.einfassung(x, umriss, b / 2 + breit, z0 - breit, z1 + breit)
        if art == 'korb':
            korb(s.mf, s.R, x - b / 2 - .06, x + b / 2 + .06, z0 + .02, z1 - .02)
        else:
            gitter(s.mf, s.R, x - b / 2, x + b / 2, z0, z1, -.05, *((.22,) if art == 'raute' else (.16, False, .035)))
        tafel(s.mf, s.R, x - .04, x + .04, z0, z1, -.2, RAHMEN)


# ---------------------------------------------------------------- Wände bis zum Hauptgesims
def front(m, mf, R, ost):
    """West- oder Ostseite, die Mitte reicht bis unter den Giebel"""
    l, r = (-22.75, 22.52) if ost else (-22.70, 22.59)
    for s, x0, x1 in ((-1, l, -RISALIT), (1, RISALIT, r)):
        w = Mauer(m, mf, R)
        for x in (s * a for a in SEITEN):
            w.fenster(x, 'zweites')
            w.fenster(x, 'mezzanin')
            if ost and x > 18:
                continue  # davor steht das Nachbarhaus
            w.fenster(x, 'erstes')
            if ost:
                w.fenster(x, 'osten', True)
                w.kellerfenster(x, 1.10, 2.42, 1.34, .17, 'raute')
                w.kellerfenster(x, -3.58, -2.30, 1.26, .24, 'gerade')
            else:
                w.fenster(x, 'unteres')
                if abs(x) == SEITEN[1]:
                    seitentuer(w, x)
                else:
                    w.kellerfenster(x)
        w.wand(x0, x1, FUSS, 24.2)
    w = Mauer(m, mf, R, VOR_W)
    for x in (s * a for a in ACHSEN for s in (-1, 1)):
        mittelachse(w, x)
        if ost:
            w.bogenfenster(x, 1.46, 1.15, 5.75, .98, .97, 5.95, (2.59, 4.20))
            gitter(mf, w.R, x - .73, x + .73, 1.15, 5.02, -.05, .22)
            w.kellerfenster(x, -3.58, -2.30, 1.26, .24, 'gerade')
            if abs(x) > 7:
                tuer(w, x)
        elif abs(x) > 2:
            w.bogenfenster(x, 1.47, 1.30, 5.93, .98, 1.12, 6.15, (2.85, 4.35))
            gitter(mf, w.R, x - .735, x + .735, 1.30, 5.19, -.05, .22)
            korb(mf, w.R, x - .80, x + .80, 1.28, 2.85)
        if ost or abs(x) > 2:
            simsstueck(m, w.R, x - 1.16, x + 1.16, sims(6.0 if ost else 6.15, 6.24 if ost else 6.36, .24))
            for q in (-1, 1):
                scheibe(m, w.R, x + q * .80, 5.73, .13, .12, FUGE, 8)
    if ost:
        wappen(w)
    else:
        portal(w)
    w.wand(-RISALIT, RISALIT, FUSS, 33.5)
    # über dem Hauptgesims: weiße Felder zwischen Streifen aus Haustein
    for x0, x1 in ((0, .28), (2.64, 3.20), (5.56, 6.12), (8.48, RISALIT)):
        for q in (-1, 1):
            tafel(m, w.R, *sorted((q * x0, q * x1)), 24.2, 32.9, .04, HAUSTEIN)
    for z0, z1 in ((24.2, 24.70), (32.55, 32.9)):
        tafel(m, w.R, -RISALIT, RISALIT, z0, z1, .045, HAUSTEIN)


def mittelachse(w, x):
    """Eine der sechs mittleren Achsen vom Gurtgesims bis unter den Giebel"""
    m, R = w.m, w.R
    for reihe in ('mitte', 'saal', 'attika', 'dachgeschoss'):
        w.fenster(x, reihe)
    kasten(m, R, x - .98, x + .98, 0, .05, 7.72, 8.50, HAUSTEIN, unten=False)
    # Goldener Saal
    tafel(m, R, x - .98, x + .98, 18.99, 19.34, .03, PUTZ)
    for q in (-1, 1):
        kasten(m, R, *sorted((x + q * .74, x + q * .98)), 0, .15, 18.99, 19.36, HAUSTEIN)
    # Ovalfenster zwischen kleinen Pilastern, darüber ein gesprengter Segmentgiebel
    umriss = schieben(x, oval(1.30, 1.98, 21.17, 12))
    w.oeffnung(umriss, vor=.11)
    lochwand(m, R, rechteck(x, 1.5, 19.6, 22.42), [schieben(x, oval(1.48, 2.20, 21.17, 12))], .05, HAUSTEIN)
    laibung(m, R, schieben(x, oval(1.48, 2.20, 21.17, 12)), .11, umriss, .11, HAUSTEIN)
    for q in (-1, 1):
        kasten(m, R, *sorted((x + q * .75, x + q * 1.0)), 0, .13, 19.6, 22.42, HAUSTEIN)
        wulst(m, R, [(x + q * a, z) for a, z in ((1.30, 22.70), (1.10, 22.93), (.80, 23.10), (.42, 23.18))][::q], .15, .30, HAUSTEIN)
        blatt(m, R, [(x + q * a, z) for a, z in ((1.20, 22.66), (1.06, 22.92), (.80, 23.06), (.36, 23.14), (.36, 22.66))][::q], .12, HAUSTEIN)
    simsstueck(m, R, x - 1.15, x + 1.15, [(.05, 22.38), (.16, 22.42), (.16, 22.56), (.26, 22.66), (0, 22.70)])
    kasten(m, R, x - .25, x + .25, 0, .22, 22.6, 23.34, HAUSTEIN)
    tafel(m, R, x - .03, x + .03, 20.2, 22.14, -.225, RAHMEN)
    for z in (20.68, 21.17, 21.66):
        tafel(w.mf, R, x - .57, x + .57, z - .02, z + .02, -.22, RAHMEN)
    for q in (-1, 1):
        tafel(w.mf, R, x + q * .32 - .015, x + q * .32 + .015, 20.36, 21.98, -.222, RAHMEN)


def seitentuer(w, x):
    """Marmorportal in den Seitenflügeln der Westseite"""
    m, R = w.m, w.R
    umriss = rechteck(x, 1.53, -1.0, 2.90)
    w.oeffnung(umriss, .38, .12, TUER, TUERMARMOR)
    w.einfassung(x, umriss, 1.23, -1.0, 3.48, .12, TUERMARMOR)
    simsstueck(m, R, x - 1.55, x + 1.55, sims(3.46, 3.64, .36), TUERMARMOR)
    dreiecksgiebel(m, R, x, 1.63, 3.62, .54, .38, TUERMARMOR, TUERMARMOR)
    kasten(m, R, x - 1.35, x + 1.35, 0, .55, -1.0, -.20, HAUSTEIN)
    kasten(m, R, x - 1.55, x + 1.55, 0, .90, -1.0, -.38, HAUSTEIN)
    tafel(m, R, x - .02, x + .02, -.2, 2.9, -.36, RAHMEN)
    for q in (-1, 1):  # Bretter laufen sternförmig auf die Mitte jedes Flügels zu
        for z in (.55, 1.95):
            for dx, dz in ((.34, .62), (.34, -.62), (-.34, .62), (-.34, -.62)):
                band(w.mf, R, [(x + q * .38, z), (x + q * .38 + dx, z + dz)], .035, -.36, RAHMEN)


def tuer(w, x):
    """Kellertür zum Elias-Holl-Platz"""
    umriss = rechteck(x, 1.36, -8.0, -4.73)
    w.oeffnung(umriss, .35, .07, TUER)
    w.einfassung(x, umriss, .93, -8.0, -4.50)
    tafel(w.m, w.R, x - .02, x + .02, -7.6, -4.73, -.33, RAHMEN)


def wappen(w):
    """Platte in der Mitte der Ostseite: Zirbelnuss im Schild, zwei Männer als Träger, oben Engel mit Schriftrolle"""
    m, R, grau, hell = w.m, w.R, WETTER, '#C6C0B0'
    kasten(m, R, -1.17, 1.17, 0, .06, -2.12, .56, grau)
    for x0, x1, z0, z1 in ((-1.17, -1.07, -2.12, .56), (1.07, 1.17, -2.12, .56), (-1.07, 1.07, -2.12, -2.02)):
        kasten(m, R, x0, x1, .05, .12, z0, z1, hell)
    simsstueck(m, R, -1.27, 1.27, [(.05, .46), (.12, .48), (.30, .56), (.30, .62), (0, .66)], grau)
    relief(m, R, [(-.53, -.30), (-.53, -1.02), (-.42, -1.22), (0, -1.30), (.42, -1.22), (.53, -1.02), (.53, -.30), (.30, -.22), (0, -.18), (-.30, -.22)], .13, hell)
    # Zirbelnuss auf ihrem Fuß, darunter eine Konsole mit Blattwerk
    relief(m, R, [(-.13, -.94), (.13, -.94), (.28, -.76), (.30, -.58), (.20, -.36), (0, -.22), (-.20, -.36), (-.30, -.58), (-.28, -.76)], .27, grau)
    relief(m, R, [(-.22, -1.10), (.22, -1.10), (.10, -1.02), (.10, -.92), (-.10, -.92), (-.10, -1.02)], .22, grau)
    relief(m, R, [(-.14, -1.98), (.14, -1.98), (.18, -1.80), (.44, -1.62), (.55, -1.40), (.50, -1.24), (-.50, -1.24), (-.55, -1.40), (-.44, -1.62), (-.18, -1.80)], .20, hell)
    relief(m, R, [(-.40, -.10), (.40, -.10), (.46, .10), (.40, .28), (-.40, .28), (-.46, .10)], .16, hell)
    for q in (-1, 1):
        f = lambda *p: [(q * x, z) for x, z in p]
        relief(m, R, schieben(q * .80, ring(0, -.55, .11, 8)), .25, hell)
        relief(m, R, f((.70, -.70), (.92, -.68), (.98, -.90), (.92, -1.20), (.98, -1.60), (.96, -1.98), (.84, -1.98), (.82, -1.50), (.78, -1.98), (.66, -1.98), (.68, -1.30), (.66, -1.0)), .20, hell)
        wulst(m, R, f((.76, -.74), (.62, -.52), (.56, -.20))[::-q], .09, .23, hell)
        wulst(m, R, f((.95, -.76), (1.01, -1.05), (.96, -1.34))[::q], .08, .21, hell)
        relief(m, R, schieben(q * .56, ring(0, .17, .10, 8)), .24, hell)
        relief(m, R, f((.52, .08), (.70, .16), (.98, .40), (.92, .16), (.78, .02), (.90, -.14), (.80, -.28), (.62, -.20), (.54, -.06)), .17, hell)
    for i in range(4):
        for q in (-1, 1):
            band(w.mf, R, [(-q * .20, -.80 + i * .12), (q * .20, -.68 + i * .12)], .02, .29, FUGE)


def flanke(m, mf, R, sued):
    """Nord- oder Südseite, in der Mitte der Risalit unter dem Turm"""
    l, r = (-17.37, 17.37) if sued else (-17.31, 17.43)
    for s, x0, x1 in ((-1, l, -TURM), (1, TURM, r)):
        w, west = Mauer(m, mf, R), (s < 0) == sued
        for x in FLANKE:
            for reihe in ('erstes', 'zweites', 'mezzanin'):
                w.fenster(s * x, reihe)
            if not sued and not west and x > 15:
                continue  # Nachbarhaus
            w.fenster(s * x, 'unteres')
            if not sued or west:
                w.kellerfenster(s * x)
            else:
                w.kellerfenster(s * x, 1.10, 2.42, 1.34, .17, 'raute')
                if x > 7:
                    w.kellerfenster(s * x, -3.58, -2.30, 1.26, .24, 'gerade')
        w.wand(x0, x1, FUSS, 24.2)
        stange(m, R.p(s * 5.0, .12, FUSS), R.p(s * 5.0, .12, 23.4), .075, ROHR)
    w = Mauer(m, mf, R, VOR_N)
    for x in (-TURMACHSE, TURMACHSE):
        w.bogenfenster(x, 1.56, 4.56, 8.35, 1.02, 0, 0, (6.20,), ring=True)
        w.bank(x, 1.06, 4.38, 4.56)
        korb(mf, w.R, x - .85, x + .85, 4.57, 6.17)
        w.bogenfenster(x, 1.54, 11.07, 15.42, 1.07, 11.07, 15.60, (12.42, 13.84))
        w.bank(x, 1.12, 10.88, 11.07)
        w.verdachung(x, 1.36, 15.89, 16.20)
        w.bogenfenster(x, 1.52, 17.55, 21.95, 1.05, 17.55, 22.55, (18.77, 20.34))
        w.bank(x, 1.12, 17.27, 17.55)
        w.verdachung(x, 1.33, 22.72, 23.12, .62)
        if sued:
            w.kellerfenster(x, 1.10, 2.42, 1.0, .17, 'raute')
    if not sued:
        w.kellerfenster(2.13, 1.24, 2.65, .62, .13, 'gerade')
        umriss = rechteck(-2.07, 1.05, -1.0, 2.30)  # Tür zum Ratskeller
        w.oeffnung(umriss, .30, .12, TUER, MARMOR)
        w.einfassung(-2.07, umriss, .80, -1.0, 2.62, .12, MARMOR)
        simsstueck(m, w.R, -3.0, -1.14, sims(2.60, 2.85, .30), MARMOR)
    w.wand(-TURM, TURM, FUSS, 24.2)


def quaderung(m):
    """Eckquader an den vier Hausecken und den Kanten der Risalite"""
    for R, l, r, b, n, tief in ((WEST, -22.70, 22.59, RISALIT, VOR_W, (1.1, 1.1)), (OST, -22.75, 22.52, RISALIT, VOR_W, (-8.2, -8.2)),
                                (NORD, -17.31, 17.43, TURM, VOR_N, (1.1, 1.1)), (SUED, -17.37, 17.37, TURM, VOR_N, (1.1, -8.2))):
        for x, s, vor, z in ((l, 1, 0, tief[0]), (-b, 1, n, tief[0]), (b, -1, n, tief[1]), (r, -1, 0, tief[1])):
            rand = 0 if vor else .055
            eckquader(m, R, x, s, 7.70, 23.30, vor, rand=rand)
            eckquader(m, R, x, s, z, 7.33, vor, (.96, .96), rand=rand, kanten=z + 4.2)
            if vor:
                kante(m, R, x, 0, vor + .055, FUSS, 23.4, HAUSTEIN, s < 0)


def umlauf(m):
    """Sockel und Gesimse, die um den Bau laufen, unterbrochen an Türen und hohen Fenstern"""
    profilzug(m, zug(*UMRISS), HAUPTGESIMS, zu=True, oben=PATINA)
    u, n, s = UMRISS, lambda x: (-.10, 17.43 - x), lambda x: (45.56, 17.37 + x)
    f = 3.14, 1.06  # Kanten der Bogenfenster in den Turmrisaliten
    profilzug(m, zug(n(f[0]), *u[18:], *u[:8], s(-f[0])), GURT)
    profilzug(m, zug(s(f[0]), *u[8:18], n(-f[0])), GURT)
    profilzug(m, zug(n(-f[1]), n(f[1])), GURT)
    profilzug(m, zug(s(-f[1]), s(f[1])), GURT)
    profilzug(m, zug(u[15], u[16], u[17], n(-2.87)), SOCKEL)
    profilzug(m, zug(n(-1.27), *u[18:], u[0], (7.40, 0)), SOCKEL)
    profilzug(m, zug((9.86, 0), u[1], u[2], (19.54, -.13)), SOCKEL)
    profilzug(m, zug((25.86, -.13), u[3], u[4], (35.54, 0)), SOCKEL)
    profilzug(m, zug((38.00, 0), *u[5:9]), SOCKEL)
    # Ostseite
    profilzug(m, zug(*u[9:15], (4.7, 34.74)), [(0, .70), (.08, .73), (.08, .90), (0, .95)])
    for teil in ((*u[9:13], (23.87, 34.87)), ((21.53, 34.87), u[13], u[14], (4.7, 34.74))):
        profilzug(m, zug(*teil), [(0, -.78), (.15, -.70), (.15, -.50), (0, -.42)], BLECH)
    kasten(m, OST, -22.88, -21.57, -1.14, .20, FUSS, .93, HAUSTEIN)


# ---------------------------------------------------------------- Portal
def portal(w):
    """Hauptportal: Säulen, Gebälk mit Inschrift und Balkon. Maße ab der Flucht der Seitenflügel"""
    m, mf, R = w.m, w.mf, WEST
    innen = bogenrund(3.46, -1.0, 5.77, 16)
    w.oeffnung(innen, .35, .10, TUER, MARMOR)
    lochwand(m, R, [(-3.10, -1.0), innen[0], *innen[:1:-1], innen[1], (3.10, -1.0), (3.10, 6.3), (-3.10, 6.3)], [], .23, MARMOR)
    for q in (-1, 1):
        kante(m, R, q * 3.10, 0, .23, -1.0, 6.3, MARMOR, q > 0)
        kasten(m, R, *sorted((q * 1.70, q * 2.06)), .2, .34, 3.71, 4.04, MARMOR)
        kasten(m, R, *sorted((q * 2.14, q * 2.74)), .2, .40, 1.06, 6.29, MARMOR)
        kasten(m, R, *sorted((q * 1.63, q * 3.16)), .1, 1.18, -1.0, .92, MARMOR)
        kasten(m, R, *sorted((q * 1.58, q * 3.21)), .1, 1.24, .90, 1.06, MARMOR)
        tafel(m, R, *sorted((q * 1.90, q * 2.90)), .16, .78, 1.20, ROTMARMOR)
        x, y, _ = R.p(q * 2.44, .85, 0)
        drehkoerper(m, x, y, [(.50, 1.05), (.50, 1.15), (.41, 1.28), (.39, 1.44), (.38, 3.2), (.32, 5.86), (.38, 5.92), (.34, 6.0), (.46, 6.16), (.48, 6.30)], 12, MARMOR)
    ring_aussen, ring_innen = bogenrund(3.92, 3.9, 6.0, 16), bogenrund(3.46, 3.9, 5.77, 16)
    laibung(m, R, ring_aussen, .32, ring_innen, .32, MARMOR)
    laibung(m, R, ring_aussen[::-1], .32, ring_aussen[::-1], .2, MARMOR)
    laibung(m, R, ring_innen, .32, ring_innen, .2, MARMOR)
    kasten(m, R, -.24, .24, .2, .5, 5.71, 6.3, MARMOR)
    # Gebälk: Architrav, Fries mit rötlichen Feldern, Inschrifttafel
    kasten(m, R, -3.16, 3.16, 0, 1.16, 6.29, 6.57, MARMOR)
    kasten(m, R, -3.08, 3.08, 0, 1.0, 6.57, 7.14, MARMOR)
    for x in (-2.35, 2.35, -1.38, 1.38):
        tafel(m, R, x - .34, x + .34, 6.64, 7.07, 1.03, ROTMARMOR)
    for x in (-2.88, -1.86, 1.86, 2.88):
        kasten(m, R, x - .13, x + .13, 1.0, 1.09, 6.57, 7.12, MARMOR)
    kasten(m, R, -1.0, 1.0, 1.0, 1.19, 6.47, 7.12, MARMOR)
    tafel(m, R, -.92, .92, 6.53, 7.06, 1.215, '#8E887B')
    for text, z, h in (('PVBLICO CONSILIO', 6.83, .17), ('PVBLICÆ SALVTI', 6.59, .17), ('MDCXX', 6.36, .13)):
        schrift(mf, R, text, 0, z, h, 1.235 if z > 6.5 else 1.18, '#F2B640')
    simsstueck(m, R, -3.4, 3.4, [(0, 7.10), (1.05, 7.12), (1.30, 7.22), (1.42, 7.34), (0, 7.36)], MARMOR)
    kasten(m, R, -3.9, 3.9, 0, 1.70, 7.32, 7.59, HAUSTEIN)
    # Brüstung des Balkons
    for q in (-1, 1):
        kasten(m, R, *sorted((q * 3.02, q * 3.40)), 1.14, 1.52, 7.59, 8.64, ROTMARMOR)
        kasten(m, R, *sorted((q * 3.04, q * 3.40)), 0, 1.30, 8.62, 8.82, MARMOR)
        kasten(m, R, *sorted((q * 3.04, q * 3.40)), 0, 1.20, 7.59, 7.76, MARMOR)
        for i in range(3):
            baluster(m, R, q * 3.22, .22 + .34 * i, 7.76, 8.63, MARMOR)
        for i in range(7):
            baluster(m, R, q * (.46 + .37 * i), 1.33, 7.76, 8.63, MARMOR)
    kasten(m, R, -.22, .22, 1.14, 1.52, 7.59, 8.64, ROTMARMOR)
    quader(m, R, -3.40, 3.40, 1.12, 1.54, 8.62, 8.82, MARMOR, boden=True)
    quader(m, R, -3.40, 3.40, 1.14, 1.52, 7.59, 7.76, MARMOR)
    # Tür: zwei Flügel mit Sternmuster, darüber Querbalken und Bronzerelief mit Greifen und Zirbelnuss
    T, bronze = versetzt(R, 0, -.22), '#4A4D50'
    blatt(m, T, [(x, max(z, 3.86)) for x, z in bogenrund(3.44, 3.86, 5.76, 16)], .02, '#262A30')
    kasten(m, T, -1.73, 1.73, 0, .14, 3.62, 3.88, RAHMEN)
    kasten(m, T, -.05, .05, 0, .08, -.4, 3.62, '#6B7078')
    for q in (-1, 1):
        for i in range(8):  # achtzackiger Stern
            w0 = math.pi * i / 4
            d = lambda r, w: (q * .88 + r * math.cos(w), 1.81 + r * math.sin(w))
            m.flaeche([T.p(d(0, 0)[0], .03, 1.81), T.p(d(.17, w0 - math.pi / 8)[0], .02, d(.17, w0 - math.pi / 8)[1]), T.p(d(.42, w0)[0], .02, d(.42, w0)[1])], '#463C36')
            m.flaeche([T.p(d(0, 0)[0], .03, 1.81), T.p(d(.42, w0)[0], .02, d(.42, w0)[1]), T.p(d(.17, w0 + math.pi / 8)[0], .02, d(.17, w0 + math.pi / 8)[1])], '#2A2320')
        for s in (-1, 1):  # Leisten laufen im Winkel auf die Achse des Flügels zu
            for i in range(7):
                for h in (-1, 1):
                    z0 = .40 + .34 * i
                    k = min(1, (1.76 - z0) / .95)
                    if k > .1:
                        band(mf, T, [(q * .88 + h * .02, 1.81 + s * z0), (q * .88 + h * (.02 + .76 * k), 1.81 + s * (z0 + .95 * k))], .035, .015, '#1F1A18')
        greif = ((-.71, 5.32), (-.58, 5.42), (-.42, 5.37), (-.34, 5.24), (-.44, 5.19), (-.47, 5.04), (-.34, 4.82), (-.17, 4.57), (-.21, 4.48), (-.41, 4.59), (-.52, 4.48), (-.44, 4.25), (-.54, 3.98),
                 (-.73, 3.98), (-.67, 4.22), (-.80, 4.40), (-1.01, 4.22), (-1.19, 4.07), (-1.23, 4.18), (-1.07, 4.40), (-1.01, 4.59), (-1.30, 4.72), (-1.38, 4.89), (-1.19, 5.02), (-.92, 5.04), (-.77, 5.15))
        relief(m, T, [(-q * x, z) for x, z in greif], .10, bronze)
        for cx, cz, r in ((1.40, 4.12, .17), (1.02, 4.02, .11), (.98, 5.27, .10)):
            band(mf, T, [(q * (cx + r * (1 - i / 14) * math.cos(.8 * i)), cz + r * (1 - i / 14) * math.sin(.8 * i)) for i in range(12)], .035, .06, bronze)
    relief(m, T, [(-.12, 4.62), (.12, 4.62), (.23, 4.80), (.24, 5.02), (.14, 5.28), (0, 5.40), (-.14, 5.28), (-.24, 5.02), (-.23, 4.80)], .20, bronze)
    relief(m, T, [(-.16, 3.90), (.16, 3.90), (.12, 4.16), (.24, 4.40), (.16, 4.60), (-.16, 4.60), (-.24, 4.40), (-.12, 4.16)], .15, bronze)
    for i in range(4):
        for q in (-1, 1):
            band(mf, T, [(-q * .17, 4.76 + i * .13), (q * .17, 4.86 + i * .13)], .018, .22, '#25282B')
    kasten(m, R, -3.7, 3.7, 0, 1.75, -1.2, -.08, HAUSTEIN)
    kasten(m, R, -4.1, 4.1, 0, 2.15, -1.2, -.30, HAUSTEIN)


def baluster(m, R, x, n, z0, z1, farbe, r=.12, k=4):
    h = z1 - z0
    drehkoerper(m, *R.p(x, n, 0)[:2], [(r * .75, z0), (r, z0 + .30 * h), (r * .55, z1)], k, farbe, math.atan2(R.u[1], R.u[0]) + (math.pi / 4 if k == 4 else -math.pi / 2))


# Buchstaben als Striche in einem Feld von 4 × 6 Einheiten
STRICHE = {'P': '0006 0646 4643 4303', 'V': '0620 2046', 'B': '0006 0636 3643 4303 4340 4000', 'L': '0600 0040', 'I': '2026', 'C': '4606 0600 0040', 'O': '0006 0646 4640 4000',
           'N': '0006 0640 4046', 'M': '0006 0622 2246 4640', 'D': '0006 0626 2644 4442 4220 2000', 'X': '0046 0640', 'S': '4606 0603 0343 4340 4000', 'A': '0026 2640 1333', 'Æ': '0026 2620 2040 2646 0323 2343', 'T': '2026 0646'}


def schrift(m, R, text, x, z, h, n, farbe):
    """Vergoldete Inschrift, um x zentriert"""
    e = h / 6
    b0 = .72 * e  # schmale Buchstaben
    x -= (len(text) * 5.7 - 1.7) * b0 / 2
    for b in text:
        for s in STRICHE.get(b, '').split():
            i, j, k, l = map(int, s)
            band(m, R, [(x + i * b0, z + j * e), (x + k * b0, z + l * e)], .017, n, farbe)
        x += 5.7 * b0


# ---------------------------------------------------------------- über dem Hauptgesims
def balustrade(m, p, q, frei, pfosten):
    """Brüstung von p nach q (a, t), frei = Platz für die Postamente an den Enden, pfosten = Postament mit Kugel"""
    R, l = wand(ort(*p), ort(*q))
    quader(m, R, 0, l, -.52, -.05, 24.2, 24.97, HAUSTEIN)
    quader(m, R, 0, l, -.48, -.02, 26.05, 26.30, WETTER, boden=True)
    quader(m, R, pfosten - .30, pfosten + .30, -.55, .03, 24.9, 26.47, WETTER)
    x, y, _ = R.p(pfosten, -.26, 0)
    drehkoerper(m, x, y, [(.22, 26.47), (.10, 26.70), (.12, 26.95)], 6, WETTER)
    kugel(m, x, y, 27.19, .28, WETTER, 7, 4)
    for u0, u1 in ((frei[0], pfosten - .30), (pfosten + .30, l - frei[1])):
        zahl = max(1, round((u1 - u0) / .43))
        for i in range(zahl):
            baluster(m, R, u0 + (u1 - u0) * (i + .5) / zahl, -.25, 24.95, 26.08, WETTER, .14, 3)


def terrassen(m):
    """Flache Dächer an den vier Ecken mit Brüstung und Obelisken"""
    for a, t, pf, qf in (((.47, 12.83), (.47, 12.8), 6.70, 6.96), ((32.57, 44.85), (.47, 12.77), 5.87, 6.70), ((32.57, 44.98), (21.93, 34.27), 6.13, 5.87), ((.62, 12.83), (22.03, 34.27), 6.96, 6.0)):
        platte(m, [ort(a[0], t[0]), ort(a[1], t[0]), ort(a[1], t[1]), ort(a[0], t[1])], 24.65, PLATTEN)
    balustrade(m, (.066, 12.83), (0, 0), (.1, .95), 12.83 - 6.73)
    balustrade(m, (0, 0), (12.83, 0), (.95, .1), 6.96)
    balustrade(m, (32.57, 0), (45.29, 0), (.1, .95), 38.44 - 32.57)
    balustrade(m, (45.29, 0), (45.35, 12.77), (.95, .1), 6.67)
    balustrade(m, (45.39, 21.97), (45.45, 34.74), (.1, .95), 28.07 - 21.97)
    balustrade(m, (45.45, 34.74), (32.57, 34.74), (.95, .1), 45.45 - 38.44)
    balustrade(m, (12.83, 34.74), (.18, 34.74), (.1, .95), 12.83 - 6.96)
    balustrade(m, (.18, 34.74), (.115, 22.03), (.95, .1), 34.74 - 28.13)
    for a, t in ((.46, .46), (44.83, .46), (44.98, 34.28), (.64, 34.28)):
        R = rahmen((a, t), (1, 0))
        quader(m, R, -.50, .50, -.50, .50, 24.2, 26.52, WETTER)
        quader(m, R, -.56, .56, -.56, .56, 26.50, 26.67, WETTER, boden=True)
        x, y, _ = R.p(0, 0, 0)
        drehkoerper(m, x, y, [(.66, 26.67), (.62, 27.0), (.55, 27.05), (.05, 32.2)], 4, OBELISK, math.atan2(U[1], U[0]) + math.pi / 4)
        kugel(m, x, y, 32.36, .17, GOLD, 6, 4)


def mittelbau(m, mf):
    """Giebelhaus über dem Hauptgesims: Nord- und Südwand, Gesimse, Dach und die Zwischenbauten zu den Türmen"""
    for R, zeichen in ((rahmen((12.83, 17.37), (0, -1)), -1), (rahmen((32.57, 17.37), (0, 1)), 1)):
        w = Mauer(m, mf, R)
        for x in (q * a for a in (5.95, 9.73, 13.43) for q in (-1, 1)):
            w.fenster(x, 'giebel_unten')
            w.fenster(x, 'giebel_oben')
        w.wand(-17.5, 17.5, 24.2, 33.4)
        for x0, x1 in ((4.4, 4.87), (7.52, 8.17), (11.27, 11.86), (15.07, 17.5)):
            for q in (-1, 1):
                tafel(m, R, *sorted((q * x0, q * x1)), 24.6, 33.0, .04, HAUSTEIN)
        for z0, z1 in ((24.6, 25.25), (32.64, 33.0)):
            tafel(m, R, -17.5, 17.5, z0, z1, .045, HAUSTEIN)
        for q in (-1, 1):
            eckquader(m, R, q * 17.5, -q, 24.65, 32.5, .04)
            kante(m, R, q * 17.5, 0, .095, 24.2, 33.1, HAUSTEIN, q > 0)
        simsstueck(m, R, -16.1, 16.1, [(.04, 32.62), (.12, 32.70), (.34, 32.95), (.44, 33.12), (.44, 33.26), (0, 33.34)], oben=PATINA)
        a = FIRST[0] + zeichen * 10.3
        dach(m, [(*ort(a, 1.2), 33.15), (*ort(a, 33.5), 33.15), (*ort(FIRST[0], 33.5), FIRST[1]), (*ort(FIRST[0], 1.2), FIRST[1])], HAUPTDACH)
        for t in (6, 11):
            dachfenster(m, FIRST[0] + zeichen * 5.2, t, zeichen)
        # Zwischenbau
        a0, a1 = (9.35, 12.83) if zeichen < 0 else (32.57, 36.73)
        for S, l in ((rahmen(((a0 + a1) / 2, 12.84), (1, 0)), 1), (rahmen(((a0 + a1) / 2, 22.0), (-1, 0)), -1)):
            w, b = Mauer(m, mf, S), (a1 - a0) / 2
            c = -l * zeichen * .43
            w.oeffnung(rechteck(c, 1.40, 30.0, 31.55), innen=RAHMEN)
            w.einfassung(c, rechteck(c, 1.40, 30.0, 31.55), .90, 29.8, 31.75)
            w.sprossen(c, 1.40, 30.0, 31.55, 4)
            w.oeffnung(schieben(c, bogenrund(1.80, 24.9, 28.35)), innen=RAHMEN)
            w.bogenring(c, 1.80, 24.9, 28.35, .20)
            w.sprossen(c, 1.80, 24.9, 28.35, 6, (26.4,), rund=True)
            w.wand(-b, b, 24.2, 32.4)
            simsstueck(m, S, -b, b, [(.02, 32.05), (.10, 32.10), (.22, 32.23), (.22, 32.32), (0, 32.36)], oben=BLECH)
            t = 12.55 if l > 0 else 22.29
            blechdach(m, mf, (*ort(a0, t), 32.36), (*ort(a1, t), 32.36), (*ort(a1, 17.42), 33.6), (*ort(a0, 17.42), 33.6), 6, KUPFER)
    for pfad in (((12.83, 1.33), (12.83, -.13), (32.57, -.13), (32.57, 1.33)), ((32.57, 33.41), (32.57, 34.87), (12.83, 34.87), (12.83, 33.41))):
        profilzug(m, zug(*pfad), TRAUFE, oben=PATINA, enden=.42)


def dachfenster(m, a, t, s):
    """Flaches Fenster auf der Dachschräge, s = -1 auf der Nordseite"""
    w = math.atan(.951)
    p = lambda x, y, n: (*ort(a + s * (y * math.cos(w) + n * math.sin(w)), t + x), FIRST[1] - abs(a - FIRST[0]) * .951 - y * math.sin(w) + n * math.cos(w))
    rahmenteil = lambda x, y, n: [p(-x, -y, n), p(-x, y, n), p(x, y, n), p(x, -y, n)]
    oben, unten = rahmenteil(.38, .50, .16), rahmenteil(.38, .50, -.02)
    m.flaeche(oben[::s], BLECH)
    m.flaeche(rahmenteil(.29, .41, .18)[::s], GLAS)
    for i in range(4):
        k = (i + 1) % 4
        m.flaeche([unten[i], unten[k], oben[k], oben[i]][::s], BLECH)


# ---------------------------------------------------------------- Giebel
def nische(m, R, x, b, z0, z1, tief, farbe, k=6, j=4):
    """Halbrunde Wandnische mit Viertelkugel"""
    r, zk = b / 2, z1 - b / 2
    q = lambda i, h: R.p(x - r * math.cos(math.pi * i / k) * math.cos(h), -tief * math.sin(math.pi * i / k) * math.cos(h), zk + r * math.sin(h))
    unten = lambda i: q(i, 0) * (1, 1, 0) + (0, 0, z0)
    for i in range(k):
        m.flaeche([unten(i), unten(i + 1), q(i + 1, 0), q(i, 0)], farbe)
        for h in range(j):
            u, o = math.pi / 2 * h / j, math.pi / 2 * (h + 1) / j
            m.flaeche([q(i, u), q(i + 1, u), q(i + 1, o), q(i, o)][:4 if h < j - 1 else 3], farbe)
    m.flaeche([unten(i) for i in range(k + 1)][::-1], farbe)


def giebel(m, mf, R, west):
    """Ziergiebel mit Voluten, Nischen, Doppeladler und Zirbelnuss"""
    R, p = versetzt(R, 0, VOR_W), versetzt(R, 0, VOR_W).p
    kreis = lambda cx, cz, r, winkel: [(cx + r * math.cos(math.radians(w)), cz + r * math.sin(math.radians(w))) for w in winkel]
    links = [(-8.6, 33.45), *kreis(-8.32, 34.80, .93, (250, 225, 200, 175, 150, 118)), (-8.12, 35.79), (-7.66, 36.0), (-7.36, 36.2), (-7.0, 36.58), (-6.74, 36.95), (-6.60, 37.2),
             (-6.72, 37.34), (-6.92, 37.52), (-6.98, 37.85), (-6.96, 38.20), (-6.84, 38.46), (-6.5, 38.62), (-6.3, 38.62), (-6.3, 40.38), (-5.40, 40.38)]
    umriss = [links[0], *spiegeln(links)[::-1], (0, 43.60), *links[:0:-1]]
    nischen = [schieben(x, bogenrund(1.54, 34.33, 38.59)) for x in (-4.36, 4.36)]
    lochwand(m, R, umriss, nischen, 0, HAUSTEIN)
    lochwand(m, Rahmen(R.p(0, -1.46, 0)[:2], -R.u[:2]), [(-a, z) for a, z in umriss[::-1]], [], 0, HAUSTEIN)
    for (a, z), (b, y) in zip(umriss[1:], umriss[2:] + umriss[:1]):
        if max(abs(a), abs(b)) > 5.41:  # auf der Giebelschräge liegt das Hauptgesims
            m.flaeche([p(a, .07, z), p(a, -1.46, z), p(b, -1.46, y), p(b, .07, y)], BLECH if b < a - .04 else HAUSTEIN)
    k = np.array(umriss)
    d = np.roll(k, -1, 0) - np.roll(k, 1, 0)
    laibung(m, R, umriss, .07, [tuple(x) for x in k + np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None] * .14], .003, HAUSTEIN)
    m.flaeche([p(-10.3, -1.42, 33.15), p(10.3, -1.42, 33.15), p(0, -1.42, 42.93)], HAUSTEIN)  # Stirn des Dachs
    m.flaeche([p(-9.95, .02, 33.51), p(9.95, .02, 33.51), p(9.95, -1.45, 33.51), p(-9.95, -1.45, 33.51)], PATINA)  # Boden hinter den Voluten
    for q in (-1, 1):
        # Volute: weißes Feld und Schnecken
        feld = [(q * a, z) for a, z in ((-6.48, 36.58), (-7.62, 35.45), (-7.17, 34.71), (-7.32, 34.14), (-6.49, 34.11))]
        lochwand(m, R, feld if Polygon(feld).exterior.is_ccw else feld[::-1], [], .02, PUTZ)
        for cx, cz, r, n in ((8.32, 34.80, .76, 26), (6.60, 37.95, .29, 14)):
            spirale = [(q * cx - q * r * (1 - .85 * i / n) * math.cos(4.2 * math.pi * i / n - 1.2), cz + r * (1 - .85 * i / n) * math.sin(4.2 * math.pi * i / n - 1.2)) for i in range(n + 1)]
            relief(m, R, ring(q * cx, cz, r, 18), .07, HAUSTEIN)
            band(m, R, spirale, .05 + .05 * r, .085, FUGE)
        # Pilaster
        for x0, x1 in ((2.56, 3.19), (5.56, 6.22)):
            a, b = sorted((q * x0, q * x1))
            kasten(m, R, a, b, 0, .16, 34.15, 38.85, HAUSTEIN)
            kasten(m, R, a - .08, b + .08, 0, .25, 33.5, 34.2, HAUSTEIN)
            kasten(m, R, a - .07, b + .07, 0, .24, 38.80, 39.0, HAUSTEIN)
        # Nische mit kleinem Fenster
        x = q * 4.36
        nische(m, R, x, 1.54, 34.33, 38.59, .60, '#AEA68D')
        laibung(m, R, schieben(x, bogenrund(1.98, 37.55, 38.81)), .06, schieben(x, bogenrund(1.54, 37.55, 38.59)), .06, HAUSTEIN)
        for s in (-1, 1):
            kasten(m, R, *sorted((x + s * .74, x + s * 1.04)), 0, .14, 37.43, 37.67, HAUSTEIN)
            kasten(m, R, *sorted((x + s * .77, x + s * .98)), 0, .07, 36.9, 37.43, HAUSTEIN)
        kasten(m, R, x - .14, x + .14, 0, .20, 38.45, 39.0, HAUSTEIN)
        bogen(m, R, x, .92, 34.74, 36.40, -.50, HAUSTEIN, 6)
        bogen(m, R, x, .64, 34.84, 36.23, -.48, GLAS, 6)
        tafel(mf, R, x - .02, x + .02, 34.84, 36.2, -.455, RAHMEN)
        tafel(mf, R, x - .32, x + .32, 35.45, 35.49, -.455, RAHMEN)
        kasten(m, R, x - .88, x + .88, 0, .10, 34.17, 34.34, HAUSTEIN)
        # Schultern mit Kugeln
        simsstueck(m, R, *sorted((q * 3.42, q * 6.30)), [(.05, 38.98), (.12, 39.0), (.14, 39.3), (0, 39.36)])
        tafel(m, R, *sorted((q * 3.62, q * 5.44)), 39.40, 39.92, .02, PUTZ)
        kasten(m, R, *sorted((q * 5.50, q * 6.30)), 0, .14, 39.3, 39.7, HAUSTEIN)
        simsstueck(m, R, *sorted((q * 3.42, q * 6.50)), [(.08, 39.62), (.22, 39.74), (.45, 39.90), (0, 39.94)])
        simsstueck(m, R, *sorted((q * 3.42, q * 6.77)), [(.45, 39.90), (.82, 40.04), (.90, 40.20), (.90, 40.38), (0, 40.42)], oben=PATINA)
        quader(m, R, *sorted((q * 6.2, q * 6.50)), -1.46, .06, 39.62, 39.94, HAUSTEIN, boden=True)
        quader(m, R, *sorted((q * 6.2, q * 6.77)), -1.46, .45, 39.90, 40.36, HAUSTEIN, boden=True)
        x, y, _ = p(q * 5.82, .30, 0)
        drehkoerper(m, x, y, [(.24, 40.36), (.12, 40.55), (.12, 40.86)], 6, KUPFER)
        kugel(m, x, y, 41.2, .36, KUPFER, 8, 5, 1.18)
        # schräges Hauptgesims, Profil: Ausladung und Abstand unter der Außenlinie
        kontur = [(-1.46, 0), (.95, 0), (.95, .38), (.75, .50), (.45, .73), (.45, .95), (.30, 1.38), (.10, 1.65), (0, 1.67)]
        for i, ((n0, d0), (n1, d1)) in enumerate(zip(kontur, kontur[1:])):
            f = [p(q * (3.24 - d0) / .6, n0, 40.38), p(0, n0, 43.62 - d0), p(0, n1, 43.62 - d1), p(q * (3.24 - d1) / .6, n1, 40.38)]
            m.flaeche(f[::q], PATINA if i == 0 else HAUSTEIN)
        for t in shapely.constrained_delaunay_triangles(Polygon([((3.24 - d) / .6, n) for n, d in kontur])).geoms:  # Schnitt über den Schultern
            m.flaeche([p(q * x, n, 40.38) for x, n in list(orient(t).exterior.coords)[:3]][::q], HAUSTEIN)
        lochwand(m, R, [(q * .72, 40.24), (q * 2.35, 40.24), (q * .72, 41.20)][::q], [], .05, FUGE)
    # Mittelfeld mit Doppeladler
    tafel(m, R, -2.54, 2.54, 33.92, 39.10, .03, PUTZ)
    tafel(m, R, -2.25, 2.25, 34.21, 38.79, .05, GELB)
    doppeladler(m, mf, R)
    # vorgezogenes Gebälk mit Triglyphen
    simsstueck(m, R, -3.46, 3.46, [(.10, 38.98), (.30, 39.0), (.32, 39.3), (0, 39.36)])
    kasten(m, R, -3.40, 3.40, 0, .26, 39.3, 39.75, HAUSTEIN)
    for i in range(-3, 4):
        kasten(m, R, i * .98 - .19, i * .98 + .19, .2, .36, 39.32, 39.74, HAUSTEIN)
        for x in (-.09, .03):
            tafel(mf, R, i * .98 + x, i * .98 + x + .05, 39.34, 39.68, .38, FUGE)
    simsstueck(m, R, -3.62, 3.62, [(.20, 39.70), (.40, 39.78), (.66, 39.94), (.70, 40.08), (0, 40.16)], oben=PATINA)
    # Giebelfeld mit Rundfenster
    m.flaeche([p(-2.75, .02, 40.14), p(2.75, .02, 40.14), p(0, .02, 41.95)], PUTZ)
    laibung(m, R, ring(0, 41.0, .67, 16), .12, ring(0, 41.0, .43, 16), .12, HAUSTEIN)
    laibung(m, R, ring(0, 41.0, .67, 16)[::-1], .12, ring(0, 41.0, .67, 16)[::-1], 0, HAUSTEIN)
    scheibe(m, R, 0, 41.0, .44, .06, '#D9D6CC', 16)
    zirbelnuss(m, *p(0, -.45, 0)[:2], west)


def doppeladler(m, mf, R):
    """Reichsadler auf goldenem Grund"""
    R = Rahmen(R.p(0, 0, 34.21), R.u[:2])
    lochwand(m, R, [tuple(int(k) / 100 for k in q.split(',')) for q in ADLERUMRISS.split()], [], .08, ADLER)
    # Nimben, Krone, Schwert und Reichsapfel
    for q in (-1, 1):
        band(m, R, ring(q * .66, 3.73, .32, 14), .06, .065, ROT, True)
    lochwand(m, R, [(-.34, 3.86), (.34, 3.86), (.42, 4.22), (.18, 4.10), (0, 4.30), (-.18, 4.10), (-.42, 4.22)], [], .095, ROT)
    tafel(m, R, -.36, .36, 3.82, 3.92, .11, GELB)
    tafel(m, R, -.025, .025, 4.25, 4.44, .095, ROT)
    band(m, R, [(-1.16, .65), (-1.85, 2.66)], .11, .10, ROT)
    band(m, R, [(-1.62, 1.0), (-1.05, 1.2)], .09, .115, ROT)
    scheibe(m, R, 1.35, 1.07, .30, .095, ROT, 14)
    band(m, R, [(1.07, 1.10), (1.63, 1.10)], .05, .11, GELB)
    band(m, R, [(1.35, 1.10), (1.35, 1.62)], .05, .11, ROT)
    band(m, R, [(1.24, 1.50), (1.46, 1.50)], .05, .125, ROT)
    for q in (-1, 1):  # Schwungfedern
        for dx, z0, dz in ((1.90, 3.0, .55), (1.85, 2.55, .30), (1.75, 2.15, .10), (1.45, 1.75, -.05)):
            band(mf, R, [(q * .55, 2.35 + (z0 - 2.35) * .25), (q * dx, z0 + dz)], .025, .095, '#3A3D45')


def zirbelnuss(m, x, y, west):
    """Das Augsburger Stadtzeichen auf der Giebelspitze, im Westen auf einem Kapitell"""
    w, z = math.atan2(U[1], U[0]) + math.pi / 4, 43.35
    if west:
        drehkoerper(m, x, y, [(.52, z), (.52, 43.75), (.34, 43.85), (.30, 44.35), (.42, 44.75), (.62, 45.05), (.68, 45.10), (.68, 45.30), (.10, 45.34)], 8, ZIRBEL, w)
        z = 45.30
    else:
        drehkoerper(m, x, y, [(.52, z), (.52, 43.72), (.30, 43.85), (.34, 44.05), (.10, 44.1)], 8, ZIRBEL, w)
        z = 44.05
    drehkoerper(m, x, y, [(.13, z), (.13, z + .2)], 6, ZIRBEL)
    # Zapfen: Reihen versetzter Schuppen
    form = [(.26, .20), (.50, .55), (.58, 1.05), (.55, 1.50), (.42, 1.95), (.22, 2.28), (0, 2.46)]
    k = 9
    q = lambda i, j: (x + form[j][0] * math.cos(2 * math.pi * (i + .5 * (j % 2)) / k), y + form[j][0] * math.sin(2 * math.pi * (i + .5 * (j % 2)) / k), z + form[j][1])
    for j in range(len(form) - 1):
        for i in range(k):
            v = i + (j % 2)
            m.flaeche([q(i, j), q(i + 1, j), q(v, j + 1)], ZIRBEL)
            m.flaeche([q(i + 1, j), q(v + 1, j + 1), q(v, j + 1)], '#4C7667')
    m.flaeche([q(i, 0) for i in range(k)][::-1], ZIRBEL)


# ---------------------------------------------------------------- Türme
def eckstreifen(m, R, x, n0, n, z0, z1, farbe=HAUSTEIN):
    """Senkrechter Streifen an beiden Enden einer Achteckseite, stößt auf Gehrung an den der Nachbarseite"""
    e, i = ((4 + v) * math.tan(math.pi / 8) for v in (n, n0))
    for q in (-1, 1):
        tafel(m, R, *sorted((q * x, q * e)), z0, z1, n, farbe)
        kante(m, R, q * x, n0, n, z0, z1, farbe, q < 0)
        for z, s in ((z0, -q), (z1, q)):
            m.flaeche([R.p(q * x, n, z), R.p(q * e, n, z), R.p(q * i, n0, z), R.p(q * x, n0, z)][::s], farbe)


def turm(m, mf, sued):
    """Turmblock mit Achteck und Zwiebelhaube"""
    a0, a1, t0, t1, mitte = (36.73, 45.55, 12.75, 21.93, (41.12, 17.39)) if sued else (-.09, 9.35, 12.84, 22.03, (4.61, 17.44))
    am, tm, h, b = (a0 + a1) / 2, (t0 + t1) / 2, (a1 - a0) / 2, (t1 - t0) / 2
    w = Mauer(m, mf, SUED if sued else NORD, VOR_N)
    for x in (-TURMACHSE, TURMACHSE):
        w.fenster(x, 'turm_unten')
        w.fenster(x, 'turm_oben')
    w.wand(-TURM, TURM, 24.2, 33.2)
    for x0, x1 in ((-TURM, -3.75), (-.35, .35), (3.75, TURM)):
        tafel(m, w.R, x0, x1, 24.2, 33.1, .04, HAUSTEIN)
    for z0, z1 in ((24.2, 25.2), (32.75, 33.1)):
        tafel(m, w.R, -TURM, TURM, z0, z1, .045, HAUSTEIN)
    for R in (rahmen((am, t0), (1, 0)), rahmen((am, t1), (-1, 0))):
        w = Mauer(m, mf, R)
        w.fenster(0, 'turm_seite')
        w.wand(-h, h, 24.2, 33.2)
        for q in (-1, 1):
            eckquader(m, R, q * h, -q, 24.65, 33.05, rand=.045)
            kante(m, R, q * (h + .045), -.05, .055, 24.2, 33.1, HAUSTEIN, q > 0)
    tafel(m, rahmen((a0 if sued else a1, tm), (0, -1 if sued else 1)), -b, b, 24.2, 33.2, 0, PUTZ)
    profilzug(m, zug((a0, t0), (a1, t0), (a1, t1), (a0, t1)), TURMGESIMS, zu=True, oben=KUPFER)
    # Kupferdach zwischen Gesims und Achteck, an den Ecken steigt ein Grat zur Schrägseite auf
    k, s = 4.3, 4.3 * math.tan(math.pi / 8)
    e = lambda x, y, z: (*ort(mitte[0] + x, mitte[1] + y), z)
    rand = lambda x, y: (*ort(a0 - .5 if x < 0 else a1 + .5, t0 - .5 if y < 0 else t1 + .5), 34.05)
    for x, y in ((1, 0), (0, 1), (-1, 0), (0, -1)):
        dach(m, [rand(x or -y, y or -x), rand(x or y, y or x), e(x * k + abs(y) * y * s if x == 0 else x * k, y * k + (x * s if y == 0 else 0), 34.5),
                 e(x * k - (y * s if x == 0 else 0), y * k - (x * s if y == 0 else 0), 34.5)], KUPFER)
    for x in (-1, 1):
        for y in (-1, 1):
            spitze = e(x * k * .7072, y * k * .7072, 35.5)
            for z in (e(x * k, y * s, 34.5), e(x * s, y * k, 34.5)):
                dach(m, [rand(x, y), z, spitze], KUPFER)
    # Achteck
    x, y = ort(*mitte)
    dreh = math.atan2(U[1], U[0])
    kranz = lambda profil: drehkoerper(m, x, y, [(r / math.cos(math.pi / 8), z) for r, z in profil], 8, HAUSTEIN, dreh + math.pi / 8)
    kranz([(4.34, 34.30), (4.34, 34.62), (4.24, 34.75), (3.98, 34.79)])
    kranz([(3.98, 35.52), (4.14, 35.60), (4.16, 35.95), (4.25, 36.08), (4.25, 36.18), (3.98, 36.26)])
    kranz([(3.98, 43.78), (4.20, 43.84), (4.22, 44.20), (4.16, 44.24), (4.16, 44.62), (4.34, 44.72), (4.52, 44.92), (4.62, 45.02), (4.62, 45.19), (4.2, 45.24)])
    for i in range(8):
        d = np.array((math.cos(dreh + i * math.pi / 4), math.sin(dreh + i * math.pi / 4)))
        R = Rahmen(np.array((x, y)) + d * 4, (-d[1], d[0]))
        w = Mauer(m, mf, R)
        w.bogenfenster(0, .84, 37.38, 39.96, .71, 37.38, 40.12, felder=6)
        w.bank(0, .78, 37.12, 37.38, .13)
        w.verdachung(0, .86, 40.12, 40.47, n=.24)
        for q in (-1, 1):
            kasten(m, R, *sorted((q * .42, q * .76)), 0, .10, 39.15, 39.31, HAUSTEIN)
        rund = ring(0, 42.03, .43, 10)
        w.oeffnung(rund)
        w.einfassung(0, rund, .73, 41.27, 42.72)
        w.verdachung(0, .98, 42.66, 42.90, n=.22)
        for q in (-1, 1):
            relief(m, R, [(q * .95, 42.86), (q * .30, 43.14), (q * .30, 43.32), (q * .95, 43.04)], .18, HAUSTEIN)
        w.wand(-1.657, 1.657, 34.3, 44.0)
        eckstreifen(m, R, 1.05, 0, .06, 36.2, 43.85)
        eckstreifen(m, R, 1.30, .06, .18, 36.3, 43.3)
        eckstreifen(m, R, 1.20, 0, .30, 34.6, 36.36)
        eckstreifen(m, R, 1.25, .06, .26, 43.23, 43.5)
        eckstreifen(m, R, 1.22, .06, .32, 43.5, 43.86)
        dreiecksgiebel(m, R, 0, 1.96, 45.19, .95, .78, HAUSTEIN, HAUSTEIN, .64, True)
        stange(mf, R.p(0, .46, 45.9), R.p(0, .60, 46.6), .03, KUPFER)
    drehkoerper(m, x, y, HAUBE, 8, KUPFER, dreh + math.pi / 8)
    kugel(m, x, y, 57.5, .45, GOLD, 10, 6, 1.24)


def rathaus():
    m = Netz()
    fein = {seite: Netz() for seite in ('west', 'ost', 'nord', 'sued', 'oben')}
    front(m, fein['west'], WEST, False)
    front(m, fein['ost'], OST, True)
    flanke(m, fein['nord'], NORD, False)
    flanke(m, fein['sued'], SUED, True)
    quaderung(m)
    umlauf(m)
    terrassen(m)
    mittelbau(m, fein['oben'])
    giebel(m, fein['west'], WEST, True)
    giebel(m, fein['ost'], OST, False)
    for sued in (False, True):
        turm(m, fein['oben'], sued)
    for n in (m, *fein.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Rathaus': {'Stein': m}, **{f'Rathaus_{seite}_fein': {'Stein': n} for seite, n in fein.items()}}
