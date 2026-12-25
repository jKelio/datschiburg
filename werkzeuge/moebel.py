"""Straßenmöbel: python moebel.py ../assets/requisiten
Schreibt moebel.glb, je Möbelstück ein Knoten. Wo sie stehen, leitet moebel.gd aus OpenStreetMap ab, aufgestellt werden sie von
scripts/furniture.gd. Dort stehen auch die Maße für die Kollision, der Selbsttest vergleicht beide.
x = rechts, y = vorn (in Godot -Z), z = oben, alles in Metern. Die Füße reichen in den Boden, damit am Hang nichts schwebt.
Vorbilder sind Fotos vom Königsplatz: die Bank mit zwei Betonwangen, die langen dunklen Bänke am Park, die Papierkörbe auf einem Fuß
und die schmalen Radbügel. Die Plakate der Litfaßsäule sind erfunden, der Briefkasten trägt kein Logo."""
import math
import sys
from blech import kasten, rohr
from geo import Netz, Rahmen, drehkoerper, quader, schreibe_glb

TIEF = -.25  # so weit reichen die Füße in den Boden
BETON, STEIN, STAHL, DUNKEL, GUMMI = '#A9A59B', '#B9B4A8', '#8C9296', '#43484B', '#26282B'


def klotz(m, x0, x1, y0, y1, z0, z1, farbe, boden=False):
    quader(m, Rahmen((0, 0, 0), (-1, 0)), -x1, -x0, y0, y1, z0, z1, farbe, boden=boden)


def abgefast(m, x, y, z0, z1, farbe, fase=.03):
    """Quader um die Mitte mit abgeschrägter Oberkante"""
    unten = [(x, -y), (x, y), (-x, y), (-x, -y)]
    oben = [(x - fase, -y + fase), (x - fase, y - fase), (-x + fase, y - fase), (-x + fase, -y + fase)]
    for i in range(4):
        a, b, c, d = unten[i], unten[(i + 1) % 4], oben[(i + 1) % 4], oben[i]
        m.flaeche([(*a, z0), (*b, z0), (*b, z1 - fase), (*a, z1 - fase)], farbe)
        m.flaeche([(*a, z1 - fase), (*b, z1 - fase), (*c, z1), (*d, z1)], farbe)
    m.flaeche([(*p, z1) for p in oben], farbe)


def wange(m, x, breite, umriss, farbe):
    """Senkrechte Platte quer zur Bank, umriss = [(y, z), …] von rechts gesehen gegen den Uhrzeigersinn, konvex"""
    a, b = x - breite / 2, x + breite / 2
    m.flaeche([(b, y, z) for y, z in umriss], farbe)
    m.flaeche([(a, y, z) for y, z in umriss[::-1]], farbe)
    for (y0, z0), (y1, z1) in zip(umriss, umriss[1:] + umriss[:1]):
        m.flaeche([(b, y0, z0), (a, y0, z0), (a, y1, z1), (b, y1, z1)], farbe)


# ------------------------------------------------------------------------------------------------ Bänke

def bank(holz, laenge=2.2, fuss=.72, wangen=BETON):
    """Städtische Bank: drei Bretter als Sitz, zwei als Lehne, zwei Wangen aus Beton"""
    m, h = Netz(), laenge / 2
    for y, z, tief in ((.17, .452, .085), (.02, .444, .055), (-.10, .436, .055)):
        kasten(m, (0, y, z), (h, tief, .022), holz, kipp=-2)
    for y, z in ((-.225, .64), (-.265, .81)):
        kasten(m, (0, y, z), (h, .018, .07), holz, kipp=12)
    for x in (-fuss, fuss):
        wange(m, x, .10, [(-.14, TIEF), (.10, TIEF), (.10, 0), (.20, .42), (-.17, .42), (-.14, 0)], wangen)
        rohr(m, [(x, -.15, .36), (x, -.215, .50), (x, -.30, .88)], .025, STAHL, seg=4)
    return m


def parkbank(holz):
    """Ein Stück der langen Bänke am Königsplatz, zwei Meter lang. Mehrere hintereinander ergeben eine Reihe."""
    m = Netz()
    for y in (.17, .03, -.11):
        klotz(m, -1, 1, y - .06, y + .06, .405, .45, holz, boden=True)
    for y, z in ((-.21, .63), (-.24, .80)):
        kasten(m, (0, y, z), (1, .02, .068), holz, kipp=10)
    for x in (-.88, .88):
        wange(m, x, .07, [(-.17, TIEF), (.21, TIEF), (.21, .405), (-.17, .405)], DUNKEL)
        rohr(m, [(x, -.17, .30), (x, -.20, .50), (x, -.275, .86)], .028, DUNKEL, seg=4)
    return m


def hocker(holz):
    """Bank ohne Lehne"""
    m = Netz()
    for y in (-.17, -.057, .057, .17):
        klotz(m, -.95, .95, y - .05, y + .05, .405, .45, holz, boden=True)
    for x in (-.68, .68):
        klotz(m, x - .05, x + .05, -.19, .19, TIEF, .405, DUNKEL)
    return m


def drahtbank(farbe, lehne=True):
    """Bank aus Stahl, wie sie an Haltestellen steht"""
    m = Netz()
    for y in (-.18, -.09, 0, .09, .18):
        rohr(m, [(-.9, y, .44), (.9, y, .44)], .018, farbe, seg=4)
    if lehne:
        for y, z in ((-.24, .54), (-.262, .63), (-.285, .72), (-.307, .81)):
            rohr(m, [(-.9, y, z), (.9, y, z)], .018, farbe, seg=4)
    for x in (-.62, .62):
        klotz(m, x - .02, x + .02, -.20, .20, .395, .425, STAHL, boden=True)
        rohr(m, [(x, 0, TIEF), (x, 0, .40)], .035, STAHL)
        if lehne:
            rohr(m, [(x, -.20, .41), (x, -.24, .50), (x, -.33, .85)], .02, STAHL, seg=4)
    return m


def steinbank():
    m = Netz()
    abgefast(m, .8, .24, TIEF, .45, STEIN)
    return m


def steinsitz():
    """Einzelsitz mit Lehne, wie er zwischen den Pfeilern der Schranne am Moritzplatz steht"""
    m = Netz()
    abgefast(m, .29, .24, TIEF, .45, STEIN)
    klotz(m, -.29, .29, -.24, -.12, .45, .86, STEIN)
    return m


# ------------------------------------------------------------------------------------------------ Was sonst noch herumsteht

def papierkorb():
    m = Netz()
    drehkoerper(m, 0, 0, [(.05, TIEF), (.05, .30)], 8, DUNKEL)
    drehkoerper(m, 0, 0, [(0, .28), (.20, .30), (.20, .86), (.215, .87), (.215, .91), (.17, .91), (.17, .80), (0, .80)], 14, DUNKEL,
                cols=[DUNKEL, '#565C60', '#6B7276', '#6B7276', '#6B7276', '#1D1F21', '#1D1F21'])
    return m


def poller():
    m = Netz()
    drehkoerper(m, 0, 0, [(.065, TIEF), (.065, .70), (.078, .71), (.078, .75), (.065, .76), (.065, .86), (.05, .92), (0, .94)], 10, DUNKEL,
                cols=[DUNKEL, DUNKEL, '#D9D6CC', DUNKEL, DUNKEL, DUNKEL, DUNKEL])
    return m


def steinblock():
    m = Netz()
    abgefast(m, .27, .27, TIEF, .48, STEIN)
    return m


def buegel():
    """Radbügel: dünnes Rohr, einen Meter breit"""
    m = Netz()
    rohr(m, [(0, -.5, TIEF), (0, -.5, .78), (0, -.46, .82), (0, .46, .82), (0, .5, .78), (0, .5, TIEF)], .022, STAHL, seg=5, deckel=False)
    return m


def klemme():
    """Vorderradhalter an der Wand oder am Boden"""
    m = Netz()
    for x in (-.045, .045):
        rohr(m, [(x, .30, TIEF), (x, .30, .22), (x, .42, .36), (x, .60, .36), (x, .72, .22), (x, .72, TIEF)], .012, STAHL, seg=4, deckel=False)
    return m


def fahrrad(rahmen, korb=False):
    m, r = Netz(), .335
    hinten, vorn, tret, sattel, kopf = (-.53, r), (.54, r), (-.07, .28), (-.21, .76), (.37, .84)
    for y, z in (hinten, vorn):
        kreis = [(0, y + r * math.cos(w), z + r * math.sin(w)) for w in (2 * math.pi * k / 18 for k in range(18))]
        rohr(m, kreis, .019, GUMMI, seg=5, zu=True)
        for k in range(5):
            w = math.pi * (k + .3) / 5
            c, s = (r - .02) * math.cos(w), (r - .02) * math.sin(w)
            rohr(m, [(0, y - c, z - s), (0, y + c, z + s)], .004, STAHL, seg=3, deckel=False)
        rohr(m, [(-.05, y, z), (.05, y, z)], .022, STAHL, seg=6)
    for a, b, d in ((sattel, kopf, .016), (tret, sattel, .016), (tret, (.41, .68), .02), ((.41, .66), (.36, .88), .02)):
        rohr(m, [(0, *a), (0, *b)], d, rahmen, seg=5)
    for x in (-.05, .05):
        rohr(m, [(x * .5, *tret), (x, *hinten)], .010, rahmen, seg=4)
        rohr(m, [(x * .3, *sattel), (x, *hinten)], .009, rahmen, seg=4)
        rohr(m, [(x, .42, .66), (x, *vorn)], .012, rahmen, seg=4)
    rohr(m, [(0, -.21, .76), (0, -.245, .91)], .013, STAHL, seg=5)
    kasten(m, (0, -.27, .93), (.07, .12, .025), GUMMI, kipp=4)
    rohr(m, [(0, .36, .86), (0, .33, 1.0)], .014, STAHL, seg=5)
    rohr(m, [(-.29, .17, 1.0), (-.20, .31, 1.02), (0, .33, 1.0), (.20, .31, 1.02), (.29, .17, 1.0)], .012, STAHL, seg=4)
    for x in (-1, 1):
        rohr(m, [(x * .27, .21, 1.005), (x * .30, .13, .995)], .018, GUMMI, seg=5)
        rohr(m, [(x * .06, -.07, .28), (x * .07, -.07 + x * .11, .28 - x * .12)], .009, STAHL, seg=4)
        kasten(m, (x * .115, -.07 + x * .11, .28 - x * .12), (.045, .035, .010), GUMMI)
    rohr(m, [(.045, -.07, .28), (.055, -.07, .28)], .085, STAHL, seg=10)
    for y, z, w0, w1 in ((*hinten, 20, 175), (*vorn, 15, 150)):  # Schutzbleche
        q = r + .035
        rohr(m, [(0, y + q * math.cos(math.radians(w)), z + q * math.sin(math.radians(w))) for w in range(w0, w1 + 1, 26)], .022, rahmen, seg=4)
    if korb:
        klotz(m, -.17, .17, .44, .70, .84, 1.06, '#A5814F', boden=True)
        klotz(m, -.15, .15, .46, .68, 1.055, 1.062, '#5B4227')
    else:  # Gepäckträger
        for x in (-.06, .06):
            rohr(m, [(x, -.36, .74), (x, -.80, .74), (x * .8, *hinten)], .008, STAHL, seg=4, deckel=False)
    return m


def briefkasten():
    m, gelb = Netz(), '#F6C417'
    klotz(m, -.05, .05, -.10, 0, TIEF, .75, '#8A8D8C')
    klotz(m, -.20, .20, -.17, .15, .72, 1.28, gelb, boden=True)
    for x in (-.20, .20):  # die Kappe fällt nach vorn ab
        m.flaeche([(x, -.17, 1.28), (x, .15, 1.28), (x, -.10, 1.38), (x, -.17, 1.38)][::(1 if x > 0 else -1)], gelb)
    m.flaeche([(.20, .15, 1.28), (-.20, .15, 1.28), (-.20, -.10, 1.38), (.20, -.10, 1.38)], gelb)
    m.flaeche([(.20, -.10, 1.38), (-.20, -.10, 1.38), (-.20, -.17, 1.38), (.20, -.17, 1.38)], gelb)
    m.flaeche([(-.20, -.17, 1.28), (.20, -.17, 1.28), (.20, -.17, 1.38), (-.20, -.17, 1.38)], gelb)
    klotz(m, -.15, .15, .15, .16, 1.19, 1.225, '#2A2723')  # Schlitz
    klotz(m, -.11, .11, .15, .158, .86, 1.08, '#F4F1E6')   # Leerungszeiten
    for z in (.90, .94, .98, 1.02):
        klotz(m, -.085, .085, .158, .16, z, z + .014, '#4B4A45')
    return m


def schaltkasten():
    m, grau = Netz(), '#A3AAA3'
    klotz(m, -.56, .56, -.17, .17, TIEF, .14, '#8B8E89')
    klotz(m, -.55, .55, -.16, .16, .14, 1.18, grau)
    klotz(m, -.58, .58, -.19, .19, 1.18, 1.23, '#8F968F', boden=True)
    for x in (-.27, .27):
        klotz(m, x - .245, x + .245, .16, .172, .20, 1.12, '#ADB4AD')
        klotz(m, x + .16, x + .19, .172, .19, .62, .74, DUNKEL)
    return m


def wartehaus():
    """Wartehäuschen aus Stahl, vier Meter lang. Die Scheiben sind durchsichtig und darum nicht zu sehen, nur ihre Rahmen."""
    m, dach = Netz(), '#5A6266'
    for x in (-1.92, 0, 1.92):
        klotz(m, x - .035, x + .035, -.68, -.61, TIEF, 2.42, STAHL)
    for x in (-1.92, 1.92):
        klotz(m, x - .035, x + .035, .45, .52, TIEF, 2.42, STAHL)
        for z in (.12, 2.30):
            klotz(m, x - .02, x + .02, -.61, .45, z, z + .04, STAHL, boden=True)
    for z in (.12, 1.02, 2.30):
        klotz(m, -1.885, 1.885, -.66, -.63, z, z + .04, STAHL, boden=True)
    klotz(m, -2.08, 2.08, -.80, .78, 2.42, 2.53, dach, boden=True)
    klotz(m, -1.98, 1.98, -.70, .68, 2.53, 2.57, '#6E777B')
    for z in (.40,):  # Sitzbank
        klotz(m, -1.45, .55, -.50, -.12, z, z + .05, '#9B7350', boden=True)
        for x in (-1.2, .3):
            klotz(m, x - .025, x + .025, -.46, -.16, TIEF, z, STAHL)
    klotz(m, 1.86, 1.98, -.55, .40, .30, 2.05, DUNKEL, boden=True)  # Vitrine mit Plakat
    for x, vz in ((1.855, -1), (1.985, 1)):
        P = [(x, -.47, .42), (x, .32, .42), (x, .32, 1.95), (x, -.47, 1.95)][::vz]
        m.flaeche(P, '#E9DFC6')
        q = x + vz * .004
        m.flaeche([(q, -.47, .42), (q, .32, .42), (q, .32, .98), (q, -.47, .98)][::vz], '#C2503C')
        m.flaeche([(q, -.36, 1.52), (q, .20, 1.52), (q, .20, 1.66), (q, -.36, 1.66)][::vz], '#2F4C5C')
        m.flaeche([(q, -.36, 1.38), (q, .02, 1.38), (q, .02, 1.45), (q, -.36, 1.45)][::vz], '#2F4C5C')
    return m


# ------------------------------------------------------------------------------------------------ Ampeln

SCHWARZ, GELB = '#26292B', '#F0B414'


def signal(m, x, oben, glas, anzahl, tafel=False):
    """Gehäuse vor einem Mast, vorn schließt es bei y = 0,22 ab. oben = Höhe des obersten Glases, glas = dessen Radius. Die
    Gläser selbst zeichnet ampel.gdshader, ihre Stellen stehen in signal_lamps.gd. tafel = schwarze Fläche mit weißem Rand"""
    abstand, rand = glas * 2 + .03, glas + .035
    unten = oben - abstand * (anzahl - 1)
    klotz(m, x - rand, x + rand, .06, .22, unten - rand, oben + rand, SCHWARZ, boden=True)
    if tafel:
        for d, y, farbe in ((.20, .085, '#ECEAE2'), (.165, .097, SCHWARZ)):
            klotz(m, x - rand - d, x + rand + d, .075, y, unten - rand - d, oben + rand + d, farbe, boden=True)
    for k in range(anzahl):  # Blenden gegen die Sonne
        z, r, tief = oben - k * abstand, glas + .012, glas * 1.05
        for i in range(8):
            a, b = (math.radians(-10 + 200 * (i + j) / 8) for j in (0, 1))
            P = [(x + r * math.cos(w), y, z + r * math.sin(w)) for w, y in ((a, .22), (b, .22), (b, .22 + tief), (a, .22 + tief))]
            m.flaeche(P[::-1], SCHWARZ)
            m.flaeche(P, SCHWARZ)


def ampelmast(*weit):
    """Drei Lichter neben der Fahrbahn und auf einem Ausleger noch einmal darüber, so weit vom Mast weg wie genannt"""
    m, hoch = Netz(), 5.75 if weit else 3.42
    dick = .06 + .025 * len(weit)
    drehkoerper(m, 0, 0, [(dick + .03, TIEF), (dick + .03, .16), (dick, .20), (dick, 1.1), (dick * .85, hoch), (0, hoch + .03)], 10, STAHL, cols=[DUNKEL, DUNKEL, STAHL, STAHL, STAHL])
    signal(m, 0, 3.10, .15, 3)
    for z in (2.35, 3.20):
        klotz(m, -.03, .03, 0, .07, z, z + .05, DUNKEL, boden=True)
    if weit:
        rohr(m, [(0, 0, 5.30), (.35, 0, 5.52), (1.2, 0, 5.62), (weit[-1] + .15, 0, 5.72)], [.06, .06, .055, .04], STAHL, seg=8)
    for x in weit:
        signal(m, x, 5.98, .15, 3, True)
    return m


def fussgaengerampel():
    m = Netz()
    drehkoerper(m, 0, 0, [(.08, TIEF), (.08, .14), (.05, .17), (.05, 2.86), (0, 2.88)], 10, STAHL, cols=[DUNKEL, DUNKEL, STAHL, STAHL])
    signal(m, 0, 2.70, .11, 2)
    klotz(m, -.05, .05, -.11, -.03, .98, 1.17, GELB, boden=True)  # der Taster zeigt zum Gehweg
    klotz(m, -.028, .028, -.118, -.11, 1.02, 1.09, '#B8231B')
    return m


# ------------------------------------------------------------------------------------------------ Litfaßsäule

def litfass():
    m, r = Netz(), .62
    drehkoerper(m, 0, 0, [(.70, TIEF), (.70, .22), (.64, .30)], 24, '#8E9089')
    drehkoerper(m, 0, 0, [(r, .28), (r, 2.72)], 48, '#D8D2C2')
    drehkoerper(m, 0, 0, [(.64, 2.70), (.76, 2.80), (.76, 2.92), (.66, 2.98), (.50, 3.16), (.24, 3.30), (.06, 3.35), (.05, 3.46), (.08, 3.52), (0, 3.60)], 24, '#4F6660',
                cols=['#5B746D', '#6A857D', '#5B746D', '#4F6660', '#4F6660', '#4F6660', '#4F6660', '#C9A24A', '#C9A24A'])

    def feld(w0, w1, z0, z1, lage, farbe, rand=None):
        """Rechteck auf dem Zylinder, w in Grad. rand(u) schneidet es oben und unten zu, u von -1 bis 1"""
        q, n = r + .004 * lage, max(1, round((w1 - w0) / (7.5 if rand is None else 2.5)))
        for k in range(n):
            a, b = (w0 + (w1 - w0) * t / n for t in (k, k + 1))
            ha, hb = (1, 1) if rand is None else (rand(2 * t / n - 1) for t in (k, k + 1))
            z = (z0 + z1) / 2
            h = (z1 - z0) / 2
            P = [(a, z - h * ha), (b, z - h * hb), (b, z + h * hb), (a, z + h * ha)]
            P = [(q * math.cos(math.radians(w)), q * math.sin(math.radians(w)), zz) for w, zz in P]
            m.flaeche(P[1:] if ha == 0 else [P[0], P[1], P[3]] if hb == 0 else P, farbe)

    def rund(u):
        return math.sqrt(max(0, 1 - u * u))

    # Erfundene Plakate: [Grund, Schrift, Bild]
    TINTE = '#2B2A33'
    plakate = [('#C8452F', '#F2E3C0', 'sonne'), ('#E8DFC8', TINTE, 'zeilen'), ('#2E6472', '#F0D9A0', 'welle'), ('#E3A62F', TINTE, 'sonne'), ('#F0ECE0', '#A83A3A', 'berg'),
               ('#3B3F5C', '#E9C46A', 'mond'), ('#6E8F5B', '#F4EFDD', 'berg'), ('#E8DFC8', '#2E6472', 'welle'), ('#8A3E57', '#F2E3C0', 'zeilen'), ('#EFC9A2', TINTE, 'mond'),
               ('#4C7FA0', '#F4EFDD', 'sonne'), ('#D9D3C3', '#C8452F', 'zeilen')]
    for i, (grund, schrift, bild) in enumerate(plakate):
        w0, z0 = i % 6 * 60 + (i // 6) * 24, .36 + (i // 6) * 1.20
        a, b, z1 = w0 + 2, w0 + 57, z0 + 1.13
        feld(a, b, z0, z1, 1, grund)
        for k, (l, h) in enumerate(((.82, .10), (.55, .05), (.68, .05))):  # Schrift, als Balken
            feld(a + 4, a + 4 + (b - a - 8) * l, z0 + .08 + k * .11, z0 + .08 + k * .11 + h, 2, schrift)
        if bild in ('sonne', 'mond'):
            feld(a + 11, b - 11, z0 + .48, z1 - .07, 2, schrift, rund)
            if bild == 'mond':
                feld(a + 19, b - 5, z0 + .52, z1 - .05, 3, grund, rund)
        elif bild == 'berg':
            feld(a + 6, b - 6, z0 + .10 + .45, z1 - .12, 2, schrift, lambda u: 1 - abs(u))
        elif bild == 'welle':
            for k in range(3):
                feld(a + 4 + 5 * k, b - 14 + 5 * k, z0 + .52 + k * .18, z0 + .62 + k * .18, 2, schrift)
        else:
            for k in range(4):
                feld(a + 6, b - 6 - 7 * (k % 2), z0 + .50 + k * .14, z0 + .56 + k * .14, 2, schrift)
    return m


MODELLE = {
    'Bank': lambda: bank('#B07E4E'), 'Bank_gruen': lambda: bank('#4B7A56'), 'Bank_braun': lambda: bank('#7C5136'), 'Bank_orange': lambda: bank('#E87A2C'),
    'Parkbank': lambda: parkbank('#7D6A57'), 'Hocker': lambda: hocker('#B07E4E'),
    'Drahtbank': lambda: drahtbank('#8E969B'), 'Drahtbank_weiss': lambda: drahtbank('#E8E8E2'), 'Drahthocker': lambda: drahtbank('#8E969B', False),
    'Steinbank': steinbank, 'Steinsitz': steinsitz, 'Steinblock': steinblock, 'Papierkorb': papierkorb, 'Poller': poller,
    'Buegel': buegel, 'Klemme': klemme, 'Rad_rot': lambda: fahrrad('#B23A32'), 'Rad_blau': lambda: fahrrad('#2F5D86'), 'Rad_schwarz': lambda: fahrrad('#33363A', True),
    'Rad_mint': lambda: fahrrad('#8FBFA8', True), 'Briefkasten': briefkasten, 'Schaltkasten': schaltkasten, 'Wartehaus': wartehaus, 'Litfasssaeule': litfass,
    'Ampelmast': ampelmast, 'Ampelausleger': lambda: ampelmast(3.6), 'Ampelausleger_lang': lambda: ampelmast(3.6, 7.0), 'Fussgaengerampel': fussgaengerampel,
}

if __name__ == '__main__':
    netze = {name: {'Stein': baue()} for name, baue in MODELLE.items()}
    schreibe_glb(f'{sys.argv[1]}/moebel.glb', netze, raster=1000)
    print(', '.join(f'{name} {len(n["Stein"].i) // 3}' for name, n in netze.items()))
