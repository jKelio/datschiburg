"""Das Rote Tor mit der Stadtmauer, dahinter der Brunnenmeisterhof mit den beiden Wassertürmen und etwas abseits der Kastenturm.

Grundrisse nach dem amtlichen Gebäudemodell, Dächer nach dem amtlichen Oberflächenmodell. Alles Übrige ist in acht freien Fotos
gemessen, deren Kameras aus Passpunkten gelöst sind. Das Spielgebiet endet kurz vor dem Tor, darum sind seine Flügel geschlossen
und die Südseiten nur einfach.

Punkte sind (Ost, Nord), Höhen zählen ab dem Rathausplatz. An den Wänden zählt a von außen gesehen nach rechts."""
import math
import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from kirche import *
from moritz import Wand, drache
from rathaus import Mauer, kante, kasten, profilzug, rechteck, schieben, simsstueck

FUSS = -10.  # tiefer als das Gelände, am Hof liegt es bei -8,9
QUADER, QUADERFUSS, RITZE, ROT = '#A9ABB0', '#9B9DA3', '#85878D', '#D2573B'
ZIEGELWAND, ZIEGELALT, ROLLSCHICHT, ZIEGELFUGE, MOOSDACH = '#BC9F8A', '#A98D79', '#C6B1A0', '#8F7663', '#744C3D'
BRETTER, TUERROT, BEIGE = '#7D7068', '#4A211B', '#B5AC9C'
FALZBLECH, RINNE, FENSTERHOLZ, TORHOLZ, TORDUNKEL, GANG = '#4B4C4E', '#3E3A38', '#7E5530', '#4A3D33', '#2A2320', '#37312E'
STABGLAS, GRAT, SCHNEEFANG, RILLE = '#59615F', '#B9563A', '#4A4038', '#9EA0A6'
PUTZSTEIN, PUTZFUGE, BOSSEN, BRUESTUNG, KASTENROT = '#D8D1BF', '#ABA391', '#C9C1B0', '#ADA596', '#CF5A41'
KUPFERDACH, KUPFERNAHT, DUNKELHOLZ, ZELTDACH, DACHKEHLE = '#93BFA8', '#7FAE97', '#3E322C', '#8B8E92', '#5A5C5F'


# ---------------------------------------------------------------- Bauteile
class Rundung:
    """Rahmen für eine abgerundete Ecke, a zählt auf dem Bogen. Flächen darauf werden in Streifen zerlegt."""
    def __init__(s, mitte, r, w0, winkel, k=6):
        s.mitte, s.r, s.w0, s.l, s.k = mitte, r, w0, r * winkel, k

    def richtung(s, a):
        w = s.w0 + a / s.r
        return np.array((math.cos(w), math.sin(w), 0.))

    def p(s, a, n, z):
        w = s.w0 + a / s.r
        return np.array((s.mitte[0] + (s.r + n) * math.cos(w), s.mitte[1] + (s.r + n) * math.sin(w), z))

    def dicht(s, umriss):
        """Zusätzliche Ecken, wo eine Kante von einem Streifen in den nächsten läuft"""
        aus = []
        for (a, z), (b, y) in zip(umriss, umriss[1:] + umriss[:1]):
            t = sorted({(i * s.l / s.k - a) / (b - a) for i in range(s.k + 1)} if abs(b - a) > 1e-6 else ())
            aus += [(a, z)] + [(a + (b - a) * q, z + (y - z) * q) for q in t if 1e-4 < q < 1 - 1e-4]
        return aus


def glatt(m, punkte, normalen, farbe):
    """Stück einer Rundung: Jede Ecke bringt ihre eigene Richtung mit, damit das Licht darüber weich verläuft."""
    b, c = len(m.v), hexrgb(farbe)
    for p, n in zip(punkte, normalen):
        n = np.asarray(n, float) / np.linalg.norm(n)
        m.v.append((p[0], p[2], -p[1])), m.n.append((n[0], n[2], -n[1])), m.u.append((0., 0.)), m.w.append((0., 0.)), m.c.append((*c, 1.))
    m.i += [b + j for k in range(1, len(punkte) - 1) for j in (0, k, k + 1)]


def vielecke(form):
    if form.geom_type == 'Polygon':
        return [form] if form.area > 1e-4 else []
    return [v for g in getattr(form, 'geoms', ()) for v in vielecke(g)]


def fuellen(m, R, form, n, farbe):
    """Beliebige Form [(a, z)] mit Löchern als Fläche"""
    rund = isinstance(R, Rundung)
    felder = [form] if not rund else [form.intersection(box(i * R.l / R.k, -99, (i + 1) * R.l / R.k, 99)) for i in range(R.k)]
    for v in (v for f in felder for v in vielecke(f)):
        for t in shapely.constrained_delaunay_triangles(v).geoms:
            e = list(orient(t).exterior.coords)[:3]
            if rund:
                glatt(m, [R.p(a, n, z) for a, z in e], [R.richtung(a) for a, z in e], farbe)
            else:
                blatt(m, R, e, n, farbe)


def aufsatz(m, R, form, n0, n1, farbe):
    """Platte vor der Wand: Vorderseite bei n1, dazu alle Kanten zurück bis n0"""
    fuellen(m, R, form, n1, farbe)
    for v in vielecke(form):
        v = orient(v)
        for r in (v.exterior, *v.interiors):
            u = [tuple(p[:2]) for p in r.coords[:-1]]
            if isinstance(R, Rundung):
                u = R.dicht(u)
            laibung(m, R, u, n0, u, n1, farbe)


def tiefe(m, R, folge, farbe, innen=DUNKEL):
    """Öffnung aus gleich langen Umrissen [(Umriss, n), …], erst vor die Wand, dann hinein. innen = Farbe am Ende"""
    for (a, na), (b, nb) in zip(folge, folge[1:]):
        laibung(m, R, a, na, b, nb, farbe)
    if innen:
        blatt(m, R, *folge[-1], innen)


def strich(m, R, p, q, b, n, farbe):
    """Schmaler gerader Streifen von p nach q, auf einer Rundung in Stücken"""
    if isinstance(R, Rundung) and abs(q[0] - p[0]) > 1.01 * R.l / R.k:
        x = np.unique([p[0], q[0], *(a for a in np.linspace(0, R.l, R.k + 1) if min(p[0], q[0]) < a < max(p[0], q[0]))])
        for a, c in zip(x, x[1:]):
            strich(m, R, (a, p[1]), (c, q[1]), b, n, farbe)
        return
    d = np.subtract(q, p)
    l = np.linalg.norm(d)
    if l > .02:
        s = np.array((-d[1], d[0])) / l * b / 2
        m.flaeche([R.p(x, n, z) for x, z in (p - s, q - s, q + s, p + s)], farbe)


def linien(form):
    if form.geom_type == 'LineString':
        return [] if form.is_empty else [np.array(form.coords)]
    return [v for g in getattr(form, 'geoms', ()) for v in linien(g)]


def fugen(mf, R, form, oben, hoch, lang, farbe=RITZE, b=.03, n=.015, reihen=99, versatz=0.):
    """Eingeritzte Quader: Lagen der Höhe hoch ab oben, Stoßfugen im Abstand lang, in jeder zweiten Lage versetzt"""
    a0, z0, a1, z1 = form.bounds
    for k in range(reihen):
        z = oben - k * hoch
        if z < z0:
            break
        for l in linien(LineString([(a0 - 1, z), (a1 + 1, z)]).intersection(form)):
            strich(mf, R, l[0], l[-1], b, n, farbe)
        s = versatz + (k % 2) * lang / 2
        for i in range(math.ceil((a0 + b - s) / lang), math.floor((a1 - b - s) / lang) + 1):  # keine auf der Hausecke, sie stünde über
            for l in linien(LineString([(s + i * lang, z - hoch), (s + i * lang, z)]).intersection(form)):
                if math.dist(l[0], l[-1]) > hoch / 2:  # Stummel neben Bögen und Rahmen weglassen
                    strich(mf, R, l[0], l[-1], b, n, farbe)


class Front(Wand):
    """Wand, deren Laibungen dieselbe Farbe haben. Aus der Fläche werden am Ende alle Öffnungen ausgeschnitten."""
    def __init__(s, m, mf, R, farbe, n=0.):
        if isinstance(R, Rundung):
            s.m, s.mf, s.R, s.loecher = m, mf, R, []
        else:
            super().__init__(m, mf, R, n)
        s.farbe = farbe

    def flaeche(s, umriss):
        return Polygon(umriss).difference(shapely.union_all([Polygon(u) for u in s.loecher]))

    def zonen(s, umriss, *zonen):
        """Fläche in waagerechten Zonen [(Unterkante, Farbe), …] von oben nach unten, ohne Angabe einfarbig"""
        form, oben = s.flaeche(umriss), 99
        for unten, farbe in zonen or ((-99, s.farbe),):
            fuellen(s.m, s.R, form.intersection(box(-999, unten, 999, oben)), 0, farbe)
            oben = unten
        return form

    def fenster(s, a0, a1, z0, z1, tief=.2, teilung=(2, 2), scheiben=(0, 0), holz=FENSTERHOLZ, rahmen=.07, riegel=None, laibung=None, glas=GLAS):
        """Holzfenster. teilung = Flügel nebeneinander und übereinander, scheiben = Felder der Bleiverglasung je Fenster"""
        u = rechteck((a0 + a1) / 2, a1 - a0, z0, z1)
        s.loch(s.R.dicht(u) if isinstance(s.R, Rundung) else u, tief, laibung or s.farbe, innen=glas)
        n, r = .03 - tief, rahmen
        for x0, x1, y0, y1 in ((a0, a0 + r, z0, z1), (a1 - r, a1, z0, z1), (a0 + r, a1 - r, z0, z0 + r), (a0 + r, a1 - r, z1 - r, z1)):
            tafel(s.m, s.R, x0, x1, y0, y1, n, holz)
        for i in range(1, teilung[0]):
            a = a0 + (a1 - a0) * i / teilung[0]
            tafel(s.m, s.R, a - r * .55, a + r * .55, z0 + r, z1 - r, n, holz)
        for z in riegel or [z0 + (z1 - z0) * i / teilung[1] for i in range(1, teilung[1])]:
            tafel(s.m, s.R, a0 + r, a1 - r, z - r * .5, z + r * .5, n + .015, holz)
        for i in range(1, scheiben[0]):
            a = a0 + (a1 - a0) * i / scheiben[0]
            tafel(s.mf, s.R, a - .008, a + .008, z0, z1, .015 - tief, STABGLAS)
        for i in range(1, scheiben[1]):
            z = z0 + (z1 - z0) * i / scheiben[1]
            tafel(s.mf, s.R, a0, a1, z - .008, z + .008, .015 - tief, STABGLAS)


def ziegelbogen(mf, R, c, b, zk, z1, breit=.34, n=.015, k=10, fugen_=True):
    """Hochkant gemauerter Bogen über einer Öffnung"""
    innen, aussen = (schieben(c, stich(b + 2 * w, 0, zk, z1 + w, k)[2:]) for w in (0, breit))
    for i in range(k):
        mf.flaeche([R.p(a, n, z) for a, z in (aussen[i], aussen[i + 1], innen[i + 1], innen[i])], ROLLSCHICHT)
        if fugen_:
            for t in (0, .5):
                p, q = (np.array(u[i]) * (1 - t) + np.array(u[i + 1]) * t for u in (innen, aussen))
                strich(mf, R, p, q, .025, n + .015, ZIEGELFUGE)


def dachrinne(m, punkte, farbe=RINNE, r=.07):
    for p, q in zip(punkte, punkte[1:]):
        stange(m, p, q, r, farbe)
    for p, q in ((punkte[0], punkte[1]), (punkte[-1], punkte[-2])):  # Enden zu
        d = np.subtract(q, p)
        s = np.cross(d, (0, 0, 1) if abs(d[0]) + abs(d[1]) > .01 else (1, 0, 0))
        s = s * r / np.linalg.norm(s)
        h = np.cross(s, d) / np.linalg.norm(d)
        m.flaeche([p + s, p + h, p - s, p - h], farbe)


def umlauf(m, stuecke, profil, farbe):
    """Gesims um einen Bau mit runden Ecken, stuecke = [(p, n, q, k), …]: von p nach q, n und k zeigen dort nach außen"""
    for p, n, q, k in stuecke:
        for (n0, z0), (n1, z1) in zip(profil, profil[1:]):
            hoch = np.array((0, 0, n0 - n1))
            e = [(*(o + r * t), z) for o, r, t, z in ((p, n, n0, z0), (q, k, n0, z0), (q, k, n1, z1), (p, n, n1, z1))]
            glatt(m, e, [(*(r * (z1 - z0)), 0) + hoch for r in (n, k, k, n)], farbe)


def geschlossen(m, R, umriss, n0, n1, farbe):
    """Körper mit beliebigem Querschnitt [(a, z)] zwischen n0 und n1, auch von hinten zu"""
    if not Polygon(umriss).exterior.is_ccw:
        umriss = umriss[::-1]
    aufsatz(m, R, Polygon(umriss), n0, n1, farbe)
    lochwand(m, Rahmen(R.p(0, n0, 0)[:2], -R.u[:2]), [(-a, z) for a, z in umriss[::-1]], [], 0, farbe)


def lattentor(m, mf, R, a0, a1, z0, z1, n, mitte=None):
    """Dunkles Tor aus senkrechten Latten, dahinter Schatten"""
    tafel(m, R, a0, a1, z0, z1 - .06, n, TORDUNKEL)
    k = round((a1 - a0) / .15)
    for i in range(k):
        a = a0 + (i + .5) * (a1 - a0) / k
        tafel(mf, R, a - .045, a + .045, z0, z1, n + .03, TORHOLZ)
    for z in (z0 + .5, (z0 + z1) / 2, z1 - .25):
        tafel(mf, R, a0, a1, z - .05, z + .05, n + .045, TORHOLZ)
    if mitte:
        tafel(mf, R, mitte - .02, mitte + .02, z0, z1, n + .055, DUNKEL)


def wandlaterne(mf, R, a, z):
    """Alte Augsburger Laterne an der Wand, 1 m hoch (Foto 28), z = untere Spitze"""
    t = .50
    x, y, _ = R.p(a, t, 0)
    tafel(mf, R, a - .05, a + .05, z - .40, z + .02, .03, EISENGRUEN)
    for p, q in (((0, z - .065), (t - .04, z - .04)), ((0, z - .27), (t - .07, z - .10)), ((t - .07, z - .10), (t, z + .01))):
        stange(mf, R.p(a, *p), R.p(a, *q), .02, EISENGRUEN)
    d = math.atan2(R.u[1], R.u[0])
    drehkoerper(mf, x, y, [(0, z + .17), (.14, z + .17), (.205, z + .57)], 6, LATERNENGLAS, d)
    drehkoerper(mf, x, y, [(.15, z + .15), (.175, z + .155), (.175, z + .185), (.15, z + .19)], 6, EISENGRUEN, d)
    drehkoerper(mf, x, y, [(.20, z + .565), (.287, z + .575), (.106, z + .73), (.05, z + .74), (.05, z + .84), (.095, z + .85), (.045, z + .91), (.012, z + 1.)], 6, EISENGRUEN, d)
    for i in range(6):
        w = d + math.pi * i / 3
        c = np.array((math.cos(w), math.sin(w), 0))
        for (r0, z0), (r1, z1) in (((.05, 0), (.15, .17)), ((.147, .17), (.212, .57))):
            stange(mf, (x, y, z + z0) + c * r0, (x, y, z + z1) + c * r1, .012, EISENGRUEN)


EISENGRUEN, LATERNENGLAS = '#33403B', '#D9DBCF'


# ---------------------------------------------------------------- Torturm
NO, NW, SW, SO = (374.01, -998.67), (365.08, -998.89), (365.69, -1007.20), (374.12, -1007.03)
O0, W0, O1, W1, O2, W2 = (375.84, -998.63), (363.47, -998.91), (375.92, -1000.22), (363.65, -1000.50), (374.04, -1000.12), (365.20, -1000.58)
HELM = (369.55, -1002.93)  # Mitte der Laterne
BAENDER = ((14.47, 14.96), (16.01, 16.50), (17.57, 18.04), (19.11, 19.60))
FUGE0, FUGE = 12.30, .596  # oberste Fuge und Höhe einer Quaderlage


def torturm(m, f):
    schaft(m, f['tor'])
    turmkopf(m, f['tor'])
    turmdach(m, f['tor'])


def schaft(m, mf):
    R, l = wand(NO, NW)
    w = Front(m, mf, R, QUADER)
    c, b = 4.39, 5.04
    bogenform = lambda z0: schieben(c, spitz(b, z0, -1.71, 1.70, 12))
    w.loecher.append(bogenform(FUSS))
    laibung(m, w.R, bogenform(FUSS), 0, bogenform(FUSS), -1.05, QUADER)
    laibung(m, w.R, bogenform(FUSS), -1.05, bogenform(FUSS), -3.7, GANG)
    blatt(m, w.R, bogenform(FUSS), -3.7, '#1F1B1A')
    lattentor(m, mf, w.R, c - b / 2, c + b / 2, FUSS, -.70, -1.02, 4.2)
    for a0, a1 in ((2.65, 3.33), (5.51, 6.20)):
        w.fenster(a0, a1, 8.42, 9.15, .28, (2, 1))
    for a0, a1 in ((2.40, 3.53), (5.30, 6.42)):
        w.fenster(a0, a1, 4.13, 5.54, .10, (2, 2), (6, 6), rahmen=.09, riegel=[4.92])
        kasten(m, R, a0 - .05, a1 + .05, 0, .06, 4.07, 4.13, FALZBLECH)
    umriss = [(-2.16, FUSS), (10.54, FUSS), (10.54, 6.40), (l, 9.47), (l, 12.4), (0, 12.4), (0, 9.47), (-1.83, 6.40), (-1.83, 1.90), (-2.16, 1.39)]
    form = w.zonen(umriss, (-1.45, QUADER), (-99, QUADERFUSS))
    # eingeritzte Fugen, um die Fenster als Rahmen, am Bogen als Keilsteine
    bogen_ = Polygon(bogenform(FUSS))
    kranz = bogen_.buffer(1.05, join_style='mitre', mitre_limit=3)
    schild = Polygon([(3.77, 3.10), (3.77, 2.69), (4.09, 1.60), (4.68, 1.60), (4.99, 2.69), (4.99, 3.10)])
    rahmen = [box(a0, z0, a1, z1) for a0, z0, a1, z1 in ((2.41, 8.13, 3.59, 9.31), (5.27, 8.13, 6.46, 9.31), (2.12, 3.91, 3.83, 5.75), (5.01, 3.91, 6.73, 5.75))]
    frei = form.intersection(box(-9, -1.42, 20, 12.29)).difference(shapely.union_all([kranz, schild.buffer(.08), *rahmen]))
    fugen(mf, R, frei, FUGE0, FUGE, 1.19)
    for q in rahmen:
        for p, r in zip(q.exterior.coords, q.exterior.coords[1:]):
            strich(mf, R, np.array(p), np.array(r), .03, .015, RITZE)
    for k in range(24):
        z = FUGE0 - k * FUGE
        for q in getattr(kranz.exterior.intersection(LineString([(-9, z), (20, z)])), 'geoms', ()):
            p = bogen_.exterior.interpolate(bogen_.exterior.project(q))
            strich(mf, R, np.array((q.x, q.y)), np.array((p.x, p.y)), .03, .015, RITZE)
    # Keilstein über dem Bogen: oben drei runde Mulden, darunter drei Rillen
    aufsatz(m, R, schild, 0, .04, QUADER)
    strich(mf, R, (3.77, 2.69), (4.99, 2.69), .03, .055, RITZE)
    for i, a in enumerate((4.10, 4.385, 4.67)):
        scheibe(mf, R, a, 2.90, .08, .055, RITZE, 8)
        blatt(mf, R, [(a - .055 + .03 * (1 - i), 1.75), (a + .055 + .03 * (1 - i), 1.75), (a + .085, 2.58), (a - .085, 2.58)], .055, RILLE)
    wandlaterne(mf, R, 10.40, .15)
    # übrige Seiten
    kopf = lambda w, u: w.zonen(u, (-1.45, QUADER), (-99, QUADERFUSS))
    for p, q, z1 in ((NW, SW, 12.4), (SW, SO, 12.4), (SO, NO, 12.4)):
        S, k = wand(p, q)
        a0, a1 = .03 * (p is NW), k - .03 * (p is SO)  # hinter den Schultern zurück, sonst schimmert die Kante durch die Front
        form = kopf(Front(m, mf, S, QUADER), [(a0, FUSS), (a1, FUSS), (a1, 9.2), (k, 9.2), (k, z1), (0, z1), (0, 9.2), (a0, 9.2)])
        if p != SW:
            schulter = box(-1, -99, 1.6, 6.4) if p is NW else box(k - 1.4, -99, k + 1, 6.4)  # verdeckt
            fugen(mf, S, form.intersection(box(-9, -1.42, 20, 12.29)).difference(schulter), FUGE0, FUGE, 1.19)
    for p, q, r, a in ((W0, W1, W2, l), (O2, O1, O0, 0)):  # Schultern
        aussen, k = wand(*((p, q) if p is W0 else (q, r)))
        kopf(Front(m, mf, aussen, QUADER), [(0, FUSS), (k, FUSS), (k, 6.40), (0, 6.40)])
        fugen(mf, aussen, box(0, -1.42, k, 6.3), FUGE0, FUGE, 1.19)
        S, k = wand(*((q, r) if p is W0 else (p, q)))
        hoch, tief = (k, 0) if p is W0 else (0, k)
        kopf(Front(m, mf, S, QUADER), [(0, FUSS), (k, FUSS), *(((k, 9.47), (0, 6.40)) if p is W0 else ((k, 6.40), (0, 9.47)))])
        s, b = (1, 1.61) if p is W0 else (-1, 1.83)
        blech = lambda t, o: (a + s * t * b, 9.47 - t * 3.07 + o)
        geschlossen(m, R, [blech(-.02, 0), blech(1.05, 0), blech(1.05, .12), blech(-.02, .12)], -1.68, .08, FALZBLECH)
        for i in range(4):
            n = .04 - i * .56
            stange(mf, R.p(blech(0, .13)[0], n, blech(0, .13)[1]), R.p(blech(1.05, .13)[0], n, blech(1.05, .13)[1]), .03, FALZBLECH)
        kasten(mf, R, *sorted((a - s * .33, a)), 0, .07, 9.46, 9.53, FALZBLECH)
    for s, a, h in ((1, l, 1.61), (-1, 0, 1.83)):  # an den Schultern liegt der alte Putz frei
        for i, (t0, t1) in enumerate(((0, .2), (.2, .4), (.4, .6), (.6, .8), (.8, 1.))):
            b = .24 + .1 * (i % 2)
            u = [(a + s * t0 * h, 9.47 - t0 * 3.07), (a + s * t1 * h, 9.47 - t1 * 3.07), (a + s * (t1 * h - b), 9.47 - t1 * 3.07), (a + s * max(0, t1 * h - b - .2), 9.47 - t0 * 3.07)]
            blatt(mf, R, u if Polygon(u).exterior.is_ccw else u[::-1], .03, BEIGE)
    # schmaler Absatz im Osten
    S, k = wand(O1, O0)
    geschlossen(m, S, [(0, FUSS), (k - .02, FUSS), (k - .02, 1.39), (0, 1.39)], 0, .33, QUADERFUSS)
    dach(m, [S.p(0, .36, 1.36), S.p(k + .03, .36, 1.36), S.p(k + .03, 0, 1.92), S.p(0, 0, 1.92)], FALZBLECH)


def ecken_aussen(punkte, d):
    """Geschlossenen Umriss um d nach außen (rechts) versetzen"""
    p = [np.array(q, float) for q in punkte]
    e = [np.array((q[1], -q[0])) / np.linalg.norm(q) for q in (p[(i + 1) % len(p)] - p[i] for i in range(len(p)))]
    return [p[i] + d * (e[i - 1] + e[i]) / (1 + e[i - 1] @ e[i]) for i in range(len(p))]


def turmkopf(m, mf):
    """Roter Aufsatz mit runden Ecken, auf jeder Seite zwei Pfeiler, um die vier Bänder laufen"""
    profilzug(m, [NO, NW, SW, SO], [(0, 12.27), (.09, 12.32), (.13, 12.37), (.19, 12.40), (.19, 12.84)], QUADER, True)
    profilzug(m, [NO, NW, SW, SO], [(.19, 12.84), (.22, 12.84), (.22, 12.87), (-.62, 12.96)], KUPFER, True)
    r, ecken = 1.06, ecken_aussen([NO, NW, SW, SO], -.16)
    seiten, runden = [], []
    for i in range(4):  # Tangentenpunkte
        a, b, c = ecken[i - 1], ecken[i], ecken[(i + 1) % 4]
        u, v = (b - a) / np.linalg.norm(b - a), (c - b) / np.linalg.norm(c - b)
        winkel = math.acos(u @ v)
        t = r * math.tan(winkel / 2)
        n = np.array((u[1], -u[0]))
        runden.append((b - u * t, b + v * t, Rundung(b - u * t - n * r, r, math.atan2(n[1], n[0]), winkel)))
    stuecke = []
    for i in range(4):
        p, q = runden[i][1], runden[(i + 1) % 4][0]
        R, l = wand(p, q)
        seiten.append((R, l))
        stuecke.append((np.array(p), R.n[:2], np.array(q), R.n[:2]))
        E = runden[(i + 1) % 4][2]
        for j in range(E.k):
            a, b = j * E.l / E.k, (j + 1) * E.l / E.k
            stuecke.append((E.p(a, 0, 0)[:2], E.richtung(a)[:2], E.p(b, 0, 0)[:2], E.richtung(b)[:2]))
    umlauf(m, stuecke, [(0, 20.62), (.08, 20.62), (.08, 21.27), (.16, 21.29), (.16, 21.54), (.20, 21.57), (.20, 22.02)], QUADER)
    for R, l in seiten:
        turmseite(m, mf, R, l)
    for i, (_, _, E) in enumerate(runden):
        turmecke(m, mf, E)
        zwickel(m, E, ecken_aussen([NO, NW, SW, SO], .04)[i])


def rundfenster(m, R, c, z):
    o = lambda r, n: (ring(c, z, r, 14), n)
    tiefe(m, R, [o(.545, 0), o(.545, .08), o(.365, .08), o(.345, -.14)], QUADER, RITZE)
    blatt(m, R, ring(c, z, .215, 10), -.12, DUNKEL)


def oberfenster(m, R, c, breit=1.06):
    """Fenster unter dem Fries, sein Rahmen hat oben kleine Ohren"""
    b = breit / 2
    form = Polygon([(c - b + .045, 19.58), (c + b - .045, 19.58), (c + b - .045, 20.12), (c + b, 20.12), (c + b, 20.55), (c - b, 20.55), (c - b, 20.12), (c - b + .045, 20.12)])
    u = rechteck(c, .575, 19.76, 20.37)
    aufsatz(m, R, form.difference(Polygon(u)), 0, .06, QUADER)
    tiefe(m, R, [(u, .06), (u, -.24)], QUADER, GLAS)
    return u


def unterfenster(m, mf, R, c):
    """Schießscharte, die sich in zwei Stufen verengt, unten vergittert"""
    u = lambda b, z0, z1: [(c + b * (t - .5), z) for z, reihe in ((z0, (0, .25, .5, .75, 1)), (z1, (1, .75, .5, .25, 0))) for t in reihe]  # so folgt sie der runden Ecke
    tiefe(m, R, [(u(1.29, 13.42, 14.47), 0), (u(1.29, 13.42, 14.47), .035), (u(1.02, 13.42, 14.47), .035), (u(1.02, 13.50, 14.47), -.16), (u(.70, 13.60, 14.42), -.16),
                 (u(.70, 13.62, 14.42), -.34), (u(.40, 13.76, 14.21), -.34), (u(.40, 13.76, 14.21), -.6)], QUADER)
    for i in range(1, 4):
        tafel(mf, R, c - .2 + .1 * i - .01, c - .2 + .1 * i + .01, 13.76, 13.95, -.36, EISEN)


def turmseite(m, mf, R, l):
    """Gerades Stück zwischen zwei runden Ecken"""
    c, p0, p1 = l / 2, .025, 1.04  # Pfeiler von p0 bis p1, gegenüber gespiegelt
    d = c - p1                     # von der Mitte bis an den Pfeiler
    loecher = []
    for q in (-1, 1):
        rundfenster(m, R, c + q * (d - .665), 17.04)
        loecher.append(Point(c + q * (d - .665), 17.04).buffer(.42, 6))
        loecher.append(Polygon(oberfenster(m, R, c + q * (d - .64))).buffer(.05, join_style='mitre'))
        unterfenster(m, mf, R, c + q * (d - .72))
        loecher.append(box(c + q * (d - .72) - .58, 13.45, c + q * (d - .72) + .58, 14.6))
    fuellen(m, R, box(0, 12.85, l, 20.68).difference(shapely.union_all(loecher)), 0, ROT)
    kasten(m, R, c - d - .05, c + d + .05, 0, .07, 12.86, 13.42, QUADER)
    for z0, z1 in BAENDER:
        kasten(m, R, c - d, c + d, 0, .08, z0, z1, QUADER)
    for q in (-1, 1):
        a0, a1 = sorted((c + q * d, c + q * (c - p0)))
        kasten(m, R, a0, a1, 0, .10, 13.3, 20.65, QUADER)
        pfad = lambda g: [R.p(a, n, 0)[:2] for a, n in ((a0 - g, 0), (a0 - g, .10 + g), (a1 + g, .10 + g), (a1 + g, 0))]
        profilzug(m, pfad(0), [(0, 12.86), (.08, 12.86), (.08, 13.27), (.05, 13.35), (0, 13.41)], QUADER)
        for z0, z1 in BAENDER:
            kasten(m, R, a0 - .0625, a1 + .0625, 0, .17, z0, z1, QUADER)
        profilzug(m, pfad(0), [(0, 20.57), (.04, 20.59), (.04, 20.65), (.085, 20.67), (.085, 20.74), (.03, 20.76), (.03, 20.82), (.06, 20.88), (.13, 20.96), (.21, 21.01), (.24, 21.04), (.24, 21.27), (0, 21.28)], QUADER)
    # Konsole in der Mitte des Frieses
    simsstueck(m, R, c - .255, c + .255, [(.08, 20.66), (.20, 20.70), (.25, 20.84), (.36, 20.98), (.40, 21.08), (.40, 21.27), (.08, 21.27)], QUADER)
    simsstueck(m, R, c - .21, c + .21, [(0, 20.31), (.06, 20.32), (.08, 20.43), (.15, 20.54), (.19, 20.56), (.19, 20.68), (0, 20.68)], QUADER)
    for i in range(3):
        a = c + (i - 1) * .14
        m_ = [R.p(a + s, n, z) for s, n, z in ((-.03, .265, 20.84), (.03, .265, 20.84), (.03, .375, 20.98), (-.03, .375, 20.98))]
        mf.flaeche(m_, RITZE)


def turmecke(m, mf, E):
    """Runde Ecke mit denselben Bändern und je einem Fenster"""
    c = E.l / 2
    rundfenster(m, E, c, 17.04)
    u = oberfenster(m, E, c, .96)
    unterfenster(m, mf, E, c)
    fuellen(m, E, box(0, 12.85, E.l, 20.68).difference(shapely.union_all([Point(c, 17.04).buffer(.42, 6), Polygon(u).buffer(.05, join_style='mitre'), box(c - .58, 13.45, c + .58, 14.6)])), 0, ROT)
    for z0, z1 in ((12.86, 13.42), *BAENDER):
        aufsatz(m, E, box(0, z0, E.l, z1), 0, .08, QUADER)
    for z0, z1, b, n in ((20.52, 20.58, .50, .10), (20.58, 20.68, .56, .15)):
        aufsatz(m, E, box(c - b, z0, c + b, z1), 0, n, QUADER)


def zwickel(m, E, ecke):
    """Hohler Zwickel, der von der runden Ecke zur eckigen Platte des Gesimses führt, unten mit einem Zapfen"""
    k, z0, z1 = 5, 21.58, 22.0
    grat = [(0., z0)] + [(math.sin(t) ** .5, z0 + (z1 - z0) * (1 - math.cos(t)) ** .8) for t in (math.pi / 2 * i / k for i in range(1, k + 1))]
    tief = E.p(E.l / 2, .20, 0)[:2]
    grat = [(*(tief + (np.array(ecke) - tief) * g), z) for g, z in grat]
    for s in (-1, 1):
        rand = [E.p(E.l / 2 * (1 + s * i / k), .202, z0 + (z1 - z0) * math.sin(math.pi / 2 * i / k)) for i in range(k + 1)]
        for i in range(k):
            for t in ((grat[i], rand[i + 1], rand[i]), (grat[i], grat[i + 1], rand[i + 1])):
                m.flaeche(t[::-s], QUADER)
    R = Rahmen(tief, (-E.richtung(E.l / 2)[1], E.richtung(E.l / 2)[0]))
    koerper(m, R, [(-.04, 21.40), (.04, 21.40), (.11, 21.59), (-.11, 21.59)], -.05, .10, QUADER)


def turmdach(m, mf):
    pfad = [NO, NW, SW, SO]
    profilzug(m, pfad, [(-.30, 21.99), (.04, 21.99), (.06, 22.02), (.06, 22.06), (.10, 22.09), (.10, 22.17), (.30, 22.18), (.30, 22.42), (.33, 22.44), (.36, 22.51), (.44, 22.57), (.52, 22.58), (.52, 22.87)], QUADER, True)
    profilzug(m, pfad, [(.49, 22.87), (.59, 22.87), (.59, 22.94)], ROTDACH, True)
    traufe = [(*p, 22.93) for p in ecken_aussen(pfad, .58)]
    R = Rahmen(HELM, (NW[0] - NO[0], NW[1] - NO[1]))  # n zeigt nach Norden
    oben = [R.p(a, n, 26.15) for a, n in ((-.95, .95), (.95, .95), (.95, -.95), (-.95, -.95))]
    for i in range(4):
        dach(m, [traufe[i], traufe[(i + 1) % 4], oben[(i + 1) % 4], oben[i]])
        stange(m, traufe[i], oben[i], .10, GRAT)
        a, b = (np.array(traufe[j]) + (np.array(oben[j]) - traufe[j]) * .16 + (0, 0, .03) for j in (i, (i + 1) % 4))
        schneegitter(mf, a + (b - a) * .03, b + (a - b) * .03)
    laterne(m, mf, R)


def schneegitter(mf, a, b, hoch=.24, feld=.55):
    """Niedriges Gitter gegen Dachlawinen"""
    a, b = np.array(a, float), np.array(b, float)
    for h in (.35 * hoch, hoch):
        stange(mf, a + (0, 0, h), b + (0, 0, h), .018, SCHNEEFANG)
    k = max(2, round(np.linalg.norm(b - a) / feld))
    for j in range(k + 1):
        p = a + (b - a) * j / k
        stange(mf, p, p + (0, 0, hoch), .015, SCHNEEFANG)


def laterne(m, mf, R):
    """Offenes Türmchen mit der Glocke, ganz aus grünem Kupfer"""
    ringe = lambda *p: drehkoerper(m, *HELM, [(b * math.sqrt(2), z) for b, z in p], 4, KUPFER, math.atan2(R.u[1], R.u[0]) + math.pi / 4)
    ringe((1.0, 26.05), (.95, 26.24), (.80, 26.28), (.80, 27.03), (.90, 27.09), (.90, 27.22), (0, 27.24))
    ringe((.75, 29.49), (.83, 29.52), (.83, 29.58), (.91, 29.62), (.91, 29.70), (.95, 29.74), (1.04, 29.95), (1.04, 30.0), (.80, 30.43), (.555, 30.98), (.37, 31.29), (.22, 31.65), (.08, 32.25), (.035, 33.24))
    platte(m, [R.p(a, n, 0)[:2] for a, n in ((-.74, -.74), (.74, -.74), (.74, .74), (-.74, .74))][::-1], 29.47, TORDUNKEL, True)
    kugel(m, *HELM, 33.44, .23, KUPFER, 10, 6)
    stange(m, (*HELM, 33.6), (*HELM, 34.20), .03, KUPFER)
    oeffnung = bogenrund(1.02, 27.2, 29.33, 8)
    portal = [(-.75, 27.2), oeffnung[0], *oeffnung[:1:-1], oeffnung[1], (.75, 27.2), (.75, 29.5), (-.75, 29.5)]
    for u, n in ((R.u, R.n), (R.n, -R.u), (-R.u, -R.n), (-R.n, R.u)):
        S = Rahmen(np.array(HELM) + n[:2] * .75, u[:2])
        lochwand(m, S, portal, [], 0, KUPFER)
        lochwand(m, Rahmen(S.p(0, -.24, 0)[:2], -S.u[:2]), [(-a, z) for a, z in portal[::-1]], [], 0, KUPFER)
        for (a, z), (b, y) in zip(oeffnung[1:], oeffnung[2:] + oeffnung[:1]):
            m.flaeche([S.p(a, 0, z), S.p(b, 0, y), S.p(b, -.24, y), S.p(a, -.24, z)], KUPFER)
        for q in (-1, 1):
            kante(m, S, q * .75, -.24, 0, 27.2, 29.5, KUPFER, q > 0)
            kasten(mf, S, *sorted((q * .47, q * .80)), -.05, .06, 28.79, 28.92, KUPFER)
        koerper(mf, S, [(-.07, 29.27), (.07, 29.27), (.11, 29.52), (-.11, 29.52)], 0, .07, KUPFER)
        for p, q in (((-.51, 27.28), (.51, 28.27)), ((-.51, 28.27), (.51, 27.28)), ((-.51, 28.50), (.51, 28.50))):
            stange(mf, S.p(p[0], -.12, p[1]), S.p(q[0], -.12, q[1]), .018, EISEN)
    drehkoerper(m, *HELM, [(.02, 28.52), (.44, 28.45), (.46, 28.43), (.44, 28.51), (.31, 28.73), (.26, 29.08), (.18, 29.20), (.02, 29.26)], 10, GLOCKE)


GLOCKE = '#3B3B36'


# ---------------------------------------------------------------- Stadtmauer und Verbindungsbau
def stadtmauer(m, mf):
    """Westlich vom Tor: große Bogennischen, darüber ein Ziegelabsatz und die zurückgesetzte Brüstung.
    Hinter den Bäumen ist die Stufe im Absatz nicht zu sehen, sie sitzt an einem Pfeiler."""
    R, _ = wand((365.60, -1006.02), (339.2, -1008.33))
    l = 26.5
    teile = ((-.3, 12.61, 6.88, 9.45), (12.61, 21.49, 6.25, 8.0), (21.49, l, 5.60, 8.0))  # von, bis, Absatz, Brüstung
    nischen = [(.1, 3.05)] + [(3.73 + 4.44 * i, 7.49 + 4.44 * i) for i in range(5)]
    w = Front(m, mf, R, ZIEGELALT)
    for i, (a0, a1) in enumerate(nischen):
        z = next(t[2] for t in teile if a0 < t[1])
        c, b = (a0 + a1) / 2, a1 - a0
        form = schieben(c, stich(b, FUSS, z - 1.30, z - .55, 8))
        w.loecher.append(form)
        laibung(m, R, form, 0, form, -.55, ZIEGELALT)
        ziegelbogen(mf, R, c, b, z - 1.30, z - .55, .30, k=8)
        innen = Front(m, mf, R, ZIEGELALT, -.55)
        if i == 0:  # Durchgang zur Freilichtbühne, vergittert
            tuer = schieben(1.95, stich(1.80, FUSS, .8, 1.24, 6))
            innen.loecher.append(tuer)
            laibung(m, innen.R, tuer, 0, tuer, -.7, GANG)
            blatt(m, innen.R, tuer, -.7, '#1F1B1A')
            lattentor(m, mf, innen.R, 1.05, 2.85, FUSS, -.1, -.35)
            tafel(m, innen.R, 1.02, 1.06, FUSS, .8, .02, QUADER)
            ziegelbogen(mf, innen.R, 1.95, 1.80, .8, 1.24, .28, k=6)
        if i == 5:
            for j in range(4):
                innen.loch(rechteck(a0 + .38 + .74 * j, .45, 2.2, 2.9), .4, ZIEGELALT, innen=DUNKEL)
        innen.zonen(form)
    w.zonen([(-.3, FUSS), (l, FUSS), (l, 5.60), (21.49, 5.60), (21.49, 6.25), (12.61, 6.25), (12.61, 6.88), (-.3, 6.88)])
    for i, (a0, a1, z, oben) in enumerate(teile):
        dach(m, [R.p(a0, .14, z - .03), R.p(a1, .14, z - .03), R.p(a1, -1.5, z + .72), R.p(a0, -1.5, z + .72)], MOOSDACH)
        tafel(m, R, a0, a1, z - .10, z - .03, .14, MOOSDACH)
        m.flaeche([R.p(a, n, z - .10) for a, n in ((a0, 0), (a1, 0), (a1, .14), (a0, .14))], MOOSDACH)
        ende = a1 if i < 2 else 25.2
        quader(m, R, a0, ende, -1.95, -1.45, z, oben, ZIEGELALT, deckel=False)
        quader(m, R, a0, ende, -2.02, -1.38, oben, oben + .07, MOOSDACH, boden=True)
        if i < 2:
            y = teile[i + 1][2]
            m.flaeche([R.p(a1, 0, y), R.p(a1, -1.5, y + .7), R.p(a1, -1.5, z + .72), R.p(a1, 0, z + .035)], ZIEGELALT)
    # Westende und Rückseite
    tafel(m, R, 25.2, l, 6.1, 7.52, -1.9, ZIEGELALT)
    E = Rahmen(R.p(l, 0, 0)[:2], -R.n[:2])
    fuellen(m, E, Polygon([(0, FUSS), (6.2, FUSS), (6.2, 5.73), (1.95, 7.49), (1.45, 6.3), (0, 5.64)]), 0, ZIEGELALT)
    H = Rahmen(R.p(l, -6.2, 0)[:2], -R.u[:2])
    tafel(m, H, 0, l + .3, FUSS, 5.75, 0, ZIEGELALT)
    dach(m, [R.p(-.3, -1.9, 7.5), R.p(l, -1.9, 7.5), R.p(l, -6.5, 5.6), R.p(-.3, -6.5, 5.6)], LANGDACH)
    wandlaterne(mf, E, .35, -.2)


LEUCHTE = '#F1EFE8'
HAUSTUER = (.50, 2.20, -2.55, -.42)  # sitzt wie das Gelände im Spiel 0,8 m höher als in Wirklichkeit


def backsteinbau(m, mf):
    """Zwischen Tor und Brunnenmeisterhaus: zwei Pultdächer, Strebepfeiler, tiefe Bögen und das Walmdach vor dem Wasserturm"""
    # rechts neben der Strebe
    w = Front(m, mf, wand((379.24, -1000.41), (373.98, -1000.11))[0], ZIEGELWAND)
    for a0, a1, z0, z1 in ((.45, 1.80, 3.80, 5.17), (2.30, 3.60, 3.83, 5.15)):
        w.fenster(a0, a1, z0, z1, .14, (2, 1), (0, 3), rahmen=.09)
        kasten(mf, w.R, a0 - .04, a1 + .04, 0, .07, z0 - .06, z0, FALZBLECH)
    w.fenster(1.30, 1.95, .13, .90, .16, (1, 1), (2, 2))
    a0, a1, z0, z1 = HAUSTUER
    w.loch(rechteck((a0 + a1) / 2, a1 - a0, FUSS, z1), .22, ZIEGELALT, innen=TORHOLZ)
    T = versetzt(w.R, (a0 + a1) / 2, -.20)
    for z in (z0 + .55, z0 + 1.55):  # Sternmuster
        for h in (.18, .36, .5):
            band(mf, T, [(-h * 1.5, z), (0, z - h), (h * 1.5, z), (0, z + h)], .035, .0, TORDUNKEL, True)
    ziegelbogen(mf, w.R, 1.35, 1.9, z1 - .02, z1 + .24, .22, k=6)
    kugel(mf, *w.R.p(1.2, .12, 0)[:2], z1 + .06, .095, LEUCHTE, 8, 5)
    w.zonen([(0, FUSS), (5.27, FUSS), (5.27, 5.77), (0, 5.95)])
    for n, z in ((.55, z0 + .02), (.95, z0 - .22), (1.35, z0 - .46)):
        quader(m, w.R, .15, 2.75, 0, n, FUSS, z, '#6F6A64')
    # schräge Wand hinter Strebe und Schuppen
    S, l = wand((384.95, -1003.76), (380.05, -1000.80))
    form = Polygon([(-.2, FUSS), (l, FUSS), (l, 6.18), (.80, 7.66), (.80, 8.33), (-.2, 8.49)])
    fuellen(m, S, form, 0, ZIEGELWAND)
    blatt(m, wand((380.05, -1000.80), (379.24, -1000.41))[0], [(0, FUSS), (.9, FUSS), (.9, 5.95), (0, 6.18)], 0, ZIEGELWAND)
    strebe(m)
    schuppen(m, mf, S)
    # Nordwand mit den beiden Bögen
    R, l = wand((393.39, -1003.06), (384.95, -1003.76))
    w = Front(m, mf, R, ZIEGELWAND)
    for a0, a1, zk, z1, tief in ((.06, 3.32, .72, 1.27, .95), (5.06, l, .72, 1.33, 1.3)):
        form = schieben((a0 + a1) / 2, stich(a1 - a0, FUSS, zk, z1, 10))
        w.loecher.append(form)
        laibung(m, w.R, form, 0, form, -tief, ZIEGELALT)
        innen = Front(m, mf, w.R, ZIEGELALT, -tief)
        if a0 < 1:
            innen.loch(rechteck(2.45, 1.36, FUSS, .15), .12, ZIEGELALT, innen=TUERROT)
            innen.loch(rechteck(.62, 1.0, FUSS, -.87), .1, ZIEGELALT, innen=TUERROT)
            innen.loch(rechteck(.62, .34, -.3, .15), .2, ZIEGELALT, innen=DUNKEL)
            tafel(mf, innen.R, 2.43, 2.47, FUSS, .15, -.10, DUNKEL)
        innen.zonen(form)
        ziegelbogen(mf, w.R, (a0 + a1) / 2, a1 - a0, zk, z1, .36)
    for a0, a1, z0, z1, c, spitze in ((.97, 1.83, 3.35, 4.50, 1.63, 5.99), (3.83, 4.72, 3.43, 4.62, 4.34, 6.0), (6.55, 7.53, 3.48, 4.68, 7.27, 6.03)):
        w.fenster(a0, a1, z0, z1, .18, (2, 1), (0, 3))
        kasten(mf, w.R, a0 - .06, a1 + .06, 0, .07, z0 - .07, z0, FALZBLECH)
        ziegelbogen(mf, w.R, c, 2.1, spitze - 1.0, spitze, .36, k=8)
    w.zonen([(-.66, FUSS), (l, FUSS), (l, 8.46), (0, 8.21), (-.66, 8.2)])
    for i in range(11):  # Sparrenköpfe
        a = .3 + .78 * i
        kasten(mf, w.R, a - .05, a + .05, 0, .34, 7.88, 8.04, FENSTERHOLZ)
    ostteil(m, mf)
    daecher(m, mf)


def strebe(m):
    """Strebepfeiler, der sich nach oben zur Spitze verjüngt"""
    fuss = [(378.90, -1000.35), (379.50, -998.72), (380.95, -999.55), (380.95, -1001.35)]
    spitze = np.array((379.90, -1000.62))
    ringe = [[(*(spitze + (np.array(p) - spitze) * t), z) for p in fuss] for t, z in ((1., -4.4), (.70, -1.6), (.42, 1.1), (.20, 2.8), (.03, 3.75))]
    ringe[0] = [(x, y, FUSS) for x, y, z in ringe[0]]
    ringe.insert(1, [(*p, -4.4) for p in fuss])
    for u, o in zip(ringe, ringe[1:]):
        for i in range(3):
            m.flaeche([u[i + 1], u[i], o[i], o[i + 1]], ZIEGELWAND)


def schuppen(m, mf, S):
    """Bretterschuppen mit Ziegeldach an der schrägen Wand"""
    a0, a1, t = 1.7, 4.15, 1.25
    oben, unten = -.62, -1.28
    tafel(m, S, a0, a1, FUSS, unten, t, BRETTER)
    for a, q in ((a0, -1), (a1, 1)):
        m.flaeche([S.p(a, 0, FUSS), S.p(a, t, FUSS), S.p(a, t, unten), S.p(a, 0, oben)][::-q], BRETTER)
        for i in range(1, 6):
            n = t * i / 6
            strich(mf, Rahmen(S.p(a, 0, 0)[:2], S.n[:2] * -q), np.array((-q * n, -4.5)), np.array((-q * n, oben + (unten - oben) * n / t)), .025, .015, TORHOLZ)
    for i in range(1, 12):
        strich(mf, S, (a0 + (a1 - a0) * i / 12, -4.5), (a0 + (a1 - a0) * i / 12, unten), .025, t + .015, TORHOLZ)
    dach(m, [S.p(a0 - .08, t + .2, unten - .02), S.p(a1 + .08, t + .2, unten - .02), S.p(a1 + .08, -.1, oben + .10), S.p(a0 - .08, -.1, oben + .10)])
    dachrinne(mf, [S.p(a0, t + .2, unten - .05), S.p(a1 + .1, t + .2, unten - .05), S.p(a1 + .1, t + .05, unten - .5), S.p(a1 + .1, t + .05, -4.2)], r=.045)


def ostteil(m, mf):
    """Westgiebel mit Ziegelkrone, das Türmchen im Winkel und die Wand zum kleinen Wasserturm"""
    g = Front(m, mf, wand((393.91, -1001.28), (394.17, -1005.70))[0], ZIEGELWAND)
    krone = [(0, 8.09), (4.43, 10.95)]
    g.zonen([(0, FUSS), (4.43, FUSS), krone[1], krone[0]])
    hinten = Rahmen(g.R.p(0, -.42, 0)[:2], -g.R.u[:2])
    blatt(m, hinten, [(-4.43, 7.6), (-.06, 7.6), (-.06, 8.12), (-4.43, 10.95)], 0, ZIEGELWAND)
    p = g.R.p
    for i in range(8):
        (a, z), (b, y) = (tuple(np.array(krone[0]) + np.subtract(krone[1], krone[0]) * t) for t in (i / 8, (i + 1) / 8))
        dach(m, [p(a, .08, z + .02), p(b, .08, y), p(b, -.50, y), p(a, -.50, z + .02)])
    m.flaeche([p(krone[0][0], .08, 8.0), p(krone[1][0], .08, 10.87), p(krone[1][0], .08, 10.97), p(krone[0][0], .08, 8.10)], ROTDACH)
    tafel(m, Rahmen(p(4.43, 0, 0)[:2], g.R.n[:2] * -1), 0, .42, 9.3, 10.95, 0, ZIEGELWAND)
    # Türmchen
    T, l = wand((393.34, -1002.03), (393.40, -1003.10))
    t = Front(m, mf, T, ZIEGELWAND)
    t.fenster(.27, .73, 3.40, 4.08, .12, (1, 1), (2, 2), rahmen=.06)
    t.zonen([(0, FUSS), (l, FUSS), (l, 4.32), (0, 4.32)])
    tafel(m, wand((394.0, -1001.98), (393.34, -1002.03))[0], 0, .67, FUSS, 4.32, 0, ZIEGELWAND)
    dach(m, [T.p(-.1, .10, 4.28), T.p(l, .10, 4.28), T.p(l, -.68, 4.62), T.p(-.1, -.68, 4.62)], FALZBLECH)
    tafel(m, T, -.1, l, 4.22, 4.28, .10, FALZBLECH)
    # Wand zum kleinen Wasserturm, über dem Dach des Brunnenmeisterhauses
    N, l = wand((399.2, -1001.62), (393.91, -1001.28))
    n = Front(m, mf, N, ZIEGELWAND)
    n.fenster(3.20, 3.90, 6.45, 7.62, .12, (2, 1), (0, 3), rahmen=.06)
    n.zonen([(0, .3), (l, .3), (l, 8.10), (0, 8.33)])
    dachrinne(m, [N.p(-.0, .22, 8.33), N.p(l + .1, .22, 8.10)])


def daecher(m, mf):
    """Pultdächer, Walmdach und Gauben des Verbindungsbaus"""
    a = lambda x, y: (x, y, 5.72 + .585 * (-1000.0 - y))   # über der Strebe
    b = lambda x, y: (x, y, 8.22 + .36 * (-1003.05 - y))   # über den Bögen
    dach(m, [a(373.9, -999.90), a(380.55, -999.95), a(384.35, -1003.10), a(384.35, -1006.35), a(374.12, -1007.04)])
    dach(m, [b(384.25, -1003.30), b(389.42, -1002.90), b(389.40, -1006.0), b(384.25, -1006.40)])
    o = Rahmen((384.27, 0), (0, 1))
    blatt(m, Rahmen((384.27, 0), (0, -1)), [(1003.30, a(0, -1003.30)[2] - .1), (1006.4, a(0, -1006.4)[2] - .02), (1006.4, b(0, -1006.4)[2]), (1003.30, b(0, -1003.30)[2])], 0, FALZBLECH)
    kante_ = [a(373.9, -999.90), a(380.55, -999.95), a(384.35, -1003.10)]
    for p, q in zip(kante_, kante_[1:]):  # Traufbrett, von unten zu sehen
        R, l = wand(q[:2], p[:2])
        m.flaeche([R.p(0, 0, q[2] - .14), R.p(l, 0, p[2] - .14), R.p(l, 0, p[2]), R.p(0, 0, q[2])], FALZBLECH)
    dachrinne(m, [np.array(a(376.0, -999.80)) - (0, 0, .06), np.array(a(380.7, -999.88)) - (0, 0, .06), (380.72, -1000.35, 5.1), (380.62, -1000.75, 4.7), (380.62, -1000.75, 2.2)], '#3C4A48')
    tr = [b(384.2, -1003.2), b(389.42, -1002.78), (393.9, -1002.55, 8.08)]
    dachrinne(m, [np.array(p) - (0, 0, .06) for p in tr], '#3C4A48')
    dachrinne(m, [np.array(tr[0]) - (0, 0, .06), (384.88, -1003.60, 7.4), (384.88, -1003.60, -1.0)], '#3C4A48', .055)
    schneegitter(mf, a(376.1, -1000.3), a(380.7, -1000.3))
    schneegitter(mf, b(384.4, -1003.45), b(389.3, -1003.1))
    dach(m, [(374.0, -1007.3, 9.80), (389.4, -1006.2, 9.36), (389.4, -1005.95, 9.30), (374.0, -1006.95, 9.82)], '#CFC8B8')
    # Walmdach, die Nordseite schwingt unten flacher aus
    r0, r1 = (391.3, -1007.85, 13.45), (395.05, -1007.85, 13.5)
    k0, k1, k2 = (390.35, -1005.60, 10.2), (394.17, -1005.70, 10.25), (396.3, -1005.70, 10.25)
    w0, w1, o0, o1 = (389.40, -1002.88, 8.20), (389.50, -1010.85, 7.75), (397.75, -1003.6, 8.9), (397.75, -1010.85, 9.0)
    n0, n1 = (394.0, -1002.65, 8.10), (398.75, -1001.35, 8.33)
    dach(m, [r0, r1, k2, k1, k0])
    dach(m, [k0, k1, n0, w0])
    dach(m, [r0, k0, w0, w1])
    dach(m, [r1, o1, o0])
    dach(m, [r1, o0, k2])
    dach(m, [r0, r1, o1, w1])
    dach(m, [k1, k2, o0, n1])
    dach(m, [k1, n1, (393.8, -1001.05, 8.10)])
    for p, q in ((r0, r1), (r0, k0), (k0, w0), (r0, w1), (r1, k2)):
        stange(m, p, q, .10, GRAT)
    schneegitter(mf, (389.6, -1003.1, 8.36), (393.4, -1002.85, 8.27))
    for x, f in ((377.6, a), (382.0, a), (386.7, b)):
        gaube(m, mf, x, f)
    quader(m, Rahmen((379.7, -1004.9), (-1, 0)), -.3, .3, -.3, .3, 8.3, 9.75, WEISS)
    quader(m, Rahmen((379.7, -1004.9), (-1, 0)), -.36, .36, -.36, .36, 9.75, 9.85, MOOSDACH, boden=True)
    # einfache Rückseite und der lange Flügel dahinter
    R, l = wand((389.35, -1005.96), (374.12, -1007.04))
    blatt(m, Rahmen((374.12, -1007.04), -R.u[:2]), [(-.4, FUSS), (l, FUSS), (l, 9.25), (-.4, 9.76)], 0, ZIEGELALT)
    blatt(m, wand((389.35, -1005.96), (389.55, -1010.83))[0], [(0, FUSS), (4.9, FUSS), (4.9, 7.75), (0, 8.03)], 0, WEISS)
    S, _ = wand((389.55, -1010.83), (398.6, -1010.84))
    blatt(m, S, [(0, FUSS), (8.2, FUSS), (8.2, 8.97), (0, 7.74)], 0, WEISS)
    tafel(m, S, 8.2, 9.05, FUSS, 8.3, 0, WEISS)
    m.flaeche([(397.6, -1010.85, 8.3), (398.55, -1010.85, 8.3), (399.3, -1010.0, 8.3), (401.9, -1004.85, 8.3), (399.2, -1001.6, 8.3), (397.6, -1001.5, 8.3)], ZELTDACH)
    f0, f1, w0, w1, o0, o1 = (394.2, -1010.67, 8.3), (402.06, -1030.17, 8.3), (389.56, -1010.82, 2.9), (398.48, -1031.39, 2.9), (398.56, -1010.84, 3.4), (406.0, -1028.6, 2.9)
    dach(m, [f0, f1, w1, w0])
    dach(m, [f0, f1, o1, o0])
    for p, q in ((w0, w1), (w1, o1), (o1, o0)):
        R, l = wand(p[:2], q[:2])
        blatt(m, R, [(0, FUSS), (l, FUSS), (l, q[2]), (0, p[2])] if p != w1 else [(0, FUSS), (l, FUSS), (l, q[2]), (l * .47, 8.25), (0, p[2])], 0, WEISS)


def gaube(m, mf, x, dachebene):
    """Kleine Schleppgaube mit hellen Wangen"""
    b, vorn, hinten = .48, -1003.85, -1005.6
    z = dachebene(x, vorn)[2]
    R = Rahmen((x, vorn), (-1, 0))
    w = Front(m, mf, R, WEISS)
    w.fenster(-.30, .30, z + .15, z + .72, .06, (1, 1), rahmen=.06)
    w.zonen([(-b, z - .2), (b, z - .2), (b, z + .86), (-b, z + .86)])
    t, zh = vorn - hinten, dachebene(x, hinten)[2] + .12
    for q in (-1, 1):
        m.flaeche([R.p(q * b, 0, z - .1), R.p(q * b, -t, zh - .2), R.p(q * b, -t, zh), R.p(q * b, 0, z + .86)][::q], WEISS)
    dach(m, [R.p(-b - .1, .14, z + .83), R.p(b + .1, .14, z + .83), R.p(b + .1, -t, zh + .02), R.p(-b - .1, -t, zh + .02)])


# ---------------------------------------------------------------- Bauteile der drei Wassertürme
def vieleck(mitte, r, k, w0):
    """Ecken eines regelmäßigen Vielecks gegen den Uhrzeigersinn, w0 = Richtung der ersten in Grad"""
    return [(mitte[0] + r * math.cos(w), mitte[1] + r * math.sin(w)) for w in (math.radians(w0) + 2 * math.pi * i / k for i in range(k))]


def seiten(ecken):
    return [wand(p, q) for p, q in zip(ecken, ecken[1:] + ecken[:1])]


def faltkuppel(m, mf, mitte, k, w0, profil, farbe, naht):
    """Kuppel über einem Vieleck. Jede Seite ist nur in der Höhe gewölbt, profil = [(Abstand der Seitenmitte, z), …] von unten nach oben"""
    q, t = np.gradient(np.array(profil, float), axis=0), math.tan(math.pi / k)
    for R, l in seiten(vieleck(mitte, 1, k, w0)):
        ort = lambda j, s, h=0.: (*(np.array(mitte) + (R.n[:2] + R.u[:2] * t * s) * (profil[j][0] + h)), profil[j][1] + h)
        for j in range(len(profil) - 1):
            r = [(*(R.n[:2] * q[i][1]), -q[i][0]) for i in (j, j, j + 1, j + 1)]
            glatt(m, [ort(j, -1), ort(j, 1), ort(j + 1, 1), ort(j + 1, -1)], r, farbe)
            for s in (-1, -.5, 0, .5):
                stange(mf, ort(j, s, .01), ort(j + 1, s, .01), .03, naht)


def ovalfenster(w, c, z, aussen, innen, farbe, n=.08, tief=.45, k=18):
    """Liegendes Ovalfenster mit Putzring, mit tief=0 blind"""
    a, i = (schieben(c, oval(*u, z, k)) for u in (aussen, innen))
    tiefe(w.m, w.R, [(a, 0), (a, n), (i, n), (i, -tief)], farbe, GLAS if tief else None)
    if tief:
        w.loecher.append(i)
        b, h = innen[0] / 2, innen[1] / 2
        for t in (-.6, -.2, .2, .6):
            y = h * math.sqrt(1 - t * t)
            tafel(w.mf, w.R, c + t * b - .012, c + t * b + .015, z - y, z + y, .015 - tief, STABGLAS)
        for t in (-.33, .33):
            x = b * math.sqrt(1 - t * t)
            tafel(w.mf, w.R, c - x, c + x, z + t * h - .012, z + t * h + .015, .015 - tief, STABGLAS)


def symmetrisch(c, halb):
    """Umriss aus seiner rechten Hälfte [(Abstand von c, z), …] von unten nach oben"""
    return Polygon([(c + x, z) for x, z in halb] + [(c - x, z) for x, z in halb[::-1]])


def quaderrahmen(w, c, b, z0, z1, breit, schmal, sturz, stufen=(), sohle=.32, n=.07, farbe=BOSSEN, lagen=9):
    """Gequaderte Fenstereinfassung. b, breit und schmal sind halbe Breiten: Blöcke abwechselnd schmal und breit,
    darüber ein scheitrechter Sturz, der in Stufen [(halbe Breite, Oberkante), …] ansteigen kann"""
    h = (z1 - z0) / lagen
    u = [(breit, z0 - sohle), (breit, z0)]
    for i in range(lagen):
        u += [(breit if i % 2 else schmal, z0 + (i + j) * h) for j in (0, 1)]
    for x, z in ((breit, sturz), *stufen):
        u += [(x, u[-1][1]), (x, z)]
        kasten(w.mf, w.R, c - x - .03, c + x + .03, 0, n + .05, z, z + .035, FALZBLECH)
    aufsatz(w.m, w.R, symmetrisch(c, u).difference(box(c - b, z0, c + b, z1)), 0, n, farbe)
    keile = [(.75 * b, stufen[0][0], sturz), (.27 * b, stufen[1][0], stufen[0][1])] if stufen else [(t * b, 1.27 * t * b, sturz) for t in (.2, .6, 1.)]
    for q in (-1, 1):
        for i in range(lagen + 1):
            strich(w.mf, w.R, (c + q * b, z0 + i * h), (c + q * schmal, z0 + i * h), .025, n + .015, PUTZFUGE)
        for x, y, z in keile:
            strich(w.mf, w.R, (c + q * x, z1), (c + q * y, z), .025, n + .015, PUTZFUGE)


def ohrenrahmen(w, a0, a1, z0, z1, b=.20, farbe=PUTZSTEIN):
    """Flacher Putzrahmen, der oben und unten Ohren hat"""
    h = (a1 - a0) / 2 + b
    u = [(h - .15, z0 - .09), (h - .15, z0 - .19), (h, z0 - .19), (h, z1 - .14), (h + .07, z1 - .14), (h + .07, z1 + .19)]
    aufsatz(w.m, w.R, symmetrisch((a0 + a1) / 2, u).difference(box(a0, z0, a1, z1)), 0, .03, farbe)


def eckquader(m, mf, R, a, s, z0, z1, h=.61, breit=(1.12, .70), n=.02, farbe=PUTZSTEIN):
    """Aufgeputzte Eckquader, abwechselnd lang und kurz. s = 1: ab a nach rechts, -1: nach links"""
    u, k = [], math.ceil((z1 - z0) / h)
    for i in range(k):
        x, oben, unten = breit[i % 2], z1 - i * h, max(z0, z1 - (i + 1) * h)
        u += [(a + s * x, oben), (a + s * x, unten)]
        strich(mf, R, (a, unten), (a + s * breit[0], unten), .025, n + .015, PUTZFUGE)
    fuellen(m, R, Polygon([(a - s * n, z1), *u, (a - s * n, z0)]), n, farbe)


def bruestung(m, mitte, r, k, w0, z, hoch, eck, mittel, kugel_, farbe=BRUESTUNG, dick=.30):
    """Steinerne Brüstung um eine Plattform: Pfosten an den Ecken und in der Mitte, dazwischen je fünf Baluster, auf den Ecken Kugeln.
    hoch = Oberkante des Sockels, Unter- und Oberkante des Handlaufs, Mitte der Kugeln"""
    ecken = vieleck(mitte, r, k, w0)
    z1, z2, z3, z4 = hoch
    profilzug(m, ecken, [(0, z), (0, z1), (-dick, z1), (-dick, z)], farbe, True)
    profilzug(m, ecken, [(-dick, z2), (.04, z2), (.04, z3), (-dick - .04, z3), (-dick - .04, z2), (-dick, z2)], farbe, True)
    for R, l in seiten(ecken):
        x0, x1 = (l - mittel) / 2, (l + mittel) / 2
        for a0, a1 in ((0, eck), (x0, x1), (l - eck, l)):
            quader(m, R, a0, a1, -dick, 0, z1, z2, farbe, deckel=False)
        for a0, a1 in ((eck, x0), (x1, l - eck)):
            for i in range(5):
                x, y, _ = R.p(a0 + (a1 - a0) * (i + .5) / 5, -dick / 2, 0)
                drehkoerper(m, x, y, [(q, z1 + (z2 - z1) * t) for q, t in ((.065, 0), (.045, .13), (.09, .36), (.045, .66), (.07, 1))], 5, farbe)
    for x, y in vieleck(mitte, r - dick * .5, k, w0):
        drehkoerper(m, x, y, [(.21, z3), (.06, z3 + .12), (.06, z4 - kugel_ + .02)], 6, farbe)
        kugel(m, x, y, z4, kugel_, farbe, 9, 6)


def zeltdach(m, mitte, k, w0, z):
    """Flaches graues Zeltdach hinter der Brüstung, davor eine Rinne. z = Rinne, Traufe, Spitze"""
    platte(m, vieleck(mitte, 4.2, k, w0), z[0], DACHKEHLE)
    for R, l in seiten(vieleck(mitte, 3.75, k, w0)):
        tafel(m, R, 0, l, z[0], z[1], 0, DACHKEHLE)
        m.flaeche([R.p(0, 0, z[1]), R.p(l, 0, z[1]), (*mitte, z[2])], ZELTDACH)


def speier(mf, mitte, r, k, w0, z, rohr, s):
    """Kupferne Wasserspeier an den Ecken, vorn mit Drachenkopf"""
    for i in range(k):
        w = math.radians(w0 + 360 * i / k)
        R = Rahmen((mitte[0] + r * math.cos(w), mitte[1] + r * math.sin(w)), (math.cos(w), math.sin(w)))
        if rohr > .1:
            stange(mf, R.p(-.2, 0, z), R.p(rohr + .1 * s, 0, z), .04, '#5F9C86')
        drache(mf, versetzt(R, rohr), z - .16 * s, s)


# ---------------------------------------------------------------- Kleiner und Großer Wasserturm
KLEIN, KLEINR, KLEINW = (403.21, -1001.29), 4.75, 31.  # Mitte, Eckradius, Richtung der ersten Ecke
GROSS, GROSSR, GROSSW = (403.66, -1010.00), 4.50, 133.


def kleiner_turm(m, mf):
    """Weißer Sechseckturm: jede Seite endet in einem Dreiecksgiebel, die Dächer laufen in die Kupferkuppel"""
    ecken = vieleck(KLEIN, KLEINR, 6, KLEINW)
    profilzug(m, ecken, [(0, 7.02), (.07, 7.05), (.07, 7.11), (.15, 7.13), (.15, 7.20), (0, 7.38)], PUTZSTEIN, True, oben=FALZBLECH)
    profilzug(m, ecken, [(0, 13.50), (.05, 13.53), (.05, 13.66), (.11, 13.70), (.11, 13.85), (0, 13.92)], PUTZSTEIN, True)
    profilzug(m, ecken, [(0, 14.83), (.08, 14.85), (.10, 14.96), (.19, 15.0), (.19, 15.10), (.33, 15.15), (.36, 15.28), (.36, 15.33), (0, 15.36)], PUTZSTEIN, True)
    for k, (R, l) in enumerate(seiten(ecken)):  # nach Nordosten, Nordwesten, Westen, Südwesten, Südosten, Osten
        c, feld = l / 2, [(.78, 7.36), (l - .78, 7.36), (l - .78, 12.95), (.78, 12.95)]
        w = Front(m, mf, R, PUTZSTEIN)
        w.loecher.append(feld)
        laibung(m, R, feld, 0, feld, -.06, PUTZSTEIN)
        if k == 0:
            w.fenster(1.42, 3.35, 5.18, 6.70, .3, (2, 1), (8, 6), DUNKELHOLZ)
        sockel = w.zonen([(0, 2.0), (l, 2.0), (l, 13.55), (0, 13.55)])
        fugen(mf, R, sockel.intersection(box(-1, 2.2, 9, 7.0)), 7.0, .56, 1.25, PUTZFUGE)
        for q in (0, l - .78):
            fugen(mf, R, box(q, 7.4, q + .78, 12.94), 12.95, .53, 99, PUTZFUGE)
        if k in (0, 5):  # Vorlage unter dem Gesims, um die Ecken herum
            for a0, a1 in ((0, .55), (l - .55, l)):
                kasten(m, R, a0, a1, 0, .07, 2.0, 5.8, PUTZSTEIN)
                kasten(mf, R, a0, a1, 0, .13, 5.8, 5.86, FALZBLECH)
        for t in (-1, -.5, .5, 1):
            strich(mf, R, (c + t * .62, 12.95), (c + t * .95, 13.5), .025, .015, PUTZFUGE)
        i = Front(m, mf, R, WEISS, -.06)
        if k != 3:
            i.fenster(c - .52, c + .58, 11.48, 12.50, .2, (2, 1), (4, 3), DUNKELHOLZ)
            ohrenrahmen(i, c - .52, c + .58, 11.48, 12.50, .18)
        if k in (0, 1, 5):
            i.fenster(c - .47, c + .53, 8.32, 9.76, .2, (2, 1), (4, 5), DUNKELHOLZ)
            ohrenrahmen(i, c - .47, c + .53, 8.32, 9.76, .22)
        elif k != 3:  # nur eine kleine Luke
            a = 1.50 if k == 2 else 2.55
            i.fenster(a, a + .32, 8.47, 9.10, .2, (1, 1), holz=DUNKELHOLZ, rahmen=.04)
            ohrenrahmen(i, a, a + .32, 8.47, 9.10, .14)
        i.zonen(feld)
        tafel(m, R, 0, l, 13.9, 14.86, 0, WEISS)
        for a in (.09, c - .23, l - .55):  # Schlitzkonsolen
            kasten(m, R, a, a + .46, 0, .08, 13.86, 14.86, PUTZSTEIN)
            for t in (.13, .23, .33):
                tafel(mf, R, a + t - .018, a + t + .018, 13.98, 14.74, .096, PUTZFUGE)
            kasten(mf, R, a, a + .46, 0, .09, 13.40, 13.48, PUTZSTEIN)
        # Giebel
        steil, giebel = 1.52 / 2.585, Front(m, mf, R, WEISS)
        o, i = ring(c, 15.84, .42, 14), ring(c, 15.84, .29, 14)
        tiefe(m, R, [(o, 0), (o, .05), (i, .05), (i, -.08)], PUTZSTEIN, GLAS)
        giebel.loecher.append(i)
        giebel.zonen([(.05, 15.34), (l - .05, 15.34), (c, 15.34 + (c - .05) * steil)])
        for n, d0, d1 in ((.36, 0, .19), (.20, .19, .40)):
            u = [[(c + q * (1.52 - d) / steil, 15.33) for q in (-1, 1)] + [(c, 16.85 - d)] for d in (d0, d1)]
            aufsatz(m, R, Polygon([u[0][0], u[1][0], u[1][2], u[1][1], u[0][1], u[0][2]]), 0, n, PUTZSTEIN)
        p, q, r = R.p(-.25, .42, 15.36), R.p(c, .42, 16.90), R.p(l + .25, .42, 15.36)
        for a, b in ((p, q), (q, r)):
            dach(m, [a, b, (*KLEIN, 16.90)], KUPFERDACH)
            m.flaeche([a - (0, 0, .07), b - (0, 0, .07), b, a], FALZBLECH)
    kuppel = [(4.0, 15.5), (4.0, 16.05), (3.9, 16.30), (3.75, 16.64), (3.55, 17.02), (3.25, 17.39), (2.8, 17.77), (2.2, 18.10), (1.5, 18.36), (.75, 18.60), (.08, 18.78)]
    faltkuppel(m, mf, KLEIN, 6, KLEINW, kuppel, KUPFERDACH, KUPFERNAHT)
    drehkoerper(m, *KLEIN, [(.30, 18.68), (.12, 18.92), (.085, 19.2), (.085, 19.58)], 8, KUPFERDACH)
    kugel(m, *KLEIN, 19.81, .26, GOLD, 12, 8, 1.28)
    speier(mf, KLEIN, 5.12, 6, KLEINW, 15.25, .05, .6)


def grosser_turm(m, mf):
    """Weißes Achteck mit Brüstung auf einem schiefwinkligen Unterbau. Jede zweite Seite hat nur blinde Fenster"""
    ecken = vieleck(GROSS, GROSSR, 8, GROSSW)
    for k, (R, l) in enumerate(seiten(ecken)):
        c, w, offen = l / 2, Front(m, mf, R, WEISS), k % 2 == 0
        ovalfenster(w, c, 17.89, (1.82, 1.51), (1.42, 1.10), PUTZSTEIN, tief=.45 if offen else 0)
        quaderrahmen(w, c, .66, 11.95, 14.70, 1.22, 1.08, 15.21, ((.565, 15.36), (.29, 15.65)), .42)
        if offen:
            w.fenster(c - .66, c + .66, 11.95, 14.70, .35, (2, 2), (4, 8), DUNKELHOLZ, .08, [13.45], BOSSEN)
        w.zonen([(0, 11.0), (l, 11.0), (l, 19.82), (0, 19.82)])
    profilzug(m, ecken, [(.09, 10.9), (.09, 11.47), (0, 11.53)], PUTZSTEIN, True)
    profilzug(m, ecken, [(0, 19.0), (.04, 19.03), (.05, 19.12), (.10, 19.16), (.10, 19.27), (0, 19.31)], PUTZSTEIN, True)
    profilzug(m, ecken, [(0, 19.78), (.07, 19.80), (.07, 19.95), (.10, 19.97), (.13, 20.30), (.19, 20.42), (.21, 20.44), (.21, 20.68), (-.35, 20.74)], PUTZSTEIN, True)
    bruestung(m, GROSS, 4.44, 8, GROSSW, 20.68, (20.90, 21.62, 21.88, 22.29), .44, .27, .235)
    zeltdach(m, GROSS, 8, GROSSW, (20.78, 20.90, 21.08))
    # Unterbau
    N, W, K, L, S, O = (401.64, -1004.58), (398.39, -1011.00), (400.12, -1014.44), (401.10, -1013.45), (405.54, -1015.69), (409.52, -1007.84)  # im Osten 0,5 m weiter außen als amtlich, sonst schwebte das Achteck
    umriss = [N, W, K, L, S, O]
    profilzug(m, umriss, [(0, 10.38), (.06, 10.41), (.06, 10.62), (.12, 10.68), (.21, 10.80), (.23, 10.98), (0, 11.08)], PUTZSTEIN, True, oben=FALZBLECH)
    for v in vielecke(Polygon(umriss).difference(Polygon(ecken))):
        for t in shapely.constrained_delaunay_triangles(v).geoms:
            m.flaeche([(x, y, 11.06) for x, y in list(orient(t).exterior.coords)[:3]], FALZBLECH)
    fenster = {(N, W): (), (W, K): (), (K, L): (),
               (L, S): ((2.55, 3.75, 7.6, 9.6, 0), (.75, 1.25, 3.4, 4.9, 0), (3.2, 3.7, 3.4, 4.9, 0)),
               (S, O): ((2.41, 2.63, 9.2, 10.1, .13), (5.74, 5.96, 9.2, 10.1, .13), (2.42, 2.95, 3.4, 4.85, .16), (5.75, 6.35, 3.45, 4.9, .16), (5.80, 6.30, -.85, .5, 0), (4.95, 5.45, -5.4, -4.1, 0)),
               (O, N): ((3.30, 4.75, 8.10, 9.78, .22), (2.62, 3.17, 3.60, 4.83, .17), (2.72, 3.25, -1.26, -.11, .17), (2.15, 3.32, -5.0, -3.68, .2))}
    for (p, q), reihe in fenster.items():
        R, l = wand(p, q)
        w = Front(m, mf, R, WEISS)
        for a0, a1, z0, z1, rahmen in reihe:
            breit = a1 - a0 > 1
            w.fenster(a0, a1, z0, z1, .25, (2 if breit else 1, 1), (5, 5) if breit else (3, 4), DUNKELHOLZ, .06)
            if rahmen:
                ohrenrahmen(w, a0, a1, z0, z1, rahmen)
        w.zonen([(0, FUSS), (l, FUSS), (l, 10.45), (0, 10.45)])
        for s, a, e in ((1, 0, p), (-1, l, q)):
            if e in (W, S, O) and l > 4:
                eckquader(m, mf, R, a, s, -8.6 if e != W else 2.6, 10.4)
    R, _ = wand(O, N)
    stange(m, R.p(3.75, .1, 3.7), R.p(3.75, .1, -9), .055, RINNE)
    # weißer Aufbau im Winkel zwischen den Türmen
    R, l = wand((402.15, -1004.30), (400.35, -1005.70))
    w = Front(m, mf, R, WEISS)
    w.fenster(1.05, 1.41, 12.25, 12.67, .15, (1, 1), rahmen=.04, holz=DUNKELHOLZ)
    w.zonen([(0, 7.8), (l, 7.8), (l, 13.05), (0, 13.05)])
    tafel(m, wand((400.35, -1005.70), (401.3, -1006.9))[0], 0, 1.53, 7.8, 13.05, 0, WEISS)
    dach(m, [R.p(-.1, .12, 13.02), R.p(l + .12, .12, 13.02), R.p(l + .12, -1.4, 13.75), R.p(-.1, -1.4, 13.75)], FALZBLECH)
    dach(m, [R.p(l + .12, .12, 13.02), R.p(l + .12, -1.4, 13.02), R.p(l + .12, -1.4, 13.75)], FALZBLECH)


# ---------------------------------------------------------------- Kastenturm
KASTEN, SCHAFTR, KASTENR, KASTENW = (422.70, -954.45), 4.04, 4.48, 9.


def kastenturm(m, mf):
    """Runder heller Schaft, darauf das rote Sechseck mit Brüstung. Im Westen schließt das amtliche Nachbarhaus an."""
    start = math.radians(245.8)
    rund = Rundung(KASTEN, SCHAFTR, start, math.radians(187), 22)
    a = lambda grad: ((math.radians(grad) - start) % (2 * math.pi)) * SCHAFTR
    w = Front(m, mf, rund, PUTZSTEIN)
    for g in (279, 339, 39):
        ovalfenster(w, a(g), 9.86, (1.95, 1.52), (1.32, 1.10), PUTZSTEIN, .07, .35)
    for g, b, z0, z1 in ((279, 1.42, 5.37, 6.77), (279, 1.36, 2.75, 3.87), (339, 1.42, 5.37, 6.77)):
        w.fenster(a(g) - b / 2, a(g) + b / 2, z0, z1, .25, (2, 1), (4, 4), DUNKELHOLZ, .09)
        simsstueck(mf, Rahmen(rund.p(a(g), 0, 0)[:2], np.cross((0, 0, 1), rund.richtung(a(g)))[:2]), -b / 2 - .05, b / 2 + .05, [(-.1, z0 - .08), (.10, z0 - .08), (.10, z0 - .02), (-.1, z0)], FALZBLECH)
    form = w.zonen([(0, FUSS), (rund.l, FUSS), (rund.l, 10.75), (0, 10.75)])
    ringe = shapely.union_all([Polygon(schieben(a(g), oval(1.95, 1.52, 9.86, 18))) for g in (279, 339, 39)])
    fugen(mf, rund, form.intersection(box(-1, -7, 99, 10.2)).difference(ringe.buffer(.02)), 10.17, .53, .93, PUTZFUGE, n=.022)
    # gerade Rückseite am Nachbarhaus, darüber zwei kleine Kupferdächer
    A, B, C, D = (423.95, -950.62), (420.45, -949.27), (417.67, -956.51), (421.06, -958.10)
    for p, q, d, e in ((A, B, -.04, 0), (B, C, 0, 0), (C, D, 0, .15)):
        tafel(m, wand(p, q)[0], d, math.dist(p, q) + e, FUSS, 9.30, 0, PUTZSTEIN)
    hinten = Rundung(KASTEN, SCHAFTR, math.radians(70), math.radians(180), 14)
    fuellen(m, hinten, box(0, 8.0, hinten.l, 10.75), 0, PUTZSTEIN)
    M = ((B[0] + C[0]) / 2, (B[1] + C[1]) / 2)
    for ecke, p, q in ((B, A, M), (C, D, M)):
        r = np.subtract(ecke, KASTEN) / math.dist(ecke, KASTEN)
        oben = (*(np.array(KASTEN) + r * (SCHAFTR - .05)), 10.66)
        for x in (p, q):
            aussen = [np.array((*(np.array(KASTEN) + np.subtract(y, KASTEN) * 1.03), 9.28)) for y in (x, ecke)]
            dach(m, [*aussen, oben], KUPFERDACH)
            R, l = wand(aussen[0][:2], aussen[1][:2])
            for s in (1, -1):
                m.flaeche([R.p(*e) for e in ((0, 0, 9.21), (l, 0, 9.21), (l, 0, 9.28), (0, 0, 9.28))][::s], FALZBLECH)
            for t in (.3, .6):
                stange(mf, aussen[0] + (aussen[1] - aussen[0]) * t + (0, 0, .02), aussen[0] + (np.array(oben) - aussen[0]) * t + (0, 0, .02), .03, KUPFERNAHT)
    ecken = vieleck(KASTEN, KASTENR, 6, KASTENW)
    for i in range(6):  # Kragsteine unter den Ecken, unten rund
        w0 = math.radians(KASTENW + 60 * i)
        ort = lambda r, t: (KASTEN[0] + r * math.cos(w0 + t), KASTEN[1] + r * math.sin(w0 + t))
        reihen = [[(*ort(SCHAFTR, -t), z), (*ort(r, 0), z), (*ort(SCHAFTR, t), z)] for r, t, z in ((SCHAFTR, .02, 9.98), (4.25, .16, 10.18), (KASTENR, .25, 10.42), (KASTENR, .25, 10.73))]
        for u, o in zip(reihen, reihen[1:]):
            for j in (0, 1):
                m.flaeche([u[j], u[j + 1], o[j + 1], o[j]], PUTZSTEIN)
    profilzug(m, ecken, [(-.35, 10.71), (.12, 10.71), (.12, 10.78), (.20, 10.84), (.20, 10.93), (0, 10.99)], PUTZSTEIN, True, oben=FALZBLECH)
    for R, l in seiten(ecken):
        c, w = l / 2, Front(m, mf, R, KASTENROT)
        ovalfenster(w, c, 16.73, (1.89, 1.49), (1.28, 1.09), PUTZSTEIN)
        quaderrahmen(w, c, .725, 12.35, 15.16, 1.245, 1.135, 15.83, sohle=.32, farbe=PUTZSTEIN)
        w.fenster(c - .725, c + .725, 12.35, 15.16, .40, (2, 2), (4, 8), DUNKELHOLZ, .10, [13.97], PUTZSTEIN)
        w.zonen([(0, 10.9), (l, 10.9), (l, 18.42), (0, 18.42)])
    profilzug(m, ecken, [(0, 17.53), (.05, 17.55), (.05, 17.69), (.09, 17.71), (.09, 17.81), (.15, 17.83), (.15, 17.94), (0, 17.98)], PUTZSTEIN, True)
    profilzug(m, ecken, [(0, 18.36), (.04, 18.38), (.05, 18.46), (.13, 18.60), (.22, 18.71), (.27, 18.74), (.27, 18.92), (-.35, 18.97)], PUTZSTEIN, True)
    bruestung(m, KASTEN, 4.40, 6, KASTENW, 18.93, (19.21, 20.10, 20.32, 20.72), .46, .48, .21)
    zeltdach(m, KASTEN, 6, KASTENW, (19.17, 19.62, 20.03))
    speier(mf, KASTEN, 4.72, 6, KASTENW, 18.86, .25, .55)


# ---------------------------------------------------------------- Brunnenmeisterhaus
OCKER, OCKERHELL, OCKERTIEF, HAUSHOLZ = '#DCC08C', '#E4CB9C', '#B99B66', '#74482A'
ZIEGELROT, MANSARDROT, ZIEGELRAND, TUERBRAUN, TUERBLATT = '#B5482C', '#A84028', '#7C3226', '#40302A', '#6B3828'
FALLROHR, BRUNNENSTEIN, DELPHIN, PFLASTER, SCHILD, BOHLEN = '#4A3830', '#9C9A8E', '#5A6063', '#C0BBB4', '#4A3328', '#7D6C5B'
HOFSUED, HOFECKE, HOFNORD = (405.86, -1006.29), (411.46, -996.03), (404.08, -991.55)  # Ecken der Hofseite


def ebene(a, b, c):
    """Höhe über dem Grundriss auf der Ebene durch drei Punkte"""
    f = np.linalg.solve([(x, y, 1.) for x, y, _ in (a, b, c)], [z for _, _, z in (a, b, c)])
    return lambda x, y: (x, y, f @ (x, y, 1.))


HOFDACH = ebene((*HOFECKE, .64), (*HOFNORD, 6.23), (401.78, -995.73, 6.10))
FLUEGELDACH = ebene((399.56, -991.34, 3.2), (405.12, -981.03, 3.2), (408.79, -983.08, 6.06))


def brunnenhaus(m, mf):
    """Straßenseite: Zwerchhaus mit Giebel zwischen zwei steilen Mansarden, das Erdgeschoss ockergelb.
    d ist die Tiefe hinter der Front"""
    R, l = wand((397.84, -992.28), (393.90, -1001.25))
    o = lambda a, d, z: R.p(a, -d, z)
    haupt = lambda a, d: o(a, d, 2.80 + .91 * d)
    w = Front(m, mf, R, WEISS)
    erdgeschoss(w)
    for i, c in enumerate((1.34, 3.12, 4.91, 6.70, 8.48)):
        w.fenster(c - .485, c + .485, -1.33, -.13, .15, (2, 1), (6, 5), HAUSHOLZ, .065, [-.56])
        mitten = 0 < i < 4
        form = box(c - .61, -2.06, c + .61, .28) if mitten else box(c - .61, -1.42, c + .61, -.03)
        aufsatz(m, R, form.difference(box(c - .485, -1.33, c + .485, -.13)), 0, .04, OCKERHELL)
        bank(m, mf, R, c, .74, -1.39, not mitten)
        if mitten:  # Verdachung, unten ein Feld mit rundem Relief
            simsstueck(m, R, c - .69, c + .69, [(0, .24), (.06, .27), (.08, .32), (.16, .37), (.16, .41), (0, .44)], OCKERHELL, FALZBLECH)
            for p, q in (((c - .47, -1.95), (c + .47, -1.95)), ((c + .47, -1.95), (c + .47, -1.65)), ((c + .47, -1.65), (c - .47, -1.65)), ((c - .47, -1.65), (c - .47, -1.95))):
                strich(mf, R, p, q, .025, .055, OCKERTIEF)
            scheibe(mf, R, c, -1.79, .17, .06, OCKERTIEF, 12)
            scheibe(mf, R, c, -1.79, .145, .075, OCKERHELL, 12)
            blatt(mf, R, oval(.13, .19, -1.79, 8), .095, OCKERTIEF, c)
    for c in (3.075, 4.89, 6.685):
        w.fenster(c - .475, c + .475, 1.36, 2.62, .15, (2, 1), (6, 5), HAUSHOLZ, .065, [2.16])
        aufsatz(m, R, box(c - .60, 1.33, c + .60, 2.72).difference(box(c - .475, 1.36, c + .475, 2.62)), 0, .04, OCKERHELL)
        bank(m, mf, R, c, .79, 1.32, True)
    w.fenster(4.54, 5.22, 3.46, 4.32, .15, (2, 1), (4, 4), HAUSHOLZ, .06)
    aufsatz(m, R, box(4.41, 3.42, 5.35, 4.43).difference(box(4.54, 3.46, 5.22, 4.32)), 0, .04, OCKERHELL)
    bank(m, mf, R, 4.88, .52, 3.42, False)
    links, rechts, first = 1.78, 7.97, 4.81
    w.zonen([(-1.53, FUSS), (l, FUSS), (l, .5), (rechts, .5), (rechts, 3.0), (first, 6.05), (links, 3.0), (links, .5), (-.72, .5), (-.72, 2.98), (-1.53, 2.43)], (-2.13, WEISS), (-99, OCKER))
    m.flaeche([o(-.72, .01, 2.3), o(-1.53, .01, 2.3), o(-1.53, .01, 2.43), o(-.72, .01, 2.98)], WEISS)  # steht über dem Dach des Flügels
    # Giebel und Dach des Zwerchhauses
    aufsatz(m, R, Polygon([(1.58, 2.96), (links, 2.78), (first, 5.86), (rechts, 2.76), (8.15, 2.92), (first, 6.18)]), 0, .10, OCKERHELL)
    for a, z in ((1.56, 3.02), (8.17, 2.98)):
        dach(m, [o(a, -.15, z), o(first, -.15, 6.25), o(first, 3.80, 6.26), o(a, .22, z)], ZIEGELROT)
        blatt(m, R, [(a, z - .08), (first, 6.17), (first, 6.25), (a, z)][::1 if a < first else -1], .15, ZIEGELRAND)
        q = links if a < first else rechts
        wange = [(0, 1.10), (.04, 1.25), (.225, 1.9), (.465, 2.73), (.465, 3.03), (0, 3.03)]
        for i in range(1, 5):
            m.flaeche([o(q, *wange[j]) for j in (0, i, i + 1)][::-1 if a < first else 1], WEISS)
    # Mansarden mit aufgebogenem Fuß
    knick = [(-.28, .55), (-.12, .80), (.04, 1.25), (.225, 1.9), (.465, 2.73)]
    for a0, a1 in ((-.80, links), (rechts, l + .05)):
        for (d, z), (e, y) in zip(knick, knick[1:]):
            m.flaeche([o(a0, d, z), o(a1, d, z), o(a1, e, y), o(a0, e, y)], MANSARDROT)
        m.flaeche([o(a0, .45, 2.70), o(a1, .45, 2.70), o(a1, .215, 2.985), o(a0, .215, 2.985)], OCKERHELL)
        simsstueck(m, R, a0, a1, [(0, .16), (.05, .18), (.05, .28), (.18, .40), (.18, .48), (.26, .50), (.28, .55)], OCKERHELL)
        dachrinne(m, [R.p(a0, .33, .53), R.p(a1, .33, .53)], FALLROHR, .065)
    for a, s in ((-.80, -1), (links, 1), (rechts, -1), (l + .05, 1)):
        m.flaeche([o(a, *e) for e in ((0, .5), (0, 1.13), (-.12, .80), (-.28, .55))][::s], MANSARDROT)
    wange = wange[:4] + [(.465, 3.0), (0, 2.96)]  # links steht die Front vor der Mansarde
    for i in range(1, 5):
        for s in (1, -1):
            m.flaeche([o(-.72, *wange[j]) for j in (0, i, i + 1)][::s], WEISS)
    for a, unten in ((-.05, -6.), (9.70, -5.)):
        dachrinne(m, [R.p(a, .30, .48), R.p(a, .08, .10), R.p(a, .08, unten)], FALLROHR, .05)
    # Hauptdach, der First liegt hinter dem Giebel
    kleinturm = vieleck(KLEIN, KLEINR, 6, KLEINW)
    first0, first1, fern, nord = haupt(-.80, 4.1), haupt(5.35, 4.1), (401.78, -995.73, 6.10), (*HOFNORD, 6.23)
    dach(m, [haupt(-.80, .2), o(1.56, .22, 3.02), haupt(first, 3.80), first1, first0], ZIEGELROT)
    dach(m, [o(8.17, .22, 2.98), haupt(9.86, .2), haupt(8.05, 4.98), haupt(5.6, 4.0), haupt(first, 3.80)], ZIEGELROT)
    dach(m, [first0, nord, fern], ZIEGELROT)
    dach(m, [first0, fern, first1], ZIEGELROT)
    dach(m, [first1, fern, HOFDACH(*kleinturm[1])], ZIEGELROT)
    dachrinne(m, [o(-.80, 4.1, 6.52), o(4.9, 4.1, 6.52)], GRAT, .09)
    dachrinne(m, [o(first, -.15, 6.24), o(first, 3.8, 6.24)], GRAT, .08)
    # Nordgiebel über dem Dach des Flügels
    N = Rahmen(o(-.72, 0, 0)[:2], R.n[:2])
    fuellen(m, N, Polygon([(-4.1, .5), (.26, .5), (.28, .55), (.12, .80), (-.04, 1.25), (-.225, 1.9), (-.465, 2.73), (-.24, 2.99), (-4.1, 6.50)]), 0, WEISS)
    D, k = wand(HOFNORD, o(-.72, 4.1, 0)[:2])
    blatt(m, D, [(0, 5.), (k, 4.5), (k, 6.50), (0, 6.21)], 0, WEISS)
    # Schornstein und Schleppgaube
    quader(m, R, 1.84, 2.48, -3.0, -2.4, 4.5, 8.1, WEISS)
    for a in (2.0, 2.32):
        tafel(mf, R, a - .09, a + .09, 7.48, 7.80, -2.385, DUNKEL)
    for n in (-2.33, -3.07):
        dach(m, [R.p(1.78, n, 8.08), R.p(2.54, n, 8.08), R.p(2.54, -2.7, 8.42), R.p(1.78, -2.7, 8.42)], ZIEGELROT)
    for a, s in ((1.84, 1), (2.48, -1)):
        m.flaeche([R.p(a, -3.0, 8.1), R.p(a, -2.4, 8.1), R.p(a, -2.7, 8.38)][::s], WEISS)
    G = Front(m, mf, versetzt(R, 1.065, -1.5), WEISS)
    G.fenster(-.25, .25, 4.24, 4.54, .08, (2, 1), rahmen=.045, holz=HAUSHOLZ)
    G.zonen([(-.485, 4.1), (.485, 4.1), (.485, 4.70), (-.485, 4.70)])
    for s in (-1, 1):
        m.flaeche([G.R.p(s * .485, 0, 4.1), G.R.p(s * .485, -1.5, 5.5), G.R.p(s * .485, 0, 4.70)][::s], WEISS)
    dach(m, [G.R.p(-.6, .14, 4.66), G.R.p(.6, .14, 4.66), G.R.p(.6, -1.6, 5.60), G.R.p(-.6, -1.6, 5.60)], ZIEGELROT)


def bank(m, mf, R, c, b, z, konsolen):
    """Fensterbank mit dunklem Blech, z = Oberkante"""
    simsstueck(m, R, c - b + .05, c + b - .05, [(0, z - .17), (.05, z - .16), (.13, z - .07), (.13, z - .04), (0, z - .03)], OCKERHELL)
    kasten(mf, R, c - b, c + b, 0, .16, z - .05, z, FALZBLECH)
    for s in (-1, 1) if konsolen else ():
        kasten(mf, R, c + s * (b - .22) - .07, c + s * (b - .22) + .07, 0, .07, z - .30, z - .16, OCKERHELL)


def erdgeschoss(w):
    """Tür unter einem flachen Bogen, links und rechts ein Brunnen in einer weißen Nische"""
    m, mf, R, c = w.m, w.mf, w.R, 4.99
    simsstueck(m, R, -1.53, 9.80, [(0, -2.53), (.05, -2.52), (.05, -2.31), (.10, -2.27), (.10, -2.15), (.13, -2.13), (.13, -2.07), (0, -2.04)], OCKER, FALZBLECH)
    for i in range(36):
        a = -1.22 + .306 * i
        blatt(mf, R, [(a - .07, -2.41), (a, -2.47), (a + .07, -2.41), (a, -2.35)], .065, OCKERTIEF)
    tuer = schieben(c, stich(1.36, FUSS, -3.08, -2.82, 8))
    w.loch(tuer, .12, TUERBRAUN, innen=TUERBRAUN)
    tafel(m, R, 4.52, 5.46, FUSS, -3.42, -.105, TUERBLATT)
    blatt(m, R, schieben(c, stich(1.0, -3.32, -3.14, -2.97, 6)), -.105, '#1F1B1A')
    for z0, z1 in ((-5.05, -4.45), (-4.35, -4.05), (-3.98, -3.52)):
        for p, q in (((4.66, z0), (5.32, z0)), ((5.32, z0), (5.32, z1)), ((5.32, z1), (4.66, z1)), ((4.66, z1), (4.66, z0))):
            strich(mf, R, p, q, .03, -.09, TUERBRAUN)
    for i in range(7):
        strich(mf, R, (4.60 + .13 * i, -3.31), (4.64 + .115 * i, -3.05), .018, -.09, STABGLAS)
    kasten(m, R, 4.20, 5.78, 0, .14, FUSS, -5.22, BRUNNENSTEIN)
    x, y, _ = R.p(4.95, .16, 0)
    kugel(mf, x, y, -2.80, .115, LEUCHTE, 8, 5)
    stange(mf, (x, y, -2.72), R.p(4.95, 0, -2.58), .015, EISEN)
    blatt(mf, R, [(3.38, -2.69), (3.40, -3.0), (3.48, -3.12), (3.56, -3.16), (3.64, -3.12), (3.72, -3.0), (3.74, -2.69)], .03, SCHILD)
    w.fenster(1.86, 2.80, -4.39, -3.38, .15, (2, 1), (6, 4), HAUSHOLZ, .065, [-3.76])
    w.fenster(7.12, 7.55, -4.05, -3.38, .12, (1, 1), (2, 2), HAUSHOLZ, .05)
    w.fenster(-.68, -.36, -4.30, -3.55, .12, (1, 1), (2, 2), HAUSHOLZ, .05)
    for a0, a1, z in ((1.80, 2.86, -4.39), (7.07, 7.60, -4.05), (-.73, -.31, -4.30)):
        kasten(mf, R, a0, a1, 0, .06, z - .05, z, FALZBLECH)
    for a in (3.08, 6.90):
        w.loch(schieben(a, bogenrund(.30, -4.46, -3.74, 6)), .12, WEISS, innen=WEISS)
        kasten(m, R, a - .20, a + .20, 0, .30, FUSS, -4.52, BRUNNENSTEIN, unten=False)
        kasten(m, R, a - .24, a + .24, 0, .36, -4.52, -4.45, BRUNNENSTEIN)
        # Delphin, der auf dem Kopf steht
        lochwand(mf, R, schieben(a, [(-.17, -4.45), (.17, -4.45), (.12, -4.36), (.06, -4.30), (.07, -4.10), (.03, -3.98), (.10, -3.86), (0, -3.83), (-.10, -3.86), (-.03, -3.98), (-.02, -4.12), (-.07, -4.28), (-.12, -4.36)]), [], .10, DELPHIN)
    N, k = wand((399.56, -991.34), R.p(-1.53, 0, 0)[:2])
    Front(m, mf, N, WEISS).zonen([(0, FUSS), (k, FUSS), (k, 2.36), (0, 3.12)], (-2.13, WEISS), (-99, OCKER))
    steg(m, mf, R)


def steg(m, mf, R):
    """Bohlensteg zur Haustür mit eisernem Geländer, das am Bach weiterläuft"""
    z = lambda n: -5.22 - .14 * n
    m.flaeche([R.p(a, n, z(n)) for a, n in ((3.95, 3.3), (5.95, 3.3), (5.95, 0), (3.95, 0))], BOHLEN)
    for a, s in ((3.95, 1), (5.95, -1)):
        m.flaeche([R.p(a, 0, z(0)), R.p(a, 0, -6.2), R.p(a, 3.3, -6.2), R.p(a, 3.3, z(3.3))][::s], BOHLEN)
    for i in range(1, 22):
        mf.flaeche([R.p(a, .15 * i + d, z(.15 * i) + .015) for a, d in ((3.95, .012), (5.95, .012), (5.95, -.012), (3.95, -.012))], TORHOLZ)
    for zug, pfosten in (([(-1.7, 2.2), (0, 2.2), (1.8, 2.2), (3.5, 2.2), (3.85, 1.95), (4.02, 1.4), (4.05, .35)], (0, 1, 2, 3, 5)), ([(5.85, .35), (5.88, 1.4), (6.05, 1.95), (6.4, 2.2), (7.2, 2.2)], (1, 3))):
        for h in (.12, .62, 1.10):
            for (a, n), (b, k) in zip(zug, zug[1:]):
                stange(m, R.p(a, n, z(min(n, 2.4)) + h), R.p(b, k, z(min(k, 2.4)) + h), .024, EISENGRAU)
        for i in pfosten:
            x, y, _ = R.p(*zug[i], 0)
            stange(m, (x, y, -6.2), (x, y, z(2.2) + 1.22), .042, EISENGRAU)
            kugel(mf, x, y, z(2.2) + 1.26, .065, EISENGRAU, 6, 4)
        for (a, n), (b, k) in zip(zug, zug[1:]):
            t = math.dist((a, n), (b, k))
            for i in range(round(t / .16)) if min(n, k) < 2.2 or a > 5 else ():
                f = (i + .5) / round(t / .16)
                p, q = a + (b - a) * f, n + (k - n) * f
                stange(mf, R.p(p, q, z(min(q, 2.4)) + .12), R.p(p, q, z(min(q, 2.4)) + 1.10), .009, EISENGRAU)


EISENGRAU = '#5B6066'


def rampe(m, mf):
    """Auffahrt zu den Bögen mit gemauerter Brüstung. Das ferne Gelände des Spiels fällt hier bis zu 1,7 m zu tief ab, darum gehört das Pflaster dazu."""
    P, Q = (387.35, -994.85), (394.69, -999.45)
    R, l = Rahmen(P, np.subtract(Q, P)), math.dist(P, Q)
    oben = lambda t: -3.80 + 1.30 * t / l
    for n, s in ((-.25, 1), (.25, -1)):
        m.flaeche([R.p(0, n, FUSS), R.p(0, n, oben(0)), R.p(l, n, oben(l)), R.p(l, n, FUSS)][::s], ZIEGELALT)
        m.flaeche([R.p(-.1, n * 1.16, oben(-.1)), R.p(-.1, n * 1.16, oben(-.1) + .13), R.p(l, n * 1.16, oben(l) + .13), R.p(l, n * 1.16, oben(l))][::s], ROLLSCHICHT)
        m.flaeche([R.p(-.1, n, oben(-.1)), R.p(-.1, n * 1.16, oben(-.1)), R.p(l, n * 1.16, oben(l)), R.p(l, n, oben(l))][::s], ROLLSCHICHT)
    m.flaeche([R.p(-.1, .29, oben(-.1) + .13), R.p(l, .29, oben(l) + .13), R.p(l, -.29, oben(l) + .13), R.p(-.1, -.29, oben(-.1) + .13)], ROLLSCHICHT)
    for i in range(1, 34):
        t = l * i / 34
        mf.flaeche([R.p(t + d, n, oben(t) + .14) for d, n in ((-.012, .29), (.012, .29), (.012, -.29), (-.012, -.29))], ZIEGELFUGE)
    quader(m, R, -.45, .10, -.28, .28, FUSS, -3.68, ZIEGELALT)
    haus, ecke, west, mitte = (394.52, -999.75, -3.06), (393.92, -1001.25, -2.99), (389.0, -998.4, -3.9), (389.0, -1001.3, -3.35)
    for v in ([(387.0, -995.4, -5.0), haus, west], [west, haus, ecke], [west, ecke, mitte], [mitte, ecke, (393.4, -1003.2, -2.95)], [mitte, (393.4, -1003.2, -2.95), (388.4, -1003.6, -3.2)]):
        pflaster(m, mf, v)


def pflaster(m, mf, ecken, reihe=.45, stein=.7):
    """Dreieck aus Steinplatten in versetzten Reihen, damit es zum gemalten Boden passt"""
    e = list(orient(Polygon([p[:2] for p in ecken])).exterior.coords)[:3]
    auf, form = ebene(*ecken), Polygon(e)
    m.flaeche([auf(*p) for p in e], PFLASTER)
    x0, y0, x1, y1 = form.bounds
    for i in range(math.floor(y0 / reihe), math.ceil(y1 / reihe)):
        zuege = [LineString([(x0, i * reihe), (x1, i * reihe)])]
        zuege += [LineString([(q, i * reihe), (q, (i + 1) * reihe)]) for q in ((j + .5 * (i % 2)) * stein for j in range(math.floor(x0 / stein), math.ceil(x1 / stein) + 1))]
        for z in zuege:
            for l in linien(z.intersection(form)):
                q = np.subtract(l[-1], l[0])
                if np.linalg.norm(q) > .05:
                    s = np.array((-q[1], q[0])) / np.linalg.norm(q) * .02
                    mf.flaeche([np.add(auf(*p), (0, 0, .015)) for p in (l[0] - s, l[-1] - s, l[-1] + s, l[0] + s)], PFLASTERFUGE)


PFLASTERFUGE = '#A6A29D'


# ---------------------------------------------------------------- Hofseite
def hof(m, mf):
    """Weißes Haus unter einem Pultdach, der Anbau vor dem kleinen Turm mit seinem Strebepfeiler und der cremefarbene Flügel"""
    S, l = wand(HOFSUED, HOFECKE)
    w = Front(m, mf, S, WEISS)
    holz = dict(tief=.18, teilung=(2, 1), scheiben=(4, 4), rahmen=.075)
    for a0, a1, z0, z1, farbe in ((1.82, 2.90, 2.19, 3.35, DUNKELHOLZ), (4.70, 5.76, 2.19, 3.35, DUNKELHOLZ), (1.85, 2.95, -1.41, -.03, HAUSHOLZ), (4.70, 5.80, -1.41, -.03, HAUSHOLZ),
                                  (1.85, 2.95, -4.11, -2.89, HAUSHOLZ), (4.70, 5.80, -4.11, -2.89, HAUSHOLZ), (1.47, 2.76, -6.82, -5.53, HAUSHOLZ)):
        w.fenster(a0, a1, z0, z1, holz=farbe, **holz)
        fuellen(m, S, box(a0 - .2, z0 - .2, a1 + .2, z1 + .2).difference(box(a0, z0, a1, z1)), .02, PUTZSTEIN)
    w.loch(rechteck(4.84, 1.68, FUSS, -6.16), .3, innen=TUERROT)
    for a0, a1 in ((7.63, 8.69), (9.70, 10.81)):
        w.fenster(a0, a1, -1.35, .03, holz=HAUSHOLZ, **holz)
    w.zonen([(0, FUSS), (l, FUSS), (l, .62), (7.9, .58), (7.9, 4.52), (0, 4.52)])
    aufsatz(m, S, Polygon([(7.4, FUSS), (l + .1, FUSS), (l + .1, -6.25), (11.2, -6.25), (7.4, -8.0)]), 0, .22, '#B58270')  # Mauer der Außentreppe
    dachrinne(m, [S.p(.25, .36, 4.50), S.p(.25, .08, 4.2), S.p(.25, .08, -8.6)], FALLROHR, .05)
    dachrinne(m, [S.p(7.3, .38, .36), S.p(l + .15, .38, .36)], FALLROHR)
    dachrinne(m, [S.p(l - .4, .36, .34), S.p(l - .4, .08, .05), S.p(l - .4, .08, -7.6)], FALLROHR, .05)
    dachrinne(m, [S.p(-.1, .38, 4.50), S.p(8.1, .38, 4.50)], FALLROHR)
    # Dach des Anbaus, im Norden abgewalmt, daneben ein Blechstreifen vor dem Turm
    A = Rahmen(S.p(7.9, 0, 0)[:2], -S.n[:2])
    spitze, ecke = S.p(5.99, -1.64, 5.62), S.p(8.05, .35, 4.50)
    dach(m, [S.p(-.1, .35, 4.50), ecke, spitze, S.p(-1.0, -1.64, 5.62)], ZIEGELROT)
    walm = ebene(ecke, A.p(2.4, .15, 4.47), spitze)
    dach(m, [ecke, walm(*A.p(2.4, .15, 0)[:2]), walm(*A.p(2.4, -.7, 0)[:2]), spitze], ZIEGELROT)
    stange(m, ecke, spitze, .07, GRAT)
    dach(m, [A.p(2.4, .10, 4.47), A.p(6.4, .10, 4.47), A.p(6.4, -.75, 4.80), A.p(2.4, -.75, 4.80)], FALZBLECH)
    blatt(m, A, [(0, .1), (6.4, 4.2), (6.4, 4.48), (0, 4.52)], 0, WEISS)
    m.flaeche([A.p(6.4, 0, 3.9), A.p(6.4, -.75, 3.9), A.p(6.4, -.75, 4.80), A.p(6.4, 0, 4.47)], WEISS)
    dachrinne(m, [A.p(-.1, .1, 4.36), A.p(-.1, .1, .75)], FALLROHR, .05)
    # Strebepfeiler, die Seite nach Norden ist verputzt
    stufen = [(FUSS, 2.10, 1.65), (-6.6, 2.10, 1.65), (-4.8, 1.74, 1.34), (-2.87, 1.40, 1.06), (-1.5, 1.18, .77), (.5, .83, .38), (2.5, .42, .10)]
    for (z, a, b), (y, c, d) in zip(stufen, stufen[1:]):
        m.flaeche([S.p(6.3, a, z), S.p(7.35, b, z), S.p(7.35, d, y), S.p(6.3, c, y)], ZIEGELALT)
        m.flaeche([S.p(6.3, 0, z), S.p(6.3, a, z), S.p(6.3, c, y), S.p(6.3, 0, y)], ZIEGELALT)
        m.flaeche([S.p(7.35, b, z), S.p(7.35, 0, z), S.p(7.35, 0, y), S.p(7.35, d, y)], BEIGE)
    kappe = [S.p(6.4, 0, 2.5), S.p(6.4, .40, 2.5), S.p(7.3, .12, 2.5), S.p(7.3, 0, 2.5)]
    for p, q in zip(kappe, kappe[1:]):
        m.flaeche([p, q, S.p(6.85, .02, 3.95)], BEIGE)
    hoffront(m, mf)
    fluegel(m, mf)


def hoffront(m, mf):
    N, l = wand(HOFECKE, HOFNORD)
    w = Front(m, mf, N, WEISS)
    for a0, a1, z0, z1 in ((1.03, 2.13, -4.45, -3.16), (2.69, 3.79, -4.45, -3.16), (5.85, 6.78, -4.60, -3.49), (1.05, 2.12, -1.41, -.13), (2.69, 3.77, -1.41, -.13), (5.86, 6.87, -1.41, -.13),
                           (7.68, 8.23, -1.41, -.43), (3.43, 3.88, 1.73, 2.43), (5.69, 6.47, 1.59, 2.73), (7.10, 7.88, 1.62, 2.72), (6.86, 7.39, 3.77, 4.37)):
        gross = a1 - a0 > .7
        w.fenster(a0, a1, z0, z1, .16, (2 if gross else 1, 1), (4, 4) if gross else (2, 3), HAUSHOLZ, .07)
        kasten(mf, N, a0 - .05, a1 + .05, 0, .07, z0 - .05, z0, FALZBLECH)
    for c in (2.12, 5.50):  # Kellerluken
        w.loch(schieben(c, stich(1.02, FUSS, -6.12, -5.90, 6)), .3, innen=DUNKEL)
    tuer = schieben(7.875, stich(1.01, FUSS, -3.50, -3.30, 6))
    w.loch(tuer, .2, innen=TUERBLATT)
    for z in (-5.2, -4.4, -3.6):
        strich(mf, N, (7.42, z), (8.33, z), .04, -.185, TUERBRAUN)
    strich(mf, N, (7.875, -5.5), (7.875, -3.3), .03, -.18, TUERBRAUN)
    for i in range(3):
        quader(m, N, 7.2 - .1 * i, 8.55 + .05 * i, 0, .40 + .32 * i, FUSS, -5.5 - .25 * i, '#93796B')
    w.zonen([(0, FUSS), (l, FUSS), (l, 6.20), (0, .60)])
    s = .648  # Neigung des Ortgangs, darunter ein Putzstreifen
    aufsatz(m, N, Polygon([(0, .12), (l, .12 + s * l), (l, .52 + s * l), (0, .52)]), 0, .07, '#E9E5DA')
    blatt(m, N, [(-.32, .30), (l, .50 + s * l), (l, .66 + s * l), (-.32, .46)], .20, ZIEGELRAND)
    wandlaterne(mf, N, 5.42, -2.84)
    n, e = N.n[:2] * .20, N.u[:2] * .32
    sued = np.array(wand(HOFSUED, HOFECKE)[0].p(7.3, 0, 0)[:2])
    dach(m, [HOFDACH(*(HOFECKE + n - e)), HOFDACH(*(HOFNORD + n)), HOFDACH(401.78, -995.73), HOFDACH(*vieleck(KLEIN, KLEINR, 6, KLEINW)[1]), HOFDACH(*(sued - e))], ZIEGELROT)


def fluegel(m, mf):
    """Flügel zum Spital: Pultdach, im Hof ein Spalier mit Reben"""
    ost, nordost, nordwest, west = HOFNORD, (408.79, -983.08), (405.12, -981.03), (399.56, -991.34)
    O, l = wand(ost, nordost)
    w = Front(m, mf, O, CREME)
    for a0, a1, z0, z1 in ((5.23, 6.03, 3.02, 3.74), (6.43, 7.14, -2.60, -1.43)):
        w.fenster(a0, a1, z0, z1, .15, (2, 1), (4, 3), TUERROT, .07)
        kasten(mf, O, a0 - .05, a1 + .05, 0, .06, z0 - .05, z0, FALZBLECH)
    w.zonen([(0, FUSS), (l, FUSS), (l, 6.04), (0, 5.94)])
    quader(m, O, 4.90, 5.66, 0, .28, FUSS, -.95, CREME, deckel=False)
    dach(m, [O.p(4.84, .36, -.97), O.p(5.72, .36, -.97), O.p(5.72, 0, -.66), O.p(4.84, 0, -.66)], MOOSDACH)
    for a in (.05, .63, 1.35, 2.01, 2.63, 3.29, 3.97, 4.70, 5.82, 7.30, 7.86, 8.48, 9.12, 9.60):
        kasten(mf, O, a - .025, a + .025, 0, .06, -5.9, -.80, SPALIER, unten=False)
    for a0, a1, hoehen in ((0, 4.85, (-1.83, -2.28, -4.42, -5.70)), (7.2, l, (-1.75, -2.27, -4.31, -5.65)), (5.7, 7.2, (-4.31, -5.65))):
        for z in hoehen:
            tafel(mf, O, a0, a1, z - .03, z + .03, .08, SPALIER)
    for zug in ([(5.9, -6.2), (5.8, -4.6), (6.7, -3.6), (7.6, -2.9), (8.1, -1.6), (9.4, -1.75)], [(5.8, -4.6), (5.4, -2.9), (4.1, -2.6), (3.4, -1.9), (2.2, -1.85)], [(8.9, -6.2), (9.3, -4.4), (9.2, -2.9)], [(4.3, -6.2), (4.0, -4.6), (2.9, -3.8), (2.0, -2.4)], [(6.0, -4.8), (7.4, -5.3), (8.7, -4.4)]):
        for p, q in zip(zug, zug[1:]):
            strich(mf, O, p, q, .055, .10, '#54483D')
    W, k = wand(nordwest, west)
    w = Front(m, mf, W, CREME)
    for a in (1.6, 4.6, 8.0):  # auf keinem Foto zu sehen
        for z in (-3.4, .6):
            w.fenster(a, a + .9, z, z + 1.2, .15, (2, 1), (4, 4), HAUSHOLZ, .07)
    w.zonen([(0, FUSS), (k, FUSS), (k, 3.2), (0, 3.2)])
    N, k = wand(nordost, nordwest)
    blatt(m, N, [(0, FUSS), (k, FUSS), (k, 3.2), (0, 6.04)], 0, CREME)
    F = FLUEGELDACH
    aussen, traufe = O.n[:2] * .14, W.n[:2] * .30
    dach(m, [F(*(nordwest + traufe)), F(*(west + traufe)), F(398.91, -992.20), F(402.8, -993.5), F(*(ost + aussen)), F(*(nordost + aussen))], ZIEGELROT)
    R = wand((397.84, -992.28), (393.90, -1001.25))[0]
    dach(m, [F(*R.p(a, n, 0)[:2]) for a, n in ((-1.65, .22), (-.74, .22), (-.74, -1.4), (-1.65, -1.4))], ZIEGELROT)
    p, q = (np.array(F(*(e + aussen))) for e in (ost, nordost))
    m.flaeche([p - (0, 0, .12), q - (0, 0, .12), q, p], ZIEGELRAND)
    dachrinne(m, [np.array(F(*(e + traufe * 1.1))) - (0, 0, .06) for e in (nordwest, west)], FALLROHR)


CREME, SPALIER = '#D9D2BE', '#7F8B96'


# ---------------------------------------------------------------- alles zusammen
def rotes_tor():
    m = Netz()
    f = {k: Netz() for k in ('tor', 'mauer', 'ziegel', 'tuerme', 'kasten', 'haus', 'hof')}
    torturm(m, f)
    stadtmauer(m, f['mauer'])
    backsteinbau(m, f['ziegel'])
    kleiner_turm(m, f['tuerme'])
    grosser_turm(m, f['tuerme'])
    kastenturm(m, f['kasten'])
    brunnenhaus(m, f['haus'])
    rampe(m, f['haus'])
    hof(m, f['hof'])
    for n in (m, *f.values()):
        n.v = [(x, z - FUSS, t) for x, z, t in n.v]
    return {'Rotes_Tor': {'Stein': m}, **{f'Rotes_Tor_{k}_fein': {'Stein': n} for k, n in f.items()}}
