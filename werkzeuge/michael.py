"""Die Michaelsgruppe über dem Portal des Zeughauses, Bronze von Hans Reichle 1607, nach Fotos.
blender --background --factory-startup --python werkzeuge/michael.py -- assets/wahrzeichen

Alle Orte zählen in Metern an der Schauseite: nach Norden ab der Mitte, vor die weiße Wand, Höhe über dem Rathausplatz.
Sie kommen aus zwei Fotos, die einmal von weitem und einmal von nahem aufgenommen sind. Die Begleiter sind am Bau Putten,
hier erwachsene Engel im Gewand mit denselben Haltungen."""
import math
import os
import sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Matrix
import brunnen
import geo
import statuen as S
from statuen import L, R, dreh, einheit, kugel, schlauch, tuch, flaeche, platte, blatt

A = np.array
FUSS = 6.8  # tiefer als alles an der Gruppe (Gehänge 7,1), sonst zieht city.gd ihre untersten Punkte auf das Gelände
MITTE, NORD = (-58.392, -300.115), (.0223, .99975)  # Schauseite wie in zeughaus.py
brunnen.BRONZE = A([(.100, .138, .122), (.270, .375, .333), (.540, .710, .635)])  # dunkler und grüner als die Brunnen


class Platz:
    """Figur an der Schauseite: Ort der Hüfte und Maßstab. Aufgerufen rechnet er einen Ort am Bau in die Figur um."""

    def __init__(s, a, n, z, mass):
        s.o, s.s = A((a, -n, z)) - A((0, .05, .917)) * mass, mass

    def __call__(s, a, n, z):
        return (A((a, -n, z)) - s.o) / s.s

    def raus(s, teile):
        return [(v * s.s + s.o, f) for v, f in teile]


def bau(*punkte):
    """Punkte (nach Norden, vor die Wand, Höhe) für Teile, die frei an der Wand hängen"""
    return A(punkte, float) * (1, -1, 1)


def weich(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lage(f, becken, brust, kopf):
    """Rumpf aus Richtungen stellen statt aus Winkeln, für Liegende: je Teil Scheitelrichtung und Blickrichtung"""
    def m(auf, vorn):
        auf = einheit(auf)
        links = einheit(np.cross(auf, vorn))
        return Matrix(np.stack([links, np.cross(auf, links), auf], 1).tolist()).to_quaternion()
    b, r, k = (m(*q) for q in (becken, brust, kopf))
    f.wurzel = np.zeros(3)
    for n, q in (('pelvis', b), ('spine_01', b.slerp(r, .35)), ('spine_02', b.slerp(r, .7)), ('spine_03', r), ('neck_01', r.slerp(k, .5)), ('Head', k)):
        f.dr[n] = A(q.to_matrix())
    return f


def am_rock(f, p, folgt=(1., 1.), mitte=0.):
    """Punkt der Ruhepose auf einem Rock in der fertigen Haltung: oben hängt er am Becken, nach unten an den Beinen, so weit er
    ihnen folgt (links, rechts). Was dann noch im Bein steckt, schiebt aussen() heraus."""
    p = np.asarray(p, float)
    x, z = p[..., :1], p[..., 2:]
    bein = {}
    for q in 'lr':
        w = weich(z, .60, .46)
        bein[q] = f.ort('thigh_' + q, p) * (1 - w) + f.ort('calf_' + q, p) * w
    links, tief = weich(x, -.07 - mitte, .07 - mitte), weich(z, .97, .74)
    m = f.matrix('pelvis')
    haengt = f.ort('pelvis', (0, .02, .98)) + (p - (0, .02, .98)) @ dreh(0, 0, math.degrees(math.atan2(m[1, 0], m[0, 0]))).T
    haengt = f.ort('pelvis', p) * (1 - tief) + haengt * tief
    return haengt + ((bein['l'] - haengt) * links * folgt[0] + (bein['r'] - haengt) * (1 - links) * folgt[1]) * tief


def gefaltet(g, tiefe, seed=1, rund=True):
    """Falten aus je einer Reihe Punkte für Rücken und Tal, jede etwas anders tief. tiefe gilt von oben nach unten."""
    g = A(g, float)
    nu, nw = g.shape[:2]
    h = np.where(np.arange(nu) % 2, -.8, 1.) * np.random.default_rng(seed).uniform(.5, 1.45, nu)
    return g + S.gitternormalen(g, rund) * (S.verteilt(tiefe, nw)[None] * h[:, None])[..., None]


def rock(f, saum, weit, anzahl=13, nw=4, tiefe=.020, guertel=.99, dick=.012, abstand=.014, folgt=(1., 1.), mitte=0.):
    """Rock vom Gürtel bis zur Höhe saum in der Ruhepose, weit ist der Halbmesser am Saum (quer, tief)"""
    g = []
    for w in np.linspace(0, 360, 2 * anzahl, endpoint=False):
        p, d = S.umfang(f, guertel, w, .012)
        ziel = A((weit[0] * d[0], .015 + weit[1] * d[1], saum))
        g.append([p + (ziel - p) * A((t ** .8, t ** .8, t)) for t in np.linspace(0, 1, nw)])
    g = gefaltet(f.aussen(am_rock(f, g, folgt, mitte), abstand), (.2 * tiefe, tiefe, 1.4 * tiefe), anzahl)
    f.einzeln.append(tuch(f.aussen(g, abstand * .6), dick, True))


def aermel(f, seite, bis=.33, weit=.012, faellt=0.):
    """Kurzer Ärmel, der am Saum absteht und nach unten hängt"""
    q = '_l' if seite == L else '_r'
    w = np.linspace(0, 2 * math.pi, 14, endpoint=False)
    g = A([[(seite * x, .066 + r * math.cos(k), 1.443 + r * math.sin(k)) for x, r in zip(np.linspace(.20, bis, 4), np.linspace(.074, .068 + weit, 4))] for k in w])
    g = f.aussen(f.ort('upperarm' + q, g), .010)
    t = np.linspace(0, 1, 4)[None, :, None]
    unten = np.clip(-(g - g.mean(0))[..., 2:] / .07, 0, 1)
    f.einzeln.append(tuch(gefaltet(g - A((0, 0, faellt)) * t * unten, (.003, .012, .014)), .012, True))


def schwinge(arm, spitzen, dick, lagen=((1., 18), (.62, 12), (.34, 9)), vorn=(0, -1, .1)):
    """Vogelschwinge: arm ist die Oberkante von der Schulter bis zum Handgelenk, spitzen die Linie der Federspitzen vom Leib bis
    zur Flügelspitze, beides vom Foto abgenommen. Die äußeren Schwungfedern beginnen alle am Handgelenk."""
    k, t = S.kurve(arm, 60), S.kurve(spitzen, 60)
    lang, q = np.linalg.norm(np.diff(t, axis=0), axis=1).sum(), einheit(vorn)
    teile = [schlauch(arm, [dick * 4, dick * 4, dick * 3, dick], 7, 5, .6, vorn)]
    for reihe, (anteil, n) in enumerate(lagen):
        for i in range(n):
            u = (i + .5) / n
            a, b = k[int(min(u * 1.35, 1) * 59)], t[int(u * 59)]
            teile.append(blatt(a + q * dick * (1.2 * reihe - .5), b - a, q, np.linalg.norm(b - a) * anteil, lang / n * 1.45, dick))
    return teile


def bahn(schnitte, nu, nw, tiefe, dick=.02, seed=1):
    """Freies Tuch durch mehrere Querschnitte, die Falten laufen der Länge nach"""
    return tuch(gefaltet(flaeche(schnitte, nu, nw), tiefe, seed, False), dick)


def lockenkopf(f, dichte, r, seed, lang=1., ansatz=30, nacken=-36):
    """Büschel statt einzelner Locken, sie bleiben beim Vereinfachen erhalten"""
    z = np.random.default_rng(seed)
    f.an('Head', kugel((0, .006, 1.740), (.098, .120, .108), None, 3))
    for i in range(dichte):
        hoch, seite = math.degrees(math.asin(1 - 1.62 * (i + .5) / dichte)), (i * 137.508) % 360 - 180
        if hoch < np.interp(abs(seite), [0, 45, 68, 88, 105, 180], [ansatz, ansatz - 3, 12, -2, -14, nacken]):
            continue
        p, n = S.kopfhaut(f, hoch, seite, .010)
        m = S.rahmen(n + z.normal(0, .45, 3), (.3, .5, .8))
        f.an('Head', kugel(p + n * r * .3 * lang, A((lang, 1, 1)) * r * z.uniform(.8, 1.2, 3), m, 0), f.einzeln)


def halbstiefel(f, seite, hoch=.37):
    """Sandale mit verziertem Schaft: Wulst mit Laschen unter dem Knie, Riemen über dem Rist"""
    q, x = ('_l' if seite == L else '_r'), .089 * seite
    ring = [S.umfang(f, hoch, w, .010, (x, .030), .115)[0] for w in np.linspace(0, 360, 14, endpoint=False)]
    f.an('calf' + q, S.ringwulst(A(ring), .012, 1.6, 6))
    for w in range(0, 360, 60):
        p, d = S.umfang(f, hoch - .01, w, .014, (x, .030), .115)
        f.an('calf' + q, platte(p, d * .4 + (0, 0, -1), d + (0, 0, .2), .062, .060, .008, .4), f.einzeln)
    for a, b in (((.050, -.070, .070), (.130, -.015, .058)), ((.130, -.080, .050), (.050, -.015, .075)), ((.046, -.125, .036), (.134, -.110, .030))):
        a, b = (A(k) * (seite, 1, 1) for k in (a, b))
        m = (a + b) / 2
        f.an('foot' + q, schlauch([a, f.k.strahl(m + (0, -.02, .2), m)[0] + (0, 0, .004), b], [.009, .010, .009], 9, 6, 1.4))
    f.an('foot' + q, kugel((.089 * seite, -.030, .013), (.048, .130, .014)))


# ---------------------------------------------------------------- Michael
def michael():
    """Der Erzengel holt mit dem Flammenschwert aus, das Standbein auf dem Teufel, das andere Knie angehoben"""
    p = Platz(-.06, .62, 9.43, 1.64)
    f = S.Figur(brunnen.koerper(), upperarm=(1.14, 1.04), lowerarm=(1.10, 1.04), thigh=(1.10, 1), calf=(1.12, 1), spine_03=(1.10, 1), spine_02=(1.04, 1), Head=(1.08, 1.06))
    f.rumpf((8, -3, 4), (17, 5, 6), (38, 10, 42))
    f.schulter(R, 34, 26).schulter(L, -6, 2)
    f.arm(R, p(-.46, 1.56, 10.93), (-1, .10, -.10))
    f.hand(R, (.35, -.25, .90), (.75, .55, -.10), (4, 30, 42, 20), 16, 8)
    f.arm(L, p(.46, .68, 9.54), (-.35, 1, -.2))
    f.hand(L, (1, -.22, -.10), (.05, -.45, -1), (-4, 6, 12, 18), -16, 13)
    f.bein(L, p(.02, .58, 8.29), (.10, -1, 0)).bein(R, p(-.54, .86, 8.87), (-.20, -1, .25))
    f.fuss(L, (.10, -1, -.18), (0, .1, -1)).fuss(R, (-.72, .30, -.72), (.1, .9, -.4))
    S.muskeln(f, 1.5)
    S.zehen(f)
    S.gesicht(f, True)
    f.an('Head', kugel((0, .006, 1.742), (.104, .126, .112), None, 3))
    S.locken(f, 110, .036, 30, -36, seed=4, lang=1.15)
    halbstiefel(f, L)
    halbstiefel(f, R)
    # Muskelpanzer: Unterkante mit Scheiben, Riemen mit Schnalle über die Brust
    kante = lambda w: 1.040 - .060 * max(math.cos(math.radians(w)), 0) ** 2
    S.guertel(f, 'pelvis', kante, .011, .010)
    for w in range(-150, 180, 24):
        q, d = S.umfang(f, kante(w) - .012, w, .026)
        f.an('pelvis', kugel(q, (.027, .027, .030), None, 0), f.einzeln)
    f.an('spine_02', schlauch([S.umfang(f, z, w, .010)[0] for z, w in ((1.225, -88), (1.262, -62), (1.305, -38), (1.345, -14), (1.385, 6))], [.017] * 5, 14, 6, .5, (0, 0, 1)))
    f.an('spine_02', kugel(S.umfang(f, 1.285, -50, .020)[0], (.024, .016, .024), None, 1))
    f.leib()

    # Rock aus Laschen, das Hemd darunter schaut am Saum hervor
    folgt, mitte = (.30, .70), .13
    rock(f, .665, (.262, .235), 18, 5, .013, dick=.010, folgt=folgt, mitte=mitte)
    aermel(f, R, .30, .040, .12)
    aermel(f, L)
    for i in range(13):
        w = -112 + i * 224 / 12
        g = []
        for u in (-.5, 0, .5):
            q, d = S.umfang(f, .985, w + u * 14.5, .020)
            ziel = A((.262 * math.sin(math.radians(w + u * 16)), .015 - .245 * math.cos(math.radians(w + u * 16)), .700))
            g.append([q + (ziel - q) * A((t ** .8, t ** .8, t)) + d * (.016 + .008 * (u == 0)) for t in (0, .5, 1)])
        f.einzeln.append(tuch(f.aussen(am_rock(f, g, folgt, mitte), .034), .012))
    # Halstuch mit Knoten, Ärmel
    o = lambda *q: f.ort('spine_03', A(q, float))
    hals = flaeche([[o(-.185, .010, 1.535), o(-.085, -.020, 1.535), o(.010, -.060, 1.515), o(.110, -.025, 1.535), o(.205, .020, 1.540)],
                    [o(-.225, -.020, 1.500), o(-.100, -.095, 1.480), o(.020, -.120, 1.440), o(.130, -.090, 1.480), o(.245, -.020, 1.505)],
                    [o(-.220, -.055, 1.445), o(-.085, -.135, 1.430), o(.035, -.155, 1.370), o(.140, -.125, 1.420), o(.255, -.050, 1.450)]], 15, 7)
    hals = f.aussen(hals, .016)
    f.einzeln.append(tuch(hals + S.gitternormalen(hals) * (A((0, 1, -.2, .9, -.1, 1, 0))[None, :, None] * .020), .013))
    f.zier.append(kugel(o(.035, -.165, 1.395), (.040, .030, .034)))
    for x, z in ((-.015, 1.31), (.075, 1.325)):  # Enden des Knotens
        f.einzeln.append(schlauch([o(.035, -.170, 1.390), o((x + .035) / 2, -.185, (z + 1.40) / 2), o(x, -.165, z)], [.014, .022, .026], 6, 6, .5, (1, 0, 0)))
    return p.raus(f.guss(2900)) + umhang() + fluegel_michael() + flammenschwert()


def umhang():
    """Der Umhang weht hinter der Schulter hervor und kommt an der Hüfte wieder zum Leib, ein Ende fällt zwischen den Beinen herab"""
    weht = [bau((-.48, .42, 10.56), (-.42, .60, 10.42), (-.34, .48, 10.24)), bau((-.76, .42, 10.40), (-.66, .66, 10.26), (-.50, .40, 10.12)),
            bau((-.98, .46, 10.06), (-.84, .72, 10.02), (-.60, .38, 10.02)), bau((-.94, .54, 9.78), (-.82, .78, 9.84), (-.60, .40, 9.95)),
            bau((-.66, .58, 9.62), (-.60, .82, 9.72), (-.50, .46, 9.90)), bau((-.26, .60, 9.66), (-.28, .78, 9.78), (-.30, .56, 9.93))]
    faellt = [bau((-.40, .60, 9.44), (-.12, .86, 9.46), (.14, .70, 9.44)), bau((-.41, .56, 9.24), (-.15, .74, 9.26), (.10, .58, 9.24)), bau((-.45, .58, 9.00), (-.18, .66, 9.00), (.08, .50, 9.00)), bau((-.47, .62, 8.70), (-.22, .72, 8.68), (.04, .52, 8.68)),
              bau((-.42, .66, 8.42), (-.20, .74, 8.38), (.04, .56, 8.40)), bau((-.22, .70, 8.18), (-.10, .74, 8.14), (.06, .64, 8.18))]
    return [bahn(weht, 11, 11, (.02, .05, .06, .04), .016, 3), bahn(faellt, 15, 8, (.02, .05, .07, .07, .04), .020, 5)]


def fluegel_michael():
    rechts = schwinge(bau((-.14, .46, 10.50), (-.42, .50, 10.84), (-.70, .64, 11.10), (-.95, .80, 11.32)),
                      bau((-.38, .46, 10.05), (-.66, .52, 10.17), (-.90, .60, 10.42), (-1.06, .70, 10.74), (-1.18, .84, 11.10), (-1.32, .98, 11.45), (-1.42, 1.10, 11.76)), .016)
    links = schwinge(bau((.14, .46, 10.55), (.42, .44, 10.78), (.74, .47, 10.91), (1.04, .52, 11.01)),
                     bau((.36, .40, 10.02), (.56, .36, 10.14), (.82, .38, 10.30), (1.08, .44, 10.52), (1.28, .50, 10.80), (1.44, .56, 11.05), (1.56, .60, 11.26)), .016)
    return rechts + links


def flammenschwert():
    """Gewellte Klinge, schräg nach vorn über den Kopf gehalten"""
    griff, spitze = bau((-.385, 1.44, 10.80))[0], bau((.13, 2.61, 12.27))[0]
    d = einheit(spitze - griff)
    q = einheit(np.cross(d, (0, -1, 0)))
    klinge = [griff + (spitze - griff) * x + q * .020 * math.sin(34 * x) * (1.15 - x) ** .5 for x in np.linspace(.20, 1, 40)]
    parier = griff + d * .37
    return [schlauch(klinge, [.040, .040, .036, .031, .026, .020, .003], 24, 4, .35, q), schlauch([griff - d * .02, griff + d * .16, griff + d * .36], [.024, .020, .024], 5, 6), kugel(griff - d * .03, (.036, .036, .040), None, 1),
            schlauch([parier - q * .12, parier, parier + q * .12], [.013, .016, .013], 5, 5), kugel(parier - q * .13, (.026, .026, .026), None, 0), kugel(parier + q * .13, (.026, .026, .026), None, 0)]


# ---------------------------------------------------------------- Teufel und Kartusche
def fledermausfluegel(wurzel, spitzen, dick=.012):
    """Haut zwischen Fingern, die von der Wurzel ausgehen; am Rand hängt sie zwischen den Fingerspitzen durch"""
    k = len(spitzen)
    g = []
    for u in np.linspace(0, k - 1, 2 * (k - 1) + 1):
        i = min(int(u), k - 2)
        t = u - i
        rand = spitzen[i] * (1 - t) + spitzen[i + 1] * t
        rand = rand + (wurzel - rand) * .22 * math.sin(math.pi * t)
        g.append([wurzel + (rand - wurzel) * x + A((0, -.045, 0)) * math.sin(math.pi * t) * x for x in (.06, .4, .72, 1)])
    return [tuch(g, dick)] + [schlauch([wurzel, (wurzel + s) / 2 + A((0, -.012, .01)), s], [dick * 1.8, dick * 1.3, dick * .4], 3, 5) for s in spitzen]


def teufel():
    """Der Gestürzte liegt rücklings auf der Kartusche, Kopf nach Norden, und hebt abwehrend die Rechte"""
    p = Platz(.01, .50, 8.17, 1.32)
    f = S.Figur(brunnen.koerper(), upperarm=(1.18, 1), lowerarm=(1.12, 1), thigh=(1.14, 1.12), calf=(1.16, 1.14), spine_03=(1.16, 1), spine_02=(1.08, 1), Head=(1.05, 1.05))
    lage(f, ((.90, -.26, -.10), (-.1, -.9, .30)), ((.90, -.40, -.16), (.3, -.9, .10)), ((.78, -.25, -.10), (-.40, -.85, .20)))
    f.wurzel = p(.01, .50, 8.17) - A((0, .05, .917))
    f.schulter(R, 10, 20).schulter(L, 0, 16)
    f.arm(R, p(.37, 1.27, 8.48), (.9, -.2, -.3))
    f.hand(R, (.86, -.42, .28), (.40, .85, .1), (4, 8, 10, 14), -14, 15)
    f.arm(L, p(.48, .84, 7.62), (.6, -1, .3))
    f.hand(L, (-1, -.3, .1), (0, -.2, -1), (22, 26, 30, 34), 8, 6)
    f.bein(L, p(-.67, .36, 8.16), (-.3, -1, -.25)).bein(R, p(-1.07, .26, 8.99), (0, -.6, .8))
    f.fuss(L, (-.55, -.80, .12), (-.2, -.1, -1)).fuss(R, (-.40, -.88, .12), (-.1, -.1, -1))
    S.muskeln(f, 2.4)
    for i in range(4):  # Rippen
        for s in (1, -1):
            f.an('spine_02', schlauch([(s * .040, -.105, 1.300 - .036 * i), (s * .105, -.080, 1.285 - .040 * i), (s * .142, -.020, 1.290 - .042 * i)], [.010, .015, .010], 7, 6), f.fleisch)
    S.zehen(f)
    S.gesicht(f, alt=True)
    lockenkopf(f, 52, .030, 9, 1.9)
    S.bart(f, .09, 5, 24, .016)
    for s in (1, -1):  # Hörner
        f.an('Head', schlauch([(s * .040, -.070, 1.800), (s * .078, -.110, 1.860), (s * .084, -.085, 1.930)], [.024, .017, .003], 5, 5), f.einzeln)
    f.leib()
    rock(f, .76, (.215, .200), 10, 4, .014, 1.0, .012, .016)
    return p.raus(f.guss(1800)) + fluegel_teufel()


def fluegel_teufel():
    return fledermausfluegel(bau((.66, .52, 8.22))[0], bau((.82, .50, 8.83), (.95, .54, 8.79), (1.04, .56, 8.68), (.97, .52, 8.48))) \
        + fledermausfluegel(bau((.64, .50, 8.02))[0], bau((1.04, .40, 8.03), (1.13, .36, 7.88), (1.13, .32, 7.61), (.95, .38, 7.70), (.82, .42, 7.76)))


def kartusche():
    """Tafel zwischen zwei Schnecken am Rand des Gesimses, ein Gehänge aus Früchten reicht darüber hinab"""
    z = np.random.default_rng(6)
    teile = [S.huelle([bau(*[(-.095 + x * q, n, 7.61 + y * q) for x, y in ((-.27, -.22), (.27, -.22), (.27, .16), (.16, .20), (-.16, .20), (-.27, .16))]) for q, n in ((1, .56), (1, .80), (.92, .83))]),
             S.huelle([bau((-.68, n, 7.34), (.56, n, 7.34), (.56, n, 7.45), (-.68, n, 7.45)) for n in (.24, .70)])]
    for a in (-.53, .37):
        teile += [schlauch(bau((a, .36, 7.54), (a, .74, 7.54)), [.115, .115], 2, 11, 1.), schlauch(bau((a, .74, 7.54), (a, .77, 7.54)), [.060, .045], 2, 7, 1.)]
    weg = S.kurve(bau((-.36, .86, 7.79), (-.40, .87, 7.60), (-.35, .89, 7.38), (-.22, .91, 7.26), (-.09, .92, 7.20), (.04, .91, 7.26), (.16, .89, 7.38), (.21, .87, 7.60), (.17, .86, 7.79), (-.09, .86, 7.81), (-.36, .86, 7.79)), 29)
    for i, q in enumerate(weg[:-1]):  # unten Früchte, sonst Laub
        w, dicht = z.uniform(0, 6.28), 5 < i < 17
        d = A((math.cos(w), -.35, math.sin(w)))
        teile.append(kugel(q, A((.046, .040, .046)) * z.uniform(.85, 1.2, 3) * (1.3 if dicht else .85), dreh(*z.uniform(0, 90, 3)), 0))
        teile.append(blatt(q, d + A((0, 0, -.3)), (0, -1, .2), .135 if dicht else .095, .066, .014))
    return teile


# ---------------------------------------------------------------- Begleiter
KLEINER = .009, ((1., 8), (.55, 5))  # Dicke und Federlagen bei den Begleitern


def engel(f, saum, weit, haar, folgt=(1., 1.), dreiecke=900):
    """Gewand, Gesicht und Locken eines Engels"""
    S.frauenkoerper(f)
    S.zehen(f)
    S.gesicht(f, True)
    lockenkopf(f, 34, .040, haar, 1.1)
    S.gewand(f, arm=.36, faltentiefe=.007)
    f.leib(.009)
    rock(f, saum, weit, 13, 5, .024, 1.02, .016, .018, folgt)
    return f.guss(dreiecke)


def fahnentraeger():
    """Sitzt sinnend auf Rüstungsteilen und hält die eingerollte Fahne"""
    p = Platz(-2.09, .58, 8.17, .80)
    f = brunnen.frau(Head=(1.10, 1.10))
    f.rumpf((2, 0, 10), (10, 4, 6), (24, 14, 14), f.wurzel)
    f.schulter(R, 10, 4).schulter(L, 2, 16)
    f.arm(R, p(-2.51, .82, 8.56), (-.2, .3, -1))
    f.hand(R, (-.7, -.3, .6), (-.2, -.8, .4), (40, 44, 48, 52), 24)
    f.arm(L, p(-1.96, .92, 8.40), (.3, -.5, -1))
    f.hand(L, (-.1, .05, 1), (-.2, 1, .1), (34, 44, 50, 54), 16)
    f.bein(R, p(-1.95, .84, 7.64), (.1, -1, .5)).bein(L, p(-1.70, .78, 7.67), (.35, -1, .5))
    f.fuss(R, (-.05, -1, -.5), (0, .4, -1)).fuss(L, (.35, -1, -.6), (0, .5, -1))
    return p.raus(engel(f, .28, (.200, .200), 21)) + fluegel_links() + fahne() + trophaeen()


def fluegel_links():
    return schwinge(bau((-2.21, .46, 8.70), (-2.27, .43, 8.93), (-2.33, .40, 9.10)), bau((-2.15, .43, 8.80), (-2.16, .42, 8.90), (-2.20, .41, 9.01), (-2.26, .40, 9.10), (-2.335, .38, 9.20)), *KLEINER) \
        + schwinge(bau((-1.98, .46, 8.66), (-1.84, .44, 8.77), (-1.75, .42, 8.78)), bau((-1.93, .43, 8.58), (-1.84, .42, 8.60), (-1.75, .40, 8.66), (-1.68, .40, 8.73), (-1.61, .38, 8.83)), *KLEINER)


def fahne():
    fuss, spitze = bau((-2.44, .80, 8.30))[0], bau((-3.11, 1.06, 10.44))[0]
    d = einheit(spitze - fuss)
    stange = lambda z: fuss + d * ((z - fuss[2]) / d[2])
    schnitte = []
    for z, a, unten, vor in ((10.40, -3.105, 10.36, .01), (10.1, -3.13, 10.0, .04), (9.75, -3.14, 9.58, .08), (9.4, -3.14, 9.25, .11), (9.1, -3.05, 8.95, .13), (8.85, -2.94, 8.72, .13), (8.70, -2.79, 8.54, .10), (8.60, -2.65, 8.50, .06)):
        q = stange(z)
        l = A((a, q[1] - vor * .2, unten))
        schnitte.append([q + A((.02, 0, 0)), (q + l) / 2 + A((0, -vor, 0)), l])
    knoten = stange(8.60)
    zipfel = [bau((-2.52, .82, 8.60), (-2.57, .89, 8.57), (-2.63, .84, 8.58)), bau((-2.42, .80, 8.39), (-2.52, .86, 8.40), (-2.63, .92, 8.40), (-2.74, .88, 8.39), (-2.85, .82, 8.36)),
              bau((-2.32, .78, 8.14), (-2.49, .86, 8.24), (-2.65, .92, 8.28), (-2.79, .88, 8.19), (-2.93, .80, 8.10)), bau((-2.25, .76, 7.90), (-2.45, .84, 8.08), (-2.66, .90, 8.19), (-2.77, .86, 8.02), (-2.87, .78, 7.87))]
    schlaufe = [knoten + A((x, y, z)) for x, y, z in ((-.11, -.02, .12), (.01, -.08, .16), (.11, -.05, .145), (.135, 0, .095), (.09, .02, .05), (.03, 0, .02))]
    return [schlauch([fuss, spitze], [.020, .016], 2, 5), schlauch([spitze - d * .05, spitze + d * .03, spitze + d * .10], [.010, .022, .002], 3, 5, .5), bahn(schnitte, 15, 8, (.004, .03, .04, .04, .03), .018, 2),
            bahn(zipfel, 15, 5, (.01, .04, .05, .04), .016, 7), kugel(knoten + A((-.02, -.03, .02)), (.085, .080, .060), None, 1), schlauch(schlaufe, [.03, .040, .040, .036, .032, .03], 9, 5, .8)]


def trophaeen():
    """Brustpanzer, Helm, Rundschild, Morgenstern und Trompete"""
    w = np.linspace(0, 2 * math.pi, 14, endpoint=False)
    m = einheit((-.70, -.72, .22))  # der Schild kehrt die hohle Seite her
    q = S.rahmen(m, (0, 0, 1))
    kreis = lambda r, t: bau((-1.75, .50, 7.94))[0] + m * t + r * (np.cos(w)[:, None] * q[:, 1] + np.sin(w)[:, None] * q[:, 2])
    teile = [S.huelle([kreis(.05, -.08), kreis(.28, -.05), kreis(.32, .02), kreis(.365, .03), kreis(.385, 0), kreis(.30, -.10), kreis(.05, -.15)])]
    panzer = lambda a, r, z=7.73: A([(a + .10 * math.cos(x), -.64 - .9 * r * math.cos(x), z + r * math.sin(x)) for x in w])
    teile += [S.huelle([panzer(a, r) for a, r in ((-2.40, .10), (-2.38, .14), (-2.32, .175), (-2.18, .195), (-2.02, .195), (-1.90, .165), (-1.86, .10))]), S.ringwulst(panzer(-2.29, .190), .020, 1.3, 5),
              kugel(bau((-2.08, .52, 7.96))[0], (.20, .16, .10), None, 1), kugel(bau((-2.46, .66, 7.66))[0], (.115, .14, .130), dreh(0, -20), 1)]
    teile += [schlauch(bau((-2.43, .76, 7.76), (-2.55, .80, 7.76), (-2.67, .75, 7.87)), [.07, .055, .008], 5, 6, .5), schlauch(bau((-2.41, .76, 7.62), (-2.50, .82, 7.58), (-2.56, .78, 7.63)), [.06, .045, .010], 5, 6, .5)]
    fuss, kopf = bau((-1.86, .62, 7.80), (-1.665, .45, 8.51))
    d = einheit(kopf - fuss)
    q = S.rahmen(d, (0, -1, 0))
    teile += [schlauch([fuss, kopf], [.020, .020], 2, 5), schlauch([kopf - d * .09, kopf - d * .03, kopf + d * .06, kopf + d * .14], [.040, .058, .052, .004], 6, 6)]
    for h in (-.045, .025, .080):
        for x in np.arange(5) * 2 * math.pi / 5 + 9 * h:
            r = q[:, 1] * math.cos(x) + q[:, 2] * math.sin(x)
            teile.append(schlauch([kopf + d * h + r * .04, kopf + d * (h + .02) + r * .115], [.024, .002], 2, 3))
    return teile + [schlauch(bau((-2.93, .74, 7.455), (-2.85, .75, 7.44), (-2.73, .77, 7.42), (-2.25, .84, 7.36)), [.105, .050, .024, .016], 7, 9)]


def lanzentraeger():
    """Steht auf einem Sockel, die Linke an der Lanze, den rechten Arm um den Gefährten gelegt"""
    p = Platz(2.13, .66, 8.44, .90)
    f = brunnen.frau(Head=(1.10, 1.10), upperarm=(.92, 1.04))
    f.rumpf((2, 2, 6), (14, -14, 0), (34, -36, -22), f.wurzel)
    f.schulter(L, 20, 6).schulter(R, -4, 14)
    f.arm(L, p(2.61, 1.00, 9.24), (.3, .5, -.6))
    f.hand(L, (.45, -.35, .80), (-.1, -1, -.2), (36, 46, 50, 30), 26, 6)
    f.arm(R, p(1.70, .86, 8.68), (-.6, .5, -.6))
    f.hand(R, (-.8, -.35, -.5), (-.1, .5, -.9), (8, 12, 16, 18), 4, 5)
    f.bein(R, p(2.04, .84, 7.61), (-.05, -1, 0)).bein(L, p(2.30, .55, 7.64), (.3, -1, 0))
    f.fuss(R, (-.05, -1, -.12), (0, .1, -1)).fuss(L, (.5, -1, 0))
    return p.raus(engel(f, .17, (.185, .175), 31, (.9, .9))) + fluegel_gross() + lanze()


def fluegel_gross():
    return schwinge(bau((2.04, .46, 9.02), (1.90, .43, 9.30), (1.82, .40, 9.42)), bau((1.95, .43, 9.02), (1.86, .42, 9.14), (1.80, .40, 9.25), (1.77, .40, 9.36), (1.74, .38, 9.50)), *KLEINER) \
        + schwinge(bau((2.20, .46, 9.10), (2.27, .43, 9.32), (2.33, .40, 9.42)), bau((2.34, .43, 9.12), (2.42, .42, 9.22), (2.45, .40, 9.32), (2.44, .39, 9.42), (2.40, .38, 9.55)), *KLEINER)


def lanze():
    fuss, spitze = bau((2.28, .66, 7.42))[0], bau((3.04, 1.52, 11.76))[0]
    d = einheit(spitze - fuss)
    sockel = [S.huelle([bau((a0, n, 7.34), (a1, n, 7.34), (a1, n, z), (a0 + .02, n, z)) for n in (.30, vorn)]) for a0, a1, z, vorn in ((1.62, 2.36, 7.42, .90), (1.89, 2.33, 7.53, .93))]
    return sockel + [schlauch([fuss, spitze - d * .35], [.030, .028, .020, .016], 4, 6), schlauch([spitze - d * .46, spitze - d * .38, spitze - d * .30], [.020, .040, .030], 3, 6), schlauch([spitze - d * .30, spitze - d * .16, spitze], [.014, .038, .002], 3, 4, .4)]


def gefaehrte():
    """Der Kleinere lehnt sich an und weist mit der Rechten vor dem Leib hinab"""
    p = Platz(1.61, .66, 8.11, .84)
    f = brunnen.frau(Head=(1.12, 1.12))
    f.rumpf((8, -4, 14), (22, -18, 34), (24, -28, 4), f.wurzel)
    f.schulter(R, -8, 18).schulter(L, 6, 0)
    f.arm(R, p(1.665, 1.06, 8.00), (-.4, -.6, -.3))
    f.hand(R, (.15, -.05, -1), (.7, .6, 0), (2, 44, 50, 54), 20)
    f.arm(L, p(2.00, .50, 8.40), (.3, .6, -.6))
    f.hand(L, (1, 0, .1), (0, -1, 0), (10, 12, 14, 16), 4)
    f.bein(L, p(1.84, .84, 7.50), (.1, -1, 0)).bein(R, p(1.36, .46, 7.46), (-.35, -1, 0))
    f.fuss(L, (.3, -1, 0)).fuss(R, (-.5, -1, 0))
    return p.raus(engel(f, .17, (.190, .180), 41, (.95, .95))) + fluegel_klein()


def fluegel_klein():
    return schwinge(bau((1.58, .50, 8.60), (1.42, .46, 8.75), (1.33, .42, 8.79)), bau((1.53, .46, 8.50), (1.42, .44, 8.52), (1.32, .42, 8.60), (1.26, .40, 8.72), (1.21, .38, 8.87)), *KLEINER) \
        + schwinge(bau((1.74, .46, 8.62), (1.77, .45, 8.95), (1.76, .44, 9.15)), bau((1.80, .45, 8.86), (1.83, .44, 9.00), (1.84, .43, 9.14), (1.82, .42, 9.28), (1.78, .42, 9.45)), *KLEINER)


def michaelsgruppe():
    erz = geo.Netz()
    winkel = math.degrees(math.atan2(-NORD[0], NORD[1]))
    for teil in (michael, teufel, kartusche, fahnentraeger, lanzentraeger, gefaehrte):
        teile = teil()
        print(teil.__name__, sum(len(f) for _, f in teile), 'Dreiecke')
        brunnen.bronze(erz, teile, 1., winkel, (*MITTE, -FUSS), 16, .6)
    return {'Michaelsgruppe_figuren': {'Stein': erz}}


if __name__ == '__main__' and '--' in sys.argv:
    print('michaelsgruppe', geo.schreibe_glb(os.path.join(sys.argv[sys.argv.index('--') + 1], 'michaelsgruppe.glb'), michaelsgruppe(), 1000, FUSS), 'Dreiecke')
