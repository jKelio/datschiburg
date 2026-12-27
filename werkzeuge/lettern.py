"""Inschriften aus den Umrissen einer echten Schrift: assets/schrift/Cinzel.ttf, gezeichnet nach römischen Steininschriften."""
import math
import struct
from functools import lru_cache
from pathlib import Path
import numpy as np
import shapely
from shapely.geometry import Polygon
from shapely.geometry.polygon import orient

DATEI = Path(__file__).parent.parent / 'assets/schrift/Cinzel.ttf'
FEIN = 3  # Stücke je Bogen


class Schrift:
    """Liest Umrisse und Breiten aus einer TrueType-Datei, bei veränderlichen Schriften die Grundstärke"""

    def __init__(s, datei):
        s.b = Path(datei).read_bytes()
        s.tafel = {s.b[k:k + 4].decode(): s.lies('>II', k + 8) for k in (12 + 16 * i for i in range(s.lies('>H', 4)[0]))}
        s.wo = lambda name: s.tafel[name][0]
        s.lang = s.lies('>h', s.wo('head') + 50)[0]
        s.breiten = s.lies('>H', s.wo('hhea') + 34)[0]
        cmap = s.wo('cmap')
        for i in range(s.lies('>H', cmap + 2)[0]):
            art, wo = s.lies('>HxxI', cmap + 4 + 8 * i)[0], cmap + s.lies('>I', cmap + 8 + 8 * i)[0]
            if art in (0, 3) and s.lies('>H', wo)[0] == 4:
                s.zeichen = wo
        s.hoch = max(p[:, 1].max() for p in s.linien(s.nummer('H')))

    def lies(s, form, wo):
        return struct.unpack_from(form, s.b, wo)

    def nummer(s, c):
        """Nummer der Form zu einem Zeichen (cmap, Format 4)"""
        k, o = s.lies('>H', s.zeichen + 6)[0], s.zeichen + 14
        for i in range(0, k, 2):
            bis, von, plus, sprung = (s.lies('>H', o + i + (k * j + 2 if j else 0))[0] for j in range(4))
            if von <= ord(c) <= bis:
                if not sprung:
                    return (ord(c) + plus) % 65536
                n = s.lies('>H', o + i + 3 * k + 2 + sprung + 2 * (ord(c) - von))[0]
                return (n + plus) % 65536 if n else 0
        return 0

    def breite(s, nr):
        return s.lies('>H', s.wo('hmtx') + 4 * min(nr, s.breiten - 1))[0]

    def linien(s, nr):
        """Geschlossene Züge einer Form, Bögen in Stücke zerlegt"""
        a, e = s.lies('>II', s.wo('loca') + 4 * nr) if s.lang else (2 * x for x in s.lies('>HH', s.wo('loca') + 2 * nr))
        if a == e:
            return []
        o = s.wo('glyf') + a
        zahl = s.lies('>h', o)[0]
        o += 10
        if zahl < 0:  # zusammengesetzt
            aus, art = [], 32
            while art & 32:
                art, teil = s.lies('>HH', o)
                x, y = s.lies('>hh' if art & 1 else '>bb', o + 4)
                o += 8 if art & 1 else 6
                mass = [1., 0., 0., 1.]
                if art & 8:
                    mass[0] = mass[3] = s.lies('>h', o)[0] / 16384
                elif art & 64:
                    mass[0], mass[3] = (v / 16384 for v in s.lies('>hh', o))
                elif art & 128:
                    mass = [v / 16384 for v in s.lies('>hhhh', o)]
                o += 2 if art & 8 else 4 if art & 64 else 8 if art & 128 else 0
                aus += [p @ np.array(mass).reshape(2, 2) + (x, y) for p in s.linien(teil)]
            return aus
        enden = s.lies(f'>{zahl}H', o)
        o += 2 * zahl
        o += 2 + s.lies('>H', o)[0]
        marken = []
        while len(marken) <= enden[-1]:
            m = s.b[o]
            o += 1
            marken.append(m)
            if m & 8:
                marken += [m] * s.b[o]
                o += 1
        achsen = []
        for kurz, gleich in ((2, 16), (4, 32)):
            w, reihe = 0, []
            for m in marken:
                if m & kurz:
                    w += s.b[o] if m & gleich else -s.b[o]
                    o += 1
                elif not m & gleich:
                    w += s.lies('>h', o)[0]
                    o += 2
                reihe.append(w)
            achsen.append(reihe)
        p, aus, von = np.array(achsen, float).T, [], 0
        for bis in enden:
            q, auf = p[von:bis + 1], [bool(m & 1) for m in marken[von:bis + 1]]
            von = bis + 1
            voll = []  # zwischen zwei Stützpunkten neben der Linie liegt immer einer darauf
            for i in range(len(q)):
                if not auf[i] and not auf[i - 1]:
                    voll.append(((q[i] + q[i - 1]) / 2, True))
                voll.append((q[i], auf[i]))
            while not voll[0][1]:
                voll.append(voll.pop(0))
            zug = []
            for i, (r, fest) in enumerate(voll):
                if fest:
                    zug.append(r)
                else:
                    a, c = voll[i - 1][0], voll[(i + 1) % len(voll)][0]
                    zug += [a * (1 - t) ** 2 + 2 * r * t * (1 - t) + c * t * t for t in (k / FEIN for k in range(1, FEIN))]
            aus.append(np.array(zug))
        return aus


@lru_cache(None)
def form(c):
    """Dreiecke eines Zeichens und seine Breite, in Vielfachen der Versalhöhe"""
    s = schrift()
    nr = s.nummer(c)
    if not nr:
        raise ValueError(f'Cinzel kennt das Zeichen {c!r} nicht')
    zuege = [(float((p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]).sum()), Polygon(p / s.hoch).buffer(0)) for p in s.linien(nr)]
    aussen = max(zuege, key=lambda q: abs(q[0]))[0] if zuege else 0.  # Löcher laufen andersherum als der größte Zug
    voll, hohl = ([q for r, q in zuege if (r * aussen > 0) == innen] for innen in (True, False))
    flaeche = shapely.union_all(voll).difference(shapely.union_all(hohl))
    teile = getattr(flaeche, 'geoms', [flaeche])
    return [list(orient(t).exterior.coords)[:3] for q in teile if q.area > 1e-6 for t in shapely.constrained_delaunay_triangles(q).geoms], s.breite(nr) / s.hoch


@lru_cache(None)
def schrift():
    return Schrift(DATEI)


def inschrift(m, R, text, a, z, h, n, farbe, dreh=0., breit=None, sperrung=.05):
    """Text mit der Versalhöhe h, mittig um a, Grundlinie bei z, um dreh Grad gedreht. Ist er breiter als breit, wird er schmaler."""
    formen = [form(c) for c in text]
    ganz = sum(b for _, b in formen) + sperrung * (len(text) - 1)
    q = min(1., breit / (ganz * h)) if breit else 1.
    x, y, i = math.cos(math.radians(dreh)), math.sin(math.radians(dreh)), -ganz / 2
    for dreiecke, b in formen:
        for d in dreiecke:
            m.flaeche([R.p(a + (i + u) * q * h * x - v * h * y, n, z + (i + u) * q * h * y + v * h * x) for u, v in d], farbe)
        i += b + sperrung
