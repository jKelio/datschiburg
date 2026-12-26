"""Zeughaus (Elias Holl und Joseph Heintz, 1602 bis 1607). Die Michaelsgruppe über dem Portal baut michael.py in Blender.

Grundriss, Dächer und Treppenturm nach dem amtlichen Gebäudemodell. Die Schauseite ist an drei entzerrten Fotos von 2019 bis 2024
ausgemessen, der Südgiebel an einem Foto der Zeuggasse von 2010, die Hofseiten an Fotos von 1891 und 2024, die Gauben im Luftbild.
Den Südgiebel über dem dritten Gesims zeigt kein freies Foto, dort gilt der Umriss aus dem Oberflächenmodell. Auch für Nord- und
Westseite fehlen Fotos, ihre Fenster folgen der Hofseite.

An jeder Wand zählt a ab der Mitte oder ab dem Anfang der Wand, von außen gesehen nach rechts, n nach außen und z über dem Rathausplatz."""
import shapely.affinity
from kirche import *
from rathaus import STRICHE, kante, kasten, profilzug, rechteck, schieben, simsstueck

FUSS = .4  # tiefer als das Gelände an jeder Wand
PUTZ, HOFPUTZ, GRAU, FUGE, BLECH = '#FFFBF1', '#EBDDC4', '#BAB8B5', '#7C7A79', '#5E6062'  # die Schauseite liegt im Spiel immer im Schatten
ROT, TORROT, SCHNITZWERK, BRETT, TORFLUEGEL = '#8F342E', '#97402F', '#64261F', '#5A3A2B', '#C3C8BD'
PORTAL, SAEULE, TAFEL, SCHRIFT, SPROSSE, HELL, KUGEL = '#E0C2A8', '#E6D5C6', '#50544B', '#EBC467', '#D6D4CE', '#E8E4DB', '#C4B6A8'
STRICHE.update(E='0006 0646 0333 0040', F='0006 0646 0333', R='0006 0646 4643 4303 1340')

OST = Rahmen((-58.392, -300.115), (.0223, .99975))    # Schauseite, n = 0 ist die Flucht der weißen Felder
SUED = Rahmen((-112.366, -335.22), (.9918, -.1279))   # Giebel an der Zeuggasse
STEIL, FIRST, FIRST_OST = 1.532, 26.67, 25.6  # Steigung der Satteldächer; der First am Ostflügel ist im Oberflächenmodell gekappt
# Pfeiler der Schauseite: Mitte, halbe Breite vorn und hinten
MITTE, ECKE = (2.07, .295, .585), (7.455, .33, .645)
ECKTIEFE = (-.45, -.85)  # so weit greifen die Eckpfeiler um die Süd- und die Nordecke


# ---------------------------------------------------------------- Bauteile
def stufenzug(a0, a1, stufen, n=0.):
    """Flucht einer Wand, die an Pfeilern vorspringt: stufen = [(von, bis, Tiefe), …], auch ineinander"""
    kanten = sorted({a0, a1, *(round(k, 4) for s in stufen for k in s[:2] if a0 + .001 < k < a1 - .001)})
    zug = []
    for l, r in zip(kanten, kanten[1:]):
        t = max([n] + [s[2] for s in stufen if s[0] < (l + r) / 2 < s[1]])
        if zug and zug[-1][1] == t:
            zug.pop()
            zug.append((r, t))
        else:
            zug += [(l, t), (r, t)]
    return zug


def verkroepft(m, R, zug, profil, farbe=GRAU, oben=BLECH):
    """Gesims, das jedem Vorsprung folgt. Mit Blech gedeckte Gesimse sind auch auf den Vorsprüngen geschlossen"""
    profilzug(m, [R.p(a, n, 0) for a, n in zug], profil, farbe, oben=oben)
    for (a, n), (b, k) in zip(zug, zug[1:]):
        if oben == BLECH and n == k > 0:
            platte(m, [R.p(x, y, 0)[:2] for x, y in ((a, 0), (a, n), (b, n), (b, 0))], profil[-1][1], oben)


def eckkasten(m, R, c, b, n0, n1, z0, z1):
    """Lage eines Pfeilers. Wo er um die Ecke greift (n0 < 0), schaut man vom Hof auf seine Rückseite"""
    kasten(m, R, c - b, c + b, n0, n1, z0, z1, GRAU, unten=False)
    if n0 < 0:
        m.flaeche([R.p(c + b, n0, z0), R.p(c - b, n0, z0), R.p(c - b, n0, z1), R.p(c + b, n0, z1)], GRAU)


def schraege(m, R, a0, z0, a1, z1, kontur, farbe=GRAU, oben=BLECH):
    """Steigendes Gesims von (a0, z0) nach (a1, z1), an beiden Enden senkrecht geschnitten.
    kontur = [(Ausladung, Abstand unter der Außenlinie), …], beginnt hinten oben"""
    s = -1 if a1 > a0 else 1
    for i, ((n0, d0), (n1, d1)) in enumerate(zip(kontur, kontur[1:])):
        m.flaeche([R.p(a0, n0, z0 - d0), R.p(a1, n0, z1 - d0), R.p(a1, n1, z1 - d1), R.p(a0, n1, z0 - d1)][::s], oben if i == 0 else farbe)
    for t in shapely.constrained_delaunay_triangles(Polygon(kontur)).geoms:
        e = list(orient(t).exterior.coords)[:3]
        for a, z, r in ((a0, z0, s), (a1, z1, -s)):
            m.flaeche([R.p(a, n, z - d) for n, d in e][::r], farbe)


def gesprengt(m, R, a, halb, innen, z, hoch, vor, stark=.15, feld=0.):
    """Gesprengter Dreiecksgiebel: zwei steigende Stücke, die vor der Mitte abbrechen. z = Höhe der äußeren Spitzen"""
    for q in (-1, 1):
        schraege(m, R, a + q * halb, z, a + q * innen, z + hoch, [(0, 0), (vor, 0), (vor, stark * .42), (vor * .5, stark), (0, stark)])
        if feld:
            blatt(m, R, [(a + q * (halb - .16), z - stark - .02), (a + q * innen, z - stark - .02), (a + q * innen, z + hoch - stark)][::-q], feld, GRAU)


def keilsteine(m, R, a, z0, z1, breiten, n, farbe=GRAU):
    """Mittlerer Keilstein und je einer schräg daneben. breiten = halbe Breite unten und oben, dann die Kanten der äußeren"""
    b, t, i0, a0, i1, a1, h = breiten
    koerper(m, R, [(a - b, z0), (a + b, z0), (a + t, z1), (a - t, z1)], 0, n, farbe)
    for q in (-1, 1):
        koerper(m, R, [(a + q * i0, z0), (a + q * a0, z0), (a + q * a1, h), (a + q * i1, h)][::q], 0, n * .6, farbe)


def raute(mf, R, a0, a1, z0, z1, n, weite, farbe=SPROSSE, stark=.022):
    """Schräges Eisengitter"""
    b, h = a1 - a0, z1 - z0
    for i in range(1, int((b + h) / weite) + 1):
        c = i * weite - .5 * ((b + h) % weite)
        p, q = (min(c, b), max(0, c - b)), (max(0, c - h), min(c, h))
        for (e, f), (g, k) in ((p, q), ((b - p[0], p[1]), (b - q[0], q[1]))):
            band(mf, R, [(a0 + e, z0 + f), (a0 + g, z0 + k)], stark, n, farbe)


def fensterglas(m, mf, R, a, b, z0, z1, n, kaempfer=(), felder=4, rand=.09):
    """Rote Rahmen mit Mittelpfosten, Scheibe dahinter. n = Tiefe der Scheibe, kaempfer = Höhe der starken Riegel"""
    aussen, innen = rechteck(a, b, z0, z1), rechteck(a, b - 2 * rand, z0 + rand, z1 - rand)
    laibung(m, R, aussen, n + .05, innen, n + .05, ROT)
    laibung(m, R, innen, n + .05, innen, n, ROT)
    tafel(m, R, a - b / 2 + rand, a + b / 2 - rand, z0 + rand, z1 - rand, n, GLAS)
    tafel(m, R, a - .045, a + .045, z0 + rand, z1 - rand, n + .05, ROT)
    for z in kaempfer:
        tafel(m, R, a - b / 2 + rand, a + b / 2 - rand, z - .05, z + .05, n + .06, ROT)
    for i in range(1, felder):
        z = z0 + rand + (z1 - z0 - 2 * rand) * i / felder
        if all(abs(z - k) > .12 for k in kaempfer):
            tafel(mf, R, a - b / 2 + rand, a + b / 2 - rand, z - .011, z + .011, n + .03, SPROSSE)
    for q in (-1, 1):
        x = a + q * (b / 4 - rand / 4)
        tafel(mf, R, x - .011, x + .011, z0 + rand, z1 - rand, n + .035, SPROSSE)


def ovalfenster(m, mf, R, a, z, b, h, n=-.13, vorn=0.):
    """Rundes Fenster in rotem Ring. b, h = volle Breite und Höhe der Öffnung, vorn = Fläche, in der sie liegt"""
    aussen, innen = schieben(a, oval(b, h, z)), schieben(a, oval(b - .22, h - .22, z))
    laibung(m, R, aussen, vorn, aussen, n, GRAU)
    laibung(m, R, aussen, n + .06, innen, n + .06, ROT)
    laibung(m, R, innen, n + .06, innen, n, ROT)
    blatt(m, R, innen, n, GLAS)
    tafel(m, R, a - .05, a + .05, z - h / 2 + .11, z + h / 2 - .11, n + .05, ROT)
    for i in (-1, 0, 1):
        w = (b / 2 - .11) * math.sqrt(1 - (i * h * .22 / (h / 2 - .11)) ** 2)
        tafel(mf, R, a - w, a + w, z + i * h * .22 - .011, z + i * h * .22 + .011, n + .03, SPROSSE)
    for q in (-1, 1):
        tafel(mf, R, a + q * b * .22 - .011, a + q * b * .22 + .011, z - h * .36, z + h * .36, n + .035, SPROSSE)


def triglyphe(m, mf, R, a0, a1, z0, z1, n0, n1, schlitze=2, tropfen=3):
    """Kleine Konsole mit senkrechten Schlitzen, darunter Tropfen"""
    a0, a1 = sorted((a0, a1))
    kasten(m, R, a0, a1, n0, n1, z0, z1, GRAU)
    kasten(m, R, a0, a1, n0, n1 - .03, z0 - .09, z0, FUGE)
    b = a1 - a0
    for i in range(schlitze):
        x = a0 + b * (i + 1) / (schlitze + 1)
        tafel(mf, R, x - b * .06, x + b * .06, z0 + .1 * (z1 - z0), z0 + .92 * (z1 - z0), n1 + .012, FUGE)
    for i in range(tropfen):
        x = a0 + b * (i + .5) / tropfen
        tafel(mf, R, x - b * .11, x + b * .11, z0 - .075, z0 - .01, n1 - .015, HELL)


def schrift(mf, R, text, a, z, h, n, farbe=SCHRIFT, stark=.032):
    """Inschrift in Großbuchstaben, um a zentriert"""
    e = h / 6
    a -= (len(text) * 5.9 - 1.9) * e / 2
    for b in text:
        for s in STRICHE[b].split():
            i, j, k, l = map(int, s)
            band(mf, R, [(a + i * e, z + j * e), (a + k * e, z + l * e)], stark, n, farbe)
        a += 5.9 * e


def spirale(m, R, a, z, r, q, umlauf, breit, n, farbe=FUGE, schritte=26, innen=.16, dreh=-1.2):
    """Eingetiefte Linie einer Schnecke, q = Drehsinn"""
    k = [(r * (1 - (1 - innen) * i / schritte), dreh + umlauf * 2 * math.pi * i / schritte) for i in range(schritte + 1)]
    band(m, R, [(a + q * s * math.cos(w), z + s * math.sin(w)) for s, w in k], breit, n, farbe)


def pfeiler_paar(pfeiler):
    return [(q * c, *rest) for c, *rest in pfeiler for q in (-1, 1)]


def stufen(pfeiler, vorn, hinten):
    """Vorsprünge für stufenzug: jeder Pfeiler hat eine vordere und eine hintere Lage"""
    return [s for c, b, h in pfeiler_paar(pfeiler) for s in ((c - b, c + b, vorn), (c - h, c + h, hinten))]


# ---------------------------------------------------------------- Schauseite am Zeugplatz
ACHSE = 4.70  # Mitte der seitlichen Fenster
SIMS1 = [(0, 6.90), (.05, 6.92), (.08, 7.02), (.20, 7.05), (.20, 7.15), (.30, 7.19), (.34, 7.29), (0, 7.36)]
SIMS2 = [(0, 12.76), (.05, 12.79), (.12, 12.90), (.31, 12.96), (.31, 13.10), (.41, 13.15), (.465, 13.30), (0, 13.42)]
SIMS3 = [(0, 16.82), (.05, 16.85), (.12, 16.93), (.12, 17.01), (.25, 17.05), (.30, 17.17), (0, 17.25)]
SIMS4 = [(0, 21.76), (.06, 21.80), (.13, 21.90), (.13, 22.02), (.26, 22.06), (.32, 22.21), (0, 22.30)]
SIMS5 = [(0, 24.38), (.07, 24.42), (.16, 24.52), (.16, 24.66), (.30, 24.70), (.34, 24.86), (0, 24.93)]
# Umriss des Giebels rechts der Mitte, von unten nach oben: Volute, viertes Gesims, eingezogener Fuß des Aufsatzes
VOLUTE = [(6.42, 17.24), (6.55, 17.60), (6.58, 18.0), (6.50, 18.30), (6.30, 18.53), (6.0, 18.67), (5.5, 18.77), (5.0, 18.88), (4.5, 19.12), (4.2, 19.32), (3.97, 19.52)]
BAND = [(3.25, 21.2), (3.25, 20.6), (3.30, 20.2), (3.42, 19.8), (3.60, 19.45), (3.80, 19.2), (4.0, 18.97)]
FUSSBOGEN = [(3.55, 22.28), (3.38, 22.40), (3.20, 22.58), (3.06, 22.85), (3.0, 23.15)]
DICKE = .95  # der Giebel steht frei vor dem Dach


def erdgeschoss(m, mf):
    """Graue Quaderwand mit zwei vergitterten Fenstern"""
    R = OST
    fenster = [rechteck(q * ACHSE, 1.38, 4.27, 5.48) for q in (-1, 1)]
    tor = [(-1.42, FUSS), (1.42, FUSS), (1.42, 5.2), (1.24, 5.33), (.47, 5.83), (-.47, 5.83), (-1.24, 5.33), (-1.42, 5.2)]
    # an den Kanten des Tors entlang, weil es bis zum Boden offen ist
    lochwand(m, R, [(-8.1, FUSS), tor[0], *tor[:1:-1], tor[1], (8.1, FUSS), (8.1, 7.4), (-8.1, 7.4)], fenster, 0, GRAU)
    for q in (-1, 1):
        a = q * ACHSE
        laibung(m, R, fenster[(q + 1) // 2], 0, fenster[(q + 1) // 2], -.12, GRAU)
        fensterglas(m, mf, R, a, 1.38, 4.27, 5.48, -.12)
        raute(mf, R, a - .61, a + .61, 4.35, 5.42, -.03, .27)
        kasten(m, R, *sorted((q * 2.70, q * 6.72)), 0, .05, FUSS, 2.47, GRAU)  # Sockel
        for s in (-1, 1):
            kasten(m, R, *sorted((a + s * .69, a + s * 1.09)), 0, .06, 4.17, 5.5, GRAU, unten=False)
        kasten(m, R, a - 1.13, a + 1.13, 0, .07, 5.50, 5.84, GRAU)
        kasten(m, R, a - 1.21, a + 1.21, 0, .13, 5.84, 5.97, GRAU)
        keilsteine(m, R, a, 5.49, 5.985, (.14, .22, .20, .33, .34, .48, 5.80), .18)
        kasten(m, R, a - .72, a + .72, 0, .08, 4.17, 4.27, '#A58B70')
        kasten(m, R, a - 1.12, a + 1.12, 0, .08, 3.88, 4.17, GRAU)
        for s in (-1, 1):
            kasten(m, R, *sorted((a + s * .73, a + s * 1.10)), 0, .06, 3.76, 3.88, GRAU)
        kasten(m, R, a - .22, a + .22, 0, .12, 6.31, 6.80, GRAU)
        kasten(m, R, a - .24, a + .24, 0, .15, 6.27, 6.33, GRAU)
        quaderung(mf, R, q)
    # Eckpfeiler: Sockelblock, hintere Lage, davor ein Pilaster mit Bossen
    for c, b, h in pfeiler_paar([ECKE]):
        tief = ECKTIEFE[c > 0]
        eckkasten(m, R, c, .755, tief, .47, FUSS, 2.47)
        eckkasten(m, R, c, .69, tief, .43, 2.47, 2.60)
        eckkasten(m, R, c, h, tief, .17, 2.60, 6.95)
        kasten(m, R, c - b - .10, c + b + .10, 0, .42, 2.60, 2.78, GRAU, unten=False)
        kasten(m, R, c - b - .05, c + b + .05, 0, .39, 2.78, 2.90, GRAU, unten=False)
        kasten(m, R, c - b, c + b, 0, .34, 2.90, 6.95, GRAU, unten=False)
        for z0, z1 in ((3.27, 3.61), (3.93, 4.26), (4.60, 4.94), (5.27, 5.61)):
            kasten(m, R, c - b - .05, c + b + .05, 0, .39, z0, z1, GRAU)
            kasten(m, R, c - h - .04, c + h + .04, tief, .21, z0, z1, GRAU)
        simsstueck(m, R, c - b, c + b, [(.34, 5.86), (.40, 5.90), (.36, 5.95), (.46, 6.08), (.46, 6.19), (.34, 6.20)], GRAU)
        simsstueck(m, R, c - h - .10, c + h + .10, [(.17, 5.04), (.27, 5.10), (.27, 5.18), (.17, 5.25)], GRAU)
        triglyphe(m, mf, R, c - .20, c + .20, 6.46, 6.86, .34, .42, 0, 4)
    for q in (-1, 1):  # Architrav und erstes Gesims, unterbrochen vom Portal
        zug = stufenzug(-8.1 if q < 0 else 2.72, -2.72 if q < 0 else 8.1, stufen([ECKE], .34, .17))
        zug = [(-8.1, ECKTIEFE[0]), *zug] if q < 0 else [*zug, (8.1, ECKTIEFE[1])]
        verkroepft(m, R, zug, SIMS1)
        verkroepft(m, R, zug, [(0, 6.15), (.05, 6.18), (.05, 6.30), (.08, 6.33), (0, 6.37)], oben=GRAU)
        kasten(m, R, *sorted((q * 2.72, q * 6.8)), 0, .06, 7.36, 7.60, GRAU)


def quaderung(mf, R, q):
    """Fugen der Quader neben Fenster und Portal, abwechselnd versetzt"""
    f = lambda a0, a1, z0, z1: tafel(mf, R, *sorted((q * a0, q * a1)), z0, z1, .012, FUGE)
    lagen = (2.93, 3.34, 3.79, 4.20, 4.60, 4.98, 5.27, 5.75, 6.13)
    for i, z in enumerate(lagen):
        rand = (3.52, 5.86) if 3.8 < z < 5.9 else None  # hier unterbricht die Einfassung des Fensters
        for a0, a1 in ((2.76, rand[0]), (rand[1], 6.72)) if rand else ((2.76, 6.72),):
            f(a0, a1, z, z + .028)
        if i + 1 < len(lagen) and i != 5:
            for a in ((3.12, 4.02, 4.90, 5.76, 6.62) if i % 2 else (3.50, 4.47, 5.32, 6.23)):
                if not rand and lagen[i + 1] < 3.85 or a < 3.52 or a > 5.86:
                    f(a, a + .028, z, lagen[i + 1])
    for s in (-1, 1):
        for z in (4.45, 4.80, 5.14):
            a = ACHSE + s * .905
            tafel(mf, R, q * a - .185, q * a + .185, z, z + .022, .072, FUGE)


def portal(m, mf):
    """Säulenportal aus rötlichem Stein, das Tor ist geschlossen"""
    R = OST
    innen = [(-1.42, FUSS), (1.42, FUSS), (1.42, 5.2), (1.24, 5.33), (.47, 5.83), (-.47, 5.83), (-1.24, 5.33), (-1.42, 5.2)]
    laibung(m, R, innen[1:] + innen[:1], .16, innen[1:] + innen[:1], -.42, PORTAL)
    lochwand(m, R, [(-2.72, FUSS), innen[0], *innen[:1:-1], innen[1], (2.72, FUSS), (2.72, 6.95), (-2.72, 6.95)], [], .16, PORTAL)
    for q in (-1, 1):
        f = lambda *p: sorted(q * x for x in p)
        kante(m, R, q * 2.72, 0, .16, FUSS, 6.95, PORTAL, q > 0)
        kasten(m, R, *f(1.43, 2.75), .1, .60, FUSS, 2.42, SAEULE, unten=False)
        kasten(m, R, *f(1.48, 2.70), .1, .55, 2.42, 2.56, SAEULE, unten=False)
        x, y, _ = R.p(q * 2.08, .33, 0)
        kasten(m, R, *f(1.80, 2.36), .1, .60, 2.56, 2.66, SAEULE, unten=False)
        drehkoerper(m, x, y, [(.27, 2.66), (.27, 2.72), (.22, 2.80), (.215, 3.6), (.19, 5.86), (.225, 5.88), (.225, 5.93), (.19, 5.95), (.27, 6.06)], 16, SAEULE)
        kasten(m, R, *f(1.78, 2.38), .1, .62, 6.06, 6.17, SAEULE)
        kasten(m, R, *f(1.60, 2.80), .1, .30, 5.88, 6.08, PORTAL)
        for a0, a1 in ((1.34, 1.82), (2.34, 2.84)):  # Kämpfer
            simsstueck(m, R, *f(a0, a1), [(.16, 4.96), (.24, 5.02), (.26, 5.16), (.16, 5.20)], SAEULE)
        kasten(m, R, *f(1.86, 2.30), .1, .46, 6.17, 6.95, PORTAL)
        kasten(m, R, *f(1.82, 2.34), .1, .50, 6.36, 6.43, SAEULE)
        triglyphe(m, mf, R, q * 1.90, q * 2.26, 6.46, 6.93, .46, .50, 2, 4)
        # strahlende Keilsteine über den schrägen Seiten des Bogens
        for i, k in enumerate((((.17, 5.83), (.465, 5.83), (.665, 6.62), (.24, 6.62)), ((.48, 5.82), (.715, 5.675), (.985, 6.41), (.632, 6.41)),
                               ((.73, 5.665), (.965, 5.515), (1.41, 6.10), (.892, 6.10)), ((.98, 5.505), (1.235, 5.335), (1.70, 5.50), (1.70, 5.86), (1.252, 5.86)))):
            koerper(m, R, [(q * a, z) for a, z in k][::q], .1, .20 + .015 * (i % 2), PORTAL if i % 2 else '#DDC6B1')
        for z in (2.80, 3.22, 3.64, 4.06, 4.50):
            for a0, a1 in ((1.44, 1.80), (2.36, 2.70)):
                tafel(mf, R, *f(a0, a1), z, z + .02, .172, '#8A735F')
        for a0, a1, z in ((1.46, 1.84, 6.36), (2.32, 2.70, 6.36), (1.46, 1.84, 6.62), (2.32, 2.70, 6.62)):
            tafel(mf, R, *f(a0, a1), z, z + .02, .172, '#8A735F')
        # Torflügel: drei Füllungen in Rahmen
        T = versetzt(R, 0, -.42)
        tafel(m, T, *f(0, 1.42), FUSS, 4.96, 0, TORROT)
        for z0, z1, d in ((3.02, 4.72, .05), (2.05, 2.80, .05), (2.84, 2.98, .03)):
            kasten(m, T, *f(.30, 1.16), 0, d, z0, z1, TORROT)
            band(mf, T, [(a, z) for a in f(.35, 1.11) for z in (z0 + .05, z1 - .05)][::1][:2] + [(a, z) for a in f(.35, 1.11)[::-1] for z in (z1 - .05, z0 + .05)][:2], .02, d + .012, SCHNITZWERK, True)
        kasten(m, T, *f(1.24, 1.42), 0, .10, FUSS, 4.96, TORROT)
        kasten(m, T, *f(.14, 1.24), 0, .04, FUSS, 1.90, TORROT)
        # Rankenwerk im Bogenfeld
        relief(m, T, [(q * a, z) for a, z in ((.14, 5.18), (.30, 5.22), (.42, 5.17), (.54, 5.23), (.66, 5.17), (.78, 5.22), (.90, 5.17), (1.12, 5.20), (.92, 5.30), (.74, 5.42), (.58, 5.46), (.50, 5.56), (.36, 5.55), (.40, 5.44), (.27, 5.36), (.14, 5.42))], .08, TORROT)
        for a0, z0, a1, z1 in ((.42, 5.19, .46, 5.52), (.66, 5.19, .60, 5.44), (.90, 5.19, .76, 5.39), (.30, 5.24, .38, 5.40)):
            band(mf, T, [(q * a0, z0), (q * (a0 + a1 + .06) / 2, (z0 + z1) / 2), (q * a1, z1)], .022, .092, SCHNITZWERK)
    T = versetzt(R, 0, -.42)
    blatt(m, T, [(-1.42, 4.96), (1.42, 4.96), (1.42, 5.2), (1.24, 5.33), (.47, 5.83), (-.47, 5.83), (-1.24, 5.33), (-1.42, 5.2)], 0, '#2B1D1B')
    simsstueck(m, T, -1.42, 1.42, [(0, 4.94), (.10, 4.97), (.16, 5.08), (.16, 5.14), (0, 5.16)], TORROT)
    kasten(m, T, -.13, .13, 0, .11, FUSS, 4.96, TORROT)
    kasten(m, T, -.14, .14, 0, .22, 4.84, 5.20, TORROT)
    kasten(m, T, -.11, .11, 0, .18, 5.20, 5.45, SCHNITZWERK)
    drehkoerper(m, *T.p(0, .12, 0)[:2], [(.09, 5.42), (.16, 5.56), (.16, 5.68), (.12, 5.74), (0, 5.76)], 8, TORROT)
    for r, n, c in ((.13, .15, '#33302C'), (.07, .19, '#4A4640')):  # Türklopfer
        kasten(mf, T, -r, r, .1, n, 3.02 - r * 1.3, 3.02 + r * 1.2, c)
    # Schlussstein als Konsole, Fries und Gebälk
    koerper(m, R, [(-.17, 5.76), (.17, 5.76), (.27, 6.95), (-.27, 6.95)], .1, .36, SAEULE)
    triglyphe(m, mf, R, -.20, .20, 6.36, 6.86, .36, .42, 2, 5)
    for q in (-1, 1):
        kasten(m, R, *sorted((q * .32, q * 1.80)), .1, .20, 6.68, 6.95, PORTAL)
    # Auf dem Gesims steht die Michaelsgruppe, darum lädt es so weit aus
    kopf = stufenzug(-2.60, 2.60, [(-2.36, -1.80, .60), (1.80, 2.36, .60)], .42)
    verkroepft(m, R, [(-2.60, 0), *kopf, (2.60, 0)], [(-.25, 6.93), (.02, 6.93), (.05, 6.97), (.08, 7.04), (.22, 7.08), (.22, 7.17), (.28, 7.21), (.30, 7.30), (0, 7.34)], SAEULE, '#8E857A')
    kasten(m, R, -2.60, 2.60, 0, .50, 7.25, 7.35, '#8E857A')


SCHRIFTTAFEL = [(-.62, 9.54), (-.43, 9.54), (-.43, 9.61), (.43, 9.61), (.43, 9.54), (.62, 9.54), (.62, 10.26), (.67, 10.30), (.67, 10.66), (-.67, 10.66), (-.67, 10.30), (-.62, 10.26)]


def erstes(m, mf):
    """Erstes Obergeschoss: Fenster, Inschrifttafeln und Ovalfenster zwischen gesprengten Giebeln"""
    R = OST
    achsen = (-ACHSE, 0, ACHSE)
    fenster, ovale = [rechteck(a, 1.36, 8.19, 9.46) for a in (-ACHSE, ACHSE)], [schieben(a, oval(1.42, 1.18, 12.02)) for a in achsen]
    lochwand(m, R, [(-8.1, 7.36), (8.1, 7.36), (8.1, 13.4), (-8.1, 13.4)], fenster + ovale, 0, PUTZ)
    # Architrav und Fries sind grau und umschließen die obere Hälfte der Ovalfenster
    fries = Polygon([(-8.1, 11.87), (8.1, 11.87), (8.1, 12.9), (-8.1, 12.9)])
    for o in ovale:
        fries = fries.difference(Polygon(o))
    lochwand(m, R, list(orient(fries).exterior.coords)[:-1], [], .03, GRAU)
    zug = stufenzug(-8.1, 8.1, stufen([MITTE, ECKE], .34, .17))
    for l, r in ((-8.1, -5.55), (-3.85, -.86), (.86, 3.85), (5.55, 8.1)):  # die Leiste endet an den Ovalfenstern
        verkroepft(m, R, stufenzug(l, r, stufen([MITTE, ECKE], .34, .17)), [(.02, 12.06), (.07, 12.09), (.07, 12.15), (.02, 12.18)], oben=GRAU)
    verkroepft(m, R, [(-8.1, ECKTIEFE[0]), *zug, (8.1, ECKTIEFE[1])], SIMS2)
    for a, o in zip(achsen, ovale):
        mitte = a == 0
        i, e = (.71, 1.03) if mitte else (.77, 1.12)
        # graue Fläche hinter Tafel und Keilsteinen, in der Mitte steht dort eine leere weiße Tafel
        kasten(m, R, a - i - .02, a + i + .02, 0, .04, 10.72 if mitte else 9.46, 11.5, GRAU)
        if mitte:
            relief(m, R, SCHRIFTTAFEL, .05, PUTZ)
        for q in (-1, 1):
            f = lambda *p: sorted(a + q * x for x in p)
            kasten(m, R, *f(i, e), 0, .11, 7.75 if mitte else 8.13, 10.06, GRAU, unten=False)
            triglyphe(m, mf, R, *f(i + .02, e - .02), 10.06, 10.72, .0, .19)
            kasten(m, R, *f(i - .03, e + .07), 0, .21, 10.72, 10.79, GRAU)
            kasten(m, R, *f(i, e), 0, .13, 10.79, 11.06, GRAU)
            simsstueck(m, R, *f(i - .08, e + .20), [(.12, 11.04), (.18, 11.08), (.32, 11.20), (.34, 11.28), (0, 11.32)], GRAU, BLECH)
            # kleine Pfeiler neben dem Oval
            kasten(m, R, *f(i + .02, e - .03), 0, .17, 11.75, 12.46, GRAU)
            kasten(m, R, *f(i - .01, e), 0, .21, 12.46, 12.54, GRAU)
            for z in (8.75, 9.36):
                tafel(mf, R, *f(i, e), z, z + .022, .122, FUGE)
        gesprengt(m, R, a, e + .37, i - .09, 11.50, .42, .36, .17, .14)
        gesprengt(m, R, a, e + .14, i - .10, 12.62, .33, .26, .12, .17)
        keilsteine(m, R, a, 10.75, 11.43, (.13, .25, .20, .33, .42, .55, 11.26), .24)
        lochwand(m, R, rechteck(a, 2 * i, 11.40, 12.72), [schieben(a, oval(1.42, 1.18, 12.02))], .07, GRAU)
        koerper(m, R, [(a - .10, 12.52), (a + .10, 12.52), (a + .14, 12.84), (a - .14, 12.84)], .05, .20, GRAU)
        ovalfenster(m, mf, R, a, 12.02, 1.42, 1.18, vorn=.07)
        if mitte:
            continue
        laibung(m, R, rechteck(a, 1.36, 8.19, 9.46), 0, rechteck(a, 1.36, 8.19, 9.46), -.12, GRAU)
        fensterglas(m, mf, R, a, 1.36, 8.19, 9.46, -.12)
        raute(mf, R, a - .60, a + .60, 8.27, 9.38, -.03, .27)
        kasten(m, R, a - .78, a + .78, 0, .09, 7.88, 8.18, GRAU)
        for q in (-1, 1):
            kasten(m, R, *sorted((a + q * .75, a + q * 1.19)), 0, .15, 7.86, 8.14, GRAU)
            kasten(m, R, *sorted((a + q * .78, a + q * 1.12)), 0, .10, 7.72, 7.86, GRAU)
        relief(m, versetzt(R, a, .04), SCHRIFTTAFEL, .05, TAFEL)
        for text, z in zip(('PACIS', 'FIRMA', 'MENTO') if a < 0 else ('BELLI', 'INSTRV', 'MENTO'), (10.36, 10.05, 9.74)):
            schrift(mf, R, text, a, z, .20, .102)
    for c, b, h in pfeiler_paar([MITTE, ECKE]):
        tief = ECKTIEFE[c > 0] if abs(c) > 5 else 0
        eckkasten(m, R, c, h + .09, tief, .23, 7.36, 8.33)
        kasten(m, R, c - b - .11, c + b + .11, 0, .41, 7.36, 8.30, GRAU, unten=False)
        eckkasten(m, R, c, h, tief, .17, 8.33, 12.80)
        kasten(m, R, c - b - .05, c + b + .05, 0, .38, 8.30, 8.40, GRAU, unten=False)
        kasten(m, R, c - b, c + b, 0, .34, 8.40, 12.80, GRAU, unten=False)
        simsstueck(m, R, c - b, c + b, [(.34, 11.48), (.38, 11.52), (.36, 11.60), (.36, 11.74), (.47, 11.84), (.47, 11.94), (.34, 11.96)], GRAU)
        simsstueck(m, R, c - h, c + h, [(.17, 11.40), (.20, 11.44), (.19, 11.66), (.29, 11.78), (.29, 11.87), (.17, 11.90)], GRAU)
        for q in (-1, 1):
            for i in range(8):
                z = 8.72 + .388 * i
                tafel(mf, R, *sorted((c + q * (b + .02), c + q * h)), z, z + .025, .182, FUGE)


def zweites(m, mf):
    """Zweites Obergeschoss, schon Teil des Giebels: drei Fenster und Pfeiler mit Schuppenkonsolen"""
    R = OST
    fenster = [rechteck(a, 1.38, 14.32, 15.58) for a in (-ACHSE, 0, ACHSE)]
    lochwand(m, R, [(-8.0, 13.35), (8.0, 13.35), (8.0, 17.25), (-8.0, 17.25)], fenster, 0, PUTZ)
    kasten(m, R, -8.0, 8.0, 0, .05, 13.35, 13.57, GRAU, unten=False)
    kasten(m, R, -8.0, 8.0, 0, .04, 16.30, 16.90, GRAU)
    ecke = (7.455, .30, .53)
    zug = stufenzug(-8.0, 8.0, stufen([MITTE, ecke], .30, .14), .04)
    verkroepft(m, R, zug, [(0, 16.44), (.05, 16.47), (.05, 16.54), (0, 16.58)], oben=GRAU)
    verkroepft(m, R, [(-8.0, -DICKE), *stufenzug(-8.0, 8.0, stufen([MITTE, ecke], .30, .14)), (8.0, -DICKE)], SIMS3)
    for a, loch in zip((-ACHSE, 0, ACHSE), fenster):
        laibung(m, R, loch, 0, loch, -.13, GRAU)
        fensterglas(m, mf, R, a, 1.38, 14.32, 15.58, -.13)
        giebelfenster(m, mf, R, a, .72, 1.05, 14.32, 15.60)
    for c, b, h in pfeiler_paar([MITTE, ecke]):
        kasten(m, R, c - h, c + h, 0, .14, 13.42, 16.9, GRAU, unten=False)
        kasten(m, R, c - h - .04, c + h + .04, 0, .20, 13.42, 13.78, GRAU, unten=False)
        kasten(m, R, c - b - .10, c + b + .10, 0, .38, 13.42, 13.80, GRAU, unten=False)
        kasten(m, R, c - b - .05, c + b + .05, 0, .34, 13.80, 13.90, GRAU, unten=False)
        kasten(m, R, c - b, c + b, 0, .30, 13.90, 16.9, GRAU, unten=False)
        simsstueck(m, R, c - b, c + b, [(.30, 16.34), (.36, 16.40), (.36, 16.46), (.30, 16.50)], GRAU)
        konsole(m, mf, R, c)


def giebelfenster(m, mf, R, a, i, e, z0, z1):
    """Rahmen eines Giebelfensters: Bank auf Füßen, Pilaster mit Triglyphen, gesprengter Giebel. i, e = Kanten der Pilaster"""
    kasten(m, R, a - i, a + i, 0, .09, z0 - .30, z0 - .02, GRAU)
    for q in (-1, 1):
        f = lambda *p: sorted(a + q * x for x in p)
        kasten(m, R, *f(i - .03, e + .05), 0, .15, z0 - .32, z0 - .03, GRAU)
        kasten(m, R, *f(i, e), 0, .10, z0 - .44, z0 - .32, GRAU)
        kasten(m, R, *f(i, e - .01), 0, .12, z0 - .03, z1 - .48, GRAU, unten=False)
        triglyphe(m, mf, R, *f(i + .01, e - .02), z1 - .46, z1 + .02, 0, .18)
        kasten(m, R, *f(i, e), 0, .15, z1 + .02, z1 + .20, GRAU)
        simsstueck(m, R, *f(i - .09, e + .13), [(.12, z1 + .18), (.26, z1 + .27), (.28, z1 + .36), (0, z1 + .39)], GRAU, BLECH)
    gesprengt(m, R, a, e + .26, i - .10, z1 + .42, .37, .30, .15, .12)
    # Sturz mit Keilsteinen, von dort steigt die Fläche im Bogen zu den Giebelstücken auf
    kasten(m, R, a - i, a + i, 0, .07, z1, z1 + .28, GRAU)
    for q in (-1, 1):
        relief(m, R, [(a + q * x, z1 + z) for x, z in ((.10, .26), (i - .06, .26), (i - .06, .66), (.52, .53), (.38, .46), (.10, .44))], .06, GRAU)
    keilsteine(m, R, a, z1 - .02, z1 + .46, (.11, .15, .17, .32, .19, .36, z1 + .33), .19)
    kasten(m, R, a - .19, a + .19, 0, .22, z1 + .44, z1 + .52, GRAU, BLECH)


def konsole(m, mf, R, c, z0=15.04, z1=16.08, b=.25):
    """Geschuppte Volute vor einem Pfeiler, oben weiter ausladend, darüber kurze Kanneluren"""
    profil = [(.30, z0), (.38, z0 + .02), (.36, z0 + .12), (.40, z0 + .5), (.50, z0 + .78), (.55, z1 - .12), (.50, z1), (.30, z1 + .01)]
    simsstueck(m, R, c - b, c + b, profil, GRAU)
    for q in (-1, 1):
        x = c + q * (b + .004)
        k = [(.44 + .10 * (1 - i / 16) * math.cos(1.1 * i), z1 - .16 + .10 * (1 - i / 16) * math.sin(1.1 * i)) for i in range(13)]
        for (n0, y0), (n1, y1) in zip(k, k[1:]):
            e = [R.p(x, n0, y0 - .012), R.p(x, n1, y1 - .012), R.p(x, n1, y1 + .012), R.p(x, n0, y0 + .012)]
            mf.flaeche(e, FUGE)
            mf.flaeche(e[::-1], FUGE)
    for i in range(3):
        x = c + (i - 1) * .16
        tafel(mf, R, x - .035, x + .035, z1 + .06, z1 + .30, .312, FUGE)
    n = lambda z: .02 + float(np.interp(z, [p[1] for p in profil[1:7]], [p[0] for p in profil[1:7]]))
    for reihe in range(4):  # Schuppen als hängende Halbkreise
        z = z1 - .16 - .22 * reihe
        for i in range(3 if reihe % 2 == 0 else 2):
            x = c + (i - (1 if reihe % 2 == 0 else .5)) * .165
            bogenlinie = [(x + .078 * math.cos(w), z - .13 * math.sin(w)) for w in (math.pi * k / 5 for k in range(6))]
            for (a, y), (e, u) in zip(bogenlinie, bogenlinie[1:]):
                mf.flaeche([R.p(a, n(y), y - .022), R.p(e, n(u), u - .022), R.p(e, n(u), u + .010), R.p(a, n(y), y + .010)][::-1 if a > e else 1], FUGE)


def flicken(m, R, form, n, farbe):
    """Beliebige Fläche aus shapely"""
    for teil in getattr(form, 'geoms', [form]):
        if teil.geom_type == 'Polygon' and teil.area > 1e-4:
            t = orient(teil)
            lochwand(m, R, list(t.exterior.coords)[:-1], [list(i.coords)[:-1] for i in t.interiors], n, farbe)


def absatz(m, R, form, vorn, hinten, farbe=GRAU):
    """Kante rund um eine Fläche, die um vorn - hinten tiefer liegt als ihre Umgebung"""
    for teil in getattr(form, 'geoms', [form]):
        k = list(orient(teil).exterior.coords)[:-1]
        laibung(m, R, k, vorn, k, hinten, farbe)


def rand(m, R, punkte, n0, n1, farbe=GRAU, oben=BLECH):
    """Kante einer freistehenden Mauer, von links über die Krone nach rechts. Flache Stücke sind mit Blech gedeckt"""
    for a, b in zip(punkte, punkte[1:]):
        krone(m, R, [a, b], n0, n1, oben if abs(b[0] - a[0]) > .5 * abs(b[1] - a[1]) else farbe)


def schneckenband(m, R, q, aussen, innen, mitte, r, form, n=.10):
    """Volute: erhabenes Band zwischen zwei Linien, das unten in eine Schnecke läuft. form = Umriss der Mauer dahinter"""
    band_ = Polygon([(q * a, z) for a, z in [*aussen, *innen]]).buffer(0)
    rund = Polygon(ring(q * mitte[0], mitte[1], r, 20))
    erhaben = shapely.unary_union([band_, rund]).intersection(form).buffer(0)
    erhaben = max(getattr(erhaben, 'geoms', [erhaben]), key=lambda g: g.area)
    punkte = [p for p in list(orient(erhaben).exterior.coords)[:-1]]
    relief(m, R, punkte, n, GRAU)
    spirale(m, R, q * mitte[0], mitte[1], r - .12, q, -2.1, .065, n + .01, FUGE, 34, .16, 1.9)


def blattwerk(mf, R, q, stiele, n):
    """Akanthus: geschwungene Blätter, die zur Spitze schmaler werden. stiele = [(Punkte, Breite), …]"""
    for punkte, breite in stiele:
        p = np.array([(q * a, z) for a, z in punkte], float)
        d = np.gradient(p, axis=0)
        s = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
        w = breite * np.sin(np.linspace(.35, math.pi, len(p)))[:, None] / 2
        l, r = p - s * w, p + s * w
        for i in range(len(p) - 1):
            for e, f, farbe in ((l, p, FUGE), (p, r, '#B4B6B8')):
                mf.flaeche([R.p(*e[i][:1], n, e[i][1]), R.p(e[i + 1][0], n, e[i + 1][1]), R.p(f[i + 1][0], n + .05, f[i + 1][1]), R.p(f[i][0], n + .05, f[i][1])], farbe)


def giebel_umriss():
    """Rechte Hälfte der Schauseite über dem zweiten Gesims, von der Mitte nach außen"""
    return [(0, 24.93), (3.0, 24.93), *FUSSBOGEN[::-1], (3.55, 22.28), (3.97, 22.28), *VOLUTE[::-1], (8.0, 17.24), (8.0, 13.35)]


def drittes(m, mf):
    """Giebelgeschoss zwischen den großen Voluten"""
    R = OST
    rechts = [(4.02, 21.78), (3.97, 21.78), *VOLUTE[::-1]]
    form = Polygon([(-a, z) for a, z in rechts[1:]][::-1] + rechts[1:])
    fenster = rechteck(0, 1.42, 18.0, 20.08)
    innen = [(4.0, 17.24), *BAND[::-1]]
    weiss = Polygon([(-a, z) for a, z in innen][::-1] + innen)
    flicken(m, R, weiss.difference(Polygon(fenster)), 0, PUTZ)
    flicken(m, R, form.difference(weiss), .02, GRAU)
    absatz(m, R, weiss, .02, 0)
    kasten(m, R, -3.99, 3.99, 0, .05, 17.2, 17.46, GRAU, unten=False)
    stark = [(2.08, .29, .47), (3.76, .22, .22)]
    zug = stufenzug(-3.97, 3.97, [s for s in stufen(stark[:1], .30, .14)] + [(-3.97, -3.54, .08), (3.54, 3.97, .08)], .03)
    verkroepft(m, R, zug, [(0, 21.14), (.05, 21.17), (.05, 21.25), (0, 21.29)], oben=GRAU)
    verkroepft(m, R, zug, [(0, 21.44), (.06, 21.48), (.06, 21.56), (0, 21.60)], oben=GRAU)
    zug = [(-3.97, -DICKE), *zug, (3.97, -DICKE)]
    verkroepft(m, R, zug, SIMS4)
    laibung(m, R, fenster, 0, fenster, -.13, GRAU)
    fensterglas(m, mf, R, 0, 1.42, 18.0, 20.08, -.13, (19.0,), 6)
    giebelfenster(m, mf, R, 0, .74, 1.06, 18.0, 20.12)
    for c, b, h in pfeiler_paar(stark[:1]):
        kasten(m, R, c - h, c + h, 0, .14, 17.24, 21.8, GRAU, unten=False)
        kasten(m, R, c - b - .05, c + b + .05, 0, .34, 17.24, 17.66, GRAU, unten=False)
        kasten(m, R, c - b, c + b, 0, .30, 17.66, 21.8, GRAU, unten=False)
        # Konsole mit Kanneluren und Tropfen
        kasten(m, R, c - b - .03, c + b + .03, .1, .40, 19.75, 20.95, GRAU)
        simsstueck(m, R, c - b - .04, c + b + .04, [(.30, 20.88), (.44, 20.94), (.46, 21.02), (.30, 21.06)], GRAU, BLECH)
        for i in range(3):
            tafel(mf, R, c + (i - 1) * .17 - .03, c + (i - 1) * .17 + .03, 19.98, 20.82, .412, FUGE)
        kasten(m, R, c - b, c + b, .1, .34, 19.55, 19.75, FUGE)
        for i in range(4):
            x = c + (i - 1.5) * .145
            tafel(mf, R, x - .05, x + .05, 19.57, 19.69, .352, HELL)
    for q in (-1, 1):
        kasten(m, R, *sorted((q * 3.54, q * 3.97)), 0, .08, 20.98, 21.8, GRAU)
        schneckenband(m, R, q, [(3.96, 21.0), *VOLUTE[::-1]], [(6.0, 17.24), (5.5, 18.30), (5.0, 18.42), (4.5, 18.64), *BAND[::-1][:-1], (3.25, 21.0)], (5.76, 18.0), .70, form)
        koerper(m, R, ring(q * 3.76, 20.82, .20, 12), .08, .15, GRAU)
        spirale(mf, R, q * 3.76, 20.82, .15, q, 1.6, .03, .16, FUGE, 16, .2, 1.4)
        blattwerk(mf, R, q, [([(5.05, 18.28), (4.75, 18.40), (4.45, 18.44), (4.22, 18.62)], .16), ([(5.05, 18.20), (4.75, 18.24), (4.50, 18.18), (4.28, 18.26)], .17),
                              ([(5.05, 18.10), (4.82, 18.02), (4.64, 17.86), (4.46, 17.80)], .17), ([(5.10, 18.0), (4.98, 17.82), (4.94, 17.66), (4.86, 17.54)], .15)], .03)
        for a, z, r in ((4.40, 17.96, .06), (4.26, 17.80, .05), (4.14, 17.64, .04)):
            blatt(mf, R, ring(q * a, z, r, 6), .05, '#B4B6B8')


def viertes(m, mf):
    """Schmaler Aufsatz mit liegendem Oval, gesprengtem Giebel und Zirbelnuss"""
    R = OST
    o = oval(1.44, 1.24, 23.45, 18)
    lochwand(m, R, [(-3.0, 22.25), (3.0, 22.25), (3.0, 24.45), (-3.0, 24.45)], [o], 0, PUTZ)
    ovalfenster(m, mf, R, 0, 23.45, 1.44, 1.24)
    stark = [(2.08, .35, .49)]
    zug = [(-3.0, -DICKE), *stufenzug(-3.0, 3.0, stufen(stark, .24, .12)), (3.0, -DICKE)]
    verkroepft(m, R, zug, SIMS5)
    verkroepft(m, R, zug, [(0, 24.0), (.05, 24.03), (.05, 24.12), (.02, 24.14), (.02, 24.45)], oben=GRAU)
    for c, b, h in pfeiler_paar(stark):
        kasten(m, R, c - h, c + h, 0, .12, 22.3, 24.45, GRAU, unten=False)
        kasten(m, R, c - b - .04, c + b + .04, 0, .28, 22.3, 22.66, GRAU, unten=False)
        kasten(m, R, c - b, c + b, 0, .24, 22.66, 24.45, GRAU, unten=False)
    for q in (-1, 1):
        relief(m, versetzt(R, 0, -.3), [(q * a, z) for a, z in ((2.95, 22.28), (3.55, 22.28), *FUSSBOGEN[1:], (2.95, 23.15))], .36, GRAU)
        f = lambda *p: sorted(q * x for x in p)
        # Rahmen des Ovals
        kasten(m, R, *f(.77, 1.12), 0, .12, 22.3, 23.55, GRAU, unten=False)
        triglyphe(m, mf, R, *f(.79, 1.10), 23.60, 24.16, 0, .18)
        simsstueck(m, R, *f(.70, 1.22), [(.12, 24.14), (.24, 24.22), (.26, 24.30), (0, 24.33)], GRAU, BLECH)
        # Hälfte des gesprengten Giebels
        relief(m, versetzt(R, 0, -.35), [(q * a, z) for a, z in ((1.24, 24.90), (3.02, 24.90), (3.02, 25.0), (1.24, 26.0))], .30, GRAU)
        relief(m, versetzt(R, 0, -.05), [(q * a, z) for a, z in ((1.5, 24.93), (2.35, 24.93), (1.5, 25.42))], .07, HELL)
        schraege(m, R, q * 3.10, 25.42, q * 1.16, 26.46, [(-.80, 0), (.36, 0), (.36, .10), (.29, .14), (.29, .30), (.19, .35), (.19, .47), (.09, .56), (-.80, .56), (-.80, 0)])
        simsstueck(m, versetzt(R, 0, -.80), *f(3.0, 3.36), [(0, 24.92), (1.04, 24.92), (1.04, 25.08), (1.12, 25.14), (1.12, 25.24), (0, 25.26)], GRAU, BLECH)
        m.flaeche([R.p(q * a, -.80, z) for a, z in ((1.16, 24.9), (3.10, 24.9), (3.10, 25.0), (1.16, 26.0))][::-q], GRAU)
        kante(m, R, q * 1.16, -.80, -.05, 24.9, 25.98, GRAU, q < 0)
        kante(m, R, q * 3.10, -.80, -.05, 24.9, 25.0, GRAU, q > 0)
    gesprengt(m, R, 0, 1.30, .66, 24.42, .34, .30, .13)
    kasten(m, R, -.76, .76, 0, .10, 22.60, 22.84, GRAU)
    kasten(m, R, -.76, .76, 0, .05, 22.3, 22.60, PUTZ, unten=False)
    koerper(m, R, [(-.10, 24.02), (.10, 24.02), (.14, 24.40), (-.14, 24.40)], 0, .20, GRAU)
    x, y, _ = R.p(0, -.15, 0)
    w = math.atan2(R.u[1], R.u[0])
    quader(m, R, -.56, .56, -.65, .32, 24.90, 25.24, GRAU)
    quader(m, R, -.45, .45, -.60, .28, 25.24, 25.47, KUGEL)
    drehkoerper(m, x, y, [(.45, 25.47), (.38, 25.60), (.33, 25.75), (.42, 25.90), (.45, 25.92), (.45, 26.0), (.20, 26.02), (.20, 26.10)], 4, KUGEL, w + math.pi / 4)
    zapfen(m, x, y, 26.04, .42, 1.16)


def zapfen(m, x, y, z, r, h, k=10, reihen=9):
    """Zirbelnuss aus Reihen versetzter Schuppen"""
    form = [(math.sin(math.pi * (.13 + .87 * j / reihen)) ** .62 if j < reihen else 0, j / reihen) for j in range(reihen + 1)]
    q = lambda i, j: (x + r * form[j][0] * math.cos(2 * math.pi * (i + .5 * (j % 2)) / k), y + r * form[j][0] * math.sin(2 * math.pi * (i + .5 * (j % 2)) / k), z + h * form[j][1])
    for j in range(reihen):
        for i in range(k):
            v = i + (j % 2)
            m.flaeche([q(i, j), q(i + 1, j), q(v, j + 1)], KUGEL)
            m.flaeche([q(i + 1, j), q(v + 1, j + 1), q(v, j + 1)], '#8F857A')
    m.flaeche([q(i, 0) for i in range(k)][::-1], KUGEL)


def schauseite(m, mf):
    R = OST
    erdgeschoss(m, mf)
    portal(m, mf)
    erstes(m, mf)
    zweites(m, mf)
    drittes(m, mf)
    viertes(m, mf)
    rechts = giebel_umriss()
    links = [(-a, z) for a, z in rechts[:0:-1]]
    rand(m, R, links + rechts, -DICKE, 0)
    # Rückseite, soweit sie über das Dach schaut
    form = Polygon([*links, *rechts]).difference(Polygon([(-9, 9), (9, 9), (9, FIRST - 9 * STEIL - .3), (0, FIRST - .9 - .5), (-9, FIRST - 9 * STEIL - .3)]))
    hinten = Rahmen(R.p(0, -DICKE, 0)[:2], -R.u[:2])
    flicken(m, hinten, shapely.affinity.scale(form, -1, 1, origin=(0, 0)), 0, GRAU)
    for q in (-1, 1):  # Kugeln über den Ecken
        a = q * 7.42
        quader(m, R, a - .36, a + .36, -.50, .24, 17.2, 17.42, GRAU)
        quader(m, R, a - .28, a + .28, -.41, .15, 17.42, 17.95, KUGEL)
        quader(m, R, a - .20, a + .20, -.33, .07, 17.95, 18.04, KUGEL)
        x, y, _ = R.p(a, -.13, 0)
        kugel(m, x, y, 18.31, .30, KUGEL, 12, 8)


# ---------------------------------------------------------------- Südgiebel an der Zeuggasse
S_SIMS = {1: [(0, 7.50), (.08, 7.55), (.16, 7.72), (.42, 7.85), (.42, 8.05), (.54, 8.12), (.60, 8.30), (0, 8.42)],
          2: [(0, 14.0), (.08, 14.05), (.14, 14.20), (.36, 14.28), (.36, 14.46), (.46, 14.52), (.52, 14.70), (0, 14.80)],
          3: [(0, 17.05), (.08, 17.12), (.16, 17.30), (.40, 17.40), (.40, 17.62), (.52, 17.70), (.58, 17.92), (0, 18.05)],
          4: [(0, 21.75), (.12, 21.90), (.12, 22.02), (.28, 22.08), (.32, 22.24), (0, 22.32)],
          5: [(0, 24.85), (.14, 25.0), (.14, 25.10), (.28, 25.16), (.32, 25.32), (0, 25.40)]}
S_VOLUTE = [(6.55, 18.05), (6.70, 18.40), (6.62, 18.75), (6.35, 18.98), (5.90, 19.08), (5.40, 19.20), (4.95, 19.50), (4.62, 19.95), (4.35, 20.60), (4.2, 21.3), (4.15, 21.8)]


def suedfenster(m, mf, R, a, b, z0, z1, tief=.45, kaempfer=.42):
    """Zweiflügliges Fenster tief in der Mauer, n = Vorderkante der Mauer"""
    loch = rechteck(a, b, z0, z1)
    laibung(m, R, loch, 0, loch, -tief, PUTZ)
    fensterglas(m, mf, R, a, b, z0, z1, -tief, (z1 - (z1 - z0) * kaempfer,), 5, .08)
    kasten(m, R, a - b / 2 - .06, a + b / 2 + .06, -tief, .06, z0 - .09, z0, GRAU)
    return loch


def suedgiebel(m, mf):
    """Zweite Schauseite, 16 m breit. Über z = 18,4 nach dem Oberflächenmodell und dem Vorbild am Zeugplatz ergänzt"""
    R, b = SUED, 8.06
    ecke, feld = (7.42, .54, .54), 2.72
    bogen_ = [(1.20, 5.90), (1.08, 6.12), (.45, 6.68), (-.45, 6.68), (-1.08, 6.12), (-1.20, 5.90)]
    tuer = [(-1.20, FUSS), (1.20, FUSS), *bogen_]
    # Erdgeschoss: gebänderte Quader zwischen Tür, Fenstern und Pfeilern
    unten = [suedfenster(m, mf, R, q * 4.02, 1.32, 3.70, 5.72) for q in (-1, 1)]
    lochwand(m, R, [(-b, FUSS), tuer[0], *bogen_[::-1], tuer[1], (b, FUSS), (b, 7.6), (-b, 7.6)], unten, 0, GRAU)
    laibung(m, R, tuer[1:] + tuer[:1], 0, tuer[1:] + tuer[:1], -.95, GRAU)
    for q in (-1, 1):
        f = lambda *p: sorted(q * x for x in p)
        kasten(m, R, *f(1.38, 8.07), 0, .10, FUSS, 3.24, GRAU, unten=False)
        kasten(m, R, *f(1.38, 8.07), 0, .06, 3.24, 3.44, GRAU, unten=False)
        for z0, z1 in ((3.98, 4.50), (4.94, 5.38), (5.70, 6.20)):
            for a0, a1 in ((1.24, 3.30), (4.74, 8.06)):
                kasten(m, R, *f(a0, a1), 0, .07, z0, z1, GRAU)
        kasten(m, R, *f(3.30, 4.74), 0, .07, 6.02, 6.20, GRAU)
        keilsteine(m, R, q * 4.02, 5.72, 6.58, (.13, .20, .20, .52, .28, .70, 6.20), .13)
        kasten(m, R, *f(2.72, 8.06), 0, .05, 6.62, 6.74, GRAU)
        # Pfeiler neben dem Portal und an der Ecke
        for a0, a1, i0, i1 in ((1.40, 2.62, 1.62, 2.40), (6.84, 8.07, 7.06, 7.82)):
            kasten(m, R, *f(a0, a1), -.2, .16, FUSS, 3.32, GRAU, unten=False)
            kasten(m, R, *f(i0 - .08, i1 + .08), 0, .27, FUSS, 3.24, GRAU, unten=False)
            kasten(m, R, *f(i0 - .04, i1 + .04), 0, .24, 3.24, 3.46, GRAU, unten=False)
            kasten(m, R, *f(a0, a1), -.2, .11, 3.32, 7.62, GRAU, unten=False)
            kasten(m, R, *f(i0, i1), 0, .19, 3.46, 7.55, GRAU, unten=False)
            for z0, z1 in ((3.98, 4.50), (4.94, 5.38), (5.70, 6.20)):
                kasten(m, R, *f(a0 - .02, a1 + .02), 0, .15, z0, z1, GRAU)
                kasten(m, R, *f(i0 - .04, i1 + .04), 0, .25, z0, z1, GRAU)
            simsstueck(m, R, *f(i0, i1), [(.19, 6.62), (.24, 6.68), (.22, 6.76), (.36, 6.90), (.36, 7.04), (.19, 7.06)], GRAU)
            triglyphe(m, mf, R, *f(i0 + .16, i1 - .16), 7.16, 7.50, .19, .28)
        for k in (((.16, 6.70), (.46, 6.70), (.74, 7.46), (.30, 7.46)), ((.52, 6.66), (.80, 6.42), (1.34, 7.06), (.92, 7.20)), ((.86, 6.36), (1.12, 6.12), (1.36, 6.26), (1.36, 6.94))):
            koerper(m, R, [(q * a, z) for a, z in k][::q], 0, .12, GRAU)
    koerper(m, R, [(-.13, 6.60), (.13, 6.60), (.22, 7.52), (-.22, 7.52)], 0, .24, GRAU)
    T = versetzt(R, 0, -.95)
    blatt(m, T, tuer, 0, '#3A2620')
    kasten(m, T, -1.20, 1.20, 0, .10, 5.05, 5.20, BRETT)
    for q in (-1, 1):
        f = lambda *p: sorted(q * x for x in p)
        kasten(m, T, *f(.03, 1.12), 0, .06, FUSS, 5.05, BRETT)
        for z0, z1 in ((2.75, 3.35), (3.45, 4.85)):
            kasten(m, T, *f(.20, .95), 0, .10, z0, z1, '#6E4833')
        tafel(m, T, *f(.10, 1.06), 5.28, 5.95, .03, GLAS)
        tafel(mf, T, *f(.56, .60), 5.28, 5.95, .05, BRETT)
    # Obergeschosse
    og1 = [suedfenster(m, mf, R, q * 4.50, 1.38, 8.52, 10.16) for q in (-1, 1)] + [suedfenster(m, mf, R, q * .73, 1.12, 8.72, 10.52) for q in (-1, 1)]
    og2 = [suedfenster(m, mf, R, q * 4.50, 1.38, 11.72, 13.34) for q in (-1, 1)] + [suedfenster(m, mf, R, q * .73, 1.12, 11.86, 13.48) for q in (-1, 1)]
    og3 = [suedfenster(m, mf, R, a, 1.36, z0, 16.42) for a, z0 in ((-4.62, 14.94), (0, 15.02), (4.62, 14.94))]
    lochwand(m, R, [(-b, 7.6), (b, 7.6), (b, 14.1), (-b, 14.1)], og1 + og2, 0, PUTZ)
    lochwand(m, R, [(-b, 14.1), (b, 14.1), (b, 18.05), (-b, 18.05)], og3, 0, PUTZ)
    hinten = -DICKE
    zug = [(-b, hinten), *stufenzug(-b, b, stufen([ecke], .10, .10) + [(-feld, feld, .08), (-2.70, -2.24, .14), (2.24, 2.70, .14)]), (b, hinten)]
    for s in (1, 2, 3):
        verkroepft(m, R, zug, S_SIMS[s])
    for z in (13.44, 13.62):
        verkroepft(m, R, zug[1:-1], [(0, z), (.06, z + .02), (.06, z + .10), (0, z + .13)], oben=GRAU)
    verkroepft(m, R, zug[1:-1], [(0, 16.66), (.06, 16.69), (.06, 16.80), (0, 16.84)], oben=GRAU)
    for q in (-1, 1):
        f = lambda *p: sorted(q * x for x in p)
        kasten(m, R, *f(6.84, 8.09), -.2, .16, 8.40, 9.05, GRAU, unten=False)
        for z0, z1 in ((8.40, 14.05), (14.78, 17.10)):
            kasten(m, R, *f(6.88, 8.07), -.2, .10, z0, z1, GRAU, unten=False)
            kasten(m, R, *f(2.24, 2.70), 0, .10, z0, z1, GRAU, unten=False)
        kasten(m, R, *f(1.38, 2.24), 0, .07, 14.78, 17.10, GRAU, unten=False)
        # Rahmen des Doppelfensters: Streifen, Triglyphen, gesprengter Giebel
        kasten(m, R, *f(1.40, 2.10), 0, .12, 8.42, 10.55, GRAU, unten=False)
        for z in (8.95, 9.40, 9.85):
            kasten(m, R, *f(1.38, 2.12), 0, .17, z, z + .24, GRAU)
        triglyphe(m, mf, R, *f(1.50, 2.0), 10.40, 11.0, .12, .24)
        schraege(m, R, q * 2.62, 11.66, q * 1.05, 12.36, [(0, 0), (.46, 0), (.46, .08), (.24, .20), (0, .22)], GRAU, BLECH)
        relief(m, R, [(q * a, z) for a, z in ((1.05, 11.62), (2.3, 11.62), (1.05, 12.14))], .10, GRAU)
    kasten(m, R, -.16, .16, 0, .10, 8.42, 10.9, GRAU, unten=False)
    kasten(m, R, -2.12, 2.12, 0, .12, 10.62, 11.34, GRAU)
    koerper(m, R, [(-.14, 10.60), (.14, 10.60), (.20, 11.36), (-.20, 11.36)], 0, .24, GRAU)
    simsstueck(m, R, -2.30, 2.30, [(.12, 11.32), (.20, 11.38), (.40, 11.44), (.44, 11.56), (0, 11.62)], GRAU, BLECH)
    kasten(m, R, -1.45, 1.45, 0, .20, 8.40, 8.70, GRAU)
    x, y, _ = R.p(0, .26, 0)
    drehkoerper(m, x, y, [(.22, 11.50), (.22, 11.76), (.12, 11.82), (.12, 11.92), (.26, 12.12), (.24, 12.32), (.10, 12.42), (.10, 12.50), (0, 12.56)], 8, KUGEL)
    # freistehender Giebel
    rechts = [(0, 26.85), (2.15, 26.05), (2.60, 25.40), (2.60, 22.95), (2.75, 22.62), (3.05, 22.40), (3.35, 22.32), (4.15, 22.32), *S_VOLUTE[::-1], (8.06, 18.05), (8.06, 14.1)]
    links = [(-a, z) for a, z in rechts[:0:-1]]
    ganz = Polygon(links + rechts)
    form = ganz.intersection(shapely.box(-9, 17.9, 9, 30))
    f1, o = rechteck(0, 1.36, 18.95, 20.85), oval(1.40, 1.20, 23.75, 18)
    innen = [(3.45, 18.02), (3.45, 19.70), (3.30, 20.4), (3.30, 21.45)]
    weiss = Polygon([(-a, z) for a, z in innen][::-1] + innen).union(shapely.box(-2.3, 22.3, 2.3, 24.5))
    loecher = Polygon(f1).union(Polygon(o))
    flicken(m, R, weiss.difference(loecher), 0, PUTZ)
    flicken(m, R, form.difference(weiss).difference(loecher), .02, GRAU)
    absatz(m, R, weiss, .02, 0)
    rand(m, R, links + rechts, hinten, .02)
    flicken(m, Rahmen(R.p(0, hinten, 0)[:2], -R.u[:2]), shapely.affinity.scale(ganz.difference(Polygon([(-9, 9), (9, 9), (9, FIRST - 9 * STEIL - .3), (0, FIRST - .3), (-9, FIRST - 9 * STEIL - .3)])), -1, 1, origin=(0, 0)), 0, GRAU)
    laibung(m, R, f1, 0, f1, -.13, GRAU)
    fensterglas(m, mf, R, 0, 1.36, 18.95, 20.85, -.13, (19.95,), 6)
    giebelfenster(m, mf, R, 0, .74, 1.06, 18.95, 20.86)
    ovalfenster(m, mf, R, 0, 23.75, 1.40, 1.20)
    zug = [(-4.15, hinten), *stufenzug(-4.15, 4.15, stufen([(2.02, .32, .46)], .24, .12), .02), (4.15, hinten)]
    verkroepft(m, R, zug, S_SIMS[4])
    verkroepft(m, R, zug[1:-1], [(0, 21.42), (.05, 21.45), (.05, 21.53), (0, 21.57)], oben=GRAU)
    verkroepft(m, R, [(-2.6, hinten), *stufenzug(-2.6, 2.6, stufen([(1.75, .28, .40)], .20, .10), .02), (2.6, hinten)], S_SIMS[5])
    for z0, z1, c, i, h in ((18.0, 21.8, 2.02, .32, .46), (22.28, 24.9, 1.75, .28, .40)):
        for q in (-1, 1):
            kasten(m, R, q * c - h, q * c + h, 0, .12, z0, z1, GRAU, unten=False)
            kasten(m, R, q * c - i, q * c + i, 0, .24, z0, z1, GRAU, unten=False)
            kasten(m, R, q * c - i - .05, q * c + i + .05, 0, .28, z0, z0 + .40, GRAU, unten=False)
    kasten(m, R, -4.1, 4.1, 0, .05, 18.0, 18.25, GRAU, unten=False)
    kasten(m, R, -.80, .80, 0, .12, 22.90, 23.12, GRAU)
    for q in (-1, 1):
        schneckenband(m, R, q, [(4.15, 21.5), *S_VOLUTE[::-1][1:]], [(6.1, 18.02), (5.6, 18.62), (5.1, 18.78), (4.55, 19.10), (4.10, 19.62), (3.80, 20.3), (3.62, 21.0), (3.58, 21.5)], (5.90, 18.55), .50, form, .08)
        schraege(m, R, q * 2.62, 25.98, 0, 26.98, [(hinten, 0), (.32, 0), (.32, .12), (.20, .20), (.08, .34), (hinten, .34), (hinten, 0)])
        quader(m, R, *sorted((q * 7.72 - .30, q * 7.72 + .30)), -.62, -.02, 18.03, 18.42, KUGEL)
        x, y, _ = R.p(q * 7.72, -.32, 0)
        kugel(m, x, y, 18.70, .30, KUPFER, 12, 8)
    x, y, _ = R.p(0, -.35, 0)
    drehkoerper(m, x, y, [(.30, 26.80), (.30, 27.05), (.14, 27.12), (.14, 27.2), (.27, 27.36), (.27, 27.58), (.10, 27.76), (0, 27.78)], 10, KUGEL)


# ---------------------------------------------------------------- Hofseiten, Nord- und Westwand
ECKEN = {'nordost': (-58.92, -291.97), 'kehle': (-100.12, -288.78), 'knick': (-100.05, -287.91), 'nordwest': (-115.63, -286.02), 'west': (-118.18, -312.77),
         'suedwest': (-120.36, -334.26), 'suedost': (-104.39, -336.32), 'hof': (-104.51, -335.57), 'turm': (-102.16, -310.45), 'turmost': (-96.1, -305.28), 'ost': (-58.94, -308.15)}
TURM = [(-96.01, -311.43), (-95.59, -305.47), (-101.44, -305.02), (-102.0, -310.98)]
WAND_OST, WAND_WEST, UEBER = 8.07, 7.86, .45  # halbe Breite der Flügel und Dachüberstand


def hoffenster(m, mf, R, a, b, z0, z1):
    """Dunkelrotes Flügelfenster, fast bündig im Putz"""
    loch = rechteck(a, b, z0, z1)
    laibung(m, R, loch, 0, loch, -.12, HOFPUTZ)
    fensterglas(m, mf, R, a, b, z0, z1, -.12, (z1 - .36 * (z1 - z0),), 5, .08)
    kasten(m, R, a - b / 2 - .05, a + b / 2 + .05, -.1, .05, z0 - .07, z0, '#C9B99E')
    return loch


def hoftor(m, mf, R, a):
    """Segmentbogen mit verglaster Tür, daneben die aufgeklappten Torflügel"""
    form = schieben(a, stich(2.9, FUSS, 5.62, 6.32))
    laibung(m, R, form[1:] + form[:1], .05, form[1:] + form[:1], -.45, HOFPUTZ)
    aussen = schieben(a, stich(3.26, FUSS, 5.62, 6.50))
    for i in range(1, len(form) - 1):  # Faschen um den Bogen
        blatt(m, R, [form[i], aussen[i], aussen[i + 1], form[i + 1]], .05, '#F1E6D0')
        m.flaeche([R.p(aussen[i][0], .05, aussen[i][1]), R.p(aussen[i][0], 0, aussen[i][1]), R.p(aussen[i + 1][0], 0, aussen[i + 1][1]), R.p(aussen[i + 1][0], .05, aussen[i + 1][1])], '#F1E6D0')
    for i, k in ((0, -1), (1, 1)):
        x0, x1 = form[i][0], aussen[i][0]
        tafel(m, R, min(x0, x1), max(x0, x1), FUSS, 5.62, .05, '#F1E6D0')
        kante(m, R, x1, 0, .05, FUSS, 5.62, '#F1E6D0', k > 0)
    T = versetzt(R, a, -.45)
    blatt(m, T, stich(2.9, FUSS, 5.62, 6.32), 0, GLAS)
    bogen_ = stich(2.9, FUSS, 5.62, 6.32)[2:]
    band(m, T, bogen_, .16, .05, BRETT)
    for x0, x1, z0, z1 in ((-1.45, -1.30, FUSS, 5.7), (1.30, 1.45, FUSS, 5.7), (-.09, .09, FUSS, 6.25), (-1.45, 1.45, 5.50, 5.66), (-1.45, 1.45, FUSS, 2.78), (-1.40, 1.40, 3.98, 4.08)):
        kasten(m, T, x0, x1, 0, .08, z0, z1, BRETT)
    for q in (-1, 1):
        for x in (.42, .72, 1.02):
            tafel(mf, T, q * x - .028, q * x + .028, 2.78, 5.50, .04, BRETT)
        F = versetzt(R, a + q * 2.10, .06)
        kasten(m, F, -.52, .52, 0, .08, 2.62, 5.58, TORFLUEGEL)
        band(mf, F, rechteck(0, .80, 2.80, 4.05), .025, .092, '#9FA59A', True)
        band(mf, F, rechteck(0, .80, 4.18, 5.42), .025, .092, '#9FA59A', True)
        band(mf, F, rechteck(0, .30, 4.66, 5.0), .05, .096, '#E9EAE4', True)
        tafel(mf, F, -.13, .13, 4.68, 4.98, .092, GLAS)
    return form


def putzwand(m, mf, von, nach, fenster, tore=(), z1=14.2, breit=1.0, farbe=HOFPUTZ):
    """Schlichte Wand mit Fensterreihen: fenster = [(Abstand vom Anfang, Unterkante, Oberkante[, Breite]), …]"""
    R, l = wand(von, nach)
    loecher = [hoftor(m, mf, R, a) for a in tore]
    for a, z0, z, *b in fenster:
        loecher.append(hoffenster(m, mf, R, a, b[0] if b else breit, z0, z))
    form = shapely.box(0, FUSS, l, z1)
    if loecher:
        form = form.difference(shapely.unary_union([Polygon(o) for o in loecher]))
    flicken(m, R, form, 0, farbe)
    return R, l


def traufe(m, R, a0, a1, z):
    """Hohlkehle unter dem Dachüberstand und Regenrinne. z = Höhe der Dachkante"""
    simsstueck(m, R, a0, a1, [(0, z - .42), (.05, z - .40), (.08, z - .24), (.24, z - .08), (UEBER, z - .01), (0, z + .30)], '#E4D7BF')
    simsstueck(m, R, a0, a1, [(UEBER - .02, z - .10), (UEBER + .10, z - .10), (UEBER + .14, z + .03), (UEBER - .02, z + .03)], '#8A7A66')


def seiten(m, mf):
    E = ECKEN
    zo, zw = FIRST - STEIL * (WAND_OST + UEBER), FIRST - STEIL * (WAND_WEST + UEBER)
    reihen = lambda achsen, *hoehen, b=1.0: [(a, z0, z1, b) for a in achsen for z0, z1 in hoehen]
    oben, mitte, unten = (11.86, 13.14), (8.35, 9.90), (3.9, 5.2)
    # Ostflügel zum Hof: Achsen vom Foto von 1891, die Tore im Erdgeschoss vom Foto des Platzes
    l = math.dist(E['turmost'], E['ost'])
    achsen = [l - s for s in (3.6, 8.45, 13.3, 18.15, 23.0, 27.85, 32.7)]
    R, l = putzwand(m, mf, E['turmost'], E['ost'], reihen(achsen, oben, mitte), achsen)
    traufe(m, R, .02, l + .3, zo)
    x, y, _ = R.p(l - 15.6, .14, 0)
    drehkoerper(m, x, y, [(.07, FUSS), (.07, zo - .05)], 6, '#8A7A66')
    # Westflügel zum Hof: Tore und erstes Obergeschoss nach dem Foto des Biergartens
    R, l = putzwand(m, mf, E['hof'], E['turm'], reihen((3.9, 6.5, 9.1, 11.72, 14.3, 16.94, 22.1), (8.12, 9.70), oben, b=1.35), (6.5, 11.72, 16.94, 22.1), z1=14.5)
    traufe(m, R, -.7, l + .1, zw)
    # Nordseite, Nordgiebel und Westseite ohne Vorlage: dieselben Reihen
    R, l = putzwand(m, mf, E['nordost'], E['kehle'], reihen([3.6 + 4.85 * i for i in range(8)], oben, mitte, unten))
    traufe(m, R, -.1, l, zo)
    putzwand(m, mf, E['kehle'], E['knick'], ())
    R, l = wand(E['knick'], E['nordwest'])
    fenster = reihen((2.9, 7.85, 12.8), oben, mitte, unten) + reihen((5.6, 10.1), (16.1, 17.5)) + reihen((7.85,), (20.2, 21.6))
    loecher = [Polygon(hoffenster(m, mf, R, a, b, z0, z1)) for a, z0, z1, b in fenster]
    first = l / 2
    form = Polygon([(0, FUSS), (l, FUSS), (l, 14.55), (first, FIRST - .06), (0, 14.55)])
    flicken(m, R, form.difference(shapely.unary_union(loecher)), 0, HOFPUTZ)
    R, l = putzwand(m, mf, E['nordwest'], E['west'], reihen([3.3 + 4.85 * i for i in range(5)], oben, mitte, unten), z1=14.5)
    traufe(m, R, 0, l, zw)
    R, l = putzwand(m, mf, E['west'], E['suedwest'], (), z1=14.5)
    traufe(m, R, 0, l - .3, zw)
    putzwand(m, mf, E['suedost'], E['hof'], (), z1=14.5)
    # Strebepfeiler an der Nordostecke
    R = OST
    for z0, z1, d in ((FUSS, 2.47, .06), (2.47, 7.30, 0), (3.27, 3.61, .04), (3.93, 4.26, .04), (4.60, 4.94, .04), (5.27, 5.61, .04), (5.92, 6.26, .04)):
        eckkasten(m, R, 8.5 + d / 2, .5 + d / 2, -2.45, -.80 + d, z0, z1)
    profilzug(m, [R.p(a, n, 0) for a, n in ((8.0, -.80), (9.0, -.80), (9.0, -2.45))], [(0, 7.05), (.10, 7.08), (.16, 7.22), (.28, 7.28), (.32, 7.42), (0, 7.50)], GRAU, oben=BLECH)
    koerper(m, versetzt(R, 0, -2.45), [(8.0, 7.45), (8.95, 7.45), (8.0, 8.55)], 0, 1.60, GRAU, BLECH)
    spirale(mf, R, 8.55, 5.78, .20, 1, 1.4, .03, -.75, FUGE, 14)
    R = Rahmen(ECKEN['nordost'], (-1, .0775))
    kasten(m, R, -.8, 1.7, -.3, 0, FUSS, 7.3, GRAU)


# ---------------------------------------------------------------- Dächer
def dachlinie(p, q):
    """Gerade als (Normale, Abstand), die Normale zeigt nach rechts"""
    d = np.array((q[0] - p[0], q[1] - p[1])) / math.dist(p, q)
    n = np.array((d[1], -d[0]))
    return n, n @ np.array(p)


FIRSTE = {'ost': dachlinie((-108.711, -296.219), (-58.391, -300.106)), 'west': dachlinie((-112.404, -335.32), (-107.837, -286.966))}  # Abstand nach Süden und nach Osten


def kreuz(g, d, h, e):
    """Schnitt zweier Geraden, um d und e verschoben"""
    return tuple(np.linalg.solve(np.array([g[0], h[0]]), np.array((g[1] + d, h[1] + e))))


def dachhoehe(name, p):
    n, c = FIRSTE[name]
    d = abs(n @ np.array(p[:2]) - c)
    # Die Kuppe des Ostflügels ist abgeflacht
    return FIRST_OST - d * (FIRST_OST - FIRST + 1.3 * STEIL) / 1.3 if name == 'ost' and d < 1.3 else FIRST - STEIL * d


def dachstueck(m, name, punkte):
    for t in shapely.constrained_delaunay_triangles(Polygon(punkte)).geoms:
        dach(m, [(*p, dachhoehe(name, p)) for p in list(t.exterior.coords)[:3]])


def gaube(m, name, entlang, d, tief=1.45, b=1.1, h=.85):
    """Kleine Schleppgaube. entlang = Punkt neben dem First (Ost oder Nord), d = Abstand der Vorderkante vom First, Vorzeichen wie dort"""
    n, c = FIRSTE[name]
    n = n * (1 if d > 0 else -1)
    u = np.array((-n[1], n[0]))  # von vorn gesehen nach rechts
    k = 0 if name == 'ost' else 1
    fuss = n * abs(d) + n * c * (1 if d > 0 else -1)
    fuss = fuss + u * (entlang - fuss[k]) / u[k]
    R = Rahmen(fuss, u)
    z = FIRST - STEIL * abs(d)
    hinten = min(tief, abs(d) - (1.32 if name == 'ost' else .12))  # nicht über den First hinaus
    zh = z + hinten * STEIL + .03
    wange = '#CDBFA9'
    kasten_ = [(-b / 2, z - .1), (b / 2, z - .1), (b / 2, z + h), (-b / 2, z + h)]
    blatt(m, R, kasten_, 0, wange)
    tafel(m, R, -b / 2 + .12, b / 2 - .12, z + .14, z + h - .10, .015, '#3B322C')
    for q in (-1, 1):
        x = q * b / 2
        m.flaeche([R.p(x, 0, z - .1), R.p(x, -hinten, zh - .1), R.p(x, -hinten, zh), R.p(x, 0, z + h)][::q], wange)
    steig = (zh - z - h) / hinten
    v, s = .16, b / 2 + .07
    dach(m, [R.p(-s, v, z + h - steig * v), R.p(s, v, z + h - steig * v), R.p(s, -hinten, zh), R.p(-s, -hinten, zh)])


def daecher(m, mf):
    ost, west = FIRSTE['ost'], FIRSTE['west']
    vorn, zeuggasse = (OST.n[:2], OST.n[:2] @ OST.o[:2]), (SUED.n[:2], SUED.n[:2] @ SUED.o[:2])
    nord = dachlinie(ECKEN['nordwest'], ECKEN['knick'])
    nord = (-nord[0], -nord[1])
    to, tw = WAND_OST + UEBER, WAND_WEST + UEBER
    X = lambda dw, do: kreuz(west, dw, ost, do)
    beginn = -1.55  # hinter dem Schaugiebel liegt eine tiefere Blechkehle, sonst schaut das Dach über die Voluten
    V = lambda do, n=beginn: kreuz(vorn, n, ost, do)
    knick = (FIRST - FIRST_OST) / STEIL
    aussen = 6.45  # so weit reichen die Voluten, daneben ist der Giebel höher als das Dach
    tiefer = lambda p: (*p, dachhoehe('ost', p) - 1.05)
    voll = lambda p: (*p, dachhoehe('ost', p))
    for s in (-1, 1):
        dachstueck(m, 'ost', [V(s * to, -.6), V(s * aussen, -.6), V(s * aussen), V(s * 1.3), X(1.3, s * 1.3), X(tw, s * tw), X(tw, s * to)])
        dachstueck(m, 'ost', [V(s * 1.3), V(0), X(knick, 0), X(1.3, s * 1.3)])
        for d0, d1 in ((0, 1.3), (1.3, aussen)):
            a, b, c, d = V(s * d0), V(s * d1), V(s * d1, -.6), V(s * d0, -.6)
            dach(m, [tiefer(a), tiefer(b), tiefer(c), tiefer(d)], BLECH)
            m.flaeche([voll(a), tiefer(a), tiefer(b), voll(b)][::-s], GRAU)
        m.flaeche([voll(b), tiefer(b), tiefer(c), voll(c)][::-s], GRAU)
    N, S = (lambda d: kreuz(nord, .14, west, d)), (lambda d: kreuz(zeuggasse, -.5, west, d))
    dachstueck(m, 'west', [N(tw), N(0), X(0, 0), X(knick, 0), X(1.3, -1.3), X(tw, -tw)])
    dachstueck(m, 'west', [S(tw), S(0), X(0, 0), X(knick, 0), X(1.3, 1.3), X(tw, tw)])
    dachstueck(m, 'west', [N(0), N(-tw), S(-tw), S(0)])
    # Ortgang am Nordgiebel: Stirn und Untersicht
    for s in (-1, 1):
        a, b, c, d = N(0), N(s * tw), kreuz(nord, 0, west, s * tw), kreuz(nord, 0, west, 0)
        z = lambda p, t: (*p, dachhoehe('west', p) - t)
        m.flaeche([z(a, .18), z(b, .18), z(b, 0), z(a, 0)][::-s], '#D8CBB4')
        m.flaeche([z(a, .18), z(d, .18), z(c, .18), z(b, .18)][::-s], '#D8CBB4')
        m.flaeche([z(b, .18), z(c, .18), z(c, 0), z(b, 0)][::-s], '#D8CBB4')
    # Firstziegel
    for a, b, za, zb in ((V(0), X(knick, 0), FIRST_OST, FIRST_OST), (N(0), S(0), FIRST, FIRST)):
        stange(m, (*a, za - .02), (*b, zb - .02), .13, '#B9502F')
    gaubenreihen(m)
    turm(m, mf)


def gaubenreihen(m):
    """Reihen von oben nach unten, im Luftbild gezählt"""
    vier = (2.1, 3.9, 5.65, 7.4)
    for x in (-63.7, -68.7, -73.7, -78.8, -84.7, -90.0):
        for d in vier:
            gaube(m, 'ost', x, d)
    for x, d in ((-97.0, 2.1), (-97.0, 3.9), (-71.1, 7.2), (-67.2, 7.4)) + tuple((-73.7, -d) for d in vier) + ((-84.2, -7.0), (-97.0, -7.3), (-97.6, -5.6), (-96.6, -4.0), (-97.2, -2.2)):
        gaube(m, 'ost', x, d)
    for y in (-311.8, -316.6, -322.0, -327.4, -332.0):
        for d in vier:
            gaube(m, 'west', y, d)
    for y, d in ((-306.5, 2.1), (-306.5, 3.9), (-288.9, 3.4), (-288.9, 5.2), (-314.7, -6.6)) + tuple((y, -d) for y in (-288.3, -293.5, -298.6, -303.6, -308.0, -313.0, -318.7, -323.5, -328.7) for d in (2.6, 4.5)):
        gaube(m, 'west', y, d)


def turm(m, mf):
    """Treppenturm im inneren Eck mit Zeltdach, dahinter eine Blechkehle"""
    trauf, spitze, k = 20.1, (-98.69, -308.31, 24.85), 4
    fuss = [TURM[0], (-95.56, -305.05), TURM[2], (-102.25, -310.96)]  # bis in die Wände der Flügel
    for i in range(k):
        R, l = wand(fuss[i], fuss[(i + 1) % k])
        fenster = {0: [(l / 2, z, z + 1.25, .85) for z in (6.2, 9.4, 12.6, 16.4)], 3: [(l / 2, z, z + 1.25, .85) for z in (4.6, 7.8, 11.0, 14.2, 17.2)]}.get(i, [])
        loecher = [Polygon(hoffenster(m, mf, R, a, b, z0, z1)) for a, z0, z1, b in fenster]
        form = shapely.box(0, FUSS if i in (0, 3) else 12.5, l, trauf + .1)
        flicken(m, R, form.difference(shapely.unary_union(loecher)) if loecher else form, 0, HOFPUTZ)
    profilzug(m, TURM, [(0, trauf - .50), (.06, trauf - .46), (.10, trauf - .28), (.26, trauf - .10), (.36, trauf - .02), (0, trauf + .25)], '#E4D7BF', zu=True)
    mitte = np.mean(TURM, 0)
    rand_ = [tuple(mitte + (np.array(p) - mitte) * (1 + .42 / abs(np.array(p) - mitte).max())) for p in TURM]
    for i in range(k):
        dach(m, [(*rand_[i], trauf - .05), (*rand_[(i + 1) % k], trauf - .05), spitze])
    x, y, z = spitze
    drehkoerper(m, x, y, [(.16, z - .22), (.10, z + .05), (.05, z + .35), (.13, z + .52), (.13, z + .66), (0, z + .80)], 6, EISEN)
    ost, west = FIRSTE['ost'], FIRSTE['west']
    X = lambda dw, do: kreuz(west, dw, ost, do)
    z = 18.05
    d = (FIRST - z) / STEIL
    nw, no, sw = TURM[2], TURM[1], TURM[3]
    a, b = X(d, d), kreuz(west, d, dachlinie(sw, TURM[0]), 0)
    c = kreuz(ost, d, dachlinie(TURM[0], no), 0)
    platte(m, [a, b, sw, nw, no, c][::-1], z, '#A9ACAC')
    # Stirnseiten der Kehle bis auf die Dachflächen, sie schließen an die Wände des Turms an
    for (p, q), name in (((b, fuss[3]), 'west'), ((c, fuss[1]), 'ost')):
        e = [(*p, z), (*q, z), (*q, min(z, dachhoehe(name, q)) - .1)]
        m.flaeche(e, '#A9ACAC')
        m.flaeche(e[::-1], '#A9ACAC')


def zeughaus():
    m = Netz()
    fein = {name: Netz() for name in ('schauseite', 'sued', 'hof')}
    schauseite(m, fein['schauseite'])
    suedgiebel(m, fein['sued'])
    seiten(m, fein['hof'])
    daecher(m, fein['hof'])
    for n in (m, *fein.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Zeughaus': {'Stein': m}, **{f'Zeughaus_{name}_fein': {'Stein': n} for name, n in fein.items()}}
