"""Straßenbahn: python strassenbahn.py ../assets/fahrzeuge
Ein Zug besteht aus Kopf, zwei Mittelteilen und Heck, dazwischen sitzen Faltenbälge, auf dem vorderen Mittelteil der Stromabnehmer.
Wie die Augsburger Wagen fährt er nur in eine Richtung und hat die Türen rechts. Das Heck ist ein Kopf ohne Führerstand, im Spiel
steht es umgekehrt, seine Türen liegen deshalb im Modell links. Knoten mit der Endung Innen sieht man nur von nahem.
Die Sitz- und Stehplätze stehen in tram.json, dazu Lage und Neigung der Zielanzeige.
x = rechts, y = vorn (in Godot -Z), z = oben, alles in Metern, Nullpunkt auf den Schienen unter der Wagenmitte.
Länge und Abstand der Teile stehen auch in scripts/tram.gd. Weiß und Grün sind die Augsburger Farben, Wappen und Werbung fehlen."""
import json
import sys
from blech import *
from geo import schreibe_glb

WEISS, GRUEN, STREIFEN, TUERGRAU = '#F1F0EB01', '#1D4A3601', '#B0241E01', '#50565401'
GERAET, STANGE, KNOPF, BELAG = '#59605E18', '#F2C02218', '#C4281F18', '#6B6E701A'
WAND, SCHALE_, POLSTER, HALTER = '#C9CBC81A', '#7C84881A', '#2C5A6411', '#8A8E9109'
BODEN, DECKE = .36, 2.62  # innen
FENSTER = 1.10, 2.40
BREITE = [(.22, 1.075), (.32, 1.12), (.50, 1.145), (.90, 1.15), (1.6, 1.15), (2.5, 1.135), (2.80, 1.12), (3.3, 1.12)]
BUG = [(.22, 4.44), (.32, 4.59), (.45, 4.68), (.60, 4.70), (.80, 4.69), (1.05, 4.64), (1.40, 4.52), (1.80, 4.36), (2.20, 4.18), (2.64, 3.95), (2.86, 3.82), (3.05, 3.66)]


def prisma(m, profil, y0, y1, farbe):
    """Körper mit gleichbleibendem konvexem Querschnitt [(x, z), …]"""
    P = np.array(profil, float)
    c = P.mean(0)
    for a, b in zip(P, np.roll(P, -1, 0)):
        n = np.array((b[1] - a[1], a[0] - b[0]))
        n = n * (1 if n @ ((a + b) / 2 - c) > 0 else -1)
        viereck(m, (a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1]), (n[0], 0, n[1]), farbe)
    for y, vz in ((y0, -1), (y1, 1)):
        hinzu(m, [[(P[i][0], y, P[i][1]) for i in (0, j, j + 1)] for j in range(1, len(P) - 1)], [[(0, vz, 0)] * 3] * (len(P) - 2), farbe)


def saeule(m, x, y, profil, farbe, seg=10):
    """Senkrechter Drehkörper, profil [(Radius, z), …] von unten nach oben"""
    r, z = (np.array(v, float) for v in zip(*profil))
    w = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    P = np.stack([x + np.outer(r, np.cos(w)), y + np.outer(r, np.sin(w)), np.outer(z, np.ones(seg))], 2)
    gitter(m, P[:, ::-1], farbe, (False, True))


def platte(m, mitte, halb, dick, farbe, kipp, r=.07):
    """Aufrechte Platte mit runden Ecken und gebrochenen Kanten: Lehnen. kipp in Grad nach vorn"""
    p = shapely.orient_polygons(shapely.box(-halb[0] + r, -halb[1] + r, halb[0] - r, halb[1] - r).buffer(r, quad_segs=2))
    q = shapely.get_coordinates(p.exterior)[:-1]
    c, s = math.cos(math.radians(kipp)), math.sin(math.radians(kipp))
    lege = lambda f, d: [(mitte[0] + x * f, mitte[1] + d * c + z * f * s, mitte[2] + z * f * c - d * s) for x, z in q]
    ringe = [lege(.90, -dick), lege(1., -dick * .4), lege(1., dick * .4), lege(.90, dick)]
    gitter(m, ringe, farbe, (False, True))
    for ring, vz in ((ringe[0], -1), (ringe[-1], 1)):
        hinzu(m, [[ring[0], ring[i], ring[i + 1]] for i in range(1, len(q) - 1)], [[(0, vz * c, -vz * s)] * 3] * (len(q) - 2), farbe)


class Kasten:
    """Wagenkasten der Länge L. Mit bug ist er vorn rund, sonst an beiden Enden gerade abgeschnitten. rechts, links und vorn sammeln
    die Formen auf dem Blech, frei freie Anbauteile, innen den Innenraum, sitze und plaetze die Stellen für Fahrgäste (x, y, Drehung)."""

    def __init__(w, L, bug=False):
        w.L, w.bug, e = L, bug, L / 2
        fest = lambda y: lambda z: y + 0 * z
        # Die Schale ragt an den geraden Enden ein Stück weiter, benutzt wird sie nur zwischen s0 und s1
        w.k = k = Schale(kurve(BREITE), kurve(BUG) if bug else fest(e + 1.5), fest(-e - 1.5), kurve([(.22, 3.15), (1.0, 3.15), (2.0, 2.85), (3.05, 2.45)]) if bug else fest(e + .3), fest(-e - .3), (2.9, 2.),
                         lambda t: .24 + 0 * t, kurve([(0, 3.02), (.45, 3.06), (.9, 3.16), (3, 3.16)]) if bug else fest(3.16), kurve([(0, .17), (.4, .24), (.9, .42), (3, .42)]) if bug else fest(.42),
                         1.5, (.10, 0.) if bug else (0., 0.), .8)
        w.dach = Deckel(k, kurve([(3.6, .015), (2.6, .05), (1., .07), (-7, .07)] if bug else [(0, .07)]))
        w.s0, w.s1 = 0. if bug else float(np.interp(-e, -k.y(k.T), k.S)), float(np.interp(e, -k.y(k.T), k.S))
        w.rechts, w.links, w.vorn, w.glaeser, w.dachteile = [], [], [], [], []
        w.frei, w.innen, w.sitze, w.plaetze, w.extra = Netz(), Netz(), [], [], {}

    # -------------------------------- Formen auf dem Blech, y0 < y1
    def feld(w, y0, y1, z0, z1, r=0., schraeg=0.):
        """Rechteck in der Seitenansicht, schraeg: so viel weiter hinten liegt die vordere Kante oben"""
        p = Polygon(w.k.seite([(y1, z0), (y1 - schraeg, z1), (y0, z1), (y0, z0), (y1, z0)]))
        return rund(p, r, 3) if r else p

    def band(w, z0, z1, farbe, ab=None, **mehr):
        """Streifen um den ganzen Wagen, bei ab = [(s, z), …] beginnt er erst an dieser Linie"""
        p = shapely.box(w.s0 - 1, z0, w.s1 + 1, z1)
        if ab:
            p = p & Polygon([*ab, (99, ab[-1][1]), (99, ab[0][1])])
        return Teil(p, farbe, 'Lack', **mehr)

    def fuge(w, liste, *linien, breite=.008):
        for l in linien:
            f = strich(w.k.seite(l), breite)
            liste += [Teil(f & shapely.box(-1, a, 99, b), farbe[:7] + '02') for a, b, farbe in ((0, .66, GRUEN), (.66, 1.03, WEISS), (1.03, 2.5, GRUEN), (2.5, 9, WEISS)) if f.intersects(shapely.box(-1, a, 99, b))]

    def fenster(w, liste, y0, y1, klappe=True, schraeg=0., pfosten=()):
        """Scheibe im Gummirahmen, oben ein Stück zum Kippen"""
        z0, z1 = FENSTER
        q = w.feld(y0, y1, z0, z1, .06, schraeg)
        liste.append(Teil(q, RAHMEN))
        loch = q.buffer(-.045)
        stege = [strich(w.k.seite([(y, z0 - .1), (y - (schraeg if i else 0), z1 + .1)]), .06) for i, y in enumerate(pfosten)]
        if klappe:
            stege.append(shapely.box(-1, 2.03, 99, 2.075))
        for g in shapely.get_parts(shapely.difference(loch, shapely.union_all(stege)) if stege else loch):
            liste.append(Teil(rund(g, .02, 2), GLAS, 'Glas'))

    def tuer(w, y0, y1, fluegel=2):
        """Schwenkschiebetür, ein wenig vertieft: grauer Rahmen, Scheibe, unten ein weißes Feld"""
        l = w.rechts
        l.append(Teil(w.feld(y0 - .05, y1 + .05, .27, 2.50, .05), RAHMEN))
        b = (y1 - y0) / fluegel
        for i in range(fluegel):
            a, c = y0 + b * i + .012, y0 + b * (i + 1) - .012
            l += [Teil(w.feld(a, c, .31, 2.46, .03), TUERGRAU, 'Lack', -.014), Teil(w.feld(a + .075, c - .075, .40, .90, .02), WEISS, 'Lack', -.020),
                  Teil(w.feld(a + .065, c - .065, .97, 2.38, .04), RAHMEN, hoch=-.016), Teil(w.feld(a + .085, c - .085, .99, 2.36, .03), GLAS, 'Glas', -.016)]
        z = 1.32
        for y in (y0 - .13,) if fluegel == 2 else (y0 - .12,):  # Knopf zum Öffnen
            s = w.k.seite([(y, z)])[0][0]
            l += [Teil(shapely.box(s - .045, z - .07, s + .045, z + .07).buffer(.012, quad_segs=2), RAHMEN, hoch=.006), Teil(Polygon(kreis(s, z, .034, 4)), KNOPF, hoch=.014)]
        # innen: gelbe Kante an der Schwelle und Stangen zu beiden Seiten
        viereck(w.innen, (1.02, y0, BODEN + .004), (1.09, y0, BODEN + .004), (1.09, y1, BODEN + .004), (1.02, y1, BODEN + .004), (0, 0, 1), STANGE[:7] + '1A')
        for y in (y0 - .10, y1 + .10):
            w.stange(.66, y)
            kasten(w.innen, (.86, y, .98), (.20, .012, .50), SCHALE_)

    # -------------------------------- innen
    def stange(w, x, y):
        rohr(w.innen, [(x, y, BODEN), (x, y, DECKE - .02)], .017, STANGE, 6, deckel=False)

    def sitz(w, x, y, vz):
        """Sitzschale mit Polstern, vz = 1 schaut nach vorn"""
        m, z = w.innen, BODEN + .44
        kissen(m, (x, y, z), (.205, .21, .045), POLSTER, .5, 10, 4, kipp=4 * vz)
        platte(m, (x, y - .235 * vz, z + .34), (.195, .29), .025, POLSTER, -10 * vz)
        platte(m, (x, y - .270 * vz, z + .33), (.215, .34), .018, SCHALE_, -10 * vz)
        rohr(m, [(x - .15, y - .335 * vz, z + .66), (x - .13, y - .355 * vz, z + .73), (x + .13, y - .355 * vz, z + .73), (x + .15, y - .335 * vz, z + .66)], .013, STANGE, 5, deckel=False)
        w.sitze.append((x, y, vz))

    def reihe(w, y, vz, rechts=False, links=True):
        """Zwei Sitze links, einer rechts, jeweils auf einem Sockel an der Wand"""
        for da, x, xs in ((links, -.70, (-.86, -.42)), (rechts, .84, (.84,))):
            if da:
                for a in xs:
                    w.sitz(a, y, vz)
                kasten(w.innen, (x - .02, y - .02 * vz, BODEN + .20), (.36 if x < 0 else .22, .15, .20), SCHALE_)

    def raum(w, y0, y1):
        """Boden, Decke mit Lichtbändern und Haltestangen"""
        m = w.innen
        b = 1.10
        viereck(m, (-b, y0, BODEN), (b, y0, BODEN), (b, y1, BODEN), (-b, y1, BODEN), (0, 0, 1), BELAG)
        profil = [(-1.12, 2.43), (-.90, 2.57), (-.62, DECKE), (-.42, DECKE + .01), (.42, DECKE + .01), (.62, DECKE), (.90, 2.57), (1.12, 2.43)]
        for (a, c), (d, e) in zip(profil, profil[1:]):
            licht = abs(abs(a + d) / 2 - .52) < .02
            viereck(m, (a, y0, c), (d, y0, e), (d, y1, e), (a, y1, c), (0, 0, -1), LEUCHTE if licht else WAND)
        for x in (-.20, .62):
            rohr(m, [(x, y0 + .15, 2.30), (x, y1 - .15, 2.30)], .016, STANGE, 6, deckel=False)
            for y in np.linspace(y0 + .3, y1 - .3, max(2, round((y1 - y0) / 1.6))):
                rohr(m, [(x, y, 2.30), (x, y, DECKE)], .012, STANGE, 5, deckel=False)
        for vz in (-1, 1):  # Heizkanal an der Wand
            kasten(m, (vz * 1.04, (y0 + y1) / 2, BODEN + .08), (.03, (y1 - y0) / 2, .08), SCHALE_)

    def fahrwerk(w, y):
        """Drehgestell, von der Seite sieht man unter der Schürze nur die Räder"""
        m = w.frei
        kasten(m, (0, y, .27), (.62, 1.05, .10), GUMMI)
        for a in (-.85, .85):
            for vz in (-1, 1):
                drehteil(m, (vz * .50, y + a, .30), 'x', [(-.06 * vz, .30), (.05 * vz, .29), (.055 * vz, .25), (.045 * vz, .24), (.045 * vz, .10), (.09 * vz, .07), (.09 * vz, .001)][::vz], HALTER, 20)

    def dachkasten(w, y0, y1, hoch=.34, b=.80, farbe=GERAET, grill=True):
        """Geräte auf dem Dach hinter schrägen Blenden"""
        z = 3.17
        prisma(w.frei, [(-b, z), (b, z), (b, z + hoch * .55), (b - .14, z + hoch), (-b + .14, z + hoch), (-b, z + hoch * .55)], y0, y1, farbe)
        for vz in (-1, 1) if grill else ():
            n = max(1, round((y1 - y0) / 1.1))
            for i in range(n):
                a, c = y0 + (y1 - y0) * (i + .15) / n, y0 + (y1 - y0) * (i + .85) / n
                x = vz * (b + .003)
                viereck(w.frei, (x, a, z + .05), (x, c, z + .05), (x, c, z + hoch * .48), (x, a, z + hoch * .48), (vz, 0, 0), GRILL)

    # -------------------------------- zusammensetzen
    def stirn(w, y, vz):
        """Wand am Ende des Kastens mit dem Durchgang zum Nachbarn"""
        k = w.k
        v = np.r_[np.linspace(.24, 2.70, 6), np.linspace(2.74, float(k.v_oben(1.5)), 7)]
        P = k.punkt(np.stack([np.full(len(v), w.s1 if vz < 0 else w.s0), v], 1))[:, [0, 2]]
        x = np.linspace(P[-1, 0], 0, 5)[1:]
        P = np.concatenate([P, np.stack([x, w.dach.hoehe(x, np.full(len(x), y))], 1)])
        form = Polygon([*P, *(P[::-1] * (-1, 1))]).buffer(-.002) - shapely.box(-.62 + .1, BODEN + .1, .62 - .1, 2.36 - .1).buffer(.1, quad_segs=3) - shapely.box(-.62, .0, .62, BODEN + .15)
        T = shapely.get_coordinates(shapely.get_parts(shapely.constrained_delaunay_triangles(form))).reshape(-1, 4, 2)[:, :3]
        hinzu(w.frei, [[(a, y, b) for a, b in t] for t in T], [[(0, vz, 0)] * 3] * len(T), RAHMEN)

    def fertig(w):
        k, stein, glas = w.k, Netz(), Netz()
        netze = {'Lack': stein, 'Stein': stein, 'Glas': glas}
        alle = k.spalten(9., .55 if w.bug else 9.)
        s = np.array(sorted({w.s0, w.s1, *(a for a in alle if w.s0 + .02 < a < w.s1 - .02)}))
        t = np.interp(s, k.S, k.T)
        u, o, r = k.unten(t), k.v_oben(t), k.kehle(t)
        zk = o - r * BIEGUNG
        bereich = Polygon([*zip(s, u), *zip(s[::-1], o[::-1] + .008)])
        linien = [LineString([(a, b), (a, c)]) for a, b, c in zip(s[1:-1], u[1:-1], o[1:-1] + .008)]
        linien += [LineString([(w.s0, z), (w.s1, z)]) for z in (.32, .50, 1.6, 2.5)] + [LineString([*zip(s, zk + r * BIEGUNG * f)]) for f in (0, .25, .5, .75)]
        if w.bug:  # der Bug ist auch der Höhe nach gewölbt
            linien += [LineString([(0, z), (float(np.interp(1, k.T, k.S)) + .4, z)]) for z in (.40, .60, .75, .95, 1.2, 1.4, 1.8, 2.0, 2.2, 2.35)]
        for seite, teile in ((1, w.rechts), (-1, w.links)):
            n = {'Stein': Netz(), 'Glas': Netz()}
            n['Lack'] = n['Stein']
            belege(n, k, bereich, [Teil(q.form, q.farbe, q.stoff, q.hoch, q.rand) for q in [*w.vorn, *teile]], linien, ('Lack', WEISS))
            for f in w.glaeser:
                belege(n, k, f & bereich, [Teil(f, KLAR, 'Glas', .002)], linien)
            oben = w.dach.bereich(np.array(alle))
            belege(n, w.dach, oben & shapely.box(0, -w.L / 2, 9, 9 if w.bug else w.L / 2), [Teil(q.form, q.farbe, q.stoff, q.hoch) for q in w.dachteile], w.dach.raster(.35 if w.bug else 9., (.35, .7)), ('Lack', WEISS))
            for name in ('Stein', 'Glas'):
                netze[name].plus(n[name] if seite > 0 else spiegelbild(n[name]))
        P = k.punkt(np.stack([s, u], 1))
        for a, c in zip(P, P[1:]):  # Unterboden
            for vz in (-1, 1):
                viereck(stein, a * (vz, 1, 1), c * (vz, 1, 1), c * (0, 1, 1), a * (0, 1, 1), (0, 0, -1), GUMMI)
        for y, vz in ((-w.L / 2, -1),) if w.bug else ((-w.L / 2, -1), (w.L / 2, 1)):
            w.stirn(y, vz)
        stein.plus(w.frei)
        return {'Stein': stein, 'Glas': glas}


# ---------------------------------------------------------------- Teile des Zugs
def anstrich(w, ab=None, ab_streifen=None):
    """Weiß mit grüner Schürze, grünem Fensterband und zwei Linien unter der Dachkante"""
    return [w.band(0, .66, GRUEN), w.band(1.03, 2.50, GRUEN, ab), w.band(2.625, 2.66, GRUEN, ab_streifen), w.band(2.66, 2.735, STREIFEN, ab_streifen)]


def kopf(heck):
    w = Kasten(9.4, True)
    k = w.k
    an = lambda x, z: k.vorn([(x, z)])[0]
    # Farben: Der Bug bleibt weiß bis hinter die schräge Säule an der Frontscheibe
    ab = [(k.seite([(3.92 - .36 * (z - 1.03) / 1.47, z)])[0][0], z) for z in np.linspace(1.03, 2.50, 6)]
    w.vorn += anstrich(w, ab, [an(.965, 2.62), an(.93, 2.74)])
    # schwarze Maske mit Scheibe und Zielanzeige
    maske = Polygon(k.vorn([(0, 1.10), (.70, 1.12), (.88, 1.20), (.945, 1.42), (.955, 1.8), (.925, 2.35), (.88, 2.72), (.80, 2.86), (0, 2.89)]))
    maske = rund(shapely.union_all([maske, affinity_spiegel(maske)]), .10, 5)
    halb = shapely.box(0, 0, 9, 9)
    w.vorn.append(Teil(maske & halb, RAHMEN, hoch=.004, rand=RAHMEN))
    w.vorn.append(Teil(rund(shapely.box(-9, 2.50, 9, float(an(0, 2.81)[1])) & maske.buffer(-.075), .05, 3) & halb, GLAS, 'Glas', .004))
    scheibe = maske.buffer(-.055) & shapely.box(-9, 0, 9, 2.44)
    w.vorn.append(Teil(rund(scheibe, .08, 4) & halb, GLAS, 'Glas', .004))
    # Stoßfänger, Kupplungsklappe, Fugen
    vorne = float(np.interp(1, k.T, k.S))
    w.vorn += [Teil(rund([(-1, .33), (vorne + .10, .33), (vorne + .02, .60), (-1, .62)], .05, 3), GRUEN, 'Lack', .024, PLASTIK), Teil(shapely.box(0, 0, vorne + .3, .285), RAHMEN),
               Teil(rund([(-1, .70), (.34, .70), (.34, .80), (-1, .80)], .02), RAHMEN, hoch=.012), Teil(strich([(0, .66), (9, .66)], .008), GRUEN[:7] + '02')]
    for z in (.725, .75, .775):
        w.vorn.append(Teil(shapely.box(0, z - .005, .30, z + .005), PLASTIK, hoch=.02))
    # Lampen: Scheinwerfer, Blinker, Schlusslicht
    for x, z, r, farbe in (((.60, .90, .085, ROT), (.79, .89, .055, BLINKER), (.42, .90, .055, ROT)) if heck else ((.62, .89, .090, LICHT), (.80, .895, .052, BLINKER), (.44, .87, .040, ROT))):
        form = Polygon(k.vorn(kreis(x, z, r, 6) + [(x + r, z)]))
        w.vorn.append(Teil(form.buffer(.014, quad_segs=2), RAHMEN, hoch=.008))
        if farbe != LICHT:
            w.vorn.append(Teil(form, farbe, hoch=.012))
            continue
        w.vorn.append(Teil(form, REFLEKTOR, hoch=-.045, rand=RAHMEN))
        w.glaeser.append(form)
        q = np.array([an(x, z)])
        (px, py, pz), n = k.punkt(q)[0], k.normale(q)[0]
        py -= r * .66 * abs(n[0] / n[1]) + .012
        for vz in (-1, 1):
            drehteil(w.frei, (vz * px, py, pz), 'y', [(-.05, r * .80), (-.004, r * .78), (0, r * .72), (-.008, r * .64)], CHROM, 24)
            drehteil(w.frei, (vz * px, py, pz), 'y', [(-.012, r * .65), (-.004, r * .48), (.001, r * .24), (.002, .0005)], LICHT, 20)

    def auf(x, z, vor=.016):  # Stelle knapp vor der Scheibe
        q = np.array([an(abs(x), z)])
        return (k.punkt(q) + k.normale(q) * vor)[0] * (math.copysign(1, x), 1, 1)
    if not heck:  # Scheibenwischer: zwei Arme, dazwischen das Blatt
        blatt = [auf(.62 - .50 * f, 1.22 + .62 * f, .020) for f in np.linspace(0, 1, 7)]
        rohr(w.frei, blatt, .010, RAHMEN, 5)
        for a, f in ((.10, 2), (.02, 3)):
            rohr(w.frei, [auf(a, 1.13, .02), auf(a + .10, 1.30, .045), blatt[f] + (0, .02, .01)], .009, RAHMEN, 5)
        for vz in (-1, 1):  # Spiegel an Armen von der Dachkante
            p = auf(vz * .93, 2.70, 0)
            a = p + (vz * .16, .20, .02)
            rohr(w.frei, [p, p + (vz * .10, .16, .05), a, a - (0, 0, .16)], .016, RAHMEN, 6, deckel=False)
            kissen(w.frei, a - (0, 0, .36), (.085, .055, .20), RAHMEN, .55, 14, 6, dreh=vz * 12)
            viereck(w.extra.setdefault('spiegel', Netz()), *(a + (vz * .008 + b, -.062, h - .36) for b, h in ((-.065, -.17), (.065, -.17), (.065, .17), (-.065, .17))), (0, -1, 0), SPIEGEL)
    # oben auf dem Bug: Leuchte, dahinter die Geräte
    y = 2.95
    z = float(w.dach.hoehe(np.array([0.]), np.array([y]))[0])
    kissen(w.frei, (0, y, z + .02), (.17, .10, .055), RAHMEN, .5, 12, 5)
    if not heck:
        drehteil(w.frei, (0, y + .085, z + .025), 'y', [(0, .036), (.012, .030), (.016, .001)], LICHT, 12)
    w.dachteile.append(Teil(Polygon([(-1, 2.3), (.60, 2.3), (.60, -9), (-1, -9)]), GERAET))
    w.dachkasten(-.6, 1.9)
    w.dachkasten(-2.9, -.8, .40)
    w.dachkasten(-4.5, -3.1, .30)
    # rechte Seite: Einzeltür hinter der Fahrerkabine, Doppeltür in der Mitte
    r, l = w.rechts, w.links
    w.fenster(r, 2.74, 3.80, False, .34)
    w.tuer(1.74, 2.54, 1)
    w.fenster(r, .10, 1.52)
    r.append(Teil(w.feld(.30, 1.32, 2.09, 2.335, .02), RAHMEN))  # kleine Zielanzeige neben der ersten Tür
    w.tuer(-1.52, -.12)
    w.fenster(r, -3.02, -1.75)
    w.fenster(r, -4.42, -3.14)
    # linke Seite: großes Fenster mit Schiebeteil am Fahrerplatz, sonst Scheiben
    w.fenster(l, 1.92, 3.80, False, .34, (2.72,))
    l.append(Teil(shapely.box(k.seite([(2.66, 1.7)])[0][0], 1.72, k.seite([(1.98, 1.7)])[0][0], 1.76), RAHMEN))
    for a, b in ((-.02, 1.28), (-1.44, -.14), (-2.86, -1.56), (-4.42, -2.98)):
        w.fenster(l, a, b)
    for liste in (r, l):
        w.fuge(liste, [(1.62, .24), (1.62, 3.0)], [(-1.63, .24), (-1.63, 1.0)] if liste is r else [(-.08, .24), (-.08, 1.0)], [(-3.08, .24), (-3.08, 1.0)])
        liste += [Teil(w.feld(-4.45, -4.36, .80, .84), '#E8B92018', hoch=.002), Teil(w.feld(2.98, 3.10, .82, .87), BLINKER, hoch=.012, rand=RAHMEN)]
        liste.append(Teil(w.feld(-4.3, -3.9, 2.82, 2.98, .02), GRILL, hoch=-.006))
    w.fahrwerk(1.35)
    w.fahrwerk(-3.0)
    # innen
    w.raum(-4.68, 2.42)
    for y, vz in ((1.10, -1), (.24, 1), (-.62, -1), (-1.44, 1), (-2.30, -1), (-3.12, 1), (-3.98, 1)):
        w.reihe(y, vz, rechts=y > 0 or y < -2)
    for x, y in ((-.16, -.18), (-.16, -1.9), (-.16, .70), (.30, -3.5)):
        w.stange(x, y)
    w.plaetze += [(.55, -.50, 80), (.30, -1.15, -30), (.72, -1.25, 100), (.28, 2.02, 60), (.20, -2.35, 180)]
    m = w.innen
    if heck:  # Sitzbank vor der Heckscheibe, Boden bis in die Rundung
        for x in (-.66, -.22, .22, .66):
            w.sitz(x, 2.70, -1)
        kasten(m, (0, 2.74, BODEN + .20), (.90, .16, .20), SCHALE_)
        kasten(m, (0, 3.22, .82), (.96, .02, .46), WAND)
        viereck(m, (-1.02, 2.42, BODEN), (1.02, 2.42, BODEN), (1.02, 3.1, BODEN), (-1.02, 3.1, BODEN), (0, 0, 1), BELAG)
        viereck(m, (-1.0, 2.42, DECKE), (1.0, 2.42, DECKE), (.86, 3.5, DECKE - .06), (-.86, 3.5, DECKE - .06), (0, 0, -1), WAND)
    else:  # Führerstand
        viereck(m, (-1.02, 2.42, BODEN), (1.02, 2.42, BODEN), (.92, 4.0, BODEN), (-.92, 4.0, BODEN), (0, 0, 1), INNEN)
        viereck(m, (-1.0, 2.42, DECKE), (1.0, 2.42, DECKE), (.86, 3.7, DECKE - .10), (-.86, 3.7, DECKE - .10), (0, 0, -1), INNEN)
        kasten(m, (-.42, 2.38, .82), (.68, .025, .46), WAND)
        kasten(m, (-.42, 2.38, 2.45), (.68, .025, .17), INNEN)
        for x in (-1.08, .24):
            rohr(m, [(x, 2.38, BODEN), (x, 2.38, DECKE)], .025, INNEN, 6, deckel=False)
        # Pult, folgt vorn der gewölbten Scheibe
        P = []
        for a in np.linspace(-1, 1, 11):
            q = np.array([an(abs(a) * .88, 1.12)])
            v = float(k.punkt(q)[0, 1]) - .06
            b = 3.72 - .12 * (1 - a * a) + .10 * a * a
            P.append([(a * .88, *p) for p in ((max(v, b + .1), 1.10), ((v + b) / 2 + .05, 1.15), (b + .16, 1.17), (b + .10, 1.12), (b - .06, 1.04), (b - .08, .98), (b + .02, .90), (b + .10, BODEN))])
        gitter(m, P, INNEN)
        for x, y, h, b, t in ((0, 3.72, 1.185, .16, 10), (.36, 3.76, 1.19, .11, -6), (-.36, 3.76, 1.19, .11, -6)):  # Anzeigen
            kissen(m, (x, y, h), (b, .02, .075), RAHMEN, .4, 10, 4, kipp=-35)
        rohr(m, [(-.42, 3.62, 1.06), (-.42, 3.60, 1.17)], .012, CHROM, 5, deckel=False)
        kissen(m, (-.42, 3.60, 1.185), (.028, .028, .030), GUMMI, .8, 8, 4)
        y, z = 3.02, BODEN + .50
        kissen(m, (0, y, z), (.24, .24, .07), STOFF, .5, 12, 5, kipp=5)
        platte(m, (0, y - .40, z + .38), (.24, .38), .05, STOFF, -10, .10)
        platte(m, (0, y - .50, z + .88), (.13, .09), .04, STOFF, -8, .04)
        saeule(m, 0, y, [(.20, BODEN), (.20, BODEN + .04), (.06, BODEN + .07), (.06, z - .05)], INNEN, 10)
        w.extra['fahrer'] = (0, y, z + .07 - .45)
    # Zielanzeige: Lage und Neigung der Scheibe davor
    haut = lambda x, z: float(k.punkt(np.array([an(abs(x), z)]))[0, 1])
    tafel = lambda z: haut(.78, z) - .03  # ebene Tafel hinter der gewölbten Scheibe
    unten, oben = 2.47, 2.84
    viereck(w.frei, (-.79, tafel(unten), unten), (.79, tafel(unten), unten), (.79, tafel(oben), oben), (-.79, tafel(oben), oben), (0, 1, 0), GUMMI)
    for z, vz in ((unten, 1), (oben, -1)):
        for a, b in zip(np.linspace(-.79, .79, 9), np.linspace(-.79, .79, 9)[1:]):
            viereck(w.frei, (a, tafel(z), z), (b, tafel(z), z), (b, haut(b, z) - .01, z), (a, haut(a, z) - .01, z), (0, 0, vz), GUMMI)
    w.extra['anzeige'] = [0, tafel(2.655) + .012, 2.655, math.degrees(math.atan2(tafel(unten) - tafel(oben), oben - unten))]
    q = np.array([an(0, .985)])
    p, n = k.punkt(q)[0], k.normale(q)[0]
    w.extra['nummer'] = [*(p + n * .016), math.degrees(math.atan2(n[2], n[1]))]
    if heck:  # im Spiel steht es umgekehrt
        w.rechts, w.links = w.links, w.rechts
        w.innen = spiegelbild(w.innen)
        w.sitze = [(-x, y, vz) for x, y, vz in w.sitze]
        w.plaetze = [(-x, y, -a) for x, y, a in w.plaetze]
    return w


def affinity_spiegel(form):
    from shapely import affinity
    return affinity.scale(form, -1, 1, origin=(0, 0))


def mitte():
    w = Kasten(7.0)
    k, r, l = w.k, w.rechts, w.links
    w.vorn += anstrich(w)
    w.fenster(r, 2.18, 3.36)
    w.tuer(.60, 2.00)
    w.fenster(r, -.40, .40)
    w.tuer(-2.00, -.60)
    w.fenster(r, -3.36, -2.18)
    for i in range(5):
        a = -3.36 + i * 1.354
        w.fenster(l, a, a + 1.29)
    for liste in (r, l):
        w.fuge(liste, *([(y, .24), (y, 1.0)] for y in ((-2.09, 2.09) if liste is r else (-2.2, -.75, .75, 2.2))))
        w.fuge(liste, [(3.5, 2.56), (-3.5, 2.56)])
        liste += [Teil(w.feld(a, a + .09, .80, .84), '#E8B92018', hoch=.002) for a in (-3.4, 3.3)]
        liste.append(Teil(w.feld(-.3, .3, 2.82, 2.98, .02), GRILL, hoch=-.006))
    w.dachteile.append(Teil(Polygon([(-1, 9), (.60, 9), (.60, -9), (-1, -9)]), GERAET))
    w.dachkasten(1.25, 3.2)
    w.dachkasten(-1.10, 1.05, .24, .72, grill=False)
    w.dachkasten(-3.2, -1.30, .38)
    w.fahrwerk(0)
    w.raum(-3.48, 3.48)
    for y, vz in ((2.98, -1), (2.14, 1), (1.28, -1), (.44, 1), (-.42, -1), (-1.26, 1), (-2.12, -1), (-2.96, 1)):
        w.reihe(y, vz, rechts=abs(y) > 2.5)
    for y in (.02, 1.72, -1.70):
        w.stange(-.16, y)
    kasten(w.innen, (.98, 0, .98), (.05, .36, .10), POLSTER)  # Lehne zum Anlehnen zwischen den Türen
    w.plaetze += [(.60, 1.55, 70), (.26, 1.02, -20), (.72, .10, 95), (.55, -1.0, 110), (.30, -1.62, 10), (.24, -2.6, 180), (.72, .85, 60)]
    return w


def balg():
    """Falten zwischen den Teilen, faltenbalg.gdshader biegt sie in Kurven. Gebaut von y = -0,5 bis 0,5"""
    m = Netz()
    form = shapely.orient_polygons(shapely.box(-1.05 + .34, .42 + .34, 1.05 - .34, 3.10 - .34).buffer(.34, quad_segs=4))
    ring = shapely.get_coordinates(form.exterior)[:-1]
    c = np.array([0, 1.75])
    n = 9
    P = [[(*(c + (p - c) * f)[[0]], y, (c + (p - c) * f)[1]) for p in ring] for i in range(2 * n + 1) for y, f in ((-.5 + i / 2 / n, 1. if i % 2 else .945),)]
    gitter(m, P, GUMMI, (False, True))
    innen = shapely.get_coordinates(shapely.orient_polygons(shapely.box(-.60, BODEN, .60, 2.34).buffer(.02, quad_segs=2)).exterior)[:-1]
    Q = [[(x, y, z) for x, z in innen[::-1]] for y in np.linspace(-.5, .5, 5)]
    gitter(m, Q, WAND, (False, True))
    return m


def stromabnehmer():
    """Halbscherenbügel, sein Schleifstück reicht bis an den Fahrdraht"""
    m = Netz()
    rahmen, isolator, kupfer = '#474D5018', '#5E352718', '#7D746818'
    for s in (1, -1):
        for y in (-.7, .6):
            saeule(m, s * .42, y, [(.050, 3.40), (.030, 3.43), (.052, 3.46), (.030, 3.49), (.052, 3.52), (.030, 3.55), (.045, 3.60)], isolator, 8)
        rohr(m, [(s * .42, -.82, 3.62), (s * .42, .72, 3.62)], .028, rahmen, 6)
        rohr(m, [(s * .05, -.86, 4.55), (s * .30, .34, 5.36)], .016, rahmen, 6)
        rohr(m, [(s * .30, .16, 5.38), (s * .30, .52, 5.38)], .016, rahmen, 6)
        for y in (.2, .48):
            rohr(m, [(s * .30, y, 5.38), (s * .30, y, 5.45)], .012, rahmen, 5, deckel=False)
            rohr(m, [(s * .55, y, 5.465), (s * .68, y, 5.45), (s * .80, y, 5.39), (s * .88, y, 5.30)], .014, kupfer, 6)
        rohr(m, [(s * .10, .52, 3.66), (s * .10, .05, 3.80)], .035, '#3B4043' + '18', 8)  # Federn
    for y in (-.7, .6):
        rohr(m, [(-.42, y, 3.62), (.42, y, 3.62)], .028, rahmen, 6)
    rohr(m, [(0, .60, 3.66), (0, -.88, 4.56)], .040, rahmen, 8)
    rohr(m, [(.09, .40, 3.64), (.06, -.80, 4.46)], .012, rahmen, 5)
    rohr(m, [(-.12, -.87, 4.555), (.12, -.87, 4.555)], .034, rahmen, 8)
    for y in (.2, .48):
        kasten(m, (0, y, 5.462), (.56, .018, .014), kupfer)
    return m


if __name__ == '__main__':
    teile, plaetze, zahl = {'Buegel': {'Stein': stromabnehmer()}, 'Balg': {'Stein': balg()}}, {}, {}
    for name, w in (('Kopf', kopf(False)), ('Heck', kopf(True)), ('Mitte', mitte())):
        teile[name] = w.fertig()
        if 'spiegel' in w.extra:
            teile[name]['Glas'].plus(w.extra.pop('spiegel'))
        teile[name + 'Innen'] = {'Stein': w.innen}
        plaetze[name] = {'sitze': w.sitze, 'plaetze': w.plaetze, **w.extra}
    for name, t in teile.items():
        zahl[name] = sum(len(n.i) // 3 for n in t.values())
    schreibe_glb(sys.argv[1] + '/tram.glb', teile, raster=RASTER)
    with open(sys.argv[1] + '/tram.json', 'w', encoding='utf8', newline='\n') as f:
        json.dump(plaetze, f, ensure_ascii=False, separators=(',', ':'), default=lambda v: round(float(v), 3))
    print(zahl, 'zusammen', sum(zahl[n] * k for n, k in {'Kopf': 1, 'Heck': 1, 'Mitte': 2, 'KopfInnen': 1, 'HeckInnen': 1, 'MitteInnen': 2, 'Balg': 3, 'Buegel': 1}.items()))
