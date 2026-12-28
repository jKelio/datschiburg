"""Gewölbtes Blech für die Autos (autos.py). Eine Karosserie besteht aus Schalen (Unterbau, Kabine) und Deckeln (Haube, Dach).
Türfugen, Lichter, Scheiben und Radläufe sind Vielecke auf der Abwicklung einer Schale, so folgen sie jeder Rundung ohne Spalt.
Gerechnet wird die rechte Hälfte, spiegelbild() liefert die linke. x = rechts, y = vorn, z = oben, alles in Metern."""
import math
from collections import defaultdict
from dataclasses import dataclass
import numpy as np
import shapely
from shapely.geometry import LineString, Polygon
from geo import Netz, hexrgb

RASTER = 2000  # alle Ecken liegen auf halben Millimetern, so passen Nachbarn genau aneinander
BIEGUNG = math.radians(80)  # so weit biegt sich eine Schale oben nach innen, den Rest übernimmt die Wölbung des Deckels

# Stoffe: Farbe, dahinter die Nummer, an der fahrzeug.gdshader sie erkennt. Beides steht in den Ecken, die Nummer im Alphakanal.
LACK, FUGE, GUMMI, RAHMEN, PLASTIK, CHROM = '#FFFFFF01', '#FFFFFF02', '#1C1E2203', '#15181C04', '#34383E05', '#CDD3D806'
FELGE, FELGENTIEFE, SCHEIBENBREMSE, REFLEKTOR, LICHT, BLINKER = '#C6CCD207', '#2A2D3208', '#8A8E9209', '#A9BBC60A', '#F6F8F40B', '#F0A0300C'
ROT, DUNKELROT, SCHILD, EURO, STOFF, LEDER = '#D42A200D', '#8E1A170E', '#F4F4F00F', '#1B4FA010', '#2E303611', '#7A5038' + '12'
INNEN, CREME, REIFEN, GRILL, LEUCHTGELB, KLARGLAS = '#3A3C4013', '#EFE6CF15', '#1C1E2216', '#17191C17', '#F6C62B18', '#E4E8E919'
SIEGEL, PLAKETTE = '#A9AEB30F', '#D9822B0F'  # auf dem Kennzeichen
LEUCHTE = '#FFFFFF1B'  # Lichtband an der Decke. Nummer 18 ist Kunststoff in beliebiger Farbe, 1A dasselbe im Innenraum.
# Glas ist durchsichtig (scheibe.gdshader), dort steht hinten statt der Nummer, wie viel Licht es schluckt. Ganz dicht ist nur ein Spiegel.
GLAS, GETOENT, KLAR, SPIEGEL = '#0A0E104A', '#06080AC8', '#C8D2D612', '#D8DDE0FF'


def kurve(punkte):
    """Glatte Kurve durch [(x, y), …] ohne Überschwingen, außerhalb bleibt der Randwert stehen"""
    x, y = (np.array(v, float) for v in zip(*sorted(punkte)))
    if len(x) == 1:
        return lambda q: np.full(np.shape(q), y[0])
    h, d = np.diff(x), np.diff(y) / np.diff(x)
    m = np.r_[d[0], np.zeros(len(x) - 2), d[-1]]
    for i in range(1, len(x) - 1):
        if d[i - 1] * d[i] > 0:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (a + b) / (a / d[i - 1] + b / d[i])

    def f(q):
        q = np.clip(np.asarray(q, float), x[0], x[-1])
        i = np.clip(np.searchsorted(x, q) - 1, 0, len(x) - 2)
        t = (q - x[i]) / h[i]
        return y[i] * (1 + 2 * t) * (1 - t) ** 2 + m[i] * h[i] * t * (1 - t) ** 2 + y[i + 1] * t * t * (3 - 2 * t) + m[i + 1] * h[i] * t * t * (t - 1)
    return f


class Schale:
    """Wand rund um den Wagen, waagerecht geschnitten ein Kasten mit runden Ecken. Auf der Abwicklung läuft s von der vorderen Mitte
    um die rechte Seite bis zur hinteren Mitte, v ist die Höhe und oben in der Rundung die Länge auf ihr.
    Im Umlauf ist t = 0 vorn in der Mitte, 1 und 2 sind die Enden der geraden Seite, 3 ist hinten in der Mitte.
    breite, vorn, hinten, ecke_v und ecke_h hängen von der Höhe ab, unten, oben und kehle (Radius der Rundung) von t.
    form: 2 = Ellipse, größer = kantiger. taille: so viel schmaler wird der Wagen vorn und hinten."""
    gespiegelt = True  # von außen gesehen läuft s nach links

    def __init__(k, breite, vorn, hinten, ecke_v, ecke_h, form, unten, oben, kehle, zref, taille=(0., 0.), mitte=0., beule=None):
        k.breite, k.vorn_, k.hinten_, k.ecke_v, k.ecke_h = breite, vorn, hinten, ecke_v, ecke_h
        k.form, k.taille, k.mitte, k.beule, k.lager = form, taille, mitte, beule, {}
        u = np.linspace(0, 1, 900) ** 2.4
        k.T = np.unique(np.r_[u, np.linspace(1, 2, 400), 3 - u])
        x, y, _, _ = k.lage(k.T, zref)
        k.S = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(y)))]
        k.ende = k.S[-1]
        k.y = lambda t: np.interp(t, k.T, y)  # Stelle längs des Wagens
        k.unten, k.oben, k.kehle = unten, oben, kehle

    def lage(k, t, z):
        """Ort und Richtung nach außen im waagerechten Schnitt"""
        t, z = (np.array(q, float) for q in np.broadcast_arrays(t, z))
        B, F, H, yv, yh = (f(z) for f in (k.breite, k.vorn_, k.hinten_, k.ecke_v, k.ecke_h))
        x, y, nx, ny = B.copy(), yv + (yh - yv) * (t - 1), np.ones(t.shape), np.zeros(t.shape)
        for m, w, ende, ecke, p, vz in ((t < 1, t, F, yv, k.form[0], 1), (t > 2, 3 - t, H, yh, k.form[1], -1)):
            if m.any():
                w = np.clip(w[m], 0, 1) * math.pi / 2
                X, Y, b = np.sin(w) ** (2 / p), np.cos(w) ** (2 / p), np.abs(ende - ecke)[m]
                x[m], y[m] = B[m] * X, ecke[m] + vz * b * Y
                gx, gy = X ** (p - 1) / B[m], Y ** (p - 1) / b
                l = np.hypot(gx, gy)
                nx[m], ny[m] = gx / l, vz * gy / l
        d = y - k.mitte
        x *= 1 - np.where(d > 0, k.taille[0] * (d / (F - k.mitte)) ** 2, k.taille[1] * (d / (H - k.mitte)) ** 2)
        return x, y, nx, ny

    def v_oben(k, t):
        r = k.kehle(t)
        return k.oben(t) + r * (BIEGUNG - math.sin(BIEGUNG))

    def punkt(k, q):
        s, v = q[:, 0], q[:, 1]
        seite = np.where((s < 0) | (s > k.ende), -1., 1.)
        s = np.where(s > k.ende, 2 * k.ende - s, np.abs(s))
        t = np.interp(s, k.S, k.T)
        r = k.kehle(t)
        zk = k.oben(t) - r * math.sin(BIEGUNG)
        a = np.clip((v - zk) / r, 0, BIEGUNG + .3)
        z = np.where(v > zk, zk + r * np.sin(a), v)
        x, y, nx, ny = k.lage(t, z)
        d = r * (np.cos(a) - 1)
        if k.beule:
            d = d + k.beule(y, z) * nx ** 2
        return np.stack([(x + d * nx) * seite, y + d * ny, z], 1)

    def normale(k, q, e=.0015):
        quer, hoch = k.punkt(q + (e, 0)) - k.punkt(q - (e, 0)), k.punkt(q + (0, e)) - k.punkt(q - (0, e))
        n = np.cross(hoch, quer)
        return n / np.linalg.norm(n, axis=1)[:, None]

    # -------------------------------- vom Aufriss auf die Abwicklung
    def _schnitt(k, z):
        z = round(float(z), 3)
        if z not in k.lager:
            k.lager[z] = k.lage(k.T, z)[:2]
        return k.lager[z]

    def _v(k, s, z):
        t = np.interp(s, k.S, k.T)
        r, zo = float(k.kehle(t)), float(k.oben(t))
        zk = zo - r * math.sin(BIEGUNG)
        if z <= zk:
            return z
        return zk + r * math.asin((z - zk) / r) if z < zo else float(k.v_oben(t)) + z - zo

    def seite(k, punkte):
        """[(y, z), …] aus der Seitenansicht"""
        aus = []
        for y, z in dicht(punkte):
            s = float(np.interp(-y, -k._schnitt(z)[1], k.S))
            aus.append((s, k._v(s, z)))
        return aus

    def vorn(k, punkte, hinten=False):
        """[(x, z), …] aus der Ansicht von vorn, x >= 0"""
        aus = []
        for x, z in dicht(punkte):
            m = k.T >= 2 if hinten else k.T <= 1
            X, S = k._schnitt(z)[0][m], k.S[m]
            s = float(np.interp(x, X[::-1], S[::-1]) if hinten else np.interp(x, X, S))
            aus.append((s, k._v(s, z)))
        return aus

    def hinten(k, punkte):
        return k.vorn(punkte, True)

    def blick(k, grad):
        """Stelle s, an der das Blech in diese Richtung schaut: 0 = nach vorn, 45 = Ecke, 180 = nach hinten"""
        _, _, nx, ny = k.lage(k.T, k.zmitte())
        return float(np.interp(grad, np.degrees(np.unwrap(np.arctan2(nx, ny))), k.S))

    def spalten(k, winkel=13., weit=.55, stich=.004):
        """Stellen für senkrechte Rasterlinien: dicht in den Ecken, weit an der Seite. Dazwischen weicht das Blech höchstens um stich von der Geraden ab"""
        x, y = k._schnitt(k.zmitte())
        s = sorted({0., k.ende, *(k.blick(g) for g in np.linspace(0, 180, round(180 / winkel) + 1) if abs(g - 90) > winkel * .4), float(np.interp(1, k.T, k.S)), float(np.interp(2, k.T, k.S))})
        aus = [s[0]]
        for a, b in zip(s, s[1:]):
            if b - a < .02 and b < k.ende:
                continue
            m = (k.S >= aus[-1]) & (k.S <= b)
            p, q = np.array([x[m][0], y[m][0]]), np.array([x[m][-1], y[m][-1]])
            ab = np.abs((x[m] - p[0]) * (q[1] - p[1]) - (y[m] - p[1]) * (q[0] - p[0])).max() / max(math.dist(p, q), 1e-6)
            n = max(1, math.ceil((b - aus[-1]) / weit - .05), math.ceil(math.sqrt(ab / stich) - .1))
            aus += [aus[-1] + (b - aus[-1]) * j / n for j in range(1, n + 1)]
        return aus

    def zmitte(k):
        return float(k.unten(1.5) + k.oben(1.5)) / 2

    def netzlinien(k, spalten, zeilen, rundung=(0., .5)):
        """Bereich der Abwicklung und Rasterlinien. zeilen: Anteile der Höhe bis zum Ansatz der Rundung"""
        s = np.array(spalten)
        t = np.interp(s, k.S, k.T)
        u, o, r = k.unten(t), k.v_oben(t), k.kehle(t)
        zk = o - r * BIEGUNG
        o = o + .008  # reicht ein Stück unter den Deckel, sonst blitzt an der Naht der Himmel durch
        bereich = Polygon([*zip(s, u), *zip(s[::-1], o[::-1])])
        linien = [LineString([(a, b), (a, c)]) for a, b, c in zip(s[1:-1], u[1:-1], o[1:-1])]
        linien += [LineString([*zip(s, u + (zk - u) * f)]) for f in zeilen if f < 1] + [LineString([*zip(s, zk + r * BIEGUNG * f)]) for f in rundung]
        return bereich, linien


class Deckel:
    """Haube, Heckdeckel oder Dach: liegt auf dem oberen Rand einer Schale und wölbt sich zur Mitte hin um woelbung(y) auf"""
    gespiegelt = False

    def __init__(d, schale, woelbung):
        P = schale.punkt(np.stack([schale.S, schale.v_oben(schale.T)], 1))
        d.enden = []  # vorn und hinten, wo sich der Rand rundet: Mittelpunkt, Winkel und Abstand des Rands
        for m, vz in ((schale.T <= 1, 1), (schale.T >= 2, -1)):
            m0 = P[m][-1 if vz > 0 else 0, 1]
            w = np.arctan2(P[m][:, 0], vz * (P[m][:, 1] - m0))
            i = np.argsort(w)
            d.enden.append((m0, vz, w[i], np.hypot(P[m][:, 0], P[m][:, 1] - m0)[i]))
        i = np.argsort(P[:, 1])
        d.x, d.y, d.z = P[i].T
        d.schale, d.woelbung, d.saum = schale, woelbung, None
        d.g = np.linspace(d.y[0], d.y[-1], 300)  # Randhöhe geglättet, sonst liefe jeder Knick an einer Ecke quer über die Haube
        n = round(.12 / (d.g[1] - d.g[0]))
        kern = np.hanning(2 * n + 1)
        d.zg = np.convolve(np.pad(np.interp(d.g, d.y, d.z), n, mode='reflect', reflect_type='odd'), kern / kern.sum(), 'valid')

    def anteil(d, x, y):
        """0 in der Mitte, 1 am Rand"""
        x = np.abs(x)
        r = x / np.maximum(np.interp(y, d.y, d.x), .02)
        for m0, vz, w, l in d.enden:
            r = np.where(vz * (y - m0) > 0, np.hypot(x, y - m0) / np.interp(np.arctan2(x, vz * (y - m0)), w, l), r)
        return r

    def hoehe(d, x, y):
        return np.interp(y, d.g, d.zg) + d.woelbung(y) * (1 - np.minimum(d.anteil(x, y), 1.2) ** 2)

    def punkt(d, q):
        z = d.hoehe(q[:, 0], q[:, 1])
        if d.saum is not None:  # am Rand genau auf Höhe der Schale, die dort aus geraden Stücken besteht
            p = shapely.points(q)
            f = np.clip(shapely.distance(p, d.saum) / .08, 0, 1)
            z = z * f + np.interp(shapely.line_locate_point(d.saum, p), *d.saumhoehe) * (1 - f)
        return np.stack([q[:, 0], q[:, 1], z], 1)

    def normale(d, q, e=.004):
        h = lambda x, y: d.hoehe(q[:, 0] + x, q[:, 1] + y)
        n = np.stack([(h(-e, 0) - h(e, 0)) / 2 / e, (h(0, -e) - h(0, e)) / 2 / e, np.ones(len(q))], 1)
        return n / np.linalg.norm(n, axis=1)[:, None]

    def bereich(d, spalten):
        k = d.schale
        P = k.punkt(np.stack([spalten, k.v_oben(np.interp(spalten, k.S, k.T))], 1))
        P[0, 0] = P[-1, 0] = 0.
        d.saum = LineString(P[:, :2])
        d.saumhoehe = np.append(0, np.cumsum(np.hypot(*np.diff(P[:, :2], axis=0).T))), P[:, 2]
        assert d.saum.is_simple, 'Rundung oben (kehle) ist an einer Ecke zu groß, das Blech faltet sich'
        return Polygon(P[:, :2])

    def raster(d, abstand=.24, ringe=(.33, .66)):
        """Querlinien im Abstand und verkleinerte Abbilder des Rands"""
        y0, y1 = d.y[0], d.y[-1]
        n = max(2, round((y1 - y0) / abstand))
        P = shapely.get_coordinates(d.saum)
        a, b = d.enden[1][0], d.enden[0][0]
        mitte = np.clip(P[:, 1], a, b)
        return [LineString([(0, y), (2, y)]) for y in np.linspace(y0, y1, n + 1)[1:-1]] + [LineString([*zip(P[:, 0] * f, mitte + (P[:, 1] - mitte) * f)]) for f in ringe]


# ---------------------------------------------------------------- Formen
def dicht(punkte, weit=.15):
    """Zwischenpunkte einfügen, damit Geraden auch auf gewölbtem Blech gerade bleiben"""
    return list(shapely.segmentize(LineString(punkte), weit).coords) if len(punkte) > 1 else punkte


def rund(punkte, r=.03, n=2):
    """Vieleck mit runden Ecken"""
    f = punkte if hasattr(punkte, 'buffer') else Polygon(punkte)
    if not f.is_valid:
        f = f.buffer(0)
    f = f.buffer(-r, quad_segs=n).buffer(r, quad_segs=n)
    return f.simplify(.0008)


def strich(punkte, breite=.006):
    return LineString(punkte).buffer(breite / 2, cap_style='flat', join_style='mitre')


def umriss(form, breite=.006):
    return form.exterior.buffer(breite / 2, join_style='mitre', quad_segs=2) if form.geom_type == 'Polygon' else shapely.union_all([umriss(f, breite) for f in form.geoms])


def kreis(a, b, r, n=6, rb=None):
    """Kreis oder Ellipse, n Ecken je Viertel"""
    return [(a + r * math.cos(w), b + (rb or r) * math.sin(w)) for w in (math.pi * i / 2 / n for i in range(4 * n))]


@dataclass
class Teil:
    """Vieleck auf der Abwicklung. farbe None = Loch, tief = so weit innen (x) endet die Auskleidung des Lochs"""
    form: object
    farbe: str = None
    stoff: str = 'Stein'
    hoch: float = 0.   # steht vor dem Blech (oder liegt vertieft, dann negativ)
    rand: str = None   # Farbe der Kante, sonst wie das höhere Teil
    tief: float = None

    def __post_init__(t):
        if t.farbe and t.farbe.endswith('02'):  # Fugen sind dunkler Lack und verblassen in der Ferne
            t.stoff = 'Lack'


def hinzu(m, P, N, farbe, uv=None, uv2=(0., 0.)):
    """Dreiecke [n, 3, 3] mit eigenen Normalen, die Drehrichtung richtet sich nach ihnen. uv = [n, 3, 2]"""
    P, N = np.round(np.array(P, float) * RASTER) / RASTER, np.array(N, float)
    U = np.zeros((len(P), 3, 2)) if uv is None else np.array(uv, float)
    if not len(P):
        return
    n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    P, N, U = (q[np.linalg.norm(n, axis=1) > 1e-9] for q in (P, N, U))
    um = np.einsum('ij,ij->i', np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), N.sum(1)) < 0
    P[um], N[um], U[um] = P[um][:, ::-1], N[um][:, ::-1], U[um][:, ::-1]
    P, N, b = P.reshape(-1, 3), N.reshape(-1, 3), len(m.v)
    m.v += [(x, z, -y) for x, y, z in P.tolist()]
    m.n += [(x, z, -y) for x, y, z in N.tolist()]
    m.u += [tuple(q) for q in U.reshape(-1, 2).tolist()]
    m.w += [uv2] * len(P)
    m.c += [(*hexrgb(farbe), int(farbe[7:], 16) / 255 if len(farbe) == 9 else 1.)] * len(P)
    m.i += range(b, b + len(P))


def viereck(m, a, b, c, d, n, farbe, uv2=(0., 0.)):
    """Ebene Fläche, n zeigt grob nach außen"""
    a, b, c, d = (np.array(p, float) for p in (a, b, c, d))
    q = np.cross(c - a, d - b)
    if np.linalg.norm(q) < 1e-9:
        return
    q = q / np.linalg.norm(q) * (1 if q @ np.array(n, float) >= 0 else -1)
    hinzu(m, [[a, b, c], [a, c, d]], [[q] * 3] * 2, farbe, uv2=uv2)


def ohne_flache(q, i, teil):
    """Dreiecke, deren Ecken auf einer Geraden liegen, gehen im Nachbarn auf. Auf gewölbtem Blech wären sie sonst Risse.
    q = Dreiecke [n, 3, 2], i = Nummer ihres Felds, teil = Nummer ihres Bauteils, nur darin dürfen sie Kanten tauschen"""
    T, an = [[tuple(p) for p in t] for t in q.tolist()], defaultdict(set)
    for n, t in enumerate(T):
        for a in range(3):
            an[teil[n], frozenset((t[a], t[a - 1]))].add(n)

    def setze(n, neu):
        for t, tu in ((T[n], 'discard'), (neu, 'add')):
            for a in range(3 if t else 0):
                getattr(an[teil[n], frozenset((t[a], t[a - 1]))], tu)(n)
        T[n] = neu
    for _ in range(6):
        fertig = True
        for n, t in enumerate(T):
            if not t:
                continue
            l = [math.dist(t[a], t[a - 2]) for a in range(3)]  # gegenüber der Ecke a - 1
            k = l.index(max(l))
            A, B, C = t[k], t[k - 1], t[k - 2]                 # A und C an der langen Seite
            if abs((B[0] - A[0]) * (C[1] - A[1]) - (B[1] - A[1]) * (C[0] - A[0])) > .0003 * max(l):
                continue
            nachbar = an[teil[n], frozenset((A, C))] - {n}
            if not nachbar:  # am Rand des Bauteils schließt es die Lücke zum nächsten
                continue
            fertig, m = False, nachbar.pop()
            D = next(p for p in T[m] if p not in (A, C))
            setze(m, [B, C, D])
            setze(n, [A, B, D])
        if fertig:
            break
    da = [n for n, t in enumerate(T) if t]
    return np.array([T[n] for n in da]), i[da]


def belege(netze, karte, bereich, teile, linien, grund=('Lack', LACK), tuer=None):
    """Legt teile auf den Bereich einer Schale oder eines Deckels, spätere über frühere, und zerlegt alles lückenlos in Dreiecke.
    Wo Teile verschieden hoch liegen, entsteht eine Kante. tuer = (Vieleck auf der Abwicklung, Scharnier): Was darin liegt,
    bekommt das Scharnier (x, z wie im Spiel) als UV2 und geht im Spiel auf. Ihr Rand trennt das Netz, kein Dreieck reicht
    über ihn."""
    for t in teile:
        t.form = shapely.simplify(t.form, .0015)
    if tuer:
        linien = [*linien, tuer[0].boundary]
    zug = [shapely.intersection(l, bereich) for l in [*linien, *(shapely.boundary(t.form) for t in teile)]]
    zug = [g for z in zug for g in shapely.get_parts(z) if g.geom_type in ('LineString', 'LinearRing')]
    netz = shapely.union_all([bereich.exterior, *zug], grid_size=.0004)
    felder = [f for f in shapely.get_parts(shapely.polygonize(shapely.get_parts(netz))) if f.area > 1e-7]
    ort = shapely.get_coordinates(shapely.point_on_surface(felder))
    innen = shapely.contains_xy(bereich, ort[:, 0], ort[:, 1])
    felder, ort = [f for f, i in zip(felder, innen) if i], ort[innen]
    auf = shapely.contains_xy(tuer[0], ort[:, 0], ort[:, 1]) if tuer else np.zeros(len(felder), bool)  # gehört zur Tür
    wer = np.full(len(felder), -1)
    for i, t in enumerate(teile):
        shapely.prepare(t.form)
        wer[shapely.contains_xy(t.form, ort[:, 0], ort[:, 1])] = i
    hoch = np.array([t.hoch for t in teile] + [0.])  # wer = -1 greift auf das letzte
    da = np.array([t.farbe is not None for t in teile] + [True])

    # Flächen
    ecken, i = shapely.get_parts(shapely.constrained_delaunay_triangles(np.array(felder, object)), return_index=True)
    q, i = ohne_flache(shapely.get_coordinates(ecken).reshape(-1, 4, 2)[:, :3], i, (wer * 2 + auf)[i])
    mitte = q.mean(1, keepdims=True)
    weg = mitte - q
    nah = q + weg / np.maximum(np.linalg.norm(weg, axis=2, keepdims=True), 1e-6) * np.minimum(.0015, np.linalg.norm(weg, axis=2, keepdims=True) / 2)
    N = karte.normale(nah.reshape(-1, 2)).reshape(-1, 3, 3)
    P = (karte.punkt(q.reshape(-1, 2)) + karte.normale(q.reshape(-1, 2)) * np.repeat(hoch[wer[i]], 3)[:, None]).reshape(-1, 3, 3)
    for w in np.unique(wer):
        if da[w]:
            stoff, farbe = (teile[w].stoff, teile[w].farbe) if w >= 0 else grund
            for a in (False, True):
                m = (wer[i] == w) & (auf[i] == a)
                hinzu(netze[stoff], P[m], N[m], farbe, uv2=tuer[1] if a and tuer else (0., 0.))

    # Kanten zwischen verschieden hohen Teilen und Auskleidung der Löcher
    kanten, links = defaultdict(list), {}
    for j, f in enumerate(shapely.orient_polygons(np.array(felder, object))):  # das Feld liegt links seiner Kanten
        for r in (f.exterior, *f.interiors):
            c = [tuple(p) for p in np.round(shapely.get_coordinates(r), 5).tolist()]
            for a, b in zip(c, c[1:]):
                kanten[min(a, b), max(a, b)].append(j)
                links[a, b] = j
    for (a, b), j in kanten.items():
        if len(j) != 2:
            continue
        o, u = sorted(j, key=lambda n: (da[wer[n]], hoch[wer[n]]))[::-1]
        if da[wer[u]] and hoch[wer[o]] - hoch[wer[u]] < .0005 or not da[wer[o]]:
            continue
        if links[a, b] != o:
            a, b = b, a
        e = np.array([a, b])
        p, n = karte.punkt(e), karte.normale(e)
        quer = (e[1] - e[0])[::-1] * (1, -1) / np.linalg.norm(e[1] - e[0]) * .001  # vom höheren Feld weg
        hin = np.subtract(*karte.punkt(e.mean(0) + [quer, -quer]))
        A, B = p + n * hoch[wer[o]]
        if da[wer[u]]:
            C, D = p + n * hoch[wer[u]]
            oben, tiefer = teile[wer[o]] if wer[o] >= 0 else None, teile[wer[u]] if wer[u] >= 0 else None
            if oben is None or oben.hoch <= 0:  # Rand einer Vertiefung
                stoff, farbe = 'Stein', tiefer.rand or tiefer.farbe
            else:
                stoff, farbe = ('Stein', oben.rand) if oben.rand else (oben.stoff, oben.farbe)
            viereck(netze[stoff], A, B, D, C, hin, farbe, tuer[1] if auf[o] else (0., 0.))
        else:
            t = teile[wer[u]]
            C, D = A * (0, 1, 1) + (t.tief, 0, 0), B * (0, 1, 1) + (t.tief, 0, 0)
            viereck(netze['Stein'], A, B, D, C, hin * (0, 1, 1), t.rand, tuer[1] if auf[o] else (0., 0.))
    return [(teile[w], [f for f, x in zip(felder, wer) if x == w]) for w in np.unique(wer) if w >= 0 and not da[w]]


def spiegelbild(m):
    """Linkes Gegenstück als eigenes Netz"""
    g = Netz()
    g.v, g.n = [(-x, y, z) for x, y, z in m.v], [(-x, y, z) for x, y, z in m.n]
    g.u, g.w, g.c = [*m.u], [*m.w], [*m.c]
    g.i = [m.i[j + k] for j in range(0, len(m.i), 3) for k in (0, 2, 1)]
    return g


# ---------------------------------------------------------------- freie Körper
def gitter(m, P, farbe, ring=(False, False), uv=None, uv2=(0., 0.)):
    """Gewölbte Fläche aus einem Punktraster [n, k, 3], ring: in dieser Richtung geschlossen. Außen liegt, wohin d/di × d/dk zeigt.
    uv = Bildkoordinaten [n, k, 2]"""
    P = np.array(P, float)

    def ableitung(achse, zu):
        if zu:
            return np.roll(P, -1, achse) - np.roll(P, 1, achse)
        return np.gradient(P, axis=achse)
    N = np.cross(ableitung(0, ring[0]), ableitung(1, ring[1]))
    l = np.linalg.norm(N, axis=2, keepdims=True)
    schwer = N.sum((0, 1), keepdims=True) if not all(ring) else 0
    N = np.where(l > 1e-9, N / np.maximum(l, 1e-9), 0)
    leer = (l < 1e-9)[..., 0]
    if leer.any():  # Pole: Richtung der Nachbarn
        for i, k in zip(*np.nonzero(leer)):
            i2 = 1 if i == 0 else i - 1
            n = N[i2].sum(0) if i in (0, len(P) - 1) else N[i, :].sum(0)
            N[i, k] = n / max(np.linalg.norm(n), 1e-9)
    n, k = P.shape[:2]
    D, E, U = [], [], []
    for i in range(n if ring[0] else n - 1):
        for j in range(k if ring[1] else k - 1):
            e = [(i, j), ((i + 1) % n, j), ((i + 1) % n, (j + 1) % k), (i, (j + 1) % k)]
            for t in ((0, 1, 2), (0, 2, 3)):
                D.append([P[e[x]] for x in t])
                E.append([N[e[x]] for x in t])
                if uv is not None:
                    U.append([uv[e[x]] for x in t])
    hinzu(m, D, E, farbe, U or None, uv2)


def kissen(m, mitte, halb, farbe, e=.55, seg=10, ringe=6, dreh=0., kipp=0.):
    """Rundlicher Kasten. e = 1 Ellipsoid, kleiner = kantiger. dreh um die Hochachse, kipp um die Querachse (Grad)"""
    g = lambda c: np.sign(c) * np.abs(c) ** e
    a = np.linspace(0, 2 * math.pi, seg, endpoint=False) + math.pi / seg
    b = np.linspace(-math.pi / 2, math.pi / 2, ringe + 1)
    P = np.stack([np.outer(g(np.cos(a)), g(np.cos(b))) * halb[0], np.outer(g(np.sin(a)), g(np.cos(b))) * halb[1], np.outer(np.ones(seg), g(np.sin(b))) * halb[2]], 2)
    k, d = math.radians(kipp), math.radians(dreh)
    P = P @ np.array([[1, 0, 0], [0, math.cos(k), math.sin(k)], [0, -math.sin(k), math.cos(k)]]) @ np.array([[math.cos(d), math.sin(d), 0], [-math.sin(d), math.cos(d), 0], [0, 0, 1]])
    gitter(m, P + np.array(mitte, float), farbe, (True, False))


def kasten(m, mitte, halb, farbe, dreh=0., kipp=0.):
    """Kantiger Kasten"""
    k, d = math.radians(kipp), math.radians(dreh)
    M = np.array([[1, 0, 0], [0, math.cos(k), math.sin(k)], [0, -math.sin(k), math.cos(k)]]) @ np.array([[math.cos(d), math.sin(d), 0], [-math.sin(d), math.cos(d), 0], [0, 0, 1]])
    for achse in range(3):
        a, b = (achse + 1) % 3, (achse + 2) % 3
        for vz in (-1, 1):
            E = np.zeros((4, 3))
            E[:, achse], E[:, a], E[:, b] = vz, (-1, 1, 1, -1), (-1, -1, 1, 1)
            viereck(m, *(E * halb @ M + np.array(mitte, float)), np.eye(3)[achse] * vz @ M, farbe)


def rohr(m, punkte, r, farbe, seg=6, zu=False, flach=1., deckel=True):
    """Stab oder Leiste entlang einer Linie. flach < 1 drückt den Querschnitt in der Höhe zusammen, zu = Ring"""
    p = np.array(punkte, float)
    d = np.roll(p, -1, 0) - np.roll(p, 1, 0) if zu else np.gradient(p, axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None]
    fest = np.array((0, 0, 1.)) if np.abs(d[:, 2]).max() < .95 else np.array((1., 0, 0)) if np.abs(d[:, 0]).max() < .95 else np.array((0, 1., 0))
    q = np.cross(d, fest)
    q /= np.linalg.norm(q, axis=1)[:, None]
    h = np.cross(q, d)
    r = np.broadcast_to(np.asarray(r, float), len(p))
    w = np.linspace(0, 2 * math.pi, seg, endpoint=False) + math.pi / seg
    P = p[:, None] + (q[:, None] * np.cos(w)[None, :, None] + h[:, None] * np.sin(w)[None, :, None] * flach) * r[:, None, None]
    gitter(m, P, farbe, (zu, True))
    if deckel and not zu:
        for i, vz in ((0, -1), (-1, 1)):
            for j in range(1, seg - 1):
                hinzu(m, [[P[i, 0], P[i, j], P[i, j + 1]]], [[d[i] * vz] * 3], farbe)


def drehteil(m, mitte, achse, profil, farbe, seg=16, farben=None):
    """Drehkörper um eine Achse ('x' oder 'y'): profil [(a, r), …] von innen nach außen entlang der Achse"""
    a, r = (np.array(v, float) for v in zip(*profil))
    w = np.linspace(0, 2 * math.pi, seg, endpoint=False)
    c, s, e = np.outer(r, np.cos(w)), np.outer(r, np.sin(w)), np.outer(a, np.ones(seg))
    P = np.stack([e, c, s] if achse == 'x' else [-c, e, s], 2) + np.array(mitte, float)
    if farben is None:
        gitter(m, P[:, ::-1], farbe, (False, True))
    else:
        for i, f in enumerate(farben):
            gitter(m, P[i:i + 2, ::-1], f, (False, True))


# ------------------------------------------------------------------------------------------------ für Möbel und Laternen

def weich(n, knick, zu):
    """Normalen der Stücke einer Linie [k, 2] → je Stück die am Anfang und am Ende. Über Knicke unter knick Grad gemittelt"""
    A, E = n.copy(), n.copy()
    for i in range(len(n) if zu else len(n) - 1):
        j = (i + 1) % len(n)
        if n[i] @ n[j] > math.cos(math.radians(knick)):
            E[i] = A[j] = (n[i] + n[j]) / np.linalg.norm(n[i] + n[j])
    return A, E


def drehform(m, cx, cy, profil, farbe, seg=16, farben=None, knick=40, kantig=False, dreh=0.):
    """Drehkörper um die Hochachse. profil = [(r, z), …], links davon ist innen: außen von unten nach oben, innen zurück. Knicke über
    knick Grad bleiben Kanten. kantig = Vieleck statt Kreis. farben = eine je Abschnitt"""
    p = np.array(profil, float)
    d = np.diff(p, axis=0)
    n = np.stack([d[:, 1], -d[:, 0]], 1) / np.maximum(np.linalg.norm(d, axis=1), 1e-9)[:, None]
    A, E = weich(n, knick, False)
    w = dreh + np.linspace(0, 2 * math.pi, seg + 1)
    for i in range(len(d)):
        D, N = [], []
        for a, b in zip(w, w[1:]):
            ecken = [(p[i], a, A[i]), (p[i], b, A[i]), (p[i + 1], b, E[i]), (p[i + 1], a, E[i])]
            P = [(cx + r * math.cos(q), cy + r * math.sin(q), z) for (r, z), q, _ in ecken]
            M = [(h * math.cos(q), h * math.sin(q), v) for _, q, (h, v) in ((e[0], (a + b) / 2 if kantig else e[1], e[2]) for e in ecken)]
            for t in ((0, 1, 2), (0, 2, 3)):
                D.append([P[x] for x in t])
                N.append([M[x] for x in t])
        hinzu(m, D, N, farben[i] if farben else farbe)


def abgerundet(m, mitte, halb, farbe, fase=.006, dreh=0., kipp=0.):
    """Kasten mit gebrochenen Kanten. Alle Normalen sind die der großen Flächen, dadurch wirken die Kanten rund"""
    h = np.array(halb, float)
    f = np.minimum(fase, h * .95)
    k, w = math.radians(kipp), math.radians(dreh)
    M = np.array([[1, 0, 0], [0, math.cos(k), math.sin(k)], [0, -math.sin(k), math.cos(k)]]) @ np.array([[math.cos(w), math.sin(w), 0], [-math.sin(w), math.cos(w), 0], [0, 0, 1]])

    def ecke(s, achse):
        p = np.array(s) * (h - f)
        p[achse] = s[achse] * h[achse]
        return p @ M + np.array(mitte, float), np.eye(3)[achse] * s[achse] @ M
    vierecke, dreiecke = [], []
    for a in range(3):
        b, c = (a + 1) % 3, (a + 2) % 3
        for s in (-1, 1):
            def s3(sb, sc, sa=s):
                v = [0, 0, 0]
                v[a], v[b], v[c] = sa, sb, sc
                return v
            vierecke.append([ecke(s3(sb, sc), a) for sb, sc in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
            for t in (-1, 1):  # Kante zwischen den Flächen a und b, läuft entlang c
                vierecke.append([ecke(s3(t, -1), a), ecke(s3(t, 1), a), ecke(s3(t, 1), b), ecke(s3(t, -1), b)])
    for s in ((x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)):
        dreiecke.append([ecke(s, a) for a in range(3)])
    dreiecke += [[v[i] for i in t] for v in vierecke for t in ((0, 1, 2), (0, 2, 3))]
    hinzu(m, [[p for p, _ in d] for d in dreiecke], [[n for _, n in d] for d in dreiecke], farbe)


def platte(m, x0, x1, umriss, farbe, fase=.006, knick=40):
    """Konvexer Umriss [(y, z), …] (von rechts gesehen gegen den Uhrzeigersinn) von x0 bis x1, mit gebrochenen Kanten"""
    p = np.array(umriss, float)
    d = np.roll(p, -1, 0) - p
    n = np.stack([d[:, 1], -d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
    A, E = weich(n, knick, True)
    v = np.roll(n, 1, 0)
    innen = p - fase * (n + v) / (1 + (n * v).sum(1))[:, None]
    D, N = [], []
    for i in range(len(p)):
        j = (i + 1) % len(p)
        a, b = (0, *A[i]), (0, *E[i])
        for x, seite in ((x0 + fase, x0), (x1 - fase, x1)):  # Fase
            s = (1. if seite == x1 else -1., 0, 0)
            q = [((x, *p[i]), a), ((x, *p[j]), b), ((seite, *innen[j]), s), ((seite, *innen[i]), s)]
            for t in ((0, 1, 2), (0, 2, 3)):
                D.append([q[k][0] for k in t])
                N.append([q[k][1] for k in t])
            if 0 < i < len(p) - 1:
                D.append([(seite, *innen[k]) for k in (0, i, i + 1)])
                N.append([s] * 3)
        q = [((x0 + fase, *p[i]), a), ((x1 - fase, *p[i]), a), ((x1 - fase, *p[j]), b), ((x0 + fase, *p[j]), b)]
        for t in ((0, 1, 2), (0, 2, 3)):
            D.append([q[k][0] for k in t])
            N.append([q[k][1] for k in t])
    hinzu(m, D, N, farbe)
