"""Schaezlerpalais (Karl Albert von Lespilliez, 1765 bis 1770).

Grundriss und Firste nach dem amtlichen Gebäudemodell. Schauseite, Nordseite und Dach sind an fünf Fotos von 2007 bis 2024 ausgemessen,
die Gartenseite an einem Panorama von 2015, Gauben und Kamine im Luftbild. Am Hof westlich des Zwischenbaus kragen die Obergeschosse
über den amtlichen Umriss aus, das zeigen Oberflächenmodell und Gartenfoto. Die übrigen Hofwände sieht man auf keinem freien Foto,
ihre Fenster folgen dieser Seite.

An jeder Wand zählt a von außen gesehen nach rechts, an der Schauseite ab der Mitte, sonst ab der Ecke. n zeigt nach außen,
z ist die Höhe über dem Rathausplatz. Jede Fensterachse hat einen eigenen Rahmen mit a = 0 in der Mitte."""
import json
from pathlib import Path

from kirche import *
from rathaus import kante, kasten, rechteck, schieben, simsstueck, stirn
from zeughaus import flicken, raute, spirale, stufenzug

FUSS = 1.2  # tiefer als das Gelände an jeder Wand
# Die Straßenseiten liegen im Schatten: Putz warm, Rahmen kühler und dunkler, hinter Stuck ein grauer Grund, sonst verschwimmt alles
PUTZ, RAHMEN, QUADER, FUGE, RELIEF, TIEFE, GRUND = '#FFFAF0', '#D3DAE0', '#DAE0E5', '#7C848B', '#F6F5F0', '#727A82', '#A9B2BA'
SOCKELSTEIN, KELLER, BANK, BLECH, RINNE = '#BFAB8A', '#2B2A29', '#D8CBB0', '#5C5F61', '#6A6E70'
RASEN, BECKEN, WASSER = '#8AA552', '#8F887C', '#6FB4C4'
RAHMENHOLZ, TORHOLZ, SCHNITZWERK, SPROSSE, GITTER = '#4B2D20', '#3A251C', '#5A3C2B', '#8E959B', '#26282B'
# Ziegel brauchen einen Rotton, sonst malt stein.gdshader keine Reihen
ROT, HELLROT, DUNKEL_Z, GRAUBRAUN, BRAUN, ORANGE, KASTEN = '#A4452F', '#C35A38', '#654339', '#775144', '#9C5A40', '#BE6340', '#3B2A24'

SO, NO, KNICK, NW, WEST, SW = (98.02, -443.99), (94.07, -425.20), (-3.96, -442.82), (-11.43, -438.61), (-9.63, -452.83), (-8.76, -456.71)
GARTENECK, HOFECK, HOF_UNTEN = (29.53, -449.80), (29.15, -446.80), ((28.96, -445.29), (47.24, -441.86))
ZWISCHENBAU = [(47.24, -441.86), (47.83, -445.03), (48.86, -450.54), (59.33, -449.39), (57.60, -440.03)]
FLACHBAU = [(70.42, -437.78), (71.86, -445.98), (75.05, -445.42), (73.62, -437.20)]
HOFKEHLE, HOFENDE = (77.02, -436.61), (79.24, -447.04)
OST = Rahmen((96.045, -434.595), (-.2057, .9786))
NORD, SCHRAEG, GARTEN = wand(NO, KNICK)[0], wand(KNICK, NW)[0], wand(SW, GARTENECK)[0]
FIRSTE = {'vorn_n': (86.71, -436.32, 27.81), 'vorn_s': (88.68, -445.51, 27.81), 'nord_o': (80.87, -432.05, 24.15),
          'nord_w': (23.67, -442.33, 24.15), 'west_o': (21.83, -444.64, 25.51), 'west_w': (-9.94, -450.35, 25.51)}

ACHSEN_OST = (-7.86, -5.32, -2.74, -.15, 2.39, 4.94, 7.49)
ACHSEN_NORD = (2.07, 4.95, 7.87, 10.78, 13.66, 16.50) + tuple(20.3 + 3.345 * i for i in range(24))
ACHSEN_GARTEN = tuple(2.42 + 3.395 * i for i in range(11))
MITTE = -.2  # Portal, Balkon und Giebel sitzen etwas links der Mitte
RISALIT = (-4.09, 3.63)

GURT_UNTEN = [(0, 7.16), (.05, 7.20), (.05, 7.30), (.02, 7.32), (.02, 7.56)]
GURT = [(.02, 7.56), (.06, 7.59), (.10, 7.66), (.24, 7.70), (.28, 7.80), (.33, 7.88), (0, 7.97)]
LEISTE = [(0, 15.99), (.05, 16.01), (.05, 16.09), (0, 16.11)]
GESIMS = [(0, 16.36), (.05, 16.40), (.07, 16.50), (.15, 16.54), (.21, 16.66), (.31, 16.74), (.58, 16.76), (.60, 16.94), (.71, 16.99), (.75, 17.08), (.45, 17.10)]
# Mansarddach als Profil quer zur Wand: Blech über dem Gesims, geschweifte Ziegelfläche, dunkler Kasten unter dem Oberdach
STRASSE = [(.72, 17.06), (-.42, 17.55), (-.62, 18.0), (-.86, 18.8), (-1.10, 19.7), (-1.42, 20.9)]  # nirgends steiler, sonst malt stein.gdshader keine Ziegel
GARTENDACH = [(.72, 17.06), (.26, 17.35), (0, 17.7), (-.25, 18.1), (-.55, 18.7), (-.85, 19.4), (-1.1, 20.1), (-1.38, 20.9)]
UNTERSICHT = [(-1.42, 20.9), (-1.2, 20.95), (-1.15, 21.2), (-.93, 21.25), (-.93, 21.5)]
KANTE, STEIGUNG = (-.93, 21.5), .743  # Traufe des Oberdachs


# ---------------------------------------------------------------- Bauteile
class Traufe:
    """Linienzug im Grundriss, außen liegt rechts. An den Enden läuft das Dach auf der Linie anfang oder ende (Richtungen) aus."""

    def __init__(s, punkte, anfang=None, ende=None):
        p = s.punkte = [np.array(q, float) for q in punkte]
        d = [(b - a) / np.linalg.norm(b - a) for a, b in zip(p, p[1:])]
        e = [np.array((q[1], -q[0])) for q in d]
        s.wege = [e[0]] + [(a + b) / (1 + a @ b) for a, b in zip(e, e[1:])] + [e[-1]]
        for i, linie in ((0, anfang), (-1, ende)):
            if linie is not None:
                r = np.array(linie, float)
                s.wege[i] = r / (e[i] @ r)

    def p(s, i, n, z=0.):
        """Ecke i, um n nach außen gerückt"""
        return (*(s.punkte[i] + s.wege[i] * n), z)

    def gesims(s, m, profil, farbe, oben=None):
        """Wie profilzug, endet aber in der Flucht der Giebelwände"""
        s.zug(m, profil[:-1], farbe)
        s.zug(m, profil[-2:], oben or farbe)
        for i, richtung in ((0, 1), (len(s.punkte) - 1, -1)):
            stirn(m, lambda n, z: s.p(i, n, z), profil, farbe, richtung)

    def zug(s, m, profil, farbe, seiten=None):
        for i in seiten if seiten is not None else range(len(s.punkte) - 1):
            for (n0, z0), (n1, z1) in zip(profil, profil[1:]):
                m.flaeche([s.p(i, n0, z0), s.p(i + 1, n0, z0), s.p(i + 1, n1, z1), s.p(i, n1, z1)], farbe)


def schnitt(p, d, q, e):
    """Schnittpunkt zweier Geraden im Grundriss, gegeben durch Punkt und Richtung"""
    p, d, q, e = (np.array(v, float)[:2] for v in (p, d, q, e))
    t = np.linalg.solve(np.stack([d, -e], 1), q - p)[0]
    return tuple(p + d * t)


def gewaende(m, R, stufen, farbe=RAHMEN, zu=False):
    """Rahmen einer Öffnung in Stufen. stufen = [(halbe Breite, Unterkante, Oberkante, Tiefe), …] von außen nach innen,
    die letzte ist die Öffnung mit der Tiefe der Scheibe. Unten offen, wenn nicht zu"""
    wege = [[(b, z0), (b, z1), (-b, z1), (-b, z0)] + ([(b, z0)] if zu else []) for b, z0, z1, _ in stufen]
    tiefe = [0] + [s[3] for s in stufen]
    for i, w in enumerate(wege):
        aussen, innen = tiefe[i], tiefe[i + 1]
        for p, q in zip(w, w[1:]):
            m.flaeche([R.p(p[0], innen, p[1]), R.p(p[0], aussen, p[1]), R.p(q[0], aussen, q[1]), R.p(q[0], innen, q[1])], farbe)
        if i + 1 < len(wege):
            for p, q, k, l in zip(w, w[1:], wege[i + 1][1:], wege[i + 1]):
                blatt(m, R, [p, q, k, l], innen, farbe)
    if not zu:
        b, z0, _, n = stufen[-1]
        m.flaeche([R.p(-b, 0, z0), R.p(b, 0, z0), R.p(b, n, z0), R.p(-b, n, z0)], farbe)


def fenster(m, mf, R, b, z0, z1, kaempfer, reihen=(2, 4), n=-.30, holz=0., rand=.075):
    """Dunkles Kreuzstockfenster: Holz als Grund, darauf die Scheiben, von nahem die Bleisprossen. holz = Höhe einer Füllung unter dem Glas"""
    tafel(m, R, -b, b, z0, z1, n, RAHMENHOLZ)
    for u, o, k in ((z0 + holz + rand, kaempfer - .045, reihen[1]), (kaempfer + .045, z1 - rand, reihen[0])):
        for i in range(1, k):  # quer über beide Flügel, der Pfosten liegt davor
            z = u + (o - u) * i / k
            tafel(mf, R, rand - b, b - rand, z - .01, z + .01, n + .042, SPROSSE)
        for q in (-1, 1):
            a0, a1 = sorted((q * .045, q * (b - rand)))
            tafel(m, R, a0, a1, u, o, n + .03, GLAS)
            tafel(mf, R, (a0 + a1) / 2 - .01, (a0 + a1) / 2 + .01, u, o, n + .044, SPROSSE)
    if max(reihen) > 1:
        tafel(mf, R, -.045, .045, z0 + rand, z1 - rand, n + .052, RAHMENHOLZ)


def zierde(m, R, formen, n, farbe=RELIEF, saum=.022):
    """Flacher Stuck aus einem oder mehreren Umrissen, dahinter ein etwas größerer dunkler Saum: So liest man ihn auch im Schatten"""
    form = shapely.unary_union([Polygon(f).buffer(0) for f in formen])
    if saum:
        flicken(m, R, form.buffer(saum, join_style='mitre', mitre_limit=1.6).simplify(saum * .7), n - .012, TIEFE)
    flicken(m, R, form.simplify(.004), n, farbe)


def spiegel(halb):
    """Ganzer Umriss aus der rechten Hälfte, von unten nach oben"""
    return halb + [(-a, z) for a, z in halb[::-1] if a > 0]


def ranke(p, breite, knopf=0.):
    """Geschwungenes Blatt entlang [(a, z), …]: läuft spitz aus oder rollt sich in einen Knopf ein. Liefert Umrisse für zierde"""
    p = np.array(p, float)
    d = np.gradient(p, axis=0)
    s = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
    w = breite * np.array([.45, *(1 - .75 * abs(np.linspace(-.5, 1, len(p) - 2))), .3 if knopf else 0])[:, None] / 2
    blatt_ = [tuple(q) for q in p + s * w] + [tuple(q) for q in (p - s * w)[::-1][0 if knopf else 1:]]
    return [blatt_] + ([ring(*p[-1], knopf, 6)] if knopf else [])


def rund(umriss):
    """Schneidet jede Ecke eines Umrisses ab"""
    p = np.array(umriss, float)
    q = np.roll(p, -1, 0)
    return [tuple(e) for paar in zip(p * .72 + q * .28, p * .28 + q * .72) for e in paar]


def beide(formen):
    """Rechte Hälfte und ihr Spiegelbild"""
    return formen + [[(-a, z) for a, z in f] for f in formen]


def boegen(r, zm, w0, w1, k):
    """Punkte auf einem Kreis um (0, zm), Winkel in Grad gegen den Uhrzeigersinn ab rechts"""
    return [(r * math.cos(math.radians(w0 + (w1 - w0) * i / k)), zm + r * math.sin(math.radians(w0 + (w1 - w0) * i / k))) for i in range(k + 1)]


def bogenleiste(m, R, aussen, innen, vorn, hinten, grund, farbe=RAHMEN, oben=BLECH):
    """Gebogenes Gesims zwischen zwei Linien von rechts nach links: Stirn, Abdeckung bis hinten, Unterseite bis grund"""
    for a, b, c, d in zip(aussen, aussen[1:], innen, innen[1:]):
        blatt(m, R, [a, b, d, c], vorn, farbe)
        m.flaeche([R.p(a[0], vorn, a[1]), R.p(a[0], hinten, a[1]), R.p(b[0], hinten, b[1]), R.p(b[0], vorn, b[1])], oben)
        m.flaeche([R.p(c[0], grund, c[1]), R.p(c[0], vorn, c[1]), R.p(d[0], vorn, d[1]), R.p(d[0], grund, d[1])], farbe)


# ---------------------------------------------------------------- Fensterachsen
# Stuck an den Fenstern nach Fotos von 2007 und 2024: helle Umrisse, darauf die Schatten als dunkle Striche (Linie, Breite)
KRONE_GRUND = [(-.10, 15.53), (.12, 15.53), (.16, 15.70), (.28, 15.76), (.71, 15.77), (.58, 15.95), (.36, 15.93), (.28, 16.12), (.12, 16.28), (-.07, 16.40), (-.27, 16.20), (-.32, 15.96), (-.58, 15.95), (-.70, 15.77), (-.26, 15.76), (-.13, 15.70)]
KRONE = [(-.06, 15.56), (.08, 15.56), (.10, 15.68), (.16, 15.75), (.27, 15.79), (.68, 15.80), (.56, 15.86), (.54, 15.92), (.42, 15.86), (.32, 15.92), (.25, 16.04), (.21, 16.18), (.14, 16.17), (.09, 16.28), (.02, 16.25),
         (-.07, 16.36), (-.12, 16.13), (-.18, 16.21), (-.24, 16.14), (-.28, 15.94), (-.40, 15.86), (-.52, 15.93), (-.66, 15.80), (-.24, 15.79), (-.13, 15.75), (-.08, 15.68)]
KRONE_STRICHE = [([(-.20, 15.93), (-.17, 16.02), (-.08, 16.08), (.04, 16.07)], .032), ([(.10, 16.13), (.17, 16.06), (.21, 15.95)], .035), ([(0, 16.10), (.015, 16.22)], .03),
                 ([(-.21, 15.83), (-.09, 15.78), (-.045, 15.62)], .022), ([(.24, 15.83), (.12, 15.78), (.065, 15.62)], .022)]
KRONE_SCHALE = [(.12, 15.88), (.09, 15.96), (.02, 15.99), (-.05, 15.96), (-.09, 15.88), (.015, 15.93)]
MUSCHEL = spiegel([(0, 13.04), (.13, 13.06), (.32, 13.13), (.28, 13.20), (.17, 13.21), (.09, 13.28), (0, 13.30)])
SCHALE = spiegel([(0, 12.49), (.08, 12.51), (.14, 12.58), (.18, 12.67), (.23, 12.70), (.23, 12.78)])
BUESTE = spiegel([(0, 11.71), (.17, 11.71), (.12, 11.76), (.045, 11.785), (.08, 11.84), (.085, 11.92), (.05, 11.975), (0, 11.985)])
HAUBE = [(.16, 11.84), (.14, 11.95), (0, 12.03), (-.14, 11.95), (-.16, 11.84)]
LAUB = [*ranke([(.20, 11.71), (.28, 11.79), (.29, 11.90), (.21, 11.99)], .10), [(.33, 11.71), (.80, 11.71), (.70, 11.77), (.62, 11.76), (.60, 11.82), (.54, 11.84), (.48, 11.80), (.46, 11.87), (.40, 11.90), (.34, 11.85)]]
LAUB_STRICHE = [([(.38, 11.73), (.42, 11.84)], .022), ([(.50, 11.72), (.56, 11.79)], .02)]
GIRLANDE = spiegel([(0, 8.07), (.09, 8.13), (.18, 8.10), (.25, 8.19), (.35, 8.19), (.39, 8.29), (.49, 8.32), (.57, 8.44), (.50, 8.51), (.25, 8.32), (0, 8.25)])

def zweites(m, mf, R):
    """Zweites Obergeschoss: Rahmen mit Muschelwerk darüber und zwei hängenden Zapfen unter dem Brüstungsfeld"""
    gewaende(m, R, [(.91, 13.42, 15.80, .07), (.80, 13.42, 15.66, .045), (.68, 13.42, 15.49, -.30)])
    fenster(m, mf, R, .68, 13.42, 15.49, 14.76)
    simsstueck(m, R, -.86, .86, [(.07, 13.29), (.14, 13.32), (.14, 13.37), (.0, 13.425)], RAHMEN)
    kasten(m, R, -.91, .91, 0, .07, 12.80, 13.415, RAHMEN)
    tafel(m, R, -.68, .68, 13.00, 13.27, .095, GRUND)
    flicken(mf, R, Polygon(MUSCHEL), .115, RELIEF)
    for x in (-1, 0, 1):
        band(mf, R, [(x * .04, 13.08), (x * .13, 13.23)], .025, .125, TIEFE)
    for q in (-1, 1):
        Z = versetzt(R, q * .66)
        blatt(m, Z, [(-.06, 12.35), (.06, 12.35), (.26, 12.67), (.26, 12.80), (-.26, 12.80), (-.26, 12.67)], .08, GRUND)
        flicken(mf, Z, Polygon(SCHALE), .10, RELIEF)
        blatt(mf, Z, ring(0, 12.42, .045, 5), .10, RELIEF)
        tafel(mf, Z, -.20, .20, 12.695, 12.715, .106, TIEFE)
    flicken(m, R, Polygon(KRONE_GRUND), .10, GRUND)
    flicken(mf, R, Polygon(KRONE), .125, RELIEF)
    flicken(mf, R, Polygon(KRONE_SCHALE), .135, TIEFE)
    for linie, breit in KRONE_STRICHE:
        band(mf, R, linie, breit, .135, TIEFE)


def erstes(m, mf, R, balkon=False):
    """Erstes Obergeschoss: Rahmen, Fries mit Triglyphen, Segmentgiebel mit Kopf im Laub, darunter Brüstung mit Girlande oder Balkontür"""
    z0 = 7.95 if balkon else 8.78
    gewaende(m, R, [(.89, z0, 11.18, .07), (.79, z0, 11.05, .045), (.68, z0, 10.91, -.30)])
    fenster(m, mf, R, .68, z0, 10.91, 10.0 if balkon else 10.20, holz=.85 if balkon else 0.)
    tafel(m, R, -.86, .86, 11.18, 11.56, .05, RAHMEN)
    for q in (-1, 1):
        kante(m, R, q * .86, 0, .05, 11.18, 11.56, RAHMEN, q > 0)
        for x in (-.09, 0, .09):
            tafel(mf, R, q * .72 + x - .018, q * .72 + x + .018, 11.24, 11.50, .062, TIEFE)
    scheibe(mf, R, 0, 11.37, .10, .066, TIEFE, 8)
    scheibe(mf, R, 0, 11.37, .07, .08, RELIEF, 6)
    simsstueck(m, R, -1.09, 1.09, [(0, 11.50), (.11, 11.56), (.17, 11.64), (.23, 11.69), (0, 11.70)], RAHMEN)
    # Segmentgiebel: Radius 1,346 um einen Punkt unter dem Gesims
    aussen, innen = boegen(1.346, 10.914, 35.4, 144.6, 6), boegen(1.186, 10.914, 41.1, 138.9, 6)
    bogenleiste(m, R, aussen, innen, .23, 0, .05)
    blatt(m, R, innen, .05, '#99A2A9')
    flicken(mf, R, Polygon(BUESTE), .16, RELIEF)
    band(mf, R, HAUBE, .045, .15, RELIEF)
    for f in beide(LAUB):
        flicken(mf, R, Polygon(f), .10, RELIEF)
    for linie, breit in LAUB_STRICHE:
        for q in (-1, 1):
            band(mf, R, [(q * a, z) for a, z in linie], breit, .106, TIEFE)
    zierde(mf, R, [[(-.05, 12.02), (.05, 12.02), (.09, 12.18), (-.09, 12.18)]], .245, saum=.018)
    if balkon:
        for q in (-1, 1):  # Füllungen im Holz unter dem Glas
            band(mf, R, schieben(q * .33, rechteck(0, .40, 8.10, 8.72)), .03, -.285, SCHNITZWERK, True)
        return
    simsstueck(m, R, -1.04, 1.04, [(0, 8.62), (.09, 8.66), (.17, 8.73), (.19, 8.78), (0, 8.785)], RAHMEN)
    tafel(m, R, -.60, .60, 7.97, 8.62, .03, GRUND)
    flicken(mf, R, Polygon(GIRLANDE), .06, RELIEF)
    for q in (-1, 1):
        K = versetzt(R, q * .745)
        kasten(m, K, -.145, .145, 0, .11, 7.97, 8.64, RAHMEN, unten=False)
        flicken(mf, K, Polygon(spiegel([(0, 8.24), (.10, 8.27), (.15, 8.36), (.15, 8.50), (.10, 8.56), (0, 8.56)])), .15, RELIEF)
        for x in (-.05, .05):
            band(mf, K, [(x * .5, 8.29), (x * 1.5, 8.51)], .028, .156, TIEFE)
            tafel(mf, K, x - .016, x + .016, 7.98, 8.21, .116, TIEFE)


def erdgeschoss(m, mf, R, art='raute'):
    """Vergittertes Fenster in breitem Rahmen mit gerader Verdachung. art: 'stab' vorn, 'raute' an der Nordseite, 'kurz' unten zugesetzt"""
    b, z0, z1 = .66, 3.76, 6.10
    gewaende(m, R, [(.90, 3.36, 6.66, .05), (b, z0, z1, -.32)], zu=True)
    if art == 'kurz':
        tafel(m, R, -b, b, z0, 5.30, -.06, PUTZ)
        m.flaeche([R.p(-b, -.06, 5.30), R.p(b, -.06, 5.30), R.p(b, -.32, 5.30), R.p(-b, -.32, 5.30)], BANK)
        tafel(m, R, -b, b, 5.30, z1, -.32, GLAS)
        raute(mf, R, -b, b, 5.30, z1, -.02, .26, GITTER, .028)
    else:
        fenster(m, mf, R, b, z0, z1, 5.32, (1, 1), -.32)
    if art == 'raute':
        raute(mf, R, -b, b, z0, z1, -.02, .33, GITTER, .032)
    if art == 'stab':
        for i in range(9):
            x = (i - 4) * .158
            tafel(mf, R, x - .013, x + .013, z0, 6.14, .07, GITTER)
            blatt(mf, R, [(x - .03, 6.14), (x + .03, 6.14), (x, 6.27)], .07, GITTER)
        for z in (3.80, 4.95, 5.20, 6.02):
            tafel(mf, R, -b - .02, b + .02, z - .013, z + .013, .072, GITTER)
        for q in (-1, 1):
            spirale(mf, R, q * .22, 4.02, .17, q, 1.2, .022, .078, GITTER, 9)
            spirale(mf, R, q * .50, 4.02, .14, -q, 1.2, .022, .078, GITTER, 9)
            spirale(mf, R, q * .33, 5.07, .11, q, 1.1, .02, .078, GITTER, 7)
    band(mf, R, rechteck(0, 1.46, 6.37, 6.57), .02, .058, TIEFE, True)
    simsstueck(m, R, -1.04, 1.04, [(0, 6.60), (.10, 6.68), (.24, 6.74), (.29, 6.90), (.0, 7.02)], RAHMEN, BLECH)
    kasten(m, R, -.84, .84, .05, .13, 3.64, z0, BANK)


def keller(m, mf, R, offen):
    """Fenster im Sockel, sitzt auf dem Stein. Zugesetzte haben nur den Rahmen"""
    if not offen:
        band(m, R, rechteck(0, 1.30, 2.33, 3.13), .10, .08, '#A8946F', True)
    else:
        gewaende(m, R, [(.72, 2.25, 3.20, .10), (.58, 2.42, 3.07, .06)], SOCKELSTEIN, zu=True)
        tafel(m, R, -.58, .58, 2.42, 3.07, .08, KELLER)
        raute(mf, R, -.58, .58, 2.42, 3.07, .097, .235, SPROSSE, .025)


def fugen(mf, R, stuecke, n=.012, hoehen=(3.71, 4.02, 4.34, 4.67, 5.0, 5.32, 5.65, 5.97, 6.30, 6.61, 6.95)):
    """Waagerechte Fugen der Quader zwischen den Rahmen"""
    for a0, a1 in stuecke:
        for z in hoehen:
            tafel(mf, R, a0, a1, z - .016, z + .016, n, FUGE)


def zwischen(a0, a1, achsen, halb=.90):
    """Wandstücke zwischen den Rahmen der Achsen"""
    kanten = [a0] + [x for c in achsen if a0 < c < a1 for x in (c - halb, c + halb)] + [a1]
    return [(l, r) for l, r in zip(kanten[::2], kanten[1::2]) if r - l > .05]


def mauer(m, R, a0, a1, n, erd=(), erst=(), zweit=(), tueren=(), unten=PUTZ, fuss=3.3):
    """Wandstück von der Oberkante des Sockels bis unter das Dach mit den Öffnungen der Fensterachsen"""
    form = shapely.box(a0, fuss, a1, 7.25).difference(shapely.unary_union([shapely.box(c - .66, 3.76, c + .66, 6.10) for c in erd]))
    flicken(m, R, form, n, unten)
    loecher = [shapely.box(c - .68, z0, c + .68, z1) for achsen, z0, z1 in ((erst, 8.78, 10.91), (tueren, 7.95, 10.91), (zweit, 13.42, 15.49)) for c in achsen]
    flicken(m, R, shapely.box(a0, 7.25, a1, 17.05).difference(shapely.unary_union(loecher)), n, PUTZ)


def lisene(m, R, a0, a1, n0, n1, kanten=(True, True)):
    """Flacher Wandstreifen an der Ecke"""
    tafel(m, R, a0, a1, 3.36, 16.4, n1, QUADER)
    for x, rechts, ja in ((a0, False, kanten[0]), (a1, True, kanten[1])):
        if ja:
            kante(m, R, x, n0, n1, 3.36, 16.4, QUADER, rechts)


# ---------------------------------------------------------------- Schauseite an der Maximilianstraße
def korbbogen(b, zk, z1, k=12):
    """Bogenlinie von rechts nach links"""
    return [(b * math.cos(math.pi * i / k), zk + (z1 - zk) * math.sin(math.pi * i / k)) for i in range(k + 1)]


# Gehänge neben dem Portal: Laub und Bänder um einen Hut und einen Korb, unten Akanthus
GEHAENGE = [[(-.02, 6.56), (.02, 6.56), (.02, 4.20), (-.02, 4.20)], [(-.14, 6.53), (.16, 6.55), (.10, 6.46), (.14, 6.36), (.03, 6.31), (-.14, 6.34), (-.08, 6.44)],
            [(-.32, 5.76), (-.20, 5.83), (.02, 5.72), (.12, 5.80), (.22, 5.90), (.37, 5.90), (.38, 6.0), (.27, 6.03), (.31, 6.28), (.23, 6.18), (.14, 6.22), (.06, 6.11), (-.13, 6.20), (-.10, 6.08), (-.23, 6.08), (-.23, 6.17),
             (-.14, 6.22), (-.26, 6.25), (-.33, 6.18), (-.28, 6.05), (-.34, 5.95), (-.25, 5.88)],
            [(-.34, 5.42), (-.22, 5.55), (-.20, 5.66), (-.08, 5.71), (.10, 5.73), (.22, 5.81), (.35, 5.78), (.24, 5.70), (.22, 5.58), (.12, 5.53), (.14, 5.46), (-.03, 5.31), (-.06, 5.42), (-.15, 5.37), (-.14, 5.49), (-.27, 5.44)],
            [(-.30, 5.06), (-.20, 5.13), (-.26, 5.22), (-.14, 5.25), (-.05, 5.19), (.05, 5.35), (.08, 5.24), (.03, 5.13), (.17, 5.15), (.21, 5.06), (.08, 5.04), (.12, 4.94), (-.10, 4.91), (-.12, 5.03)],
            [(0, 4.44), (.10, 4.50), (.25, 4.44), (.15, 4.58), (.28, 4.61), (.21, 4.68), (.31, 4.90), (.17, 4.77), (.08, 4.88), (-.07, 4.88), (-.16, 4.77), (-.31, 4.86), (-.20, 4.68), (-.30, 4.63), (-.14, 4.58), (-.26, 4.43), (-.10, 4.50)],
            [(-.14, 4.38), (0, 4.44), (.16, 4.38), (.08, 4.34), (.09, 4.23), (0, 4.13), (-.10, 4.25), (-.06, 4.34)]]
GEHAENGE_STRICHE = [([(-.12, 5.79), (-.05, 5.93), (.08, 6.03), (.20, 6.02)], .035), ([(-.05, 5.80), (.06, 5.84), (.12, 5.95)], .02), ([(.02, 5.62), (.14, 5.74), (.28, 5.79)], .03), ([(-.16, 5.60), (-.04, 5.55)], .03),
                    ([(-.16, 5.14), (-.04, 5.10), (.05, 5.02)], .035), ([(-.07, 4.70), (-.04, 4.81), (.04, 4.81), (.07, 4.70)], .028), ([(-.12, 4.62), (0, 4.54), (.12, 4.62)], .025), ([(-.24, 6.0), (-.17, 5.94)], .03), ([(.22, 6.12), (.26, 6.19)], .025)]


def blumengehaenge(mf, R, seite):
    """Stuckfeld neben dem Portal mit eingezogenen Ecken, darauf Medaillon und Gehänge. seite = -1 spiegelt es"""
    b, z0, z1, e = .435, 3.66, 6.77, .09
    feld = spiegel([(0, z0), (b - e, z0), (b - e, z0 + e * .6), (b, z0 + e), (b, z1 - e), (b - e, z1 - e * .6), (b - e, z1), (0, z1)])
    relief(mf, R, feld, .04, PUTZ)
    zierde(mf, R, [oval(.42, .35, 6.65, 10), spiegel([(0, 6.78), (.11, 6.84), (.13, 6.93), (.05, 6.93), (0, 7.01)])], .085)
    blatt(mf, R, oval(.26, .20, 6.65, 8), .095, GRUND)
    zierde(mf, R, [[(seite * a, z) for a, z in rund(f)] for f in GEHAENGE], .075)
    for linie, breit in GEHAENGE_STRICHE:
        band(mf, R, [(seite * a, z) for a, z in linie], breit, .085, TIEFE)


def konsole(m, mf, R, n0):
    """Stütze des Balkons: gekehlter Block, Schnecke mit Blatt, nach unten schmaler werdender Schaft mit Knospe"""
    kasten(m, R, -.21, .21, n0, .78, 7.36, 7.56, RAHMEN)
    for i in range(4):
        tafel(mf, R, -.165 + .094 * i, -.115 + .094 * i, 7.39, 7.54, .786, TIEFE)
    profil = [(n0, 6.22), (.31, 6.22), (.34, 6.6), (.40, 6.92), (.52, 7.0), (.66, 7.03), (.76, 7.14), (.76, 7.26), (.68, 7.36), (n0, 7.36)]
    for t in shapely.constrained_delaunay_triangles(Polygon(profil)).geoms:
        e = list(orient(t).exterior.coords)[:3]
        for x, r in ((.165, 1), (-.165, -1)):
            m.flaeche([R.p(x, n, z) for n, z in e][::-r], RAHMEN)
    for (n, z), (k, y) in zip(profil[:-1], profil[1:-1]):
        m.flaeche([R.p(-.165, n, z), R.p(.165, n, z), R.p(.165, k, y), R.p(-.165, k, y)], RAHMEN)
    for x in (-.17, .17):
        k = [(.60 + .13 * (1 - i / 11) * math.cos(1.25 * i), 7.19 + .13 * (1 - i / 11) * math.sin(1.25 * i)) for i in range(9)]
        for (a, z), (c, y) in zip(k, k[1:]):
            e = [R.p(x, a, z - .012), R.p(x, c, y - .012), R.p(x, c, y + .012), R.p(x, a, z + .012)]
            mf.flaeche(e, TIEFE)
            mf.flaeche(e[::-1], TIEFE)
    for a in (-.10, 0, .10):  # Akanthusblatt vorn auf der Schnecke
        band(mf, R, [(a, 7.12), (a * 1.2, 7.30)], .035, .772, TIEFE)
    x, y, _ = R.p(0, n0 + .07, 0)
    drehkoerper(m, x, y, [(0, 5.93), (.07, 5.99), (.11, 6.10), (.06, 6.17), (.10, 6.23)], 6, RELIEF)


def tor(m, mf, R):
    """Geschnitztes zweiflügeliges Tor, darüber das schwarz-goldene Gitter im Bogen"""
    b, zk, z1 = 1.35, 5.59, 6.73
    T = versetzt(R, 0, -.42)
    linie = korbbogen(b, zk, z1)
    for (a, z), (c, y) in zip([(b, FUSS)] + linie, linie + [(-b, FUSS)]):
        m.flaeche([R.p(a, -.55, z), R.p(a, .26, z), R.p(c, .26, y), R.p(c, -.55, y)], QUADER)
    blatt(m, T, [(b, 5.6)] + linie[1:-1] + [(-b, 5.6)], -.10, GITTER)
    tafel(m, T, -b, b, FUSS, 5.6, 0, TORHOLZ)
    simsstueck(m, T, -b, b, [(-.1, 5.48), (.09, 5.52), (.13, 5.60), (.13, 5.66), (-.10, 5.70)], SCHNITZWERK)
    kasten(m, T, -.06, .06, 0, .07, FUSS, 5.50, SCHNITZWERK)
    for q in (-1, 1):
        F = versetzt(T, q * .70)
        band(m, F, rechteck(0, 1.08, 2.42, 3.32), .06, .03, SCHNITZWERK, True)
        band(m, F, spiegel([(0, 3.52), (.54, 3.52), (.54, 5.12), (.30, 5.24), (0, 5.34)]), .06, .03, SCHNITZWERK, True)
        for a, z, r, d in ((-.22, 4.98, .17, 1), (.22, 4.98, .17, -1), (-.24, 3.86, .18, -1), (.24, 3.86, .18, 1), (0, 2.86, .22, q)):
            spirale(mf, F, a, z, r, d, 1.3, .035, .04, SCHNITZWERK, 10)
        band(mf, F, oval(.34, .52, 4.42, 10), .04, .04, SCHNITZWERK, True)
        scheibe(mf, F, 0, 4.42, .08, .05, SCHNITZWERK, 6)
        for a, z, r, d in ((.34, 5.95, .19, 1), (.80, 5.88, .16, -1), (.52, 6.32, .16, -1), (.20, 6.42, .13, 1)):
            spirale(mf, T, q * a, z, r, q * d, 1.3, .028, -.085, '#4A4D52', 10)
        for a, z in ((.42, 6.12), (.66, 6.10), (.30, 6.26), (.90, 6.06), (.56, 6.44)):
            blatt(mf, T, ring(q * a, z, .032, 5), -.08, GOLD)
    zierde(mf, T, [[(-.02, 5.72), (.02, 5.72), (.02, 6.34), (0, 6.46), (-.02, 6.34)], ring(0, 6.12, .055, 6),
                   *beide(ranke([(.01, 5.78), (.08, 5.87), (.14, 5.82)], .05, .028) + ranke([(.01, 6.18), (.07, 6.26), (.12, 6.21)], .045, .024))], -.075, GOLD, 0)


def portal(m, mf):
    """Vorlage mit Keilsteinen um den Korbbogen, Stuckfelder daneben, Balkon auf vier Konsolen"""
    R = versetzt(OST, MITTE)
    l, r, b, n = -2.07 - MITTE, 1.68 - MITTE, 1.35, .26
    linie = korbbogen(b, 5.59, 6.73)
    loch = Polygon([(b, 0), *linie, (-b, 0)])
    flicken(m, R, shapely.box(l, 3.36, r, 7.30).difference(loch), n, QUADER)
    flicken(m, R, shapely.box(l, FUSS, r, 3.36).difference(loch), n + .05, SOCKELSTEIN)
    for x, rechts in ((l, False), (r, True)):
        kante(m, R, x, .11, n, 3.36, 7.30, QUADER, rechts)
        kante(m, R, x, .11, n + .05, FUSS, 3.36, SOCKELSTEIN, rechts)
        u, o = sorted((x, x - .72 if rechts else x + .72))
        m.flaeche([R.p(u, n + .05, 3.36), R.p(o, n + .05, 3.36), R.p(o, n, 3.36), R.p(u, n, 3.36)], SOCKELSTEIN)
        kante(m, R, b if rechts else -b, n, n + .05, FUSS, 3.36, SOCKELSTEIN, not rechts)
    m.flaeche([R.p(l, n, 7.30), R.p(r, n, 7.30), R.p(r, .11, 7.30), R.p(l, .11, 7.30)], QUADER)
    tor(m, mf, R)
    # strahlende Fugen der Keilsteine, daneben die waagerechten Fugen
    for w in (14, 32, 47, 60, 72, 108, 120, 133, 148, 166):
        c, s = math.cos(math.radians(w)), math.sin(math.radians(w))
        p = (b * c, 5.59 + 1.14 * s)
        d = np.array((c / b, s / 1.14)) / math.hypot(c / b, s / 1.14)
        t = min((7.14 - p[1]) / max(d[1], .05), .62)
        band(mf, R, [p, (p[0] + d[0] * t, p[1] + d[1] * t)], .032, n + .012, FUGE)
    fugen(mf, R, [(l, -b - .02), (b + .02, r)], n + .012, (3.71, 4.02, 4.34, 4.67, 5.0, 5.32, 5.65))
    # Schlussstein: Volute mit Kopf bis unter den Balkon
    S = versetzt(R, 0, 0)
    simsstueck(m, S, -.19, .19, [(n, 6.62), (.38, 6.62), (.40, 6.95), (.50, 7.22), (.66, 7.36), (.72, 7.50), (.66, 7.60), (n, 7.60)], RAHMEN)
    for x in (-.09, .09):
        band(mf, S, [(x, 6.70), (x, 6.94)], .025, .405, TIEFE)
    x, y, _ = S.p(0, .70, 0)
    kugel(m, x, y, 7.44, .13, RELIEF, 8, 5, 1.2)
    for q in (-1, 1):
        zierde(mf, S, [[(q * a, z) for a, z in f] for f in ranke([(.05, 7.54), (.16, 7.53), (.20, 7.43), (.14, 7.35)], .10, .045)], .76)
    for c in (-3.43, -1.6, 1.6, 3.43):
        konsole(m, mf, versetzt(R, c), n if abs(c) < 2 else .11)
    for c in (-2.84, 2.40):
        blumengehaenge(mf, versetzt(OST, c, .11), 1 if c < 0 else -1)


def balkon(m, mf):
    """Platte mit dem Profil des Gurtgesimses und schmiedeeisernes Gitter mit goldenen Blüten"""
    R, (a0, a1), n = OST, RISALIT, .67
    for z, unten, f in ((7.56, True, RAHMEN), (7.955, False, BLECH)):
        platte(m, [R.p(a, k, 0)[:2] for a, k in ((a0, 0), (a0, n + .02), (a1, n + .02), (a1, 0))], z, f, unten)
    z0, z1, v = 8.0, 8.93, .86
    e0, e1 = a0 + .16, a1 - .16
    ecken = [R.p(e0, .11, 0), R.p(e0, v, 0), R.p(e1, v, 0), R.p(e1, .11, 0)]
    for p, q in zip(ecken, ecken[1:]):
        for z, s in ((z0 + .03, .018), (z0 + .13, .012), (z1, .028)):
            stange(m, (*p[:2], z), (*q[:2], z), s, GITTER)
    for a, k in ((e0, v), (e1, v), (-1.75, v), (1.33, v), (e0, .14), (e1, .14)):
        stange(m, R.p(a, k, 7.95), R.p(a, k, z1 + .05), .028, GITTER)
    for p, q in zip(ecken, ecken[1:]):
        W, l = wand(p[:2], q[:2])
        k = max(1, round(l / .92))
        for i in range(k):
            F, h = versetzt(W, l * (i + .5) / k), l / k / 2
            for s in (-1, 1):
                spirale(mf, F, s * h * .46, 8.66, h * .42, s, 1.35, .022, .004, GITTER, 9)
                spirale(mf, F, s * h * .50, 8.31, h * .38, -s, 1.35, .022, .004, GITTER, 9)
                band(mf, F, [(s * h * .08, 8.14), (s * h * .16, 8.48), (s * h * .04, 8.86)], .022, .006, GITTER)
                # Gold: abwechselnd ein Kranz aus Blüten und eine geschwungene Ranke
                gold = ((.10, 8.74, .036), (.20, 8.64, .046), (.23, 8.49, .05), (.19, 8.34, .046), (.09, 8.24, .036)) if i % 2 else ((.12, 8.24, .036), (.24, 8.30, 0), (.24, 8.44, .046), (.17, 8.58, 0), (.24, 8.71, .046), (.36, 8.76, .036))
                band(mf, F, [(s * a, z) for a, z, _ in gold], .02, .012, GOLD)
                for a, z, r in gold:
                    if r:
                        blatt(mf, F, ring(s * a, z, r, 5), .014, GOLD)
            blatt(mf, F, ring(0, 8.50, .055, 6), .016, GOLD)


def giebel(m, mf):
    """Dreiecksgiebel mit Kartusche, dahinter ein Blechdach bis an die Mansarde, auf der Spitze Schaft und Stern"""
    R, c = OST, -.17
    kontur = [(-1.35, 0), (.72, 0), (.72, .13), (.58, .17), (.56, .34), (.34, .40), (.28, .50), (.12, .56), (.10, .56)]
    for a in (-4.66, 4.32):  # unten waagerecht geschnitten, sie laufen auf dem Hauptgesims aus
        am_fuss = lambda n, d: R.p(a + (c - a) * d / 2.32, n, 17.10)
        for i, ((n0, d0), (n1, d1)) in enumerate(zip(kontur, kontur[1:])):
            e = [am_fuss(n0, d0), R.p(c, n0, 19.42 - d0), R.p(c, n1, 19.42 - d1), am_fuss(n1, d1)]
            m.flaeche(e[::-1] if a < c else e, BLECH if i == 0 else RAHMEN)
    blatt(m, R, [(-4.4, 17.06), (4.06, 17.06), (c, 19.1)], .12, '#C6CDD3')
    V = versetzt(R, c)
    zierde(mf, V, beide([rund([(.70, 17.10), (.72, 17.50), (.86, 17.66), (.98, 17.68), (1.02, 17.56), (1.14, 17.67), (1.26, 17.72), (1.34, 17.64), (1.27, 17.54), (1.42, 17.55), (1.55, 17.64), (1.63, 17.58), (1.60, 17.49),
                                 (1.76, 17.53), (1.88, 17.55), (1.90, 17.47), (1.82, 17.40), (2.02, 17.38), (2.20, 17.34), (2.05, 17.27), (1.95, 17.10)])]), .19, saum=.03)
    for linie, breit in (([(.80, 17.22), (.98, 17.32), (1.10, 17.48), (1.24, 17.62)], .04), ([(1.12, 17.18), (1.30, 17.36), (1.50, 17.42), (1.60, 17.30)], .035), ([(1.55, 17.18), (1.70, 17.32), (1.86, 17.32)], .03)):
        for q in (-1, 1):
            band(mf, V, [(q * a, z) for a, z in linie], breit, .20, TIEFE)
    rahmen_ = spiegel([(0, 17.12), (.40, 17.14), (.62, 17.24), (.70, 17.48), (.90, 17.64), (.99, 17.88), (.95, 18.12), (.86, 18.32), (.66, 18.42), (.76, 18.56), (.54, 18.62), (.36, 18.54), (.16, 18.64), (0, 18.70)])
    relief(m, versetzt(R, c, .12), rahmen_, .20, RELIEF)
    K = versetzt(R, c, .34)
    blatt(m, K, oval(.98, 1.02, 17.90, 14), 0, TIEFE)
    # vier Felder in Gold und Braun mit Herzschild, ohne Wappenbilder
    e = oval(.84, .88, 17.90, 16)
    for i, f in enumerate((GOLD, '#7A5A34', GOLD, '#7A5A34')):
        blatt(m, K, [(0, 17.90)] + (e + e[:1])[4 * i:4 * i + 5], .03, f)
    blatt(mf, K, rechteck(0, .20, 17.80, 18.03), .045, '#5B2B26')
    for q in (-1, 1):
        spirale(mf, K, q * .66, 18.22, .17, -q, 1.3, .045, -.005, TIEFE, 12)
        band(mf, K, [(q * .88, 17.70), (q * .74, 17.66), (q * .60, 17.46), (q * .38, 17.28), (q * .16, 17.24)], .045, -.005, TIEFE)
        band(mf, K, [(q * .64, 17.72), (q * .76, 17.90), (q * .70, 18.06)], .04, -.005, TIEFE)
    zierde(mf, K, [spiegel([(0, 18.44), (.15, 18.48), (.26, 18.60), (.20, 18.76), (.07, 18.82), (0, 18.94)])], .04)
    band(mf, K, [(-.13, 18.55), (-.08, 18.66), (0, 18.70), (.08, 18.66), (.13, 18.55)], .035, .05, TIEFE)
    # Kupfersockel, vergoldeter Schaft, Stern
    a, n = -.16, .10
    for b, z0, z1 in ((.25, 19.2, 19.46), (.19, 19.46, 19.58), (.13, 19.58, 19.70)):
        quader(m, R, a - b, a + b, n - b, n + b, z0, z1, KUPFER)
    x, y, _ = R.p(a, n, 0)
    drehkoerper(m, x, y, [(.075, 19.68), (.055, 19.95), (.13, 20.0), (.15, 20.07), (.13, 20.14), (.05, 20.18), (.04, 20.46), (.07, 20.50), (.04, 20.54), (.03, 20.75)], 8, GOLD)
    stern(m, (x, y, 20.91), .33, .10)


def stern(m, mitte, r, kern):
    """Zwanzig Zacken nach den Ecken eines Zwölfflächners"""
    g = (1 + 5 ** .5) / 2
    ecken = [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    for a in (-1 / g, 1 / g):
        for b in (-g, g):
            ecken += [(0, a, b), (a, b, 0), (b, 0, a)]
    for e in ecken:
        d = np.array(e, float) / 3 ** .5
        u = np.cross(d, (0, 0, 1) if abs(d[2]) < .9 else (1, 0, 0))
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        k = [np.array(mitte) + d * kern * .55 + (u * math.cos(w) + v * math.sin(w)) * kern * .75 for w in (0, 2.0944, 4.1888)]
        for i in range(3):
            m.flaeche([k[i], k[(i + 1) % 3], np.array(mitte) + d * r], GOLD)


def schauseite(m, mf):
    (l, r), aussen = RISALIT, .05
    seiten = [a for a in ACHSEN_OST if not l < a < r]
    links, rechts = [a for a in seiten if a < l], [a for a in seiten if a > r]
    mitte = [a for a in ACHSEN_OST if l < a < r]
    mauer(m, OST, -9.6, l, 0, links, links, links, unten=QUADER)
    mauer(m, OST, r, 9.6, 0, rechts, rechts, rechts, unten=QUADER)
    form = shapely.box(l, 7.25, r, 17.05).difference(shapely.unary_union([shapely.box(a - .68, z0, a + .68, z1) for a in mitte for z0, z1 in ((7.95, 10.91), (13.42, 15.49))]))
    flicken(m, OST, form, .11, PUTZ)
    flicken(m, OST, shapely.box(l, 3.36, r, 7.25).difference(shapely.box(-1.9, 0, 1.5, 7.2)), .11, QUADER)
    for x, s in ((l, False), (r, True)):
        kante(m, OST, x, 0, .11, 3.36, 17.0, PUTZ, s)
        kante(m, OST, x, .05, .16, FUSS, 3.36, SOCKELSTEIN, s)
    for a0, a1, n in ((-9.6, l, .05), (l, -2.07, .16), (1.68, r, .16), (r, 9.65, .05)):
        tafel(m, OST, a0, a1, FUSS, 3.36, n, SOCKELSTEIN)
        m.flaeche([OST.p(a0, n, 3.36), OST.p(a1, n, 3.36), OST.p(a1, n - .05, 3.36), OST.p(a0, n - .05, 3.36)], SOCKELSTEIN)
    kante(m, OST, -9.6, 0, .05, FUSS, 3.36, SOCKELSTEIN, False)
    lisene(m, OST, -9.6, -9.02, 0, aussen)
    lisene(m, OST, 9.02, 9.65, 0, aussen, (True, False))
    fugen(mf, OST, [(-9.6, -9.02), (9.02, 9.65)], aussen + .012)
    fugen(mf, OST, zwischen(-9.02, l, links) + zwischen(r, 9.02, rechts))
    fugen(mf, OST, [(l, -3.28), (2.84, r)], .122)
    fugen(mf, OST, [(-2.40, -2.07), (1.68, 1.96)], .122)
    for a in seiten:
        R = versetzt(OST, a)
        erdgeschoss(m, mf, R, 'stab')
        erstes(m, mf, R)
        zweites(m, mf, R)
        keller(m, mf, R, True)
    for a in mitte:
        R = versetzt(OST, a, .11)
        erstes(m, mf, R, balkon=True)
        zweites(m, mf, R)
    portal(m, mf)
    balkon(m, mf)
    giebel(m, mf)


# ---------------------------------------------------------------- Nordseite, schräges Westende und Garten
def fallrohr(m, R, a, z0=1.8):
    """Dunkles Regenrohr mit Kasten unter dem Gesims"""
    stange(m, R.p(a, .13, z0), R.p(a, .13, 16.3), .075, BLECH)
    kasten(m, R, a - .17, a + .17, .02, .27, 16.0, 16.38, BLECH)


def nordseite(m, fein):
    """fein(a) liefert das Netz für den Zierrat an der Stelle a"""
    l = math.dist(NO, KNICK)
    mauer(m, NORD, 0, l, 0, ACHSEN_NORD, ACHSEN_NORD, ACHSEN_NORD, unten=QUADER)
    tafel(m, NORD, -.05, l + .02, FUSS, 3.36, .05, SOCKELSTEIN)
    m.flaeche([NORD.p(-.05, .05, 3.36), NORD.p(l, .05, 3.36), NORD.p(l, 0, 3.36), NORD.p(-.05, 0, 3.36)], SOCKELSTEIN)
    lisene(m, NORD, -.05, .95, 0, .05, (False, True))
    fugen(fein(0), NORD, [(-.05, .95)], .062)
    for a0, a1 in zwischen(.95, l, ACHSEN_NORD):
        fugen(fein((a0 + a1) / 2), NORD, [(a0, a1)])
    for i, a in enumerate(ACHSEN_NORD):
        R, mf = versetzt(NORD, a), fein(a)
        erdgeschoss(m, mf, R, 'kurz' if i in (15, 16, 17, 23, 24, 25) else 'raute')
        erstes(m, mf, R)
        zweites(m, mf, R)
        keller(m, mf, R, i in (0, 1, 3, 8))
    for a in (18.45, 45.25, 72.0, 98.9):
        fallrohr(m, NORD, a)
    mf = fein(l)
    l = math.dist(KNICK, NW)
    achsen = (2.35, 6.0)
    mauer(m, SCHRAEG, 0, l, 0, achsen, achsen, achsen, unten=QUADER)
    tafel(m, SCHRAEG, 0, l, FUSS, 3.36, .05, SOCKELSTEIN)
    m.flaeche([SCHRAEG.p(0, .05, 3.36), SCHRAEG.p(l, .05, 3.36), SCHRAEG.p(l, 0, 3.36), SCHRAEG.p(0, 0, 3.36)], SOCKELSTEIN)
    kante(m, SCHRAEG, l, 0, .05, FUSS, 3.36, SOCKELSTEIN, True)
    fugen(mf, SCHRAEG, zwischen(0, l, achsen))
    for a in achsen:
        R = versetzt(SCHRAEG, a)
        erdgeschoss(m, mf, R)
        erstes(m, mf, R)
        zweites(m, mf, R)
        keller(m, mf, R, False)


BODEN = 2.85  # Fußboden der Halle hinter den Arkaden


def gartenseite(m, fein, figuren):
    """Elf Arkaden vor einer Halle, darüber dieselben Fenster wie an der Straße"""
    l, R = math.dist(SW, GARTENECK), GARTEN
    b, zk, z1 = 1.10, 5.90, 6.81
    bogen_ = korbbogen(b, zk, z1, 10)
    offen = shapely.unary_union([Polygon([(a + x, z) for x, z in [(b, BODEN), *bogen_, (-b, BODEN)]]) for a in ACHSEN_GARTEN])
    flicken(m, R, shapely.box(0, BODEN, l, 7.25).difference(offen), 0, PUTZ)
    tafel(m, R, 0, l, FUSS, BODEN, .0, QUADER)
    flicken(m, R, shapely.box(0, 7.25, l, 17.05).difference(shapely.unary_union([shapely.box(a - .68, z0, a + .68, z) for a in ACHSEN_GARTEN for z0, z in ((8.78, 10.91), (13.42, 15.49))])), 0, PUTZ)
    # Halle: Boden, Decke, Rückwand
    tief, dick = -2.6, -.55
    p = lambda a, n, z: R.p(a, n, z)
    m.flaeche([p(0, 0, BODEN), p(l, 0, BODEN), p(l, tief, BODEN), p(0, tief, BODEN)], BANK)
    m.flaeche([p(0, tief, 6.95), p(l, tief, 6.95), p(l, dick, 6.95), p(0, dick, 6.95)], PUTZ)
    tafel(m, R, 0, l, BODEN, 6.95, tief, PUTZ)
    kante(m, R, 0, tief, 0, BODEN, 6.95, PUTZ, True)
    kante(m, R, l, tief, 0, BODEN, 6.95, PUTZ, False)
    # Rückseite der Pfeiler, durch die Bögen sichtbar
    flicken(m, Rahmen(R.p(0, dick, 0)[:2], -R.u[:2]), shapely.affinity.scale(shapely.box(0, BODEN, l, 6.95).difference(offen), -1, 1, origin=(0, 0)), 0, PUTZ)
    for a in ACHSEN_GARTEN:
        mf = fein(a)
        A = versetzt(R, a)
        for (x, z), (c, y) in zip([(b, BODEN), *bogen_], [*bogen_, (-b, BODEN)]):
            m.flaeche([A.p(x, dick, z), A.p(x, 0, z), A.p(c, 0, y), A.p(c, dick, y)], PUTZ)
        bogenleiste(m, A, korbbogen(b + .21, zk, z1 + .21, 10), bogen_, .04, 0, .0, RAHMEN, RAHMEN)
        koerper(m, A, [(-.145, 6.74), (.145, 6.74), (.235, 7.18), (-.235, 7.18)], 0, .10, RAHMEN)
        W = versetzt(R, a, tief)  # Fenster in der Rückwand
        gewaende(m, W, [(.86, 3.42, 6.15, .05), (.66, 3.62, 5.95, .02)], RAHMEN, zu=True)
        tafel(m, W, -.66, .66, 3.62, 5.95, .022, GLAS)
        raute(mf, W, -.66, .66, 3.62, 5.95, .05, .33, GITTER, .03)
        O = versetzt(R, a)
        erstes(m, mf, O)
        zweites(m, mf, O)
    pfeiler_ = [(max(0, c + b), min(l, d - b)) for c, d in zip((-9, *ACHSEN_GARTEN), (*ACHSEN_GARTEN, l + 9))]
    for i, (x0, x1) in enumerate(pfeiler_):
        x0, x1 = x0 if i else 0, x1 if i < len(pfeiler_) - 1 else l
        kasten(m, R, x0 - (.05 if i else 0), x1 + (.05 if i < len(pfeiler_) - 1 else 0), dick, .06, 5.80, 6.0, RAHMEN)
        for u, o in ((x0, x0 + .22), (x1 - .22, x1)):  # graue Kanten der Pfeiler
            tafel(m, R, u, o, 3.6, 5.80, .025, RAHMEN)
        tafel(m, R, x0, x1, BODEN, 3.6, .03, QUADER)
        for x in (x0, x1):
            kante(m, R, x, 0, .03, BODEN, 3.6, QUADER, x == x1)
    for a in (10.9, 27.85):
        fallrohr(m, R, a, 1.4)
    # Freitreppe vor dem mittleren Bogen: Die Stufen sind nur Bild, begehbar ist die schiefe Ebene darunter
    c, w = ACHSEN_GARTEN[5], 1.45
    for i in range(6):
        kasten(figuren, R, c - w, c + w, 0, .34 * (6 - i), FUSS, 1.79 + .212 * i, BANK, unten=False)
    m.flaeche([R.p(c - w, 2.3, 1.42), R.p(c + w, 2.3, 1.42), R.p(c + w, 0, BODEN), R.p(c - w, 0, BODEN)], BANK)


def garten(m):
    """Rokokogarten: Rasen zwischen den Wegen aus OpenStreetMap und das achteckige Becken. Hecken, Kugelbäume und Mauern stellt das Spiel auf.
    Hinein kommt man nicht, man sieht ihn von Westen über die Mauer und von oben"""
    wege = json.loads((Path(__file__).parent.parent / 'assets/stadt/stadt.json').read_text('utf8'))['fusswege']
    boden = lambda x, y: 1.67 + .0051 * (x - 12) + .0027 * (y + 468)  # Gelände, auf 5 cm genau
    x, y, r = 12.95, -467.53, 1.62
    netz = shapely.unary_union([shapely.LineString(np.reshape(w, (-1, 2))).intersection(shapely.box(-8, -486, 33.5, -452)) for w in wege])
    for feld in shapely.polygonize([netz]).geoms:
        beet = feld.buffer(-.95).buffer(.45).simplify(.2)
        if .6 < beet.area < 40 and not feld.contains(shapely.Point(x, y)):
            for t in shapely.constrained_delaunay_triangles(beet).geoms:
                m.flaeche([(*p, boden(*p) + .09) for p in list(orient(t).exterior.coords)[:3]], RASEN)
    innen, aussen = ([(x + k * math.cos(math.radians(29.8 + 45 * i)), y + k * math.sin(math.radians(29.8 + 45 * i))) for i in range(9)] for k in (r, r + .24))
    z = boden(x, y)
    for a, b, c, d in zip(aussen, aussen[1:], innen, innen[1:]):
        m.flaeche([(*a, z - .1), (*b, z - .1), (*b, z + .34), (*a, z + .34)], BECKEN)
        m.flaeche([(*a, z + .34), (*b, z + .34), (*d, z + .34), (*c, z + .34)], BECKEN)
        m.flaeche([(*d, z + .1), (*c, z + .1), (*c, z + .34), (*d, z + .34)], BECKEN)
    m.flaeche([(*p, z + .2) for p in innen[:-1]], WASSER)
    drehkoerper(m, x, y, [(.10, z + .2), (.05, z + .5), (.07, z + .85), (0, z + 1.0)], 6, '#EAF3F6')


# ---------------------------------------------------------------- Höfe
def hofachse(m, mf, R, erd=False):
    """Schlichtes Fenster wie am Hofflügel neben dem Garten: Rahmen, im ersten Stock gerade Verdachung"""
    for z0, z1 in ((8.90, 10.90), (13.30, 15.32)) + (((3.9, 5.9),) if erd else ()):
        gewaende(m, R, [(.80, z0 - .34, z1 + .16, .03), (.62, z0, z1, -.22)], RAHMEN, zu=True)
        fenster(m, mf, R, .62, z0, z1, z0 + .64 * (z1 - z0), (1, 2), -.22)
    simsstueck(m, R, -.98, .98, [(.0, 11.36), (.12, 11.44), (.24, 11.56), (.24, 11.62), (0, 11.72)], RAHMEN, BLECH)


def hofwand(m, mf, von, nach, z0, z1, achsen, erd=False):
    """Putzwand mit Fensterachsen"""
    R, l = wand(von, nach)
    loecher = [shapely.box(a - .62, u, a + .62, o) for a in achsen for u, o in ((8.90, 10.90), (13.30, 15.32)) + (((3.9, 5.9),) if erd else ())]
    form = shapely.box(0, z0, l, z1)
    flicken(m, R, form.difference(shapely.unary_union(loecher)) if loecher else form, 0, PUTZ)
    for a in achsen:
        hofachse(m, mf, versetzt(R, a), erd)
    return R, l


def hoefe(m, mf):
    # Hofflügel neben dem Garten: Die Obergeschosse kragen über das Erdgeschoss aus
    unten, oben = HOF_UNTEN, (HOFECK, schnitt(HOFECK, np.subtract(*HOF_UNTEN[::-1]), ZWISCHENBAU[0], np.subtract(ZWISCHENBAU[1], ZWISCHENBAU[0])))
    hofwand(m, mf, GARTENECK, HOFECK, FUSS, 17.05, ())
    hofwand(m, mf, HOFECK, unten[0], FUSS, 7.05, ())
    hofwand(m, mf, *unten, FUSS, 7.05, ())
    R, l = hofwand(m, mf, *oben, 7.05, 17.05, (4.29, 7.64, 10.98, 14.33, 17.55))
    simsstueck(m, R, 0, l, [(0, 7.02), (.10, 7.05), (.14, 7.18), (0, 7.24)], RAHMEN)
    platte(m, [unten[0], unten[1], oben[1], oben[0]], 7.05, PUTZ, True)
    # Hof zwischen den Flügeln
    hofwand(m, mf, ZWISCHENBAU[-1], FLACHBAU[0], FUSS, 17.05, (1.9, 5.25, 8.6, 11.6), True)
    hofwand(m, mf, FLACHBAU[-1], HOFKEHLE, FUSS, 17.05, (1.7,), True)
    hofwand(m, mf, HOFKEHLE, HOFENDE, FUSS, 17.05, (2.0, 5.3, 8.6), True)
    for ring_, dach_, fenster_ in ((ZWISCHENBAU, 20.62, {0: (), 1: (1.4, 4.2), 2: (), 3: (1.6, 4.75, 7.9)}), (FLACHBAU, 16.72, {0: (1.7, 4.2, 6.7), 1: (), 2: (4.2,)})):
        for i, achsen in fenster_.items():
            hofwand(m, mf, ring_[i], ring_[i + 1], FUSS, dach_, achsen if dach_ > 17 else (), dach_ > 17)
        k = [np.array(p) for p in ring_]
        # das Flachdach reicht hinter der Wand bis unter die Mansarde
        r = np.array((NORD.n[0], NORD.n[1])) * 1.35
        umriss = [tuple(q) for q in (k[0] + r, *k, k[-1] + r)]
        platte(m, umriss, dach_ - .12, '#B4B2AC')
        if dach_ > 17:  # neben der zurückweichenden Mansarde reicht die Wand weiter
            R, l = wand(k[-1], k[-1] + r)
            tafel(m, R, 0, l, 16.9, dach_, 0, PUTZ)
        for a, b in zip(umriss, umriss[1:]):  # Blech auf der niedrigen Brüstung
            R, l = wand(a, b)
            m.flaeche([R.p(0, 0, dach_), R.p(l, 0, dach_), R.p(l, -.25, dach_), R.p(0, -.25, dach_)], BLECH)
            m.flaeche([R.p(l, -.25, dach_ - .12), R.p(0, -.25, dach_ - .12), R.p(0, -.25, dach_), R.p(l, -.25, dach_)], BLECH)
    for a in (.22, .5, .78):  # helle Laufstreifen auf dem Kies
        p, q, r_, s = (np.array(ZWISCHENBAU[i]) for i in (0, 2, 3, 4))
        x, y = p + (s - p) * a, q + (r_ - q) * a
        W, l = wand(tuple(x), tuple(y))
        m.flaeche([W.p(.3, .22, 20.53), W.p(l - .4, .22, 20.53), W.p(l - .4, -.22, 20.53), W.p(.3, -.22, 20.53)], '#DEDCD6')


# ---------------------------------------------------------------- Dach
def gaube_unten(m, mf, R, vorn=-.5, klappe=False):
    """Gaube in der Ziegelfläche der Mansarde mit geschwungenem Segmentgesims. klappe = Lamellen statt Fenster"""
    V = versetzt(R, 0, vorn)
    tafel(m, V, -.64, .64, 17.30, 18.03, 0, BLECH)
    kopf = stich(1.24, 18.03, 19.56, 19.74, 6)
    loch = stich(.83, 18.16, 19.18, 19.33, 4)
    lochwand(m, V, kopf, [loch], 0, PUTZ)
    laibung(m, V, loch, 0, loch, -.14, PUTZ)
    blatt(m, V, loch, -.14, KASTEN if klappe else GLAS)
    if klappe:
        for i in range(7):
            tafel(mf, V, -.38, .38, 18.22 + .15 * i, 18.28 + .15 * i, -.12, '#6D6156')
    else:
        for x0, x1, z0, z1 in ((-.035, .035, 18.16, 19.31), (-.415, -.36, 18.16, 19.2), (.36, .415, 18.16, 19.2), (-.415, .415, 18.16, 18.22)):
            tafel(m, V, x0, x1, z0, z1, -.11, RAHMENHOLZ)
        tafel(mf, V, -.36, .36, 18.72, 18.74, -.115, SPROSSE)
    for q in (-1, 1):
        kante(m, V, q * .62, -1.1, 0, 17.30, 19.6, PUTZ, q > 0)
    aussen = [(x, 20.0 - .27 * (abs(x) / .87) ** 1.7) for x in (.87, .50, 0, -.50, -.87)]
    innen = [(x, 19.76 - .20 * (abs(x) / .66) ** 1.7) for x in (.66, .38, 0, -.38, -.66)]
    unten = [(x, z - .17) for x, z in aussen]
    bogenleiste(m, V, aussen, unten, .24, -1.1, .20)
    for a, b, c, d in zip(unten, unten[1:], innen, innen[1:]):
        m.flaeche([V.p(c[0], 0, c[1]), V.p(a[0], .20, a[1]), V.p(b[0], .20, b[1]), V.p(d[0], 0, d[1])], RAHMEN)
    for q in (-1, 1):  # Seiten und Unterseite des Überstands
        x, z = .87 * q, 19.73
        e = [V.p(x, -1.1, z - .17), V.p(x, .24, z - .17), V.p(x, .24, z), V.p(x, -1.1, z)]
        m.flaeche(e if q < 0 else e[::-1], RAHMEN)
        u = [V.p(q * .62, -1.1, z - .17), V.p(q * .62, 0, z - .17), V.p(q * .66, 0, z - .17), V.p(x, .20, z - .17), V.p(x, -1.1, z - .17)]
        m.flaeche(u if q < 0 else u[::-1], RAHMEN)


def gaube_oben(m, mf, R):
    """Gaube auf dem Oberdach: rundes Fenster unter einem gedrückten Rundgiebel, der in Schnecken ausläuft"""
    V, tief = versetzt(R, 0, -2.42), 2.0
    zm, rund = 23.44, ring(0, 22.93, .43, 10)
    lochwand(m, V, [(-.72, 22.0), (.72, 22.0), *korbbogen(.72, zm, 23.88, 8)], [rund], 0, PUTZ)
    laibung(m, V, rund, 0, rund, -.12, PUTZ)
    blatt(m, V, rund, -.12, GLAS)
    for x0, x1, z0, z1 in ((-.022, .022, 22.52, 23.34), (-.41, .41, 22.91, 22.95)):
        tafel(mf, V, x0, x1, z0, z1, -.10, RAHMENHOLZ)
    aussen, innen = korbbogen(.91, zm, 24.0, 8), korbbogen(.68, zm, 23.80, 8)
    for a, b, c, d in zip(aussen, aussen[1:], innen, innen[1:]):
        blatt(m, V, [a, b, d, c], .19, RAHMEN)
        m.flaeche([V.p(c[0], 0, c[1]), V.p(c[0], .19, c[1]), V.p(d[0], .19, d[1]), V.p(d[0], 0, d[1])], RAHMEN)
        m.flaeche([V.p(a[0], .19, a[1]), V.p(a[0], -tief, a[1]), V.p(b[0], -tief, b[1]), V.p(b[0], .19, b[1])], BLECH)
    for q in (-1, 1):
        kante(m, V, q * .72, -tief, 0, 22.0, zm, PUTZ, q > 0)
        u = [V.p(q * .68, -tief, zm), V.p(q * .68, .19, zm), V.p(q * .91, .19, zm), V.p(q * .91, -tief, zm)]
        m.flaeche(u if q < 0 else u[::-1], RAHMEN)
        relief(m, V, ring(q * .71, zm, .165, 7), .22, RAHMEN)
        spirale(mf, V, q * .70, zm + .01, .125, -q, 1.2, .025, .228, TIEFE, 9)


def dachluke(m, R, a, n, farbe=ORANGE):
    """Kleine Schleppgaube an den Hofseiten"""
    z = KANTE[1] + (KANTE[0] - n) * STEIGUNG
    V = versetzt(R, a, n)
    blatt(m, V, rechteck(0, .9, z - .2, z + .55), 0, RAHMENHOLZ)
    tafel(m, V, -.36, .36, z + .12, z + .47, .03, KELLER)
    dach(m, [V.p(-.52, .12, z + .53), V.p(.52, .12, z + .53), V.p(.52, -1.1, z + .98), V.p(-.52, -1.1, z + .98)], farbe)
    for q in (-1, 1):
        e = [V.p(q * .45, -1.1, z), V.p(q * .45, 0, z - .2), V.p(q * .45, 0, z + .55), V.p(q * .45, -1.1, z + .97)]
        m.flaeche(e if q < 0 else e[::-1], farbe)


def daecher(m, fein):
    """Untere Mansarde als Profil entlang der Wände, darüber das Oberdach aus ebenen Flächen zwischen Traufe und First"""
    west_oben, west_unten = np.subtract(WEST, NW), np.subtract(SW, WEST)
    sued = np.subtract(HOFENDE, SO)
    q = NORD.n[:2]
    sprung = NORD.p(47.42, 0, 0)[:2]  # hier wechselt die Hofseite von der ausgekragten zur amtlichen Flucht
    farbwechsel = NORD.p(17.3, 0, 0)[:2]
    strasse = Traufe([SO, NO, farbwechsel, KNICK, NW], sued, west_oben)
    hofweg = np.subtract(*HOF_UNTEN[::-1])
    garten = Traufe([SW, GARTENECK, HOFECK, schnitt(HOFECK, hofweg, sprung, q)], west_unten, q)
    wand9 = np.subtract(FLACHBAU[0], ZWISCHENBAU[-1])
    hof = Traufe([schnitt(FLACHBAU[0], wand9, sprung, q), HOFKEHLE, HOFENDE], q, sued)
    # Gesimse mit ihren Vorsprüngen an Ecke und Mittelteil
    vorn = [OST.p(a, n, 0) for a, n in stufenzug(-9.6, 9.65, [(-9.6, -9.02, .05), (9.02, 9.65, .05), (*RISALIT, .11)])]
    nord = [NORD.p(a, n, 0) for a, n in ((.95, .05), (.95, 0))]
    balkon_ = [OST.p(a, n, 0) for a, n in stufenzug(-9.6, 9.65, [(-9.6, -9.02, .05), (9.02, 9.65, .05), (*RISALIT, .67)])]
    zug = lambda punkte, anfang, ende: Traufe([p[:2] for p in punkte], anfang, ende)
    flucht = zug([*vorn, *nord, KNICK, NW], sued, west_oben)
    zug([*balkon_, *nord, KNICK, NW], sued, west_oben).gesims(m, GURT, RAHMEN, BLECH)
    flucht.gesims(m, GURT_UNTEN, RAHMEN)
    flucht.gesims(m, LEISTE, RAHMEN)
    flucht.gesims(m, GESIMS, RAHMEN, RINNE)
    hinten = zug([SW, GARTENECK, HOFECK], west_unten, None)
    hinten.gesims(m, GURT_UNTEN, RAHMEN)
    hinten.gesims(m, GURT, RAHMEN, BLECH)
    hinten.gesims(m, LEISTE, RAHMEN)
    garten.gesims(m, GESIMS, RAHMEN, RINNE)
    hof.gesims(m, GESIMS, RAHMEN, RINNE)
    # untere Mansarde
    for t, profil, farben in ((strasse, STRASSE, (ROT, HELLROT, DUNKEL_Z, DUNKEL_Z)), (garten, GARTENDACH, (DUNKEL_Z, DUNKEL_Z, HELLROT)), (hof, STRASSE, (HELLROT, HELLROT))):
        t.zug(m, profil[:2], BLECH)
        for i, f in enumerate(farben):
            t.zug(m, profil[1:], f, (i,))
        t.zug(m, [profil[-1], *UNTERSICHT[1:]], KASTEN)
    # Oberdach
    F = {k: np.array(v) for k, v in FIRSTE.items()}
    e = lambda t, i: t.p(i, *KANTE)
    auf = lambda t: (*NORD.p(t, 0, 0)[:2] + q * KANTE[0], KANTE[1])  # Punkt auf der Traufe der Nordseite
    first = lambda s: F['nord_o'] + (F['nord_w'] - F['nord_o']) * s
    lage = lambda p: float((np.array(p)[:2] - NORD.o[:2]) @ NORD.u[:2])
    a, b, w = lage(F['nord_o']), lage(F['nord_w']), 37.
    grenze = first((w - a) / (b - a))
    dach(m, [e(strasse, 0), e(strasse, 1), F['vorn_n'], F['vorn_s']], GRAUBRAUN)
    dach(m, [e(strasse, 1), auf(a), F['nord_o'], F['vorn_n']], BRAUN)
    dach(m, [auf(a), auf(w), grenze, F['nord_o']], BRAUN)
    dach(m, [auf(w), auf(b), F['nord_w'], grenze], GRAUBRAUN)
    dach(m, [auf(b), e(strasse, 3), F['west_o'], F['nord_w']], GRAUBRAUN)
    dach(m, [e(strasse, 3), F['west_w'], F['west_o']], GRAUBRAUN)
    dach(m, [e(strasse, 3), e(strasse, 4), F['west_w']], GRAUBRAUN)
    am_knick = np.array(WEST)
    t = -float((am_knick - np.array(SW)) @ GARTEN.n[:2])
    dach(m, [e(garten, 0), e(garten, 1), F['west_o'], F['west_w'], (*WEST, KANTE[1] + (t + KANTE[0]) * STEIGUNG)], GRAUBRAUN)
    dach(m, [e(garten, 1), e(garten, 2), F['nord_w'], F['west_o']], BRAUN)
    kamm = first((47.42 - a) / (b - a))
    dach(m, [e(garten, 2), e(garten, 3), kamm, F['nord_w']], ORANGE)
    dach(m, [e(hof, 0), e(hof, 1), F['nord_o'], kamm], ORANGE)
    dach(m, [e(hof, 1), e(hof, 2), F['vorn_s'], F['vorn_n'], F['nord_o']], ORANGE)
    # Stirn an der Stufe zwischen den beiden Hofseiten
    k = np.array(e(garten, 3))
    m.flaeche([(*kamm[:2], 20.4), (*k[:2], 20.4), k, kamm], BRAUN)
    m.flaeche([(*kamm[:2], 20.4), (*k[:2], 20.4), k, kamm][::-1], BRAUN)
    for p, s in ((e(strasse, 1), F['vorn_n']), (F['vorn_n'], F['vorn_s']), (F['vorn_n'], F['nord_o']), (F['nord_o'], F['nord_w']), (F['nord_w'], F['west_o']), (F['west_o'], F['west_w']), (e(garten, 1), F['west_o'])):
        stange(m, np.array(p) + (0, 0, .0), np.array(s) + (0, 0, .0), .12, '#8A4F3A')
    # Giebelwände im Westen und Süden, bis unter die Dachhaut, daneben die Enden des Überstands
    for t, i, profil in ((strasse, 0, STRASSE), (strasse, 4, STRASSE), (garten, 0, GARTENDACH), (hof, 2, STRASSE)):
        stirn(m, lambda n, z: t.p(i, n, z), [*[p for p in profil if p[0] > 0], (0, an_der_wand(profil))], BLECH, 1 if i == 0 else -1)
    giebelwand(m, [NW, WEST, SW], (strasse, 4, STRASSE), (garten, 0, GARTENDACH), F['west_w'])
    giebelwand(m, [HOFENDE, SO], (hof, 2, STRASSE), (strasse, 0, STRASSE), F['vorn_s'])
    # Gauben
    for i, a in enumerate(ACHSEN_OST, 1):
        R = versetzt(OST, a)
        if i in (2, 6):
            gaube_unten(m, fein('ost'), R)
        if i in (2, 4, 6):
            gaube_oben(m, fein('ost'), R)
    for i, a in enumerate(ACHSEN_NORD, 1):
        R = versetzt(NORD, a)
        if i % 2 == 0:
            gaube_unten(m, fein(a), R, klappe=i in (4, 6))
        if i % 4 == 2:
            gaube_oben(m, fein(a), R)
    for i, a in enumerate(ACHSEN_GARTEN, 1):
        R = versetzt(GARTEN, a)
        if i % 2:
            gaube_unten(m, fein(('garten', a)), R, -.02)
        if i in (3, 7):
            gaube_oben(m, fein(('garten', a)), R)
    H, _ = wand(HOFECK, garten.punkte[-1])
    for a in (4.29, 10.98, 17.67):
        gaube_unten(m, fein('hof'), versetzt(H, a), -.02)
    H, _ = wand(*hof.punkte[:2])
    for x in (12.6, 19.3, 25.6):
        gaube_unten(m, fein('hof'), versetzt(H, x))
    for a in (23.0, 36.6):
        dachluke(m, H, float((np.array(NORD.p(a, 0, 0)) - H.o)[:2] @ H.u[:2]), -2.0)
    H, _ = wand(HOFECK, garten.punkte[-1])
    dachluke(m, H, 9.6, -2.4)
    H, _ = wand(HOFKEHLE, HOFENDE)
    for a in (2.0, 6.6):
        dachluke(m, H, a, -4.2)
    # Kamine
    for x, y in ((17.9, -445.7), (-2.6, -449.2)):
        K = Rahmen((x, y), GARTEN.u[:2])
        quader(m, K, -.75, .75, -.5, .5, 23.6, 27.25, PUTZ)
        quader(m, K, -.83, .83, -.58, .58, 27.10, 27.30, BLECH, boden=True)


def an_der_wand(profil):
    """Höhe, in der ein Dachprofil über der Flucht der Wand liegt"""
    return float(np.interp(0, [-n for n, z in profil], [z for n, z in profil]))


def giebelwand(m, ecken, rechts, links, first):
    """Brandwand unter dem Dachprofil. ecken von links nach rechts gesehen, rechts und links = (Traufe, Ecke, Profil) an ihren Enden"""
    strecken = [wand(p, q) for p, q in zip(ecken, ecken[1:])]
    lauf = lambda p: min(((abs((np.array(p[:2]) - R.o[:2]) @ R.n[:2]), v + float((np.array(p[:2]) - R.o[:2]) @ R.u[:2])) for (R, l), v in zip(strecken, np.cumsum([0] + [l for _, l in strecken]))), key=lambda k: k[0])[1]
    rand_ = []
    for t, i, profil in (rechts, links):
        rand_.append([(lauf(t.p(i, n)), z) for n, z in [(0, 17.0), (0, an_der_wand(profil)), *[p for p in profil if p[0] < 0], *UNTERSICHT[1:]]])
    gesamt = sum(l for _, l in strecken)
    form = Polygon([(0, FUSS), (gesamt, FUSS), *rand_[1], (lauf(first), first[2]), *rand_[0][::-1]]).buffer(0)
    anfang = 0.
    for R, l in strecken:
        teil = form.intersection(shapely.box(anfang - (5 if anfang == 0 else 0), 0, anfang + l + (5 if anfang + l > gesamt - .01 else 0), 40))
        flicken(m, R, shapely.affinity.translate(teil, -anfang), 0, PUTZ)
        anfang += l


def schaezlerpalais():
    m, figuren, teile = Netz(), Netz(), {}

    def fein(ort):
        """Zierrat in Stücken von höchstens 30 m, weil die Sichtweite ab der Mitte eines Stücks zählt"""
        if isinstance(ort, tuple):
            name = f'garten{1 + int(ort[1] // 20)}'
        else:
            name = ort if isinstance(ort, str) else f'nord{1 + min(3, int(ort // 25))}'
        return teile.setdefault(name, Netz())

    schauseite(m, fein('ost'))
    nordseite(m, fein)
    gartenseite(m, lambda a: fein(('garten', a)), figuren)
    garten(figuren)
    hoefe(m, fein('hof'))
    daecher(m, fein)
    for n in (m, figuren, *teile.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Palais': {'Stein': m}, 'Palais_figuren': {'Stein': figuren}, **{f'Palais_{name}_fein': {'Stein': n} for name, n in teile.items()}}
