"""Straßenmöbel: python moebel.py ../assets/requisiten
Schreibt moebel.glb, je Möbelstück ein Knoten. Wo sie stehen, leitet moebel.gd aus OpenStreetMap ab, aufgestellt werden sie von
scripts/furniture.gd. Dort stehen auch die Maße für die Kollision, der Selbsttest vergleicht beide.
x = rechts, y = vorn (in Godot -Z), z = oben, alles in Metern. Die Füße reichen in den Boden, damit am Hang nichts schwebt.
Vorbilder sind Fotos vom Königsplatz: die Bank mit zwei Betonwangen, die langen dunklen Bänke am Park, die Papierkörbe auf einem Fuß
und die schmalen Radbügel. Die Plakate kommen aus plakate.py und sind erfunden, der Briefkasten trägt kein Logo.
Hinter jeder Farbe steht als letztes Zahlenpaar der Stoff, die Liste steht oben in moebel.gdshader. Ohne ist es lackiertes Metall."""
import math
import sys
import numpy as np
from blech import KLAR, abgerundet, drehform, gitter, kissen, platte, rohr
from geo import Netz, schreibe_glb

TIEF = -.25  # so weit reichen die Füße in den Boden
GRANIT, BETON, LATTEN, LACKHOLZ, ZINK, GUMMI, PAPIER = '01', '02', '03', '04', '05', '06', '08'
STEIN, GUSS, STAHL, DUNKEL, REIFEN = '#B9B4A8' + GRANIT, '#A9A59B' + BETON, '#8C9296' + ZINK, '#43484B', '#26282B' + GUMMI


def brett(m, y, z, halb, farbe, kipp=0.):
    """Latte quer über die ganze Bank"""
    abgerundet(m, (0, y, z), halb, farbe, .007, kipp=kipp)


def klotz(m, x0, x1, y0, y1, z0, z1, farbe, fase=.004):
    abgerundet(m, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), ((x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2), farbe, fase)


def bild(m, P, nr, u=(0., 1.), v=(0., 1.)):
    """Papier mit einem Bild aus plakate.webp, nr wie dort. P = Punktraster [2, k, 3], erste Zeile oben, Spalten von links nach rechts"""
    P = np.array(P, float)
    t = np.linspace(*u, P.shape[1])
    for j in range(P.shape[1] - 1):
        m.flaeche([P[1, j], P[1, j + 1], P[0, j + 1], P[0, j]], '#FFFFFF' + PAPIER, uv=[(t[j], v[1]), (t[j + 1], v[1]), (t[j + 1], v[0]), (t[j], v[0])], uv2=(float(nr), 0.))


# ------------------------------------------------------------------------------------------------ Bänke

def bank(holz, laenge=2.2, fuss=.72):
    """Städtische Bank: drei Bretter als Sitz, zwei als Lehne, zwei Wangen aus Beton"""
    m, h = Netz(), laenge / 2
    for y, z, tief in ((.17, .452, .083), (.02, .444, .055), (-.10, .436, .053)):
        brett(m, y, z, (h, tief, .022), holz, -2)
    for y, z in ((-.225, .64), (-.265, .81)):
        brett(m, y, z, (h, .018, .07), holz, 12)
    for x in (-fuss, fuss):
        platte(m, x - .05, x + .05, [(-.14, TIEF), (.10, TIEF), (.10, 0), (.20, .42), (-.17, .42), (-.14, 0)], GUSS, .010)
        rohr(m, [(x, -.15, .36), (x, -.215, .50), (x, -.30, .88)], .022, STAHL, seg=8)
        for y, z in ((-.203, .645), (-.243, .815)):  # Schrauben
            kissen(m, (x, y, z), (.012, .006, .012), STAHL, 1., 6, 3)
    return m


def parkbank(holz):
    """Ein Stück der langen Bänke am Königsplatz, zwei Meter lang. Mehrere hintereinander ergeben eine Reihe."""
    m = Netz()
    for y in (.17, .03, -.11):
        brett(m, y, .428, (.996, .06, .022), holz)
    for y, z in ((-.21, .63), (-.24, .80)):
        brett(m, y, z, (.996, .02, .068), holz, 10)
    for x in (-.88, .88):
        platte(m, x - .035, x + .035, [(-.17, TIEF), (.21, TIEF), (.21, .405), (-.17, .405)], DUNKEL)
        rohr(m, [(x, -.17, .30), (x, -.20, .50), (x, -.275, .86)], .026, DUNKEL, seg=8)
    return m


def hocker(holz):
    """Bank ohne Lehne"""
    m = Netz()
    for y in (-.17, -.057, .057, .17):
        brett(m, y, .428, (.95, .05, .022), holz)
    for x in (-.68, .68):
        klotz(m, x - .04, x + .04, -.19, .19, TIEF, .405, DUNKEL, .008)
    return m


def drahtbank(farbe, lehne=True):
    """Bank aus Stahl, wie sie an Haltestellen steht"""
    m = Netz()
    for y in np.linspace(-.18, .18, 8):
        rohr(m, [(-.9, y, .44), (.9, y, .44)], .012, farbe, seg=6)
    if lehne:
        for k in range(6):
            rohr(m, [(-.9, -.24 - .0134 * k, .54 + .054 * k), (.9, -.24 - .0134 * k, .54 + .054 * k)], .012, farbe, seg=6)
    for x in (-.89, -.62, .62, .89):  # Querstäbe halten den Draht zusammen
        rohr(m, [(x, -.20, .428), (x, .20, .428)], .012, farbe, seg=6)
        if lehne:
            rohr(m, [(x, -.245, .50), (x, -.32, .835)], .012, farbe, seg=6)
    for x in (-.62, .62):
        klotz(m, x - .02, x + .02, -.20, .20, .395, .425, STAHL)
        rohr(m, [(x, 0, TIEF), (x, 0, .40)], .035, STAHL, seg=12)
        drehform(m, x, 0, [(.075, -.05), (.075, .012), (.036, .018)], STAHL, 14)
        if lehne:
            rohr(m, [(x, -.20, .41), (x, -.24, .50), (x, -.33, .85)], .018, STAHL, seg=8)
    return m


def steinbank():
    m = Netz()
    klotz(m, -.8, .8, -.24, .24, TIEF, .45, STEIN, .018)
    return m


def steinsitz():
    """Einzelsitz mit Lehne, wie er zwischen den Pfeilern der Schranne am Moritzplatz steht"""
    m = Netz()
    klotz(m, -.29, .29, -.24, .24, TIEF, .45, STEIN, .018)
    klotz(m, -.29, .29, -.24, -.12, .43, .86, STEIN, .018)
    return m


# ------------------------------------------------------------------------------------------------ Was sonst noch herumsteht

def papierkorb():
    m, hell = Netz(), '#6B7276'
    drehform(m, 0, 0, [(.10, TIEF), (.10, .012), (.05, .02), (.05, .30)], DUNKEL, 16)
    drehform(m, 0, 0, [(0, .285), (.17, .29), (.20, .32), (.20, .80), (.20, .855), (.213, .865), (.215, .89), (.208, .91), (.185, .91), (.178, .895), (.178, .60), (0, .60)], hell, 28,
             ['#565C60', '#565C60', hell, '#5B6266', '#4C5256', '#4C5256', '#4C5256', '#4C5256', '#4C5256', '#1D1F21', '#1D1F21'])
    rohr(m, [(.186 * math.cos(w), .186 * math.sin(w), .84) for w in np.linspace(0, 2 * math.pi, 20, endpoint=False)], .006, '#1D1F21', seg=4, zu=True)
    klotz(m, -.05, .05, .195, .206, .60, .70, '#8D9498')  # Aschenbecher
    return m


def poller():
    m = Netz()
    drehform(m, 0, 0, [(.085, TIEF), (.085, .02), (.065, .03), (.065, .70), (.069, .705), (.069, .755), (.065, .76), (.065, .855), (.060, .885), (.046, .915), (.025, .932), (0, .94)], DUNKEL, 20,
             [DUNKEL] * 4 + ['#D9D6CC'] + [DUNKEL] * 6)
    return m


def steinblock():
    m = Netz()
    klotz(m, -.27, .27, -.27, .27, TIEF, .48, STEIN, .020)
    return m


def buegel():
    """Radbügel: dünnes Rohr, einen Meter breit"""
    m, r = Netz(), .10
    ecke = [(.5 - r + r * math.sin(w), .82 - r + r * math.cos(w)) for w in np.linspace(math.pi / 2, 0, 5)]
    rohr(m, [(0, -.5, TIEF)] + [(0, -y, z) for y, z in ecke] + [(0, y, z) for y, z in ecke[::-1]] + [(0, .5, TIEF)], .022, STAHL, seg=8, deckel=False)
    for y in (-.5, .5):
        drehform(m, 0, y, [(.055, -.05), (.055, .008), (.023, .012)], STAHL, 10)
    return m


def klemme():
    """Vorderradhalter an der Wand oder am Boden"""
    m = Netz()
    for x in (-.045, .045):
        rohr(m, [(x, .30, TIEF), (x, .30, .20), (x, .33, .28), (x, .42, .35), (x, .51, .365), (x, .60, .35), (x, .69, .28), (x, .72, .20), (x, .72, TIEF)], .010, STAHL, seg=6, deckel=False)
    return m


def fahrrad(rahmen, korb=False):
    m, r = Netz(), .335
    hinten, vorn, tret, sattel, kopf = (-.53, r), (.54, r), (-.07, .28), (-.21, .76), (.37, .84)
    for y, z in (hinten, vorn):
        for radius, dick, farbe, seg in ((r, .018, REIFEN, 7), (r - .023, .010, STAHL, 5)):  # Reifen und Felge
            rohr(m, [(0, y + radius * math.cos(w), z + radius * math.sin(w)) for w in np.linspace(0, 2 * math.pi, 28, endpoint=False)], dick, farbe, seg=seg, zu=True)
        for k in range(9):
            w = math.pi * (k + .3) / 9
            c, s = (r - .02) * math.cos(w), (r - .02) * math.sin(w)
            rohr(m, [(0, y - c, z - s), (0, y + c, z + s)], .0022, STAHL, seg=3, deckel=False)
        rohr(m, [(-.055, y, z), (.055, y, z)], .018, STAHL, seg=8)
    for a, b, d in ((sattel, kopf, .016), (tret, sattel, .016), (tret, (.41, .68), .02), ((.41, .66), (.36, .88), .02)):
        rohr(m, [(0, *a), (0, *b)], d, rahmen, seg=8)
    for x in (-.05, .05):
        rohr(m, [(x * .5, *tret), (x, *hinten)], .010, rahmen, seg=6)
        rohr(m, [(x * .3, *sattel), (x, *hinten)], .009, rahmen, seg=6)
        rohr(m, [(x * .7, .42, .66), (x, .45, .56), (x, *vorn)], .012, rahmen, seg=6)
    rohr(m, [(0, -.21, .76), (0, -.245, .91)], .013, STAHL, seg=8)
    kissen(m, (0, -.30, .935), (.075, .085, .028), REIFEN, .8, 10, 6, kipp=4)  # Sattel
    kissen(m, (0, -.21, .932), (.030, .105, .022), REIFEN, .8, 8, 6, kipp=4)
    rohr(m, [(0, .36, .86), (0, .33, 1.0)], .014, STAHL, seg=8)
    rohr(m, [(-.29, .17, 1.0), (-.26, .25, 1.012), (-.20, .31, 1.02), (-.08, .335, 1.01), (.08, .335, 1.01), (.20, .31, 1.02), (.26, .25, 1.012), (.29, .17, 1.0)], .011, STAHL, seg=6)
    for x in (-1, 1):
        rohr(m, [(x * .272, .215, 1.005), (x * .30, .13, .995)], .017, REIFEN, seg=8)
        rohr(m, [(x * .06, -.07, .28), (x * .07, -.07 + x * .11, .28 - x * .12)], .009, STAHL, seg=6)
        klotz(m, x * .115 - .045, x * .115 + .045, -.105 + x * .11, -.035 + x * .11, .27 - x * .12, .29 - x * .12, REIFEN)
    rohr(m, [(.043, -.07, .28), (.049, -.07, .28)], .088, STAHL, seg=20)
    rohr(m, [(.043, *hinten), (.049, *hinten)], .042, STAHL, seg=12)
    for z in (-.082, .082):  # Kette
        rohr(m, [(.046, -.07, .28 + z), (.046, hinten[0], hinten[1] + z * .47)], .004, '#2B2D2F', seg=4)
    for y, z, w0, w1 in ((*hinten, 20, 175), (*vorn, 15, 150)):  # Schutzbleche
        q = r + .035
        rohr(m, [(0, y + q * math.cos(math.radians(w)), z + q * math.sin(math.radians(w))) for w in np.linspace(w0, w1, 11)], .024, rahmen, seg=6, flach=.35)
    kissen(m, (0, .455, .80), (.032, .028, .032), '#D8DDE0', .9, 8, 5)  # Lampen
    kissen(m, (0, -.905 if not korb else -.90, .56), (.022, .012, .022), '#9C1F18', .9, 8, 4)
    if korb:
        klotz(m, -.17, .17, .44, .70, .84, 1.06, '#A5814F' + LACKHOLZ, .02)
        klotz(m, -.15, .15, .46, .68, 1.052, 1.062, '#5B4227')
    else:  # Gepäckträger
        for x in (-.06, .06):
            rohr(m, [(x, -.36, .74), (x, -.80, .74), (x * .8, *hinten)], .007, STAHL, seg=5, deckel=False)
        for y in (-.45, -.60, -.75):
            rohr(m, [(-.06, y, .74), (.06, y, .74)], .005, STAHL, seg=4)
    return m


def briefkasten():
    m, gelb = Netz(), '#DDA900'
    klotz(m, -.04, .04, -.09, -.01, TIEF, .75, '#8A8D8C' + ZINK, .008)
    form = [(-.17, .72), (.15, .72), (.15, 1.255)]  # die Kappe fällt nach vorn ab
    form += [(.15 - .035 * (1 - math.cos(w)), 1.255 + .035 * math.sin(w)) for w in np.linspace(.3, 1.2, 4)]
    form += [(-.075, 1.372), (-.105, 1.38), (-.135, 1.38), (-.16, 1.366), (-.17, 1.34)]
    platte(m, -.20, .20, form, gelb, .014, knick=50)
    klotz(m, -.155, .155, .147, .156, 1.165, 1.235, '#BE8F00', .003)  # Klappe vor dem Schlitz
    klotz(m, -.145, .145, .150, .1575, 1.185, 1.212, '#1E1C19', .001)
    klotz(m, -.125, .125, .147, .156, .835, 1.115, '#BE8F00', .003)
    bild(m, [[(.115, .1565, 1.105), (-.115, .1565, 1.105)], [(.115, .1565, .845), (-.115, .1565, .845)]], 15, v=(0., .5))  # Leerungszeiten
    return m


def schaltkasten():
    m, grau = Netz(), '#98A098'
    klotz(m, -.56, .56, -.17, .17, TIEF, .14, '#8B8E89' + BETON, .008)
    klotz(m, -.55, .55, -.16, .16, .14, 1.19, grau)
    platte(m, -.58, .58, [(-.19, 1.175), (.19, 1.175), (.19, 1.20), (.05, 1.23), (-.05, 1.23), (-.19, 1.20)], '#889088')
    for x in (-.27, .27):
        klotz(m, x - .245, x + .245, .15, .171, .20, 1.12, '#A2AAA2')
        klotz(m, x + .165, x + .185, .168, .188, .62, .74, DUNKEL)
        for z in np.linspace(.26, .36, 5):  # Lüftungsschlitze
            for vor, tief, farbe in ((.1705, .008, '#3A3E3C'), (.1735, .004, '#A2AAA2')):
                abgerundet(m, (x - .02, vor, z + (.007 if tief == .004 else 0)), (.13, tief / 2, .006), farbe, .001)
        klotz(m, x - .20, x - .10, .168, .1725, .90, 1.02, '#E2B21A', .001)
    return m


def wartehaus():
    """Wartehäuschen aus Stahl und Glas, vier Meter lang, mit Sitzbank, Fahrplan und einer Vitrine für Plakate"""
    m, g, dach = Netz(), Netz(), '#4E565A'
    for x in (-1.92, 0, 1.92):
        klotz(m, x - .035, x + .035, -.68, -.61, TIEF, 2.42, STAHL, .006)
    for x in (-1.92, 1.92):
        klotz(m, x - .035, x + .035, .45, .52, TIEF, 2.42, STAHL, .006)
    for x in (-1.92,):
        for z in (.12, 2.30):
            klotz(m, x - .02, x + .02, -.61, .45, z, z + .04, STAHL)
    for z in (.12, 2.30):
        klotz(m, -1.885, 1.885, -.66, -.63, z, z + .04, STAHL)
    for x0, x1 in ((-1.875, -.045), (.045, 1.875)):  # Rückwand
        abgerundet(g, ((x0 + x1) / 2, -.645, 1.23), ((x1 - x0) / 2, .005, 1.065), KLAR, .001)
    abgerundet(g, (-1.92, -.08, 1.23), (.005, .52, 1.065), KLAR, .001)
    klotz(m, -2.08, 2.08, -.79, .79, 2.42, 2.53, dach, .02)
    klotz(m, -1.98, 1.98, -.70, .70, 2.52, 2.57, '#5E676B', .02)
    klotz(m, -1.90, 1.90, -.55, -.49, 2.385, 2.425, '#D8DAD6')  # Leuchte unter dem Dach
    for y in (-.44, -.31, -.18):  # Sitzbank
        klotz(m, -1.45, .55, y - .055, y + .055, .405, .45, '#9B7350' + LATTEN, .007)
    for x in (-1.2, .3):
        klotz(m, x - .025, x + .025, -.48, -.14, .37, .407, STAHL)
        klotz(m, x - .025, x + .025, -.34, -.28, TIEF, .38, STAHL)
    klotz(m, 1.86, 1.98, -.56, .41, .30, 2.05, DUNKEL, .008)  # Vitrine
    for nr, vz in ((0, 1), (7, -1)):
        x, y = 1.92 + vz * .0615, -vz * .415
        bild(m, [[(x, y - .075, 1.77 + .11), (x, -y - .075, 1.77 + .11)], [(x, y - .075, .48 + .22), (x, -y - .075, .48 + .22)]], nr)
        abgerundet(g, (1.92 + vz * .068, -.075, 1.18), (.002, .45, .83), KLAR, .001)
    klotz(m, .95, 1.55, -.635, -.615, 1.32, 1.76, DUNKEL)  # Fahrplan an der Rückwand
    bild(m, [[(1.53, -.6135, 1.745), (.97, -.6135, 1.745)], [(1.53, -.6135, 1.345), (.97, -.6135, 1.345)]], 15, v=(.5, 1.))
    return {'Stein': m, 'Glas': g}


# ------------------------------------------------------------------------------------------------ Ampeln

SCHWARZ, GELB = '#26292B', '#E0A512'


def signal(m, x, oben, glas, anzahl, tafel=False):
    """Gehäuse vor einem Mast, vorn schließt es bei y = 0,22 ab. oben = Höhe des obersten Glases, glas = dessen Radius. Die
    Gläser selbst zeichnet ampel.gdshader, ihre Stellen stehen in signal_lamps.gd. tafel = schwarze Fläche mit weißem Rand"""
    abstand, rand = glas * 2 + .03, glas + .035
    unten = oben - abstand * (anzahl - 1)
    klotz(m, x - rand, x + rand, .06, .22, unten - rand, oben + rand, SCHWARZ, .012)
    if tafel:
        for d, y, farbe in ((.20, .085, '#ECEAE2'), (.165, .097, SCHWARZ)):
            klotz(m, x - rand - d, x + rand + d, .075, y, unten - rand - d, oben + rand + d, farbe, .003)
    for k in range(anzahl):  # Blenden gegen die Sonne
        z, r, tief = oben - k * abstand, glas + .012, glas * 1.05
        w = np.radians(np.linspace(-10, 190, 15))
        for q, s in ((r, 1), (r - .004, -1)):
            P = np.array([[(x + q * math.cos(a), y, z + q * math.sin(a)) for a in w] for y in (.218, .22 + tief)])
            gitter(m, P[:, ::s], SCHWARZ)


def ampelmast(*weit):
    """Drei Lichter neben der Fahrbahn und auf einem Ausleger noch einmal darüber, so weit vom Mast weg wie genannt"""
    m, hoch = Netz(), 5.75 if weit else 3.42
    dick = .06 + .025 * len(weit)
    drehform(m, 0, 0, [(dick + .03, TIEF), (dick + .03, .16), (dick, .20), (dick, 1.1), (dick * .85, hoch), (dick * .6, hoch + .022), (0, hoch + .03)], STAHL, 18, [DUNKEL, DUNKEL] + [STAHL] * 4)
    signal(m, 0, 3.10, .15, 3)
    for z in (2.35, 3.20):
        klotz(m, -.03, .03, 0, .07, z, z + .05, DUNKEL)
    if weit:
        rohr(m, [(0, 0, 5.30), (.15, 0, 5.43), (.35, 0, 5.52), (.7, 0, 5.58), (1.2, 0, 5.62), (weit[-1] + .15, 0, 5.72)], [.06, .06, .06, .058, .055, .04], STAHL, seg=12)
    for x in weit:
        signal(m, x, 5.98, .15, 3, True)
    return m


def fussgaengerampel():
    m = Netz()
    drehform(m, 0, 0, [(.08, TIEF), (.08, .14), (.05, .17), (.05, 2.86), (.035, 2.875), (0, 2.88)], STAHL, 16, [DUNKEL, DUNKEL] + [STAHL] * 3)
    signal(m, 0, 2.70, .11, 2)
    klotz(m, -.05, .05, -.11, -.03, .98, 1.17, GELB, .010)  # der Taster zeigt zum Gehweg
    klotz(m, -.028, .028, -.118, -.105, 1.02, 1.09, '#A8241C', .004)
    return m


# ------------------------------------------------------------------------------------------------ Litfaßsäule

def litfass():
    m, r, kupfer = Netz(), .62, '#4A5F59'
    drehform(m, 0, 0, [(.72, TIEF), (.72, .20), (.70, .23), (.645, .27), (.645, .30), (r, .31)], '#8E9089' + BETON, 40)
    drehform(m, 0, 0, [(r, .30), (r, 2.76)], '#CFC8B6' + BETON, 48)
    drehform(m, 0, 0, [(r, 2.72), (.66, 2.735), (.68, 2.76), (.73, 2.80), (.76, 2.85), (.76, 2.90), (.74, 2.93), (.66, 2.965), (.52, 3.08), (.36, 3.19), (.20, 3.27), (.085, 3.33), (.05, 3.37), (.045, 3.43)], kupfer, 40)
    drehform(m, 0, 0, [(.045, 3.43), (.072, 3.455), (.085, 3.50), (.076, 3.55), (.045, 3.588), (0, 3.60)], '#B88A33' + ZINK, 14)
    hoch = 1.10
    halb = hoch * 512 / 724 / r / 2
    for i in range(10):  # zwei Reihen Plakate rundum, die obere ist versetzt
        w, z = i % 5 * math.radians(72) + (i // 5) * .55, .37 + (i // 5) * 1.17
        q = r + .003 + .001 * (i % 3)
        P = [[(q * math.cos(a), q * math.sin(a), h) for a in np.linspace(w - halb, w + halb, 9)] for h in (z + hoch, z)]
        bild(m, P, i)
    return m


MODELLE = {
    'Bank': lambda: bank('#B07E4E' + LATTEN), 'Bank_gruen': lambda: bank('#47704F' + LACKHOLZ), 'Bank_braun': lambda: bank('#7C5136' + LATTEN), 'Bank_orange': lambda: bank('#C4642A' + LACKHOLZ),
    'Parkbank': lambda: parkbank('#7D6A57' + LATTEN), 'Hocker': lambda: hocker('#B07E4E' + LATTEN),
    'Drahtbank': lambda: drahtbank('#8E969B'), 'Drahtbank_weiss': lambda: drahtbank('#DCDCD6'), 'Drahthocker': lambda: drahtbank('#8E969B', False),
    'Steinbank': steinbank, 'Steinsitz': steinsitz, 'Steinblock': steinblock, 'Papierkorb': papierkorb, 'Poller': poller,
    'Buegel': buegel, 'Klemme': klemme, 'Rad_rot': lambda: fahrrad('#A2342D'), 'Rad_blau': lambda: fahrrad('#2F5D86'), 'Rad_schwarz': lambda: fahrrad('#2B2E31', True),
    'Rad_mint': lambda: fahrrad('#86AE99', True), 'Briefkasten': briefkasten, 'Schaltkasten': schaltkasten, 'Wartehaus': wartehaus, 'Litfasssaeule': litfass,
    'Ampelmast': ampelmast, 'Ampelausleger': lambda: ampelmast(3.6), 'Ampelausleger_lang': lambda: ampelmast(3.6, 7.0), 'Fussgaengerampel': fussgaengerampel,
}

if __name__ == '__main__':
    netze = {name: teile if isinstance(teile := baue(), dict) else {'Stein': teile} for name, baue in MODELLE.items()}
    schreibe_glb(f'{sys.argv[1]}/moebel.glb', netze, raster=2000)
    print(', '.join(f'{name} {sum(len(n.i) for n in teile.values()) // 3}' for name, teile in netze.items()))
