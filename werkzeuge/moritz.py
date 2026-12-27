"""St. Moritz mit der Markthalle („Schranne“) vor der Nordseite und den Läden am Chor.

Grundriss nach dem amtlichen Gebäudemodell, Turm und Haube nach dem amtlichen Oberflächenmodell. Alles Übrige ist in freien Fotos
gemessen, deren Kameras aus Passpunkten gelöst sind. Die Südseite steht im Hof und ist nach der Nordseite ergänzt.

Achskoordinaten: x vom Westgiebel am First entlang nach Osten, y nach Norden, z über dem Rathausplatz. An den Wänden zählt a von
außen gesehen nach rechts: an der Nordwand ist a = -x, an der Westwand a = -y."""
import math
import numpy as np
from kirche import *
from rathaus import Mauer, gitter, kasten, kante, profilzug, rechteck, schieben, simsstueck

FUSS, URSPRUNG, DREHUNG = -1.5, (-35.88, -234.50), math.radians(17.81)
LEISTE = '#6F9284'  # Kupferblech auf den Gesimsen, von unten nur als Kante zu sehen
PUTZ, FUGE, RINNE, BLECH, FENSTERBLECH = '#F2EDE3', '#C3BBAD', '#4A4541', '#8E9496', '#5C6264'
GEWAENDE, BRONZE, KAPPE, LAMELLEN = '#BDB5A6', '#4A433B', '#8C7B6C', '#3F4346'
ROT, RIPPE, ZWICKEL, SCHNEEFANG, GRAT = '#8A2E24', '#9A7769', '#C9A57E', '#97492F', '#B9563A'
BETON, WASCHBETON, HALLENDACH, FALZ, VERWAHRUNG, DECKE, GITTERHOLZ, LADENHOLZ = '#B4AE9F', '#A59D8C', '#A0A38D', '#3C4340', '#655D55', '#9A6040', '#33352F', '#51453B'
NUT, PORTAL, PORTALTUER, ORANGE, LADENROT, LADENGRUEN, PETROL, LADENDACH = '#8F897B', '#ADA18B', '#7B6450', '#C98A3C', '#A84C3E', '#93A08F', '#1F4F52', '#7F8F7E'

FIRST = 30.06
TURM, TURMECK = (46.48, -14.10), (3.07, 3.145)  # Mitte und halbe Breiten
CHOR = [(55.41, -5.05), (65.20, -4.72), (68.14, -1.87), (68.30, 2.40), (65.25, 5.04), (42.10, 5.04)]  # Wandecken, außen liegt rechts
SCHWUNG = [(5.4, 20.75), (5.86, 20.10), (6.32, 19.62)]  # so flacht das Dach des Langhauses zur Traufe hin ab
GAUBEN = {1: (8.45, 17.8, 27.5, 36.25, 46.5), -1: (7.55, 17.65, 27.2, 36.25, 46.6, 56.25)}
PFEILER = [26.76 + 4.645 * (i - 5) for i in range(11)]  # Achsen der Rippen an der Markthalle, gleich verteilt zwischen den amtlichen Eckpfeilern


def nord(y): return Rahmen((0, y), (-1, 0))
def sued(y): return Rahmen((0, y), (1, 0))
def ost(x): return Rahmen((x, 0), (0, 1))
def west(x): return Rahmen((x, 0), (0, -1))


# ---------------------------------------------------------------- Bauteile
class Wand(Mauer):
    def loch(s, umriss, tief=.3, farbe=PUTZ, bank=None, innen=GLAS, glas=None):
        """Öffnung mit Laibung, unten auf Wunsch mit Blech. glas = Umriss der Scheibe, wenn die Öffnung nicht konvex ist"""
        s.loecher.append(umriss)
        p = s.R.p
        for (a, z), (b, y) in zip(umriss, umriss[1:] + umriss[:1]):
            s.m.flaeche([p(a, 0, z), p(b, 0, y), p(b, -tief, y), p(a, -tief, z)], bank if bank and b - a > abs(y - z) else farbe)
        if innen:
            blatt(s.m, s.R, glas or umriss, -tief, innen)

    def trichter(s, aussen, innen, tief, farbe=DUNKEL):
        """Öffnung, die sich nach innen verengt. Beide Umrisse brauchen gleich viele Punkte."""
        s.loecher.append(aussen)
        laibung(s.m, s.R, aussen, 0, innen, -tief, PUTZ)
        blatt(s.m, s.R, innen, -tief, farbe)

    def zu(s, umriss, farbe=PUTZ):
        lochwand(s.m, s.R, umriss, s.loecher, 0, farbe)


def versatz(punkte, d):
    """Linienzug um d nach rechts verschieben, Ecken auf Gehrung"""
    p = [np.array(q, float) for q in punkte]
    e = [np.array((q[1], -q[0])) / np.linalg.norm(q) for q in (b - a for a, b in zip(p, p[1:]))]
    s = [e[0]] + [(a + b) / (1 + a @ b) for a, b in zip(e, e[1:])] + [e[-1]]
    return [tuple(q + n * d) for q, n in zip(p, s)]


def traufe(m, mf, pfad, z):
    """Zahnschnitt, Hohlkehle und Dachrinne entlang der Wand, z = Oberkante der Rinne"""
    profilzug(m, pfad, [(0, z - .64), (.06, z - .61), (.06, z - .56), (.02, z - .55), (.02, z - .36), (.10, z - .35), (.10, z - .30), (.17, z - .20), (.30, z - .11), (.42, z - .09), (0, z)], PUTZ)
    profilzug(m, pfad, [(.40, z - .12), (.54, z - .12), (.54, z + .03), (.36, z + .03)], RINNE)
    for p, q in zip(pfad, pfad[1:]):
        R, l = wand(p, q)
        tafel(m, R, 0, l, z - .55, z - .36, .035, FUGE)
        k = max(1, round(l / .26))
        for i in range(k):
            a = (i + .5) * l / k
            tafel(mf, R, a - .07, a + .07, z - .55, z - .36, .095, PUTZ)


def doppelt(m, punkte, farbe):
    """Dünnes Blech, von beiden Seiten zu sehen"""
    m.flaeche(punkte, farbe)
    m.flaeche(punkte[::-1], farbe)


def schneefang(m, p, q, h=.2):
    """Gitter gegen Dachlawinen"""
    p, q = np.array(p, float), np.array(q, float)
    doppelt(m, [p, q, q + (0, 0, h), p + (0, 0, h)], SCHNEEFANG)


def dreierfenster(w, c, b=5.46, mitte=.77, z=16.10, h=1.73):
    """Querovales Fenster zwischen zwei Pfosten, unten in der Mitte leicht hochgezogen. mitte = halbe Breite des mittleren Lichts"""
    r, tief = b / 2, .45
    innen = mitte + .39
    t = math.acos(innen / r)
    seite = [(r * math.cos(t * (i / 6 - 1)), z + h * math.sin(t * (i / 6 - 1))) for i in range(13)]
    hoch = lambda x: h * math.sqrt(1 - (x / r) ** 2)
    schritte = [mitte * (i / 3 - 1) for i in range(7)]
    licht = [(x, z - hoch(mitte) - .08 + .16 * (1 - (x / mitte) ** 2)) for x in schritte] + [(x, z + hoch(x)) for x in schritte[::-1]]
    for u, glas in ((seite, None), (spiegeln(seite), None), (licht, rechteck(0, 2 * mitte + .1, z - h - .1, z + h + .1))):
        w.loch(schieben(c, u), tief, bank=FENSTERBLECH, glas=schieben(c, glas) if glas else None)
    n, t = .03 - tief, .025
    for x in (-(innen + r) / 2 + .05, 0, (innen + r) / 2 - .05):
        y = hoch(max(abs(x) + t, .1))
        tafel(w.mf, w.R, c + x - t, c + x + t, z - y, z + y, n, EISEN)
    for v in (-h / 2, 0, h / 2):
        x = r * math.sqrt(1 - (v / h) ** 2)
        for x0, x1 in ((-x, -innen), (-mitte, mitte), (innen, x)):
            tafel(w.mf, w.R, c + x0, c + x1, z + v - t, z + v + t, n + .015, EISEN)


CHORLICHT = 4.66, .64, 16.22, 1.54  # die Dreierfenster im Chor sind kleiner


def chorfenster(w, c):
    """Hohes Rundbogenfenster, darüber ein stehendes Oval"""
    hoch, rund = schieben(c, bogenrund(1.78, 6.48, 13.80, 10)), schieben(c, oval(1.78, 2.76, 16.58, 18))
    w.loch(hoch, .33, bank=FENSTERBLECH)
    w.loch(rund, .33)
    n, t = -.30, .028
    for u in (hoch, rund):
        band(w.mf, w.R, u, .16, n, EISEN, True)
    for x in (-.30, .30):
        tafel(w.mf, w.R, c + x - t, c + x + t, 6.5, 13.70, n + .015, EISEN)
        tafel(w.mf, w.R, c + x - t, c + x + t, 15.32, 17.84, n + .015, EISEN)
    for z in (7.47, 8.36, 9.24, 10.11, 10.99, 11.85, 12.71):
        tafel(w.mf, w.R, c - .87, c + .87, z - t, z + t, n + .03, EISEN)
    for z in (15.91, 16.79):
        x = .89 * math.sqrt(1 - ((z - 16.58) / 1.38) ** 2)
        tafel(w.mf, w.R, c - x, c + x, z - t, z + t, n + .03, EISEN)


def fenster(w, x, b, z0, z1, teilung=(2, 2), tief=.25, farbe=FENSTERBLECH, putz=PUTZ):
    """Rechteckiges Fenster mit Rahmen und Sprossen"""
    w.loch(rechteck(x, b, z0, z1), tief, putz, FENSTERBLECH)
    n = .03 - tief
    for x0, x1, y0, y1 in ((x - b / 2, x - b / 2 + .07, z0, z1), (x + b / 2 - .07, x + b / 2, z0, z1), (x - b / 2, x + b / 2, z0, z0 + .07), (x - b / 2, x + b / 2, z1 - .07, z1)):
        tafel(w.mf, w.R, x0, x1, y0, y1, n, farbe)
    for i in range(1, teilung[0]):
        a = x - b / 2 + b * i / teilung[0]
        tafel(w.mf, w.R, a - .04, a + .04, z0, z1, n + .015, farbe)
    for i in range(1, teilung[1]):
        z = z0 + (z1 - z0) * i / teilung[1]
        tafel(w.mf, w.R, x - b / 2, x + b / 2, z - .035, z + .035, n + .015, farbe)


def lamellen(w, c, b, z0, z1, tief):
    """Schallbretter: dunkle Fugen auf der Rückwand"""
    r = b / 2
    for i in range(1, round((z1 - z0) / .24)):
        z = z0 + .24 * i
        x = r if z < z1 - r else math.sqrt(max(r * r - (z - z1 + r) ** 2, .001))
        tafel(w.mf, w.R, c - x, c + x, z - .03, z + .03, .02 - tief, DUNKEL)


# ---------------------------------------------------------------- Langhaus und Chor
def gestalten(mf, R, umriss, n, farben, gross=.25):
    """Bronzerelief: Platte mit dicht gereihten, stark vereinfachten Gewandfiguren. farben = Platte und zwei Töne für die Figuren"""
    relief(mf, R, umriss, n, farben[0])
    feld, zufall = Polygon(umriss).buffer(-.015), np.random.default_rng(round(100 * abs(umriss[0][1])))
    (x0, z0), (x1, z1) = np.min(umriss, 0), np.max(umriss, 0)
    for reihe in np.arange(z0 + .03, z1, gross * .9):
        x = x0
        while x < x1:
            h, z = gross * zufall.uniform(.75, 1.15), reihe + zufall.uniform(-.05, .05)
            b = h * .2
            if zufall.random() < .8 and feld.contains(Polygon([(x - b, z), (x + b, z), (x + .5 * b, z + h), (x - .5 * b, z + h)])):
                i = zufall.integers(2)
                t, v = farben[1 + i], n + .015 + .015 * i
                blatt(mf, R, [(x - b, z), (x + b, z), (x + .8 * b, z + .6 * h), (x + .3 * b, z + .76 * h), (x - .3 * b, z + .76 * h), (x - .8 * b, z + .6 * h)], v, t)
                blatt(mf, R, ring(x, z + .88 * h, .1 * h, 6), v + .005, t)
            x += h * zufall.uniform(.42, .6)


def westfront(m, f):
    mf, w = f['west'], Wand(m, f['west'], west(0))
    b, c, mitte, k = 5.80, .44, -.08, 38  # halbe Breite von Wand und Podest, dessen Mitte und die Tritte je Seite
    tritt = lambda i: 20.93 + 8.72 * i / (k - 1)
    seite = lambda a, e: [(a, tritt(0))] + [(a + (e - a) * i / k, tritt(j)) for i in range(1, k) for j in (i - 1, i)] + [(e, tritt(k - 1))]
    oben = seite(b, mitte + c) + seite(-b, mitte - c)[::-1]
    # Bogenfenster im Steingewände mit Kämpfern und Schlussstein
    u = bogenrund(2.51, 10.23, 17.80, 14)
    w.oeffnung(u, .32, .05, GLAS, GEWAENDE)
    w.bogenring(0, 2.51, 10.23, 17.80, .22, .05, GEWAENDE)
    kasten(m, w.R, -1.55, 1.55, 0, .10, 10.06, 10.23, GEWAENDE)
    for q in (-1, 1):
        kasten(m, w.R, *sorted((q * 1.26, q * 1.60)), 0, .09, 16.60, 16.81, GEWAENDE)
    kasten(m, w.R, -.13, .13, 0, .10, 17.77, 18.16, GEWAENDE)
    for z in (11.33, 12.35, 13.36, 14.38, 15.41, 16.43):
        tafel(mf, w.R, -1.255, 1.255, z - .03, z + .03, -.28, EISEN)
    for q in (-1, 1):
        tafel(mf, w.R, q * .415 - .025, q * .415 + .025, 10.23, 16.43, -.285, EISEN)
        band(mf, w.R, [(q * .5 * math.cos(i * math.pi / 8), 16.63 + .5 * math.sin(i * math.pi / 8)) for i in range(5)], .05, -.285, EISEN)
        for t in (.55, 1.05):
            band(mf, w.R, [(q * .5 * math.cos(t), 16.63 + .5 * math.sin(t)), (q * 1.255 * math.cos(t), 16.63 + 1.255 * math.sin(t))], .05, -.285, EISEN)
    # drei Schlitze im Giebel, Sturz und Bank aus Stein, darüber ein Bogen aus Backstein
    for z0, z1 in ((20.945, 21.76), (23.92, 24.76), (26.935, 27.74)):
        w.loch(rechteck(-.095, .37, z0, z1), .3, innen=DUNKEL)
        for z in (z0 - .19, z1):
            kasten(m, w.R, -.44, .26, 0, .04, z, z + .19, GEWAENDE)
        wulst(m, w.R, [(-.095 + .53 * math.sin(t), z1 + .27 + .42 * math.cos(t)) for t in (-1.5, -.9, -.45, 0, .45, .9, 1.5)], .13, .03, KAPPE)
    # Bronzeportal
    tuer = rechteck(0, 2.72, .64, 4.80)
    w.oeffnung(tuer, .32, .08, BRONZE, GEWAENDE)
    lochwand(m, w.R, [(-1.78, .64), (-1.36, .64), (-1.36, 4.80), (1.36, 4.80), (1.36, .64), (1.78, .64), (1.78, 5.20), (-1.78, 5.20)], [], .08, GEWAENDE)
    for q in (-1, 1):
        kante(m, w.R, q * 1.78, 0, .08, .64, 5.20, GEWAENDE, q > 0)
    m.flaeche([w.R.p(a, n, 5.20) for a, n in ((-1.78, .08), (1.78, .08), (1.78, 0), (-1.78, 0))], GEWAENDE)
    tafel(mf, w.R, -.02, .02, .64, 4.80, -.30, DUNKEL)
    T = versetzt(w.R, 0, -.32)
    for q in (-1, 1):  # vier Reliefplatten, die unteren tragen die Griffe
        for u in ([(.01, 2.87), (.79, 2.87), (.70, 3.45), (.595, 3.74), (.07, 3.88), (.01, 3.51)], [(.01, 1.73), (.07, 1.45), (.28, 1.38), (.72, 1.56), (.71, 2.02), (.92, 2.33), (.92, 2.83), (.01, 2.83)]):
            gestalten(mf, T, [(q * a, z) for a, z in u], .05, ('#59564D', '#736F64', '#656157'))
        for a, z in ((.30, 1.82), (.20, 1.66)):
            stange(mf, T.p(q * .06, .12, 1.90), T.p(q * a, .16, z), .02, '#B8965A')
    w.zu([(-b, FUSS), (b, FUSS)] + oben)
    # Rückseite über dem Dach und Abdeckung der Stufen
    R = ost(.45)
    lochwand(m, R, [(-b, 19.2), (b, 19.2)] + oben, [], 0, '#A79E92')
    p = w.R.p
    for (a, z), (e, y) in zip(oben, oben[1:]):
        if abs(a - e) < 1e-6:
            m.flaeche([p(a, 0, min(z, y)), p(a, -.45, min(z, y)), p(a, -.45, max(z, y)), p(a, 0, max(z, y))][::1 if a > 0 else -1], PUTZ)
        elif a - e < .5:  # Abdeckplatten, sie stehen an drei Seiten über. Unter dem Podest fehlen sie.
            q = 1 if a > mitte else -1
            a, e, f = a + .05 * (q > 0), e - .05 * (q < 0), a if q > 0 else e  # f = Kante der Wand
            m.flaeche([p(a, .05, z), p(a, -.50, z), p(e, -.50, z), p(e, .05, z)], KAPPE)
            m.flaeche([p(e, .05, z), p(e, 0, z - .05), p(a, 0, z - .05), p(a, .05, z)], KAPPE)
            m.flaeche([p(f + .05 * q, .05, z), p(f, 0, z - .05), p(f, -.45, z - .05), p(f + .05 * q, -.50, z)][::q], KAPPE)
    for q in (-1, 1):
        kante(m, w.R, q * b, -.45, 0, 19.2, tritt(0), PUTZ, q > 0)
    # Podest mit Doppelkreuz, es steht wie der First ein wenig nördlich der Mitte
    P = versetzt(w.R, mitte)
    quader(m, P, -c, c, -.68, 0, tritt(k - 1), 30.21, PUTZ, boden=True)
    quader(m, P, -.48, .48, -.72, .03, 30.21, 30.82, PUTZ, boden=True)
    quader(m, P, -.52, .52, -.76, .07, 30.82, 30.88, KAPPE, boden=True)
    K = versetzt(P, 0, -.34)
    for a, z0, z1 in ((.08, 30.88, 31.04), (.03, 31.04, 32.21), (.34, 31.66, 31.72), (.21, 31.90, 31.96)):
        quader(m, K, -a, a, -.03, .03, z0, z1, RINNE, boden=True)


def portalstufen(m, st):
    """Sockel vor der Westfront, in der Mitte eine leicht geneigte Platte und eine Stufe. Begehbar ist die schiefe Ebene dicht darunter."""
    R, b = west(0), 2.07
    for a0, a1 in ((-6.2, -b), (b, 6.2)):
        quader(m, R, a0, a1, 0, .35, FUSS, .64, GEWAENDE)
    rampe(m, R, b, [(.35, .58), (0, .64)], GEWAENDE)
    rampe(st, R, b, [(.70, .52), (.35, .58)], GEWAENDE)
    tafel(st, R, -b, b, .38, .52, .70, GEWAENDE)
    quader(st, R, -b, b, .70, 1.05, FUSS, .40, GEWAENDE)
    rampe(m, R, b - .01, [(1.45, .28), (1.05, .30), (.70, .39), (.35, .575)], GEWAENDE)


def rampe(m, R, b, punkte, farbe):
    """Schiefe Ebene unter sichtbaren Stufen, punkte = (n, z) von unten nach oben, mit Wangen bis in den Boden"""
    for (n0, z0), (n1, z1) in zip(punkte, punkte[1:]):
        m.flaeche([R.p(-b, n0, z0), R.p(b, n0, z0), R.p(b, n1, z1), R.p(-b, n1, z1)], farbe)
        for q in (-1, 1):
            m.flaeche([R.p(q * b, n0, FUSS), R.p(q * b, n1, FUSS), R.p(q * b, n1, z1), R.p(q * b, n0, z0)][::q], farbe)


def langhaus(m, f):
    n = Wand(m, f['nord'], nord(5.80))
    for x in (7.70, 17.38, 26.90, 36.41):
        dreierfenster(n, -x)
    schlitz = rechteck(-1.57, .42, 4.12, 5.41)  # im Winkel hinter der Westfront
    n.loch(schlitz, .3, GEWAENDE, innen=DUNKEL)
    lochwand(f['nord'], n.R, rechteck(-1.57, .74, 3.93, 5.57), [schlitz], .015, GEWAENDE)
    n.zu([(-42.1, 10), (-3.05, 10), (-3.05, FUSS), (0, FUSS), (0, 20.05), (-42.1, 20.05)])
    s = Wand(m, f['sued'], sued(-5.80))
    for x in (7.70, 17.38, 26.90, 36.41):
        dreierfenster(s, x)
    dreierfenster(s, 46.89, *CHORLICHT)
    s.zu([(0, FUSS), (55.41, FUSS), (55.41, 20.05), (0, 20.05)])
    # Rücksprünge, an denen der schmalere Chor beginnt
    for x, q in ((42.1, 1), (55.41, -1)):
        lochwand(m, ost(x), [(q * y, z) for y, z in [(5.0, 13), (5.8, 13), (5.8, 19.55)] + [(y, z - .02) for y, z in SCHWUNG[::-1]] + [(5.0, 21.44)]][::q], [], 0, PUTZ)
    traufe(m, f['nord'], [(42.1, 5.80), (.10, 5.80)], 19.55)
    traufe(m, f['sued'], [(.10, -5.80), (55.41, -5.80)], 19.55)
    for q in (-1, 1):  # Blech vor dem Ende der Traufe
        blatt(m, west(.08), [(q * 5.8, 18.6), (q * 6.34, 19.41), (q * 6.40, 19.57), (q * 5.8, 20.2)][::q], 0, RINNE)
        dach(m, [(.08, q * 5.8, 20.18), (.45, q * 5.8, 20.18), (.45, q * 6.32, 19.62), (.08, q * 6.32, 19.62)])
    for y, x in ((5.88, .24), (-5.88, .15), (5.95, 22.0), (5.95, 41.95)):
        k = 1 if y > 0 else -1
        stange(m, (x, y, 13.95 if x > 3 else .2), (x, y, 18.75), .07, RINNE)
        stange(m, (x, y, 18.75), (x + .1, k * 6.33, 19.45), .07, RINNE)


def chor(m, f):
    mf = f['chor']
    n = Wand(m, mf, nord(5.04))
    dreierfenster(n, -46.89, *CHORLICHT)
    dreierfenster(n, -55.54, *CHORLICHT)
    chorfenster(n, -62.96)
    n.zu([(-65.25, FUSS), (-42.1, FUSS), (-42.1, 21.5), (-65.25, 21.5)])
    for p, q, c in zip(CHOR, CHOR[1:-1], (None, 1.95, 2.10, 2.12)):
        R, l = wand(p, q)
        w = Wand(m, mf if c else f['sued'], R)
        if c:
            chorfenster(w, c)
        else:
            chorfenster(w, 62.96 - p[0])
            dreierfenster(w, 58.02 - p[0], *CHORLICHT)
        w.zu([(0, FUSS), (l, FUSS), (l, 21.5), (0, 21.5)])
    traufe(m, mf, CHOR, 20.79)
    for x, y, grad in ((69.69, -2.33, -19), (69.66, 2.95, 27), (65.81, -6.15, -66)):
        strebepfeiler(m, an(x, y, grad))
    stange(m, (68.33, 1.95, 4.6), (68.33, 1.95, 19.8), .075, RINNE)
    stange(m, (68.33, 1.95, 19.8), (68.62, 1.95, 20.5), .075, RINNE)
    wandbild(m)


def strebepfeiler(m, R):
    """Zweimal abgestuft und mit Kupfer gedeckt. Nullpunkt ist die Mitte der Vorderkante."""
    p = R.p
    quader(m, R, -.42, .42, -1.9, 0, FUSS, 12.2, PUTZ, deckel=False)
    quader(m, R, -.31, .31, -1.9, -.35, 12.2, 17.07, PUTZ, deckel=False)
    for b, vorn, c, hinten, z, oben, seite in ((.46, .05, .31, -.35, 12.2, 12.62, 12.42), (.35, -.30, .35, -1.6, 17.07, 18.35, 18.35)):
        m.flaeche([p(-b, vorn, z), p(b, vorn, z), p(c, hinten, oben), p(-c, hinten, oben)], KUPFER)
        m.flaeche([p(-b, vorn, z - .07), p(b, vorn, z - .07), p(b, vorn, z), p(-b, vorn, z)], KUPFER)
        platte(m, [p(a, n, 0)[:2] for a, n in ((-b, vorn), (b, vorn), (b, -1.9), (-b, -1.9))], z - .07, KUPFER, unten=True)
        for q in (-1, 1):
            m.flaeche([p(q * b, vorn, z - .07), p(q * b, -1.9, z - .07), p(q * b, -1.9, z), p(q * b, vorn, z)][::q], KUPFER)
            m.flaeche([p(q * b, vorn, z), p(q * b, -1.9, z), p(q * c, -1.9, seite), p(q * c, hinten, oben)][::q], KUPFER if b > c else PUTZ)


def first(x):
    """Der First läuft nicht ganz in der Mitte"""
    return np.array((x, .05 + .0038 * x, FIRST))


def dach_kirche(m):
    """Durchgehender First, die Traufe schwingt flacher aus. Der Chor ist schmaler, seine Traufe liegt darum höher."""
    spitze, (rand, knie) = first(64.99), SCHWUNG[0]
    auf = lambda x, s, z: first(x) + (np.array((x, s * rand, knie)) - first(x)) * (FIRST - z) / (FIRST - knie)  # Punkt der Dachfläche in der Höhe z
    for s, e in ((1, 42.1), (-1, 55.41)):
        dach(m, [first(.45), first(e), (e, s * rand, knie), (.45, s * rand, knie)])
        for (y, z), (v, u) in zip(SCHWUNG, SCHWUNG[1:]):
            dach(m, [(.45, s * y, z), (e, s * y, z), (e, s * v, u), (.45, s * v, u)])
        schneefang(m, (.5, s * 5.67, 20.39), (e - .1, s * 5.67, 20.39))
        schneefang(m, auf(.5, s, 25.1) + (0, 0, .02), auf(64.3, s, 25.1) + (0, 0, .02))
    ecken = [np.array((x, y, 20.87)) for x, y in versatz(CHOR, .60)]
    ecken[0][0], ecken[-1][0] = CHOR[0][0], CHOR[-1][0]
    knick = [spitze + (e - spitze) * .775 for e in ecken]
    knick[0], knick[-1] = auf(CHOR[0][0], -1, 22.9), auf(CHOR[-1][0], 1, 22.9)
    for p in knick:
        p[2] = 22.9
    for i, (a, b) in enumerate(zip(knick, knick[1:])):
        dach(m, [a, b, spitze] if 0 < i < 4 else [a, b, spitze, first(a[0])] if i == 0 else [a, b, first(b[0]), spitze])
        dach(m, [ecken[i], ecken[i + 1], b, a])
        schneefang(m, *(k + (e - k) * .68 + (0, 0, .02) for k, e in ((a, ecken[i]), (b, ecken[i + 1]))))
        if 0 < i < 4:
            schneefang(m, *(spitze + (k - spitze) * .699 + (0, 0, .02) for k in (a, b)))
    for p, q in zip(knick[1:-1], ecken[1:-1]):
        stange(m, spitze, p, .10, GRAT)
        stange(m, p, q, .10, GRAT)
    stange(m, first(.4) - (0, 0, .08), spitze - (0, 0, .08), .10, GRAT)
    for s, plaetze in GAUBEN.items():
        for x in plaetze:
            gaube(m, x, s, auf(x, s, 24.66))


def gaube(m, x, s, oben):
    """Schmale Schleppgaube mit weißen Wangen, ihre Front neigt sich nach vorn. oben = Anschluss an die Dachfläche"""
    b, y0, vor, z0, z1 = .41, 5.11, .35, 21.17, 22.15
    p = Rahmen((x, s * y0), (-s, 0)).p
    hinten, z2 = abs(oben[1]) - y0, oben[2] + .02
    steig = (z2 - z1) / (vor - hinten)
    front = lambda a, t, d=0.: p(a, vor * t + .92 * d, z0 + (z1 - z0) * t - .37 * d)  # t von unten nach oben, d vor der Fläche
    m.flaeche([front(-b, 0), front(b, 0), front(b, 1), front(-b, 1)], PUTZ)
    m.flaeche([front(a, t, .015) for a, t in ((-b + .13, .26), (b - .13, .26), (b - .13, .86), (-b + .13, .86))], DUNKEL)
    for q in (-1, 1):
        m.flaeche([front(q * b, 0), p(q * b, hinten, z2), front(q * b, 1)][::q], PUTZ)
    c = b + .07
    dach(m, [p(-c, vor + .07, z1 - .07 * steig + .03), p(c, vor + .07, z1 - .07 * steig + .03), p(c, hinten, z2 + .03), p(-c, hinten, z2 + .03)])


def wandbild(m):
    """Der heilige Mauritius in Rüstung mit Fahne, stark vereinfacht"""
    R = versetzt(nord(5.04), -58.42, 0)  # a = 0 in der Mitte der Figur, von außen gesehen nach rechts
    haut, gold, blass, ruestung, hell, rock, rosa = '#A56E48', '#D9B64C', '#EADB9A', '#7FA08C', '#C8D3C3', '#B4727A', '#E3C9C4'
    s = lambda *p: [(x / 100, z / 100) for x, z in p]
    def bild(umriss, n, farbe):
        lochwand(m, R, umriss, [], n, farbe)
    bild(s((-205, 868), (-160, 812), (-60, 822), (70, 818), (170, 835), (186, 900), (160, 960), (205, 1005), (200, 1055), (130, 1080), (40, 1062), (-60, 1045), (-130, 1010), (-150, 950), (-215, 925)), .02, '#DCCF9A')
    bild(s((-190, 880), (-60, 838), (150, 850), (165, 900), (60, 935), (-100, 930)), .035, '#B7A25C')
    # Kirche auf dem Hügel
    bild(s((-118, 985), (-10, 1005), (-10, 1040), (-60, 1035), (-118, 1015)), .035, '#F3EEE3')
    bild(s((-120, 1015), (-60, 1035), (-10, 1040), (0, 1080), (-40, 1085), (-100, 1045)), .05, '#A8564A')
    bild(s((-105, 1010), (-88, 1013), (-88, 1062), (-105, 1060)), .05, '#F3EEE3')
    bild(s((-108, 1060), (-85, 1062), (-96, 1092)), .05, '#7FA08C')
    # Fahne mit Sternen
    bild(s((-152, 1580), (-106, 1330), (-125, 1240), (-60, 1170), (-150, 1180), (-215, 1290), (-190, 1420)), .035, gold)
    bild(s((-150, 1560), (-128, 1440), (-140, 1330), (-150, 1220), (-172, 1240), (-176, 1420)), .05, blass)
    for x, z in ((-160, 1450), (-185, 1375), (-140, 1390), (-175, 1310), (-148, 1275)):
        for t in (0, 1.05, 2.1):
            band(m, R, [(x / 100 - .13 * math.cos(t), z / 100 - .13 * math.sin(t)), (x / 100 + .13 * math.cos(t), z / 100 + .13 * math.sin(t))], .035, .065, '#F7F3E6')
    band(m, R, s((-158, 1640), (-80, 1090)), .075, .065, '#B9803C')
    band(m, R, s((-176, 1600), (-140, 1612)), .06, .065, gold)
    # Beine, Rock, Panzer, Arme
    for p in (s((-62, 1115), (-20, 1120), (-28, 1010), (-32, 900), (-50, 862), (-86, 868), (-58, 905), (-66, 1010)), s((14, 1110), (56, 1110), (50, 1010), (48, 910), (72, 838), (36, 832), (22, 905), (28, 1010))):
        bild(p, .05, haut)
    bild(s((-34, 1240), (36, 1240), (74, 1110), (30, 1100), (-14, 1096), (-66, 1118)), .08, rosa)
    for x0, x1 in ((-46, -22), (-6, 14), (34, 56)):
        bild(s((x0 * .55, 1238), (x1 * .55, 1238), (x1, 1104), (x0, 1106)), .095, rock)
    band(m, R, s((-40, 1330), (-60, 1268), (-108, 1252)), .15, .08, haut)
    band(m, R, s((52, 1350), (72, 1276), (10, 1238)), .15, .11, haut)
    bild(s((-36, 1385), (38, 1385), (44, 1290), (30, 1238), (-28, 1238), (-38, 1300)), .095, ruestung)
    bild(s((-8, 1380), (14, 1380), (2, 1250)), .11, hell)
    for q, c in ((-1, 0), (1, 6)):
        bild([((q * x + c) / 100, z / 100) for x, z in ((34, 1388), (58, 1370), (66, 1310), (46, 1300))][::q], .11, hell)
    # Kopf mit Heiligenschein
    blatt(m, R, ring(.02, 14.46, .43, 18), .035, gold)
    blatt(m, R, ring(.02, 14.46, .38, 18), .05, blass)
    bild(s((-8, 1395), (14, 1395), (20, 1440), (14, 1468), (-14, 1468), (-16, 1430)), .065, haut)
    bild(s((-22, 1430), (-12, 1432), (-10, 1455), (20, 1455), (24, 1468), (2, 1492), (-20, 1478)), .08, ruestung)
    band(m, R, s((36, 1235), (66, 1175)), .06, .11, gold)


def treppenturm(m, f):
    """Achteckig auf quadratischem Unterbau, mit spitzem Kupferhelm"""
    mf, cx, cy, a = f['chor'], 52.20, 6.28, 1.447
    x0, x1, y1, z1 = 50.64, 53.82, 7.92, 13.56
    s = a * math.tan(math.pi / 8)
    n = Wand(m, mf, nord(y1))
    for z in ((7.22, 8.39), (11.79, 13.01)):
        n.loch(rechteck(-52.24, .28, *z), .3, bank=FENSTERBLECH, innen=DUNKEL)
    n.zu([(-x1, FUSS), (-x0, FUSS), (-x0, z1), (-x1, z1)])
    o = Wand(m, mf, ost(x1))
    for z in ((6.25, 7.23), (10.20, 11.24)):
        o.loch(rechteck(6.42, .22, *z), .3, bank=FENSTERBLECH, innen=DUNKEL)
    o.zu([(5.0, FUSS), (y1, FUSS), (y1, z1), (5.0, z1)])
    blatt(m, west(x0), [(-y1, FUSS), (-5.0, FUSS), (-5.0, z1), (-y1, z1)], 0, PUTZ)
    m.flaeche([(x0 - .04, 5.0, z1), (x1 + .04, 5.0, z1), (x1 + .04, y1 + .04, z1 + .02), (x0 - .04, y1 + .04, z1 + .02)], FUGE)
    for x, q in ((x1, 1), (x0, -1)):  # Zwickel vom Quadrat ins Achteck
        c, e = (x, y1, z1), (cx + q * a * .7071, cy + a * .7071, 14.25)
        p, r = (x, cy + s, z1), (cx + q * s, y1, z1)
        m.flaeche([p, c, e][::q], PUTZ)
        m.flaeche([c, r, e][::q], PUTZ)
    for k, schlitze in ((0, ((16.98, 18.01), (20.14, 21.21))), (1, ()), (2, ((15.04, 16.05), (20.08, 21.21))), (3, ()), (4, ((20.08, 21.21),)), (6, ())):
        w = math.radians(45 * k)
        R = an(cx + a * math.cos(w), cy + a * math.sin(w), 45 * k)
        wand_ = Wand(m, mf, R)
        if k == 6:  # steckt im Dach
            wand_.zu([(-s, 19.5), (s, 19.5), (s, 23.3), (-s, 23.3)])
            continue
        # vertieftes Feld, oben zwei kleine Bögen
        o = lambda c: [(c + .088 * math.cos(t), 22.44 + .088 * math.sin(t)) for t in (0, .79, 1.57, 2.36, 3.1416)]
        wand_.loch([(-.273, 14.05), (.273, 14.05), *o(.185), (.097, 22.24), (-.097, 22.24), *o(-.185)], .06, innen=None)
        r = Wand(m, mf, R, -.06)
        for z in schlitze:
            r.loch(bogenrund(.26, *z, 4), .25, bank=KUPFER, innen=DUNKEL)
        r.zu(rechteck(0, .66, 13.95, 22.65))
        wand_.zu([(-s, 13.5), (s, 13.5), (s, 23.3), (-s, 23.3)])
    d = math.pi / 8
    e = 1 / math.cos(d)
    drehkoerper(m, cx, cy, [(a * e, 22.98), ((a + .05) * e, 23.05), ((a + .07) * e, 23.18), ((a + .22) * e, 23.30), ((a + .32) * e, 23.32), ((a + .325) * e, 23.42)], 8, PUTZ, d, [PUTZ, PUTZ, PUTZ, PUTZ, RINNE])
    drehkoerper(m, cx, cy, [(1.79 * e, 23.42), (1.20 * e, 23.95), (.91 * e, 24.99), (.70 * e, 25.76), (.43 * e, 26.84), (.11 * e, 27.80), (.03, 28.35)], 8, KUPFER, d)
    stange(m, (cx, cy, 28.2), (cx, cy, 29.23), .025, RINNE)
    stange(m, (cx, cy - .28, 28.87), (cx, cy + .28, 28.87), .025, RINNE)


# ---------------------------------------------------------------- Seitenschiffe und Sakristei
def seitenschiff_nord(m, f, st):
    y, mf, k = 11.90, f['nord'], .623  # Neigung des Dachs
    z = lambda v: 9.79 + k * (12.35 - v)
    n = Wand(m, mf, nord(y))
    for x in (47.95, 44.53):  # weiter westlich verdeckt das Dach der Markthalle die Wand
        fenster(n, -x, 1.08, 6.97, 8.86)
    stange(m, (40.8, 11.99, 3.0), (40.8, 11.99, 9.05), .06, RINNE)
    stange(m, (40.8, 11.99, 9.05), (40.8, 12.38, 9.68), .06, RINNE)
    nordportal(n, f['halle'], m, st)
    n.zu([(-51.47, FUSS), (-2.97, FUSS), (-2.97, 9.9), (-51.47, 9.9)])
    w = Wand(m, f['west'], west(2.97))
    for a, b in ((10.05, 9.60), (9.31, 8.86), (8.56, 8.10), (7.14, 6.69)):
        for h in ((4.88, 5.91), (7.68, 8.72)):
            fenster(w, -(a + b) / 2, a - b, *h, (1, 2), .2)
    for a, b in ((9.33, 8.84), (7.14, 6.69)):
        fenster(w, -(a + b) / 2, a - b, 1.55, 2.54, (1, 1), .2)
    w.zu([(-y, FUSS), (-5.8, FUSS), (-5.8, 9.9), (-y, 9.9)])
    o = Wand(m, f['chor'], ost(51.47))
    fenster(o, 8.69, 1.08, 6.84, 8.85)
    o.zu([(7.9, FUSS), (y, FUSS), (y, z(y) - .08), (7.9, z(7.9) - .08)])
    traufe(m, mf, [(51.47, 7.92), (51.47, y), (2.97, y), (2.97, 5.8)], 9.77)
    dach(m, [(2.52, 12.35, z(12.35)), (42.1, 12.35, z(12.35)), (42.1, 5.8, z(5.8)), (7.97, 5.8, z(5.8))])
    dach(m, [(42.1, 12.35, z(12.35)), (51.78, 12.35, z(12.35)), (51.78, 5.04, z(5.04)), (42.1, 5.04, z(5.04))])
    dach(m, [(2.52, 12.35, z(12.35)), (2.52, 5.8, z(12.35)), (7.97, 5.8, z(5.8))])
    stange(m, (2.52, 12.35, z(12.35) - .05), (7.97, 5.8, z(5.8) - .05), .09, GRAT)
    schneefang(m, (3.6, 11.4, z(11.4) + .03), (51.4, 11.4, z(11.4) + .03))
    for x0, x1, v in ((7.97, 42.1, 5.80), (42.1, 50.64, 5.04), (50.64, 51.78, 7.92)):  # Blech am Anschluss der Wand
        tafel(m, nord(v), -x1, -x0, z(v) - .02, z(v) + .21, .04, BLECH)
    # Giebelgesims im Osten mit schrägem Zahnschnitt
    R = ost(51.47)
    schraeg = lambda a, h: (a, z(a) - h)
    for n0, n1, h0, h1 in ((0, .30, .02, .16), (0, .18, .16, .34)):
        p = [schraeg(7.9, h1), schraeg(12.35, h1), schraeg(12.35, h0), schraeg(7.9, h0)]
        m.flaeche([R.p(a, n1, z) for a, z in p], PUTZ)
        m.flaeche([R.p(p[0][0], n0, p[0][1]), R.p(p[1][0], n0, p[1][1]), R.p(p[1][0], n1, p[1][1]), R.p(p[0][0], n1, p[0][1])], PUTZ)
    m.flaeche([R.p(a, .02, z) for a, z in (schraeg(7.9, .63), schraeg(11.5, .63), schraeg(11.5, .45), schraeg(7.9, .45))], FUGE)
    for i in range(16):
        a = 7.95 + i * .222
        blatt(f['chor'], R, [schraeg(a, .63), schraeg(a + .12, .63), schraeg(a + .12, .45), schraeg(a, .45)], .08, PUTZ)


def suedseite(m, f):
    """Seitenschiff, Zwischenbau zum Turm und Sakristei. Vom Hof aus sind sie auf keinem freien Foto zu sehen."""
    mf = f['sued']
    w = Wand(m, f['west'], west(2.76))
    for a in (6.55, 9.97):
        for h in ((5.73, 6.92), (7.87, 9.08)):
            fenster(w, a, 1.04, *h, (2, 2), .2, WEISS)
    for i in range(5):  # Lüftung
        tafel(f['west'], w.R, 8.19 + .075 * i, 8.23 + .075 * i, 6.43, 6.91, .015, DUNKEL)
    w.zu([(5.8, FUSS), (12.08, FUSS), (12.08, 9.9), (5.8, 9.9)])
    s = Wand(m, mf, sued(-12.08))
    for i in range(6):
        fenster(s, 17.0 + 4.6 * i, 1.12, 6.97, 8.86)
    s.zu([(2.76, FUSS), (43.42, FUSS), (43.42, 9.9), (2.76, 9.9)])
    traufe(m, mf, [(2.76, -5.8), (2.76, -12.08), (43.42, -12.08)], 9.77)
    z = lambda y: 9.79 + .608 * (y + 12.53)
    dach(m, [(2.31, -12.53, 9.79), (43.42, -12.53, 9.79), (43.42, -5.8, z(-5.8)), (8.05, -5.8, z(-5.8))])
    dach(m, [(2.31, -12.53, 9.79), (2.31, -5.8, 9.79), (8.05, -5.8, z(-5.8))])
    dach(m, [(43.42, -10.2, z(-10.2)), (52.6, -10.2, z(-10.2)), (55.41, -5.8, z(-5.8)), (43.42, -5.8, z(-5.8))])
    stange(m, (2.31, -12.53, 9.74), (8.05, -5.8, z(-5.8) - .05), .09, GRAT)
    blatt(m, ost(43.42), [(-12.08, 9), (-10.9, 9), (-10.9, z(-10.9)), (-12.08, z(-12.08))], 0, PUTZ)
    # Zwischenbau mit kleinem Giebeldach
    for q in (-1, 1):
        dach(m, [(46.48, -7.2, 13.3), (46.48, -11.0, 13.3), (46.48 + q * 3.05, -11.0, 11.55), (46.48 + q * 3.05, -9.9, 11.55)])
    blatt(m, ost(49.5), [(-12.0, FUSS), (-9.0, FUSS), (-9.0, 11.6), (-12.0, 11.6)], 0, PUTZ)
    # flacher Anbau
    for R, a0, a1 in ((west(6.18), 12.08, 15.41), (sued(-15.41), 6.18, 14.26), (ost(14.26), -15.41, -12.08)):
        tafel(m, R, a0, a1, FUSS, 8.8, 0, PUTZ)
    m.flaeche([(6.18, -15.41, 8.8), (14.26, -15.41, 8.8), (14.26, -12.08, 8.8), (6.18, -12.08, 8.8)], BLECH)
    # Sakristei, First quer zur Kirche
    u, v, p = -11.86, -5.05, [(49.55, 10.24), (52.6, 11.80), (55.98, 14.60), (60.41, 10.90)]
    s = Wand(m, mf, sued(u))
    for x in (51.3, 54.4):
        for h in ((2.8, 4.7), (6.1, 7.45)):
            fenster(s, x, 1.12, *h)
    s.zu([(49.55, FUSS), (60.41, FUSS)] + p[::-1])
    o = Wand(m, mf, ost(60.41))
    for a in (-9.57, -8.12, -6.65):
        for h in ((2.79, 4.72), (6.10, 7.42), (8.38, 10.12)):
            fenster(o, a, 1.12, *h, (2, 1) if h[0] == 6.10 else (2, 2))
    o.zu([(u, FUSS), (v, FUSS), (v, 10.95), (u, 10.95)])
    tafel(m, west(49.55), 5.0, -u, FUSS, 10.3, 0, PUTZ)
    traufe(m, mf, [(60.41, u), (60.41, -5.4)], 11.05)
    dach(m, [(55.98, u - .3, 14.60), (55.98, v, 14.60), (60.95, v, 10.95), (60.95, u - .3, 10.95)])
    dach(m, [(55.98, u - .3, 14.60), (55.98, v, 14.60), (52.6, v, 11.80), (52.6, u - .3, 11.80)])
    dach(m, [(52.6, u - .3, 11.80), (52.6, v, 11.80), (49.2, v, 10.10), (49.2, u - .3, 10.10)])


# ---------------------------------------------------------------- Turm
def bogenfeld(b, z0, z1, z2):
    """Vertieftes Feld, das oben mit acht kleinen Bögen auf Konsolen endet"""
    u, w = [(-b, z0), (b, z0)], b / 4
    for i in range(7, -1, -1):
        c, r = -b + (i + .5) * w, w / 2 - .055
        u += [(c + r, z1)] + [(c + r * math.cos(t), z2 - r + r * math.sin(t)) for t in (0, .8, 1.571, 2.342, 3.1416)] + [(c - r, z1)]
    return u


def turmseite(m, f, R, b, grad):
    mf, norden, westen = f['turm'], grad == 90, grad == 180
    w = Wand(m, mf, R)
    fensterreihe = {21.90: (22.46, 24.21), 25.80: (27.30, 29.35)}
    for z0, z1, z2 in [] if norden else ((14.40, 17.50, 17.98), (18.12, 21.36, 21.84), (21.90, 25.12, 25.58), (25.80, 30.32, 30.80))[westen:]:
        w.loch(bogenfeld(2.2, z0, z1, z2), .12, bank=KUPFER, innen=None)
        r = Wand(m, mf, R, -.12)
        for c in (-1.16, 1.16) if z0 in fensterreihe and not westen else ():
            zu, zo = fensterreihe[z0]
            r.loch(schieben(c, bogenrund(.82, zu, zo, 8)), .42, bank=KUPFER, innen=LAMELLEN)
            lamellen(r, c, .82, zu, zo, .42)
        r.zu(rechteck(0, 4.45, z0, z2 + .03))
        kasten(m, R, -2.24, 2.24, 0, .05, z0 - .06, z0, LEISTE)
        for i in range(16):  # Reihe vertiefter Quadrate unter den Bögen
            a = -2.2 + (i + .5) * .275
            tafel(mf, R, a - .10, a + .10, z1 - .26, z1 - .06, -.10, '#8F877B')
    w.zu([(-b, FUSS), (b, FUSS), (b, 31.20), (-b, 31.20)])
    # drei Fenster unter Rippen
    r = Wand(m, mf, R, -.06)
    for c in (0,) if westen else (-1.2, 0, 1.2):
        r.loch(schieben(c, bogenrund(.82, 31.31, 33.33, 8)), .5, bank=KUPFER, innen=LAMELLEN)
        lamellen(r, c, .82, 31.31, 33.33, .5)
    b -= .06
    r.zu([(-b, 31.1), (b, 31.1), (b, 35.10), (-b, 35.10)])
    for q in (-1, 1):
        zug = [((1.8, 31.2), (1.8, 35.0)), ((.6, 31.2), (.6, 34.15)), ((1.8, 34.0), (1.69, 34.33), (1.44, 34.60), (1.14, 34.80), (.93, 35.02)),
               ((.6, 34.1), (.64, 34.45), (.76, 34.75), (.93, 35.02)), ((.6, 34.1), (.52, 34.38), (.31, 34.60), (0, 34.78), (-.24, 35.02)),
               ((b - .07, 31.2), (b - .07, 34.0), (b - .13, 34.36), (b - .28, 34.70), (b - .50, 35.02))]
        for p in zug:
            wulst(m, r.R, [(q * a, z) for a, z in p], .12, .05, RIPPE)
        blatt(m, r.R, [(q * a, z) for a, z in ((b, 34.0), (b, 35.05), (b - .50, 35.05), (b - .28, 34.70), (b - .13, 34.36))][::q], .015, ZWICKEL)
    # Glockengeschoss: Nischen, unten schmaler
    b -= .06
    w, r = Wand(m, mf, R, -.12), Wand(m, mf, R, -.24)
    w.loch(rechteck(0, 4.4, 35.57, 37.96), .12, bank=KUPFER, innen=None)
    if westen:
        r.loch(rechteck(.1, .24, 36.75, 37.31), .2, innen=DUNKEL)
    for c in () if westen else (-.8, .8):
        bogenteil = [(c + .6 * math.cos(math.pi * i / 10), 37.2 + .6 * math.sin(math.pi * i / 10)) for i in range(11)]
        r.loch([(c - .425, 35.60), (c + .425, 35.60), (c + .425, 36.38), (c + .6, 36.38), *bogenteil, (c - .6, 36.38), (c - .425, 36.38)], .16, bank=KUPFER, innen=None)
        t = Wand(m, mf, R, -.40)
        t.loch(schieben(c, bogenrund(.85, 35.60, 37.50, 8)), .3, bank=KUPFER, innen=LAMELLEN)
        lamellen(t, c, .85, 35.60, 37.50, .3)
        t.zu(rechteck(c, 1.24, 35.58, 37.84))
    r.zu(rechteck(0, 4.45, 35.55, 38.0))
    w.zu([(-b, 35.05), (b, 35.05), (b, 38.0), (-b, 38.0)])


def balustrade(m, mf, R):
    """Eine Seite der dunkelroten Balustrade, dicht vor dem Achteck. Den Eckpfosten baut jede Seite nur rechts."""
    e = 2.97
    quader(m, R, e - .25, e, -.25, 0, 38.36, 39.2, ROT, deckel=False)
    for q in (-1, 1):
        quader(m, R, *sorted((q * 1.5, q * 1.75)), -.13, 0, 38.36, 39.2, ROT, deckel=False)
    quader(m, R, -e + .25, e - .25, -.12, -.03, 38.36, 38.50, ROT)
    quader(m, R, -e, e, -.27, .06, 39.2, 39.34, ROT, boden=True)
    r = .35
    stadion = [(q * .97 + r * math.cos(t), 38.85 + r * math.sin(t)) for q, w0 in ((1, -math.pi / 2), (-1, math.pi / 2)) for t in (w0 + math.pi * i / 6 for i in range(7))]
    H = Rahmen(R.p(0, -.13, 0)[:2], -R.u[:2])
    for S in (R, H):
        blatt(m, S, stadion, -.035, PUTZ)
        for c in (-2.24, 2.24):
            band(m, S, ring(c, 38.86, .38, 12), .10, -.05, ROT, True)
            band(m, S, ring(c, 38.86, .28, 12), .09, -.06, WEISS, True)
            for i in range(4):
                x, z = .26 * math.cos(math.pi * i / 4), .26 * math.sin(math.pi * i / 4)
                band(mf, S, [(c - x, 38.86 - z), (c + x, 38.86 + z)], .04, -.055, WEISS)
            blatt(mf, S, ring(c, 38.86, .10, 8), -.045, WEISS)
    for q in (-1, 1):
        band(mf, R, [(q * (1.0 + .43 * math.cos(t)), 38.85 + .43 * math.sin(t)) for t in (-1.4, -.8, -.27, .27, .8, 1.4)], .10, -.03, ROT)


def achteck(m, f):
    mf, (cx, cy), a, d = f['turm'], TURM, 2.87, math.pi / 8
    s, e = a * math.tan(d), 1 / math.cos(d)
    ecken = [(cx + a * e * math.cos(d + k * 2 * d), cy + a * e * math.sin(d + k * 2 * d)) for k in range(8)]
    for k in range(8):
        w = math.radians(45 * k)
        R = an(cx + a * math.cos(w), cy + a * math.sin(w), 45 * k)
        v, r = Wand(m, mf, R), Wand(m, mf, R, -.13)
        v.loch(bogenrund(1.34, 41.05, 44.62, 12), .13, innen=None)
        v.loch(rechteck(0, 1.34, 38.5, 40.70), .13, innen=None)
        for z0, z1 in ((39.20, 40.29), (41.90, 42.93)):
            r.trichter(bogenrund(.74, z0, z1, 8), bogenrund(.46, z0 + .04, z1 - .33, 8), .26)
            kasten(m, r.R, -.42, .42, 0, .07, z0 - .10, z0, LEISTE)
        r.loch(ring(0, 44.07, .14, 8), .15, innen=DUNKEL)
        r.zu(rechteck(0, 1.4, 38.4, 44.7))
        v.zu([(-s, 38.3), (s, 38.3), (s, 44.9), (-s, 44.9)])
        simsstueck(m, R, -.67, .67, [(-.13, 40.67), (-.08, 40.70), (-.05, 40.84), (.02, 40.93), (.03, 41.00), (-.13, 41.05)], PUTZ)
        tafel(m, R, -.67, .67, 41.00, 41.045, .035, LEISTE)
        N = an(cx + a * math.cos(w + 2 * d), cy + a * math.sin(w + 2 * d), 45 * k + 45)
        profilzug(m, [R.p(.62, 0, 0)[:2], ecken[k], N.p(-.62, 0, 0)[:2]], [(0, 43.68), (.05, 43.72), (.06, 43.80), (.09, 43.85), (.09, 43.90), (0, 43.94)], PUTZ, oben=LEISTE)
        drache(m, Rahmen(ecken[k], (math.cos(w + d), math.sin(w + d))))
    profilzug(m, ecken, [(0, 44.80), (.04, 44.83), (.05, 44.91), (.10, 44.96), (.11, 45.03), (.17, 45.09), (.18, 45.17)], PUTZ, True)
    profilzug(m, ecken, [(.18, 45.17), (.22, 45.18), (.24, 45.30), (.10, 45.34)], KUPFER, True)
    haube = [(3.30, 45.31), (3.02, 45.55), (2.70, 45.90), (2.42, 46.23), (2.07, 46.60), (1.65, 47.00), (1.08, 47.48), (.55, 48.08), (.25, 48.78), (.15, 49.5), (.11, 50.55)]
    drehkoerper(m, cx, cy, haube, 8, KUPFER, d)
    for k in range(8):  # Grate
        w = d + k * 2 * d
        for (r0, z0), (r1, z1) in zip(haube[:7], haube[1:8]):
            stange(mf, (cx + r0 * math.cos(w), cy + r0 * math.sin(w), z0 + .02), (cx + r1 * math.cos(w), cy + r1 * math.sin(w), z1 + .02), .03, '#5F9C86')
    # Kugel, Querstange und Hahn
    kugel(m, cx, cy, 50.96, .45, GOLD, 12, 8)
    stange(m, (cx, cy, 51.3), (cx, cy, 52.9), .05, GOLD)
    stange(m, (cx, cy - .42, 52.12), (cx, cy + .42, 52.12), .04, GOLD)
    for y, z, r in ((-.45, 52.12, .10), (.45, 52.12, .10), (0, 52.46, .14)):
        kugel(m, cx, cy + y, z, r, GOLD, 6, 4)
    hahn = [(-.10, 52.80), (.12, 52.80), (.24, 53.0), (.30, 53.24), (.42, 53.30), (.30, 53.40), (.26, 53.52), (.12, 53.46), (.10, 53.28), (-.08, 53.18), (-.16, 53.40), (-.34, 53.54), (-.47, 53.40), (-.44, 53.10), (-.30, 53.02)]
    lochwand(m, Rahmen((cx, cy), (-1, 0)), hahn, [], .03, GOLD)
    lochwand(m, Rahmen((cx, cy), (1, 0)), [(-x, z) for x, z in hahn[::-1]], [], .03, GOLD)


def drache(m, R, z=45.0, s=1.):
    """Wasserspeier als Drachenkopf mit langem Unterkiefer, a zeigt nach außen"""
    u = [(a * s, z + h * s) for a, h in ((.05, .07), (.42, .12), (.84, 0), (.80, .06), (.56, .18), (.74, .20), (.70, .31), (.56, .42), (.40, .37), (.28, .45), (.05, .38))]
    lochwand(m, R, u, [], .07 * s, '#5F9C86')
    lochwand(m, Rahmen(R.o[:2], -R.u[:2]), [(-a, z) for a, z in u[::-1]], [], .07 * s, '#5F9C86')
    for (a, z), (b, y) in zip(u, u[1:]):
        m.flaeche([R.p(a, -.07 * s, z), R.p(b, -.07 * s, y), R.p(b, .07 * s, y), R.p(a, .07 * s, z)], '#5F9C86')


def turm(m, f):
    cx, cy = TURM
    for grad in (0, 90, 180, 270):
        b, tief = TURMECK[::-1] if grad % 180 == 0 else TURMECK
        w = math.radians(grad)
        turmseite(m, f, an(cx + tief * math.cos(w), cy + tief * math.sin(w), grad), b, grad)
        balustrade(m, f['turm'], an(cx + 2.97 * math.cos(w), cy + 2.97 * math.sin(w), grad))
    a, b = TURMECK
    quadrat = [(cx - a, cy - b), (cx + a, cy - b), (cx + a, cy + b), (cx - a, cy + b)]
    profilzug(m, quadrat, [(0, 31.06), (.07, 31.10), (.11, 31.15), (.11, 31.24), (-.08, 31.30)], PUTZ, True, LEISTE)
    profilzug(m, quadrat, [(-.06, 34.98), (.0, 35.02), (.05, 35.05), (.05, 35.10), (-.14, 35.16)], PUTZ, True, LEISTE)
    profilzug(m, quadrat, [(-.12, 37.92), (-.04, 37.97), (-.02, 38.08), (.07, 38.18), (.11, 38.24), (.11, 38.36), (-.6, 38.361)], ROT, True)
    platte(m, quadrat, 38.33, '#8A8F86')
    achteck(m, f)


# ---------------------------------------------------------------- Markthalle und Nordportal
def halle(m, f):
    """Halle von 1937 mit Blechdach. Hinter den Pfeilern liegt eine Ladenzeile, in der Mitte führt ein Durchgang zum Portal.
    Gerechnet wird parallel zur Kirche. In Wirklichkeit steht die Halle um 0,3 Grad schräg davor, das besorgt die letzte Schleife."""
    mf, sch, anfang = f['halle'], Netz(), (len(m.v), len(f['halle'].v), 0)
    x0, x1, yf, zf, neigung = 2.82, 50.61, 17.13, 7.74, .97  # Stirnseiten und First
    mitte, b, kehle = 24.50, 2.52, 5.17        # Quergiebel: Achse, halbe Breite, Traufe
    unten, oben, trauf = 3.03, 3.61, 3.84      # Gitterfeld zwischen Riegel und Balken, waagerechter Abstand der Traufe vom First
    vorn, stirn = 3.35, 3.42                   # so weit stehen die Außenseiten der Pfeilerreihen und das Gitter des Quergiebels vom First ab
    def blech(p, aussen=(0, 0, .10)):  # Dach und Verkleidung, dazwischen die Länge von aussen
        p = np.array(p, float)
        if np.cross(p, np.roll(p, -1, 0)).sum(0) @ aussen < 0:
            p = p[::-1]
        m.flaeche(p, HALLENDACH)
        m.flaeche(p[::-1] - aussen, DECKE)
    hoehe = lambda y: zf - neigung * abs(y - yf)
    # Dach mit Quergiebel über dem Durchgang
    for s in (1, -1):
        y, v, yk = yf + s * trauf, yf + (stirn if s > 0 else -vorn - .02), yf + s * (zf - kehle) / neigung
        for a, e, k in ((x0 + .15, mitte - b, mitte - b), (mitte + b, x1 - .15, mitte + b)):
            blech([(a, yf, zf), (e, yf, zf), (e, y, hoehe(y)), (a, y, hoehe(y))])
            blech([(k, yf, zf), (mitte, yf, zf), (k, yk, kehle)])
            blech([(mitte, yf, zf), (mitte, v, zf), (k, v, kehle), (k, yk, kehle)])
            blech([(k, yk, kehle), (k, v, kehle), (k, v, hoehe(v) - .1), (k, yk, kehle - .1)], (.015 * np.sign(k - mitte), 0, .02))
            l, u, z = k + .12 * np.sign(k - mitte), yk + s * .123 / neigung, kehle - .123  # Überstand der Traufe
            blech([(k, yk, kehle), (k, v, kehle), (l, v, z), (l, u, z)])
            blech([(l, u, z), (l, v, z), (l, v, z - .1), (l, u, z - .1)], (.01 * np.sign(k - mitte), 0, 0))
        for i in range(84):  # Stehfalze und Schneefang, innen die Fugen der Bretter
            a, o = 1.98 + .58 * i, yf + s * .06
            if abs(a - mitte) < b + .05:  # vor dem Quergiebel bleibt nur der Streifen über der Rinne
                o = yf + s * 3.57
            if x0 - .2 < a - .5 and a + .7 < x1 and (s > 0 or abs(a - mitte) > b + .05):
                mf.flaeche([(a - .045 * s, o, hoehe(o) + .02), (a + .045 * s, o, hoehe(o) + .02), (a + .045 * s, y, hoehe(y) + .02), (a - .045 * s, y, hoehe(y) + .02)], FALZ)
                if abs(a - mitte) < b + .05:
                    continue
                o, u = (yf + s * .1, zf - .22), (y - s * .75, hoehe(y) + .61)
                mf.flaeche([(a + .02 * s, *o), (a - .02 * s, *o), (a - .02 * s, *u), (a + .02 * s, *u)], '#5E3A26')
                doppelt(mf, [(a - .02, y - s * .24, hoehe(y) + .24), (a + .02, y - s * .24, hoehe(y) + .24), (a + .02, y - s * .24, hoehe(y) + .48), (a - .02, y - s * .24, hoehe(y) + .48)], FALZ)
        for o in (.6, 1.2, 1.8, 2.4):  # Stehfalze am Quergiebel, sie enden an der Kehle
            a = o * neigung * b / (zf - kehle)
            for q in (s, -s):
                mf.flaeche([(mitte + q * a, yf + s * o - q * .04, hoehe(yf + o) + .02), (mitte + q * a, yf + s * o + q * .04, hoehe(yf + o) + .02), (mitte, yf + s * o + q * .04, zf + .02), (mitte, yf + s * o - q * .04, zf + .02)], FALZ)
        for z in (.33, .46):
            for a, e in ((x0 + .7, mitte - b), (mitte + b, x1 - .7)):
                doppelt(mf, [(a, y - s * .24, hoehe(y) + z - .02), (e, y - s * .24, hoehe(y) + z - .02), (e, y - s * .24, hoehe(y) + z + .02), (a, y - s * .24, hoehe(y) + z + .02)], FALZ)
        # Rinne auf einer hellen Hohlkehle, sie läuft an der Straße auch unter dem Quergiebel durch
        R = Rahmen((0, yf + s * 3.92), (-s, 0))
        for a, e in ((x0 + .4, x1 - .4),) if s > 0 else ((x0 + .4, mitte - b), (mitte + b, x1 - .4)):
            quader(m, R, *sorted((-s * a, -s * e)), -.14, 0, 3.87, 4.01, RINNE, boden=True)
            m.flaeche([(a, yf + s * 3.46, 3.865), (a, yf + s * 3.82, 3.90), (e, yf + s * 3.82, 3.90), (e, yf + s * 3.46, 3.865)][::s], BETON)
    stange(m, (x0, yf, zf), (x1, yf, zf), .08, FALZ)
    stange(m, (mitte, yf - vorn, zf), (mitte, yf + 3.0, zf), .045, FALZ)
    # Zur Straße füllt ein Lattengitter den Quergiebel, davor läuft das Dach bis zur Rinne durch
    y, v = yf + trauf, yf + stirn - .1
    blech([(mitte - b, y, hoehe(y)), (mitte + b, y, hoehe(y)), (mitte + b, v, hoehe(v)), (mitte - b, v, hoehe(v))])
    G = versetzt(nord(yf + stirn), -mitte)
    rand = [(-2.54, 4.25), (2.54, 4.25), (2.54, 4.96), (2.68, 5.09), (0, 7.83), (-2.68, 5.09), (-2.54, 4.96)]
    trichter = [(-2.21, 4.37), (2.21, 4.37), (2.21, 5.21), (.25, 7.27), (-.25, 7.27), (-2.21, 5.21)]
    feld = [(-1.89, 4.49), (1.89, 4.49), (1.89, 5.05), (.22, 6.88), (-.22, 6.88), (-1.89, 5.05)]
    lochwand(m, G, rand, [trichter], .14, VERWAHRUNG)
    laibung(m, G, trichter, .14, feld, -.10, '#6F685E')
    for (a, z), (e, u) in zip(rand, rand[1:] + rand[:1]):
        if z > 5 and u > 5:  # hinter der Schräge liegt ein Streifen Blech etwas höher als das Dach
            m.flaeche([G.p(a, -.45, z), G.p(e, -.45, u), G.p(e, .14, u), G.p(a, .14, z)], HALLENDACH)
            m.flaeche([G.p(e, -.45, u), G.p(a, -.45, z), G.p(a, -.45, z - .12), G.p(e, -.45, u - .12)], HALLENDACH)
        else:
            m.flaeche([G.p(a, -.45, z), G.p(e, -.45, u), G.p(e, .14, u), G.p(a, .14, z)], VERWAHRUNG)
    blatt(m, G, feld, -.10, GITTERHOLZ)
    lochwand(m, Rahmen(G.p(0, -.12, 0)[:2], -G.u[:2]), rand, [], 0, GITTERHOLZ)
    for i in range(15):
        z = 4.59 + .152 * i
        w = 1.89 if z < 5.0 else .22 + (6.82 - z) * .912
        tafel(mf, G, -w, w, z, z + .06, -.05, '#6A6256')
    for i in range(-12, 13):
        tafel(mf, G, .155 * i - .03, .155 * i + .03, 4.49, min(6.88, 6.88 - (abs(.155 * i) - .19) * 1.096), -.07, '#5E574D')
    # Zur Kirche ist er offen und gibt den Blick auf das Portal frei, die Leibung ist aus hellerem Blech
    R = Rahmen((mitte, yf - vorn), (1, 0))
    for q in (-1, 1):
        for (a, z), (e, u), h in (((b, 3.855), (b, kehle), .08), ((b + .04, kehle), (0, zf + .02), .09)):
            da, dz = h * (z - u) / math.hypot(e - a, u - z), h * (e - a) / math.hypot(e - a, u - z)
            koerper(m, R, [(q * (a - da), z - dz), (q * (a + da), z + dz), (q * (e + da), u + dz), (q * (e - da), u - dz)][::-q], .14, .24, VERWAHRUNG)
        for p in ([(b - .14, 3.865), (b - .14, kehle - .06)], [(b - .14, kehle - .06), (0, zf - .30)]):
            (a, z), (e, u) = p
            doppelt(m, [R.p(q * a, -.24, z), R.p(q * a, .24, z), R.p(q * e, .24, u), R.p(q * e, -.24, u)], '#8E877D')
            doppelt(m, [R.p(q * a, -.24, z), R.p(q * (a + .16), -.24, z + (0 if a == e else .14)), R.p(q * (e + (.16 if a == e else 0)), -.24, u + (.06 if a == e else .2)), R.p(q * e, -.24, u)], FALZ)
    # Pfeiler: zur Straße eine schmale Rippe, dahinter hinter einer Nut der Block. In den Balken laufen sie ohne Absatz ein.
    links, rechts = PFEILER[4], PFEILER[5]
    for x in PFEILER:
        for s in (1, -1):
            quader(m, Rahmen((x, yf + s * vorn), (-s, 0)), -.21, .21, -.54, 0, FUSS, oben, BETON, deckel=False)
        for S, s in ((ost(x + .21), 1), (west(x - .21), -1)):
            tafel(mf, S, *sorted((s * (yf + vorn - .16), s * (yf + vorn - .12))), -1.2, 2.69, .015, NUT)
        for z0, z1 in ((2.70, 2.75), (2.96, 3.01)):
            quader(mf, nord(yf + vorn), -x - .23, -x + .23, -.10, .025, z0, z1, BETON, boden=True)
    for s, a, e, l, r in ((1, x0 + .4, x1 - .4, 0, 0), (-1, x0 + .4, links, 0, .55), (-1, rechts, x1 - .4, .55, 0)):  # l, r = Überstand am Durchgang
        R = Rahmen((0, yf + s * vorn), (-s, 0))
        t = lambda p, q, *n: quader(m, R, *sorted((-s * p, -s * q)), *n, BETON, boden=True)
        t(a - l, e + r, -.54, .05, oben, 3.71)
        t(a - l, e + r, -.54, .12, 3.71, 3.89)
        t(a, e, -.30, -.04, 2.70, unten)
    N, H = nord(yf + vorn - .20), nord(yf - vorn + .30)
    for p, q in zip(PFEILER, PFEILER[1:]):
        if p != links:  # im Durchgang fehlen Gitter und Sitze, dort sieht man bis zum Portal
            for R, a, e in ((N, -q, -p), (sued(yf + vorn - .20), p, q)):
                gitter(mf, R, a + .2, e - .2, unten, oben, .02, .30, True, .06)
            gitter(mf, H, -q + .2, -p - .2, unten, oben, .02, .24, True, .05)
            for x, k in ((p, 1), (q, -1)):
                sitz(m, sch, *sorted((x + k * .20, x + k * .57)), yf + 3.01, .48, .156 - .0046 * x, k)
    haltestelle(mf, nord(yf + vorn - .06), -(PFEILER[8] + PFEILER[9]) / 2)
    # Stirnseiten: Eckpfeiler aus Rippe und vorstehendem Block, Dreiecksgiebel aus Waschbeton mit Rautenfenster, darüber eine Zirbelnuss.
    # Zur Straße treten sie 0,3 m vor die Pfeilerreihe, der amtliche Umriss folgt der Reihe.
    for R, u in ((ost(x1), 1), (west(x0), -1)):
        S = versetzt(R, u * yf)
        for q in (-1, 1):
            quader(m, S, *sorted((q * 3.22, q * 3.69)), -.52, 0, FUSS, oben, BETON, deckel=False)
            quader(m, S, *sorted((q * 2.79, q * 3.22)), -.60, .14, FUSS, oben, BETON, deckel=False)
        quader(m, S, -.21, .21, -.60, .14, FUSS, oben, BETON, deckel=False)
        for a in (-3.005, 0, 3.005):
            for z0, z1 in ((2.72, 2.77), (2.96, 3.02), (3.54, 3.59)):
                quader(mf, S, a - .235, a + .235, .02, .165, z0, z1, BETON, boden=True)
        for a, n, z0, z1 in ((3.82, .15, oben - .02, 3.71), (3.87, .20, 3.71, 3.90)):
            quader(m, S, -a, a, -.54, n, z0, z1, BETON, boden=True)
        quader(m, S, -3.2, 3.2, -.30, .04, 2.79, 3.04, BETON, boden=True)
        sitz(m, sch, *((48.35, 50.05) if u > 0 else (3.47, 5.17)), yf, .72, .03 if u > 0 else .22)
        m.flaeche([S.p(-3.2, .19, 3.90), S.p(3.2, .19, 3.90), S.p(3.2, .06, 4.12), S.p(-3.2, .06, 4.12)], VERWAHRUNG)
        rahmen = [(-2.83, 4.11), (2.83, 4.11), (2.83, 4.35), (0, 7.22), (-2.83, 4.35)]
        feld = [(-2.76, 4.11), (2.76, 4.11), (2.76, 4.30), (0, 7.10), (-2.76, 4.30)]
        aussen = [(-3.24, 3.92), (3.24, 3.92), (3.24, 4.47), (.17, 7.68), (-.17, 7.68), (-3.24, 4.47)]
        lochwand(m, S, aussen, [rahmen], .05, BETON)
        laibung(m, S, rahmen, .05, feld, -.04, BETON)
        w = Wand(m, mf, S, -.04)
        spitzen = [(.30, 6.61), (0, 6.91), (-.30, 6.61), (0, 6.31)]
        raute = [(p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t) for p, q in zip(spitzen, spitzen[1:] + spitzen[:1]) for t in (.2, .8)]
        w.loch(raute, .14, BETON, innen=DUNKEL)
        lochwand(m, w.R, [(.45, 6.61), (0, 7.06), (-.45, 6.61), (0, 6.16)], [raute], .015, BETON)
        for q in (-1, 1):
            for t in (-.07, .07):
                band(mf, w.R, [(q * (-t - .145), 6.61 + t - .15), (q * (.145 - t), 6.61 + t + .15)][::q], .04, -.09, FALZ)
        w.zu(feld, WASCHBETON)
        blatt(m, Rahmen(S.p(0, -.24, 0)[:2], -S.u[:2]), aussen, 0, WASCHBETON)
        koerper(m, S, [(-.17, 7.65), (.17, 7.65), (.265, 7.90), (-.265, 7.90)], -.35, .30, VERWAHRUNG)
        for q in (-1, 1):
            for u0, u1, n0, n1 in ((7.65, 4.38, -.24, .30), (7.42, 4.54, -.35, -.24)):  # hinten schließt es über der Verkleidung an
                koerper(m, S, [(q * .17, u0), (q * 3.22, u1), (q * 3.405, 4.735), (q * .265, 7.90)][::q], n0, n1, VERWAHRUNG)
            # Kasten am Fuß des Giebels, er schließt die Dachrinne ab
            for a, e, n0, n1, z0, z1, farbe in ((3.14, 3.70, -.45, .28, 3.92, 4.41, '#6C6D66'), (3.12, 3.82, -.46, .30, 4.41, 4.51, VERWAHRUNG), (3.09, 3.93, -.47, .33, 4.51, 4.74, VERWAHRUNG)):
                quader(m, S, *sorted((q * a, q * e)), n0, n1, z0, z1, farbe, boden=True)
        for a, n0, n1, z0, z1, farbe in ((.205, -.46, .20, 7.67, 8.15, '#6C6D66'), (.26, -.52, .25, 8.15, 8.23, VERWAHRUNG), (.32, -.59, .30, 8.23, 8.31, VERWAHRUNG)):
            quader(m, S, -a, a, n0, n1, z0, z1, farbe, boden=True)
        x, y, _ = S.p(0, -.13, 0)
        zapfen(m, x, y, 8.31, '#717875')
        x, y, _ = S.p(u * 3.57, -.10, 0)  # Halter der Oberleitung und Fallrohr an der Straßenecke
        stange(mf, (x, y, 4.74), (x, y, 5.43), .055, '#4E5A52')
        drehkoerper(mf, x, y, [(.09, 5.43), (.11, 5.50), (.06, 5.58), (0, 5.62)], 6, '#6E3B34')
        x, y, _ = S.p(u * 3.44, -.58, 0)
        stange(m, (x, y, FUSS), (x, y, 3.885), .055, RINNE)
    # Ladenzeile an der Kirchenwand, die Dächer greifen in die Wand
    for a, e in ((3.40, 22.29), (26.51, 50.11)):
        w = Wand(m, mf, nord(13.95))
        for p, q in zip(PFEILER, PFEILER[1:]):
            c, l = (p + q) / 2, 3.6
            if a - .5 < p and q < e + .6:
                w.loch(rechteck(-c, l, .12, 2.30), .25, FALZ)
                for i in range(1, 4):
                    tafel(mf, w.R, -c - l / 2 + l * i / 4 - .035, -c - l / 2 + l * i / 4 + .035, .12, 2.30, -.2, LADENHOLZ)
                tafel(mf, w.R, -c - l / 2, -c + l / 2, 1.88, 1.95, -.19, LADENHOLZ)
        w.zu([(-e, FUSS), (-a, FUSS), (-a, 2.94), (-e, 2.94)], LADENHOLZ)
        dachlinie = [(11.6, 2.68), (12.2, 2.68), (12.57, 2.94), (13.95, 2.94)] if e > 50 else [(11.6, 2.94), (13.95, 2.94)]
        for (y0, z0), (y1, z1) in zip(dachlinie, dachlinie[1:]):
            m.flaeche([(a, y0, z0), (e, y0, z0), (e, y1, z1), (a, y1, z1)], BLECH)
        for R, u in ((ost(e), [11.6, 13.95]), (west(a), [-13.95, -11.6])):
            if R.n[0] > 0 and e > 50:  # Blechattika am freien Ende, sie folgt dem Dach
                tafel(m, R, *u, FUSS, 2.05, 0, PUTZ)
                for umriss in ([(11.73, 2.0), (12.2, 2.0), (12.2, 2.70), (11.73, 2.70)], [(12.2, 2.0), (13.95, 2.0), (13.95, 2.96), (12.57, 2.96), (12.2, 2.70)]):
                    koerper(m, R, umriss, -.12, .08, '#5A5C58')
                continue
            tafel(m, R, *u, FUSS, 2.94, 0, PUTZ)
            quader(m, R, *u, -.12, .08, 2.92, 3.06, RINNE, boden=True)
    for n, i in zip((m, mf, sch), anfang):  # im Netz stehen Osten, Höhe, Süden
        n.v[i:] = [(x, z, t - .005 * (x1 - x)) for x, z, t in n.v[i:]]
    return sch


def zapfen(m, x, y, z, farbe, k=10):
    """Zirbelnuss, das Augsburger Stadtzeichen. Die Ringe sind gegeneinander verdreht, so entstehen Schuppen."""
    drehkoerper(m, x, y, [(.155, z), (.115, z + .07), (.095, z + .16), (.10, z + .24)], k, farbe)
    ringe = [[(x + r * math.cos(w), y + r * math.sin(w), z + h) for w in (math.pi * (2 * i + j % 2) / k for i in range(k + 1))]
             for j, (r, h) in enumerate(((.10, .24), (.19, .30), (.236, .41), (.246, .53), (.222, .66), (.165, .78), (.085, .87), (0, .91)))]
    for j, (u, o) in enumerate(zip(ringe, ringe[1:])):
        for i in range(k):
            m.flaeche([u[i], u[i + 1], o[i + j % 2]], farbe)
            if j < len(ringe) - 2:
                m.flaeche([o[i], u[i + 1 - j % 2], o[i + 1]], farbe)


def sitz(m, sch, xa, xe, y, tief, z, seite=0):
    """Holzplatte auf zwei Stufen aus Beton. seite = wohin sie am Pfeiler auskragt, 0 = freie Bank auf zwei Füßen. sch hält Passanten fern."""
    R = nord(y)
    def stein(rand, z0, z1, farbe=BETON, a=xa, e=xe):
        a, e = a + rand * (seite < 1), e - rand * (seite > -1)
        quader(m, R, -e, -a, rand * .8 - tief / 2, tief / 2 - rand * .8, z0, z1, farbe, boden=True)
    stein(0, z - .05, z, '#BFA583')
    stein(.04, z - .135, z - .05)
    stein(.11, z - .20, z - .135)
    if seite:
        stein(.12, FUSS, z - .20)
    else:
        for a in (xa + .03, xe - .57):
            stein(.12, FUSS, z - .20, a=a, e=a + .54)
    for t in (tief / 2, .01):  # die Wand in der Mitte verhindert, dass jemand in der Bank steht, ohne die äußeren zu berühren
        quader(sch, R, -xe, -xa, -t, t, FUSS, z + 1.0, DUNKEL)


# Buchstaben als Striche, die Grundlinie liegt bei 2
KLEIN = {'M': '0208 0824 2448 4842', 'o': '0232 3236 3606 0602', 'r': '0206 0526', 'i': '1216 1718', 't': '1218 0626', 'z': '0636 3602 0232', 'p': '0006 0636 3632 3202', 'l': '1218', 'a': '0636 3632 3202 0204 0434'}


def haltestelle(mf, R, a):
    """Das grüne Schild der Haltestelle im Gitterfeld"""
    quader(mf, R, a - .98, a + .98, -.06, 0, 3.11, 3.53, '#C9D2CB', boden=True)
    tafel(mf, R, a - .95, a + .95, 3.14, 3.50, .015, '#27583F')
    scheibe(mf, R, a - .72, 3.32, .125, .03, '#E3B23C', 12)
    for x in (-.755, -.685):
        tafel(mf, R, a + x - .012, a + x + .012, 3.25, 3.39, .045, '#27583F')
    tafel(mf, R, a - .755, a - .685, 3.308, 3.332, .045, '#27583F')
    x, e = a - .44, .034
    for b in 'Moritzplatz':
        for i, j, k, l in ([int(q) for q in s] for s in KLEIN[b].split()):
            band(mf, R, [(x + i * e * .85, 3.155 + j * e), (x + k * e * .85, 3.155 + l * e)], .026, .03, '#EDF1EC')
        x += e * .85 * {'M': 5.6, 'i': 2.9, 'l': 2.9, 'r': 3.4, 't': 3.4}.get(b, 4.5)


def nordportal(w, mf, m, st):
    """Barockes Portal von 1908: Säulen, gesprengter Giebel, Heiliger vor einem ovalen Fenster. w = Nordwand"""
    c = -24.40
    R = versetzt(w.R, c)
    w.loch(schieben(c, bogenrund(2.0, .35, 3.52, 12)), .42, PORTAL, innen=PORTALTUER)
    w.loch(schieben(c, oval(1.76, 2.30, 6.28, 18)), .42, PUTZ)
    w.bogenring(c, 2.0, .35, 3.52, .24, .10, PORTAL)
    lochwand(m, R, rechteck(0, 3.46, .35, 4.12), [bogenrund(2.0, .35, 3.52, 12)], .02, PORTAL)  # Stein hinter den Säulen
    T = versetzt(R, 0, -.42)
    for x in (-.29, .29):
        tafel(mf, T, x - .02, x + .02, 5.2, 7.38, .02, EISEN)
    for z in (5.75, 6.55):
        tafel(mf, T, -.84, .84, z - .02, z + .02, .035, EISEN)
    tafel(mf, T, -.015, .015, .35, 2.52, .02, DUNKEL)
    tafel(mf, T, -1.0, 1.0, 2.50, 2.54, .025, DUNKEL)
    bronze = ('#2D302C', '#474C46', '#3A3F39')
    gestalten(mf, T, [(-.27, 2.57), (.36, 2.57), (.42, 2.68), (.42, 2.86), (.30, 3.03), (.13, 3.17), (0, 3.19), (-.17, 3.10), (-.35, 3.0), (-.365, 2.81)], .05, bronze, .2)
    for q in (-1, 1):
        gestalten(mf, T, [(q * x, z) for x, z in ((.477, 2.47), (.62, 2.44), (.725, 2.33), (.716, 2.13), (.667, 2.06), (.658, 1.95), (.61, 1.81), (.49, 1.66), (.447, 1.57), (.39, 1.49), (.27, 1.49), (.243, 1.54), (.257, 1.61), (.374, 1.72), (.395, 1.81), (.33, 2.04), (.325, 2.36))], .05, bronze, .2)
        # Säule auf Sockel mit ionischem Kapitell
        x, y, _ = R.p(q * 1.50, .22, 0)
        quader(m, R, q * 1.50 - .27, q * 1.50 + .27, 0, .48, .0, .92, PORTAL)
        drehkoerper(m, x, y, [(.24, .92), (.24, 1.0), (.185, 1.08), (.18, 2.0), (.155, 3.42)], 20, PORTAL)
        quader(m, R, q * 1.50 - .23, q * 1.50 + .23, .0, .44, 3.42, 3.58, PORTAL, boden=True)
        for t in (-.2, .2):
            stange(mf, R.p(q * 1.5 + t, .04, 3.44), R.p(q * 1.5 + t, .47, 3.44), .085, PORTAL)
        quader(m, R, q * 1.50 - .20, q * 1.50 + .20, 0, .38, 3.58, 4.14, PORTAL)
        quader(m, R, *sorted((q * 1.22, q * 1.30)), 0, .14, .35, 3.6, PORTAL)
        # geschwungenes Giebelstück
        g = [(2.10, 4.58), (2.06, 4.72), (1.78, 4.90), (1.62, 5.22), (1.42, 5.58), (1.14, 5.76), (.88, 5.72), (.78, 5.58), (.80, 5.02), (.62, 4.80), (.60, 4.58)]
        relief(m, R, [(q * x, z) for x, z in g], .36, PORTAL)
        wulst(mf, versetzt(R, 0, .30), [(q * x, z) for x, z in ((2.10, 4.70), (1.80, 4.92), (1.64, 5.24), (1.43, 5.61), (1.14, 5.79), (.86, 5.74))], .10, .14, '#C1B6A0')
    lochwand(m, R, [(-1.32, 3.0), (-1.24, 3.0)] + [(1.24 * math.cos(math.pi * (1 - i / 10)), 2.52 + 1.24 * math.sin(math.pi * (1 - i / 10))) for i in range(1, 10)] + [(1.24, 3.0), (1.32, 3.0), (1.32, 4.14), (-1.32, 4.14)], [], .10, PORTAL)
    relief(mf, versetzt(R, 0, .10), [(-.52, 3.98), (-.60, 3.74), (-.38, 3.48), (0, 3.40), (.38, 3.48), (.60, 3.74), (.52, 3.98), (.24, 4.12), (-.24, 4.12)], .14, '#C1B6A0')
    simsstueck(m, R, -2.08, 2.08, [(0, 4.10), (.34, 4.14), (.36, 4.28), (.52, 4.40), (.54, 4.56), (0, 4.62)], PORTAL)
    # Standbild
    x, y, _ = R.p(0, .24, 0)
    quader(mf, R, -.42, .42, 0, .46, 4.6, 5.02, PORTAL)
    stein = '#E2DACB'
    drehkoerper(mf, x, y, [(.30, 5.02), (.27, 5.3), (.22, 5.8), (.26, 6.15), (.27, 6.38), (.10, 6.50), (.08, 6.56)], 16, stein)
    kugel(mf, x, y, 6.70, .135, stein, 8, 6, 1.2)
    for p, q, r in (((-.24, .1, 6.32), (-.36, .24, 5.98), .07), ((-.36, .24, 5.98), (-.30, .32, 6.45), .06), ((.25, .1, 6.32), (.36, .22, 5.96), .07), ((.36, .22, 5.96), (.10, .34, 6.02), .06), ((-.34, .34, 5.05), (-.28, .34, 6.95), .025)):
        stange(mf, R.p(*p), R.p(*q), r, stein)
    for i, a in enumerate((-.18, 0, .17)):
        stange(mf, R.p(a, .47, 5.05), R.p(a * .7, .42, 6.1 - .1 * i), .035, '#CFC6B5')
    # vier Stufen
    n0 = 0.
    for n1, z in ((.65, .35), (.97, .2025), (1.29, .055), (1.61, -.0925)):
        quader(st, R, -1.85, 1.85, n0, n1, FUSS, z, '#B9B3A6')
        n0 = n1
    rampe(m, R, 1.85, [(1.95, -.34), (1.61, -.245), (1.29, -.10), (.97, .048), (.65, .195), (.33, .342), (0, .342)], '#B9B3A6')
    for q in (-1, 1):
        for n, z in ((.12, .35), (1.45, -.09)):
            stange(mf, R.p(q * 1.62, n, z), R.p(q * 1.62, n, z + .92), .025, EISEN)
        stange(mf, R.p(q * 1.62, .12, 1.27), R.p(q * 1.62, 1.45, .83), .025, EISEN)
    # Laterne im Durchgang
    lx, ly, _ = R.p(0, 5.4, 0)
    stange(mf, (lx, ly, 4.7), (lx, ly, 7.6), .02, FALZ)
    drehkoerper(mf, lx, ly, [(0, 3.70), (.24, 3.72), (.30, 3.78), (.36, 4.42), (.40, 4.46), (.12, 4.72), (0, 4.74)], 6, FALZ, 0, [FALZ, FALZ, '#E9E2C8', FALZ, FALZ, FALZ])


# ---------------------------------------------------------------- Läden am Chor
def laeden(m, f):
    mf = f['laden']
    # Orange, Ecke Maximilianstraße: Vordach aus Blech über der ganzen Front
    w = Wand(m, mf, ost(69.84))
    for a, b in ((-7.18, -5.90), (-5.63, -4.29), (-4.06, -3.26), (-1.70, -.59), (-.32, .78), (1.02, 2.28)):
        w.loch(rechteck((a + b) / 2, b - a, .52, 2.52), .2, '#6F7579')
    w.loch(rechteck(-2.52, .98, -.42, 2.52), .12, '#6F7579')  # dahinter steht der Strebepfeiler
    w.zu([(-7.64, FUSS), (2.72, FUSS), (2.72, 3.95), (-7.64, 3.95)], ORANGE)
    lochwand(m, w.R, [(-7.34, -.6), (2.40, -.6), (2.40, 2.80), (-7.34, 2.80)], w.loecher, .04, '#7B8286')
    p = w.R.p
    a, b = -7.40, 2.42
    m.flaeche([p(a, .62, 2.80), p(b, .62, 2.80), p(b, .03, 3.12), p(a, .03, 3.12)], '#A9B0B2')
    m.flaeche([p(a, .62, 2.70), p(b, .62, 2.70), p(b, .62, 2.80), p(a, .62, 2.80)], '#A9B0B2')
    m.flaeche([p(a, .03, 2.70), p(b, .03, 2.70), p(b, .62, 2.70), p(a, .62, 2.70)], '#6F7579')
    for x, q in ((a, -1), (b, 1)):
        m.flaeche([p(x, .62, 2.70), p(x, .03, 2.70), p(x, .03, 3.12), p(x, .62, 2.80)][::q], '#A9B0B2')
    tafel(m, sued(-7.60), 60.4, 69.84, FUSS, 3.95, 0, ORANGE)
    tafel(m, nord(2.72), -69.84, -68.3, FUSS, 3.95, 0, ORANGE)
    grau = '#7C8280'
    for q in ([(70.0, -7.78, 3.95), (70.0, 2.78, 3.95), (68.35, 2.36, 5.12), (68.10, -1.85, 5.12)], [(70.0, -7.78, 3.95), (68.10, -1.85, 5.12), (65.15, -4.66, 5.20)], [(60.41, -7.78, 3.95), (70.0, -7.78, 3.95), (65.15, -4.66, 5.20), (60.41, -4.86, 5.20)]):
        dach(m, q, grau)
    traufblech = [(60.41, -7.78), (70.0, -7.78), (70.0, 2.78)]
    profilzug(m, traufblech, [(-.18, 3.82), (.05, 3.82), (.05, 3.97), (-.05, 3.98)], RINNE)
    for y in np.arange(-1.8, 2.6, .8):
        stange(mf, (69.95, y, 3.99), (68.25, y, 5.09), .02, FALZ)
    for x in np.arange(61.2, 69.5, .8):
        o = -4.8 if x < 65.2 else -7.78 + (70.0 - x) * .645
        stange(mf, (x, -7.75, 3.99), (x, o, 3.97 + (o + 7.78) * .402), .02, FALZ)
    # Tor in der Lücke zum Nachbarhaus
    G = ost(69.70)
    quader(m, G, -7.95, -7.60, -.3, 0, FUSS, 2.35, '#C49A95')
    quader(m, G, -11.0, -7.95, -.06, 0, FUSS, 1.95, '#D9D8D2')
    for i in range(16):
        a = -10.95 + i * .2
        band(mf, G, [(a, -.35), (a + .05, .3), (a - .04, .9), (a + .05, 1.5), (a, 1.92)], .06, .02, '#8F938F')
    rot(m, mf)
    gruen(m, mf)


def mosaik(mf, R, c, z0, z1, art):
    """Goldmosaik aus ungleichen Steinen, darin ein Ring, ein Stern oder eine Scheibe aus hellem Stein"""
    zufall, b, h = np.random.default_rng(art), .83, z1 - z0
    for k in range(10):
        x = np.r_[0, np.cumsum(zufall.uniform(.6, 1.4, 9))]
        x *= b / x[-1]
        for l, r in zip(x, x[1:]):
            u, v = (l + r) / b - 1, ((k + .5) / 5 - 1) * h / b
            hell = [abs(math.hypot(u, v) - .55) < .12, abs(u) + abs(v) < .35, math.hypot(u, v - .5) < .3][art % 3] or abs(u) > .75 and k in (0, 9)
            farbe = zufall.choice(['#EFE9DC', '#D9C98F', '#D9C98F'] if hell else ['#D3A743', '#C6922F', '#DDB95C', '#B5873A', '#CDA24C', '#A9803A', '#D9C98F'])
            tafel(mf, R, c - b / 2 + l, c - b / 2 + r, z0 + h * k / 10, z0 + h * (k + 1) / 10, .035, farbe)


def rot(m, mf):
    """Rotes Eckhaus: achteckiger Erker mit gewelltem Rand, die Felder aus Goldmosaik"""
    ecke, ende, oben = (69.77, 8.39), (64.39, 9.54), 5.05
    O, l = wand((69.77, 2.72), ecke)
    w = Wand(m, mf, O)
    fenster(w, 1.29, .84, 3.35, 4.36, (2, 1), .16, PETROL, LADENROT)
    w.zu([(0, FUSS), (l, FUSS), (l, oben), (0, oben)], LADENROT)
    for a, e in ((2.30, 3.74), (3.92, 5.40)):  # Schaukästen
        quader(m, O, a, e, 0, .20, .52, 1.56, PETROL, boden=True)
        for i in range(3):
            tafel(mf, O, a + .05 + (e - a) * i / 3, a - .05 + (e - a) * (i + 1) / 3, .62, 1.46, .215, GLAS)
        markise(m, O, a - .04, e + .04, 1.98, 1.50, .55)
    R, l = wand(ecke, ende)
    w = Wand(m, mf, R)
    fenster(w, 3.43, .89, 3.30, 4.32, (2, 1), .16, PETROL, LADENROT)
    for a, e, k in ((.60, 1.85, 2), (2.08, 3.40, 3), (3.72, 4.97, 3)):  # Ladentür und Glastüren des Cafés
        w.loch(rechteck((a + e) / 2, e - a, -.70, 1.62), .18, PETROL)
        for i in range(1, k):
            tafel(mf, R, a + (e - a) * i / k - .035, a + (e - a) * i / k + .035, -.70, 1.62, -.15, PETROL)
        for z in (.44, 1.55):
            tafel(mf, R, a, e, z, z + .07, -.135, PETROL)
    w.zu([(0, FUSS), (l, FUSS), (l, oben), (0, oben)], LADENROT)
    quader(m, R, .55, 2.0, 0, .14, 1.66, 1.96, PETROL, boden=True)
    markise(m, R, 2.06, 5.18, 2.10, 1.93, .95)
    for S, a in ((O, 5.67 - .12), (R, .36)):
        quader(mf, S, a - .11, a + .11, 0, .03, .86, 1.24, PETROL, boden=True)
        tafel(mf, S, a - .08, a + .08, .90, 1.20, .045, '#E4DCCB')
    stange(mf, (64.47, 9.59, -.6), (64.47, 9.59, 4.95), .045, '#54403A')
    for zug in ([(69.77, 2.72), (69.77, 6.35)], [(67.66, 8.84), ende]):  # am Erker unterbrochen
        profilzug(m, zug, [(-.05, 4.90), (.16, 4.92), (.16, 5.06), (-.05, 5.08)], RINNE)
    # Dach steigt zur Chorwand
    a, b, c = (64.39, 5.04, 6.35), (65.25, 5.04, 6.35), (68.40, 2.38, 6.10)
    p, q, r, s, t = ((x, y, 5.07) for x, y in ((69.92, 2.60), (69.92, 6.30), (69.70, 8.36), (67.55, 9.03), (64.39, 9.69)))
    for e in ([p, q, c], [q, r, c], [r, b, c], [r, s, b], [s, t, a, b]):
        dach(m, e, LADENDACH)
    m.flaeche([(69.77, 2.72, 4.8), (69.77, 2.72, 5.07), (68.4, 2.38, 6.10), (68.4, 2.38, 4.8)], LADENROT)
    # Erker
    cx, cy, r, d = 68.44, 7.40, 1.80, math.radians(-2.95)
    zug = [(cx + r * math.cos(d + math.pi * k / 4 + math.pi / 8), cy + r * math.sin(d + math.pi * k / 4 + math.pi / 8)) for k in range(-2, 5)]
    for i, (p, q) in enumerate(zip(zug, zug[1:])):
        R, l = wand(p, q)
        c = l / 2
        knopf = [(.26 * math.cos(t), 5.95 + .25 * math.sin(t)) for t in (0, .4, .8, 1.2, 1.57)]
        welle = [(0, 6.20)] + knopf[::-1][1:] + [(.24, 5.85), (.42, 5.74), (c, 5.68), (l - .42, 5.74), (l - .24, 5.85)] + [(l - x, z) for x, z in knopf[:-1]] + [(l, 6.20)]
        w = Wand(m, mf, R)
        fenster(w, c, .84, 3.33, 4.33, (2, 1), .16, PETROL, LADENROT)
        w.zu([(0, 2.22), (l, 2.22)] + welle[::-1], LADENROT)
        H = Rahmen(q, (p[0] - q[0], p[1] - q[1]))
        lochwand(m, H, [(l - x, z) for x, z in [(0, 4.9), (l, 4.9)] + welle[::-1]][::-1], [], .12, KUPFER)
        krone(m, R, welle, -.12, 0, '#5E7F74')
        for k, (z0, z1) in enumerate(((4.43, 5.47), (2.36, 3.25))):
            tafel(m, R, c - .415, c + .415, z0, z1, .02, '#CDA24C')
            mosaik(mf, R, c, z0, z1, 3 * i + k + 1)
        quader(m, R, -.03, l + .03, -.12, .07, 2.14, 2.22, PETROL, boden=True)
    m.flaeche([(*p, 2.18) for p in zug[::-1]], LADENROT)
    m.flaeche([(*p, 5.09) for p in zug], LADENDACH)
    quader(m, nord(6.88), -65.77, -64.91, -.93, 0, 5.2, 6.52, '#3C3F41')  # Lüftungskasten
    quader(m, nord(6.88), -65.81, -64.87, -.97, .04, 6.52, 6.58, '#4A4D4F', boden=True)
    for z in np.arange(5.78, 6.42, .11):
        tafel(mf, ost(65.77), 6.05, 6.78, z, z + .05, .02, '#8B8F90')


def markise(m, R, a0, a1, z0, z1, t=.75, farbe=PETROL, unten='#173B3E'):
    p = R.p
    m.flaeche([p(a0, t, z1), p(a1, t, z1), p(a1, .02, z0), p(a0, .02, z0)], farbe)
    m.flaeche([p(a0, .02, z0), p(a1, .02, z0), p(a1, t, z1), p(a0, t, z1)], unten)
    doppelt(m, [p(a0, t, z1 - .16), p(a1, t, z1 - .16), p(a1, t, z1), p(a0, t, z1)], farbe)
    for a in (a0, a1):
        doppelt(m, [p(a, .02, z1), p(a, t, z1), p(a, .02, z0)], farbe)


def gruen(m, mf):
    """Graugrüner Ladenbau am Fuß des Chors mit sechs kleinen Fenstern"""
    R, l = wand((64.39, 9.54), (51.46, 9.06))
    w = Wand(m, mf, R)
    for a in (1.38, 3.06, 4.80, 6.49, 8.18, 9.87):
        fenster(w, a, .80, 3.23, 4.21, (2, 1), .14, WEISS, '#A3AEA4')
        lochwand(m, R, rechteck(a, 1.10, 3.04, 4.35), [rechteck(a, .80, 3.23, 4.21)], .02, '#A3AEA4')
        kasten(mf, R, a - .47, a + .47, 0, .08, 3.14, 3.22, FALZ)
    for a, e, z, k in ((.76, 3.13, -.60, 3), (4.20, 5.15, .30, 2), (6.08, 7.18, .30, 2), (7.79, 8.75, -.60, 2), (9.47, 10.50, .30, 2)):
        w.loch(rechteck((a + e) / 2, e - a, z, 1.87), .22, FALZ)
        for i in range(1, k):
            tafel(mf, R, a + (e - a) * i / k - .04, a + (e - a) * i / k + .04, z, 1.87, -.18, FALZ)
    tuer = schieben(11.93, bogenrund(.74, -.60, 2.36, 6))
    w.loch(tuer, .20, LADENGRUEN, innen='#4A3328')
    tafel(mf, R, 11.56, 12.30, 1.86, 1.94, -.17, '#33231B')
    w.zu([(0, FUSS), (l, FUSS), (l, 5.05), (0, 5.05)], LADENGRUEN)
    markise(m, R, .30, 3.20, 2.34, 2.22, .70, '#565B5A', '#3E4241')
    for a, e in ((4.12, 7.70), (7.78, 11.45)):
        markise(m, R, a, e, 2.40, 2.16, .95, '#D5D1C6', '#A9A69C')
    profilzug(m, [(64.39, 9.54), (51.46, 9.06)], [(-.05, 4.90), (.16, 4.92), (.16, 5.06), (-.05, 5.08)], RINNE)
    o1, o2 = (64.45, 5.04, 6.35), (53.8, 5.04, 6.35)
    dach(m, [(64.45, 9.70, 5.06), (53.8, 9.31, 5.06), o2, o1], LADENDACH)
    dach(m, [(53.8, 9.31, 5.06), (51.35, 9.21, 5.06), (51.35, 7.95, 5.46), (53.8, 7.95, 5.50)], LADENDACH)
    for i in range(1, 14):
        x = 64.45 - i * .82
        stange(mf, (x, 9.70 - i * .03, 5.09), (x, 5.04, 6.38), .022, '#5E6B5E')
    for x, y in ((64.32, 5.60), (55.32, 5.55)):  # Schornsteine an der Chorwand mit Satteldächlein
        S = versetzt(nord(y), -x)
        quader(m, S, -.25, .25, 5.0 - y, 0, 5.6, 8.30, '#9FAFA0')
        for z in (7.33, 7.86):
            quader(m, S, -.27, .27, 5.0 - y, .02, z, z + .05, '#B4C1B3', boden=True)
        for q in (-1, 1):
            dach(m, [(x, 5.0, 8.57), (x, y + .10, 8.57), (x + q * .33, y + .10, 8.30), (x + q * .33, 5.0, 8.30)])
        blatt(m, S, [(-.25, 8.30), (.25, 8.30), (0, 8.53)], 0, '#9FAFA0')
        tafel(m, S, -.07, .07, 7.95, 8.20, .015, DUNKEL)
        tafel(m, S, -.21, .24, 5.6, 7.18, .03, '#66736A')
        tafel(mf, S, -.13, .09, 5.75, 7.10, .045, DUNKEL)
    quader(m, nord(6.55), -54.82, -54.52, -.30, 0, 5.7, 6.20, '#8E938F')


def suedwestladen(m, f):
    """Ladenvorbau rechts neben der Westfront, dahinter ein höherer Anbau mit Dachterrasse. Das dritte Schaufenster ist auf keinem Foto zu sehen."""
    mf, z1 = f['west'], 4.78
    w = Wand(m, mf, west(.23))
    w.loch(rechteck(6.785, 1.09, .3, 3.51), .3, innen=LADENHOLZ)
    kasten(m, w.R, 6.24, 7.33, -.3, -.05, .3, 3.0, GITTERHOLZ)
    stange(mf, w.R.p(7.18, .02, .90), w.R.p(7.18, .02, 2.65), .02, DECKE)
    for a in (7.80, 10.42, 13.04):
        w.loch(rechteck(a + 1.095, 2.19, .3, 3.51), .3, FALZ)
        for z in ((.3, .95), (2.97, 3.51)):
            tafel(m, w.R, a, a + 2.19, *z, -.27, FALZ)
    w.zu([(5.80, FUSS), (17.33, FUSS), (17.33, z1 - .05), (5.80, z1 - .05)])
    kasten(m, w.R, 5.80, 17.36, -.25, .10, z1 - .10, z1, RINNE)
    # Attika, das Dach liegt nach dem Oberflächenmodell tiefer
    tafel(m, ost(.48), -17.33, -5.80, 4.3, z1, 0, PUTZ)
    m.flaeche([(.48, -17.33, 4.34), (2.78, -17.33, 4.34), (2.78, -5.8, 4.34), (.48, -5.8, 4.34)], BLECH)
    tafel(m, sued(-17.33), .23, 2.78, FUSS, z1, 0, PUTZ)
    # Anbau, die Mauerkrone aus Ziegeln steht über die Dachterrasse
    tafel(m, west(2.76), 12.08, 17.35, 4.3, 9.12, 0, PUTZ)
    tafel(m, sued(-17.35), 2.76, 6.18, FUSS, 9.0, 0, PUTZ)
    tafel(m, ost(6.18), -17.35, -15.41, FUSS, 9.0, 0, PUTZ)
    m.flaeche([(2.9, -17.35, 9.0), (6.18, -17.35, 9.0), (6.18, -12.08, 9.0), (2.9, -12.08, 9.0)], BLECH)
    kasten(m, west(2.76), 12.08, 17.35, -.18, .06, 9.10, 9.22, KAPPE)
    tafel(m, ost(2.94), -17.35, -12.08, 8.98, 9.22, 0, KAPPE)
    for z in (9.10, 9.86):
        stange(mf, (3.6, -12.2, z), (3.6, -17.3, z), .02, FALZ)
    for y in np.arange(-17.3, -12.1, .28):
        stange(mf, (3.6, y, 9.0), (3.6, y, 9.86), .012, FALZ)


# ---------------------------------------------------------------- alles zusammen
def moritz():
    m, st = Netz(), Netz()
    f = {k: Netz() for k in ('west', 'nord', 'chor', 'sued', 'turm', 'laden', 'halle')}
    westfront(m, f)
    portalstufen(m, st)
    langhaus(m, f)
    chor(m, f)
    dach_kirche(m)
    treppenturm(m, f)
    seitenschiff_nord(m, f, st)
    suedseite(m, f)
    turm(m, f)
    sch = halle(m, f)
    laeden(m, f)
    suedwestladen(m, f)
    c, s = math.cos(DREHUNG), math.sin(DREHUNG)  # aus Achskoordinaten nach Osten und Norden drehen
    for n in (m, st, sch, *f.values()):
        n.v = [(URSPRUNG[0] + x * c - y * s, z - FUSS, -(URSPRUNG[1] + x * s + y * c)) for x, z, y in ((x, z, -t) for x, z, t in n.v)]
        n.n = [(x * c - y * s, z, -(x * s + y * c)) for x, z, y in ((x, z, -t) for x, z, t in n.n)]
    return {'Moritz': {'Stein': m}, 'Moritz_figuren': {'Stein': st}, 'Moritz_scheu': {'Stein': sch}, **{f'Moritz_{k}_fein': {'Stein': n} for k, n in f.items()}}
