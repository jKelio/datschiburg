"""Perlachturm und St. Peter am Perlach mit Läden, Südportal, Stützmauer und Treppe.
Grundrisse und Dächer folgen dem amtlichen Gebäudemodell (LoD2). Die Gliederung des Turms fehlt dort, darum stammen seine Höhen
aus acht freien Fotos mit gelöster Kamera. Sie treffen den amtlichen Umgang auf 0,1 m und die belegte Gesamthöhe von 70 m.
Gebaut ist der Zustand vor der Sanierung, die 2025 begann. Koordinaten: Ost, Nord, Höhe über dem Rathausplatz."""
from kirche import *

FUSS = -8.4  # tiefer als das Gelände am Perlachberg, bis dort reichen alle Wände
PUTZ, QUADER, QUADERHELL, FUGE = '#F1EFE7', '#9F9A8A', '#B4AFA0', '#7B766A'
TUFFGRAU, TUFFHELL, WETTER, SIMS = '#A69B8A', '#B9AE9C', '#978D7D', '#4C4741'
KIRCHGRAU, KIRCHHELL, FIRSTSTEIN = '#A5A39B', '#E6E3DA', '#3F3C39'
BLECH, PATINA, FALZ, ROHR = '#8CC3AE', '#93B286', '#63A28B', '#5B8D7D'
LADEN, PFOSTEN, LADENSOCKEL, PUTZMAUER, DECKSTEIN = '#40342D', '#D9CBC0', '#BFB0A5', '#A5937A', '#BDB2A0'
ZIEGELROT, RINNE = '#CB5530', '#4B4540'

ECKEN = [(21.44, 27.66), (22.50, 20.35), (29.16, 21.39), (28.09, 28.70)]  # Turmschaft: NW, SW, SO, NO
A, B, C, D = (20.56, 33.86), (23.44, 13.88), (30.07, 14.92), (27.21, 34.75)  # Sockelbau: NW, SW, SO, NO
K1, K2, K3, K4 = (29.92, 16.17), (49.18, 18.88), (46.78, 36.62), (27.39, 33.54)  # Kirche: SW, SO, NO, NW
MITTE = np.array((25.2975, 24.525))
OST, SUED = np.array((.9896, .1434)), np.array((.1434, -.9896))  # Achsen des Turms


def ort(a, b):
    """Punkt, a Meter östlich und b Meter südlich der Turmachse"""
    return MITTE + OST * a + SUED * b


# ---------------------------------------------------------------- Bauteile
def versatz(P, n, zu=True):
    """Umriss (gegen den Uhrzeigersinn) um n nach außen verschieben"""
    P, aus = [np.array(p[:2], float) for p in P], []
    for i, b in enumerate(P):
        a, c = P[i - 1], P[(i + 1) % len(P)]
        if not zu:
            a, c = (b - (c - b) if i == 0 else a), (b + (b - a) if i == len(P) - 1 else c)
        u, v = ((q - p) / np.linalg.norm(q - p) for p, q in ((a, b), (b, c)))
        nu, nv = np.array((u[1], -u[0])), np.array((v[1], -v[0]))
        aus.append(b + (nu + nv) * n / (1 + nu @ nv))
    return aus


def umlauf(m, P, profil, farbe, zu=True):
    """Wand oder Gesims um einen Umriss. profil: [(Ausladung, Höhe), …] von unten nach oben, farbe: eine oder je Streifen eine"""
    E = [versatz(P, n, zu) for n, _ in profil]
    for j, ((_, z0), (_, z1)) in enumerate(zip(profil, profil[1:])):
        for i in range(len(P) - (not zu)):
            k = (i + 1) % len(P)
            m.flaeche([(*E[j][i], z0), (*E[j][k], z0), (*E[j + 1][k], z1), (*E[j + 1][i], z1)], farbe if isinstance(farbe, str) else farbe[j])


def kappen(m, punkte, profil, farbe, anfang=False, ende=False):
    """Schließt die Enden eines Gesimses, das umlauf() mit zu=False gezogen hat"""
    n, z = profil[-1]
    profil = [*profil, (0, z)] if n > 0 else profil
    for ja, p, q, s in ((anfang, punkte[0], punkte[1], 1), (ende, punkte[-1], punkte[-2], -1)):
        if ja:
            f = np.array(p, float) - q
            lochwand(m, Rahmen(p, (-f[1], f[0])), [(s * a, b) for a, b in profil][::s], [], 0, farbe)


def wandzug(m, punkte, farbe, z0=FUSS):
    """Wände entlang [(x, y, Oberkante), …]"""
    for (x0, y0, a), (x1, y1, b) in zip(punkte, punkte[1:]):
        m.flaeche([(x0, y0, z0), (x1, y1, z0), (x1, y1, b), (x0, y0, a)], farbe)


def bogenfeld(a0, a1, z0, z1, k, fuss=.13, tief=.16, n=4):
    """Umriss eines Putzfelds, das oben an einen Rundbogenfries stößt: k Bögen mit Scheitel z1, dazwischen kleine Konsolen"""
    w = (a1 - a0) / k
    r = (w - fuss) / 2
    zk = z1 - r
    P = [(a0, z0), (a1, z0), (a1, zk - tief), (a1 - fuss / 2, zk - tief)]
    for i in range(k - 1, -1, -1):
        c = a0 + (i + .5) * w
        P += [(c + r * math.cos(math.pi * j / n), zk + r * math.sin(math.pi * j / n)) for j in range(n + 1)] + [(c - r, zk - tief)]
        P.append((c - w + r, zk - tief) if i else (a0, zk - tief))
    return P


def steigfries(boegen, r, a0, a1, z0, fuss=.42, n=3):
    """Umriss eines Felds unter einem steigenden Rundbogenfries. boegen: [(Mitte, Scheitel), …] von links nach rechts"""
    P = [(a0, z0), (a1, z0)]
    for i in range(len(boegen) - 1, -1, -1):
        c, z = boegen[i]
        P += [(c + r * math.cos(math.pi * j / n), z - r + r * math.sin(math.pi * j / n)) for j in range(n + 1)]
        if i:
            tief = min(z, boegen[i - 1][1]) - fuss
            P += [(c - r, tief), (boegen[i - 1][0] + r, tief)]
    return P


def feld(m, R, umriss, n, farbe, kante, loecher=()):
    """Vertieftes Putzfeld hinter einer Öffnung der Wand"""
    laibung(m, R, umriss, 0, umriss, n, kante)
    lochwand(m, R, umriss, list(loecher), n, farbe)


def rundfenster(m, R, a, b, z0, z1, bi, zi0, zi1, n, tief, rahmen, glas=GLAS, rand=.16, innen=None, k=8):
    """Rundbogenfenster in der Fläche n: flacher Rahmen, schräges Gewände, Scheibe. Liefert die Öffnung für die Wand."""
    F = versetzt(R, a, n)
    aussen, mitte, scheibe_ = bogenrund(b, z0, z1, k), bogenrund(b - 2 * rand, z0 + rand, z1 - rand, k), bogenrund(bi, zi0, zi1, k)
    laibung(m, F, aussen, 0, mitte, 0, rahmen)
    laibung(m, F, mitte, 0, scheibe_, -tief, innen or rahmen)
    blatt(m, F, scheibe_, -tief, glas)
    return [(a + x, z) for x, z in aussen]


def baluster(m, R, a, z0, z1, d=1., farbe=TUFFHELL):
    x, y, _ = R.p(a, 0, 0)
    h = z1 - z0
    drehkoerper(m, x, y, [(.075 * d, z0), (.055 * d, z0 + .12 * h), (.115 * d, z0 + .36 * h), (.05 * d, z0 + .80 * h), (.09 * d, z1)], 4, farbe, math.pi / 4 + math.atan2(R.u[1], R.u[0]))


def balustrade(m, p, q, z0, z1, pfosten=(), abstand=.33, farbe=TUFFHELL):
    """Steinbrüstung von p nach q. pfosten: Stellen der Pfeiler zwischen den Enden"""
    R, l = wand(p, q)
    quader(m, R, 0, l, -.13, .13, z0, z0 + .13, farbe)
    quader(m, R, -.05, l + .05, -.17, .17, z1 - .17, z1, farbe, boden=True)
    stellen = [0., *pfosten, l]
    for a in stellen:
        a = min(max(a, .16), l - .16)
        quader(m, R, a - .16, a + .16, -.14, .14, z0 + .13, z1 - .17, farbe, deckel=False)
    for a, b in zip(stellen, stellen[1:]):
        k = max(1, round((b - a - .36) / abstand))
        for i in range(k):
            baluster(m, R, a + .18 + (b - a - .36) * (i + .5) / k, z0 + .13, z1 - .17, farbe=farbe)


def zapfen(m, x, y, z, s=1., farbe=TUFFHELL):
    """Pinienzapfen aus Stein auf einem kleinen Fuß"""
    drehkoerper(m, x, y, [(r * s, z + h * s) for r, h in ((.17, 0), (.17, .07), (.07, .14), (.10, .22), (.24, .36), (.25, .50), (.17, .68), (0, .82))], 7, farbe)


# ---------------------------------------------------------------- Turmschaft
#         Ecken, Breite der Ecklisene, Abstand der Schallfenster von der Mitte, Bögen je Fries
SEITEN = {'West': (0, 1, .95, 1.12, 9), 'Süd': (1, 2, 1.32, .98, 7), 'Ost': (2, 3, .95, 1.12, 9), 'Nord': (3, 0, 1.16, .98, 7)}


def schaft(m):
    for name, (i, j, li, ab, k) in SEITEN.items():
        R, l = wand(ECKEN[i], ECKEN[j])
        c, a0, a1, n = l / 2, li, l - li, -.12
        felder = [bogenfeld(a0, a1, 13.1, 21.38, k), [(a0, 21.7), (a1, 21.7), (a1, 26.85), (a0, 26.85)], bogenfeld(a0, a1, 27.02, 31.42, k),
                  [(a0, 32.40), (a1, 32.40), (a1, 37.25), (a0, 37.25)], bogenfeld(a0, a1, 37.42, 42.24, k)]
        fenster = [[] for _ in felder]
        if name == 'West':
            fenster[0].append(rundfenster(m, R, c + .1, .86, 13.7, 15.45, .46, 13.95, 15.2, n, .28, QUADERHELL, rand=.10, k=6))
        elif name == 'Süd':
            fenster[0].append(rundfenster(m, R, c, 1.04, 18.55, 20.48, .56, 18.85, 20.18, n, .28, QUADERHELL, rand=.12, k=6))
        elif name == 'Nord':
            for a in (-.45, .45):
                fenster[0].append(rundfenster(m, R, c + a, .80, 18.4, 20.35, .56, 18.6, 20.18, n, .28, QUADERHELL, rand=.08, k=6))
        if name != 'West':  # Doppelfenster mit Säule
            doppelfenster(m, R, c, n)
            fenster[2].append([(c + x, z) for x, z in DOPPELBOGEN])
        for s in (-ab, ab):
            fenster[4].append(schallfenster(m, R, c + s, n))
        lochwand(m, R, [(0, 12.9), (l, 12.9), (l, 42.5), (0, 42.5)], felder, 0, QUADER)
        for f, w in zip(felder, fenster):
            feld(m, R, f, n, PUTZ, QUADER, w)
        for z in (21.54, 26.85, 37.25):
            quader(m, R, a0 - .06, a1 + .06, n, .08, z, z + .17, SIMS, boden=True)
        zifferblatt(m, R, c, 35.0, 2.02, n)
    umlauf(m, ECKEN, [(0, 31.72), (.05, 31.80), (.10, 32.02), (.24, 32.12), (.24, 32.22), (0, 32.45)], [QUADER] * 3 + [FALZ, BLECH])
    umlauf(m, ECKEN, [(0, 42.40), (.08, 42.50), (.13, 42.68), (.28, 42.82), (.39, 42.92), (.39, 43.10), (-1., 43.12)], QUADER)
    P = versatz(ECKEN, .20)
    for i in range(4):
        l = math.dist(P[i], P[(i + 1) % 4])
        balustrade(m, P[i], P[(i + 1) % 4], 43.1, 44.28, (l * .27, l / 2, l * .73))


DOPPELBOGEN = [(-1.2, 27.05), (1.2, 27.05)] + [(.6 + .6 * math.cos(math.pi * i / 6), 29.8 + .6 * math.sin(math.pi * i / 6)) for i in range(6)] + \
              [(0, 29.95)] + [(-.6 + .6 * math.cos(math.pi * i / 6), 29.8 + .6 * math.sin(math.pi * i / 6)) for i in range(1, 7)]


def doppelfenster(m, R, a, n):
    """Zwei Rundbogenfenster unter einem gemeinsamen Rahmen, dazwischen eine Säule"""
    F = versetzt(R, a, n)
    scheiben = [[(s * .55 + x, z) for x, z in bogenrund(.78, 27.3, 30.12, 6)] for s in (-1, 1)]
    lochwand(m, F, DOPPELBOGEN, scheiben, 0, QUADERHELL)
    for p in scheiben:
        laibung(m, F, p, 0, p, -.35, QUADERHELL)
        blatt(m, F, p, -.35, GLAS)
        c = p[0][0] + .39
        for z in (28.0, 28.7, 29.4):
            tafel(m, F, c - .39, c + .39, z - .025, z + .025, -.32, EISEN)
        tafel(m, F, c - .02, c + .02, 27.3, 30.0, -.32, EISEN)
    x, y, _ = F.p(0, .03, 0)
    drehkoerper(m, x, y, [(.13, 27.3), (.13, 27.42), (.085, 27.5), (.085, 29.3), (.16, 29.55), (.16, 29.72)], 6, TUFFHELL)


def schallfenster(m, R, a, n):
    """Schallöffnung der Glockenstube mit Holzlamellen, unten zugemauert"""
    auf = rundfenster(m, R, a, 1.66, 37.46, 41.25, 1.04, 37.78, 40.80, n, .42, QUADERHELL, DUNKEL, rand=.20)
    F = versetzt(R, a, n)
    quader(m, F, -.52, .52, -.42, -.30, 37.78, 38.50, QUADERHELL)
    quader(m, F, -.54, .54, -.42, -.22, 38.50, 38.60, QUADERHELL, boden=True)
    for i in range(10):
        z = 38.72 + i * .205
        b = .52 if z < 40.24 else math.sqrt(max(.52 ** 2 - (z + .05 - 40.28) ** 2, .01))
        m.flaeche([F.p(-b, -.28, z), F.p(b, -.28, z), F.p(b, -.40, z + .15), F.p(-b, -.40, z + .15)], '#6C655A')
    return auf


def strichzahl(m, F, z, r, w, text, rad, h, farbe=GOLD):
    """Römische Zahl auf dem Zifferblatt, Füße zur Mitte. w: Winkel im Uhrzeigersinn ab oben, rad: mittlerer Radius, h: Höhe"""
    breit = {'I': .070, 'V': .135, 'X': .135}
    aussen, quer = np.array((math.sin(w), math.cos(w))), np.array((math.cos(w), -math.sin(w)))
    t = -sum(breit[c] for c in text) / 2
    for c in text:
        b = breit[c]
        for x0, x1 in {'I': ((.5, .5),), 'V': ((.5, .12), (.5, .88)), 'X': ((.12, .88), (.88, .12))}[c]:  # unten, oben
            p, q = ((rad + s * h / 2) * aussen + (t + x * b) * quer for s, x in ((-1, x0), (1, x1)))
            band(m, F, [(p[0] * r, z + p[1] * r), (q[0] * r, z + q[1] * r)], .034 * r, .10, farbe)
        t += b


def zifferblatt(m, R, a, z, r, n):
    """Schwarzes Blatt mit vier goldenen Ringen, Stunden außen, Viertelstunden innen"""
    F = versetzt(R, a, n)
    koerper(m, F, ring(0, z, r, 28), -.02, .06, '#23262B')
    for q, b in ((.975, .035), (.72, .022), (.50, .022), (.27, .022)):
        band(m, F, ring(0, z, r * q, 28), r * b, .09, GOLD, True)
    for i, text in enumerate('XII I II III IIII V VI VII VIII IX X XI'.split()):
        strichzahl(m, F, z, r, math.pi * i / 6, text, .85, .19)
        w = math.pi * (i + .5) / 6
        scheibe(m, F, .85 * r * math.sin(w), z + .85 * r * math.cos(w), .022 * r, .10, GOLD, 4)
    for i, text in enumerate(('IIII', 'I', 'II', 'III')):
        strichzahl(m, F, z, r, math.pi * i / 2, text, .61, .15)
    for w, vorn, hinten, b in ((math.radians(305), .52, -.34, .055), (math.radians(52), .80, -.30, .042)):  # zehn nach zehn
        e, q = np.array((math.sin(w), math.cos(w))), np.array((math.cos(w), -math.sin(w)))
        P = [(e * u + q * v) * r for u, v in ((hinten, b * .4), (.1, b), (vorn - .14, b * .7), (vorn - .10, b * 2.2), (vorn, 0), (vorn - .10, -b * 2.2), (vorn - .14, -b * .7), (.1, -b), (hinten, -b * .4))]
        lochwand(m, F, [(x, z + y) for x, y in P], [], .13, GOLD)
        scheibe(m, F, e[0] * hinten * r, z + e[1] * hinten * r, .075 * r, .14, GOLD, 8)
    scheibe(m, F, 0, z, .09 * r, .15, GOLD, 10)


# ---------------------------------------------------------------- Aufsatz: Viereck, Achteck, Haube, Laterne, Cisa
def achteck(hx, hy, cx, cy):
    """Ecken gegen den Uhrzeigersinn ab der Westseite. hx, hy: halbe Tiefe nach Osten und Süden, cx, cy: halbe Breite der Seiten"""
    return [ort(a, b) for a, b in ((-hx, -cy), (-hx, cy), (-cx, hy), (cx, hy), (hx, cy), (hx, -cy), (cx, -hy), (-cx, -hy))]


def stapel(m, grund, ringe, farbe):
    """Körper aus verkleinerten Kopien eines Umrisses um die Turmachse. ringe: [(Faktor, Höhe), …] von unten nach oben"""
    E = [[MITTE + (p - MITTE) * s for p in grund] for s, _ in ringe]
    for j, ((_, z0), (_, z1)) in enumerate(zip(ringe, ringe[1:])):
        for i in range(len(grund)):
            k = (i + 1) % len(grund)
            m.flaeche([(*E[j][i], z0), (*E[j][k], z0), (*E[j + 1][k], z1), (*E[j + 1][i], z1)], farbe)


def viereck(m):
    """Tuffsteingeschoss über dem Umgang mit Blendbögen, darüber das Pultdach zum Achteck"""
    P = [ort(-2.8, -3.11), ort(-2.8, 3.11), ort(2.8, 3.11), ort(2.8, -3.11)]
    for i, (ab, b) in enumerate(((.56, .54), (.30, .42), (.30, .42), (.30, .42))):  # West, Süd, Ost, Nord
        R, l = wand(P[i], P[(i + 1) % 4])
        c, w = l / 2, l * .225
        auf = [[(c + s * ab + x, z) for x, z in ((-b / 2, 46.8), (b / 2, 46.8), (b / 2, 47.72), (-b / 2, 47.72))] for s in (-1, 1)]
        tuer = [(c - .33, 43.13), (c + .33, 43.13), (c + .33, 45.2), (c - .33, 45.2)]
        lochwand(m, R, [(0, 43.), (l, 43.), (l, 48.2), (0, 48.2)], auf + [tuer], 0, TUFFGRAU)
        for p, farbe in (*((p, GLAS) for p in auf), (tuer, HOLZ)):
            laibung(m, R, p, 0, p, -.22, TUFFGRAU)
            blatt(m, R, p, -.22, farbe)
        for s in (-1, 0, 1):  # drei Felder mit je zwei Bögen, dazwischen Rundstäbe
            f = c + s * (w + .09)
            for q in (-1, 1):
                band(m, R, [(f + q * w / 4 + x, z) for x, z in ring(0, 47.86, w / 4 - .03, 12)[:7]], .09, .05, TUFFHELL)
        for a in (c - 1.5 * w - .13, c - .5 * w - .045, c + .5 * w + .045, c + 1.5 * w + .13):
            quader(m, R, a - .05, a + .05, 0, .06, 43.1, 47.9, TUFFHELL, deckel=False)
        if i == 1:  # Sonnenuhr
            quader(m, R, c - .42, c + .42, 0, .05, 45.72, 46.68, '#E9E3D3', boden=True)
            for w_ in range(-60, 61, 20):
                x, z = math.sin(math.radians(w_)), -math.cos(math.radians(w_))
                band(m, R, [(c + .08 * x, 46.58 + .08 * z), (c + x * min(.38, .8 * abs(z)), 46.58 + .78 * z)], .025, .07, SIMS)
    umlauf(m, P, [(0, 48.15), (.06, 48.22), (.17, 48.36), (.17, 48.47), (-.75, 48.66)], [TUFFGRAU, TUFFGRAU, SIMS, '#7D776C'])


def oktogon(m):
    P = achteck(2.70, 3.10, 1.27, 1.67)
    umlauf(m, P, [(.05, 48.45), (.05, 48.85), (0, 48.88)], TUFFGRAU)
    for i in range(8):
        R, l = wand(P[i], P[(i + 1) % 8])
        c = l / 2
        stellen = ((-.84, .66), (.84, .66)) if i % 4 == 0 else ((0., 1.16),)
        auf = [[(c + a + x, z) for x, z in bogenrund(b, 48.88, 53.12, 8)] for a, b in stellen]
        lochwand(m, R, [(0, 48.88), (l, 48.88), (l, 53.9), (0, 53.9)], auf, 0, TUFFGRAU)
        for (a, b), p in zip(stellen, auf):
            F = versetzt(R, c + a)
            laibung(m, R, p, 0, p, -.45, TUFFGRAU)
            blatt(m, R, p, -.45, DUNKEL)
            k = 7 if b > 1 else 4
            for s in range(k):  # Gitter
                x = b * ((s + .5) / k - .5)
                tafel(m, F, x - .02, x + .02, 49.95, 53.12 - b / 2 + math.sqrt(b * b / 4 - x * x) - .04, -.24, '#55514C')
            for z in (49.95, 51.05, 52.40):
                quader(m, F, -b / 2, b / 2, -.27, -.20, z - .05, z + .05, '#77726A', boden=True)
            quader(m, F, -b / 2, b / 2, -.30, -.05, 49.62, 49.78, TUFFHELL, boden=True)
            G = versetzt(F, 0, -.17)
            for s in range(4 if b > 1 else 2):
                baluster(m, G, b * ((s + .5) / (4 if b > 1 else 2) - .5), 48.88, 49.62)
            for q in (-1, 1):  # Kämpfer und Bogenrahmen
                quader(m, F, *sorted((q * b / 2, q * (b / 2 + .16))), 0, .07, 53.12 - b / 2 - .12, 53.12 - b / 2 + .02, TUFFHELL, boden=True)
            band(m, F, [(x, z) for x, z in ring(0, 53.12 - b / 2, b / 2 + .07, 16)[:9]], .14, .035, TUFFHELL)
            koerper(m, F, [(-.07, 53.04), (.07, 53.04), (.12, 53.74), (-.12, 53.74)], 0, .10, TUFFHELL)
        pf = [(0, .40), (l - .40, l)] + ([(c - .36, c + .36)] if i % 4 == 0 else [])
        for a0, a1 in pf:
            quader(m, R, a0, a1, 0, .07, 48.88, 53.22, TUFFHELL, deckel=False)
            quader(m, R, a0 - (.04 if a0 else 0), a1 + (.04 if a1 < l else 0), 0, .13, 53.22, 53.76, TUFFHELL, boden=True)
            quader(m, R, a0, a1, 0, .11, 48.88, 49.12, TUFFHELL)
    umlauf(m, P, [(0, 53.74), (.12, 53.80), (.12, 53.93), (.07, 53.97), (.07, 54.17), (.14, 54.26), (.14, 54.36), (.25, 54.58), (.25, 54.75), (-.2, 54.77)], TUFFGRAU)


def haube(m):
    """Geschweifte Haube und offene Laterne. Die Profile sind aus den Silhouetten dreier Fotos berechnet (Faktor zum Umriss, Höhe)."""
    P = achteck(3.0, 3.43, 1.35, 1.80)
    stapel(m, P, [(.86, 54.76), (.985, 54.75)], KUPFER)
    glocke = [(.985, 54.75), (.985, 54.81), (.962, 54.87), (.966, 55.30), (.980, 55.60), (.968, 55.90), (.936, 56.20), (.900, 56.36), (.851, 56.50), (.743, 56.80), (.622, 57.10), (.510, 57.40), (.430, 57.70), (.366, 58.00),
              (.310, 58.40), (.274, 58.80), (.262, 59.05)]
    stapel(m, P, glocke, KUPFER)
    for i in range(8):  # Stehfalze
        p, q = P[i], P[(i + 1) % 8]
        for t in ((.25, .5, .75) if i % 4 == 0 else (1 / 3, 2 / 3)):
            g = p + (q - p) * t
            quer = (q - p) / np.linalg.norm(q - p) * .035
            for (s0, z0), (s1, z1) in zip(glocke[2:-3], glocke[3:-2]):
                a, b = (MITTE + (g - MITTE) * (s + .008) for s in (s0, s1))
                m.flaeche([(*(a - quer), z0 + .02), (*(a + quer), z0 + .02), (*(b + quer), z1 + .02), (*(b - quer), z1 + .02)], FALZ)
    stapel(m, P, [(.262, 59.03), (.335, 59.10), (.335, 59.17), (.272, 59.53), (.01, 59.56)], FALZ)
    L = [MITTE + (p - MITTE) * .252 for p in P]
    for i in range(8):  # Laterne, durchsichtig
        R, l = wand(L[i], L[(i + 1) % 8])
        o = [(l / 2 + x, z) for x, z in bogenrund(l * .56, 59.66, 61.64, 6)]
        rand = [(0, 59.52), (l, 59.52), (l, 61.92), (0, 61.92)]
        lochwand(m, R, rand, [o], 0, KUPFER)
        H = Rahmen(R.p(0, -.09, 0)[:2], -R.u[:2])
        lochwand(m, H, [(-a, z) for a, z in rand[::-1]], [[(-a, z) for a, z in o[::-1]]], 0, FALZ)
        laibung(m, R, o, 0, o, -.09, FALZ)
    x, y = MITTE
    drehkoerper(m, x, y, [(.31, 60.30), (.28, 60.44), (.20, 60.78), (.12, 60.96), (0, 61.0)], 8, '#4F4A40')  # Glocke
    drehkoerper(m, x, y, [(0, 60.29), (.31, 60.30)], 8, DUNKEL)
    stange(m, (x, y, 60.9), (x, y, 61.85), .04, EISEN)
    stapel(m, P, [(.01, 61.84), (.25, 61.84), (.32, 61.95), (.32, 62.02), (.286, 62.32)], FALZ)
    stapel(m, P, [(.286, 62.32), (.289, 62.46), (.283, 62.62), (.262, 62.77), (.226, 62.92), (.155, 63.20), (.106, 63.50), (.067, 63.80), (.046, 64.10), (.034, 64.60), (.029, 65.50), (.020, 66.45)], KUPFER)
    kugel(m, x, y, 66.68, .30, GOLD, 12, 7)
    cisa(m, Rahmen((x, y), OST), 66.94)


def cisa(m, R, z):
    """Wetterfahne aus Blech: die Stadtgöttin Cisa in langem Kleid mit Krone, in der Hand die Zirbelnuss"""
    leib = [(.14, 1.15), (.02, 1.19), (.02, .67), (.11, .63), (.23, .52), (.23, .43), (.18, .31), (.32, .22), (.43, .07), (.46, .15), (.57, .04), (.52, .19), (.46, .37), (.42, .56), (.32, .67), (.23, .78), (.21, .93), (.26, .94),
            (.33, .93), (.54, .83), (.55, .88), (.36, .98), (.29, 1.07), (.23, 1.11), (.27, 1.19), (.28, 1.28), (.27, 1.37), (.24, 1.32), (.21, 1.42), (.18, 1.32), (.13, 1.38), (.14, 1.28), (.15, 1.19)]
    H, f = Rahmen(R.o[:2], -R.u[:2]), .95
    teile = [leib, oval(.14, .21, 1.09, 8)]
    teile[1] = [(.55 + a, b) for a, b in teile[1]]
    for p in teile:
        lochwand(m, R, [(a, z + b * f) for a, b in p[::-1]] if p is leib else [(a, z + b * f) for a, b in p], [], .006, GOLD)
        lochwand(m, H, [(-a, z + b * f) for a, b in (p if p is leib else p[::-1])], [], .006, GOLD)
    for zug in ([(.55, .85), (.55, 1.0)], [(.0, 1.15), (-.10, 1.24), (-.11, 1.32), (-.03, 1.42)], [(-.14, 1.04), (-.08, 1.0), (-.05, .81), (-.05, .59)]):
        band(m, R, [(a, z + b * f) for a, b in zug], .035, .02, GOLD)
        band(m, H, [(-a, z + b * f) for a, b in zug], .035, .02, GOLD)
    stange(m, (*R.o[:2], z), (*R.o[:2], z + 1.59 * f), .03, GOLD)


def turm(m):
    schaft(m)
    viereck(m)
    oktogon(m)
    haube(m)


# ---------------------------------------------------------------- Sockelbau mit Läden
FELDBREITE, FELDFUSS, KAEMPFER, SCHICHT = 1.92, 3.40, 9.58, .618


def quaderfeld():
    """Weißes Bogenfeld mit verzahntem Quaderrand, um a = 0"""
    rechts = []
    for i in range(10):
        h = FELDBREITE - (.20 if i % 2 else 0)
        rechts += [(h, FELDFUSS + i * SCHICHT), (h, FELDFUSS + (i + 1) * SCHICHT)]
    for i in range(5):  # Keilsteine
        r = FELDBREITE - (.17 if i % 2 else 0)
        rechts += [(r * math.cos(w), KAEMPFER + r * math.sin(w)) for w in (math.radians(16.4 * i), math.radians(16.4 * (i + 1)))]
    rechts += [(1.70 * math.cos(math.radians(82)), KAEMPFER + 1.70 * math.sin(math.radians(82)))]
    P = [p for i, p in enumerate(rechts) if not i or math.dist(p, rechts[i - 1]) > .01]
    return P + [(-a, z) for a, z in P[::-1]]


def fugen(mf, R, l, mitten):
    """Lagerfugen, Stoßfugen und Keilsteinfugen der Quaderung"""
    def linie(p, q, b=.028):
        band(mf, R, [p, q], b, .012, FUGE)
    for i in range(16):
        z = FELDFUSS + i * SCHICHT
        if z > 12.6:
            break
        halb = FELDBREITE + .02 if z <= KAEMPFER else math.sqrt(max(2.75 ** 2 - (z - KAEMPFER) ** 2, 0))
        stuecke, a = [], 0.
        for c in (*mitten, None):
            b = l if c is None else c - halb
            if b - a > .1:
                stuecke.append((a, b))
            a = b if c is None else c + halb
        for a, b in stuecke:
            linie((a, z), (b, z))
            k = int((b - a) / 1.3)
            for j in range(1, k + 1):
                x = a + (j - (.25 if i % 2 else .7)) * (b - a) / max(k, 1)
                if a + .3 < x < b - .3 and z + SCHICHT < 12.7:
                    linie((x, z), (x, z + SCHICHT))
    for c in mitten:
        for i in range(12):
            w = math.radians(16.4 * i if i < 6 else 180 - 16.4 * (i - 6))
            linie((c + 1.95 * math.cos(w), KAEMPFER + 1.95 * math.sin(w)), (c + 2.75 * math.cos(w), KAEMPFER + 2.75 * math.sin(w)))
        for q in (-.12, 0, .12):  # drei Schlitze im Schlussstein
            tafel(mf, R, c + q - .03, c + q + .03, 11.95, 12.45, .02, FUGE)


def sockelbau(m, mf):
    weiss = quaderfeld()
    for p, q, mitten in ((A, B, (9.93 - 6.95, 9.93 + 6.95)), (B, C, (3.28,)), (D, A, (3.42,))):
        R, l = wand(p, q)
        felder = [[(c + a, z) for a, z in weiss] for c in mitten]
        loecher = list(felder)
        if p is A:  # kleines Fenster über der Mitte
            loecher.append(rundfenster(m, R, 9.93, .86, 6.85, 8.75, .44, 7.05, 8.5, 0, .30, QUADERHELL, rand=.09, k=6))
            F = versetzt(R, 9.93)
            quader(m, F, -.52, .52, 0, .20, 6.72, 6.85, QUADERHELL, boden=True)
            koerper(m, F, [(-.06, 6.28), (.06, 6.28), (.24, 6.72), (-.24, 6.72)], 0, .14, QUADERHELL)
            for i in range(14):  # hellere Quader rund um die Mittelachse
                b = 2.35 if i % 2 else 1.75
                z = FELDFUSS + SCHICHT * i
                for s in ((-b, b),) if not 6.2 < z < 8.8 else ((-b, -.55), (.55, b)):
                    tafel(mf, F, *s, z + .02, z + SCHICHT - .02, .006, QUADERHELL)
        lochwand(m, R, [(0, FUSS), (l, FUSS), (l, 12.7), (0, 12.7)], loecher, 0, QUADER)
        for f in felder:
            feld(m, R, f, -.09, PUTZ, QUADER, [[(mitten[0] + x, z) for x, z in ring(0, zc, .58, 12)] for zc in (5.3, 9.0)] if p is D else ())
        if p is D:  # zwei runde Fenster übereinander
            for zc in (5.3, 9.0):
                F = versetzt(R, mitten[0], -.09)
                laibung(m, F, ring(0, zc, .58, 12), 0, ring(0, zc, .40, 12), -.3, QUADERHELL)
                blatt(m, F, ring(0, zc, .40, 12), -.3, GLAS)
        fugen(mf, R, l, mitten)
    wandzug(m, [(*C, 12.7), (*K1, 12.7)], QUADER)
    wandzug(m, [(*K4, 12.7), (*D, 12.7)], QUADER)
    P = [K4, D, A, B, C, K1]
    gesims = [(0, 12.62), (.09, 12.70), (.09, 12.84), (.26, 12.98), (.36, 13.03), (.36, 13.20), (-.35, 13.22), (-.35, 12.88)]
    umlauf(m, P, gesims, QUADER, zu=False)
    kappen(m, P, gesims, QUADER, True, True)
    platte(m, [A, B, C, K1, K4, D], 12.90, '#8E8A80')
    m.flaeche([(*K1, 10.8), (*K4, 10.8), (*K4, 12.9), (*K1, 12.9)], QUADER)
    E = versatz(P, .10, zu=False)
    N, S = (Rahmen(E[2], E[3] - E[2]).p(a, 0, 0)[:2] for a in (6.12, 13.72))  # dazwischen steht der Turm bündig in der Wand
    for p, q, pf in ((E[2], N, (3.1,)), (S, E[3], (3.2,)), (E[3], E[4], (3.35,)), (E[1], E[2], (3.35,))):
        balustrade(m, p, q, 13.2, 14.42, pf, farbe=WETTER)
    balustrade(m, E[4], np.array(K1) + (.1, -.1), 13.2, 14.42, farbe=WETTER)
    for p in E[1:5]:
        zapfen(m, *p, 14.42, .82, WETTER)


# Vordach: Wandanschluss, Traufe und Umrisse der Läden. Die Läden im Süden und Norden stehen im amtlichen Modell.
OBEN, TRAUFE = 2.66, 1.66
SUEDLADEN = [B, (24.04, 10.22), (31.62, 11.54), (31.93, 12.44), (31.93, 13.0)]
NORDLADEN = [(29.42, 33.86), (28.67, 38.23), (23.67, 37.48), (20.23, 36.96), A]


def traufblech(m, p, q, unten=.15, oben=.03):
    """Blech an der Traufe von p nach q (mit Höhe), außen rechts"""
    p, q = np.array(p, float), np.array(q, float)
    R, l = wand(p[:2], q[:2])
    hoch = lambda a, z: p[2] + (q[2] - p[2]) * a / l + z
    v = lambda a, n, z: R.p(a, n, hoch(a, z))
    a, b, i, n = 0, l, -.02, .05
    for f in ([v(a, n, -unten), v(b, n, -unten), v(b, n, oben), v(a, n, oben)], [v(b, i, -unten), v(a, i, -unten), v(a, i, oben), v(b, i, oben)], [v(a, i, -unten), v(b, i, -unten), v(b, n, -unten), v(a, n, -unten)],
              [v(a, n, oben), v(b, n, oben), v(b, i, oben), v(a, i, oben)], [v(a, i, -unten), v(a, n, -unten), v(a, n, oben), v(a, i, oben)], [v(b, n, -unten), v(b, i, -unten), v(b, i, oben), v(b, n, oben)]):
        m.flaeche(f, FALZ)


def schaufenster(m, R, a0, a1, z0, z1, scheiben, n=.05, tuer=None):
    """Dunkler Rahmen mit Scheiben, tuer: Nummer der Scheibe, die bis zum Boden reicht"""
    w = (a1 - a0) / scheiben
    for i in range(scheiben):
        unten = z0 - .75 if i == tuer else z0
        quader(m, R, a0 + i * w, a0 + (i + 1) * w, 0, n, unten, z1, LADEN, boden=True)
        tafel(m, R, a0 + i * w + .09, a0 + (i + 1) * w - .09, unten + .10, z1 - .10, n + .02, GLAS)


# Plakate in einem Schaukasten: Mitte, Unterkante, Breite
AUSHANG = [[(0, -.02, .74)], [(-.235, .55, .43), (.235, .55, .43), (-.235, -.17, .43), (.235, -.17, .43)],
           [(-.16, .42, .56), (.32, .74, .27), (.32, .30, .27), (-.33, -.17, .27), (0, -.17, .27), (.32, -.17, .27)]]


def laeden(m, mf, mp, ms):
    aussen = {}
    for name, (p, q, tief) in {'W': (A, B, 1.9), 'S': (B, C, 4.2), 'N': (D, A, 3.7)}.items():
        R, l = wand(p, q)
        aussen[name] = R, l, tief
    def schnitt(r, s):  # Ecke der beiden Traufen
        (P, _, a), (Q, _, b) = aussen[r], aussen[s]
        M = np.array([P.n[:2], Q.n[:2]])
        return (*np.linalg.solve(M, [P.n[:2] @ P.p(0, a, 0)[:2], Q.n[:2] @ Q.p(0, b, 0)[:2]]), TRAUFE)
    SW, NW = schnitt('W', 'S'), schnitt('N', 'W')
    RS, ls, ts = aussen['S']
    RN, _, tn = aussen['N']
    unter_c, unter_d = (*RS.p(ls, ts, 0)[:2], TRAUFE), (*RN.p(0, tn, 0)[:2], TRAUFE)
    so, no = (32.45, 11.18, TRAUFE), (*RN.p(-2.1, tn, 0)[:2], TRAUFE)
    a, b, c, d = ((*p, OBEN) for p in (A, B, C, D))
    dach(m, [a, b, SW, NW], BLECH)
    dach(m, [b, c, unter_c, SW], BLECH)
    dach(m, [c, (*K1, 2.96), (31.60, 16.41, 2.96), (31.75, 13.0, 2.09), unter_c], BLECH)
    dach(m, [(31.75, 13.0, 2.09), so, unter_c], BLECH)
    dach(m, [d, a, NW, unter_d], BLECH)
    dach(m, [(*K4, 2.98), d, unter_d, no, (29.75, 33.92, 2.98)], BLECH)
    for p, q in ((NW, SW), (SW, so), (no, NW), ((29.75, 33.92, 2.92), no), (so, (31.80, 12.95, 2.05))):  # Traufblech
        traufblech(m, p, q)
    for R, l, t, von, bis in ((*aussen['W'], 0., 0.), (*aussen['S'], 0., 1.7), (*aussen['N'], 1.9, 0.)):  # Stehfalze
        k = round((l + von + bis) / .62)
        for i in range(k + 1):
            x = -von + (l + von + bis) * i / k
            stange(mf, R.p(x, .02, OBEN + .02), R.p(x, t - .04, TRAUFE + .02 + .04 * (OBEN - TRAUFE) / t), .022, FALZ)
    # Südladen: helle Eckpfosten, große Scheiben. Seine Westwand liegt in der Flucht des Turms.
    hoch = lambda p, R, t: OBEN - (OBEN - TRAUFE) * float((np.array(p) - R.o[:2]) @ R.n[:2]) / t - .02
    wandzug(m, [(*p, hoch(p, RS, ts)) for p in SUEDLADEN], PFOSTEN)
    for p, q, k, tuer in ((SUEDLADEN[0], SUEDLADEN[1], 3, None), (SUEDLADEN[1], SUEDLADEN[2], 6, 3), (SUEDLADEN[2], SUEDLADEN[4], 1, None)):
        R, l = wand(p, q)
        quader(m, R, 0, l, 0, .06, FUSS, -.33, LADENSOCKEL)
        schaufenster(m, R, .22, l - .22, -.30, 1.55, k, tuer=tuer)
    wandzug(m, [(*p, hoch(p, RN, tn)) for p in NORDLADEN], PFOSTEN)
    for p, q, k, tuer in ((NORDLADEN[0], NORDLADEN[1], 2, None), (NORDLADEN[1], NORDLADEN[2], 4, 1), (NORDLADEN[2], NORDLADEN[3], 3, None), (NORDLADEN[3], NORDLADEN[4], 2, None)):
        R, l = wand(p, q)
        quader(m, R, 0, l, 0, .06, FUSS, -.38, LADENSOCKEL)
        schaufenster(m, R, .22, l - .22, -.35, 1.5, k, tuer=tuer)
    # Schaukästen an der Westwand
    R, l, _ = aussen['W']
    quader(m, R, .1, l, 0, .42, FUSS, -.42, LADENSOCKEL)
    quader(m, R, .1, l, 0, .36, 1.42, 1.95, LADEN, boden=True)
    k = 13
    for i in range(k):
        x = .1 + (l - .1) * (i + .5) / k
        quader(m, R, x - .60, x + .60, 0, .34, -.42, 1.42, LADEN)
        tafel(m, R, x - .50, x + .50, -.30, 1.30, .345, GLAS)  # aus der Ferne sieht man nur die Scheibe
        tafel(mf, R, x - .50, x + .50, -.30, 1.30, .35, '#CFCBC0')
        tafel(ms, R, x - .50, x + .50, -.30, 1.30, .375, '#DDE6E2', a=.07)
        quader(m, R, x + .60, x + .60 + (l - .1) / k - 1.2, 0, .30, -.42, 1.42, PFOSTEN)
        for s, (u, v, b) in enumerate(AUSHANG[i % 3]):
            h = b * 724 / 512  # Seitenverhältnis in plakate.webp, Nr. 15 ist der Fahrplan
            mp.flaeche([R.p(x + p, .355, q) for p, q in ((u - b / 2, v), (u + b / 2, v), (u + b / 2, v + h), (u - b / 2, v + h))], '#FFFFFF08',
                       uv=[(0, 1), (1, 1), (1, 0), (0, 0)], uv2=(float(15 if i % 3 == 2 and s == 3 else (i * 4 + s * 7) % 15), 0.))
    for x in (3.0, 6.2):  # Lüftungsrohre
        x0, y0, z0 = RS.p(x, 1.0, OBEN - .24)
        drehkoerper(mf, x0, y0, [(.09, z0 - .05), (.09, z0 + .62)], 6, BLECH)
        drehkoerper(mf, x0, y0, [(.09, z0 + .60), (.2, z0 + .62), (0, z0 + .78)], 6, FALZ)


# ---------------------------------------------------------------- St. Peter
FIRSTWEST, FIRSTOST = (28.63, 25.0, 23.10), (48.0, 27.74, 23.10)
KIRCHACHSEN = 2.06, 6.70, 11.42, 16.08
TRAUFGESIMS = [(0, 10.62), (.10, 10.72), (.10, 10.86), (.24, 11.02), (.24, 11.14)]


def kirche(m, mf):
    # Südwand: vier Felder mit Rundbogenfries, tiefe Fenster
    R, l = wand(K1, K2)
    felder, n = [], -.10
    for c in KIRCHACHSEN:
        f = bogenfeld(c - 1.80, c + 1.80, 6.52, 9.80, 6, .15, .22)
        w = c - .16
        f = [(w - 1.22, 4.42), (w + 1.22, 4.42), (w + 1.22, 6.52)] + f[1:] + [f[0], (w - 1.22, 6.52)]
        felder.append(f)
        F = versetzt(R, w, n)
        aussen, innen = bogenrund(2.44, 4.42, 8.95, 8), bogenrund(1.36, 5.15, 8.52, 8)
        feld(m, R, f, n, KIRCHHELL, KIRCHGRAU, [[(w + a, z) for a, z in [(x, z + .001 * (z < 4.5)) for x, z in aussen]]])
        laibung(m, F, aussen, 0, innen, -.95, KIRCHHELL)
        blatt(m, F, innen, -.95, GLAS)
        m.flaeche([F.p(-1.24, .12, 4.40), F.p(1.24, .12, 4.40), F.p(.70, -.93, 5.17), F.p(-.70, -.93, 5.17)], ROHR)  # Sohlbank
        m.flaeche([F.p(-1.24, .12, 4.33), F.p(1.24, .12, 4.33), F.p(1.24, .12, 4.40), F.p(-1.24, .12, 4.40)], ROHR)
        for i in range(1, 6):
            tafel(mf, F, -.68, .68, 5.15 + .52 * i, 5.18 + .52 * i, -.92, EISEN)
        for a in (-.23, .23):
            tafel(mf, F, a - .015, a + .015, 5.15, 8.35, -.92, EISEN)
        for s in (-1, 1):  # Abdeckung der Stufe neben dem Fenster
            quader(m, R, *sorted((w + s * 1.22, c + s * 1.80)), n, .05, 6.46, 6.55, KIRCHGRAU)
    lochwand(m, R, [(0, FUSS), (l, FUSS), (l, 11.0), (0, 11.0)], felder, 0, KIRCHGRAU)
    umlauf(m, [K1, K2], TRAUFGESIMS, KIRCHGRAU, zu=False)
    kappen(m, [K1, K2], TRAUFGESIMS, KIRCHGRAU, ende=True)
    quader(m, R, .1, l + .12, .24, .42, 11.05, 11.20, RINNE, boden=True)
    quader(m, R, 4.32, 4.44, 0, .13, 3.9, 11.05, ROHR)  # Fallrohr
    quader(m, R, 4.24, 4.52, 0, .24, 10.72, 11.05, ROHR, boden=True)
    # Nordwand, sichtbar ist nur das Stück zwischen Sockelbau und Nachbarhaus
    R, l = wand(K3, K4)
    w = l - 1.18
    f = [(w - 1.05, 4.6), (w + 1.02, 4.6), (w + 1.02, 9.5), (w - 1.05, 9.5)]
    lochwand(m, R, [(0, FUSS), (l, FUSS), (l, 11.0), (0, 11.0)], [f], 0, KIRCHGRAU)
    feld(m, R, f, n, KIRCHHELL, KIRCHGRAU, [rundfenster(m, R, w, 1.86, 4.7, 8.75, 1.2, 5.1, 8.4, n, .6, KIRCHHELL, rand=.1)])
    umlauf(m, [K3, K4], TRAUFGESIMS, KIRCHGRAU, zu=False)
    kappen(m, [K3, K4], TRAUFGESIMS, KIRCHGRAU, anfang=True)
    # Dach mit Schneefang
    s0, s1 = (np.array(p) for p in ((29.86, 15.80, 11.10), (49.10, 18.51, 11.10)))
    n0, n1 = (np.array(p) for p in ((27.33, 33.90, 11.10), (46.72, 36.98, 11.10)))
    f0, f1 = np.array(FIRSTWEST), np.array(FIRSTOST)
    dach(m, [s0, s1, f1, f0], ZIEGELROT)
    dach(m, [n1, n0, f0, f1], ZIEGELROT)
    stange(m, f0 + (0, 0, .02), f1 + (0, 0, .02), .12, '#B44C2C')
    for t in (.07, .46):
        for p, q in (((s0, f0), (s1, f1)), ((n0, f0), (n1, f1))):
            a, b = p[0] + (p[1] - p[0]) * t, q[0] + (q[1] - q[0]) * t
            for h in (.10, .24):
                stange(mf, a + (0, 0, h), b + (0, 0, h), .02, RINNE)
            for i in range(1, 16):
                x = a + (b - a) * i / 16
                stange(mf, x, x + (0, 0, .28), .02, RINNE)
    westgiebel(m)
    ostgiebel(m, mf)
    apsis(m)
    chor(m, mf)


def stufen(k, a, b, z0, z1):
    """Linke Hälfte eines Staffelgiebels: k Stufen von (a, z0) bis (b, z1)"""
    P = [(a, z0)]
    for i in range(k):
        P += [(a + (b - a) * i / k, z0 + (z1 - z0) * (i + 1) / k), (a + (b - a) * (i + 1) / k, z0 + (z1 - z0) * (i + 1) / k)]
    return P


def giebelscheibe(m, R, umriss, dicke, farbe, loecher, hinten, rand, rueck):
    """Freistehender Giebel: Vorderseite mit Öffnungen, Rückseite ab der Höhe hinten, Oberkante mit Abdeckung"""
    lochwand(m, R, umriss, list(loecher), 0, farbe)
    H = Rahmen(R.p(0, -dicke, 0)[:2], -R.u[:2])
    oben = [(a, z) for a, z in umriss if z > hinten]
    l = umriss[1][0]
    lochwand(m, H, [(-a, z) for a, z in [(0, hinten - .4), (l, hinten - .4), *oben][::-1]], [], 0, rueck)
    for (a, z), (b, y) in zip(oben, oben[1:]):
        m.flaeche([R.p(b, .05, y), R.p(a, .05, z), R.p(a, -dicke, z), R.p(b, -dicke, y)], rand)
        x, h = np.array([-(y - z), b - a]) / math.hypot(b - a, y - z) * .05
        band(m, R, [(a + x, z + h), (b + x, y + h)], .10, .05, rand)
    for a, n0, n1, z in ((l, 0, -dicke, oben[0][1]), (0, -dicke, 0, oben[-1][1])):
        m.flaeche([R.p(a, n0, hinten - .4), R.p(a, n1, hinten - .4), R.p(a, n1, z), R.p(a, n0, z)], farbe)


def westgiebel(m):
    R, l = wand(K4, K1)
    giebelscheibe(m, R, [(0, 11.), (l, 11.), (l, 11.8), (8.70, 23.42), (0, 11.8)], .35, KIRCHHELL, (), 11.2, KIRCHGRAU, KIRCHHELL)


def ostgiebel(m, mf):
    R, l = wand(K2, K3)
    c = 8.97
    links = stufen(30, 0, c - .36, 11.55, 23.46)
    umriss = [(0, FUSS), (l, FUSS)] + [(l - a * (l - c) / c, z) for a, z in links] + links[::-1]
    fries_ = [(c + .63 * i, 17.54 - .52 * abs(i)) for i in range(-12, 13)]
    weiss = steigfries(fries_, .235, c - .63 * 12 - .235, c + .63 * 12 + .235, 5.6)
    giebelscheibe(m, R, umriss, .42, KIRCHGRAU, [weiss], 11., FIRSTSTEIN, FIRSTSTEIN)  # nach hinten ist die Treppung mit dunklem Blech verkleidet
    auf = rundfenster(m, R, 3.42, .62, 9.92, 11.22, .42, 10.0, 11.12, -.10, .30, KIRCHHELL, DUNKEL, rand=.05, k=6)
    blende = [(5.90 + x, z) for x, z in bogenrund(.40, 11.45, 12.72, 6)]
    feld(m, R, weiss, -.10, KIRCHHELL, KIRCHGRAU, [auf, blende])
    F = versetzt(R, 0, -.10)
    feld(m, F, blende, -.08, KIRCHHELL, KIRCHGRAU)
    x, y, _ = F.p(c, .10, 0)  # kleine Figur im obersten Bogen
    drehkoerper(mf, x, y, [(.10, 16.72), (.13, 16.80), (.11, 17.05), (.06, 17.14), (.07, 17.22), (0, 17.30)], 6, DECKSTEIN)
    K = versetzt(R, c, -.21)  # Steinkreuz auf dem First
    quader(m, K, -.36, .36, -.24, .24, 23.40, 23.56, FIRSTSTEIN)
    quader(m, K, -.15, .15, -.13, .13, 23.56, 24.66, KIRCHGRAU)
    pyramide(m, K, 0, 0, .15, .13, 24.66, 24.86, KIRCHGRAU)
    quader(m, K, -.46, .46, -.12, .12, 24.0, 24.26, KIRCHGRAU, boden=True)


APSIS = [(49.07, 19.42), (49.60, 19.61), (50.11, 19.89), (50.55, 20.22), (50.92, 20.61), (51.22, 21.08), (51.42, 21.60), (51.50, 22.14), (51.50, 22.68), (51.38, 23.22), (51.18, 23.72), (50.89, 24.22), (50.52, 24.66)]


def apsis(m):
    umlauf(m, APSIS, [(0, FUSS), (0, 6.0)], KIRCHHELL, zu=False)
    umlauf(m, APSIS, [(.08, FUSS), (.08, .05), (0, .12)], KIRCHGRAU, zu=False)
    for p, q in zip(APSIS, APSIS[1:]):  # je Seite ein Bogen des Frieses
        R, l = wand(p, q)
        r, zk = l / 2 - .07, 5.62 - (l / 2 - .07)
        bogen_ = [(l / 2 - r * math.cos(math.pi * i / 4), zk + r * math.sin(math.pi * i / 4)) for i in range(5)]
        lochwand(m, R, [(0, 5.22), (.07, 5.22)] + bogen_ + [(l - .07, 5.22), (l, 5.22), (l, 6.0), (0, 6.0)], [], .05, KIRCHGRAU)
    umlauf(m, APSIS, [(0, 5.95), (.12, 5.98), (.12, 6.14), (.20, 6.24), (.20, 6.36), (.30, 6.46), (.30, 6.56)], KIRCHGRAU, zu=False)
    E = [(*p, 6.52) for p in versatz(APSIS, .44, zu=False)]
    umlauf(m, APSIS, [(.44, 6.42), (.44, 6.54)], RINNE, zu=False)
    G, _ = wand(K2, K3)
    r0, r1 = G.p(3.49, .02, 8.50), G.p(5.42, .02, 8.50)
    for i in range(12):
        dach(m, [E[i], E[i + 1], r0 if i < 6 else r1], ZIEGELROT)
    dach(m, [E[6], r1, r0], ZIEGELROT)
    dach(m, [E[0], r0, G.p(.05, .02, 6.52)], ZIEGELROT)


def chor(m, mf):
    p, q, first = (52.54, 24.91), (51.77, 31.58), (48.05, 27.80, 13.80)
    R, l = wand(p, q)
    c = l / 2
    links = [(c - 2.48, 10.71), (c - 1.87, 11.24), (c - 1.25, 11.83), (c - .63, 12.49)]
    f1 = steigfries(links, .235, links[0][0] - .235, links[-1][0] + .235, 9.95)
    f2 = [(2 * c - a, z) for a, z in f1[::-1]]
    f2 = f2[-2:] + f2[:-2]
    spitze = [(c - .08 + a, z) for a, z in spitz(1.85, 3.25, 8.62, 9.72, 6)]
    umriss = [(0, FUSS), (l, FUSS), (l, 10.55), (c, 13.92), (0, 10.55)]
    lochwand(m, R, umriss, [f1, f2, spitze], 0, KIRCHGRAU)
    for f, tief in ((f1, -.10), (f2, -.10), (spitze, -.22)):
        feld(m, R, f, tief, KIRCHHELL, KIRCHGRAU)
    quader(m, R, 0, l, 0, .07, FUSS, -.10, KIRCHGRAU)
    for a in (c - .63, c + .63):  # Schlitze in Kreuzform
        tafel(m, R, a - .035, a + .035, 11.45, 12.10, -.08, DUNKEL)
        tafel(m, R, a - .15, a + .15, 11.86, 11.94, -.08, DUNKEL)
    tafel(m, R, c - 1.94, c - 1.80, 10.62, 10.78, -.08, DUNKEL)
    # Südwand mit Fenster und breitem Gesims, Nordwand
    S, ls = wand((48.52, 24.29), p)
    auf = rundfenster(m, S, 2.05, 1.75, 7.2, 9.45, .85, 7.7, 9.15, 0, .75, KIRCHHELL, rand=.05)
    lochwand(m, S, [(0, FUSS), (ls, FUSS), (ls, 10.5), (0, 10.5)], [auf], 0, KIRCHHELL)
    gesims = [(0, 9.80), (.10, 9.88), (.10, 10.05), (.22, 10.18), (.22, 10.34), (.32, 10.44)]
    umlauf(m, [(48.52, 24.29), p], gesims, KIRCHGRAU, zu=False)
    kappen(m, [(48.52, 24.29), p], gesims, KIRCHGRAU, ende=True)
    wandzug(m, [(*q, 10.6), (47.59, 31.30, 10.6)], KIRCHGRAU)
    oben = (R.p(c, .12, 13.98))
    so, sw = R.p(-.38, .12, 10.36), S.p(-.2, .38, 10.36)
    no, nw = R.p(l + .38, .12, 10.36), (47.59, 31.68, 10.36)
    dach(m, [sw, so, oben, first], ZIEGELROT)
    dach(m, [no, nw, first, oben], ZIEGELROT)
    quader(m, S, -.1, ls + .1, .34, .48, 10.25, 10.40, RINNE, boden=True)
    quader(m, S, .35, .47, .0, .12, 6.6, 10.3, RINNE)
    for a, b in ((so, oben), (oben, no)):  # Ortgang
        stange(m, a + (0, 0, .03), b + (0, 0, .03), .07, '#B44C2C')
    # schmales Pultdach zwischen Chor und Nachbarhaus, darunter die Sakristei
    dach(m, [(47.40, 31.28, 8.70), (48.90, 31.49, 7.70), (48.30, 35.75, 7.70), (46.83, 35.66, 8.70)], ZIEGELROT)
    wandzug(m, [(48.76, 31.38, 7.76), (48.14, 35.73, 7.78), (46.91, 35.65, 8.70)], KIRCHHELL)
    sakristei(m, mf)


def sakristei(m, mf):
    """Niedriger Anbau am Perlachberg. Auf freien Fotos ist er verdeckt, darum schlicht."""
    putz, P = '#D3CCBC', [(51.77, 31.58), (51.84, 31.60), (51.23, 35.93), (48.25, 42.68), (45.78, 41.76)]
    wandzug(m, [(*P[0], 3.83), (*P[1], 3.80), (*P[2], 3.75)], putz)
    wandzug(m, [(*P[2], 2.75), (*P[3], 2.75), (*P[4], 2.75)], putz)
    m.flaeche([(51.23, 35.93, 2.4), (48.15, 35.71, 2.4), (48.15, 35.71, 5.05), (51.23, 35.93, 3.75)], putz)
    dach(m, [(48.70, 31.36, 5.12), (52.05, 31.60, 3.74), (51.44, 36.06, 3.70), (48.10, 35.80, 5.08)], ZIEGELROT)
    platte(m, [(46.75, 36.60), (46.91, 35.65), (48.14, 35.71), P[2], P[3], P[4]], 2.44, '#8E8A80')
    for p, q in ((P[2], P[3]), (P[3], P[4])):
        R, l = wand(p, q)
        quader(m, R, -.05, l + .05, -.25, .06, 2.70, 2.82, DECKSTEIN, boden=True)
        tafel(m, Rahmen(R.p(l, -.22, 0)[:2], -R.u[:2]), 0, l, 2.44, 2.70, 0, putz)
    for p, q, achsen in ((P[1], P[2], (1.1, 3.2)), (P[2], P[3], (1.3, 3.7, 6.1))):
        R, l = wand(p, q)
        quader(m, R, 0, l, 0, .05, FUSS, -4.6, KIRCHGRAU)
        for a in achsen:
            for z in (-3.6, -.2):
                if a == 3.7 and z < 0:
                    tafel(m, R, a - .62, a + .62, -5.9, -2.6, .06, DECKSTEIN)
                    tafel(m, R, a - .48, a + .48, -5.9, -2.75, .09, HOLZ)
                    continue
                tafel(m, R, a - .58, a + .58, z - .12, z + 1.62, .04, KIRCHHELL)
                tafel(m, R, a - .45, a + .45, z, z + 1.5, .07, GLAS)
                tafel(mf, R, a - .03, a + .03, z, z + 1.5, .09, KIRCHHELL)
                tafel(mf, R, a - .45, a + .45, z + .97, z + 1.03, .09, KIRCHHELL)


# ---------------------------------------------------------------- Südportal und Anbau
def suedportal(m, mf):
    stein = '#E4DCCB'
    F, tief = Rahmen((33.10, 13.20), (3.1, .49)), 3.45
    tor = bogenrund(1.70, FUSS, 2.60, 10)
    lochwand(m, F, [(-1.5, FUSS), (-1.5, 2.95), (1.5, 2.95), (1.5, FUSS)][::-1], [[(a, max(z, FUSS + .01)) for a, z in tor]], 0, stein)
    laibung(m, F, tor, 0, tor, -.45, stein)
    blatt(m, F, tor, -.45, '#7A4A2E')
    tafel(m, F, -.03, .03, FUSS, 2.55, -.43, HOLZ)
    for s in (-1, 1):
        W = Rahmen(F.p(s * 1.5, 0 if s > 0 else -tief, 0)[:2], -F.n[:2] * s)
        tafel(m, W, 0, tief, FUSS, 3.6, 0, stein)
        quader(m, F, *sorted((s * 1.5, s * .98)), 0, .07, FUSS, 2.72, stein)
        quader(m, F, *sorted((s * 1.56, s * .92)), 0, .14, 1.55, 1.72, stein, boden=True)
        for z in (-.3, .3, .9, 2.1):
            tafel(mf, F, *sorted((s * 1.5, s * .98)), z - .015, z + .015, .085, FUGE)
    koerper(m, F, [(-.13, 2.52), (.13, 2.52), (.21, 3.0), (-.21, 3.0)], 0, .13, stein)
    for b, n, z0, z1 in ((1.62, .10, 2.72, 2.84), (1.55, .06, 2.84, 3.22), (1.70, .20, 3.22, 3.36), (1.80, .28, 3.36, 3.54)):
        quader(m, F, -b, b, -tief, n, z0, z1, stein, boden=True)
    koerper(m, F, [(-1.8, 3.54), (1.8, 3.54), (0, 4.60)], -.3, .10, stein)
    for s in (-1, 1):
        a = [F.p(s * 1.95, .34, 3.50), F.p(s * 1.95, -tief, 3.50), F.p(0, -tief, 4.68), F.p(0, .34, 4.68)]
        dach(m, a, BLECH)
        band(m, F, [(-1.9, 3.50), (0, 4.62)] if s < 0 else [(0, 4.62), (1.9, 3.50)], .16, .33, stein)
        for i in range(1, 7):
            t = i / 7
            stange(mf, a[0] + (a[1] - a[0]) * t + (0, 0, .02), a[3] + (a[2] - a[3]) * t + (0, 0, .02), .02, FALZ)
    # Holzwand und Glasdach zwischen Sockelbau und Portal
    G, l = wand(C, F.p(-1.5, -1.6, 0)[:2])
    tafel(m, G, 0, l, 2.0, 3.42, 0, '#5B3B2B')
    q0, q1 = F.p(-1.5, -1.6, 0)[:2], F.p(-1.5, -tief, 0)[:2]
    dach(m, [(*C, 3.42), (*q0, 3.42), (*q1, 3.95), (*K1, 3.95)], '#9AA2A4')
    for i in range(1, 6):
        stange(mf, G.p(l * i / 6, 0, 3.45), np.array((*K1, 3.98)) + (np.array((*q1, 3.98)) - (*K1, 3.98)) * i / 6, .02, EISEN)


def anbau(m, mf):
    """Niedriger Anbau vor der Südwand der Kirche: Arkaden und Läden unter einem Pultdach aus Kupfer"""
    putz, P = '#CFC6B4', [(34.60, 13.42), (35.10, 14.13), (41.45, 15.07), (49.54, 16.24), (49.10, 18.86)]
    hoch = 2.62, 2.62, 2.58, 2.48, 3.85
    wandzug(m, [(*p, z) for p, z in zip(P, hoch)], putz)
    oben, unten = ((34.45, 16.80, 3.96), (49.20, 18.89, 3.92)), ((34.72, 13.62, 2.42), (49.80, 15.82, 2.30))
    dach(m, [unten[0], unten[1], oben[1], oben[0]], PATINA)
    a, b = np.array(unten[0]), np.array(unten[1])
    traufblech(m, a, b, .16)
    for i in range(27):
        t = i / 26
        p, q = a + (b - a) * t, np.array(oben[0]) + (np.array(oben[1]) - oben[0]) * t
        stange(mf, p + (0, 0, .03), q + (0, 0, .03), .022, '#7B9A70')
    R, l = wand(P[1], P[2])
    for c, art in ((1.0, 'bogen'), (2.75, 'bogen'), (4.65, 'laden')):
        if art == 'bogen':
            bogen(m, R, c, 1.42, FUSS, 1.86, .04, DECKSTEIN, 8)
            bogen(m, R, c, 1.16, FUSS, 1.72, .07, DUNKEL, 8)
        else:
            schaufenster(m, R, 3.75, l - .15, .15, 1.85, 3, tuer=1)
    R, l = wand(P[2], P[3])
    schaufenster(m, R, .35, 3.75, .15, 1.8, 3)
    schaufenster(m, R, 4.35, 7.8, .15, 1.8, 3, tuer=0)
    R, l = wand(P[3], P[4])
    schaufenster(m, R, .5, 2.1, .15, 1.8, 1)
    quader(m, wand(P[1], P[2])[0], 0, 6.42, 0, .05, FUSS, -.28, LADENSOCKEL)
    quader(m, wand(P[2], P[3])[0], 0, 8.17, 0, .05, FUSS, -.25, LADENSOCKEL)


# ---------------------------------------------------------------- Stützmauer und Treppe zum Perlachberg
# Verlauf aus OpenStreetMap, Höhen aus zwei Fotos. Die Treppe hat 8 + 7 + 17 Stufen.
KURVE = [(66.25, 11.9), (66.10, 13.9), (65.85, 14.9), (64.75, 16.65), (63.70, 17.9), (62.50, 19.0), (61.20, 19.9), (59.60, 20.4), (57.90, 20.55), (56.50, 20.50)]
SCHRAEGE = [(-.42, .72), (0, .72), (1.42, .12), (3.04, -.60), (4.56, -1.50), (5.47, -1.50), (11.05, -4.17)]  # Meter ab der Kurve, Oberkante


STRASSE = [-7.80, -7.75, -7.70, -7.60, -7.49, -7.28, -7.12, -6.95, -6.80, -6.72]  # Gelände vor der Mauer, je Punkt der Kurve


def mauerfuss(m, i0, a0, z0, i1, a1, z1, enden=(False, False)):
    """Niedriger Steinsockel vor der Mauer von i0/a0 nach i1/a1 (Wandlinie/Vorderkante)"""
    m.flaeche([(*a0, FUSS), (*a1, FUSS), (*a1, z1), (*a0, z0)], DECKSTEIN)
    m.flaeche([(*a0, z0), (*a1, z1), (*i1, z1 + .14), (*i0, z0 + .14)], DECKSTEIN)
    if enden[0]:
        m.flaeche([(*i0, FUSS), (*a0, FUSS), (*a0, z0), (*i0, z0 + .14)], DECKSTEIN)
    if enden[1]:
        m.flaeche([(*a1, FUSS), (*i1, FUSS), (*i1, z1 + .14), (*a1, z1)], DECKSTEIN)


def gitter(m, W, a0, a1, z0, hoch, k):
    for s in range(1, k):
        x = a0 + (a1 - a0) * s / k
        tafel(m, W, x - .02, x + .02, z0, hoch(x), -.20, EISEN)


def quaderrahmen(m, W, a0, a1, z0, z1, sturz=.36):
    """Verzahnte Quader zu beiden Seiten einer Öffnung, darüber ein gerader Sturz"""
    k = max(1, round((z1 - z0) / .42))
    for i in range(k):
        b = .38 if i % 2 else .24
        for x0, x1 in ((a0 - b, a0), (a1, a1 + b)):
            quader(m, W, x0, x1, 0, .05, z0 + (z1 - z0) * i / k, z0 + (z1 - z0) * (i + 1) / k - .03, DECKSTEIN, boden=True)
    quader(m, W, a0 - .32, a1 + .32, 0, .06, z1, z1 + sturz, DECKSTEIN, boden=True)


def mauernische(m, W, c, b):
    """Vergittertes Bogenfenster auf dem Sims, darunter ein Tor mit geradem Sturz. Liefert die beiden Öffnungen."""
    licht = [(c + a, z) for a, z in bogenrund(b, -2.52, -1.42, 8)]
    tor = [(c - b / 2, FUSS + .01), (c + b / 2, FUSS + .01), (c + b / 2, -3.30), (c - b / 2, -3.30)]
    for o in (licht, tor):
        laibung(m, W, o, 0, o, -.35, DECKSTEIN)
        blatt(m, W, o, -.35, DUNKEL)
    zk = -1.42 - b / 2
    gitter(m, W, c - b / 2, c + b / 2, -2.52, lambda x: zk + math.sqrt(max(b * b / 4 - (x - c) ** 2, 0)), 8)
    gitter(m, W, c - b / 2, c + b / 2, -7.7, lambda x: -3.30, 8)
    for a in range(8):  # Keilsteine
        w = math.pi * (a + .5) / 8
        e, t = np.array((math.cos(w), math.sin(w))), np.array((-math.sin(w), math.cos(w))) * .18 * b / 1.3
        r0, r1 = b / 2, b / 2 + (.26 if a % 2 else .36)
        koerper(m, W, [(c + x, zk + z) for x, z in (e * r0 - t * .7, e * r1 - t, e * r1 + t, e * r0 + t * .7)], 0, .05, DECKSTEIN)
    for s in (-1, 1):
        quader(m, W, *sorted((c + s * b / 2, c + s * (b / 2 + .32))), 0, .05, -2.54, zk - .02, DECKSTEIN)
    quaderrahmen(m, W, c - b / 2, c + b / 2, -7.7, -3.30)
    return [licht, tor]


def pflaster(m, punkte, hoch):
    """Plattenbelag im Läuferverband wie auf dem Rathausplatz. hoch(x): Höhe"""
    ganz = Polygon(punkte)
    x0, y0, x1, y1 = ganz.bounds
    steine = []
    for j in range(math.ceil((y1 - y0) / .5)):
        for i in range(-1, math.ceil(x1 - x0)):
            x, y = x0 + i + (.5 if j % 2 else 0), y0 + j * .5
            s = ganz.intersection(shapely.box(x + .02, y + .02, x + .98, y + .48))
            steine += [(g, (i * 7 + j * 5) % 4) for g in getattr(s, 'geoms', [s]) if g.area > .01]
    farben = '#C4BBAC', '#BCB2A2', '#CCC3B4', '#C1B7A7'
    for g, k in [*steine, (ganz.difference(shapely.union_all([g for g, _ in steine])), None)]:
        for t in shapely.constrained_delaunay_triangles(g).geoms:
            m.flaeche([(x, y, hoch(x)) for x, y in list(orient(t).exterior.coords)[:3]], '#A39A8C' if k is None else farben[k])


def stuetzmauer(m, mf, stufen):
    dick, oben = .45, .72
    innen = versatz(KURVE, -dick, zu=False)
    R0, l = wand((56.50, 20.50), (54.70, 31.40))
    innen[-1] = R0.p(.02, -dick, 0)[:2]
    # Das Geländenetz springt am Fuß der Mauer etwas vor, darum stehen die Außenflächen leicht vor der kartierten Linie
    R = versetzt(R0, 0, .15)
    aussen = versatz(KURVE, .30, zu=False)
    A_, B_ = np.array(aussen[-2]), np.array(aussen[-1])
    t = ((R.o[:2] - B_) @ R.n[:2]) / ((A_ - B_) @ R.n[:2])
    aussen[-1] = B_ + (A_ - B_) * t
    vorn = versatz(aussen, .17, zu=False)
    vorn[-1] = vorn[-1] + (A_ - B_) / np.linalg.norm(A_ - B_) * .12
    for i, (p, q) in enumerate(zip(aussen, aussen[1:])):
        W, lw = wand(p, q)
        nischen = {2: 1.30, 6: 1.05}
        loecher = mauernische(m, W, lw / 2, nischen[i]) if i in nischen else []
        lochwand(m, W, [(0, FUSS), (lw, FUSS), (lw, oben), (0, oben)], loecher, 0, PUTZMAUER)
        z0, z1 = STRASSE[i] + .52, STRASSE[i + 1] + .52
        if i in nischen:  # am Tor unterbrochen
            for a, b, za, zb, en in ((0, lw / 2 - nischen[i] / 2 - .02, z0, (z0 + z1) / 2, (False, True)), (lw / 2 + nischen[i] / 2 + .02, lw, (z0 + z1) / 2, z1, (True, False))):
                mauerfuss(m, W.p(a, 0, 0)[:2], vorn[i] if a == 0 else W.p(a, .17, 0)[:2], za, W.p(b, 0, 0)[:2], vorn[i + 1] if b == lw else W.p(b, .17, 0)[:2], zb, en)
        else:
            mauerfuss(m, p, vorn[i], z0, q, vorn[i + 1], z1, (i == 0, False))
    umlauf(m, aussen, [(0, -2.76), (.10, -2.71), (.10, -2.59), (0, -2.54)], DECKSTEIN, zu=False)
    umlauf(m, aussen, [(0, .60), (.07, .60), (.07, oben)], DECKSTEIN, zu=False)
    kante = versatz(innen, -.05, zu=False)
    for (p, q), (r, s) in zip(zip(versatz(aussen, .07, zu=False), versatz(aussen, .07, zu=False)[1:]), zip(kante, kante[1:])):
        m.flaeche([(*p, oben), (*q, oben), (*s, oben + .03), (*r, oben + .03)], DECKSTEIN)
        m.flaeche([(*s, .60), (*r, .60), (*r, oben + .03), (*s, oben + .03)], DECKSTEIN)
    for p, q in zip(innen, innen[1:]):
        m.flaeche([(*q, -1.2), (*p, -1.2), (*p, oben), (*q, oben)], PUTZMAUER)
    laterne(m, *versatz(KURVE, -.1, zu=False)[5], oben)
    # schräge Mauer neben der Treppe
    umriss = [(SCHRAEGE[0][0], FUSS), (l, FUSS), *SCHRAEGE[::-1]]
    tuer = [(1.12, FUSS + .01), (2.12, FUSS + .01), (2.12, -3.46), (1.12, -3.46)]
    auge = ring(3.45, -3.95, .36, 12)
    lochwand(m, R, umriss, [tuer, auge], 0, PUTZMAUER)
    for o, farbe in ((tuer, HOLZ), (auge, DUNKEL)):
        laibung(m, R, o, 0, o, -.28, DECKSTEIN)
        blatt(m, R, o, -.28, farbe)
    quaderrahmen(m, R, 1.12, 2.12, -6.9, -3.46)
    for a, b, za, zb, en in ((.17, 1.10, -6.23, -6.24, (False, True)), (2.14, l, -6.27, -5.52, (True, True))):
        mauerfuss(m, R.p(a, 0, 0)[:2], R.p(a, .13, 0)[:2], za, R.p(b, 0, 0)[:2], R.p(b, .13, 0)[:2], zb, en)
    laibung(m, R, ring(3.45, -3.95, .48, 12), .03, auge, .03, DECKSTEIN)
    for a in (3.33, 3.45, 3.57):
        tafel(mf, R, a - .015, a + .015, -4.28, -3.62, -.15, EISEN)
    dick += .15  # die Innenseite bleibt auf der kartierten Linie
    H = Rahmen(R.p(0, -dick, 0)[:2], -R.u[:2])
    lochwand(m, H, [(-a, z) for a, z in umriss[::-1]], [], 0, PUTZMAUER)
    for (a, z), (b, y) in zip(SCHRAEGE, SCHRAEGE[1:]):
        m.flaeche([R.p(a, .07, z + .03), R.p(b, .07, y + .03), R.p(b, -dick - .05, y + .03), R.p(a, -dick - .05, z + .03)], DECKSTEIN)
        for n in (.07, -dick - .05):
            v = [R.p(a, n, z - .12), R.p(b, n, y - .12), R.p(b, n, y + .03), R.p(a, n, z + .03)]
            m.flaeche(v if n > 0 else v[::-1], DECKSTEIN)
        for n0, n1 in ((0, .07), (-dick - .05, -dick)):
            m.flaeche([R.p(a, n0, z - .12), R.p(b, n0, y - .12), R.p(b, n1, y - .12), R.p(a, n1, z - .12)], DECKSTEIN)
    z = SCHRAEGE[-1][1]
    m.flaeche([R.p(l, 0, FUSS), R.p(l, -dick, FUSS), R.p(l, -dick, z), R.p(l, 0, z)], PUTZMAUER)
    m.flaeche([R.p(l, .07, z - .12), R.p(l, -dick - .05, z - .12), R.p(l, -dick - .05, z + .03), R.p(l, .07, z + .03)], DECKSTEIN)
    a, z = SCHRAEGE[0]
    m.flaeche([R.p(a, -dick, FUSS), R.p(a, 0, FUSS), R.p(a, 0, z - .12), R.p(a, -dick, z - .12)], PUTZMAUER)
    m.flaeche([R.p(a, -dick - .05, z - .12), R.p(a, .07, z - .12), R.p(a, .07, z + .03), R.p(a, -dick - .05, z + .03)], DECKSTEIN)
    p, q = versatz(aussen, .07, zu=False)[-1], kante[-1]
    m.flaeche([(*p, .48), (*q, .68), (*q, oben + .03), (*p, oben)], DECKSTEIN)
    p, q = versatz(aussen, .07, zu=False)[0], kante[0]
    m.flaeche([(*q, .60), (*p, .60), (*p, oben), (*q, oben + .03)], DECKSTEIN)
    # Absatz oben: Er deckt die abgerundete Geländekante zu und beginnt knapp unter dem heilen Pflaster
    boden = lambda x: -.50 + .023 * (x - 55)
    T = Rahmen((54.75, 20.0), (-1.55, 11.85))
    lt = math.dist((54.75, 20.0), (53.20, 31.85))
    w0, w1 = -1.25, 1.45  # rechts steckt sie in der Mauer
    ende = (63.6, 11.87)
    pflaster(m, [(52.4, 17.3), (60.0, 17.1), (61.0, 15.8), (62.0, 14.7), (62.9, 13.5), (63.5, 12.4), ende, *innen[:-1], (56.3, 20.05), T.p(0, w1, 0)[:2], T.p(0, w0, 0)[:2], (52.4, 19.7)], boden)
    m.flaeche([(*ende, FUSS), (*innen[0], FUSS), (*innen[0], boden(innen[0][0])), (*ende, boden(ende[0]))], PUTZMAUER)  # Südende
    m.flaeche([(*innen[0], FUSS), (*aussen[0], FUSS), (*aussen[0], oben), (*innen[0], oben)], PUTZMAUER)
    # Treppe: oben 15 Stufen, Podest, 17 Stufen. Die Stufen selbst sind nur Bild, begehbar sind schiefe Ebenen dicht darunter.
    # Am oberen Ende jedes Laufs ist der Übergang abgeschrägt, denn an Kanten bliebe die Spielfigur hängen.
    stelle, z, erste, knapp = 0., -.507, .065, .015
    hoehen = [(0., z)]
    for k, tritt, ziel in ((15, .335, -2.65), (1, .90, -2.65), (17, None, -5.65)):
        tritt = tritt or (lt - stelle) / k
        hoch = (z - erste - ziel) / max(k - 1, 1)
        if k == 1:  # Podest, reicht unter die letzte Stufe darüber
            m.flaeche([T.p(stelle - .335, w0, z - .03), T.p(stelle - .335, w1, z - .03), T.p(stelle + tritt, w1, z - .03), T.p(stelle + tritt, w0, z - .03)], '#AFA591')
        else:
            a, b, za = stelle, stelle + k * tritt, z - erste - knapp
            eben = lambda x: za - (x - a) / tritt * hoch
            o0, o1 = ((boden(T.p(0, w, 0)[0]) if a == 0 else z - .03) for w in (w0, w1))
            m.flaeche([T.p(a, w0, o0), T.p(a, w1, o1), T.p(a + .40, w1, eben(a + .40)), T.p(a + .40, w0, eben(a + .40))], '#AFA591')
            m.flaeche([T.p(a + .40, w0, eben(a + .40)), T.p(a + .40, w1, eben(a + .40)), T.p(b, w1, eben(b)), T.p(b, w0, eben(b))], '#AFA591')
        for i in range(k):
            if k > 1:
                tiefer = z - (hoch if i else erste)
                o1, o0 = (boden(T.p(0, w, 0)[0]) if stelle == 0 else z for w in (w1, w0))
                stufen.flaeche([T.p(stelle, w1, tiefer), T.p(stelle, w0, tiefer), T.p(stelle, w0, o0), T.p(stelle, w1, o1)], '#AFA591')
                z = tiefer
            stufen.flaeche([T.p(stelle, w0, z), T.p(stelle, w1, z), T.p(stelle + tritt, w1, z), T.p(stelle + tritt, w0, z)], '#C9BCA4')
            if stelle + tritt > l - .3:  # vor dem Ende der Mauer sieht man die Stufen von der Seite
                stufen.flaeche([T.p(stelle, w1, FUSS), T.p(stelle + tritt, w1, FUSS), T.p(stelle + tritt, w1, z), T.p(stelle, w1, z)], '#AFA591')
            stelle += tritt
        hoehen.append((stelle, z))
    stufen.flaeche([T.p(lt, w1, z - .4), T.p(lt, w0, z - .4), T.p(lt, w0, z), T.p(lt, w1, z)], '#AFA591')  # Antritt
    for (a, z0), (b, z1) in zip(hoehen, hoehen[1:]):  # Wange zur Kirche hin
        for n, s in ((w0, 1), (w0 - .28, -1)):
            v = [T.p(a, n, -8.), T.p(b, n, -8.), T.p(b, n, z1 + .34), T.p(a, n, z0 + .34)]
            m.flaeche(v if s > 0 else v[::-1], PUTZMAUER)
        m.flaeche([T.p(a, w0, z0 + .34), T.p(b, w0, z1 + .34), T.p(b, w0 - .28, z1 + .34), T.p(a, w0 - .28, z0 + .34)], DECKSTEIN)
        stange(mf, T.p(a, w1 - .58, z0 + .95), T.p(b, w1 - .58, z1 + .95), .025, EISEN)  # Handlauf
        for i in range(4):
            t = i / 4
            p = T.p(a + (b - a) * t, w1 - .58, z0 + (z1 - z0) * t)
            stange(mf, p, p + (0, 0, .95), .02, EISEN)
    a, z = hoehen[-1]
    m.flaeche([T.p(a, w0 - .28, -8.), T.p(a, w0, -8.), T.p(a, w0, z + .34), T.p(a, w0 - .28, z + .34)][::-1], PUTZMAUER)
    a, z = hoehen[0]
    m.flaeche([T.p(a, w0 - .28, -2.), T.p(a, w0, -2.), T.p(a, w0, z + .34), T.p(a, w0 - .28, z + .34)], PUTZMAUER)


def laterne(m, x, y, z):
    """Alte Straßenlaterne auf der Brüstung"""
    drehkoerper(m, x, y, [(.09, z), (.09, z + .14), (.04, z + .20), (.035, z + 1.55), (.09, z + 1.60), (.09, z + 1.64)], 6, EISEN)
    drehkoerper(m, x, y, [(.11, z + 1.64), (.17, z + 2.05)], 6, '#F2E7C4')
    drehkoerper(m, x, y, [(.21, z + 2.04), (.21, z + 2.08), (.06, z + 2.26), (.03, z + 2.40), (0, z + 2.44)], 6, EISEN)
    drehkoerper(m, x, y, [(0, z + 2.03), (.21, z + 2.04)], 6, EISEN)


# ---------------------------------------------------------------- alles zusammen
def perlach():
    t, k, g, s = Netz(), Netz(), Netz(), Netz()
    fein = {name: Netz() for name in ('sockel', 'kirche', 'mauer')}
    plakate, scheiben = Netz(), Netz()
    turm(t)
    sockelbau(t, fein['sockel'])
    laeden(t, fein['sockel'], plakate, scheiben)
    kirche(k, fein['kirche'])
    suedportal(k, fein['kirche'])
    anbau(k, fein['kirche'])
    stuetzmauer(g, fein['mauer'], s)
    for n in (t, k, g, s, plakate, scheiben, *fein.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Perlachturm': {'Stein': t}, 'St_Peter': {'Stein': k}, 'Perlachberg': {'Stein': g}, 'Perlachtreppe_figuren': {'Stein': s}, **{f'Perlach_{n}_fein': {'Stein': v} for n, v in fein.items()},
            'Perlach_aushang_fein': {'Requisite': plakate, 'Scheibe': scheiben}}


if __name__ == '__main__':
    import sys
    P = perlach()
    print({n: len(t['Stein'].i) // 3 for n, t in P.items()}, schreibe_glb(sys.argv[1], P, hoehe=FUSS), 'Dreiecke')
