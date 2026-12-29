"""Autos: python autos.py ../assets/fahrzeuge [modell …]
Jedes Modell ist eine eigene .glb mit den Knoten Karosserie (Material Lack nimmt im Spiel die Wagenfarbe an, Glas ist
durchsichtig), Innenraum und Rad, dazu bei der Limousine das Taxischild.
x = rechts, y = vorn (in Godot -Z), z = oben, alles in Metern, Nullpunkt auf der Straße unter der Wagenmitte.
Länge, Höhe, Achsen, Radgröße und Fahrersitz stehen auch in scripts/car.gd, der Selbsttest vergleicht beide.
Alle Formen sind frei erfunden, ohne Marken und Embleme."""
import sys
from shapely import affinity
from blech import *
from geo import schreibe_glb


class Wagen:
    """Karosserie aus Unterbau (u), Kabine (k), Haube mit Heckdeckel und Dach. Formen auf dem Blech sammeln die Listen
    unten, oben, deckel und dach, Abdeckungen der Scheinwerfer glaeser, freie Anbauteile der rechten Seite netze, was es
    nur einmal gibt mitte, was man durch die Scheiben sieht innen."""

    def __init__(w, L, B, radstand, ueberhang, r, reifen, breite, bug, heck, sohle, schulter, kehle, haube, form=(2.6, 3.), taille=(.05, .04),
                 lauf=.05, flanke=.012, bauch=.10, sicke=None, mitte=0., zeilen=(.15, .3, .45, .6, .75, .88), ecken=(.04, .04)):
        w.L, w.B, w.r, w.reifen, w.R, w.einzug, w.zeilen = L, B, r, reifen, r + lauf, .025, zeilen
        w.va, w.ha = L / 2 - ueberhang, L / 2 - ueberhang - radstand  # Vorder- und Hinterachse
        b, v, h = kurve(breite), kurve(bug), kurve(heck)
        yv, yh = w.va + w.R + ecken[0], w.ha - w.R - ecken[1]  # hier endet die gerade Seite, davor und dahinter runden sich die Ecken
        w.sicke = kurve(sicke) if sicke else None

        def beule(y, z):
            """Die Kotflügel wölben sich über den Rädern vor, die Sicke ist ein Knick entlang der Seite"""
            d = np.minimum(np.hypot(y - w.va, z - r), np.hypot(y - w.ha, z - r)) - w.R
            aus = flanke * np.exp(-(np.maximum(d, 0) / bauch) ** 2)
            return aus + .16 * np.maximum(.07 - np.abs(z - w.sicke(y)), 0) if sicke else aus
        s, o, k = kurve(sohle), kurve(schulter), kurve(kehle)
        w.schulter = o
        w.u = u = Schale(lambda z: B / 2 + b(z), lambda z: L / 2 + v(z), lambda z: -L / 2 + h(z), lambda z: yv + 0 * z, lambda z: yh + 0 * z, form,
                         lambda t: s(u.y(t)), lambda t: o(u.y(t)), lambda t: k(u.y(t)), .55, taille, mitte, beule)
        w.haube = Deckel(u, kurve(haube))
        w.netze, w.mitte, w.innen = {'Lack': Netz(), 'Stein': Netz(), 'Glas': Netz()}, Netz(), Netz()
        w.unten, w.oben, w.deckel, w.dach, w.glaeser, w.schilder, w.extra = [], [], [], [], [], [], {}
        w.k = None
        w.tuer = None  # die Tür, die im Spiel aufgeht, siehe hintertuer und vordertuer
        w.an_tuer = []  # was frei an der vorderen Tür sitzt: (Netz, erste Ecke, letzte Ecke)

    def kabine(w, breite, front, heck, dach, kehle, woelbung, tief=(.34, .26), form=(2.3, 2.8), zeilen=(.25, .5, .75), grund=('Lack', LACK)):
        """dach und kehle hängen von der Stelle im Umlauf ab: 0 = vorn Mitte, 1 = A-Säule, 2 = C-Säule, 3 = hinten Mitte"""
        f, h, b = kurve(front), kurve(heck), kurve(breite)
        zb = float(w.schulter(0))
        w.k = k = Schale(b, f, h, lambda z: f(z) - tief[0], lambda z: h(z) + tief[1], form, lambda t: w.schulter(k.lage(t, zb)[1]) - .05, kurve(dach), kurve(kehle), zb + .2, w.u.taille, w.u.mitte)
        w.dachdeckel, w.kzeilen, w.grund = Deckel(k, kurve(woelbung)), zeilen, grund

    # -------------------------------- Formen auf dem Blech
    def streifen(w, z0, z1, farbe, stoff='Stein', hoch=0., k=None):
        """Waagerechter Streifen um den ganzen Wagen, z0 und z1 fest oder als [(s, z), …]"""
        k = k or w.u
        s = np.linspace(0, k.ende, 50)
        a, b = (kurve(z if isinstance(z, list) else [(0, z)])(s) for z in (z0, z1))
        return Teil(Polygon([*zip(s, a), *zip(s[::-1], b[::-1])]), farbe, stoff, hoch)

    def linie(w, *linien, k=None, breite=.006, farbe=FUGE):
        """Fugen und Zierleisten aus der Seitenansicht [(y, z), …]"""
        (w.oben if k else w.unten).extend(Teil(strich((k or w.u).seite(l), breite), farbe) for l in linien)

    def griff(w, y, z, laenge=.17, farbe=None):
        """Türgriff vor einer flachen Mulde"""
        s = w.u.seite([(y, z)])[0][0]
        kasten = lambda a, b, c, d, r: rund([(s + a, z + c), (s + b, z + c), (s + b, z + d), (s + a, z + d)], r, 2)
        w.unten.append(Teil(kasten(-laenge * .40, laenge * .28, -.030, .020, .018), LACK, 'Lack', -.012))
        w.unten.append(Teil(kasten(-laenge / 2, laenge / 2, -.010, .012, .010), farbe or LACK, 'Stein' if farbe else 'Lack', .024))

    def leuchte(w, form, *felder, rahmen=FUGE, farbe=REFLEKTOR, saum=.004, tief=.05):
        """Vorn (farbe REFLEKTOR) ein vertieftes Gehäuse unter klarem Glas, runde Felder in LICHT werden Linsen. Hinten farbiges Glas.
        Felder: (Form, Farbe)"""
        w.unten.append(Teil(form.buffer(saum, quad_segs=3), rahmen, hoch=.004 if rahmen == CHROM else 0.))
        if farbe != REFLEKTOR:
            w.unten += [Teil(form, farbe, hoch=.003)] + [Teil(f & form, c, hoch=.003) for f, c in felder]
            return
        w.unten.append(Teil(form, farbe, hoch=-tief, rand=RAHMEN))
        w.glaeser.append(form)
        for f, c in felder:
            s0, z0, s1, z1 = f.bounds
            if c != LICHT or f.area < .7 * (s1 - s0) * (z1 - z0):  # Blinker füllen eine Ecke des Gehäuses
                w.unten.append(Teil(f & form, c, hoch=-tief))
                continue
            r = min(s1 - s0, z1 - z0) / 2
            q = np.array([((s0 + s1) / 2, (z0 + z1) / 2)])
            (x, y, z), n = w.u.punkt(q)[0], w.u.normale(q)[0]
            y -= r * abs(n[0] / n[1]) + .010  # die Linse schaut geradeaus, das Glas darüber liegt schräg
            m = w.netze['Stein']
            drehteil(m, (x, y, z), 'y', [(-.05, r * 1.0), (-.004, r), (0, r * .94), (-.008, r * .80)], CHROM, 20)
            drehteil(m, (x, y, z), 'y', [(-.012, r * .82), (-.004, r * .62), (.001, r * .32), (.002, .0005)], LICHT, 16)

    def grill(w, form, streben=(), tief=.03, farbe=GRILL, strebe=PLASTIK, dick=.014):
        """Kühleröffnung mit waagerechten Streben in den Höhen streben, dahinter zeichnet der Shader ein Gitter"""
        w.unten.append(Teil(form, farbe, hoch=-tief))
        w.unten += [Teil(shapely.box(-1, z, 9, z + dick) & form, strebe, hoch=-tief / 3) for z in streben]

    def frontscheibe(w, unten, oben, saum=.022, rahmen=RAHMEN):
        """unten und oben: (x am Rand, z). Der dunkle Rand reicht bis unter die Haube"""
        (xu, zu), (xo, zo) = unten, oben
        w.front = zu, zo
        w.a_saeule = lambda z: w.k.vorn([(xu + (xo - xu) * (z - zu) / (zo - zu), z)])[0][0]
        p = Polygon(w.k.vorn([(0, zu - .12), (xu + .02, zu - .12), (xu, zu), (xo, zo), (0, zo + .012)]))
        w.oben.append(Teil(p, rahmen))
        ganz = shapely.union_all([p, affinity.scale(p, -1, 1, origin=(0, 0))])
        w.oben.append(Teil(ganz.buffer(-saum - .04).buffer(.04, quad_segs=4) & shapely.box(0, zu, 9, 9), GLAS, 'Glas'))

        def auf(x, z):  # Stelle knapp vor der Scheibe
            q = np.array(w.k.vorn([(abs(x), z)]))
            p = (w.k.punkt(q) + w.k.normale(q) * .012)[0]
            return p * (math.copysign(1, x), 1, 1)
        for a, b in ((-.80, .05), (-.04, .78)):  # Scheibenwischer in Ruhe, beide liegen nach links
            blatt = [auf(xu * (a + (b - a) * f), zu + .020 + .030 * f) for f in np.linspace(0, 1, 6)]
            rohr(w.mitte, blatt, .007, RAHMEN, 4)
            rohr(w.mitte, [auf(xu * b, zu - .02) + (0, .01, .01), *(p + (0, .012, .012) for p in blatt[5:2:-1])], .006, RAHMEN, 4)

    def seitenband(w, hinten, unten=.035, oben=.02, saeule=.055, ecke=.035):
        """Bereich der Seitenscheiben: von der A-Säule bis zur Linie hinten [(y, z), …], über dem Unterbau, unter dem Dach"""
        k = w.k
        z = np.linspace(float(k.unten(1.5)) - .1, float(k.oben(1.5)) + .05, 24)
        links, rechts = [(w.a_saeule(a) + saeule, a) for a in z], k.seite(hinten)
        s = np.linspace(0, k.ende, 80)
        t = np.interp(s, k.S, k.T)
        u, o = k.unten(t) + .05 + unten, k.oben(t) - k.kehle(t) * math.sin(BIEGUNG) - oben
        band = Polygon([*zip(s, u), *zip(s[::-1], o[::-1])]) & Polygon([*links, (9, z[-1]), (9, z[0])]) & Polygon([(0, 0), (rechts[0][0], 0), *rechts, (rechts[-1][0], 4), (0, 4)])
        return rund(band, ecke, 3)

    def seitenscheiben(w, band, *saeulen, saum=.012, rahmen=RAHMEN, zier=None, dunkel=-9.):
        """saeulen: (Linie [(y, z), …], Breite). Hinter der Stelle dunkel sind die Scheiben getönt"""
        if zier:
            w.oben.append(Teil(band.buffer(.013, quad_segs=2), zier))
        w.oben.append(Teil(band, rahmen))
        for g in shapely.get_parts(shapely.difference(band.buffer(-saum), shapely.union_all([strich(w.k.seite(l), b) for l, b in saeulen]))):
            f = rund(g, .012, 2)
            y = float(np.interp(f.centroid.x, w.k.S, w.k.y(w.k.T)))
            w.oben.append(Teil(f, GETOENT if y < dunkel else GLAS, 'Glas'))

    def heckscheibe(w, unten, oben, saum=.02, rahmen=RAHMEN, ecke=.05, wischer=False, glas=GLAS):
        (xu, zu), (xo, zo) = unten, oben
        e = w.k.ende
        p = Polygon(w.k.hinten([(0, zu), (xu, zu + .004), (xo, zo), (0, zo + .008)]))
        p = rund(shapely.union_all([p, affinity.scale(p, -1, 1, origin=(e, 0))]), ecke, 3)
        halb = shapely.box(0, 0, e, 9)
        w.oben += [Teil(p & halb, rahmen), Teil(p.buffer(-saum) & halb, glas, 'Glas')]
        if wischer:
            q = np.array([(e - .30 * f, zu + .045 + .02 * f) for f in np.linspace(0, 1, 5)])
            rohr(w.netze['Stein'], w.k.punkt(q) + w.k.normale(q) * .014, .007, RAHMEN, 4)
            drehteil(w.mitte, w.k.punkt(q[:1])[0] + (0, .01, -.004), 'y', [(-.035, .001), (-.03, .017), (0, .022)], RAHMEN, 10)

    # -------------------------------- Anbauteile
    def spiegel(w, y, z, farbe=None, x=None, halb=(.095, .055, .066)):
        x = x or w.B / 2 - .03
        vorher = {s: len(n.v) for s, n in w.netze.items()}
        rohr(w.netze['Stein'], [(x - .09, y + .02, z - .05), (x + .06, y, z)], .017, RAHMEN, 6, deckel=False)
        m = x + .03 + halb[0], y, z + .035
        kissen(w.netze['Stein' if farbe else 'Lack'], m, halb, farbe or LACK, .62, 14, 8, dreh=-8)
        for d, f, vor in ((.90, RAHMEN, .001), (.80, SPIEGEL, .004)):
            r = [(m[0] + halb[0] * d * np.sign(c) * abs(c) ** .5, y - halb[1] * 1.01 - vor - c * halb[0] * .13, m[2] + halb[2] * d * np.sign(s) * abs(s) ** .5) for c, s in ((math.cos(a), math.sin(a)) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False))]
            hinzu(w.netze['Glas' if f == SPIEGEL else 'Stein'], [[r[0], r[i], r[i + 1]] for i in range(1, 15)], [[(0, -1, 0)] * 3] * 14, f)
        w.an_tuer += [(s, y, vorher[s], len(n.v)) for s, n in w.netze.items() if len(n.v) > vorher[s]]

    def kennzeichen(w, z, hinten=False, y=None):
        """Schild mit blauem Streifen, die Schrift setzt car.gd davor. Ohne y liegt es dicht auf dem Blech"""
        m, v = w.mitte, -1 if hinten else 1
        if y is None:
            q = np.array([(w.u.ende if hinten else 0., h) for h in np.linspace(z - .07, z + .07, 8)])
            y = round(v * (np.max(v * w.u.punkt(q)[:, 1]) + .012), 3)
        w.schilder.append((y, z))

        def tafel(x0, x1, h, vor, farbe):
            viereck(m, (x0, y + v * vor, z - h), (x1, y + v * vor, z - h), (x1, y + v * vor, z + h), (x0, y + v * vor, z + h), (0, v, 0), farbe)
        tafel(-.268, .268, .063, 0, RAHMEN)
        viereck(m, *((x, y - v * .06, z + h) for x, h in ((-.268, -.063), (.268, -.063), (.268, .063), (-.268, .063))), (0, -v, 0), GUMMI)
        tafel(-.26, .26, .055, .004, SCHILD)
        tafel(v * .218, v * .26, .055, .006, EURO)
        for oben, farbe in ((-.021, SIEGEL), (.021, PLAKETTE))[:1 + hinten]:  # zwischen Ort und Buchstaben
            r = [(v * .113 + .0175 * math.cos(a), y + v * .007, z + oben + .0175 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 13)]
            hinzu(m, [[r[0], r[i], r[i + 1]] for i in range(1, 11)], [[(0, v, 0)] * 3] * 10, farbe)
        for x in (-.268, .268):
            viereck(m, (x, y, z - .063), (x, y - v * .06, z - .063), (x, y - v * .06, z + .063), (x, y, z + .063), (x, 0, 0), RAHMEN)
        for h in (-.063, .063):
            viereck(m, (-.268, y, z + h), (.268, y, z + h), (.268, y - v * .06, z + h), (-.268, y - v * .06, z + h), (0, 0, h), RAHMEN)

    def reling(w, y0, y1, hoch=.045, farbe=PLASTIK, innen=.03):
        """Dachreling: Leiste auf zwei Füßen"""
        y = np.linspace(y0, y1, 6)
        x = np.interp(y, w.dachdeckel.y, w.dachdeckel.x) - innen
        z = w.dachdeckel.hoehe(x, y)
        p = np.stack([x, y, z + hoch], 1)
        p[[0, -1], 2] = z[[0, -1]]
        p = np.insert(p, [1, 5], [(x[0], y0 + (y1 - y0) * .05, z[0] + hoch), (x[-1], y1 - (y1 - y0) * .05, z[-1] + hoch)], 0)
        rohr(w.netze['Stein'], p, .015, farbe, 6, deckel=False)

    def antenne(w, y):
        """Haifischflosse auf dem Dach"""
        z = float(w.dachdeckel.hoehe(np.array([0.]), np.array([y]))[0]) - .004
        P = [[(b * s, y + a, z + h) for b, s, a, h in ((.024, -1, t, 0), (.016 * (1 - q), -1, t - q * .035, .055 * q), (.016 * (1 - q), 1, t - q * .035, .055 * q), (.024, 1, t, 0))]
             for t, q in ((.07, .02), (.03, .35), (-.02, .8), (-.06, 1.), (-.075, .95))]
        gitter(w.mitte, P, RAHMEN)
        viereck(w.mitte, *P[-1], (0, -1, 0), RAHMEN)

    # -------------------------------- Innenraum
    def cockpit(w, y, z, hinten=None, x=.36, bezug=STOFF, ablage=None, wand=None, pult=True):
        """Sitze, Armaturenbrett und Lenkrad. y und z: Mitte des Sitzkissens vorn, hinten: dasselbe Maß längs für die Rückbank,
        ablage: (y, z) der Kante über der Rückbank, wand: Trennwand an dieser Stelle. Der Fahrer sitzt links."""
        m, k = w.innen, w.k
        w.sitz = -x, y, z

        def sitz(x, y, halb, stuetzen, hoch=.31):
            kissen(m, (x, y, z), (halb, .27, .10), bezug, .5, 14, 5, kipp=6)
            kissen(m, (x, y - .31, z + .10 + hoch * .58), (halb - .01, .08, hoch), bezug, .5, 14, 6, kipp=-15)
            for d in stuetzen:
                kissen(m, (x + d, y - .43, z + .27 + hoch * 1.12), (.12, .045, .08), bezug, .6, 10, 5, kipp=-12)
                for b in (-.05, .05):
                    rohr(m, [(x + d + b, y - .39, z + .10 + hoch), (x + d + b, y - .43, z + .24 + hoch)], .006, RAHMEN, 5, deckel=False)
        for v in (-1, 1):
            sitz(v * x, y, .25, (0,))
        if hinten is not None:
            sitz(0, hinten, x + .27, (-x, x), .29)
        if ablage:
            sx, sy = k._schnitt(ablage[1] + .04)  # der Umriss der Kabine, sonst stechen die Ecken durchs Blech
            platte = Polygon([*zip(sx, sy), *zip(-sx[::-1], sy[::-1])]).buffer(0).buffer(-.05) & shapely.box(-2, -9, 2, ablage[0])
            r = [(*p, ablage[1]) for p in shapely.get_coordinates(shapely.simplify(platte, .01).exterior)[:-1]]
            hinzu(m, [[r[0], r[i], r[i + 1]] for i in range(1, len(r) - 1)], [[(0, 0, 1)] * 3] * (len(r) - 2), INNEN)
            b = max(p[0] for p in r)
            viereck(m, (-b, ablage[0], ablage[1]), (b, ablage[0], ablage[1]), (b, ablage[0] - .02, .25), (-b, ablage[0] - .02, .25), (0, 1, 0), INNEN)
        if wand is not None:
            dach, r = float(k.oben(1.5)) - .02, .16  # oben rund wie das Dach
            zs = np.r_[.3, .8, w.schulter(0) - .01, w.schulter(0) + .01, 1.5, dach - r * np.cos(np.linspace(0, 1.4, 5))]
            b = [float(k.breite(q) if q > w.schulter(0) else w.B / 2 - .04) - .03 - r + math.sqrt(max(r * r - max(q - dach + r, 0) ** 2, 0)) for q in zs]
            for i in range(len(zs) - 1):
                viereck(m, (-b[i], wand, zs[i]), (b[i], wand, zs[i]), (b[i + 1], wand, zs[i + 1]), (-b[i + 1], wand, zs[i + 1]), (0, 1, 0), INNEN)
        # Armaturenbrett: Querschnitt von der Scheibe bis zum Fußraum, folgt vorn der gewölbten Scheibe
        zu = w.front[0] - .015
        kante, wulst = y + .49, zu - .03
        rand = float(k.breite(zu)) - .03
        P = []
        for a in np.linspace(-1, 1, 13):
            q = np.array(k.vorn([(abs(a) * rand * .93, zu + .01)]))
            vor = float(k.punkt(q)[0, 1]) - .02
            huegel = .045 * math.exp(-((a * rand + x) / .17) ** 2)  # Haube über den Instrumenten
            bug = kante - .05 * (1 - a * a)
            P.append([(a * rand, *p) for p in ((max(vor, bug + .05), zu), ((max(vor, bug) + bug) / 2, zu + .012 + huegel * .5), (bug + .03, wulst + .035 + huegel), (bug, wulst + .01 + huegel * .8),
                                                (bug + .015, wulst - .05), (bug + .05, wulst - .20), (bug + .16, wulst - .34), (bug + .22, .25))])
        gitter(m, P, INNEN)
        if pult:
            kasten(m, (0, y + .06, z - .02), (.07, .44, .12), INNEN)
            rohr(m, [(0, y + .22, z + .08), (0, y + .20, z + .20)], .009, CHROM, 5, deckel=False)
            kissen(m, (0, y + .20, z + .21), (.022, .022, .028), GUMMI, .8, 8, 4)
        # Lenkrad links, so wie die Spielfigur es greift
        ly, lz = y + .35, z + .38
        ring_ = [(-x + .175 * math.cos(q), ly + .175 * math.sin(q) * .42, lz + .175 * math.sin(q) * .91) for q in np.linspace(0, 2 * math.pi, 20, endpoint=False)]
        rohr(m, ring_, .014, GUMMI, 6, zu=True)
        for q in (math.radians(195), math.radians(-15), math.radians(270)):
            rohr(m, [(-x, ly + .01, lz), (-x + .17 * math.cos(q), ly + .17 * math.sin(q) * .42, lz + .17 * math.sin(q) * .91)], .013, INNEN, 5, deckel=False)
        kissen(m, (-x, ly, lz), (.055, .025, .05), INNEN, .6, 10, 5, kipp=-25)
        rohr(m, [(-x, ly, lz), (-x, ly + .22, lz - .09)], .028, INNEN, 6, deckel=False)

    def innenspiegel(w):
        z = w.front[1] - .07
        y = float(w.k.vorn_(z)) - .05
        kissen(w.innen, (0, y, z), (.11, .016, .032), RAHMEN, .55, 12, 5, kipp=10)
        viereck(w.innen, *((a, y - .017, z + b) for a, b in ((-.098, -.022), (.098, -.022), (.098, .022), (-.098, .022))), (0, -1, 0), REFLEKTOR)
        rohr(w.innen, [(0, y, z), (0, y + .045, z + .04)], .008, RAHMEN, 5, deckel=False)

    # -------------------------------- Türen, die aufgehen
    SIMS = .5  # erst ab hier nach außen geht der Sims mit auf, weiter innen liegt er unter der Frontscheibe
    # Je Modell geht ein Paar auf, die linke entsteht wie alles andere durch Spiegeln. Wo sie sitzt, steht auch in car.gd (door).
    def hintertuer(w, x, fuge, saeule, teiler, band):
        """Hintere Tür: x = Scharnier seitlich, fuge = ihre Fuge am Unterbau von vorn unten nach hinten oben [(y, z), …],
        saeule = B-Säule, teiler = Steg im hinteren Fenster. An der Kabine gilt hinten, was von Fuge und Teiler weiter vorn liegt"""
        hoch, laengs = zip(*sorted((z, y) for y, z in fuge[2:]))
        zz = np.linspace(fuge[-2][1], teiler[-1][1], 24)
        yy = np.maximum(np.interp(zz, hoch, laengs), np.interp(zz, *zip(*[(z, y) for y, z in teiler])))
        w.tuer = x, [(fuge[0][0], fuge[-1][1]), *fuge], saeule, list(zip(yy, zz)), band, None

    def vordertuer(w, x, fuge, saeule=None, band=None, blech=None):
        """Vordere Tür: x = Scharnier seitlich, fuge = ihre ganze Fuge von vorn oben über unten nach hinten oben, saeule = Linie
        dahinter an der Kabine. Vorn endet sie an der Kabine über der Fuge, das Glas davor bleibt als Ausstellfenster stehen.
        blech = (vorn, hinten): So weit reicht hinter dem Fenster noch Blech der Tür"""
        if w.k:
            y = float(np.interp(w.schulter(fuge[0][0]), *zip(*sorted((z, y) for y, z in fuge[:3]))))
            vorn = [(y, saeule[0][1]), (y, saeule[-1][1])]
            # Innenverkleidung der A-Säule, denn bei offener Tür sähe man vom Heck aus nur noch die Kante des dünnen Blechs
            q = np.array([(w.a_saeule(z) + .03, z) for z in np.linspace(w.front[0] - .03, w.front[1] + .01, 6)])
            for v in (-1, 1):
                rohr(w.innen, (w.k.punkt(q) - w.k.normale(q) * .03) * (v, 1, 1), .026, INNEN, 6, deckel=False)
        w.tuer = x, fuge, vorn if w.k else None, saeule, band, blech

    def scharnier(w):
        """Drehachse der Tür (x, z wie im Spiel): an ihrer vordersten Stelle"""
        return w.tuer[0], -max(y for y, z in w.tuer[1])

    def kanten(w):
        """Vorder- und Hinterkante der Tür in der Seitenansicht: je (Höhen, Stellen längs)"""
        fuge = w.tuer[1]
        tief = [z for y, z in fuge]
        a, b = tief.index(min(tief)), len(tief) - 1 - tief[::-1].index(min(tief))
        return [tuple(zip(*sorted((z, y) for y, z in l))) for l in (fuge[:a + 1], fuge[b:])]

    def tuerfelder(w, spalten):
        """Die Tür auf Unterbau, Kabine und dem Sims dazwischen (er gehört zur Haube), je mit dem Scharnier"""
        _, fuge, vorn, hinten, band, blech = w.tuer
        k, scharnier = w.k, w.scharnier()
        unten, oben = Polygon(w.u.seite(fuge)), None
        for y in (w.va, w.ha):  # wo sie bis in einen Radlauf reicht, bleiben dessen Rand und Auskleidung stehen
            if unten.intersects(Polygon(w.u.seite(kreis(y, w.r, w.R, 9)))):
                unten = unten - Polygon(w.u.seite(kreis(y, w.r, w.R + .012, 9)))
        if k:
            s = np.linspace(0, k.ende, 80)  # wie beim Fensterband
            t = np.interp(s, k.S, k.T)
            guertel = Polygon([*zip(s, k.unten(t) - .1), *zip(s[::-1], (k.unten(t) + .1)[::-1])])  # unter dem Fensterband
            # oben endet die Tür knapp außerhalb der Zierleiste, darüber bleiben Dach und C-Säule stehen
            flaechen = [guertel, band.buffer(.016, quad_segs=2)]
            if blech:
                a, b = (k.seite([(y, 1.2)])[0][0] for y in blech)
                hoehe = band.intersection(LineString([(a, 0), (a, 9)])).bounds[3] + .016
                flaechen.append(shapely.box(a, float(np.min(k.unten(t))), b, hoehe))
            oben = Polygon([*k.seite(vorn), *k.seite(hinten)[::-1]]) & shapely.union_all(flaechen)
        w.haube.bereich(spalten)  # erst damit liegt der Rand der Haube auf dem Unterbau
        xs = np.linspace(w.SIMS, 1.2, 29)
        rand = []
        for hoch, laengs in w.kanten():
            ys = np.full(len(xs), laengs[-1])
            for _ in range(6):  # der Sims folgt der Fuge, die Höhe hängt selbst von der Stelle ab
                ys = np.interp(w.haube.punkt(np.stack([xs, ys], 1))[:, 2], hoch, laengs)
            rand.append([*zip(xs, ys)] if np.ptp(ys) > 1e-9 else [(xs[0], ys[0]), (xs[-1], ys[0])])
        sims = Polygon([*rand[0], *rand[1][::-1]])  # von oben gesehen
        if not k:  # vor dem Ausschnitt des Cabrios bleibt die Stirnwand stehen
            sims = sims - shapely.box(0, w.stirn[1], w.stirn[0], 9)
        assert all(f.geom_type == 'Polygon' and f.is_valid for f in (unten, oben, sims) if f), 'Umriss der Tür überschneidet sich'
        return [f and (f, scharnier) for f in (unten, oben, sims)]

    # -------------------------------- zusammensetzen
    def fertig(w, winkel=9.):
        u, k, m = w.u, w.k, {s: Netz() for s in w.netze}
        tief = w.B / 2 - .42  # so weit innen enden die Radhäuser, eingeschlagene Räder brauchen Platz
        w.unten += [Teil(Polygon(u.seite(kreis(y, w.r, w.R, 9) + [(y + w.R, w.r)])), tief=tief, rand=GUMMI) for y in (w.va, w.ha)]
        spalten = u.spalten(winkel)
        b, l = u.netzlinien(spalten, w.zeilen)
        if w.sicke:
            l.append(LineString([(a, float(w.sicke(u.y(np.interp(a, u.S, u.T))))) for a in spalten]))
        tu, tk, th = w.tuerfelder(spalten) if w.tuer else (None, None, None)
        belege(m, u, b, w.unten, l, tuer=tu)
        for f in w.glaeser:
            belege(m, u, f & b, [Teil(f, KLAR, 'Glas', .001)], l)
        for y in (w.va, w.ha):  # Rückwand der Radhäuser
            p = [(tief, a, max(c, float(u.unten(np.interp(-a, -u.y(u.T), u.T))))) for a, c in kreis(y, w.r, w.R + .03, 9)]
            for i in range(len(p)):
                hinzu(m['Stein'], [[(tief, y, .3), p[i - 1], p[i]]], [[(1, 0, 0)] * 3], GUMMI)
        achsen = [y + d for y in (w.va, w.ha) for d in (-w.R, w.R)]
        s = np.array(sorted({*spalten, *np.interp([-y for y in achsen], -u.y(u.T), u.S)}))
        P = u.punkt(np.stack([s, u.unten(np.interp(s, u.S, u.T))], 1))
        for a, c in zip(P, P[1:]):  # Unterboden
            if min(abs((a[1] + c[1]) / 2 - y) for y in (w.va, w.ha)) < w.R:
                a, c = a * (0, 1, 1) + (tief, 0, 0), c * (0, 1, 1) + (tief, 0, 0)
            viereck(m['Stein'], a, c, c * (0, 1, 1), a * (0, 1, 1), (0, 0, -1), GUMMI)
        bereich = w.haube.bereich(spalten)
        if k:  # unter der Kabine ausgespart
            ks = k.spalten(winkel)
            G = np.stack([ks, k.unten(np.interp(ks, k.S, k.T)) + .05], 1)
            for _ in range(5):  # Schritt für Schritt bis zur Linie, an der die gewölbte Haube auf die Kabine trifft
                G[:, 1] = w.haube.hoehe(*k.punkt(G)[:, :2].T)
            G = k.punkt(G)
            G[[0, -1], 0] = -1
            bereich = bereich - Polygon(G[:, :2]).buffer(-.05)
            if w.tuer:  # an den Türen endet der Sims an der Kabinenwand, das verdeckte Stück stünde beim Öffnen vor
                laengs = [y for y, z in w.tuer[1]]
                bereich = bereich - (Polygon(G[:, :2]).buffer(-.006) & shapely.box(w.SIMS, laengs[-1], 1.2, max(laengs)))
            b, l = k.netzlinien(ks, w.kzeilen)
            belege(m, k, b, w.oben, l, w.grund, tk)
            belege(m, w.dachdeckel, w.dachdeckel.bereich(ks), w.dach, w.dachdeckel.raster(.30, (.3, .6, .85)), w.grund)
        else:
            bereich = w.ausschnitt(bereich, m)
        for f in shapely.get_parts(bereich):
            if f.area > 1e-5:
                belege(m, w.haube, f, w.deckel, w.haube.raster(.24, (.3, .55, .8)), tuer=th)
        for s, y, a, b in w.an_tuer:  # Spiegel an der vorderen Tür gehen mit auf
            if w.tuer and y < -w.scharnier()[1]:
                w.netze[s].w[a:b] = [w.scharnier()] * (b - a)
        for s, n in m.items():
            n.plus(w.netze[s])
            n.plus(spiegelbild(n))
        m['Stein'].plus(w.mitte)
        return m


# ---------------------------------------------------------------- Räder
class Felge:
    """Außenseite eines Rads als Abwicklung (y, z), x = tiefe(Abstand von der Achse)"""
    gespiegelt = False

    def __init__(f, tiefe):
        f.tiefe = kurve(tiefe)

    def punkt(f, q):
        return np.stack([f.tiefe(np.hypot(q[:, 0], q[:, 1])), q[:, 0], q[:, 1]], 1)

    def normale(f, q, e=.002):
        h = lambda a, b: f.tiefe(np.hypot(q[:, 0] + a, q[:, 1] + b))
        n = np.stack([np.ones(len(q)), (h(-e, 0) - h(e, 0)) / 2 / e, (h(0, -e) - h(0, e)) / 2 / e], 1)
        return n / np.linalg.norm(n, axis=1)[:, None]


def rad(r, breite, art='fuenf', felge=FELGE, quote=.63, seg=32):
    """Reifen und Felge, Achse = x, die Außenseite zeigt nach +x. quote: Felgenradius zu Radradius"""
    m = {'Lack': Netz(), 'Stein': Netz()}
    b, f = breite / 2, r * quote
    drehteil(m['Stein'], (0, 0, 0), 'x', [(-b + .015, f), (-b, f + (r - f) * .5), (-b + .010, r - .012), (-b + .024, r), (b - .024, r), (b - .010, r - .012), (b, f + (r - f) * .5), (b - .010, f)], REIFEN, seg)
    drehteil(m['Stein'], (0, 0, 0), 'x', [(-b + .04, .001), (-b + .015, f)], GUMMI, seg)  # innen zu, sonst schaut man unter dem Wagen hindurch
    if art == 'chrom':  # Weißwandreifen
        drehteil(m['Stein'], (.003, 0, 0), 'x', [(b, f + (r - f) * .56), (b - .004, f + (r - f) * .22)], CREME, seg)
    F = Felge([(0, b - .045), (f * .3, b - .042), (f * .75, b - .030), (f * .90, b - .014), (f, b - .012)])
    kreisform = Polygon([(f * math.cos(2 * math.pi * i / seg), f * math.sin(2 * math.pi * i / seg)) for i in range(seg)])
    ring = Polygon(kreis(0, 0, f * .87, 8)) - Polygon(kreis(0, 0, f * .24, 4))
    scheibe = Polygon(kreis(0, 0, f * .70, 6))
    strahl = lambda w, b0, b1: affinity.rotate(Polygon([(0, -b0 / 2), (f, -b1 / 2), (f, b1 / 2), (0, b0 / 2)]), w, origin=(0, 0))

    def luecken(speichen, ecke):  # durch sie sieht man die Bremsscheibe
        l = [rund(g, f * ecke, 2) for g in shapely.get_parts(ring - shapely.union_all(speichen))]
        return [Teil(g, FELGENTIEFE, hoch=-.05, rand=felge) for g in l] + [Teil(g & scheibe, SCHEIBENBREMSE, hoch=-.05, rand=felge) for g in l]
    teile = []
    if art == 'fuenf':
        teile = luecken([strahl(72 * i + 90, f * .36, f * .26) for i in range(5)], .05)
    elif art == 'doppel':
        teile = luecken([strahl(72 * i + 90 + d, f * .10, f * .15) for i in range(5) for d in (-11, 11)], .03)
    elif art == 'viele':
        teile = luecken([strahl(40 * i + 90, f * .15, f * .11) for i in range(9)], .03)
    elif art == 'kappe':
        teile = [Teil(affinity.rotate(rund([(f * .50, -f * .09), (f * .80, -f * .14), (f * .80, f * .14), (f * .50, f * .09)], f * .05, 2), 45 * i, origin=(0, 0)), FELGENTIEFE, hoch=-.012) for i in range(8)]
    elif art == 'stahl':
        teile = [Teil(Polygon(kreis(f * .66 * math.cos(w), f * .66 * math.sin(w), f * .11, 3)), FELGENTIEFE, hoch=-.03) for w in (math.pi * i / 4 for i in range(8))]
        teile.append(Teil(Polygon(kreis(0, 0, f * .34, 5)), PLASTIK, hoch=.02))
    if art in ('fuenf', 'doppel', 'viele'):
        teile.append(Teil(Polygon(kreis(0, 0, f * .13, 4)), RAHMEN, hoch=.004))
        teile += [Teil(Polygon(kreis(f * .185 * math.cos(w), f * .185 * math.sin(w), f * .028, 2)), FELGENTIEFE, hoch=-.008) for w in (2 * math.pi * i / 5 + .3 for i in range(5))]
    belege(m, F, kreisform, teile, [], ('Stein', CREME if art == 'chrom' else felge))
    if art == 'chrom':
        drehteil(m['Stein'], (b - .035, 0, 0), 'x', [(0, f * .66), (.022, f * .60), (.040, f * .36), (.046, .001)], CHROM, 24)
    return m['Stein']


# ---------------------------------------------------------------- Modelle
def kompakt():
    w = Wagen(4.26, 1.79, 2.63, .86, .316, .205,
              breite=[(.10, -.10), (.20, -.055), (.32, -.02), (.50, -.002), (.62, 0), (.76, -.008), (.90, -.030), (1.05, -.06)],
              bug=[(.10, -.17), (.18, -.085), (.26, -.03), (.38, -.002), (.47, 0), (.55, -.012), (.64, -.045), (.72, -.085), (.80, -.13)],
              heck=[(.15, .14), (.26, .05), (.36, .01), (.48, 0), (.56, .01), (.64, .035), (.80, .05), (.95, .075), (1.05, .10)],
              sohle=[(2.13, .21), (1.7, .17), (0, .17), (-1.8, .19), (-2.13, .27)],
              schulter=[(2.13, .70), (1.95, .745), (1.6, .82), (1.2, .885), (.8, .935), (.3, .955), (-.6, .975), (-1.4, .99), (-1.9, .985), (-2.13, .97)],
              kehle=[(2.13, .13), (1.7, .11), (1.0, .075), (.5, .06), (-1.7, .06), (-2.13, .07)],
              haube=[(2.13, 0), (1.95, .03), (1.5, .06), (.9, .075), (.4, .05), (-1.7, .02), (-2.13, 0)], sicke=[(2.13, .66), (1.2, .76), (-2.13, .83)])
    w.kabine(breite=[(.85, .845), (.95, .825), (1.15, .745), (1.38, .635), (1.46, .60)],
             front=[(.85, 1.10), (.93, .98), (1.15, .62), (1.38, .20), (1.46, .05)],
             heck=[(.90, -2.02), (1.0, -1.99), (1.20, -1.84), (1.40, -1.62), (1.46, -1.55)],
             dach=[(0, 1.385), (1, 1.39), (1.4, 1.415), (1.7, 1.405), (2, 1.375), (3, 1.36)],
             kehle=[(0, .07)], woelbung=[(.2, .0), (-.1, .035), (-.7, .045), (-1.4, .03), (-1.65, 0)])
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten += [w.streifen(0, .245, PLASTIK), Teil(rund([(e - .62, .2), (e - .50, .37), (e + 1, .37), (e + 1, .2)], .03), PLASTIK)]
    w.grill(rund([(-1, .275), (.42, .275), (.50, .43), (-1, .43)], .02), (.31, .35, .39))
    w.grill(rund([(-1, .595), (g(20), .595), (g(20), .645), (-1, .645)], .012), (.612,), .012, strebe=CHROM, dick=.010)
    s = g(30)
    w.unten += [Teil(rund([(s, .29), (s + .24, .30), (s + .20, .41), (s + .03, .39)], .02), GUMMI, hoch=-.015), Teil(Polygon(kreis(s + .11, .345, .034, 5)), REFLEKTOR)]
    a, b = g(21), g(78)
    lampe = rund([(a, .590), (a + .16, .580), (b - .08, .635), (b, .72), (b - .22, .715), (a + .03, .655)], .02)
    w.leuchte(lampe, *[(Polygon(kreis(a + d, h, .034, 2)), LICHT) for d, h in ((.17, .628), (.31, .648))], (shapely.box(b - .17, 0, 9, 2), BLINKER))
    leuchte = rund([(e - .44, .80), (e - .98, .815), (e - 1.08, .90), (e - .92, .985), (e - .46, .95)], .025)
    w.leuchte(leuchte, (shapely.box(0, .865, 9, .90), KLARGLAS), (shapely.box(0, .83, 9, .865), BLINKER), farbe=ROT)
    w.unten += [Teil(strich([(e, .60), (e - .52, .60), (e - .56, .80)]), FUGE)]
    hinten = [(-.19, .32), (-.25, .262), (-.78, .262), (-.89, .36), (-.98, .56), (-1.12, .76), (-1.17, 1.2)]  # Fuge der hinteren Tür
    saeule, teiler = [(-.19, .9), (-.21, 1.45)], [(-1.13, .9), (-1.08, 1.45)]  # B-Säule und Teiler im hinteren Fenster
    w.linie([(.80, 1.2), (.82, .92), (.84, .78), (.84, .50), (.79, .32), (.72, .262), (-.12, .262), (-.19, .32), (-.19, 1.2)],
            hinten)
    w.griff(-.06, .85)
    w.griff(-1.00, .865)
    w.frontscheibe((.70, 1.00), (.56, 1.335))
    band = w.seitenband([(-1.62, .9), (-1.50, 1.08), (-1.36, 1.30), (-1.30, 1.5)])
    w.seitenscheiben(band, (saeule, .085), (teiler, .05))
    w.hintertuer(.88, hinten, saeule, teiler, band)
    w.heckscheibe((.60, 1.045), (.52, 1.30), wischer=True)
    w.deckel.append(Teil(strich([(-1, 1.955), (.50, 1.93), (.655, 1.78), (.70, 1.3), (.72, .70)]), FUGE))
    w.spiegel(.70, 1.00)
    w.cockpit(0, .36, -.84, .36, ablage=(-1.22, .93))
    w.innenspiegel()
    w.antenne(-1.40)
    w.kennzeichen(.505)
    w.kennzeichen(.73, True)
    return w


def kleinwagen():
    """Kurz und hoch, zwei Türen, runde Lampen"""
    w = Wagen(3.58, 1.63, 2.38, .66, .285, .165,
              breite=[(.10, -.09), (.22, -.045), (.36, -.012), (.55, 0), (.70, -.006), (.88, -.035), (1.02, -.07)],
              bug=[(.10, -.16), (.20, -.07), (.30, -.02), (.42, 0), (.52, -.01), (.62, -.04), (.72, -.085), (.82, -.14)],
              heck=[(.15, .12), (.26, .045), (.38, .005), (.50, 0), (.60, .012), (.75, .03), (.95, .06), (1.05, .085)],
              sohle=[(1.79, .22), (1.4, .17), (0, .17), (-1.4, .18), (-1.79, .25)],
              schulter=[(1.79, .74), (1.6, .81), (1.3, .885), (1.0, .93), (.6, .96), (0, .98), (-1.0, 1.0), (-1.6, 1.0), (-1.79, .985)],
              kehle=[(1.79, .16), (1.4, .13), (.9, .085), (.4, .065), (-1.4, .065), (-1.79, .08)],
              haube=[(1.79, 0), (1.62, .03), (1.2, .065), (.8, .07), (.4, .04), (-1.4, .02), (-1.79, 0)], form=(2.25, 2.7), taille=(.04, .04), flanke=.022, ecken=(-.12, -.16))
    w.kabine(breite=[(.88, .755), (.97, .74), (1.15, .685), (1.40, .595), (1.50, .56)],
             front=[(.86, 1.06), (.95, .96), (1.15, .68), (1.40, .34), (1.50, .21)],
             heck=[(.92, -1.70), (1.02, -1.685), (1.20, -1.61), (1.40, -1.48), (1.50, -1.40)],
             dach=[(0, 1.41), (1, 1.425), (1.5, 1.455), (2, 1.44), (3, 1.425)],
             kehle=[(0, .08)], woelbung=[(.33, 0), (.1, .03), (-.5, .045), (-1.2, .03), (-1.47, 0)], tief=(.32, .30), form=(2.2, 2.7))
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten += [w.streifen(0, .25, PLASTIK), Teil(strich(u.seite([(1.2, .47), (-1.4, .47)]), .05) & shapely.box(g(89), 0, g(91), 2), PLASTIK, hoch=.008)]
    w.grill(rund([(-1, .30), (.34, .32), (.42, .40), (.34, .42), (-1, .42)], .03), (.345, .38))
    a = g(38)
    kreisring = lambda s, v, r: Polygon(kreis(s, v, r, 8))
    w.leuchte(kreisring(a, .635, .092), (kreisring(a, .635, .052), LICHT), rahmen=CHROM, saum=.016)
    w.leuchte(kreisring(a - .02, .475, .036), rahmen=PLASTIK, farbe=BLINKER)
    b = g(136)
    w.leuchte(kreisring(b, .845, .078), (kreisring(b, .845, .038), DUNKELROT), rahmen=CHROM, farbe=ROT, saum=.013)
    w.leuchte(kreisring(b, .68, .058), (kreisring(b, .68, .030), KLARGLAS), rahmen=CHROM, farbe=BLINKER, saum=.013)
    w.unten += [Teil(strich([(e, .565), (e - .44, .565), (e - .47, 1.2)]), FUGE)]
    vorn = [(.70, 1.2), (.72, .92), (.73, .50), (.69, .33), (.61, .27), (-.34, .27), (-.42, .34), (-.45, .6), (-.45, 1.2)]  # Fuge der Tür
    saeule = [(-.45, .9), (-.45, 1.5)]
    w.linie(vorn)
    w.griff(-.30, .84, farbe=CHROM)
    w.frontscheibe((.63, 1.03), (.52, 1.375))
    band = w.seitenband([(-1.36, .9), (-1.30, 1.10), (-1.17, 1.33), (-1.10, 1.5)], ecke=.05)
    w.seitenscheiben(band, (saeule, .075))
    w.vordertuer(.79, vorn, saeule, band)
    w.heckscheibe((.54, 1.07), (.47, 1.36), ecke=.07, wischer=True)
    w.deckel.append(Teil(strich([(-1, 1.62), (.36, 1.585), (.545, 1.42), (.60, 1.1), (.62, .6)]), FUGE))
    w.spiegel(.60, 1.01)
    w.cockpit(-.08, .42, -.80, .32, ablage=(-1.18, .95))
    w.innenspiegel()
    w.antenne(-1.25)
    w.kennzeichen(.54)
    w.kennzeichen(.71, True)
    return w


def limousine():
    """Stufenheck mit Zierleisten, trägt als Taxi ein Dachschild"""
    w = Wagen(4.74, 1.83, 2.84, .84, .33, .225,
              breite=[(.10, -.10), (.20, -.055), (.32, -.02), (.50, -.002), (.62, 0), (.78, -.008), (.92, -.030), (1.05, -.06)],
              bug=[(.10, -.15), (.18, -.07), (.28, -.02), (.42, 0), (.55, -.002), (.66, -.018), (.74, -.04), (.82, -.08)],
              heck=[(.15, .15), (.28, .05), (.40, .01), (.52, 0), (.64, .015), (.80, .035), (.95, .06), (1.05, .09)],
              sohle=[(2.37, .20), (1.9, .165), (0, .165), (-1.8, .18), (-2.37, .27)],
              schulter=[(2.37, .75), (2.2, .785), (1.8, .845), (1.4, .90), (1.0, .94), (.5, .955), (-.5, .975), (-1.5, 1.0), (-2.1, 1.01), (-2.37, .995)],
              kehle=[(2.37, .10), (2.0, .09), (1.3, .075), (.6, .06), (-1.6, .06), (-2.1, .07), (-2.37, .08)],
              haube=[(2.37, 0), (2.2, .025), (1.6, .055), (1.0, .07), (.5, .04), (-1.4, .03), (-1.9, .035), (-2.25, .012), (-2.37, 0)],
              form=(2.9, 3.2), taille=(.045, .04), sicke=[(2.37, .68), (1.4, .775), (-2.37, .85)])
    w.kabine(breite=[(.88, .865), (.97, .845), (1.15, .765), (1.36, .655), (1.44, .62)],
             front=[(.88, 1.18), (.96, 1.05), (1.15, .71), (1.35, .33), (1.44, .16)],
             heck=[(.92, -1.86), (1.01, -1.76), (1.18, -1.47), (1.34, -1.10), (1.44, -.85)],
             dach=[(0, 1.355), (1, 1.365), (1.5, 1.395), (2, 1.355), (3, 1.335)],
             kehle=[(0, .065)], woelbung=[(.31, 0), (.1, .03), (-.4, .045), (-.9, .03), (-1.12, 0)], tief=(.34, .32), form=(2.3, 2.5))
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten += [w.streifen(0, .235, PLASTIK), Teil(rund([(e - .66, .2), (e - .58, .33), (e + 1, .33), (e + 1, .2)], .02), PLASTIK)]
    grill = rund([(-1, .605), (.40, .612), (.43, .655), (.37, .715), (-1, .725)], .02)
    w.unten.append(Teil(grill.buffer(.013, quad_segs=2), CHROM, hoch=.004))
    w.grill(grill, (.632, .660, .688), strebe=CHROM, dick=.009)
    w.grill(rund([(-1, .27), (.62, .28), (.56, .385), (-1, .39)], .02), (.305, .345), .02)
    a, b = .47, g(74)
    lampe = rund([(a, .625), (b - .10, .655), (b, .735), (b - .18, .745), (a - .015, .705)], .015)
    w.leuchte(lampe, *[(shapely.box(a + d, .645, a + d + .055, .70), LICHT) for d in (.05, .13, .21)], (shapely.box(b - .10, 0, 9, 2), BLINKER))
    leuchte = rund([(e - .40, .84), (e - .80, .835), (e - 1.10, .87), (e - 1.13, .935), (e - .42, .955)], .015)
    w.leuchte(leuchte, (shapely.box(0, .905, 9, 2), DUNKELROT), (shapely.box(e - .62, .85, e - .46, .895), KLARGLAS), farbe=ROT)
    w.unten += [Teil(strich([(e, .60), (e - .56, .60), (e - .60, .82), (e - .62, 1.2)]), FUGE), Teil(shapely.box(e - .40, .92, e + 1, .933), CHROM)]
    hinten = [(-.10, .32), (-.16, .255), (-.72, .255), (-.83, .36), (-.92, .56), (-1.06, .76), (-1.14, 1.2)]  # Fuge der hinteren Tür
    saeule, teiler = [(-.10, .9), (-.13, 1.45)], [(-1.12, .9), (-1.02, 1.45)]  # B-Säule und Teiler im hinteren Fenster
    w.linie([(1.02, 1.2), (1.05, .92), (1.06, .50), (1.01, .32), (.94, .255), (-.03, .255), (-.10, .32), (-.10, 1.2)], hinten)
    w.unten.append(Teil(strich(u.seite([(.92, .30), (-.76, .30)]), .012), CHROM))
    w.griff(.03, .865, farbe=CHROM)
    w.griff(-.95, .885, farbe=CHROM)
    w.frontscheibe((.72, 1.005), (.58, 1.315))
    band = w.seitenband([(-1.55, .95), (-1.40, 1.06), (-1.12, 1.24), (-.92, 1.33), (-.8, 1.5)], ecke=.02)
    w.seitenscheiben(band, (saeule, .085), (teiler, .035), zier=CHROM)
    w.hintertuer(.90, hinten, saeule, teiler, band)
    w.heckscheibe((.62, 1.065), (.54, 1.29))
    w.deckel += [Teil(strich([(-1, 2.20), (.52, 2.17), (.70, 1.98), (.74, 1.4), (.76, .8)]), FUGE), Teil(strich([(.66, -1.5), (.70, -1.9), (.69, -2.4)]), FUGE)]
    w.spiegel(.80, 1.005)
    w.cockpit(.08, .35, -.80, .37, ablage=(-1.18, .97))
    w.innenspiegel()
    w.antenne(-.95)
    w.kennzeichen(.505)
    w.kennzeichen(.74, True)
    # Dachschild fürs Taxi
    s, z = Netz(), float(w.dachdeckel.hoehe(np.array([0.]), np.array([-.28]))[0])
    kasten(s, (0, -.28, z + .022), (.19, .05, .034), GUMMI)
    p = [(-.26, .065), (.26, .065), (.235, -.05), (-.235, -.05)]
    for v in (1, -1):
        f = [(x, -.28 + v * (.055 if h < 0 else .035), z + .105 + h) for x, h in p]
        viereck(s, *f, (0, v, .1), LEUCHTGELB)
        zug = {'T': [[(0, 1), (1, 1)], [(.5, 0), (.5, 1)]], 'A': [[(0, 0), (.5, 1), (1, 0)], [(.22, .35), (.78, .35)]], 'X': [[(0, 0), (1, 1)], [(0, 1), (1, 0)]], 'I': [[(.5, 0), (.5, 1)]]}
        for i, b in enumerate('TAXI'):
            for l in zug[b]:
                for d in shapely.get_parts(shapely.constrained_delaunay_triangles(strich([(-.17 + i * .093 + x * .062, -.036 + y * .078) for x, y in l], .015))):
                    q = shapely.get_coordinates(d)[:3]
                    P = [(-v * x, -.28 + v * (.0565 - (h + .05) * .174), z + .105 + h) for x, h in q]
                    hinzu(s, [P], [[(0, v, .1)] * 3], GUMMI)
    for a, b in zip(p, p[1:] + p[:1]):
        viereck(s, *[(x, -.28 + v * (.055 if h < 0 else .035), z + .105 + h) for (x, h), v in ((a, 1), (b, 1), (b, -1), (a, -1))], ((a[0] + b[0]) / 2, 0, (a[1] + b[1]) / 2 - .01), LEUCHTGELB)
    w.extra['Taxischild'] = {'Stein': s}
    return w


def kombi():
    w = Wagen(4.66, 1.81, 2.74, .87, .322, .215,
              breite=[(.10, -.10), (.20, -.055), (.32, -.02), (.50, -.002), (.62, 0), (.78, -.008), (.92, -.030), (1.05, -.06)],
              bug=[(.10, -.16), (.18, -.08), (.26, -.03), (.40, 0), (.50, -.002), (.62, -.025), (.72, -.06), (.80, -.10)],
              heck=[(.15, .14), (.26, .05), (.36, .01), (.48, 0), (.58, .008), (.66, .03), (.80, .04), (.95, .06), (1.05, .085)],
              sohle=[(2.33, .21), (1.9, .175), (0, .175), (-1.8, .19), (-2.33, .28)],
              schulter=[(2.33, .73), (2.15, .77), (1.75, .835), (1.35, .895), (.95, .94), (.45, .955), (-.6, .98), (-1.6, 1.0), (-2.1, .995), (-2.33, .98)],
              kehle=[(2.33, .11), (1.9, .10), (1.2, .075), (.6, .06), (-1.9, .06), (-2.33, .07)],
              haube=[(2.33, 0), (2.15, .03), (1.6, .06), (1.0, .075), (.5, .05), (-1.9, .02), (-2.33, 0)], form=(2.7, 3.2), sicke=[(2.33, .66), (1.3, .77), (-2.33, .80)])
    w.kabine(breite=[(.86, .85), (.96, .83), (1.15, .755), (1.38, .65), (1.47, .615)],
             front=[(.88, 1.14), (.95, 1.02), (1.15, .68), (1.37, .28), (1.47, .11)],
             heck=[(.92, -2.235), (1.02, -2.205), (1.20, -2.08), (1.38, -1.90), (1.47, -1.80)],
             dach=[(0, 1.375), (1, 1.385), (1.4, 1.405), (2, 1.395), (3, 1.38)],
             kehle=[(0, .065)], woelbung=[(.27, 0), (0, .035), (-.8, .045), (-1.6, .035), (-1.88, 0)], tief=(.34, .54), form=(2.3, 3.2))
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten += [w.streifen(0, .25, PLASTIK), Teil(rund([(e - .70, .2), (e - .62, .40), (e + 1, .40), (e + 1, .2)], .03), PLASTIK)]
    w.grill(rund([(-1, .56), (.36, .575), (.42, .655), (-1, .665)], .015), (.59, .625), strebe=CHROM, dick=.009)
    w.grill(rund([(-1, .27), (.62, .275), (.54, .40), (-1, .41)], .02), (.305, .335, .365))
    a, b = .45, g(76)
    lampe = rund([(a, .575), (a + .22, .57), (b, .665), (b - .03, .735), (a + .10, .70), (a + .035, .66)], .012)
    w.leuchte(lampe, (rund([(a + .06, .60), (a + .16, .595), (a + .17, .655), (a + .07, .65)], .01, 1), LICHT), (rund([(a + .19, .60), (a + .29, .615), (a + .30, .675), (a + .20, .66)], .01, 1), LICHT), (shapely.box(b - .14, 0, 9, 2), BLINKER))
    leuchte = rund([(e - .62, .69), (e - .92, .705), (e - .98, .925), (e - .72, .935), (e - .68, .81)], .02)
    w.leuchte(leuchte, (shapely.box(0, .78, 9, .83), KLARGLAS), (shapely.box(0, .735, 9, .78), BLINKER), farbe=ROT)
    w.unten += [Teil(strich([(e, .55), (e - .58, .55), (e - .65, .85), (e - .71, 1.2)]), FUGE)]
    hinten = [(-.12, .33), (-.18, .265), (-.70, .265), (-.81, .37), (-.90, .56), (-1.03, .76), (-1.09, 1.2)]  # Fuge der hinteren Tür
    saeule, teiler = [(-.12, .9), (-.15, 1.45)], [(-1.10, .9), (-1.13, 1.45)]  # B-Säule und Teiler im hinteren Fenster
    w.linie([(.98, 1.2), (1.0, .92), (1.01, .50), (.96, .33), (.89, .265), (-.05, .265), (-.12, .33), (-.12, 1.2)], hinten)
    w.griff(.01, .85)
    w.griff(-.92, .86)
    w.frontscheibe((.71, 1.005), (.575, 1.33))
    band = w.seitenband([(-2.05, .9), (-1.95, 1.10), (-1.80, 1.30), (-1.74, 1.5)], ecke=.025)
    w.seitenscheiben(band, (saeule, .085), (teiler, .07), dunkel=-.2)
    w.hintertuer(.89, hinten, saeule, teiler, band)
    w.heckscheibe((.62, 1.04), (.55, 1.32), wischer=True, glas=GETOENT)
    w.deckel.append(Teil(strich([(-1, 2.15), (.50, 2.12), (.67, 1.95), (.72, 1.4), (.74, .8)]), FUGE))
    w.reling(.02, -1.68, farbe=CHROM)
    w.spiegel(.77, 1.005)
    w.cockpit(.06, .37, -.80, .36, ablage=(-1.20, .92))
    w.innenspiegel()
    w.antenne(-1.62)
    w.kennzeichen(.485)
    w.kennzeichen(.74, True)
    return w


def suv():
    """Hochbeinig, dunkle Verkleidung um Radläufe und Schweller"""
    w = Wagen(4.46, 1.86, 2.66, .88, .362, .235,
              breite=[(.15, -.07), (.30, -.025), (.45, -.004), (.60, 0), (.80, -.002), (.95, -.02), (1.10, -.05), (1.20, -.08)],
              bug=[(.15, -.16), (.26, -.075), (.38, -.018), (.50, 0), (.70, -.004), (.84, -.02), (.94, -.05), (1.0, -.08)],
              heck=[(.20, .13), (.34, .045), (.46, .004), (.60, 0), (.72, .02), (1.0, .035), (1.15, .06)],
              sohle=[(2.23, .28), (1.8, .24), (0, .24), (-1.8, .25), (-2.23, .33)],
              schulter=[(2.23, .915), (2.08, .945), (1.7, .995), (1.2, 1.04), (.7, 1.07), (0, 1.085), (-1.5, 1.10), (-2.23, 1.09)],
              kehle=[(2.23, .10), (1.8, .095), (1.0, .08), (-1.8, .07), (-2.23, .08)],
              haube=[(2.23, 0), (2.08, .025), (1.6, .045), (1.0, .055), (.6, .04), (-1.8, .02), (-2.23, 0)], form=(3.3, 3.6), taille=(.04, .035), lauf=.055, flanke=.022, sicke=[(2.23, .84), (0, .93), (-2.23, .95)])
    w.kabine(breite=[(1.0, .875), (1.09, .855), (1.30, .785), (1.55, .69), (1.66, .65)],
             front=[(1.0, 1.04), (1.08, .92), (1.30, .60), (1.55, .23), (1.66, .07)],
             heck=[(1.02, -2.13), (1.12, -2.10), (1.35, -1.96), (1.55, -1.82), (1.66, -1.74)],
             dach=[(0, 1.575), (1, 1.585), (1.5, 1.61), (2, 1.595), (3, 1.58)],
             kehle=[(0, .075)], woelbung=[(.20, 0), (0, .03), (-.8, .04), (-1.6, .025), (-1.80, 0)], tief=(.32, .38), form=(2.5, 3.6))
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten.append(w.streifen(0, [(0, .42), (g(60), .42), (g(89), .385), (g(91), .385), (g(120), .45), (e, .45)], PLASTIK))
    w.unten += [Teil(Polygon(u.seite(kreis(y, w.r, w.R + .055, 9) + [(y + w.R + .055, w.r)])), PLASTIK, hoch=.010) for y in (w.va, w.ha)]
    w.unten += [Teil(rund([(-1, .27), (.46, .27), (.40, .34), (-1, .34)], .015), CHROM, hoch=.006), Teil(rund([(e + 1, .32), (e - .46, .32), (e - .40, .39), (e + 1, .39)], .015), CHROM, hoch=.006)]
    rahmen = rund([(-1, .60), (.40, .60), (.44, .80), (-1, .80)], .03)
    w.unten.append(Teil(rahmen.buffer(.014, quad_segs=2), CHROM, hoch=.004))
    w.grill(rahmen, (.655, .705, .755), .035, dick=.02)
    a, b = .50, g(70)
    lampe = rund([(a, .705), (b, .725), (b + .02, .83), (a - .005, .825)], .02)
    w.leuchte(lampe, (Polygon(kreis(a + .10, .767, .042, 3)), LICHT), (Polygon(kreis(a + .22, .772, .042, 3)), LICHT), (shapely.box(b - .09, 0, 9, 2), BLINKER))
    nebel = Polygon(kreis(g(38), .50, .045, 6))
    w.leuchte(nebel, (nebel, LICHT), rahmen=GUMMI, saum=.02)
    leuchte = rund([(e - .66, .80), (e - 1.0, .81), (e - 1.02, 1.0), (e - .66, 1.0)], .025)
    w.leuchte(leuchte, (shapely.box(0, .88, 9, .922), KLARGLAS), (shapely.box(0, .838, 9, .88), BLINKER), farbe=ROT)
    w.unten += [Teil(strich([(e, .60), (e - .60, .60), (e - .64, .84), (e - .64, 1.3)]), FUGE)]
    hinten = [(-.16, .41), (-.22, .35), (-.68, .35), (-.79, .45), (-.90, .70), (-1.05, .90), (-1.10, 1.3)]  # Fuge der hinteren Tür
    saeule, teiler = [(-.16, 1.0), (-.18, 1.65)], [(-1.12, 1.0), (-1.12, 1.65)]  # B-Säule und Teiler im hinteren Fenster
    w.linie([(.84, 1.3), (.86, 1.0), (.86, .58), (.81, .41), (.74, .35), (-.09, .35), (-.16, .41), (-.16, 1.3)], hinten)
    w.griff(-.03, .955)
    w.griff(-.94, .965)
    w.frontscheibe((.75, 1.105), (.62, 1.53))
    band = w.seitenband([(-1.90, 1.0), (-1.80, 1.22), (-1.64, 1.50), (-1.58, 1.7)], ecke=.03)
    w.seitenscheiben(band, (saeule, .09), (teiler, .075), dunkel=-.2)
    w.hintertuer(.915, hinten, saeule, teiler, band)
    w.heckscheibe((.66, 1.155), (.58, 1.515), wischer=True, glas=GETOENT)
    w.deckel.append(Teil(strich([(-1, 2.09), (.56, 2.07), (.72, 1.90), (.76, 1.3), (.78, .7)]), FUGE))
    w.reling(-.02, -1.62, .05, PLASTIK)
    w.spiegel(.68, 1.13, PLASTIK, halb=(.105, .06, .085))
    w.cockpit(.03, .56, -.84, .38, ablage=(-1.24, 1.06))
    w.innenspiegel()
    w.antenne(-1.58)
    w.kennzeichen(.515)
    w.kennzeichen(.79, True)
    return w


def kastenwagen():
    """Hoher Lieferwagen ohne hintere Seitenscheiben, Schiebetür und Flügeltüren"""
    w = Wagen(5.04, 1.95, 3.10, .92, .34, .215,
              breite=[(.15, -.07), (.30, -.022), (.50, 0), (.90, 0), (1.10, -.008), (1.25, -.02)],
              bug=[(.15, -.14), (.28, -.05), (.42, 0), (.58, -.004), (.74, -.03), (.90, -.08), (1.02, -.13)],
              heck=[(.20, .07), (.35, .01), (.50, 0), (.62, .03), (.80, .035), (1.25, .045)],
              sohle=[(2.52, .24), (2.0, .21), (0, .22), (-2.0, .26), (-2.52, .34)],
              schulter=[(2.52, .92), (2.35, .99), (2.0, 1.08), (1.6, 1.14), (1.2, 1.17), (.5, 1.18), (-2.52, 1.18)],
              kehle=[(2.52, .15), (2.1, .13), (1.5, .08), (.9, .035), (-2.4, .03), (-2.52, .03)],
              haube=[(2.52, 0), (2.3, .035), (1.9, .05), (1.5, .04), (1.0, 0), (-2.5, 0)], form=(2.8, 6.), taille=(.03, .01), lauf=.055, flanke=.010, mitte=-.6)
    w.kabine(breite=[(1.10, .950), (1.20, .945), (1.50, .920), (1.90, .870), (2.12, .835)],
             front=[(1.02, 2.04), (1.15, 1.90), (1.50, 1.54), (1.86, 1.20), (2.10, 1.0)],
             heck=[(1.10, -2.476), (1.50, -2.468), (1.90, -2.452), (2.12, -2.43)],
             dach=[(0, 1.97), (1, 1.99), (1.25, 2.03), (2, 2.03), (3, 2.03)],
             kehle=[(0, .10), (1, .10), (2, .08), (3, .06)], woelbung=[(1.05, 0), (.8, .045), (0, .06), (-2.2, .05), (-2.42, 0)], tief=(.34, .50), form=(2.5, 6.), zeilen=(.35, .7))
    u, k, e, g = w.u, w.k, w.u.ende, w.u.blick
    w.unten.append(w.streifen(0, [(0, .47), (g(75), .47), (g(89), .30), (g(91), .30), (g(100), .52), (e, .52)], PLASTIK))
    w.unten.append(Teil(strich(u.seite([(1.12, .60), (-.98, .60)]), .075), PLASTIK, hoch=.012))
    w.unten.append(Teil(strich(u.seite([(-2.02, .60), (-2.40, .60)]), .075), PLASTIK, hoch=.012))
    w.grill(rund([(-1, .635), (.44, .635), (.40, .765), (-1, .765)], .02), (.665, .70, .735), dick=.012)
    w.grill(rund([(-1, .30), (.50, .30), (.50, .385), (-1, .385)], .02), (.335,), .02)
    a, b = .50, g(72)
    lampe = rund([(a, .635), (b - .06, .66), (b + .02, .86), (b - .12, .90), (a + .06, .80)], .03)
    w.leuchte(lampe, (Polygon(kreis(a + .13, .72, .055, 3)), LICHT), (shapely.box(b - .13, 0, 9, 2), BLINKER))
    c = g(135)
    leuchte = rund([(c - .10, .70), (c + .06, .70), (c + .06, 1.14), (c - .10, 1.14)], .02, 1)
    w.leuchte(leuchte, (shapely.box(0, .80, 9, .90), KLARGLAS), (shapely.box(0, .90, 9, .99), BLINKER), farbe=ROT)
    w.unten += [Teil(strich([(e, .53), (e, 2)], .014), FUGE), Teil(strich([(e + 1, .535), (c + .10, .535), (c + .10, 2)]), FUGE)]
    ke = k.ende
    kc = k.blick(150)
    w.oben += [Teil(strich([(ke, 0), (ke, 1.95)], .014), FUGE), Teil(strich([(ke + 1, 1.95), (kc, 1.95), (kc, 0)]), FUGE)]
    vorn = [(1.30, 1.4), (1.30, 1.1), (1.27, .62), (1.20, .36), (.52, .36), (.42, .44), (.42, 1.4)]  # Fuge der vorderen Tür
    w.linie(vorn, [(.42, .44), (.36, .32), (-.70, .32), (-.78, .42), (-.78, 1.4)])
    w.linie([(.42, 1.0), (.42, 1.90)], [(-.78, 1.0), (-.78, 1.90), (.42, 1.90)], k=k)
    w.unten.append(Teil(strich(u.seite([(-.78, 1.095), (-2.25, 1.095)]), .03), PLASTIK, hoch=-.012))  # Laufschiene der Schiebetür
    w.griff(.56, 1.0, farbe=PLASTIK)
    w.griff(.28, 1.0, farbe=PLASTIK)
    w.unten.append(Teil(rund([(e - .17, .92), (e - .06, .92), (e - .06, .97), (e - .17, .97)], .01, 1), PLASTIK, hoch=.02))
    w.frontscheibe((.84, 1.20), (.76, 1.91), saum=.03)
    band = w.seitenband([(.50, 1.0), (.50, 2.0)], unten=.05, oben=.05, saeule=.07)
    w.seitenscheiben(band, ([(1.36, 1.0), (1.36, 2.0)], .03))
    w.vordertuer(.96, vorn, [(.42, 1.0), (.42, 1.9)], band, (.56, .42))
    w.deckel.append(Teil(strich([(-1, 2.33), (.50, 2.29), (.72, 2.08), (.80, 1.7), (.86, 1.3)]), FUGE))
    w.spiegel(1.42, 1.22, PLASTIK, w.B / 2, (.10, .06, .15))
    w.cockpit(.74, .80, None, .48, wand=.24, pult=False)
    w.kennzeichen(.53)
    w.kennzeichen(.75, True)
    return w


def oldtimer():
    """Rundlicher Zweitürer der Fünfziger: Kotflügel, Chrom, Weißwandreifen, helles Dach"""
    w = Wagen(4.12, 1.62, 2.46, .76, .325, .150,
              breite=[(.15, -.12), (.25, -.065), (.40, -.018), (.55, 0), (.68, -.012), (.82, -.05), (.95, -.10)],
              bug=[(.15, -.24), (.25, -.14), (.38, -.05), (.52, 0), (.64, -.004), (.76, -.035), (.88, -.09), (.98, -.16)],
              heck=[(.15, .26), (.25, .15), (.40, .045), (.54, 0), (.66, .015), (.80, .07), (.95, .16)],
              sohle=[(2.06, .28), (1.7, .22), (0, .21), (-1.6, .23), (-2.06, .32)],
              schulter=[(2.06, .84), (1.85, .90), (1.5, .95), (1.0, .975), (.5, .98), (-.3, .97), (-1.0, .95), (-1.5, .905), (-1.85, .83), (-2.06, .75)],
              kehle=[(2.06, .24), (1.7, .22), (1.2, .19), (.6, .14), (-.8, .14), (-1.4, .20), (-2.06, .24)],
              haube=[(2.06, 0), (1.85, .06), (1.4, .12), (.9, .11), (.5, .06), (-.9, .06), (-1.3, .10), (-1.7, .07), (-2.06, 0)],
              form=(2.1, 2.1), taille=(.05, .06), lauf=.045, flanke=.055, bauch=.22, zeilen=(.28, .56, .8), ecken=(-.16, -.20))
    w.kabine(breite=[(.88, .70), (1.0, .685), (1.20, .625), (1.40, .535), (1.53, .46)],
             front=[(.90, .93), (.98, .86), (1.20, .65), (1.40, .44), (1.53, .30)],
             heck=[(.85, -1.54), (.98, -1.40), (1.20, -1.12), (1.38, -.86), (1.53, -.60)],
             dach=[(0, 1.385), (1, 1.40), (1.5, 1.42), (2, 1.385), (3, 1.35)],
             kehle=[(0, .15)], woelbung=[(.44, .03), (.2, .065), (-.15, .08), (-.6, .06), (-.88, .02)], tief=(.34, .42), form=(2.1, 2.1), grund=('Stein', CREME))
    u, e, g = w.u, w.u.ende, w.u.blick
    # Kühlergrill: flaches Oval mit waagerechten Stäben
    oval = Polygon(kreis(0, .605, .31, 9, .105))
    w.unten += [Teil(oval.buffer(.020, quad_segs=2), CHROM, hoch=.012), Teil(oval, GRILL, hoch=-.02)]
    w.unten += [Teil(shapely.box(-1, z, 9, z + .014) & oval, CHROM, hoch=0.) for z in (.545, .598, .651)]
    w.unten.append(Teil(strich(u.seite([(1.80, .70), (1.0, .72), (-1.0, .70), (-1.72, .66)]), .020), CHROM, hoch=.008))
    w.leuchte(Polygon(kreis(g(33), .545, .028, 5)), rahmen=CHROM, farbe=BLINKER, saum=.012)
    c = g(141)
    w.leuchte(Polygon(kreis(c, .62, .045, 6)), rahmen=CHROM, farbe=ROT, saum=.014)
    w.leuchte(Polygon(kreis(c, .745, .030, 5)), rahmen=CHROM, farbe=BLINKER, saum=.012)
    vorn = [(.74, 1.3), (.78, .90), (.79, .52), (.73, .34), (.66, .27), (-.34, .27), (-.42, .34), (-.45, .60), (-.44, 1.3)]  # Fuge der Tür
    saeule = [(-.44, .9), (-.42, 1.45)]
    w.linie(vorn)
    w.griff(-.28, .80, .15, CHROM)
    w.frontscheibe((.52, 1.055), (.42, 1.30), rahmen=CHROM)
    band = w.seitenband([(-1.10, .9), (-1.0, 1.08), (-.82, 1.25), (-.70, 1.4)], unten=.045, oben=-.03, ecke=.07)
    w.seitenscheiben(band, (saeule, .055), rahmen=CHROM)
    w.vordertuer(.80, vorn, saeule, band)
    w.heckscheibe((.40, 1.07), (.33, 1.29), rahmen=CHROM, ecke=.09)
    w.deckel += [Teil(strich([(-1, 1.86), (.26, 1.82), (.44, 1.55), (.52, 1.1), (.54, .6)]), FUGE), Teil(strich([(.46, -1.2), (.44, -1.6), (.30, -1.86), (-1, -1.92)]), FUGE), Teil(shapely.box(-1, .95, .011, 1.80), CHROM, hoch=.012)]
    m = w.netze['Stein']
    # Scheinwerfer in Chromringen vorn auf den Kotflügeln
    p, n = u.punkt(np.array([[g(24), .70]]))[0], 0
    drehteil(m, (p[0], p[1] - .10, p[2]), 'y', [(0, .098), (.11, .103), (.13, .098), (.135, .084)], CHROM, 28)
    drehteil(m, (p[0], p[1] - .10, p[2]), 'y', [(.128, .086), (.145, .06), (.152, .001)], KLARGLAS, 28)
    # Stoßstangen folgen der Karosserie, mit Hörnern
    for hinten, z in ((False, .42), (True, .46)):
        s = np.linspace(e, g(112), 9) if hinten else np.linspace(0, g(66), 9)
        q = np.stack([s, np.full(9, z)], 1)
        P = u.punkt(q) + u.normale(q) * .085
        P[:, 2] = z
        if hinten:
            P[0, 0] = 0
        rohr(m, P, .045, CHROM, 10, flach=1.15)
        x = .34
        i = np.interp(x, P[:, 0], P[:, 1])
        kissen(m, (x, i + (-.02 if hinten else .02), z + .02), (.024, .045, .10), CHROM, .7, 6, 4)
    w.spiegel(.74, .98, CHROM, .66, (.055, .03, .055))
    w.cockpit(-.10, .41, -.76, .29, LEDER, ablage=(-1.12, .90), pult=False)
    w.innenspiegel()
    w.kennzeichen(.42, y=2.165)
    w.kennzeichen(.46, True, -2.17)
    return w


def cabrio():
    """Offener Zweisitzer. Statt einer Kabine hat er einen Ausschnitt mit Sitzen, Lenkrad und Frontscheibe"""
    w = Wagen(4.02, 1.74, 2.42, .78, .312, .205,
              breite=[(.10, -.10), (.20, -.055), (.32, -.02), (.50, 0), (.62, -.002), (.76, -.02), (.90, -.06)],
              bug=[(.10, -.18), (.18, -.09), (.28, -.025), (.40, 0), (.48, -.006), (.58, -.045), (.66, -.095), (.74, -.15)],
              heck=[(.15, .15), (.28, .05), (.40, .005), (.52, 0), (.64, .015), (.78, .05), (.90, .10)],
              sohle=[(2.01, .19), (1.6, .155), (0, .155), (-1.6, .17), (-2.01, .25)],
              schulter=[(2.01, .65), (1.8, .70), (1.4, .775), (1.0, .82), (.5, .84), (0, .835), (-.7, .85), (-1.2, .885), (-1.7, .88), (-2.01, .855)],
              kehle=[(2.01, .15), (1.5, .13), (.8, .09), (0, .07), (-1.0, .09), (-1.7, .11), (-2.01, .12)],
              haube=[(2.01, 0), (1.8, .03), (1.3, .06), (.8, .07), (.5, .06), (-.8, .03), (-1.3, .05), (-1.8, .02), (-2.01, 0)],
              form=(2.3, 2.5), taille=(.06, .05), flanke=.022, bauch=.14, sicke=[(2.01, .58), (1.0, .66), (-2.01, .74)])
    u, e, g = w.u, w.u.ende, w.u.blick
    w.unten += [w.streifen(0, .215, PLASTIK), Teil(rund([(e - .56, .2), (e - .48, .34), (e + 1, .34), (e + 1, .2)], .02), PLASTIK)]
    w.grill(rund([(-1, .27), (.40, .28), (.46, .37), (.38, .43), (-1, .44)], .03), (.31, .35, .39))
    a, b = g(28), g(76)
    lampe = rund([(a, .545), (a + .20, .535), (b, .615), (b - .10, .69), (a + .10, .66), (a + .01, .60)], .035)
    w.leuchte(lampe, (Polygon(kreis(a + .13, .60, .048, 3)), LICHT), (Polygon(kreis(a + .27, .62, .036, 3)), LICHT), (shapely.box(b - .12, 0, 9, 2), BLINKER))
    c = g(143)
    for d, kern in ((0, BLINKER), (.15, KLARGLAS)):
        w.leuchte(Polygon(kreis(c + d, .73, .058, 7)), (Polygon(kreis(c + d, .73, .030, 5)), kern), farbe=ROT)
    vorn = [(.60, 1.2), (.64, .76), (.65, .46), (.60, .30), (.52, .235), (-.50, .235), (-.58, .32), (-.62, .60), (-.60, 1.2)]  # Fuge der Tür
    w.linie(vorn)
    w.vordertuer(.855, vorn)
    w.stirn = .655, .28  # bis hierher reicht nach außen und hinten die Stirnwand unter der Scheibe
    w.griff(-.44, .735)
    w.deckel += [Teil(strich([(-1, 1.76), (.40, 1.73), (.58, 1.55), (.63, 1.1), (.64, .75)]), FUGE), Teil(strich([(.56, -1.0), (.60, -1.35), (.55, -1.80), (-1, -1.84)]), FUGE)]
    m = w.netze['Stein']

    def ausschnitt(bereich, netze):
        """Loch im Deckel, darunter Wanne und Innenraum"""
        loch = rund([(-1, .46), (.52, .40), (.645, .28), (.66, -.60), (.60, -.80), (-1, -.86)], .05, 2) & shapely.box(0, -2, 2, 2)
        r = [tuple(p) for p in shapely.get_coordinates(shapely.segmentize(loch.exterior, .3))]
        for p, q in zip(r, r[1:]):
            if max(p[0], q[0]) < .001:
                continue
            A, B_ = w.haube.punkt(np.array([p, q]))
            innen = np.array((.25, -.2, 0)) - (A + B_) / 2
            t = lambda c, h: np.array((c[0] * (1 - .05 * h), c[1], c[2] - .10 * h))
            mx, my = (A + B_)[:2] / 2
            an = w.scharnier() if mx > .6 and vorn[-1][0] < my < vorn[0][0] else (0., 0.)  # die Seitenwand geht mit der Tür auf
            viereck(netze['Stein'], A, B_, t(B_, 1), t(A, 1), innen * (1, 1, 0) + (0, 0, .3), PLASTIK, an)
            viereck(netze['Stein'], t(A, 1), t(B_, 1), t(B_, 1) * (1, 1, 0) + (0, 0, .30), t(A, 1) * (1, 1, 0) + (0, 0, .30), innen * (1, 1, 0), STOFF, an)
        viereck(netze['Stein'], (0, .5, .30), (.7, .5, .30), (.7, -.9, .30), (0, -.9, .30), (0, 0, 1), INNEN)
        return bereich - loch
    w.ausschnitt = ausschnitt
    # Sitze, Armaturenbrett, Mitteltunnel
    w.sitz = -.33, -.22, .46
    kissen(m, (.33, -.22, .46), (.24, .27, .10), LEDER, .5, 14, 5, kipp=6)
    kissen(m, (.33, -.53, .74), (.23, .08, .31), LEDER, .5, 14, 6, kipp=-15)
    kissen(m, (.33, -.64, 1.06), (.12, .05, .085), LEDER, .6, 10, 5, kipp=-12)
    kissen(m, (.0, .35, .77), (.66, .16, .085), INNEN, .5, 16, 6)
    kasten(w.mitte, (0, -.10, .40), (.07, .42, .13), INNEN)
    rohr(m, [(.18, -.76, .80), (.18, -.77, 1.03), (.24, -.77, 1.08), (.42, -.77, 1.08), (.48, -.77, 1.03), (.48, -.76, .80)], .022, CHROM, 8, deckel=False)
    kissen(m, (.0, -.96, .885), (.60, .17, .05), STOFF, .6, 12, 4)  # zusammengelegtes Verdeck
    # Rahmen der Frontscheibe
    zu, zo = .875, 1.235
    unten = np.array([(x, .70 - .27 * (x / .66) ** 2, zu - .02 * (x / .66) ** 2) for x in np.linspace(0, .66, 7)])
    oben_ = np.array([(x, .20 - .20 * (x / .56) ** 2, zo - .03 * (x / .56) ** 2) for x in np.linspace(0, .56, 7)])
    rohr(m, [*unten[::-1][:1], *(unten[-1] + (oben_[-1] - unten[-1]) * f for f in (.5, 1.)), *oben_[::-1][1:]], .022, RAHMEN, 8, deckel=False)
    G = np.stack([unten, oben_], 1)
    gitter(w.netze['Glas'], G, GLAS)
    gitter(w.netze['Glas'], G[:, ::-1] - (0, .004, 0), GLAS)  # man sieht sie auch von innen
    kasten(w.mitte, (0, .13, 1.165), (.10, .014, .030), RAHMEN, kipp=8)
    w.spiegel(.52, .90)
    # Lenkrad links
    ring_ = [(-.33 + .175 * math.cos(q), .13 + .175 * math.sin(q) * .42, .84 + .175 * math.sin(q) * .91) for q in np.linspace(0, 2 * math.pi, 20, endpoint=False)]
    rohr(w.mitte, ring_, .015, GUMMI, 5, zu=True)
    for q in (math.radians(200), math.radians(-20), math.radians(270)):
        rohr(w.mitte, [(-.33, .13, .84), (-.33 + .17 * math.cos(q), .13 + .17 * math.sin(q) * .42, .84 + .17 * math.sin(q) * .91)], .014, CHROM, 4, deckel=False)
    rohr(w.mitte, [(-.33, .13, .84), (-.33, .32, .76)], .025, GUMMI, 5, deckel=False)
    w.kennzeichen(.50)
    w.kennzeichen(.55, True)
    return w


MODELLE = {'kleinwagen': (kleinwagen, 'kappe'), 'kompakt': (kompakt, 'fuenf'), 'limousine': (limousine, 'doppel'), 'kombi': (kombi, 'viele'), 'suv': (suv, 'fuenf'),
           'kastenwagen': (kastenwagen, 'stahl'), 'cabrio': (cabrio, 'viele'), 'oldtimer': (oldtimer, 'chrom')}


def baue(name):
    f, art = MODELLE[name]
    w = f()
    return w, {'Karosserie': w.fertig(), 'Innenraum': {'Stein': w.innen}, 'Rad': {'Stein': rad(w.r, w.reifen, art)}, **w.extra}


if __name__ == '__main__':
    for n in sys.argv[2:] or MODELLE:
        w, teile = baue(n)
        zahl = schreibe_glb(f'{sys.argv[1]}/{n}.glb', teile, raster=RASTER, marken=True)
        x, y, z = w.sitz
        print(f'{n:12} {zahl} Dreiecke, davon Innenraum {len(w.innen.i) // 3}, Rad {len(teile["Rad"]["Stein"].i) // 3}, Achsen {w.va:.2f} {w.ha:.2f}, Rad {w.r}, seat = Vector3({x:.2f}, {z - .45:.2f}, {-y - .20:.2f})')
