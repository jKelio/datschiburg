"""Die drei Prachtbrunnen: Figuren aus Bronze, Pfeiler und Becken nach Fotos und Luftbild.
blender --background --factory-startup --python werkzeuge/brunnen.py -- assets/wahrzeichen"""
import math
import os
import sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import geo
import statuen as S
from statuen import L, R, dreh, einheit, kugel, schlauch, tuch, falten, flaeche, platte, blatt

HIER = os.path.dirname(os.path.abspath(__file__))
_koerper = []
A = np.array


def koerper():
    if not _koerper:
        _koerper.append(S.Koerper(os.path.join(HIER, '..', 'assets', 'figur', 'figur.glb')))
    return _koerper[0]


# ---------------------------------------------------------------- Augustusbrunnen
def augustus():
    """Kaiser Augustus im Muskelpanzer, die Rechte zum Rathaus ausgestreckt, die Linke am Schwert"""
    f = S.Figur(koerper(), upperarm=(1.1, 1), lowerarm=(1.08, 1), thigh=(1.08, 1), calf=(1.12, 1), spine_03=(1.06, 1), Head=(1.04, 1.04))
    f.rumpf((0, -4, -2), (-2, 3, -8), (4, -4, -50), (.03, 0, -.008))
    f.schulter(R, 6, 6).schulter(L, -2, -6)
    f.arm(R, f.anfang('upperarm_r') + (-.44, -.28, .035), (-.2, .5, -1))
    f.hand(R, (-1, -.62, .22), (-.35, -.35, -1), (2, 8, 12, 14), -14, 10)
    f.arm(L, (.285, .035, 1.035), (.75, 1, .1))
    f.hand(L, (-.12, -.75, -.75), (-1, -.1, .35), (22, 30, 34, 38), 10)
    f.bein(L, (.115, .055, .104), (.25, -1, 0)).bein(R, (-.155, -.170, .112), (-.45, -1, 0))
    f.fuss(L, (.35, -1, 0)).fuss(R, (-.75, -1, -.02), (0, -.03, -1))
    S.muskeln(f, 1.15)
    S.zehen(f)
    S.gesicht(f)
    S.locken(f, seed=8)
    S.kranz(f)
    S.stiefel(f, L)
    S.stiefel(f, R)
    z = np.random.default_rng(2)

    # Panzer: Unterkante mit zwei Reihen Laschen, darunter Streifenrock mit Quasten
    kante = lambda w: 1.045 - .050 * math.cos(math.radians(w)) ** 3 * (abs((w + 180) % 360 - 180) < 90)
    S.guertel(f, 'pelvis', kante, .010, .008)
    for reihe, (n, tief, lang) in enumerate(((20, .005, .078), (20, .052, .078))):
        for i in range(n):
            w = (i + .5 * reihe) * 360 / n
            p, d = S.umfang(f, kante(w) - tief * .5, w, .016 + .016 * (1 - reihe) + .010 * reihe)
            p = p + (0, 0, -tief * .5)
            f.an('pelvis', platte(p, d * .22 + (0, 0, -1), d + (0, 0, .2), .070, lang, .009), f.einzeln)
            f.an('pelvis', kugel(p + d * .024 + (0, 0, -.046), (.015, .015, .018), None, 0), f.einzeln)

    # Schultern: Streifen über dem Oberarm
    for s in (L, R):
        q = '_l' if s == L else '_r'
        for i in range(11):
            w = math.radians(i * 360 / 11)
            d = A((0, math.cos(w), math.sin(w)))
            f.an('upperarm' + q, platte(A((.245 * s, .065, 1.450)) + d * .060, d * .28 + (s, 0, 0), d, .044, .118 + .012 * (i % 2), .008, .4), f.einzeln)
            f.an('upperarm' + q, S.fransen(A((.355 * s, .065, 1.450)) + d * .094, einheit(np.cross(d, (1, 0, 0))), einheit(d * .25 + (s, 0, 0)), d, .040, .024, 4), f.einzeln)

    # Schärpe mit Knoten unter der Brust
    S.guertel(f, 'spine_02', lambda w: 1.232 + .012 * math.sin(math.radians(3 * w)), .013, .006, 1.7)
    for x, dz in ((-.030, .006), (.034, .010), (0, 0)):
        f.an('spine_02', kugel((x, -.146, 1.236 + dz), (.026, .017, .016) if x else (.015, .020, .018)))
    for x in (-.035, .030):
        f.an('spine_02', schlauch([(x * .3, -.150, 1.230), (x, -.154, 1.195), (x * 1.3, -.146, 1.155)], [.008, .014, .017], 9, 8, .5, (1, 0, 0)))
    f.leib()

    # Der Rock entsteht an der fertigen Haltung, damit er über dem vorgestellten Bein liegt
    def rock(w, t, weit):
        """Punkte auf dem Rock, t = 0 am Gürtel, 1 am Saum"""
        a = np.radians(w)
        p, _ = S.umfang(f, .99, w, .010)
        d = A((math.sin(a), -math.cos(a), 0))
        q = p + (A((.232 * d[0], .018 + .205 * d[1], .625)) - p) * t + d * (weit + .020 * math.sin(math.pi * t))
        return f.ort('pelvis', q)
    unter = f.aussen([[rock(w, t, -.012) for t in np.linspace(0, 1.05, 8)] for w in np.linspace(0, 360, 60, endpoint=False)], .012)
    f.einzeln.append(tuch(falten(unter, 24, (.0, .010, .020), rund=True), .010, True))
    for i in range(18):
        w = i * 20 + z.uniform(-1.5, 1.5)
        s = A([z.uniform(-.2, 1) * .010 for _ in range(4)])
        g = f.aussen([[rock(w + (u - .5) * 17.5, t, .012 + .006 * math.cos((u - .5) * 3) + s[k] * t) for t in np.linspace(0, .94, 6)] for k, u in enumerate(np.linspace(0, 1, 4))], .034)
        f.einzeln.append(tuch(g, .013))
        n = S.gitternormalen(g)
        n = n * np.sign((n[1, 3] * (g[1, 3] - f.ort('pelvis', (0, 0, .8)))).sum())
        f.einzeln.append(S.fransen((g[0, -1] + g[-1, -1]) / 2 - (0, 0, .002), einheit(g[-1, -1] - g[0, -1]), einheit(g[1, -1] - g[1, -2]), n[1, -1], np.linalg.norm(g[-1, -1] - g[0, -1])))
        for k, r in ((2, .017), (3, .013), (4, .016)):
            f.einzeln.append(kugel((g[1, k] + g[2, k]) / 2 + n[1, k] * .010, (r, r, r * 1.25), None, 0))

    # Umhang: vorn von Schulter zu Schulter über die Brust gelegt, hinten bis zur Wade
    o = lambda *p: f.ort('spine_03', A(p, float))
    brust = flaeche([[o(-.185, -.030, 1.530), o(-.075, -.030, 1.520), o(.020, -.070, 1.500), o(.115, -.040, 1.530), o(.215, .030, 1.560)],
                     [o(-.215, -.075, 1.480), o(-.090, -.120, 1.455), o(.020, -.135, 1.425), o(.135, -.105, 1.470), o(.265, .000, 1.530)],
                     [o(-.200, -.105, 1.425), o(-.080, -.150, 1.395), o(.040, -.155, 1.360), o(.165, -.130, 1.395), o(.290, -.045, 1.460)],
                     [o(-.150, -.120, 1.400), o(-.060, -.150, 1.375), o(.060, -.160, 1.320), o(.185, -.140, 1.330), o(.300, -.075, 1.375)]], 34, 15)
    brust = f.aussen(brust, .018)
    lauf = np.linspace(0, 1, 15)[None, :, None]
    brust = brust + S.gitternormalen(brust) * (.020 * np.abs(np.sin(np.pi * (3.2 * lauf + .5 * np.sin(np.linspace(0, 3, 34))[:, None, None]))) - .008)
    saum = np.abs(np.sin(np.linspace(0, 12 * np.pi, 34)))[:, None]
    brust[:, -1] += saum * (0, -.006, -.022)
    f.einzeln.append(tuch(f.aussen(brust, .012), .012))
    hinten = flaeche([[o(-.235, -.020, 1.535), o(-.180, .090, 1.545), o(-.060, .130, 1.545), o(.080, .130, 1.550), o(.210, .100, 1.560), o(.285, .010, 1.530)],
                      [o(-.290, .080, 1.400), o(-.200, .195, 1.400), o(-.060, .215, 1.400), o(.090, .215, 1.400), o(.250, .185, 1.420), o(.345, .040, 1.400)],
                      [(-.275, .155, 1.080), (-.185, .230, 1.080), (-.050, .250, 1.080), (.110, .260, 1.080), (.260, .250, 1.110), (.385, .130, 1.180)],
                      [(-.255, .200, .700), (-.165, .275, .700), (-.030, .300, .690), (.120, .310, .700), (.245, .290, .720), (.330, .215, .780)],
                      [(-.215, .235, .360), (-.130, .305, .310), (.000, .335, .280), (.130, .335, .300), (.240, .300, .360), (.300, .230, .460)]], 64, 26)
    hinten = f.aussen(falten(hinten, 8, (.006, .032, .048, .060, .070), .9), .014)
    hinten[:, -1] += np.abs(np.sin(np.linspace(0, 12.5 * np.pi, 64)))[:, None] * (0, 0, -.022)
    f.einzeln.append(tuch(hinten, .012))
    f.zier.append(kugel(o(-.170, -.070, 1.515), (.034, .026, .034)))      # Spange

    # Schwert mit Adlerkopf
    g = f.ort('hand_l', (.835, .040, 1.395))
    a, b = g + (.012, -.045, .115), g + (.030, .150, -.700)
    f.einzeln.append(schlauch([a, g, g + (0, .03, -.09)], [.017, .015, .016], 9, 8))
    f.einzeln.append(schlauch([g + (0, .035, -.10), g + (.005, .085, -.40), b], [.024, .023, .015], 14, 8, .45, (0, 1, 0)))
    f.einzeln.append(kugel(b, (.018, .018, .018)))
    f.einzeln.append(schlauch([g + (-.055, .015, -.075), g + (.055, .035, -.085)], [.010, .010], 4, 6))
    f.einzeln.append(kugel(a + (0, -.012, .010), (.021, .032, .024)))
    f.einzeln.append(schlauch([a + (0, -.034, .012), a + (0, -.056, .002), a + (0, -.058, -.016)], [.012, .008, .003], 6, 6))
    # Standplatte
    f.einzeln.append(kugel((0, -.04, -.012), (.40, .36, .045), None, 2))
    return f.guss(9000)


# ---------------------------------------------------------------- Merkurbrunnen
def merkur():
    """Merkur mit Flügelhelm, die Linke weist nach oben, die Rechte hält den Schlangenstab vor den Leib"""
    f = S.Figur(koerper(), upperarm=(1.0, 1), lowerarm=(1.0, 1), thigh=(1.0, 1.03), calf=(1.04, 1.03), spine_02=(.96, 1.02), spine_01=(.96, 1.02))
    f.rumpf((0, -7, 6), (2, 7, 0), (26, -8, -40), (.035, 0, .012))
    f.schulter(L, 26, 0).schulter(R, 2, 26)
    f.arm(L, (.245, -.06, 1.955), (1, .25, .15))
    f.hand(L, (-.45, -.18, 1), (-1, -.55, -.35), (0, 38, 48, 52), 24)
    f.arm(R, (.100, -.235, 1.020), (-1, -.15, -.25))
    f.hand(R, (1, .05, -.42), (.05, 1, .10), (46, 50, 52, 54), 34)
    f.bein(L, (.130, .055, .104), (.15, -1, 0)).bein(R, (-.245, -.150, .150), (-.55, -1, 0))
    f.fuss(L, (.30, -1, 0)).fuss(R, (-.62, -1, -.22), (-.05, .2, -1), 16)
    S.muskeln(f, 1.)
    S.zehen(f)
    S.gesicht(f, True)
    S.locken(f, 150, .015, 28, seed=5)
    # Flügelhelm
    f.an('Head', kugel((0, .004, 1.768), (.099, .124, .086), dreh(-6), 3))
    rand = [A((math.sin(a) * (.128 + .012 * math.cos(a) ** 2), -math.cos(a) * .150 + .002, 1.766 - .030 * math.cos(a))) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    innen = [A((math.sin(a) * .085, -math.cos(a) * .108 + .002, 1.776 - .014 * math.cos(a))) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)]
    f.an('Head', tuch(np.stack([innen, (A(innen) + A(rand)) / 2 + (0, 0, -.004), rand], 1), .009, True), f.einzeln)
    f.an('Head', S.ringwulst(A(rand), .0065), f.einzeln)
    for s in (L, R):
        for t in S.fluegel((.088 * s, -.045, 1.775), (.62 * s, .20, 1), (.95 * s, .55, .05), (.42 * s, -1, .2), .105, .115, 6, .006):
            f.an('Head', t, f.einzeln)
        q = '_l' if s == L else '_r'
        for aus in (1, -1):  # Flügelschuhe
            x = .089 * s + .040 * aus
            for t in S.fluegel((x, .050, .115), (.45 * aus, .45, 1), (.25 * aus, 1, .15), (aus, -.2, -.3), .080, .085, 5, .004):
                f.an('foot' + q, t, f.einzeln)
        for z in (.112, .150):
            f.an('calf' + q, S.ringwulst(A([S.umfang(f, z, w, .004, (.089 * s, .035), .1)[0] for w in np.linspace(0, 360, 16, endpoint=False)]), .007))
        f.an('foot' + q, kugel((.089 * s, -.045, .010), (.050, .150, .012)))
    f.leib()
    # Lendentuch, an der linken Hüfte geknotet
    S.schurz(f, lambda w: 1.020 + .012 * math.sin(math.radians(w - 60)), lambda w: .795 + .045 * math.sin(math.radians(w - 90)), .034, 15, .017)
    k = f.ort('pelvis', (.155, -.045, 1.005))
    f.einzeln += [kugel(k, (.030, .030, .034)), tuch(falten(flaeche([[k + (-.02, -.02, -.01), k + (.03, .02, -.01)], [k + (-.03, -.02, -.16), k + (.07, .06, -.15)], [k + (-.02, .01, -.33), k + (.10, .11, -.29)]], 14, 12), 3, (.004, .014, .020)), .011)]
    # Schlangenstab
    g = f.ort('hand_r', (-.835, .055, 1.400))
    oben = A((.300, -.200, 1.560))
    d = einheit(oben - g)
    unten = g - d * .20
    f.einzeln.append(schlauch([unten, g, oben], [.012, .012, .010], 12, 7))
    f.einzeln.append(kugel(oben + d * .012, (.022, .022, .022), None, 1))
    q1 = einheit(np.cross(d, (0, 1, 0)))
    q2 = np.cross(d, q1)
    for s in (1, -1):
        bahn = [g + d * (.14 + .36 * t) + (q1 * s * math.cos(t * 9.4) + q2 * s * math.sin(t * 9.4)) * (.030 + .045 * t ** 2) for t in np.linspace(0, 1, 16)]
        f.einzeln.append(schlauch(bahn, [.005, .009, .010, .010, .009], 30, 6))
        f.einzeln.append(kugel(bahn[-1], (.015, .015, .015), None, 1))
        f.einzeln += S.fluegel(oben - d * .035, q1 * s + d * .35, d * -.55 + q1 * s * .5, q2, .115, .070, 5, .004)
    f.einzeln.append(kugel((-.04, -.05, -.012), (.40, .36, .045), None, 2))
    return f.guss(9500)


# ---------------------------------------------------------------- Herkulesbrunnen
def drachenkopf(p, richtung, hoch=(0, 0, 1), s=1., maul=26):
    """Kopf der Hydra mit offenem Maul, Hörnern und Zähnen"""
    m = S.rahmen(richtung, np.cross(hoch, einheit(richtung)))  # x nach vorn, y zur Seite, z nach oben
    m[:, 2] = np.cross(m[:, 0], m[:, 1])
    k, j = dreh(0, -maul * .45), dreh(0, maul * .75)
    teile = [kugel((0, 0, 0), (.058, .046, .046)), kugel((.030, 0, .024), (.042, .040, .022))]
    ob = lambda t: (t[0] @ k.T, t[1])
    un = lambda t: (t[0] @ j.T, t[1])
    teile += [ob(schlauch([(.02, 0, .008), (.075, 0, .012), (.125, 0, .010), (.142, 0, .004)], [.040, .032, .027, .012], 12, 9, 1.25)),
              un(schlauch([(.00, 0, -.016), (.060, 0, -.018), (.112, 0, -.012), (.124, 0, -.006)], [.032, .022, .018, .007], 11, 8, 1.3))]
    for y in (1, -1):
        teile += [ob(kugel((.124, .015 * y, .027), (.012, .010, .010), None, 1)), kugel((.048, .031 * y, .034), (.017, .012, .014), None, 1),
                  schlauch([(-.020, .026 * y, .034), (-.062, .046 * y, .064), (-.108, .058 * y, .066)], [.013, .010, .002], 8, 6),
                  schlauch([(-.012, .040 * y, .000), (-.044, .070 * y, .010), (-.080, .082 * y, -.006)], [.014, .017, .003], 8, 6, .5)]
        for x in (.062, .086, .110):
            teile += [ob(schlauch([(x, .023 * y, -.006), (x + .004, .023 * y, -.034)], [.0065, .001], 4, 5)), un(schlauch([(x - .004, .018 * y, -.002), (x - .002, .018 * y, .022)], [.0060, .001], 4, 5))]
    return [((v * s) @ m.T + np.asarray(p, float), f) for v, f in teile]


def hydra():
    """Die siebenköpfige Schlange unter Herkules, gleicher Maßstab und Ort wie er"""
    rumpf, dick = [(-.34, .10, .27), (-.18, .03, .33), (.02, -.08, .34), (.16, -.20, .40)], [.10, .160, .172, .135]
    t = [schlauch(rumpf, dick, 20, 14)]
    koepfe = [((-.20, -.44, .97), (-.75, -1, .25), 1.05), ((-.03, -.47, 1.09), (.05, -.8, .75), 1.1), ((.115, -.50, .98), (.15, -1, -.12), 1.15),
              ((.37, -.40, .93), (1, -.45, -.30), 1.1), ((-.16, -.52, .72), (-.9, -1, -.05), 1.05), ((.06, -.56, .64), (.1, -1, -.55), 1.05), ((.30, -.47, .70), (.8, -1, .15), 1.0)]
    for i, (p, d, s) in enumerate(koepfe):
        p, d = A(p), einheit(d)
        an = A((.10 + .035 * math.cos(i * 2.4), -.24 + .02 * math.sin(i * 1.7), .44 + .012 * i))
        t.append(schlauch([an - (0, -.06, .05), an + (p - an) * .30 + A((.05 * math.sin(i * 2.1), -.05, .02)), an + (p - an) * .72 + A((-.05 * math.sin(i * 2.1), -.03, .035)), p - d * .055, p], [.070, .060, .050, .044, .042], 20, 10))
        t += drachenkopf(p, d, (0, 0, 1) if abs(d[2]) < .7 else (0, 1, .4), s * 1.22)
    # Schwanz in Schlingen, Beine mit Krallen
    t.append(schlauch([(-.30, .12, .28), (-.46, .14, .42), (-.60, .06, .62), (-.58, -.06, .74), (-.45, -.08, .70), (-.42, .00, .54), (-.54, -.02, .42), (-.66, -.10, .38), (-.62, -.22, .30), (-.46, -.26, .22), (-.36, -.34, .10), (-.12, -.42, .055), (.12, -.43, .05), (.27, -.38, .045)],
                      [.085, .070, .060, .055, .052, .050, .050, .052, .054, .052, .046, .040, .030, .010], 74, 10))
    beine = [([(.19, -.16, .38), (.33, -.16, .30), (.36, -.24, .16), (.38, -.25, .055)], (1, -.45, 0)), ([(.02, -.18, .30), (-.04, -.32, .24), (.02, -.36, .12), (.04, -.38, .05)], (.25, -1, 0)),
             ([(-.28, .02, .26), (-.44, -.04, .16), (-.50, -.10, -.04), (-.47, -.20, -.23)], (.75, -1, -.15)), ([(-.24, .16, .26), (-.28, .30, .20), (-.24, .32, .10), (-.24, .30, .045)], (-.6, 1, 0))]
    for weg, d in beine:
        t.append(schlauch(weg, [.085, .062, .042, .036], 14, 10))
        t += S.kralle(weg[-1], d, (0, 0, 1), .046, 4, .070)
    for i in range(9):  # Rückenkamm
        p = S.kurve([(-.30, .08, .42), (-.14, .02, .485), (.04, -.09, .50)], 9)[i]
        t.append(schlauch([p - (0, 0, .03), p + (-.025, .012, .045)], [.018, .002], 4, 5))
    haut = S.vereinfachen(*S.verschmelzen(t, .0085, 2), 12000)
    # Schuppen auf Rücken und Flanken, Spitzen zum Schwanz
    schuppen, m, r = [], S.kurve(rumpf, 17), S.verteilt(dick, 17)
    for i in range(1, 17):
        d = einheit(m[max(i - 1, 0)] - m[min(i + 1, 16)])
        a = einheit(np.cross(d, (0, 0, 1)))
        for k in range(-4, 5):
            w = (k + .5 * (i % 2)) * .42
            n = a * math.sin(w) + np.cross(a, d) * math.cos(w)
            schuppen.append(blatt(m[i] + n * (r[i] - .004), d + n * .16, n, .062, .056, .006))
    return [haut] + schuppen + S.fluegel((.21, -.05, .50), (.62, .35, 1), (.42, .10, -1), (-.55, 1, .1), .30, .30, 8, .008) + S.fluegel((-.08, .13, .46), (-.60, .65, .85), (-.35, .5, -1), (.6, .7, -.2), .28, .28, 7, .008)


def herkules():
    """Herkules erschlägt mit der brennenden Keule die Hydra"""
    f = S.Figur(koerper(), upperarm=(1.24, 1), lowerarm=(1.18, 1), hand=(1.12, 1.05), thigh=(1.12, 1), calf=(1.14, 1), spine_03=(1.13, 1, 1.08), spine_02=(1.07, 1, 1.04), neck_01=(1.12, .95), clavicle=(1, 1.06), Head=(1.02, 1.02))
    f.rumpf((8, 5, 4), (10, 12, 10), (36, 10, 16), (.05, .03, .0))
    f.schulter(R, 24, 4).schulter(L, -8, 8)
    f.arm(R, f.anfang('upperarm_r') + (-.120, .02, .430), (-1, .35, .2))
    f.hand(R, (.55, -.35, .55), (.55, .15, -.75), (50, 52, 54, 56), 40)
    f.arm(L, (.345, -.270, 1.000), (.8, 1, 0))
    f.hand(L, (.15, -.55, -.85), (-.75, -.55, .1), (34, 36, 38, 40), 30)
    f.bein(L, (.215, .190, .104), (.35, -1, 0)).bein(R, (-.165, -.120, .560), (-.55, -1, .1))
    f.fuss(L, (.42, -1, 0)).fuss(R, (-.45, -1, -.12), (0, .12, -1))
    S.muskeln(f, 1.9)
    S.zehen(f)
    S.gesicht(f, alt=True)
    S.locken(f, 150, .018, 27, seed=4)
    S.bart(f, .055)
    f.leib()
    # Löwenfell um die Hüften
    z = np.random.default_rng(6)
    zotte = z.uniform(-.035, .035, 57)
    S.schurz(f, lambda w: 1.030 - .015 * math.cos(math.radians(w)), lambda w: .790 + .030 * math.cos(math.radians(2 * w)) + zotte[int(w / 360 * 56)], .016, 22, .012)
    for w in range(0, 360, 12):
        p, d = S.umfang(f, 1.030 - .015 * math.cos(math.radians(w)), w, .020)
        f.an('pelvis', schlauch([p + (0, 0, .016), p + d * .012, p + d * .006 + (0, 0, -.050)], [.010, .016, .006], 6, 6, 1.5, d), f.einzeln)
    # Keule, vorn in Flammen
    g = f.ort('hand_r', (-.842, .060, 1.392))
    a, b = g + (-.085, .010, .062), g + (.620, .110, -.330)
    f.einzeln.append(schlauch([a, g, g + (b - g) * .5, b], [.028, .024, .034, .052], 14, 10))
    d = einheit(b - a)
    for i in range(12):
        w = i * 2.4
        q = einheit(np.cross(d, (math.cos(w), math.sin(w), .3)))
        p = b - d * z.uniform(.0, .12) + q * .030
        l = z.uniform(.10, .19)
        f.einzeln.append(schlauch([p - d * .04, p + d * l * .4 + q * .022, p + d * l * .75 + q * .004, p + d * l + q * .026], [.018, .022, .013, .002], 9, 6))
    # Standplatte
    f.einzeln.append(kugel((0, -.02, -.014), (.46, .46, .050), None, 2))
    return f.guss(11000) + hydra()


# ---------------------------------------------------------------- Flussgötter am Augustusbrunnen: Sitzfläche ist z = 0, sie schauen nach -y
def frau(**mass):
    grund = dict(clavicle=(1, .88), upperarm=(.90, .97), lowerarm=(.86, .97), hand=(.92, .92), spine_03=(.92, .98, .94), spine_02=(.90, 1, .94), spine_01=(.96, 1), neck_01=(.88, 1), Head=(.95, .97), thigh=(1.04, 1), calf=(.98, 1), foot=(.92, .94))
    return S.Figur(koerper(), **(grund | mass))


def lech():
    """Bärtiger Alter mit Floßruder, Tannenzapfen im Kranz"""
    f = S.Figur(koerper(), upperarm=(1.12, 1), lowerarm=(1.1, 1), thigh=(1.06, 1), calf=(1.06, 1), spine_03=(1.05, 1))
    f.rumpf((-22, -4, 6), (-8, -13, 2), (6, -6, -22), (0, .06, -.800))
    f.schulter(L, 26, 2).schulter(R, 6, -6)
    f.arm(L, (.335, -.215, 1.100), (1, .35, -.1)).hand(L, (-.30, -.45, .85), (-.2, -1, -.4), (46, 48, 50, 52), 34)
    f.arm(R, (-.400, .330, .060), (-.7, 1, .3)).hand(R, (-.4, .35, -.5), (0, -.3, -1), (10, 12, 14, 16), 0, 8)
    f.bein(L, (.150, -.440, -.300), (.15, -1, .5)).bein(R, (-.020, -.350, -.110), (-1, -.55, .45))
    f.fuss(L, (.20, -1, -.35), (0, .30, -1)).fuss(R, (.75, -.55, -.45), (.1, .4, -1), 12)
    S.muskeln(f, 1.3)
    S.zehen(f)
    S.gesicht(f, alt=True)
    S.locken(f, 120, .019, 30, -40, seed=11, lang=1.3)
    S.bart(f, .24, 7, 33, .0145)
    S.kranz(f, 2, 13, .060, 9, 34)
    for w in range(-150, 180, 60):
        p, n = S.kopfhaut(f, 36, w, .030)
        f.an('Head', kugel(p + (0, 0, .020), (.019, .019, .030), None, 1), f.einzeln)
    f.leib()
    # Fell über dem Schoß
    z = np.random.default_rng(3)
    zotte = z.uniform(-.03, .03, 57)
    S.schurz(f, lambda w: 1.02, lambda w: .775 + zotte[int(w / 360 * 56)], .010, 20, .010)
    # Ruder
    g = f.ort('hand_l', (.835, .060, 1.392))
    u = A((.50, -.520, -.260))
    d = einheit(u - g)
    f.einzeln.append(schlauch([g - d * .02, u + d * .05], [.021, .023], 8, 9))
    q = einheit(np.cross(d, (0, 1, .2)))
    f.einzeln.append(schlauch([g - q * .085, g + q * .085], [.021, .021], 4, 9))
    n = einheit(np.cross(q, d))
    umriss = [(-.04, .0), (-.085, .07), (-.135, .10), (-.115, .20), (-.125, .40), (-.150, .56), (0, .52), (.150, .56), (.125, .40), (.115, .20), (.135, .10), (.085, .07), (.04, .0)]
    rand = A([u + q * a + d * b for a, b in umriss])
    f.einzeln.append(S.huelle([rand - n * .016, rand + n * .016]))
    for a in (-1, 1):
        f.einzeln.append(schlauch([u + n * .020 * -1 + q * a * .02 + d * .06, u - n * .020 + q * a * .075 + d * .22, u - n * .020 + q * a * .02 + d * .36, u - n * .020 + q * a * .09 + d * .50], [.009, .012, .011, .004], 14, 5))
    return f.guss(9000)


def brunnenbach():
    """Bärtiger Fischer mit Netz über Schulter und Schoß, Blätterkranz"""
    f = S.Figur(koerper(), upperarm=(1.12, 1), lowerarm=(1.1, 1), thigh=(1.08, 1), calf=(1.08, 1), spine_03=(1.06, 1))
    f.rumpf((-16, -8, -6), (4, -18, 2), (16, -14, -26), (0, .06, -.800))
    f.schulter(L, 10, 16).schulter(R, 10, -4)
    f.arm(L, (.035, -.205, .640), (1, -.5, -.25)).hand(L, (-1, -.05, .35), (.1, .9, .3), (46, 48, 50, 52), 34)
    f.arm(R, (-.480, .215, .055), (-.7, 1, .3)).hand(R, (-.5, .15, -.5), (0, -.3, -1), (10, 12, 14, 16), 0, 8)
    f.bein(R, (-.100, -.440, -.300), (-.15, -1, .5)).bein(L, (.420, -.245, .100), (.45, -.45, 1))
    f.fuss(R, (.05, -1, -.40), (0, .35, -1)).fuss(L, (.45, -1, -.04), (0, -.04, -1))
    S.muskeln(f, 1.4)
    S.zehen(f)
    S.gesicht(f, alt=True)
    S.locken(f, 130, .019, 30, -36, seed=13)
    S.bart(f, .085, 5, 30, .0140)
    S.kranz(f, 3, 12, .066, 21, 32)
    f.leib()
    g = S.schurz(f, lambda w: 1.02, lambda w: .740 + .020 * math.cos(math.radians(3 * w)), .012, 18, .009)
    f.einzeln += netz(g, 4, 2)
    schulter = f.aussen(flaeche([[f.ort('spine_03', p) for p in weg] for weg in ([(.05, -.13, 1.40), (.13, -.07, 1.53), (.14, .10, 1.50), (.10, .19, 1.32), (.06, .19, 1.12)], [(.12, -.13, 1.36), (.20, -.05, 1.52), (.21, .10, 1.48), (.17, .18, 1.32), (.13, .17, 1.12)])], 22, 7), .014)
    f.einzeln.append(tuch(falten(schulter, 5, (.006, .008, .006)), .010))
    f.einzeln += netz(schulter, 3, 2)
    return f.guss(9000)


def netz(g, schritt=3, quer=2):
    """Maschen aus Schnüren auf einem Gitter"""
    n = S.gitternormalen(g) * .010
    if (n * (g - g.reshape(-1, 3).mean(0))).sum() < 0:
        n = -n
    nu, nw = g.shape[:2]
    aus = []
    for i in range(0, nu, schritt):
        for r in (1, -1):
            p = [g[(i + r * k * schritt // 2) % nu, k] + n[(i + r * k * schritt // 2) % nu, k] for k in range(nw) if 0 <= i + r * k * schritt // 2 < nu]
            if len(p) > 2:
                aus.append(schlauch(p, [.0042, .0042], len(p), 4))
    return aus


def singold():
    """Junge Frau mit Füllhorn, der andere Arm liegt auf einem Krug"""
    f = frau()
    f.rumpf((-30, 10, 10), (-20, 20, -14), (2, 10, -42), (.02, .10, -.805))
    f.schulter(R, 6, 14).schulter(L, 8, 4)
    f.arm(R, (-.400, -.120, .270), (-.6, .2, .5)).hand(R, (-.35, -.85, -.55), (-.3, .1, -1), (14, 18, 22, 26), 6, 6)
    f.arm(L, (.215, -.075, .105), (.9, .75, -.3)).hand(L, (-.75, -.70, .10), (.0, -.2, -1), (22, 26, 30, 34), 10, 4)
    f.bein(R, (-.100, -.440, -.300), (-.15, -1, .5)).bein(L, (-.120, -.215, -.190), (1, -.75, .3))
    f.fuss(R, (.10, -1, -.55), (0, .5, -1)).fuss(L, (-.65, .10, -.75), (.2, .6, -.7), 10)
    S.frauenkoerper(f)
    S.zehen(f)
    S.gesicht(f, True)
    S.haartracht(f)
    S.gewand(f)
    for i in range(7):  # Mühlradkranz
        p, n = S.kopfhaut(f, 38, -90 + 30 * i, .022)
        f.an('Head', schlauch([p, p + (0, 0, .045) + n * .012, p + (0, 0, .075) - n * .006], [.012, .009, .013], 7, 6), f.einzeln)
    f.leib()
    # Füllhorn mit Früchten
    a = f.ort('spine_03', (.150, -.150, 1.120))
    b = f.ort('spine_03', (.330, -.060, 1.640))
    m = (a + b) / 2 + (.05, -.06, -.03)
    f.einzeln.append(schlauch([a + (-.10, -.05, -.02), a, m, b], [.012, .034, .062, .092], 22, 14))
    f.einzeln.append(schlauch([b - einheit(b - m) * .03, b + einheit(b - m) * .012], [.104, .104], 4, 14))
    z = np.random.default_rng(4)
    q = S.rahmen(b - m, (0, 1, 0))
    for i in range(16):
        w, r = i * 2.4, .080 * math.sqrt((i + .5) / 16)
        f.einzeln.append(kugel(b + q @ A((.035 + .035 * math.cos(r * 14), r * math.cos(w), r * math.sin(w))), z.uniform(.026, .040) * A((1, 1, 1)), None, 1))
    for i in range(9):
        w = i * .7
        f.einzeln.append(blatt(b + q @ A((.01, .08 * math.cos(w), .08 * math.sin(w))), q @ A((.5, math.cos(w), math.sin(w))), q[:, 0], .085, .05))
    krug(f, (-.385, -.035, .0), .78)
    S.rock(f)
    return f.guss(9000)


def krug(f, p, s=1.):
    """Wasserkrug mit Henkel"""
    p = A(p, float)
    profil = [(.045, 0), (.060, .012), (.040, .035), (.090, .100), (.128, .190), (.132, .240), (.105, .300), (.052, .340), (.044, .365), (.062, .385), (.050, .388)]
    f.einzeln.append(S.huelle([[p + s * A((r * math.cos(w), r * math.sin(w), z)) for w in np.linspace(0, 2 * math.pi, 18, endpoint=False)] for r, z in profil]))
    f.einzeln.append(schlauch([p + s * A(q) for q in ((-.045, 0, .355), (-.120, 0, .390), (-.165, 0, .310), (-.120, 0, .225))], [.013 * s, .014 * s, .012 * s], 12, 7))
    f.einzeln.append(S.ringwulst(A([p + s * A((.134 * math.cos(w), .134 * math.sin(w), .215)) for w in np.linspace(0, 2 * math.pi, 18, endpoint=False)]), .008 * s))


def wertach():
    """Junge Frau mit erhobenen Ähren, Ährenkranz im Haar"""
    f = frau()
    f.rumpf((-24, -6, -8), (-14, -16, 12), (4, -4, 30), (-.02, .08, -.805))
    f.schulter(L, 16, 10).schulter(R, 8, -4)
    f.arm(L, f.anfang('upperarm_l') + (.300, -.330, .200), (.3, .3, -1)).hand(L, (.45, -.45, .85), (-.6, -.7, 0), (46, 48, 50, 52), 34)
    f.arm(R, (-.420, .260, .050), (-.7, 1, .3)).hand(R, (-.4, .1, -.5), (0, -.3, -1), (8, 10, 12, 14), 0, 8)
    f.bein(L, (.110, -.440, -.300), (.15, -1, .5)).bein(R, (.105, -.245, -.200), (-1, -.75, .3))
    f.fuss(L, (.05, -1, -.55), (0, .5, -1)).fuss(R, (.65, .05, -.75), (-.2, .6, -.7), 10)
    S.frauenkoerper(f)
    S.zehen(f)
    S.gesicht(f, True)
    S.haartracht(f, seed=5)
    S.gewand(f, arm=.26)
    S.kranz(f, 2, 12, .050, 15, 38)
    f.leib()
    aehren(f, f.ort('hand_l', (.835, .055, 1.395)), (.45, -.30, 1), 6)
    S.rock(f)
    return f.guss(9000)


def aehren(f, p, d, n=5):
    d = einheit(d)
    q = S.rahmen(d, (0, 1, 0))
    for i in range(n):
        w = i * 2.4
        e = einheit(d + q @ A((0, math.cos(w), math.sin(w))) * .20)
        f.einzeln.append(schlauch([p - e * .10, p + e * .16], [.005, .005], 3, 5))
        for j in range(6):
            for s in (1, -1):
                f.einzeln.append(blatt(p + e * (.13 + .020 * j), e + s * q[:, 1 + i % 2] * .45, q[:, 2 - i % 2], .038, .018, .005))


def herme():
    """Geflügelte Frau ohne Arme, die unten in einen Pfeiler übergeht. Sie lehnt mit dem Rücken an der Wand bei y = 0."""
    f = frau(spine_02=(.96, 1, 1))
    f.ohne = ('upperarm_l', 'upperarm_r', 'calf_l', 'calf_r', 'thigh_l', 'thigh_r', 'thumb_02_l') + tuple(a + b + c for a in S.FINGER for b in ('_01', '_02', '_03') for c in ('_l', '_r'))
    f.rumpf((-4, 0, 0), (-6, 0, 0), (14, 0, 0), (0, -.10, 0))
    for x in (1, -1):
        f.an('spine_03', kugel((.074 * x, -.100, 1.338), (.062, .060, .062)), f.fleisch)
        f.an('spine_03', kugel((.165 * x, .060, 1.425), (.062, .066, .062)), f.fleisch)
        f.an('pelvis', kugel((.095 * x, .010, .960), (.075, .090, .090)), f.fleisch)
    S.gesicht(f, True)
    S.haartracht(f, False)
    S.gewand(f, arm=.40)
    f.leib()
    unten = [[(x * b, -.10 + y * t, z) for x, y in ((-1, -1), (0, -1.15), (1, -1), (1, 1), (0, 1), (-1, 1))] for z, b, t in ((1.03, .140, .115), (.93, .165, .135), (.88, .150, .125), (.20, .095, .090), (.14, .130, .115), (.02, .135, .120))]
    f.einzeln.append(S.huelle(unten))
    f.einzeln += [((v * .62) + (0, -.262, .800), d) for v, d in S.loewenkopf(1., False)]
    for x in (1, -1):  # Tuchgehänge
        f.einzeln.append(schlauch([(.170 * x, -.12, 1.02), (.200 * x, -.18, .80), (.150 * x, -.20, .62), (.135 * x, -.19, .46)], [.024, .038, .034, .010], 14, 8, .6, (1, 0, 0)))
        f.einzeln += S.fluegel(f.ort('spine_03', (.120 * x, .075, 1.440)), (.72 * x, .16, .62), (.50 * x, .10, -1), (.12 * x, -1, .1), .300, .330, 8, .007)
    for i in range(5):
        p, n = S.kopfhaut(f, 46, -60 + 30 * i, .012)
        f.an('Head', blatt(p, (0, 0, 1) + n * .35, n, .085, .045), f.einzeln)
    return f.guss(3600)


# ---------------------------------------------------------------- Najaden am Herkulesbrunnen: sitzen auf z = 0 über einer Muschel
def najade(art):
    """Drei Quellnymphen: 0 wringt ihr Haar aus, 1 leert einen Krug, 2 trocknet sich den Fuß"""
    f = frau()
    if art == 0:
        f.rumpf((8, 0, 6), (16, -8, 14), (20, -18, 10), (0, .06, -.805))
        f.schulter(R, 14, 10).schulter(L, 4, 14)
        f.arm(R, (-.200, -.235, .770), (-1, -.4, -.5)).hand(R, (.55, .1, .8), (.7, .5, -.3), (40, 44, 48, 52), 30)
        f.arm(L, (-.050, -.300, .500), (1, -.2, -.5)).hand(L, (-.9, .1, .3), (.2, .9, .2), (40, 44, 48, 52), 30)
    elif art == 1:
        f.rumpf((6, 0, -6), (18, 8, -16), (26, 12, -20), (0, .06, -.805))
        f.schulter(R, 2, 16).schulter(L, 6, 20)
        f.arm(R, (-.200, -.420, .320), (-1, .2, .2)).hand(R, (.3, -.9, -.2), (.9, .2, -.2), (20, 22, 24, 26), 10)
        f.arm(L, (.060, -.400, .400), (1, .1, .2)).hand(L, (-.3, -.9, -.2), (-.9, .2, -.2), (20, 22, 24, 26), 10)
    else:
        f.rumpf((14, 0, 8), (30, 6, 10), (36, 8, 6), (0, .06, -.805))
        f.schulter(R, 0, 22).schulter(L, 0, 18)
        f.arm(R, (-.080, -.420, .240), (-1, .1, .3)).hand(R, (.6, -.6, -.5), (.5, .5, -.6), (24, 28, 30, 32), 10)
        f.arm(L, (.120, -.360, .300), (1, .1, .3)).hand(L, (-.6, -.6, -.4), (-.5, .5, -.6), (24, 28, 30, 32), 10)
    f.bein(L, (.080, -.360, -.300), (.10, -1, .4)).bein(R, (-.130, -.400, -.260) if art < 2 else (.030, -.480, -.040), (-.15, -1, .5))
    f.fuss(L, (.10, -1, -.35), (0, .3, -1)).fuss(R, (-.10, -1, -.45), (0, .4, -1))
    S.frauenkoerper(f)
    S.zehen(f)
    S.gesicht(f, True)
    S.haartracht(f, art != 0, seed=art + 20)
    S.gewand(f, arm=.255)
    f.leib()
    S.rock(f, .50, 13)
    if art == 0:
        h = f.ort('Head', (.02, .105, 1.690))
        a, b = f.ort('hand_r', (-.85, .055, 1.395)), f.ort('hand_l', (.85, .055, 1.395))
        f.einzeln.append(schlauch([h, h + (-.10, -.06, -.02), a, (a + b) / 2 + (-.02, -.02, 0), b, b + (.01, -.02, -.10)], [.030, .032, .026, .022, .020, .006], 24, 8))
    elif art == 1:
        p = (f.ort('hand_l', (.84, .055, 1.38)) + f.ort('hand_r', (-.84, .055, 1.38))) / 2
        k = S.Figur.__new__(S.Figur)
        k.einzeln = []
        krug(k, (0, 0, -.20), .74)
        m = dreh(118, 0, 0)
        f.einzeln += [(v @ m.T + p, d) for v, d in k.einzeln]
    return f.guss(6000)


# ---------------------------------------------------------------- Stein und Eisen
STEIN, HELL, ROT, EISEN, GOLD, WASSER = '#D3C9B2', '#E6DECB', '#CDB3A2', '#2F3B36', '#D9A033', '#7FC4D6'
BRONZE = A([(.150, .185, .165), (.385, .465, .415), (.640, .740, .670)])  # Vertiefung, Fläche, blanke Kante


def glatt(m, v, f, farbe, kante=38., a=1.):
    """Netz mit weichen Übergängen eintragen. Kanten über kante Grad bleiben scharf. farbe: eine für alles oder je Ecke"""
    v, f = np.asarray(v, float), np.asarray(f)
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    gross = np.linalg.norm(n, axis=1)
    f, n, e = f[gross > 1e-10], n[gross > 1e-10], n[gross > 1e-10] / gross[gross > 1e-10, None]
    ecke = f.ravel()
    # Je Ecke nur die Flächen mitteln, die in ähnliche Richtung schauen. An dünnen Blättern höben sich beide Seiten sonst
    # auf, und aus einer Normale der Länge null werden im Spiel schwarze Punkte.
    reihe, zahl = np.argsort(ecke, kind='stable'), np.bincount(ecke, minlength=len(v))
    anfang, k = np.cumsum(zahl) - zahl, zahl[ecke]
    i = np.repeat(np.arange(len(ecke)), k)
    j = reihe[np.repeat(anfang[ecke] - np.cumsum(k) + k, k) + np.arange(len(i))]
    nah = (e[i // 3] * e[j // 3]).sum(1) > math.cos(math.radians(kante))
    s = np.stack([np.bincount(i[nah], n[j[nah] // 3, x], len(ecke)) for x in range(3)], 1)
    s /= np.linalg.norm(s, axis=1, keepdims=True)
    c = np.broadcast_to(A(geo.hexrgb(farbe)), (len(ecke), 3)) if isinstance(farbe, str) else np.asarray(farbe)[ecke]
    b, p = len(m.v), v[ecke]
    m.v += [(x, z, -y) for x, y, z in p.tolist()]
    m.n += [(x, z, -y) for x, y, z in s.tolist()]
    m.u += [(0., 0.)] * len(p)
    m.w += [(0., 0.)] * len(p)
    m.c += [(*q, a) for q in c.tolist()]
    m.i += range(b, b + len(p))


def versatz(umriss, d):
    """Umriss (gegen den Uhrzeigersinn) um d nach außen schieben, Ecken bleiben Ecken"""
    p = np.asarray(umriss, float)
    a, b = p - np.roll(p, 1, 0), np.roll(p, -1, 0) - p
    na, nb = (np.stack([q[:, 1], -q[:, 0]], 1) / np.linalg.norm(q, axis=1, keepdims=True) for q in (a, b))
    return p + (na + nb) / np.maximum(1 + (na * nb).sum(1, keepdims=True), .3) * d


def zug(m, umriss, profil, farbe, deckel=True, kante=38.):
    """Profil [(nach außen, Höhe), …] um den Umriss führen, von unten nach oben; deckel schließt oben"""
    n = len(umriss)
    v = np.concatenate([np.c_[versatz(umriss, d), np.full(n, z)] for d, z in profil])
    k = np.arange(n)
    f = [q for i in range(len(profil) - 1) for q in zip(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k)]
    f = S._drei(f)
    if deckel:
        v = np.r_[v, [v[-n:].mean(0)]]
        o = (len(profil) - 1) * n
        f = np.r_[f, [(o + i, o + (i + 1) % n, len(v) - 1) for i in range(n)]]
    glatt(m, v, f, farbe, kante)


def vieleck(n, innen, start=0.):
    """Regelmäßiges Vieleck mit Inkreis innen, die erste Seite schaut nach start (Grad)"""
    w = np.radians(start) + np.pi / n * (2 * np.arange(n) - 1)
    return np.stack([np.cos(w), np.sin(w)], 1) * innen / math.cos(math.pi / n)


def seiten(abstaende, winkel):
    """Vieleck aus Seiten: Abstand von der Mitte und Richtung der Normale in Grad, gegen den Uhrzeigersinn"""
    n = np.stack([np.cos(np.radians(winkel)), np.sin(np.radians(winkel))], 1)
    d = A(abstaende, float)
    return A([np.linalg.solve(np.stack([n[i - 1], n[i]]), [d[i - 1], d[i]]) for i in range(len(d))])


def ausgebuchtet(ecken, kontur):
    """Jede Seite des Vielecks bekommt eine Kontur [(Stelle in m ab Seitenmitte oder von der Ecke, nach außen)]; Stelle als
    Funktion der halben Seitenlänge"""
    aus = []
    for i, a in enumerate(ecken):
        b = ecken[(i + 1) % len(ecken)]
        l, d = np.linalg.norm(b - a) / 2, einheit(b - a)
        n = A((d[1], -d[0]))
        punkte = kontur(l, i) if kontur else []
        aus += [a] + [(a + b) / 2 + d * t + n * h for t, h in punkte]
    return A(aus)


def bronze(m, teile, s=1., winkel=-90., ort=(0, 0, 0), strahlen=20, weite=.45):
    """Figur in Bronze: Vertiefungen dunkel, Grate blank. winkel ist die Blickrichtung (0 = Osten, 90 = Norden)"""
    v, f = S.zusammen(teile)
    baum = BVHTree.FromPolygons(v.tolist(), f.tolist())
    n = S.normalen(v, f)
    i = np.arange(strahlen) + .5
    h, w = np.sqrt(1 - i / strahlen), i * 2.39996
    kugelig = np.stack([np.cos(w) * np.sqrt(1 - h * h), np.sin(w) * np.sqrt(1 - h * h), h], 1)
    frei = np.empty(len(v))
    for k in range(len(v)):
        q = S.rahmen(n[k], (.3, .5, .8))[:, [1, 2, 0]]
        p = Vector(v[k] + n[k] * .004)
        frei[k] = sum(baum.ray_cast(p, Vector(d), weite)[0] is None for d in kugelig @ q.T) / strahlen
    kanten = np.r_[f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]  # Wölbung: Liegen die Nachbarn unter der Tangentialebene?
    d = v[kanten[:, 1]] - v[kanten[:, 0]]
    k = -(d * n[kanten[:, 0]]).sum(1) / np.maximum(np.linalg.norm(d, axis=1), 1e-6)
    grat = np.bincount(kanten[:, 0], k, len(v)) / np.maximum(np.bincount(kanten[:, 0], minlength=len(v)), 1)
    t = np.clip((frei - .18) / .62, 0, 1)[:, None]
    c = BRONZE[0] + (BRONZE[1] - BRONZE[0]) * t
    c = c + (BRONZE[2] - c) * (np.clip((grat - .16) / .42, 0, 1) * .75)[:, None] * t
    r = dreh(0, 0, winkel + 90)
    glatt(m, v @ r.T * s + np.asarray(ort, float), f, c, 80)


def gitter(m, fein, umriss, unten, hoch=1.12, abstand=.135, pfosten=()):
    """Eisengitter: Stäbe, zwei Holme, gedrechselte Pfosten; obenauf Ranken mit Blüten (fein)"""
    p = np.asarray(umriss, float)
    z = np.random.default_rng(1)
    for a, b in ((.10, .125), (hoch, hoch + .030)):
        zug_ring(m, p, .016, unten + a, unten + b, EISEN)
    laenge = np.linalg.norm(np.roll(p, -1, 0) - p, axis=1)
    for i, a in enumerate(p):
        b = p[(i + 1) % len(p)]
        n = max(1, round(laenge[i] / abstand))
        for k in range(n):
            q = a + (b - a) * (k + .5) / n
            stab(m, q, unten + .02, unten + hoch, .0095)
    bahn = np.cumsum(np.r_[0, laenge])
    def wo(t):
        i = min(np.searchsorted(bahn, t % bahn[-1], 'right') - 1, len(p) - 1)
        d = (p[(i + 1) % len(p)] - p[i]) / laenge[i]
        return p[i] + d * (t % bahn[-1] - bahn[i]), d
    n = round(bahn[-1] / .62)
    for i in range(n):
        q, d = wo((i + .5) * bahn[-1] / n)
        o, d = A((*q, unten + hoch + .03)), A((*d, 0))
        for s in (1, -1):
            g = [(0, .0), (.10, .045), (.215, .035), (.265, .110), (.200, .170), (.130, .130), (.160, .085)]
            glatt(fein, *schlauch([o + d * x * s + (0, 0, h) for x, h in g], [.013, .014, .012, .010, .009, .008, .006], 13, 4), EISEN, 80)
        quer = A((d[1], -d[0], 0))
        for k in range(5):  # Blüte
            w = math.radians(90 + 62 * (k - 2))
            glatt(fein, *blatt(o + (0, 0, .10), d * math.cos(w) + A((0, 0, math.sin(w))) + quer * .25, quer, .120, .060, .012), EISEN, 80)
        glatt(fein, *kugel(o + (0, 0, .105), (.026, .026, .030), None, 0), EISEN, 80)
    for q in pfosten:
        ringe = [(.050, 0), (.050, .10), (.026, .14), (.030, .34), (.046, .52), (.050, .62), (.030, .74), (.024, hoch - .14), (.046, hoch - .06), (.046, hoch + .05), (.020, hoch + .10), (.052, hoch + .19), (.040, hoch + .27), (.004, hoch + .34)]
        glatt(m, *S.huelle([[(q[0] + r * math.cos(w), q[1] + r * math.sin(w), unten + h) for w in np.linspace(0, 2 * math.pi, 8, endpoint=False)] for r, h in ringe]), EISEN, 60)
        for k in range(8):
            w = k * math.pi / 4
            r = A((math.cos(w), math.sin(w), 0))
            glatt(fein, *blatt(A((*q, unten + hoch + .14)), r + (0, 0, .9), r, .20, .085, .014), EISEN, 80)


def stab(m, q, z0, z1, r):
    v = A([(q[0] + r * math.cos(w), q[1] + r * math.sin(w), z) for z in (z0, z1) for w in (0, 2.094, 4.189)])
    glatt(m, v, A([(0, 1, 4), (0, 4, 3), (1, 2, 5), (1, 5, 4), (2, 0, 3), (2, 3, 5)]), EISEN, 80)


def zug_ring(m, p, breit, z0, z1, farbe):
    """Schmales Band mit Rechteckquerschnitt entlang des Umrisses"""
    n = len(p)
    v = np.concatenate([np.c_[versatz(p, d), np.full(n, z)] for d, z in ((breit, z0), (breit, z1), (-breit, z1), (-breit, z0))])
    k = np.arange(n)
    f = [q for i in range(4) for q in zip(i * n + k, i * n + (k + 1) % n, (i + 1) % 4 * n + (k + 1) % n, (i + 1) % 4 * n + k)]
    glatt(m, v, S._drei(f), farbe, 30)


def wasser(m, umriss, z):
    p = np.asarray(umriss, float)
    v = np.c_[np.r_[p, [p.mean(0)]], np.full(len(p) + 1, z)]
    glatt(m, v, A([(i, (i + 1) % len(p), len(p)) for i in range(len(p))]), WASSER, 80)


def gedreht(teile, winkel, ort=(0, 0, 0), s=1.):
    """Teile, die nach -y schauen, in die Richtung winkel drehen"""
    r = dreh(0, 0, winkel + 90)
    return [(np.asarray(v) @ r.T * s + np.asarray(ort, float), f) for v, f in teile]


def richtung(w, r=1., z=0.):
    return A((r * math.cos(math.radians(w)), r * math.sin(math.radians(w)), z))


def volute(hoch=1., breit=.26, tief=.42):
    """Steinerne Schnecke an einer Pfeilerecke, Rücken bei y = 0, schaut nach -y"""
    weg = [(0, -.02, hoch), (0, -.10 * tief / .42, hoch * .86), (0, -.20 * tief / .42, hoch * .62), (0, -.40 * tief / .42, hoch * .40), (0, -tief, hoch * .20), (0, -tief * .80, hoch * .03), (0, -tief * .52, hoch * .10), (0, -tief * .55, hoch * .26), (0, -tief * .74, hoch * .24)]
    return [schlauch(weg, [.075, .075, .08, .085, .085, .080, .070, .055, .040], 34, 10, breit / .16)]


def muschel(r=.62):
    """Muschelschale, Rücken an der Wand bei y = 0, öffnet sich nach oben"""
    g = np.empty((41, 7, 3))
    for i in range(41):
        w = math.pi * i / 40
        for k in range(7):
            t = k / 6
            rr = r * t * (1 + .05 * abs(math.sin(w * 10)))
            g[i, k] = (rr * math.cos(w), -rr * math.sin(w) * 1.02, .22 * t ** 1.6 + .030 * t * abs(math.sin(w * 10)))
    return [tuch(g, .028)]


# ---------------------------------------------------------------- die drei Brunnen
def augustusbrunnen():
    m, erz, fein = geo.Netz(), geo.Netz(), geo.Netz()
    phi, mitte = -28.5, A((-5.43, 9.89))
    lage = lambda p: np.asarray(p, float) @ dreh(0, 0, phi)[:2, :2].T + mitte
    welt = lambda x, y, z: A((*lage((x, y)), z))
    ecke = lambda h: A([(h, -h), (h, h), (-h, h), (-h, -h)])
    bogen = lambda b, w: [(t * w, b * math.cos(t * math.pi / 2) ** .6) for t in np.linspace(-1, 1, 9)]
    stufe = ausgebuchtet(ecke(5.10), lambda l, i: bogen(.42, 2.5))
    zug(m, lage(stufe), [(.0, 0), (.0, .15), (-.03, .18)], STEIN)
    # Becken: vier vorspringende Eckblöcke, dazwischen geschweifte Wände
    seite = lambda l, i: [(-l + 1.75, 0), (-l + 1.75, -.42), (-1.35, -.42), (-1.15, -.36), (-.95, -.14), (-.70, -.04), (.70, -.04), (.95, -.14), (1.15, -.36), (1.35, -.42), (l - 1.75, -.42), (l - 1.75, 0)]
    rand = ausgebuchtet(ecke(3.62), seite)
    zug(m, lage(rand), [(.16, .18), (.16, .30), (.08, .33), (.17, .37), (.24, .45), (.25, .54), (.19, .64), (.06, .69), (-.05, .73), (-.07, .84), (.01, .90), (.08, .95), (.11, 1.02), (.08, 1.09), (.02, 1.12), (-.42, 1.12), (-.44, .80)], STEIN, False)
    wasser(m, lage(versatz(rand, -.40)), .94)
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        block = A([(1.95, 1.95), (3.60, 1.95), (3.60, 3.60), (1.95, 3.60)]) * (sx, sy)
        block = block if sx * sy > 0 else block[::-1]
        zug(m, lage(block), [(0, 1.10), (0, 1.16), (-.04, 1.18), (-.04, 1.36), (.01, 1.39), (.03, 1.43), (.02, 1.47)], HELL)
    # Pfeiler
    quadrat = lambda h: ausgebuchtet(ecke(h), lambda l, i: [(-l * .62, 0), (-l * .50, -l * .10), (l * .50, -l * .10), (l * .62, 0)])
    zug(m, lage(quadrat(.90)), [(.20, .70), (.20, 1.02), (.10, 1.08), (.12, 1.22), (.13, 1.45), (.08, 1.75), (-.02, 2.05), (-.05, 2.25), (.02, 2.32), (.10, 2.40), (.18, 2.44), (.19, 2.54), (.05, 2.58)], STEIN)
    zug(m, lage(quadrat(.52)), [(.24, 2.56), (.12, 2.66), (.05, 2.85), (.01, 3.10), (-.03, 3.45), (-.05, 3.80), (-.04, 4.08), (.02, 4.16), (.05, 4.22)], HELL)
    zug(m, lage(quadrat(.60)), [(-.04, 4.20), (.02, 4.30), (.14, 4.40), (.24, 4.46), (.27, 4.54), (.22, 4.60), (.02, 4.64), (-.08, 4.72), (-.16, 4.92), (-.19, 5.20), (-.17, 5.34), (-.09, 5.40), (-.07, 5.48), (-.09, 5.50)], HELL)
    for k in range(4):
        w = phi + 90 * k
        r = geo.Rahmen(tuple(mitte + richtung(w, 1.)[:2]), (-math.sin(math.radians(w)), math.cos(math.radians(w))))
        # Schrifttafel aus schmalen Streifen, weil die Wand nach hinten schwingt
        wand = lambda z: np.interp(z, [2.85, 3.10, 3.45, 3.80, 4.08], [.518, .478, .438, .418, .428]) - 1.
        halb = lambda z: np.interp(z, [2.98, 3.10, 3.16, 3.82, 3.90, 3.99, 4.03], [.245, .262, .225, .225, .250, .160, .060])
        streifen = lambda a0, a1, z0, z1, vor, farbe: m.flaeche([r.p(a0(z0), wand(z0) + vor, z0), r.p(a1(z0), wand(z0) + vor, z0), r.p(a1(z1), wand(z1) + vor, z1), r.p(a0(z1), wand(z1) + vor, z1)], farbe)
        stufen = np.unique(np.r_[np.linspace(2.98, 4.03, 15), 3.10, 3.16, 3.82, 3.90, 3.99])
        for z0, z1 in zip(stufen, stufen[1:]):
            streifen(lambda z: -halb(z), halb, z0, z1, .018, GOLD)
        for i in range(8):  # Schriftzeilen, mittig, aus Wörtern
            z, wort = 3.80 - .082 * i, np.random.default_rng(10 * k + i).uniform(.045, .115, 5)
            wort = wort[:np.searchsorted(np.cumsum(wort + .022), .39)]
            x = -(wort + .022).sum() / 2
            for l in wort:
                streifen(lambda z, x=x: x, lambda z, x=x, l=l: x + l, z, z + .034, .022, '#7A5719')
                x += l + .022
        bronze(erz, gedreht(S.loewenkopf(.80), w, (*(mitte + richtung(w, .84)[:2]), 4.44)), strahlen=12)
        bronze(erz, herme(), 1.02, w, (*(mitte + richtung(w, .86)[:2]), 1.02), 14)
        e = w + 45
        for teil in gedreht(volute(.75, .24, .40), e, (*(mitte + richtung(e, .62)[:2]), 2.56)):
            glatt(m, *teil, HELL, 60)
        bronze(erz, S.delfin(1.02), 1., e, (*(mitte + richtung(e, 1.03)[:2]), 2.72), 14)
    bronze(erz, augustus(), 1.40, 12, (*mitte, 5.55))
    for gott, w in ((singold, 45), (brunnenbach, 135), (wertach, 225), (lech, 315)):
        bronze(erz, gott(), 1.24, phi + w, (*(mitte + richtung(phi + w, 4.62)[:2]), 1.47))
    zaun = ausgebuchtet(ecke(4.72), lambda l, i: bogen(.42, 2.3))
    gitter(m, fein, lage(zaun), .18, pfosten=lage(np.concatenate([ecke(4.72), [(s * 2.3, t * 4.72) for s in (1, -1) for t in (1, -1)], [(t * 4.72, s * 2.3) for s in (1, -1) for t in (1, -1)]])))
    return {'Augustusbrunnen': {'Stein': m}, 'Augustusbrunnen_figuren': {'Stein': erz}, 'Augustusbrunnen_fein': {'Stein': fein}}


def merkurbrunnen():
    m, erz, fein = geo.Netz(), geo.Netz(), geo.Netz()
    phi, mitte = -6., A((36.6, -190.8))
    acht = lambda r: vieleck(8, r, phi) + mitte
    zug(m, acht(3.85), [(0, 0), (0, .10), (-.03, .13)], STEIN)
    zug(m, acht(2.95), [(.22, .13), (.22, .27), (.10, .30), (.10, .44), (.02, .47)], ROT, False)
    zug(m, acht(2.80), [(.17, .47), (.13, .52), (.02, .62), (-.02, .74), (.02, .86), (.09, .95), (.10, 1.06), (.02, 1.10), (.06, 1.15), (.08, 1.24), (.05, 1.31), (-.02, 1.33), (-.40, 1.33), (-.42, .9)], ROT, False)
    wasser(m, acht(2.42), 1.12)
    # Pfeiler mit vier Lisenen, unten kräftiger
    def kreuz(r, b, t):
        """Runder Schaft mit vier Vorlagen"""
        aus = []
        for k in range(4):
            w = phi + 90 * k
            aus += [richtung(w, r + t)[:2] + richtung(w + 90, s * b)[:2] for s in (-1, 1)]
            aus += [richtung(w + a, r)[:2] for a in (math.degrees(math.asin(b / r)) + 1, 33, 45, 57, 89 - math.degrees(math.asin(b / r)))]
        return A(aus) + mitte
    zug(m, kreuz(.52, .16, .07), [(.16, .90), (.16, 1.42), (.08, 1.48), (.02, 1.52), (0, 1.56), (0, 1.98), (.05, 2.03), (.12, 2.08), (.13, 2.15), (.04, 2.19)], STEIN)
    zug(m, kreuz(.40, .12, .05), [(.10, 2.17), (.05, 2.25), (.01, 2.34), (0, 2.40), (-.02, 3.18), (.03, 3.22), (.03, 3.28), (.02, 3.34)], HELL)
    zug(m, vieleck(16, .46, phi) + mitte, [(-.04, 3.32), (.06, 3.42), (.16, 3.50), (.19, 3.56), (.18, 3.63), (.08, 3.66), (.02, 3.72), (.02, 3.84), (.07, 3.87), (.07, 3.92)], HELL)
    for k in range(4):
        w = phi + 90 * k
        bronze(erz, gedreht(S.loewenkopf(.62), w, (*(mitte + richtung(w, .44)[:2]), 2.86)), strahlen=12)
        bronze(erz, gedreht(S.loewenkopf(.66), w + 45, (*(mitte + richtung(w + 45, .55)[:2]), 1.74)), strahlen=12)
        bronze(erz, gedreht(adlerkopf(), w + 45, (*(mitte + richtung(w + 45, .60)[:2]), 3.62)), strahlen=12)
    for w in (phi + 180, phi):  # Kartuschen
        for teil in gedreht(kartusche(), w, (*(mitte + richtung(w, .68)[:2]), 3.56)):
            glatt(m, *teil, HELL, 60)
    bronze(erz, merkur(), 1.18, 190, (*mitte, 3.96))
    zaun = vieleck(8, 3.56, phi) + mitte
    gitter(m, fein, zaun, .13, pfosten=zaun)
    return {'Merkurbrunnen': {'Stein': m}, 'Merkurbrunnen_figuren': {'Stein': erz}, 'Merkurbrunnen_fein': {'Stein': fein}}


def adlerkopf():
    """Adlerkopf als Wasserspeier"""
    t = [schlauch([(0, .06, -.02), (0, -.08, .02), (0, -.20, .04)], [.075, .070, .060], 9, 10), kugel((0, -.21, .050), (.056, .066, .054)),
         schlauch([(0, -.25, .060), (0, -.33, .062), (0, -.375, .020), (0, -.370, -.020)], [.036, .030, .018, .003], 12, 8), schlauch([(0, -.24, .015), (0, -.31, -.010)], [.026, .008], 6, 7)]
    t += [kugel((.040 * x, -.235, .078), (.014, .020, .010)) for x in (1, -1)]
    federn = [blatt((.066 * math.cos(w), -.10 + .05 * r, .03 + .066 * math.sin(w)), (.25 * math.cos(w), 1, .25 * math.sin(w)), (math.cos(w), 0, math.sin(w)), .11, .055, .010) for r in range(3) for w in np.arange(0, 6.28, .8) + .4 * r]
    return [S.vereinfachen(*S.verschmelzen(t, .008, 2), 800)] + federn


def kartusche():
    """Geschweiftes Schild mit gerolltem Rand"""
    rand = S.kurve([(0, 0, .34), (.17, 0, .37), (.30, 0, .26), (.24, 0, .10), (.30, 0, -.06), (.20, 0, -.24), (.05, 0, -.30), (0, 0, -.40), (-.05, 0, -.30), (-.20, 0, -.24), (-.30, 0, -.06), (-.24, 0, .10), (-.30, 0, .26), (-.17, 0, .37), (0, 0, .34)], 48)[:-1]
    schild = S.huelle([rand * s + (0, y, 0) for s, y in ((.90, .10), (1, .02), (.93, -.05), (.60, -.085))])
    wulst = schlauch(np.r_[rand, rand[:1]] + (0, -.02, 0), [.034, .046, .030, .046, .034, .046, .030, .046, .034], 60, 7)
    return [schild, wulst] + [schlauch([(x * a, y, z) for a, y, z in ((.25, -.02, .28), (.34, -.05, .30), (.36, -.06, .20), (.29, -.06, .20))], [.030, .040, .032, .015], 12, 7) for x in (1, -1)]


def herkulesbrunnen():
    m, erz, fein = geo.Netz(), geo.Netz(), geo.Netz()
    mitte = A((113.55, -434.15))
    lang, kurz = (106, 226, 346), (46, 166, 286)
    winkel = [46, 106, 166, 226, 286, 346]
    sechs = lambda k, l: seiten([k if w in kurz else l for w in winkel], winkel)
    # Stufen: vor den drei langen Seiten springen sie zurück
    def rueck(l, i):
        return [(-l * .42, 0), (-l * .36, -.42), (l * .36, -.42), (l * .42, 0)] if winkel[i] in lang else []
    for i in range(3):
        u = ausgebuchtet(sechs(5.25 - .36 * i, 5.55 - .36 * i), rueck)
        zug(m, u + mitte, [(0, -.0 if i == 0 else .19 * i - .02), (0, .19 * (i + 1) - .03), (-.03, .19 * (i + 1))], STEIN)
    becken = sechs(3.72, 3.22) + mitte
    zug(m, becken, [(.22, .57), (.22, .69), (.14, .72), (.23, .77), (.29, .86), (.30, .98), (.25, 1.12), (.12, 1.22), (.00, 1.27), (-.02, 1.32), (.05, 1.38), (.10, 1.45), (.09, 1.54), (.03, 1.59), (-.03, 1.60), (-.50, 1.60), (-.52, 1.1)], STEIN, False)
    wasser(m, versatz(becken, -.48), 1.36)
    pf = lambda k, l: sechs(k, l) + mitte  # Pfeiler: drei breite und drei schmale Seiten
    zug(m, pf(1.32, .98), [(.08, 1.0), (.08, 1.50), (.02, 1.58), (.06, 1.64), (.05, 1.74), (-.04, 1.78)], STEIN)
    zug(m, pf(1.02, .74), [(.10, 1.76), (.03, 1.86), (0, 1.92), (0, 3.02), (.05, 3.08), (.04, 3.14), (.12, 3.24), (.20, 3.32), (.21, 3.42), (.05, 3.47)], STEIN)
    zug(m, pf(.74, .54), [(.12, 3.45), (.05, 3.56), (.01, 3.64), (0, 3.70), (-.01, 4.72), (.03, 4.78), (.03, 4.86), (.12, 4.98), (.21, 5.06), (.23, 5.14), (.21, 5.20), (.04, 5.24), (.01, 5.32), (.01, 5.46), (.05, 5.50), (.05, 5.58)], HELL)
    for k, w in enumerate(lang):
        r = geo.Rahmen((mitte[0] + math.cos(math.radians(w)) * .54, mitte[1] + math.sin(math.radians(w)) * .54), (-math.sin(math.radians(w)), math.cos(math.radians(w))))
        relief(m, r, .30, 3.80, 4.66, k)
        geo.quader(m, r, -.36, .36, .0, .025, 3.74, 4.72, HELL)
        r2 = geo.Rahmen((mitte[0] + math.cos(math.radians(w)) * .74, mitte[1] + math.sin(math.radians(w)) * .74), (-math.sin(math.radians(w)), math.cos(math.radians(w))))
        geo.quader(m, r2, -.42, .42, 0, .012, 3.06, 3.20, '#3A4540')
        bronze(erz, gedreht(S.loewenkopf(.72), w, (*(mitte + richtung(w, .66)[:2]), 4.98)), strahlen=12)
        bronze(erz, gans(), 1.0, w, (*(mitte + richtung(w, 1.00)[:2]), 1.78), 14)
    for k, w in enumerate(kurz):
        for teil in gedreht(volute(1.30, .44, .62), w, (*(mitte + richtung(w, .98)[:2]), 1.76)):
            glatt(m, *teil, STEIN, 60)
        bronze(erz, gedreht(muschel(.74), w, (*(mitte + richtung(w, .94)[:2]), 3.00)), strahlen=12)
        bronze(erz, S.delfin(.82), 1., w + 26, (*(mitte + richtung(w + 26, 1.36)[:2]), 1.62), 14)
        bronze(erz, S.delfin(.82), 1., w - 26, (*(mitte + richtung(w - 26, 1.36)[:2]), 1.62), 14)
        bronze(erz, najade(k), 1.10, w, (*(mitte + richtung(w, 1.12)[:2]), 3.50))
    bronze(erz, herkules(), 1.44, 106, (*mitte, 5.62))
    return {'Herkulesbrunnen': {'Stein': m}, 'Herkulesbrunnen_figuren': {'Stein': erz}, 'Herkulesbrunnen_fein': {'Stein': fein}}


def relief(m, r, b, z0, z1, seed):
    """Vergoldete Tafel mit Figurengedränge"""
    nx, nz = 26, 38
    x, z = np.meshgrid(np.linspace(-b, b, nx), np.linspace(z0, z1, nz), indexing='ij')
    g, h = np.random.default_rng(seed + 40), np.zeros((nx, nz))
    for _ in range(9):  # Gestalten: Kopf, Leib, Glieder
        cx, cz, s = g.uniform(-b * .78, b * .78), z0 + (z1 - z0) * g.uniform(.12, .78), g.uniform(.75, 1.15)
        neigung = g.uniform(-.5, .5)
        for dx, dz, sx, sz, hoch in ((0, .10, .024, .026, 1.), (0, 0, .034, .060, .9), (.05, .02, .045, .014, .6), (-.03, -.09, .017, .050, .7), (.03, -.09, .017, .050, .7)):
            px, pz = cx + s * (dx + neigung * dz), cz + s * (dz - neigung * dx)
            h = np.maximum(h, hoch * np.exp(-((x - px) / (sx * s)) ** 2 - ((z - pz) / (sz * s)) ** 2))
    rand = np.minimum(np.minimum(x + b, b - x), np.minimum(z - z0, z1 - z)) < .022
    h = np.where(rand, .8, h)
    v = A([[r.p(x[i, k], .030 + .035 * h[i, k], z[i, k]) for k in range(nz)] for i in range(nx)]).reshape(-1, 3)
    f = [((i + 1) * nz + k, (i + 1) * nz + k + 1, i * nz + k + 1, i * nz + k) for i in range(nx - 1) for k in range(nz - 1)]
    dunkel, hell = A(geo.hexrgb('#6E4C18')), A(geo.hexrgb('#E0AC44'))
    glatt(m, v, S._drei(f), dunkel + (hell - dunkel) * (h.reshape(-1, 1) ** .7), 80)


def gans():
    """Gans mit ausgebreiteten Flügeln, Wasserspeier"""
    t = [kugel((0, -.24, .30), (.13, .17, .20), dreh(18)), schlauch([(0, -.30, .42), (0, -.40, .58), (0, -.34, .74), (0, -.40, .84), (0, -.50, .82)], [.075, .048, .040, .044, .030], 18, 9),
         schlauch([(0, -.49, .825), (0, -.56, .800), (0, -.59, .790)], [.024, .020, .006], 6, 7, 1.4), schlauch([(0, -.12, .20), (0, .0, .10), (0, .02, .02)], [.10, .06, .03], 9, 8, 1.4)]
    for x in (1, -1):
        t += [schlauch([(.06 * x, -.25, .16), (.065 * x, -.27, .02)], [.020, .016], 5, 6)] + S.kralle((.065 * x, -.29, .012), (.2 * x, -1, 0), (0, 0, 1), .022, 3, .05)
    aus = [S.vereinfachen(*S.verschmelzen(t, .010, 2), 1500)]
    for x in (1, -1):
        aus += S.fluegel((.09 * x, -.22, .40), (.85 * x, .10, .55), (.45 * x, .15, -1), (.1 * x, -1, .1), .36, .34, 8, .007)
    return aus


if __name__ == '__main__' and '--' in sys.argv:
    ziel, *nur = sys.argv[sys.argv.index('--') + 1:]
    for name, bau in (('augustusbrunnen', augustusbrunnen), ('merkurbrunnen', merkurbrunnen), ('herkulesbrunnen', herkulesbrunnen)):
        if not nur or name in nur:
            print(name, geo.schreibe_glb(os.path.join(ziel, name + '.glb'), bau(), 1000), 'Dreiecke')
