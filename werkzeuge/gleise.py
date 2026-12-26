"""Bahngleise, Fahrwege und Bahnsteige aus OpenStreetMap und dem amtlichen Höhenmodell (DGM1):
python gleise.py   im Ordner werkzeuge, danach gebiet_bauen.gd und --import. Dauert etwa zwanzig Sekunden, nötig sind numpy und shapely.
Quellen: daten/osm/bahn.json (Abfrage in bahn.txt) und daten/dgm1, der Download steht in der README.

Schreibt assets/stadt/gleise.json, alles in Ost und Nord:
  bruecke      die Gögginger Brücke: Anfang, Richtung und Querschnitte der Fahrbahn, Pfeiler, Widerlager und die Straße darunter
  mauer        Stützmauer neben Gleis 12, [Ost, Nord, Höhe oben, Höhe unten] von Nord nach Süd
  knoten       [Ost, Nord, Höhe, Winkel der Achse]. Höhe ist die Oberkante der Schwellen, die Schiene liegt SCHIENE höher.
               Bei der Achse zählt das Vorzeichen nicht. An Weichen haben alle Äste dieselbe.
  gleise       [Knoten, Knoten, Art, Lage]. Dazwischen liegt ein Bogen, der an beiden Enden in Richtung der Achse läuft
               (Rails.bend). Art: 1 Betonschwellen + 2 Fahrdraht. Lage: siehe lagen()
  fahrwege     Wege der Züge: name, von, nach, gleis, knoten, halt (Strecke bis zur Mitte des Halts), frei (Strecken, an denen
               ein wartender Zug mit seiner Spitze niemandem im Weg steht), signale [Nummer, Strecke]
  konflikte    [Fahrweg, Fahrweg, von, bis, von, bis]: Auf diesen Strecken kommen sich zwei Fahrwege zu nahe
  signale      [Ost, Nord, Winkel der Fahrtrichtung, Seite: 1 rechts, -1 links]
  bahnsteige   name, stufe (Höhe über der Schiene), achse, hoehen in gleichen Abständen darauf, umriss, kanten
  abgestellt   [freie Länge, Fahrdraht, Knoten vom Prellbock aus]: Stumpfgleise, auf denen Züge stehen
  prellboecke, masten, joche, draht    siehe unten bei den Funktionen
"""
import json
import math
import struct
import sys
from collections import defaultdict
from heapq import heappop, heappush
from pathlib import Path

import numpy as np
from shapely.geometry import LineString, MultiLineString, Point, Polygon
from shapely.ops import linemerge, unary_union
from shapely.strtree import STRtree

from luftbild import _lzw, gps, utm

ORDNER = Path(__file__).resolve().parent.parent
MEER = 486.5     # Höhe 0 über Normalhöhennull, wie Terrain.SEA
SCHIENE = .17    # Schienenoberkante über der Oberkante der Schwellen
WEITE = (-2480., -1980., 1380., 1880.)   # Ost und Nord von bis: knapp innerhalb von Terrain.FAR
GEBIET = (-1000., -1000., 600., 600.)    # City.AREA
STUECK = 24.     # längstes Stück Gleis zwischen zwei Knoten
RUCK = .4        # so weit darf ein Knoten beim Glätten wandern
VERSATZ = -.50, -.28   # so weit liegen die Gleise im amtlichen Luftbild neben OpenStreetMap, gemessen an 1.800 Schwellenbändern

# Achsenkreuz des Bahnhofs wie in bahnhof.py: a von Norden nach Süden, n zur Stadt
W0 = math.radians(-59.34)
U = np.array((math.cos(W0), math.sin(W0)))
V = np.array((-U[1], U[0]))
MITTE = np.array((-853.24, -373.70))


def an(p):
    return (np.asarray(p, float) - MITTE) @ np.stack((U, V), 1)


def ort(a, n):
    return MITTE + U * a + V * n


# ------------------------------------------------------------------------------------------------ Höhenmodell

class Gelaende:
    """Kacheln des DGM1, ein Wert je Meter, erst gelesen, wenn man sie braucht"""
    def __init__(self):
        self.kacheln = {}

    def _kachel(self, e, n):
        if (e, n) not in self.kacheln:
            pfad = ORDNER / f'daten/dgm1/{e}_{n}.tif'
            if not pfad.exists():
                self.kacheln[e, n] = None
                return None
            roh = pfad.read_bytes()
            stelle = struct.unpack('<I', roh[4:8])[0]
            tag = {}
            for i in range(struct.unpack('<H', roh[stelle:stelle + 2])[0]):
                nummer, typ, zahl, _ = struct.unpack('<HHII', roh[stelle + 2 + i * 12:stelle + 14 + i * 12])
                if typ in (3, 4):
                    breite = 4 if typ == 4 else 2
                    q = stelle + 10 + i * 12
                    q = q if zahl * breite <= 4 else struct.unpack('<I', roh[q:q + 4])[0]
                    tag[nummer] = struct.unpack(f'<{zahl}{"I" if typ == 4 else "H"}', roh[q:q + zahl * breite])
            self.kacheln[e, n] = np.frombuffer(b''.join(_lzw(roh[a:a + b]) for a, b in zip(tag[273], tag[279])), '<f4').reshape(1000, 1000)
        return self.kacheln[e, n]

    def __call__(self, p):
        """Höhe über dem Rathausplatz an der Stelle (Ost, Nord), außerhalb der Kacheln nan"""
        e, n = utm(p[0], p[1])
        e, n = float(e) - .5, float(n) + .5
        k = int(e // 1000), int(math.ceil(n / 1000)) - 1
        b = self._kachel(*k)
        if b is None:
            return math.nan
        x, y = e - k[0] * 1000, (k[1] + 1) * 1000 - n
        i, j = min(int(y), 998), min(int(x), 998)
        u, v = y - i, x - j
        return float((b[i, j] * (1 - v) + b[i, j + 1] * v) * (1 - u) + (b[i + 1, j] * (1 - v) + b[i + 1, j + 1] * v) * u) - MEER


# ------------------------------------------------------------------------------------------------ Netz

class Netz:
    """Gleise als Graph. Jeder Knoten hat genau eine Achse, weiter geht es immer nur von einer Seite zur anderen."""
    def __init__(self, wege, arten):
        self.p, self.an, self.nb, self.art = {}, {}, defaultdict(dict), arten
        self.bruecke = set()
        for w in wege:
            punkte = np.stack(gps(np.array([g['lon'] for g in w['geometry']]), np.array([g['lat'] for g in w['geometry']])), 1)
            for k, q in zip(w['nodes'], punkte):
                self.p[k] = q + VERSATZ
            for a, b in zip(w['nodes'], w['nodes'][1:]):
                self.nb[a][b] = self.nb[b][a] = w['tags']
            if w['tags'].get('bridge', 'no') != 'no':
                self.bruecke.update(w['nodes'])
        self.neu = -1

    def l(self, a, b):
        return float(np.hypot(*(self.p[b] - self.p[a])))

    def r(self, a, b):
        return (self.p[b] - self.p[a]) / max(self.l(a, b), 1e-9)

    def weg(self, k):
        for b in self.nb.pop(k):
            del self.nb[b][k]
        del self.p[k]

    def beschneiden(self):
        """Nur was im Umland des Spiels liegt, ohne lose Enden außerhalb"""
        w, s, o, n = WEITE
        for k in [k for k, q in self.p.items() if not (w < q[0] < o and s < q[1] < n)]:
            self.weg(k)
        self.saeubern()

    def saeubern(self):
        for k in [k for k in self.p if not self.nb[k]]:
            del self.p[k], self.nb[k]

    def ausduennen(self, nah=5.):
        """Zwischenpunkte dicht neben anderen machen die Richtung nur unruhig"""
        for k in list(self.p):
            if k in self.p and len(self.nb[k]) == 2 and k not in self.art:
                a, b = self.nb[k]
                if min(self.l(a, k), self.l(k, b)) < nah and b not in self.nb[a] and self.r(a, k) @ self.r(k, b) > .9:
                    self.nb[a][b] = self.nb[b][a] = self.nb[k][a]
                    self.weg(k)

    def achsen(self):
        """Richtung in jedem Knoten. Das kürzere Nachbarstück zählt mehr, wie bei einem Kreis durch drei Punkte."""
        self.an = {}
        for k in list(self.p):
            r = {b: self.r(k, b) for b in self.nb[k]}
            if len(r) == 4 and self.art.get(k, {}).get('railway') == 'railway_crossing':
                self._kreuzung(k, r)
            else:
                self.an[k] = self._achse(k, r)

    def _achse(self, k, r):
        paare = [(b, c) for i, b in enumerate(r) for c in list(r)[i + 1:] if r[b] @ r[c] < -.85]
        if not paare:
            return min(r.items(), key=lambda q: self.l(k, q[0]))[1]
        summe = np.zeros(2)
        for b, c in paare:
            lb, lc = self.l(k, b), self.l(k, c)
            t = (r[c] * lb - r[b] * lc) / (lb + lc)
            summe += t / np.hypot(*t) * (1 if t @ summe >= 0 else -1)
        return summe / np.hypot(*summe)

    def _kreuzung(self, k, r):
        """Zwei Gleise kreuzen sich ohne Weiche: zwei Knoten an derselben Stelle"""
        b = next(iter(r))
        c = min((q for q in r if q != b), key=lambda q: r[q] @ r[b])
        rest = [q for q in r if q not in (b, c)]
        self.neu -= 1
        self.p[self.neu] = self.p[k].copy()
        for q in rest:
            self.nb[self.neu][q] = self.nb[q][self.neu] = self.nb[k].pop(q)
            del self.nb[q][k]
        self.an[k] = self._achse(k, {q: r[q] for q in (b, c)})
        self.an[self.neu] = self._achse(self.neu, {q: r[q] for q in rest})

    def seite(self, k, b):
        return 1 if self.an[k] @ (self.p[b] - self.p[k]) >= 0 else -1

    def weiter(self, a, k):
        """Wohin geht es von a über k weiter?"""
        s = self.seite(k, a)
        return [b for b in self.nb[k] if b != a and self.seite(k, b) != s]

    def gerade(self, a, k):
        """Der Nachbar, zu dem es am wenigsten abbiegt"""
        w = self.weiter(a, k)
        return max(w, key=lambda b: self.r(a, k) @ self.r(k, b)) if w else None

    def bogen(self, a, b, t):
        """Punkte auf dem Bogen zwischen zwei Knoten, t von 0 bis 1"""
        t = np.asarray(t, float)[:, None]
        l = self.l(a, b)
        ta, tb = self.an[a] * self.seite(a, b) * l, self.an[b] * -self.seite(b, a) * l
        return (2 * t ** 3 - 3 * t ** 2 + 1) * self.p[a] + (t ** 3 - 2 * t ** 2 + t) * ta + (3 * t ** 2 - 2 * t ** 3) * self.p[b] + (t ** 3 - t ** 2) * tb

    def teilen(self):
        for a in list(self.p):
            for b in list(self.nb[a]):
                zahl = math.ceil(self.l(a, b) / STUECK)
                if a < b or zahl < 2:
                    continue
                punkte = self.bogen(a, b, np.arange(1, zahl) / zahl)
                tags = self.nb[a].pop(b)
                del self.nb[b][a]
                vor = a
                for q in punkte:
                    self.neu -= 1
                    self.p[self.neu] = q
                    self.nb[vor][self.neu] = self.nb[self.neu][vor] = tags
                    if a in self.bruecke and b in self.bruecke:
                        self.bruecke.add(self.neu)
                    vor = self.neu
                self.nb[vor][b] = self.nb[b][vor] = tags

    def glaetten(self, runden=40):
        """Von Hand gesetzte Punkte liegen um Dezimeter daneben, ein Zug würde darauf schlingern. Jeder Punkt rückt dorthin, wo ihn
        je zwei Nachbarn auf beiden Seiten erwarten. Bögen bleiben dabei Bögen."""
        anfang = {k: q.copy() for k, q in self.p.items()}
        ketten = {}
        for k in self.p:
            ketten[k] = []
            for b in self.nb[k]:
                for c in self.weiter(b, k):
                    if b < c:
                        ketten[k].append((self.gerade(k, b), b, c, self.gerade(k, c)))
        for _ in range(runden):
            neu = {}
            for k, liste in ketten.items():
                ziel, zahl = np.zeros(2), 0
                for b2, b, c, c2 in liste:
                    x = [-self.l(k, b), self.l(k, c)]
                    y = [self.p[b], self.p[c]]
                    if b2 is not None:
                        x.insert(0, x[0] - self.l(b, b2)), y.insert(0, self.p[b2])
                    if c2 is not None:
                        x.append(x[-1] + self.l(c, c2)), y.append(self.p[c2])
                    for i, xi in enumerate(x):  # Lagrange an der Stelle 0
                        g = 1.
                        for j, xj in enumerate(x):
                            if i != j:
                                g *= xj / (xj - xi)
                        ziel = ziel + g * y[i]
                    zahl += 1
                if zahl:
                    d = (self.p[k] + (ziel / zahl - self.p[k]) * .45) - anfang[k]
                    l = np.hypot(*d)
                    neu[k] = anfang[k] + d * min(1., RUCK / max(l, 1e-9))
            self.p.update(neu)
        d = np.array([np.hypot(*(self.p[k] - anfang[k])) for k in self.p])
        print(f'geglättet: im Mittel {d.mean():.2f} m verschoben, höchstens {d.max():.2f} m')

    def hoehen(self, gelaende, steif=60.):
        """Höhe der Gleise: das Gelände, aber so glatt wie ein Bahnkörper. Unter Brücken zeigt das Gelände die Straße."""
        nr = {k: i for i, k in enumerate(self.p)}
        soll, gewicht = np.zeros(len(nr)), np.zeros(len(nr))
        for k, i in nr.items():
            h = [gelaende(self.p[k] + d) for d in ((0, 0), self.an[k] * 2, self.an[k] * -2)]
            if k not in self.bruecke and not any(math.isnan(q) for q in h):
                soll[i], gewicht[i] = sorted(h)[1], 1.
        tri, g = [], []
        for k, i in nr.items():
            for b in self.nb[k]:
                for c in self.weiter(b, k):
                    if b < c:
                        lb, lc = self.l(k, b), self.l(k, c)
                        tri.append((i, nr[b], nr[c]))
                        g.append((-1., lc / (lb + lc), lb / (lb + lc), steif * STUECK / (lb + lc)))
        tri, g = np.array(tri), np.array(g)
        w = g[:, 3]

        def mal(h):
            d = (h[tri] * g[:, :3]).sum(1) * w
            aus = gewicht * h + 1e-6 * h
            for s in range(3):
                np.add.at(aus, tri[:, s], d * g[:, s])
            return aus

        h = np.where(gewicht > 0, soll, soll[gewicht > 0].mean())
        rest = gewicht * soll - mal(h)
        p, alt = rest.copy(), rest @ rest
        for runde in range(4000):  # konjugierte Gradienten
            q = mal(p)
            s = alt / (p @ q)
            h, rest = h + s * p, rest - s * q
            neu = rest @ rest
            if neu < 1e-8:
                break
            p, alt = rest + p * neu / alt, neu
        self.h = {k: float(h[i]) for k, i in nr.items()}
        ab = np.abs(h - soll)[gewicht > 0]
        print(f'Höhen nach {runde} Runden, Abweichung vom Gelände im Mittel {ab.mean():.2f} m, 99 % unter {np.quantile(ab, .99):.2f} m')


# ------------------------------------------------------------------------------------------------ Fahrwege

# Enden der Strecken am Rand des Umlands (Ost, Nord). Gefahren wird rechts, also gibt es je Richtung ein Gleis.
ENDEN = {
    'Ulm ab': (-1994, 1857), 'Ulm an': (-1997, 1850), 'Donauwörth ab': (-1997, 1822), 'Donauwörth an': (-2008, 1847),
    'Oberhausen ab': (-2013, 1848), 'Oberhausen an': (-2017, 1847), 'München an': (1349, -1730), 'München ab': (1350, -1734),
    'München Güter an': (1354, -1741), 'München Güter ab': (1356, -1745), 'Buchloe ab': (-384, -1966), 'Buchloe an': (-376, -1965),
}
# Name, von, Gleis, nach. N fährt nach Norden, S nach Süden.
FAHRWEGE = [
    ('N1', 'München an', '1', 'Ulm ab'), ('N2', 'München an', '2', 'Ulm ab'), ('S3', 'Ulm an', '3', 'München ab'), ('S4', 'Ulm an', '4', 'München ab'),
    ('N5', 'München Güter an', '5', 'Donauwörth ab'), ('S6', 'Donauwörth an', '6', 'München Güter ab'), ('S7', 'Donauwörth an', '7', 'München Güter ab'),
    ('N8', 'München Güter an', '8', 'Oberhausen ab'), ('N9', 'Buchloe an', '9', 'Oberhausen ab'), ('S10', 'Oberhausen an', '10', 'Buchloe ab'),
    ('N14', 'München Güter an', '14', 'Oberhausen ab'), ('S15', 'Oberhausen an', '15', 'München Güter ab'),
]
SCHRITT = 4.   # Abstand der Punkte, mit denen hier gerechnet wird
ZUG = 215.     # der längste haltende Zug
ENG = 3.6      # näher dürfen zwei Züge aneinander nicht vorbei


def suche(netz, start, ziel):
    """Kürzester Weg vom gerichteten Stück start bis zum Knoten ziel. Geradeaus, elektrisch und auf Hauptgleisen fährt es sich leichter."""
    kosten, vor, offen, nr = {start: 0.}, {}, [(0., 0, start)], 0
    while offen:
        k, _, (a, b) = heappop(offen)
        if b == ziel:
            weg, q = [b], (a, b)
            while q in vor:
                weg.append(q[0])
                q = vor[q]
            return (weg + [q[0]])[::-1]
        if k > kosten[a, b]:
            continue
        for c in netz.weiter(a, b):
            t, l = netz.nb[b][c], netz.l(b, c)
            neu = k + l * (1 if t.get('usage') == 'main' else 1.3 if t.get('service') in ('siding', 'crossover') else 2.)
            neu += (0 if netz.gerade(a, b) == c else 40) + (0 if t.get('electrified') == 'contact_line' else 3 * l)
            if neu < kosten.get((b, c), math.inf):
                kosten[b, c], vor[b, c] = neu, (a, b)
                nr += 1
                heappush(offen, (neu, nr, (b, c)))
    raise SystemExit(f'Kein Weg von {start} nach {ziel}')


def mitten(netz):
    """Gleisnummer -> Stück, das die Mitte des Bahnhofs überquert, von Norden nach Süden"""
    aus = {}
    for a in netz.p:
        for b, t in netz.nb[a].items():
            p, q = an(netz.p[a]), an(netz.p[b])
            if p[0] < 0 <= q[0] and -160 < p[1] < -20:
                aus[t.get('railway:track_ref')] = a, b
    return aus


def verlauf(netz, weg):
    """Punkte alle SCHRITT Meter und ihre Entfernung vom Anfang"""
    punkte = [netz.p[weg[0]][None]]
    for a, b in zip(weg, weg[1:]):
        punkte.append(netz.bogen(a, b, np.linspace(0, 1, max(2, int(netz.l(a, b))) + 1)[1:]))
    punkte = np.concatenate(punkte)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(punkte, axis=0).T))])
    t = np.arange(0, s[-1], SCHRITT)
    return np.stack([np.interp(t, s, punkte[:, i]) for i in (0, 1)], 1), t


def fahrwege(netz, signale):
    lose = [k for k in netz.p if len(netz.nb[k]) == 1]
    ende = {k: min(lose, key=lambda q: np.hypot(*(netz.p[q] - v))) for k, v in ENDEN.items()}
    mitte = mitten(netz)
    aus = []
    for name, von, gleis, nach in FAHRWEGE:
        a, b = mitte[gleis] if name[0] == 'S' else mitte[gleis][::-1]
        weg = suche(netz, (b, a), ende[von])[::-1] + suche(netz, (a, b), ende[nach])[2:]
        p, s = verlauf(netz, weg)
        aus.append({'name': name, 'von': von, 'nach': nach, 'gleis': gleis, 'knoten': weg, 'p': p, 's': s, 'halt': float(s[np.abs(an(p)[:, 0]).argmin()])})
    # Wo kommen sich zwei Fahrwege zu nah?
    konflikte = []
    for i, f in enumerate(aus):
        for j, g in enumerate(aus):
            if i < j:
                d = np.hypot(*(f['p'][:, None] - g['p'][None]).transpose(2, 0, 1))
                nah = np.concatenate([[0], (d.min(1) < ENG).astype(int), [0]])
                for u, v in zip(*[np.flatnonzero(np.diff(nah))[k::2] for k in (0, 1)]):
                    dort = np.flatnonzero(d[u:v].min(0) < ENG)
                    konflikte.append([i, j, float(f['s'][u]), float(f['s'][v - 1]), float(g['s'][dort[0]]), float(g['s'][dort[-1]])])
    # Halteplätze: Hier steht ein Zug niemandem im Weg, der nicht ohnehin hinter ihm bleibt oder vor ihm fährt
    for i, f in enumerate(aus):
        def frei(kopf):
            for a, b, a0, a1, b0, b1 in konflikte:
                if i in (a, b):
                    g, (u, v) = (aus[b], (a0, a1)) if i == a else (aus[a], (b0, b1))
                    if u < kopf + 5 and v > kopf - ZUG and not (f['von'] == g['von'] and u < 5 or f['nach'] == g['nach'] and v > f['s'][-1] - 20):
                        return False
            return True
        richtung = np.gradient(f['p'], axis=0)
        eigene = []
        for nr, (q, r, seite) in enumerate(signale):
            d = np.hypot(*(f['p'] - q).T)
            k = d.argmin()
            if d[k] < SCHRITT and richtung[k] @ r > 0 and np.abs(np.cross(np.append(richtung[k], 0), np.append(q - f['p'][k], 0))[2]) / np.hypot(*richtung[k]) < .8:
                eigene.append((float(f['s'][k]), nr))
        f['signale'] = sorted(eigene)
        if not frei(f['halt'] + ZUG / 2):
            raise SystemExit(f"Am Bahnsteig {f['gleis']} stünde ein Zug im Weg")
        plaetze = [s for s, _ in eigene if frei(s) and abs(s - f['halt']) > ZUG + 20]
        for s in np.arange(ZUG + 30, f['s'][-1] - 100, 50.):  # auf freier Strecke fehlen die Signale in den Daten
            if frei(s) and all(abs(s - q) > 450 for q in plaetze) and abs(s - f['halt']) > ZUG + 20:
                plaetze.append(float(s))
        f['frei'] = sorted(plaetze)
        al = an(f['p'])[:, 0]
        print(f"{f['name']:4s} {f['s'][-1]:.0f} m, Halt bei {f['halt']:.0f}, wartet bei a = {[round(float(np.interp(s, f['s'], al))) for s in f['frei']]}, {len(eigene)} Signale")
    return aus, konflikte


def signale(daten, netz):
    """Hauptsignale: Ort auf dem Gleis, Fahrtrichtung, Seite (1 rechts, -1 links)"""
    wege = [e for e in daten if e['type'] == 'way' and e.get('tags', {}).get('railway') == 'rail']
    aus = []
    for e in daten:
        t = e.get('tags', {})
        if e['type'] == 'node' and t.get('railway') == 'signal' and t.get('railway:signal:main', '').startswith('DE-ESO'):
            q = np.array(gps(e['lon'], e['lat'])) + VERSATZ
            if not (GEBIET[0] - 700 < q[0] < GEBIET[2] + 300 and GEBIET[1] - 500 < q[1] < GEBIET[3] + 300):
                continue
            for w in wege:
                if e['id'] in w['nodes']:
                    i = w['nodes'].index(e['id'])
                    g = np.array([np.array(gps(k['lon'], k['lat'])) for k in w['geometry'][max(0, i - 1):i + 2]])
                    r = (g[-1] - g[0]) * (1 if t.get('railway:signal:direction') == 'forward' else -1)
                    aus.append((q, r / np.hypot(*r), -1 if t.get('railway:signal:position') == 'left' else 1))
                    break
    return aus


# ------------------------------------------------------------------------------------------------ Bahnsteige

KANTE = 1.62   # Abstand der Bahnsteigkante von der Gleisachse
# Der Hausbahnsteig fehlt in OpenStreetMap, Umriss (a, n) nach dem Luftbild. Im Süden schließt Bahnsteig 101 an.
HAUSBAHNSTEIG = [(-204, -31), (-204, -27.3), (-158, -27.3), (-158, -26.3), (-92, -26.3), (-92, -25), (-57, -25), (-57, -19), (83, -19), (83, -20), (111.5, -20), (111.5, -31)]
INSELN = {'1': ('1', '101'), '2/3': ('2', '3'), '4/5': ('4', '5', '501'), '6/7': ('6', '7'), '8/9': ('8', '9', '801', '901'), '10/12': ('10', '12')}


def bahnsteige(daten, netz):
    """Umrisse aus OpenStreetMap, an den Gleisen auf den richtigen Abstand gebracht. Die Höhe folgt den Schienen daneben."""
    flaechen = {}
    for e in daten:
        t = e.get('tags', {})
        if e['type'] == 'way' and t.get('railway') == 'platform' and any(t.get('ref') in teile for teile in INSELN.values()) and e['geometry'][0] == e['geometry'][-1]:
            flaechen[t.get('ref')] = Polygon(np.stack(gps(np.array([g['lon'] for g in e['geometry']]), np.array([g['lat'] for g in e['geometry']])), 1) + VERSATZ)
    flaechen['1'] = Polygon([ort(*q) for q in HAUSBAHNSTEIG])
    rand = unary_union(list(flaechen.values())).buffer(30)
    linien = []
    for a in netz.p:
        for b in netz.nb[a]:
            if a < b and (rand.contains(Point(netz.p[a])) or rand.contains(Point(netz.p[b]))):
                linien.append(LineString(netz.bogen(a, b, np.linspace(0, 1, 9))))
    # Stumpfgleise brauchen hinter dem Prellbock noch Platz
    stumpf = [k for k in netz.p if len(netz.nb[k]) == 1 and rand.contains(Point(netz.p[k]))]
    for k in stumpf:
        b = next(iter(netz.nb[k]))
        linien.append(LineString([netz.p[k], netz.p[k] - netz.r(k, b) * 1.6]))
    achsen = linemerge(unary_union(linien))
    achsen = MultiLineString([achsen]) if isinstance(achsen, LineString) else achsen
    hoehe_am = [(netz.p[k], netz.h[k]) for k in netz.p if rand.contains(Point(netz.p[k]))]
    orte, hoehen = np.array([q for q, _ in hoehe_am]), np.array([h for _, h in hoehe_am])
    licht = unary_union([l.buffer(KANTE, cap_style='flat', join_style='mitre') for l in linien])
    aus = []
    for name, teile in INSELN.items():
        f = unary_union([flaechen[t].buffer(.45, join_style='mitre') for t in teile]).buffer(-.45, join_style='mitre')
        # An die Gleise heran, wo sie nah vorbeiführen, und überall Platz für die Züge
        f = unary_union([f, licht.buffer(1.1, join_style='mitre').intersection(f.buffer(1.1, join_style='mitre'))]).difference(licht)
        f = f.buffer(-.7, join_style='mitre').buffer(.7, join_style='mitre')  # ohne die Zipfel an den Enden
        f = max(f.geoms, key=lambda g: g.area) if hasattr(f, 'geoms') else f
        ring = Polygon(f.exterior).simplify(.02)
        q = an(np.array(ring.exterior.coords))
        stufe = .38 if teile[0] == '8' else .76
        # Die Gleise links und rechts liegen nicht immer gleich hoch, der Bahnsteig liegt dazwischen und folgt ihnen ohne Knicke
        stellen = np.arange(math.floor(q[:, 0].min() / 10) * 10, q[:, 0].max() + 10, 10.)
        lage = an(orte)
        seiten = []
        for nah, dort in ((lage[:, 1] > q[:, 1].mean(), q[:, 1].max() + KANTE), (lage[:, 1] < q[:, 1].mean(), q[:, 1].min() - KANTE)):
            wahl = nah & (np.abs(lage[:, 1] - dort) < 2.4)
            if wahl.sum() > 6:
                reihe = np.argsort(lage[wahl, 0])
                seiten.append(np.interp(stellen, lage[wahl, 0][reihe], hoehen[wahl][reihe]))
        mittel = np.pad(np.mean(seiten, 0), 3, mode='edge')
        profil = [(float(a), float(mittel[i:i + 7].mean()) + SCHIENE + stufe) for i, a in enumerate(stellen)]
        aus.append({'name': name, 'hoehe': stufe, 'ring': ring, 'profil': profil, 'achsen': achsen})
        print(f"Bahnsteig {name:6s} a {q[:, 0].min():.0f}..{q[:, 0].max():.0f}, n {q[:, 1].min():.1f}..{q[:, 1].max():.1f}, {ring.area:.0f} m², Höhe {min(h for _, h in profil):.2f}..{max(h for _, h in profil):.2f}, {len(ring.exterior.coords) - 1} Ecken, Gleise daneben um {np.ptp(seiten, 0).max():.2f} m verschieden")
    return aus


def kanten(steig):
    """Die Stücke des Umrisses, an denen Züge halten: Punktfolgen, der Bahnsteig liegt links davon"""
    ring = np.array(steig['ring'].exterior.coords)
    if not steig['ring'].exterior.is_ccw:
        ring = ring[::-1]
    aus, folge = [], []
    # lange Seiten unterteilen, damit die Kante der Höhe folgt
    punkte = [ring[0]]
    for a, b in zip(ring, ring[1:]):
        zahl = max(1, math.ceil(np.hypot(*(b - a)) / 10))
        punkte += [a + (b - a) * k / zahl for k in range(1, zahl + 1)]
    for a, b in zip(punkte, punkte[1:]):
        m, r = (a + b) / 2, (b - a) / max(np.hypot(*(b - a)), 1e-9)
        if abs(r @ U) > .9 and steig['achsen'].distance(Point(m)) < KANTE + .12:
            folge = folge or [a]
            folge.append(b)
        elif folge:
            aus.append(folge)
            folge = []
    if folge:
        if aus and np.hypot(*(aus[0][0] - folge[-1])) < .01:
            aus[0] = folge + aus[0][1:]
        else:
            aus.append(folge)
    return [f for f in aus if sum(np.hypot(*(b - a)) for a, b in zip(f, f[1:])) > 8]


# ------------------------------------------------------------------------------------------------ Gögginger Brücke

# Im Spielgebiet führt nur diese Straße über die Gleise. Achse in den Koordinaten von gebiet_bauen.gd, damit sie zur Fahrbahn passt.
BRUECKE = np.array((-600.5, -953.)), np.array((-529.5, -894.))
# Entlang der Achse: Meter, rechter Rand, linker Rand (Umriss 1228077390 in OpenStreetMap). Höhe der Fahrbahn aus dem amtlichen
# Oberflächenmodell, an beiden Enden liegt sie auf dem Damm auf.
RAND_RECHTS = [(-9, -20.5), (-2, -19.4), (15.4, -17.3), (36.3, -15.3), (86.2, -14.8), (92, -16.5), (109, -17.5)]
RAND_LINKS = [(-9, 19.5), (-2, 18.5), (8.5, 17.3), (51.7, 16.5), (96.4, 16.), (109, 16.5)]
FAHRBAHN = [(-9, 9.98), (0, 10.15), (24, 10.5), (48, 10.55), (60, 10.2), (72, 9.9), (84, 9.55), (96, 9.1), (109, 8.6)]
WIDERLAGER, PFEILER = (1., 92.), (25.6, 53., 68.)
DARUNTER = 80.7, 82.6, 2.75  # Localbahnstraße: Meter ab dem Anfang am rechten und am linken Rand der Brücke, halbe Breite


def bruecke():
    a, b = BRUECKE
    r = (b - a) / np.hypot(*(b - a))
    orte = sorted({s for liste in (RAND_RECHTS, RAND_LINKS, FAHRBAHN) for s, _ in liste} | set(PFEILER) | set(WIDERLAGER))
    lies = lambda liste, s: float(np.interp(s, *zip(*liste)))
    return {'anfang': [float(v) for v in a], 'richtung': [round(float(v), 6) for v in r], 'widerlager': list(WIDERLAGER), 'pfeiler': list(PFEILER), 'darunter': list(DARUNTER),
            'schnitte': [[s, round(lies(RAND_RECHTS, s), 2), round(lies(RAND_LINKS, s), 2), round(lies(FAHRBAHN, s), 3)] for s in orte]}


def unter_bruecke(q, rand=0.):
    a, b = BRUECKE
    r = (b - a) / np.hypot(*(b - a))
    d = np.asarray(q) - a
    s, v = d @ r, d @ np.array((-r[1], r[0]))
    return (s > -9 - rand) & (s < 109 + rand) & (abs(v) < 20 + rand)


# ------------------------------------------------------------------------------------------------ Stützmauer

# Westlich von Gleis 12 liegen die Gütergleise bis zu 2,8 m tiefer. Im amtlichen Gelände bricht der Boden dort senkrecht ab,
# OpenStreetMap kennt an der Stelle keine Mauer. a und n ihrer Vorderkante, gemessen an der Mitte des Absatzes:
MAUER = [(-142, -112.2), (-100, -112.9), (-60, -113.85), (0, -114.4), (30, -113.9), (65, -114.), (120, -113.2), (160, -112.), (180, -110.9), (262, -100.1)]
DIENSTHAUS = 74, 118   # hier steht ein Haus auf dem Absatz, das Gelände darunter ist im Höhenmodell nur überbrückt


def stuetzmauer():
    """Punkte [Ost, Nord, Höhe oben, Höhe unten] von Nord nach Süd, oben liegt links davon zur Stadt hin"""
    gelaende = Gelaende()
    a = np.arange(MAUER[0][0], MAUER[-1][0] + 1, 4.)
    n = np.interp(a, *zip(*MAUER))
    def hoch(seite):
        h = np.array([np.median([gelaende(ort(x, y + seite * q)) for q in (1.5, 2., 2.5)]) for x, y in zip(a, n)])
        frei = (a < DIENSTHAUS[0]) | (a > DIENSTHAUS[1])
        h = np.interp(a, a[frei], h[frei])
        return np.array([np.median(h[max(0, i - 2):i + 3]) for i in range(len(h))])
    return [[*ort(x, y), o - .06, u] for x, y, o, u in zip(a, n, hoch(1), hoch(-1))]


# ------------------------------------------------------------------------------------------------ Oberleitung

DRAHT = 5.5    # Fahrdraht über der Schiene
REIHEN = (-253., -180., -104., -34., 40., 103., 165., 210., 255., 315.)   # a der Mastreihen im Bahnhof, nach dem Luftbild
FELD = 62.     # Abstand der Mastreihen auf der Strecke
JOCH = 24.     # so weit reicht ein Querträger, wenn dazwischen Platz für einen Mast ist


def im_umkreis(q, rand):
    return GEBIET[0] - rand < q[0] < GEBIET[2] + rand and GEBIET[1] - rand < q[1] < GEBIET[3] + rand


def oberleitung(netz, wege):
    """Mastreihen quer über alle Gleise. Masten stehen, wo zwischen zwei Gleisen Platz ist, im Bahnhof also mitten auf den Bahnsteigen.
    masten  [Ost, Nord, Höhe des Gleises, Höhe des Masts, Winkel der Reihe]
    joche   [Mast, Mast, Art (0 Gitterträger, 1 Tragseile), dann je Gleis Ost, Nord, Höhe des Fahrdrahts]
    draht   Punkte (Ost, Nord, Höhe) von Aufhängung zu Aufhängung"""
    stuecke = [(a, b) for a in netz.p for b in netz.nb[a] if a < b and im_umkreis(netz.p[a], 420)]
    pa, pb = np.array([netz.p[a] for a, _ in stuecke]), np.array([netz.p[b] for _, b in stuecke])
    reihen = []
    for f, von, bis in ((next(w for w in wege if w['name'] == 'N5'), -1e9, 1e9), (next(w for w in wege if w['name'] == 'N9'), 700, 1e9)):
        al = an(f['p'])[:, 0]
        ziele = [a for a in REIHEN if von < a < bis]
        for s in np.concatenate([np.arange(np.interp(-REIHEN[-1], -al, f['s']) - FELD, 0, -FELD), np.interp([-a for a in ziele], -al, f['s']), np.arange(np.interp(-REIHEN[0], -al, f['s']) + FELD, f['s'][-1], FELD)]):
            k = min(int(s / SCHRITT), len(al) - 2)
            if im_umkreis(f['p'][k], 330) and von < al[k] < bis:
                # Unter der Brücke ist kein Platz für Masten: davor und dahinter aufhängen
                if unter_bruecke(f['p'][k], 8):
                    davor = [i for i in range(max(0, k - 30), min(len(al) - 1, k + 30)) if not unter_bruecke(f['p'][i], 8)]
                    k = min(davor, key=lambda i: abs(i - k))
                r = f['p'][k + 1] - f['p'][k]
                reihen.append((f['p'][k], r / np.hypot(*r), REIHEN[0] - 80 < al[k] < REIHEN[-1] + 5))
    masten, joche, stuetzen = [], [], defaultdict(list)
    for mitte, r, starr in reihen:
        quer = np.array((-r[1], r[0]))
        u, v = (pa - mitte) @ r, (pb - mitte) @ r
        gleise = []
        for i in np.flatnonzero((u < 0) != (v < 0)):
            t = u[i] / (u[i] - v[i])
            a, b = stuecke[i]
            q = netz.bogen(a, b, [t])[0]
            lage, d = float((q - mitte) @ quer), pb[i] - pa[i]
            if abs(lage) < 150 and abs(d @ r) / np.hypot(*d) > .88:
                gleise.append((lage, netz.nb[a][b].get('electrified') == 'contact_line', q, netz.h[a] * (1 - t) + netz.h[b] * t + SCHIENE, (a, b), t))
        gleise.sort(key=lambda g: g[0])
        unter = [g for g in gleise if g[1] and not any(np.hypot(*(g[2] - q)) < 34 for _, q in stuetzen.get('alle', []))]
        if not unter:
            continue
        lagen = [g[0] for g in gleise]
        plaetze = [lagen[0] - 3.2] + [(x + y) / 2 for x, y in zip(lagen, lagen[1:]) if y - x > 4.55] + [lagen[-1] + 3.2]
        ort_da = max(p for p in plaetze if p < unter[0][0])
        kette = [ort_da]
        while kette[-1] < unter[-1][0]:
            naechstes = min(g[0] for g in unter if g[0] > kette[-1])
            moeglich = [p for p in plaetze if p > naechstes]
            nah = [p for p in moeglich if p - kette[-1] < JOCH]
            kette.append(max(nah) if nah else min(moeglich))
        erster = len(masten)
        hoch = {}
        for p in kette:
            h = min(gleise, key=lambda g: abs(g[0] - p))[3]
            q = mitte + quer * p
            hoch[p] = h
            masten.append([*q, h, 8.6 if starr else 11.5, math.degrees(math.atan2(quer[1], quer[0]))])
        for i, (x, y) in enumerate(zip(kette, kette[1:])):
            dazwischen = [g for g in unter if x < g[0] < y]
            if dazwischen:
                joche.append([erster + i, erster + i + 1, 0 if starr else 1, *[w for g in dazwischen for w in (*g[2], g[3] + DRAHT)]])
                for g in dazwischen:
                    stuetzen[g[4]].append((g[5], len(stuetzen['alle'])))
                    stuetzen['alle'].append((g[4], g[2]))
    # Einsame Masten ohne Querträger weglassen
    gebraucht = sorted({m for j in joche for m in j[:2]})
    neu = {m: i for i, m in enumerate(gebraucht)}
    masten = [masten[m] for m in gebraucht]
    joche = [[neu[j[0]], neu[j[1]], *j[2:]] for j in joche]
    # Fahrdraht von jeder Aufhängung aus in beide Richtungen bis zur nächsten
    draht, fertig = [], set()
    for kante_, liste in list(stuetzen.items()):
        if kante_ == 'alle':
            continue
        for t, nr in liste:
            for a, b, t0 in ((*kante_, t), (*kante_[::-1], 1 - t)):
                weg, stelle, ziel, laenge = [], t0, None, 0.
                for _ in range(40):
                    k = (a, b) if a < b else (b, a)
                    dort = [(u if a < b else 1 - u, m) for u, m in stuetzen.get(k, []) if (u if a < b else 1 - u) > stelle + 1e-6]
                    ende = min(dort) if dort else (1., None)
                    zahl = max(1, round(netz.l(a, b) * (ende[0] - stelle) / 9))
                    for u in np.linspace(stelle, ende[0], zahl + 1)[1 if weg else 0:]:
                        weg.append((*netz.bogen(a, b, [u])[0], netz.h[a] * (1 - u) + netz.h[b] * u + SCHIENE + DRAHT))
                    laenge += netz.l(a, b) * (ende[0] - stelle)
                    if ende[1] is not None:
                        ziel = ende[1]
                        break
                    c = netz.gerade(a, b)
                    if c is None or netz.nb[b][c].get('electrified') != 'contact_line' or laenge > 130 or not im_umkreis(netz.p[b], 420):
                        break
                    a, b, stelle = b, c, 0.
                paar = frozenset((nr, ziel)) if ziel is not None else (nr, a, b)
                if paar not in fertig and laenge > 6:
                    fertig.add(paar)
                    draht.append(weg)
    print(f'{len(masten)} Masten, {len(joche)} Querträger, {len(draht)} Felder Fahrdraht, {sum(math.dist(p, q) for w in draht for p, q in zip(w, w[1:])) / 1000:.1f} km')
    return masten, joche, draht


def prellboecke(netz):
    """[Ost, Nord, Höhe, Winkel hinaus] an allen Gleisen, die im Gebiet enden"""
    aus = []
    for k in netz.p:
        if len(netz.nb[k]) == 1 and im_umkreis(netz.p[k], 150):
            r = -netz.r(k, next(iter(netz.nb[k])))
            aus.append([*netz.p[k], netz.h[k], math.degrees(math.atan2(r[1], r[0]))])
    return aus


def abstellgleise(netz, wege):
    """Stumpfgleise, auf denen ein Zug stehen kann, ohne einem Fahrweg zu nahe zu kommen: (freie Länge, Fahrdraht, Knoten vom
    Prellbock aus). Zwischen zwei abgestellten Zügen bleiben mindestens 3,4 m von Gleismitte zu Gleismitte."""
    fahrt = unary_union([LineString([netz.p[k] for k in f['knoten']]) for f in wege])
    belegt, aus = [], []
    for k in sorted(netz.p, key=lambda k: abs(an(netz.p[k])[0]) + abs(an(netz.p[k])[1])):
        if len(netz.nb[k]) != 1 or not im_umkreis(netz.p[k], 150):
            continue
        weg, lang = [k], 0.
        while lang < 215 and len(weg) < 60:
            naechste = [q for q in netz.nb[weg[-1]] if q not in weg]
            if len(naechste) != 1 or (len(weg) > 1 and len(netz.nb[weg[-1]]) != 2):
                lang -= 14   # Platz bis zur Weiche
                break
            if fahrt.distance(Point(netz.p[naechste[0]])) < 4.2 or any(b.distance(Point(netz.p[naechste[0]])) < 3.4 for b in belegt):
                break
            lang += netz.l(weg[-1], naechste[0])
            weg.append(naechste[0])
        if lang > 38:
            belegt.append(LineString([netz.p[q] for q in weg]))
            aus.append((lang, all(netz.nb[a][b].get('electrified') == 'contact_line' for a, b in zip(weg, weg[1:])), weg))
    print(f'{len(aus)} Abstellgleise mit {sum(a[0] for a in aus):.0f} m')
    return aus


# ------------------------------------------------------------------------------------------------ Ausgabe

def lagen(netz, stuecke):
    """An Weichen und Kreuzungen überlappen sich zwei Schotterbetten. Damit sie nicht flimmern, liegt jedes auf einer eigenen Lage."""
    betten = [LineString(netz.bogen(a, b, np.linspace(0, 1, 4))).buffer(1.7, cap_style='flat') for a, b, _ in stuecke]
    baum, aus = STRtree(betten), [0] * len(betten)
    for i, bett in enumerate(betten):
        belegt = {aus[j] for j in baum.query(bett) if j < i and bett.intersection(betten[j]).area > .5}
        aus[i] = min(set(range(9)) - belegt)
    return aus


def schreiben(netz, wege, konflikte, zeichen, steige, masten, joche, draht):
    fest = lambda w, n=2: [fest(q, n) for q in w] if isinstance(w, (list, tuple, np.ndarray)) else (int(w) if isinstance(w, (int, np.integer)) else round(float(w), n) + 0.)
    auf_weg = {k for f in wege for k in f['knoten']}
    stuecke = [(a, b, t) for a in netz.p for b, t in netz.nb[a].items() if a < b and (im_umkreis(netz.p[a], 700) or im_umkreis(netz.p[b], 700) or a in auf_weg and b in auf_weg)]
    nr = {}
    for a, b, _ in stuecke:
        for k in (a, b):
            nr.setdefault(k, len(nr))
    knoten = [[*netz.p[k], netz.h[k], math.degrees(math.atan2(*netz.an[k][::-1])) % 180] for k in nr]
    gleise = []
    for (a, b, t), lage in zip(stuecke, lagen(netz, stuecke)):
        mitte = an((netz.p[a] + netz.p[b]) / 2)
        beton = t.get('usage') == 'main' and not (abs(mitte[0]) < 330 and -160 < mitte[1] < 0)
        gleise.append([nr[a], nr[b], int(beton) + 2 * (t.get('electrified') == 'contact_line'), lage])
    bahnsteig = []
    for s in steige:
        a0, a1 = s['profil'][0][0], s['profil'][-1][0]
        n = float(an(np.array(s['ring'].exterior.coords))[:, 1].mean())
        bahnsteig.append({'name': s['name'], 'stufe': s['hoehe'], 'achse': fest([*ort(a0, n), *ort(a1, n)]), 'hoehen': fest([h for _, h in s['profil']], 3),
                          'umriss': fest(np.array(s['ring'].exterior.coords)[:-1]), 'kanten': [fest(np.array(k)) for k in kanten(s)]})
    listen = {
        'bruecke': [bruecke()], 'mauer': fest(stuetzmauer()), 'knoten': fest(knoten), 'gleise': gleise,
        'fahrwege': [{'name': f['name'], 'von': f['von'], 'nach': f['nach'], 'gleis': f['gleis'], 'halt': fest(f['halt'], 1), 'frei': fest(f['frei'], 1),
                      'signale': [[i, fest(s, 1)] for s, i in f['signale']], 'knoten': [nr[k] for k in f['knoten']]} for f in wege],
        'konflikte': fest(konflikte, 1), 'signale': [fest([*q, math.degrees(math.atan2(r[1], r[0])), seite]) for q, r, seite in zeichen],
        'bahnsteige': bahnsteig, 'abgestellt': [[fest(l, 1), int(d), [nr[k] for k in w]] for l, d, w in abstellgleise(netz, wege)], 'prellboecke': fest(prellboecke(netz)), 'masten': fest(masten), 'joche': fest(joche), 'draht': [fest([w for q in d for w in q]) for d in draht],
    }
    kurz = lambda w: json.dumps(w, ensure_ascii=False, separators=(',', ':'))
    text = []
    for name, liste in listen.items():
        je = 12 if name in ('mauer', 'knoten', 'gleise') else 1   # kurze Einträge zusammen in eine Zeile
        text.append(f'"{name}": [\n' + ',\n'.join(','.join(kurz(e) for e in liste[i:i + je]) for i in range(0, len(liste), je)) + '\n]')
    ziel = ORDNER / 'assets/stadt/gleise.json'
    ziel.write_text('{\n' + ',\n'.join(text) + '\n}\n', 'utf-8', newline='\n')
    print(f'{len(knoten)} Knoten, {len(gleise)} Gleisstücke, {len(listen["prellboecke"])} Prellböcke, {len(zeichen)} Signale, {ziel.stat().st_size / 1e6:.1f} MB')


def laden():
    daten = json.loads((ORDNER / 'daten/osm/bahn.json').read_text('utf-8'))['elements']
    arten = {e['id']: e['tags'] for e in daten if e['type'] == 'node' and e.get('tags', {}).get('railway') in ('switch', 'railway_crossing', 'buffer_stop')}
    netz = Netz([e for e in daten if e['type'] == 'way' and e.get('tags', {}).get('railway') == 'rail'], arten)
    return daten, netz


def bauen():
    daten, netz = laden()
    netz.beschneiden()
    netz.ausduennen()
    netz.achsen()
    netz.teilen()
    netz.achsen()
    netz.glaetten()
    netz.achsen()
    netz.hoehen(Gelaende())
    print(len(netz.p), 'Knoten,', sum(len(v) for v in netz.nb.values()) // 2, 'Stücke,', round(sum(netz.l(a, b) for a in netz.p for b in netz.nb[a]) / 2000, 1), 'km')
    return daten, netz


def alles(daten, netz):
    zeichen = signale(daten, netz)
    wege, konflikte = fahrwege(netz, zeichen)
    steige = bahnsteige(daten, netz)
    schreiben(netz, wege, konflikte, zeichen, steige, *oberleitung(netz, wege))


if __name__ == '__main__':
    alles(*bauen())
