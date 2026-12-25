"""Dächer aus der Luft vermessen: Farbe und Deckung je Dachfläche, Gauben und Kamine, dazu Geschosse und Putz aus OpenStreetMap.

    python dachdaten.py [ORDNER]    schreibt assets/stadt/daecher.json, dauert mit vier Prozessen gut drei Minuten, beim ersten Mal fünf
    python dachdaten.py pruefen     vergleicht die Gauben und Kamine der Datei mit der unabhängigen Zählung

Danach baut das Spiel die Häuser beim nächsten Start neu (Lod2Import). Für beides müssen die .gml in daten/lod2 liegen. Nötig sind
numpy, shapely und die Quellen, 0,7 GB zu laden und entpackt noch einmal 1,1 GB. In PowerShell aus dem Projektordner:

    $amt = "https://download1.bayernwolke.de/a"
    foreach ($e in 639..641) { foreach ($n in 5358, 5359) {
        curl.exe --fail --create-dirs -o "daten/dop20/32${e}_$n.tif" "$amt/dop20/data/32${e}_$n.tif"
        curl.exe --fail --create-dirs -o "daten/dom20/32${e}_${n}_20_DOM.tif" "$amt/dom20/DOM/32${e}_${n}_20_DOM.tif" } }
    curl.exe --fail -o daten/osm/gebaeude.json --data-urlencode "data@daten/osm/gebaeude.txt" https://overpass-api.de/api/interpreter

Luftbild (DOP20) und Oberflächenmodell (DOM20) sind von der Bayerischen Vermessungsverwaltung, CC BY 4.0, beide vom Bildflug am
23.05.2026. Sie bleiben draußen, ORDNER ist der Ort, unter dem sie liegen (sonst daten). Die Angaben zu Geschossen, Deckung und Putz
sind von den OpenStreetMap-Mitwirkenden, ODbL.

Aufbau von daecher.json:
    palette   [[Deckung, Farbe], ...]. Deckung ist ziegel, blech, kupfer, kies, bitumen (auch Platten) oder gruen
    haeuser   je amtlicher Gebäudenummer (hinten in gml:id, DEBY_LOD2_...):
        f     Platz in der Palette für alle Dachflächen, oder eine Liste mit einem Platz je Fläche, -1 = nicht zu sehen
        g     Gauben [Fläche, u, v, Breite, Tiefe, Art, Platz in der Palette], Art 1 = Giebel, 2 = Schleppdach oder flach.
              Der letzte Wert steht nur da, wenn die Gaube anders gedeckt ist als das Dach
        k     Kamine [Fläche, u, v, Breite, Tiefe, Höhe über dem Dach]
        n     Steile Flächen, die für die Suche zu schmal sind. Dort ist nicht bekannt, ob es Gauben gibt
        s     Geschosse mit Erdgeschoss, 2 bis 7 (mehr kennt fassade.gdshader nicht) und nur, wenn sie zur amtlichen Traufhöhe passen
        w     Farbe des Putzes
Die Nummer einer Fläche ist ihr Platz unter allen RoofSurface-Vielecken des Gebäudes. u läuft entlang der Traufe, bergauf gesehen
nach rechts, v waagrecht bergauf, beide in Metern des Spiels ab der Ecke unten links. (u, v) ist die Mitte der Vorderkante. Breite und Tiefe
gelten im Grundriss samt Dachüberstand, der ganze Kasten liegt innerhalb der Fläche."""
import os
os.environ.setdefault('OPENBLAS_NUM_THREADS', '1')  # gerechnet wird in mehreren Prozessen
import json
import sys
import time
from collections import Counter, defaultdict
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import shapely
from gaubennetz import SONNE, fenster, hoehe, kaesten, karten, lade_netze, lage, lies_pruefung, streifen
from luftbild import G, PROZESSE, Mosaik, entpacken, haeuser, normale, spalte, spiel, utm, zeile

WURZEL = Path(__file__).parent.parent
ZIEL = WURZEL / 'assets/stadt/daecher.json'
GEBIET = -1060, 660  # City.AREA mit 60 m Rand, weiter draußen zeigt das Spiel keine Gauben
FLACH, BLECH = 10., 19.  # Grad: darunter liegt Kies oder Dachbahn, darunter noch kein Ziegel
DECKUNGEN = {'ziegel': 16, 'blech': 6, 'kupfer': 3, 'kies': 5, 'bitumen': 5, 'gruen': 4}  # so viele Farben in der Palette
MATERIAL = {'roof_tiles': 'ziegel', 'tiles': 'ziegel', 'copper': 'kupfer', 'metal': 'blech', 'metal sheet': 'blech', 'tar_paper': 'bitumen',
            'gravel': 'kies', 'roof_greening': 'gruen', 'grass': 'gruen'}


# ------------------------------------------------------------------------------------------------ Farben umrechnen

XYZ = np.array([[.4124, .3576, .1805], [.2126, .7152, .0722], [.0193, .1192, .9505]])
WEISS = XYZ.sum(1)


def linear(c):
    c = np.asarray(c, float) / 255
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def srgb(l):
    l = np.clip(l, 0, 1)
    return np.where(l <= .0031308, l * 12.92, 1.055 * l ** (1 / 2.4) - .055) * 255


def lab(l):
    x = np.asarray(l) @ XYZ.T / WEISS
    f = np.where(x > .008856, np.cbrt(np.maximum(x, 1e-9)), 7.787 * x + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def aus_lab(farbe):
    farbe = np.asarray(farbe, float)
    y = (farbe[..., 0] + 16) / 116
    f = np.stack([y + farbe[..., 1] / 500, y, y - farbe[..., 2] / 200], -1)
    return np.where(f > .2069, f ** 3, (f - 16 / 116) / 7.787) * WEISS @ np.linalg.inv(XYZ).T


# ------------------------------------------------------------------------------------------------ Farbe je Dachfläche

def _weiten(m, r):
    for _ in range(r):
        q = m.copy()
        q[1:] |= m[:-1]
        q[:-1] |= m[1:]
        q[:, 1:] |= m[:, :-1]
        q[:, :-1] |= m[:, 1:]
        m = q
    return m


def messen(haus):
    """Je Dachfläche der Median der Bildpunkte, ohne Rand, Aufbauten und Schlagschatten von Nachbarn und Bäumen. Die von der Sonne
    abgewandte Seite bleibt drin, ihre Farbe rechnet beleuchtung() um. rot = Median des rötesten Drittels."""
    aus = []
    ecken = np.concatenate([ringe[0] for ringe in haus['dach']]) if haus['dach'] else np.zeros((0, 3))
    if not len(ecken):
        return aus
    s0, z0 = int(spalte(ecken[:, 0].min())) - 3, int(zeile(ecken[:, 1].max())) - 3
    b, h = int(np.ptp(ecken[:, 0]) / G) + 8, int(np.ptp(ecken[:, 1]) / G) + 8
    if s0 < 0 or z0 < 0 or s0 + b > 15000 or z0 + h > 10000 or b * h > 4e6:
        return aus
    weit = 200  # Bildpunkte: so weit nach Südwesten reicht die Suche nach dem, was einen Schatten wirft
    hoehen = DOM.hole(s0 - weit, z0 - 20, b + weit + 20, h + weit + 20)
    bild = DOP.hole(s0, z0, b, h)
    ee, nn = np.meshgrid(utm_ost(np.arange(b) + s0), utm_nord(np.arange(h) + z0))
    waagrecht = np.hypot(*SONNE[:2])
    for nr, ringe in enumerate(haus['dach']):
        n, _ = normale(ringe[0])
        if n[2] < .02:
            continue
        flaeche = shapely.make_valid(shapely.Polygon(ringe[0][:, :2], [r[:, :2] for r in ringe[1:]]))
        kern = flaeche.buffer(-.6)
        kern = kern if kern.area >= 2 else flaeche.buffer(-.3)
        if kern.area < 1:
            continue
        shapely.prepare(kern)
        m = shapely.contains_xy(kern, ee, nn)
        if m.sum() < 20:
            continue
        zz, ss = np.nonzero(m)
        o = ringe[0].mean(0)
        hoch = hoehen[zz + 20, ss + weit]
        r = hoch - (o[2] - (n[0] * (ee[m] - o[0]) + n[1] * (nn[m] - o[1])) / n[2])
        wild = np.zeros(m.shape, bool)
        wild[m] = np.abs(r - np.median(r)) > .35
        wild = _weiten(wild, 2)[m]
        schatten = np.full(len(zz), -1e9, np.float32)
        for t in np.arange(.4, 38, .4):
            z = np.clip(np.round(zz + 20 - SONNE[1] / waagrecht * t / G).astype(int), 0, hoehen.shape[0] - 1)
            s = np.clip(np.round(ss + weit + SONNE[0] / waagrecht * t / G).astype(int), 0, hoehen.shape[1] - 1)
            np.maximum(schatten, hoehen[z, s] - t * SONNE[2] / waagrecht, out=schatten)
        dunkel = np.zeros(m.shape, bool)
        dunkel[m] = schatten > hoch + .25
        gut = ~wild & ~_weiten(dunkel, 2)[m]
        farben = bild[zz, ss].astype(np.float32)
        if gut.sum() < 20:
            continue
        laub = gruen(farben)
        farben = farben[gut]
        roeter = np.argsort(farben[:, 0] - farben[:, 2])[-(len(farben) * 3 // 10):]
        aus.append(dict(nr=nr, flaeche=flaeche.area, zahl=len(farben), wild=float(wild.mean()), winkel=float(max(n @ SONNE, 0)), gruen=float(laub),
                        neigung=float(np.degrees(np.arccos(n[2]))), n=n, bild=np.median(farben, 0), rot=np.median(farben[roeter], 0)))
    return aus


def gruen(farben):
    """Anteil der Bildpunkte mit Laub"""
    return (2 * farben[:, 1] - farben[:, 0] - farben[:, 2] > 24).mean()


def utm_ost(s):
    return 639000 + (s + .5) * G


def utm_nord(z):
    return 5360000 - (z + .5) * G


def beleuchtung(je_haus):
    """Wie hell eine Fläche bei welchem Winkel zur Sonne ist, je Farbkanal. Gemessen an Flächenpaaren desselben Hauses: Die beiden
    Seiten eines Dachs sind meist gleich gedeckt. Gibt eine Funktion zurück, die eine Farbe auf volle Sonne umrechnet."""
    stellen = np.array([0, .08, .16, .25, .35, .5, .65, .8, 1.])
    a, b, d, w = [], [], [], []
    for flaechen in je_haus:
        l = [f for f in flaechen if f['zahl'] > 60 and f['wild'] < .45 and f['gruen'] < .3 and 14 < f['neigung'] and f['winkel'] > 0]
        for i, f in enumerate(l):
            for g in l[i + 1:]:
                if abs(f['winkel'] - g['winkel']) > .05:
                    a.append(f['winkel'])
                    b.append(g['winkel'])
                    d.append(np.log(linear(f['bild']) + .002) - np.log(linear(g['bild']) + .002))
                    w.append(min(f['zahl'], g['zahl'], 800) / (len(l) - 1))
    eins = np.eye(len(stellen))[:, :-1]  # bei 1 ist der Wert festgelegt
    x = np.stack([np.interp(a, stellen, e) - np.interp(b, stellen, e) for e in eins.T], 1)
    d, w = np.array(d), np.array(w, float)
    tafel = np.zeros((len(stellen), 3))
    for c in range(3):  # kleinste Beträge statt kleinster Quadrate, denn manche Paare sind doch verschieden gedeckt
        g = w
        for _ in range(30):
            q = x * g[:, None]
            loesung = np.linalg.solve(q.T @ x + 1e-6 * np.eye(x.shape[1]), q.T @ d[:, c])
            g = w / np.maximum(np.abs(d[:, c] - x @ loesung), .05)
        tafel[:-1, c] = loesung
    print(len(a), 'Flächenpaare, Schattenseite gegen volle Sonne', np.exp(tafel[1]).round(2).tolist())
    return lambda farbe, winkel: linear(farbe) / np.exp([np.interp(winkel, stellen, tafel[:, c]) for c in range(3)])


def einfaerben(flaechen, umrechnen):
    """Setzt je Fläche die Farbe bei voller Sonne und ihr Gewicht. Ist eine geneigte Fläche grau, ihr rötestes Drittel aber ziegelrot, dann
    ist es ein Ziegeldach unter Solarzellen oder mit großen Blechgauben, und das Drittel zählt."""
    for f in flaechen:
        f['farbe'], rot = (lab(np.minimum(umrechnen(f[k], f['winkel']), 1.2)) for k in ('bild', 'rot'))
        if f['neigung'] > FLACH and np.hypot(*f['farbe'][1:]) < 7 and min(rot[1:]) > 8:
            f['farbe'] = rot
        f['gewicht'] = min(f['zahl'], 3000) * max(f['winkel'], .05) ** 1.5


def abstand(a, b):
    """Unterschied zweier Farben wie CIE94: Je kräftiger beide sind, desto weniger zählt, wie kräftig. Helligkeit zählt halb."""
    bunt = np.hypot(a[1], a[2]), np.hypot(b[1], b[2])
    mitte = np.sqrt(bunt[0] * bunt[1])
    ton = max((a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2 - (bunt[0] - bunt[1]) ** 2, 0)
    return np.sqrt((.5 * (a[0] - b[0])) ** 2 + ((bunt[0] - bunt[1]) / (1 + .045 * mitte)) ** 2 + ton / (1 + .015 * mitte) ** 2)


def deckung(neigung, farbe):
    """Die Grenzen sind an Ausschnitten aus dem Luftbild abgelesen. Dunkles Blaugrün ist kein Kupfer, sondern ein übersehener Schatten,
    Glas oder Schiefer."""
    hell, a, b = farbe
    bunt = np.hypot(a, b)
    if a < (-6 if neigung < FLACH else -4.5) and bunt > 5.5 and -4 < b < 7 and hell > 48:
        return 'kupfer'
    if neigung < FLACH:
        return 'gruen' if b > 8 and a < b * .72 else 'kies' if 60 < hell < 88 else 'bitumen'
    return 'blech' if hell > 88 and bunt < 6 or neigung < BLECH and bunt < 9 else 'ziegel'


def gruppen(flaechen):
    """Flächen gleicher Deckung zusammenfassen, flache und geneigte getrennt: [{art, farbe, nr, flaeche, flach}]. Die Farbe bestimmen vor
    allem die besonnten Flächen. Im Schatten ist sie unsicher, solche Flächen schließen sich deshalb eher der übrigen Dachfarbe an."""
    aus = []
    for flach in (False, True):
        l = [f for f in flaechen if (f['neigung'] < FLACH) == flach and f['wild'] < .75 and f['gruen'] < .5]
        l.sort(key=lambda f: -f['gewicht'] * f['flaeche'] ** .5)
        gr = []
        for f in l:
            art = deckung(f['neigung'], f['farbe'])
            grenze = 9 + 12 * np.clip((.5 - f['winkel']) / .4, 0, 1)
            g = min(gr, key=lambda g: abstand(g['farbe'], f['farbe']), default=None)
            if g and (art == 'kupfer') != (g['art'] == 'kupfer') and f['winkel'] > .4:  # Kupfer und graues Blech liegen nah beieinander
                grenze = 6
            if g is None or abstand(g['farbe'], f['farbe']) > grenze:
                g = dict(farbe=f['farbe'], gewicht=0, nr=[], flaeche=0, art=art, neigung=f['neigung'], flach=flach)
                gr.append(g)
            summe = g['gewicht'] + f['gewicht']
            g['farbe'] = (g['farbe'] * g['gewicht'] + f['farbe'] * f['gewicht']) / summe
            g['gewicht'] = summe
            g['nr'].append(f['nr'])
            g['flaeche'] += f['flaeche']
            g['art'] = deckung(g['neigung'], g['farbe'])
        if not gr:
            continue
        haupt = max(gr, key=lambda g: g['gewicht'] * g['flaeche'] ** .5)
        ganz = sum(g['flaeche'] for g in gr)
        bleibt = [haupt]
        for g in gr:
            if g is haupt:
                continue
            solar = haupt['art'] == 'ziegel' and not flach and g['farbe'][2] < -3
            metall = g['art'] in ('kupfer', 'blech') and g['art'] != haupt['art'] and g['flaeche'] > 8
            if not solar and (metall or g['flaeche'] > max(40, .25 * ganz)):
                bleibt.append(g)
            else:
                haupt['nr'] += g['nr']
                haupt['flaeche'] += g['flaeche']
        aus += bleibt
    return aus


def spielfarbe(art, farbe):
    """Gemessene Farbe in den Farbraum des Spiels: dunkler und kräftiger als im Luftbild. Helle Dächer bleiben heller als dunkle, nur an
    den Grenzen rücken sie zusammen."""
    hell, a, b = farbe
    bunt, ton = np.hypot(a, b), np.degrees(np.arctan2(b, a))
    von, bis = {'ziegel': (25, 60), 'blech': (36, 74), 'kupfer': (45, 66), 'kies': (38, 66), 'bitumen': (30, 76), 'gruen': (36, 58)}[art]
    mitte, weite = (von + bis) / 2, (bis - von) / 2
    hell = mitte + weite * np.tanh((45 + .95 * (hell - 77.6) - mitte) / weite * .95)  # 77,6 ist die Mitte aller Ziegeldächer
    if art == 'ziegel':
        bunt = 1.4 * bunt + .02 * bunt ** 2 if b > 0 else min(1.4 * bunt, 8)  # Schiefer ist nur ein wenig blau
        ton = ton - 12 if 20 < ton < 100 else ton
    elif art == 'kupfer':
        bunt, ton = 1.5 * bunt + 4, np.clip(ton % 360, 145, 175)
    elif art == 'gruen':  # im Mai sind die Pflanzen auf dem dünnen Boden eher braun, so hielte man das Dach für Erde
        bunt, ton = 1.2 * bunt + 6, np.clip(ton + 18, 90, 130)
    else:
        bunt = min(1.2 * bunt, 8 if b < 0 else 20)
    bunt = min(bunt, 52)
    return np.array([hell, bunt * np.cos(np.radians(ton)), bunt * np.sin(np.radians(ton))])


def palette(alle):
    """Je Deckung einige Farben, zu denen alle Dächer passen. Setzt g['platz'] und gibt [[Deckung, Farbe]] zurück."""
    aus = []
    wuerfel = np.random.default_rng(1)
    for art, anzahl in DECKUNGEN.items():
        gr = [g for g in alle if g['art'] == art]
        if not gr:
            continue
        x, w = np.array([spielfarbe(art, g['farbe']) for g in gr]), np.sqrt([g['flaeche'] for g in gr])
        mitten = x[wuerfel.choice(len(x), min(anzahl, len(x)), False, w / w.sum())]
        for _ in range(60):
            naechste = ((x[:, None] - mitten) ** 2).sum(2).argmin(1)
            mitten = np.array([np.average(x[naechste == k], 0, w[naechste == k]) if (naechste == k).any() else mitten[k] for k in range(len(mitten))])
        reihe = mitten[:, 0].argsort()  # von dunkel nach hell
        naechste = ((x[:, None] - mitten[reihe]) ** 2).sum(2).argmin(1)
        for g, k in zip(gr, naechste):
            g['platz'] = len(aus) + int(k)
        aus += [[art, '%02x%02x%02x' % tuple(int(round(float(c))) for c in srgb(aus_lab(m)))] for m in mitten[reihe]]
    return aus


# ------------------------------------------------------------------------------------------------ Gauben und Kamine

def suchen(haus):
    """Gauben und Kamine eines Hauses als [(Art, Fläche, u, v, Breite, Tiefe, Höhe, Buntheit gegen das Dach, Sicherheit)] und die Flächen,
    die für die Suche zu schmal sind"""
    funde, schmal = [], []
    for nr, ringe in enumerate(haus['dach']):
        f = streifen(ringe, DOM, DOP)
        if f is None:
            n, inhalt = normale(ringe[0])
            if np.ptp(ringe[0][:, 2]) > 3.2 and .35 < n[2] < .85 and inhalt > 5:
                schmal.append(nr)
            continue
        funde += einpassen(ordnen(auswerten(f, nr)), umriss(f), f['steigung'])
    return funde, schmal


def auswerten(f, nr):
    """Was das Netz auf einem Streifen findet, ohne Äste und Querhäuser"""
    l = kaesten(karten(NETZE, f), f)
    u, v = f['us'] - f['us'][0] + .1, f['vs'] - f['vs'][0] + .1

    def feld(k, r):
        m = np.zeros(f['maske'].shape, bool)
        m[np.ix_((v > k[2] - r) & (v < k[2] + k[4] + r), (u > k[1] - r) & (u < k[1] + k[3] + r))] = True
        return m & f['maske']

    belegt = np.any([feld(k, .2) for k in l], 0) if l else np.zeros(f['maske'].shape, bool)
    frei = f['maske'] & ~belegt
    dach = np.median(f['farbe'][frei if frei.sum() > 40 else f['maske']], 0)
    aus = []
    for k in l:
        innen = feld(k, -.4 if min(k[3:5]) > 1.4 else 0)
        if innen.sum() < 3 or k[0] != 'k' and k[3] > 6.5:  # breiter ist kein Dachfenster mehr, sondern ein Querhaus
            continue
        c = f['farbe'][innen].astype(float)
        if gruen(c) > .5:  # ein Ast über dem Dach
            continue
        rund = feld(k, 1.2) & frei
        hub = np.percentile(f['r'][innen], 90) - np.median(f['r'][rund if rund.sum() > 5 else f['maske']])
        bunt = [np.hypot(*lab(linear(q))[1:]) for q in (np.median(c, 0), dach)]
        # Gauben sieht das Netz rundum gut 20 cm zu groß, so der Vergleich mit den 1143 von Hand gemessenen Kästen, die es wiederfindet
        zuviel = np.interp(k[3:5], (1.5, 2.2), (.15, .5)) if k[0] != 'k' else np.zeros(2)
        breite, tiefe = k[3:5] - zuviel
        aus.append([k[0], nr, k[1] + k[3] / 2, k[2] + zuviel[1] / 2, breite, tiefe, float(hub), bunt[0] / max(bunt[1], 1), k[5]])
    return aus


def umriss(f):
    """Die Dachfläche in (u, v) ab ihrer Ecke unten links"""
    drehung = np.array([f['quer'], f['auf']])
    return shapely.transform(f['vieleck'], lambda p: (p - f['o'][:2]) @ drehung.T - [f['u'][0], 0])


# ------------------------------------------------------------------------------------------------ Kamine auf Brandmauern

def brandmauern(gross):
    """Dachflächen, die seitlich aneinanderstoßen und in dieselbe Richtung fallen: [(Haus, Fläche, Lage)] und
    [(a, b, u der Kante in a, liegen beide in einer Ebene?)]"""
    alle = [(h['nr'], nr, f) for h in gross for nr, f in enumerate(map(lage, h['dach'])) if f]
    baum = shapely.STRtree([f['vieleck'] for *_, f in alle])
    kanten = []
    for i, (*_, a) in enumerate(alle):
        rand = a['vieleck'].buffer(.3)
        for j in baum.query(rand):
            b = alle[j][2]
            if j <= i or a['auf'] @ b['auf'] < .985 or abs(a['steigung'] - b['steigung']) > .4:
                continue
            p = shapely.get_coordinates(rand.intersection(b['vieleck'].buffer(.3))) - a['o'][:2]
            u, v = p @ a['quer'], p @ a['auf']
            if len(p) and np.ptp(u) < 1.6 and np.ptp(v) > 2:
                kante = (u.min() + u.max()) / 2
                mitte = a['o'][:2] + a['quer'] * kante + a['auf'] * (v.min() + v.max()) / 2
                stufe = abs(hoehe(a, *mitte) - hoehe(b, *mitte))
                if stufe < 2.5:
                    kanten.append((i, int(j), float(kante), bool(stufe < .6 and abs(a['steigung'] - b['steigung']) < .12)))
    return alle, kanten


def buckel(f):
    """Kamine in der Farbe des Dachs übersieht das Netz auf der Sonnenseite. Sie verraten sich im Höhenmodell als Buckel, höher als das
    Dach links, rechts und darunter, und durch ihren Schatten nach Nordosten. Gibt [Fund] oder [] zurück, wie auswerten(). Taugt nur für
    Dächer in einer Ebene, sonst gibt schon die Stufe zwischen ihnen Buckel und Schatten."""
    maske, r = f['maske'], np.where(f['maske'], f['r'], np.nan)
    hell = np.log(f['farbe'].mean(2) + 8)
    hell -= np.median(hell[maske])
    best, wo = .45, None
    for z in range(max(2, len(r) // 2), len(r) - 1):  # weiter unten sind es Gauben, Kamine stehen nahe am First
        for s in range(21, 30):  # die Mauer liegt zwischen Spalte 24 und 25
            hoch = slice(z - 2, z + 3)
            rund = [np.nanmedian(q) if np.isfinite(q).sum() > 6 else np.nan
                    for q in (r[hoch, s - 11:s - 6], r[hoch, s + 7:s + 12], r[max(0, z - 11):max(1, z - 6), s - 2:s + 3])]
            if maske[z, s] and not np.isnan(rund[:2]).any():
                hub = np.nanmean(r[z - 1:z + 2, s - 1:s + 2]) - np.nanmax(rund)
                if hub > best:
                    best, wo = hub, (z, s)
    if wo is None or gruen(f['farbe'][wo[0] - 2:wo[0] + 3, wo[1] - 2:wo[1] + 3].reshape(-1, 3).astype(float)) > .5:
        return []
    weg = -SONNE[:2] / np.hypot(*SONNE[:2])
    for t in range(3, 12):
        z, s = (round(o + weg @ f[k] * t) for o, k in zip(wo, ('auf', 'quer')))
        if 1 <= z < len(r) - 1 and 1 <= s < r.shape[1] - 1 and maske[z, s] and hell[z - 1:z + 2, s - 1:s + 2].mean() < -.2:
            return [['k', 0, (wo[1] + .5) * .2, (wo[0] + .5) * .2 - .45, 1., .9, float(best), 1., .5]]  # wie groß er ist, sieht man nicht
    return []


def suchen_mauer(x):
    """Kamine auf einer Brandmauer als [(auf Fläche b?, Fund)]. Sie gehören zum höheren Dach, bei gleicher Höhe zu dem, auf dem ihre Mitte liegt"""
    a, b, kante, eben = x
    f = fenster(a, b, kante, DOM, DOP)
    if f is None:
        return []
    l = [k for k in auswerten(f, 0) if k[0] == 'k' and abs(k[2] - 5) < .9 and k[4] > .6]  # schmaler ist es nur der Rand einer blanken Mauer
    aus = []
    for k in l or (buckel(f) if eben else []):
        mitte = a['o'][:2] + a['quer'] * (kante - 5 + k[2]) + a['auf'] * (f['vs'][0] - .1 + k[3] + k[5] / 2)
        stufe = hoehe(b, *mitte) - hoehe(a, *mitte)
        auf_b = stufe > 0 if abs(stufe) > .6 else b['vieleck'].distance(shapely.Point(mitte)) < a['vieleck'].distance(shapely.Point(mitte))
        g = b if auf_b else a
        p = mitte - g['o'][:2]
        aus.append((bool(auf_b), ['k', 0, float(p @ g['quer'] - g['u'][0]), float(p @ g['auf'] - k[5] / 2), *k[4:]]))
    return aus


def mauerkamine(gross, funde, alle, kanten, neu):
    """Trägt die Kamine auf Brandmauern bei ihren Häusern ein, soweit dort nicht schon einer steht"""
    je = {h['nr']: h for h in gross}
    orte = [ort(je[nr], k) for nr, (l, _) in funde.items() for k in l if k[0] == 'k']
    zahl = 0
    for (i, j, *_), auf_b, k in sorted(((x, *q) for x, l in zip(kanten, neu) for q in l), key=lambda q: -q[2][8]):
        haus, nr, f = alle[j if auf_b else i]
        for fund in einpassen([[k[0], nr, *k[2:]]], umriss(f), f['steigung']):
            mitte = ort(je[haus], fund)
            frei = not any(q[1] == nr and kasten(q).intersects(kasten(fund)) for q in funde[haus][0])
            if frei and min((np.hypot(*(mitte - q)) for q in orte), default=9) > 1.5:
                funde[haus][0].append(fund)
                orte.append(mitte)
                zahl += 1
    print(f'{len(kanten)} Brandmauern, {sum(map(len, neu))} Kamine darauf, {zahl} davon neu')


def ordnen(l):
    """Gauben einer Reihe bekommen dieselbe Art, Größe und Höhe und, wenn sie fast gleichmäßig stehen, denselben Abstand"""
    offen = sorted((k for k in l if k[0] != 'k'), key=lambda k: k[3])
    aus = [k for k in l if k[0] == 'k']
    while offen:
        erste = offen[0]
        reihe = [k for k in offen if abs(k[3] - erste[3]) < .7 and abs(k[4] / erste[4] - 1) < .3]
        offen = [k for k in offen if not any(k is q for q in reihe)]
        art = max('gs', key=lambda art: sum(k[8] for k in reihe if k[0] == art))
        reihe.sort(key=lambda k: k[2])
        for k in reihe:
            k[0] = art
        for i in (3, 4, 5, 7):
            mitte = float(np.median([k[i] for k in reihe]))
            for k in reihe:
                k[i] = mitte
        if len(reihe) > 2:
            u = np.array([k[2] for k in reihe])
            nummer = np.round((u - u[0]) / np.median(np.diff(u)))
            if len(set(nummer)) == len(u):
                schritt, anfang = np.polyfit(nummer, u, 1)
                if np.abs(anfang + schritt * nummer - u).max() < .4:
                    for k, i in zip(reihe, nummer):
                        k[2] = float(anfang + schritt * i)
        if len(reihe) > 1:  # manche Kästen stoßen aneinander, zwischen den Gauben ist aber eine Lücke
            eng = min(b[2] - a[2] for a, b in zip(reihe, reihe[1:])) - .4
            for k in reihe:
                k[4] = max(1.2, min(k[4], eng))
        aus += reihe
    return aus


def einpassen(l, umriss, steigung):
    """Kästen so verschieben oder verkleinern, dass sie ganz auf der Fläche liegen und eine baubare Höhe haben. Was nicht passt, entfällt."""
    aus = []
    innen = umriss.buffer(-.05)
    shapely.prepare(innen)
    for art, nr, u, v, breite, tiefe, hub, bunt, sicher in l:
        if art == 'k':
            breite, tiefe = np.clip(breite - .2, .5, 2.2), np.clip(tiefe - .2, .5, 1.6)
        else:
            breite = max(breite, 1.1)
            hoch = tiefe * steigung  # so hoch steht der hintere Rand über dem vorderen
            if breite > 1.5 * hoch:  # so flach sind keine Giebel, das ist eine breite Schleppgaube
                art = 's'
            tiefe = np.clip(hoch, *((1.7, 3.4) if art == 'g' else (1.5, 4.2))) / steigung
        wege = [(abs(du) + abs(dv) + 3 * (1 - q), du, dv, q) for du in np.arange(-.8, .81, .2) for dv in np.arange(-.8, .81, .2) for q in (1, .85, .7)]
        for _, du, dv, q in sorted(wege):
            b, t = breite * q, tiefe * (q if art == 'k' else 1)
            if innen.contains(shapely.box(u + du - b / 2, v + dv, u + du + b / 2, v + dv + t)):
                aus.append([art, nr, u + du, v + dv, b, t, hub, bunt, sicher])
                break
    fertig = []  # was sich danach überdeckt, war doppelt
    for k in sorted(aus, key=lambda k: -k[8]):
        if all(kasten(k).intersection(kasten(q)).area < .15 * min(k[4] * k[5], q[4] * q[5]) for q in fertig):
            fertig.append(k)
    return fertig


def kasten(k):
    return shapely.box(k[2] - k[4] / 2, k[3], k[2] + k[4] / 2, k[3] + k[5])


def ort(haus, k):
    """Mitte eines Fundes in UTM"""
    a = haus['dach'][k[1]][0]
    n, _ = normale(a)
    auf = -n[:2] / np.hypot(*n[:2])
    quer = np.array([auf[1], -auf[0]])
    o = a[a[:, 2].argmin()][:2]
    return o + quer * (((a[:, :2] - o) @ quer).min() + k[2]) + auf * (k[3] + k[5] / 2)


def ohne_doppelte(haus, funde):
    """Ein Kamin auf dem First taucht auf beiden Dachseiten auf"""
    aus = []
    for k in sorted(funde, key=lambda k: -k[8]):
        if k[0] != 'k' or all(q[0] != 'k' or q[1] == k[1] or np.hypot(*(ort(haus, k) - ort(haus, q))) > 1.5 for q in aus):
            aus.append(k)
    return aus


# ------------------------------------------------------------------------------------------------ OpenStreetMap

def osm(alle):
    """Je Haus die Angaben der Umrisse, die sich überwiegend mit ihm decken: {Nummer: [(Anteil am Haus, Anteil am Umriss, Angaben)]}"""
    umrisse = []
    for e in json.load(open(WURZEL / 'daten/osm/gebaeude.json', encoding='utf-8'))['elements']:
        ringe = [e] if e['type'] == 'way' else [m for m in e.get('members', []) if m.get('role') in ('outer', 'outline', 'part')]
        for r in ringe:
            p = np.array([(q['lon'], q['lat']) for q in r.get('geometry', [])])
            if len(p) > 3:
                flaeche = shapely.make_valid(shapely.Polygon(np.stack(utm((p[:, 0] - 10.898) * 74092., (p[:, 1] - 48.36895) * 111197.5), 1)))
                if flaeche.area > 4:
                    umrisse.append((flaeche, e.get('tags', {})))
    baum = shapely.STRtree([u[0] for u in umrisse])
    aus = {}
    for haus in alle:
        grund = haus['grund']
        if grund.area < 4:
            continue
        for i in baum.query(grund):
            gemeinsam = grund.intersection(umrisse[i][0]).area
            if gemeinsam > .5 * grund.area:
                aus.setdefault(haus['nr'], []).append((gemeinsam / grund.area, gemeinsam / umrisse[i][0].area, umrisse[i][1]))
    return aus


def traufhoehe(haus):
    """Höhe der längsten waagrechten Wandoberkante über dem Wandfuß"""
    if not haus['wand']:
        return 0
    unten = min(r[0][:, 2].min() for r in haus['wand'])
    laengen = Counter()
    for ringe in haus['wand']:
        a, b = ringe[0], np.roll(ringe[0], -1, 0)
        for p, q in zip(a, b):
            if abs(p[2] - q[2]) < .1 and min(p[2], q[2]) > unten + 1.8:
                laengen[round(p[2] + q[2]) / 2] += np.hypot(*(p - q)[:2])
    return max(laengen, key=laengen.get) - unten if laengen else 0


def angabe(l, feld, mindestens=.5):
    """Der Wert des Umrisses, der am besten passt"""
    l = [q for q in l if feld in q[2] and q[0] > mindestens]
    return max(l, key=lambda q: q[0] * q[1])[2][feld] if l else None


# ------------------------------------------------------------------------------------------------ Ablauf

def _anfang(ordner):
    global DOM, DOP, NETZE
    DOM, DOP, NETZE = Mosaik(ordner, 'dom'), Mosaik(ordner, 'dop'), lade_netze()


def lies(ordner):
    """Die Häuser, von denen es ein Luftbild gibt"""
    entpacken(ordner)
    aus = []
    for haus in haeuser(WURZEL / 'daten/lod2'):
        if not haus['dach']:
            continue
        mitte = np.mean([r[0].mean(0) for r in haus['dach']], 0)
        if 639000 < mitte[0] < 642000 and 5358000 < mitte[1] < 5360000:
            haus['ort'] = np.array(spiel(*mitte[:2]))
            haus['grund'] = shapely.unary_union([shapely.make_valid(shapely.Polygon(r[0][:, :2])) for r in haus['plan'] or haus['dach']])
            aus.append(haus)
    return aus


def innen(haus):
    return GEBIET[0] < haus['ort'].min() and haus['ort'].max() < GEBIET[1]


def schreiben(ordner):
    start = time.time()
    alle = lies(ordner)
    gross = [h for h in alle if h['gebaeude'] and innen(h) and h['grund'].area > 45]
    schlank = [dict(nr=h['nr'], dach=h['dach']) for h in alle]
    with Pool(PROZESSE, _anfang, (ordner,)) as p:
        farben = p.map(messen, schlank, 32)
        print(sum(map(len, farben)), f'Dachflächen gemessen, {time.time() - start:.0f} s', flush=True)
        je = {h['nr']: h for h in schlank}
        funde = dict(zip((h['nr'] for h in gross), p.map(suchen, [je[h['nr']] for h in gross], 8)))
        flaechen, kanten = brandmauern(gross)
        mauerkamine(gross, funde, flaechen, kanten, p.map(suchen_mauer, [(flaechen[i][2], flaechen[j][2], *q) for i, j, *q in kanten], 16))
        print(f'Gauben und Kamine gesucht, {time.time() - start:.0f} s', flush=True)
    umrechnen = beleuchtung(farben)
    for flaechen in farben:
        einfaerben(flaechen, umrechnen)
    karte = osm(alle)
    je_haus = {}
    for haus, flaechen in zip(alle, farben):
        gr = gruppen(flaechen)
        material = MATERIAL.get(angabe(karte.get(haus['nr'], []), 'roof:material'))
        if gr and material:
            g = max(gr, key=lambda g: g['flaeche'])
            if not (material == 'ziegel' and g['flach']):
                g['art'] = material
        if gr:
            je_haus[haus['nr']] = gr
    farbtafel = palette([g for gr in je_haus.values() for g in gr])
    blech = min((i for i, q in enumerate(farbtafel) if q[0] == 'blech'), key=lambda i: abs(lab(linear(rgb(farbtafel[i][1])))[0] - 52))
    aus, zahl = {}, Counter()
    for haus in alle:
        eintrag = {}
        gr = je_haus.get(haus['nr'])
        if gr:
            haupt = {flach: max((g for g in gr if g['flach'] == flach), key=lambda g: g['flaeche'], default=None) for flach in (False, True)}
            plaetze = [-1] * len(haus['dach'])
            for i, ringe in enumerate(haus['dach']):
                g = haupt[np.degrees(np.arccos(min(1, normale(ringe[0])[0][2]))) < FLACH]
                if g:
                    plaetze[i] = g['platz']
            for g in gr:
                for i in g['nr']:
                    plaetze[i] = g['platz']
            eintrag['f'] = plaetze[0] if len(set(plaetze)) == 1 else plaetze
        if haus['nr'] in funde:
            l, schmal = funde[haus['nr']]
            l = sorted(ohne_doppelte(haus, l), key=lambda k: (k[1], k[2]))
            gauben, kamine = [], []
            for art, nr, u, v, b, t, hub, bunt, _ in l:
                if art == 'k':
                    kamine.append([nr, *stelle(haus['dach'][nr][0], u, v, b, t), round(float(np.clip(.8 + hub, 1, 2.4)), 1)])
                    continue
                k = [nr, *stelle(haus['dach'][nr][0], u, v, b, t), 1 if art == 'g' else 2]
                dach = farbtafel[eintrag['f'] if isinstance(eintrag.get('f'), int) else eintrag['f'][nr]][0] if 'f' in eintrag else ''
                if dach == 'ziegel' and bunt < .5:
                    k.append(blech)
                    zahl['Gauben mit Blech auf Ziegeldächern'] += 1
                gauben.append(k)
            for name, werte in (('g', gauben), ('k', kamine), ('n', schmal)):
                if werte:
                    eintrag[name] = werte
            zahl['Gauben'] += len(gauben)
            zahl['Kamine'] += len(kamine)
        if haus['nr'] in karte and haus['gebaeude']:
            l = karte[haus['nr']]
            geschosse = angabe(l, 'building:levels', .6)
            if geschosse and geschosse.replace('.', '', 1).isdigit():
                n = round(float(geschosse))
                if 2 <= n <= 7 and 2.5 <= (traufhoehe(haus) - .35) / (n + .1) <= 5:
                    eintrag['s'] = n
                    zahl['Häuser mit Geschossen aus OpenStreetMap'] += 1
            putz = angabe(l, 'building:colour')
            if putz and len(putz) == 7 and putz[0] == '#' and 45 < lab(linear(rgb(putz[1:])))[0]:
                eintrag['w'] = putz[1:].lower()
                zahl['Häuser mit Putzfarbe aus OpenStreetMap'] += 1
        if eintrag:
            aus[haus['nr']] = eintrag
    zeilen = [f'"{nr}": {json.dumps(e, separators=(",", ":"))}' for nr, e in sorted(aus.items())]
    ZIEL.write_text('{\n"palette": ' + json.dumps(farbtafel, separators=(',', ':')) + ',\n"haeuser": {\n' + ',\n'.join(zeilen) + '\n}}\n', encoding='utf-8', newline='\n')
    print(f'{len(aus)} Gebäude, davon {sum(h["nr"] in je_haus for h in gross)} der {len(gross)} über 45 m² im Spielgebiet mit gemessenem Dach')
    print(*(f'{k}: {v}' for k, v in zahl.items()), sep='\n')
    print('Deckungen', Counter(g['art'] for gr in je_haus.values() for g in gr))
    seiten(alle, farben, aus)
    print(f'{ZIEL.stat().st_size / 1e3:.0f} kB, {time.time() - start:.0f} s')


def stelle(ring, u, v, breite, tiefe):
    """Für die Datei in Metern des Spiels, das von Ost nach West um 0,17 % gestaucht ist, auf einem langen Dach sind das 8 cm. Breite
    und Tiefe abgerundet, damit der Kasten in der Fläche bleibt."""
    n, _ = normale(ring)
    auf = n[:2] / np.hypot(*n[:2])
    lang, hoch = (np.hypot(*np.subtract(spiel(*(ring[0][:2] + r)), spiel(*ring[0][:2]))) for r in (np.array([auf[1], -auf[0]]), auf))
    return round(float(u * lang), 2), round(float(v * hoch), 2), int(breite * lang * 10) / 10, int(tiefe * hoch * 10) / 10


def rgb(hexa):
    return [int(hexa[i:i + 2], 16) for i in (0, 2, 4)]


def seiten(alle, farben, aus):
    """Haben Sonnen- und Schattenseite desselben Dachs am Ende dieselbe Farbe?"""
    gleich = Counter()
    for haus, flaechen in zip(alle, farben):
        f = aus.get(haus['nr'], {}).get('f', -1)
        steil = [q for q in flaechen if q['neigung'] > 25 and q['flaeche'] > 20]
        for i, a in enumerate(steil):
            for b in steil[i + 1:]:
                if a['n'][:2] @ b['n'][:2] < -.9 * np.hypot(*a['n'][:2]) * np.hypot(*b['n'][:2]) and abs(a['winkel'] - b['winkel']) > .15:
                    gleich[isinstance(f, int) or f[a['nr']] == f[b['nr']]] += 1
    print(f'Gegenüberliegende Dachseiten mit derselben Farbe: {gleich[True]} von {sum(gleich.values())} ({gleich[True] / max(1, sum(gleich.values())):.0%})')


def pruefen():
    """Je Haus die Zahl der Gauben und Kamine in der Datei gegen die unabhängige Zählung"""
    daten = json.load(open(ZIEL, encoding='utf-8'))['haeuser']
    soll = defaultdict(lambda: np.zeros((2, 3), int))
    for (haus, _), werte in lies_pruefung().items():
        soll[haus] += np.array(werte)
    for k, name in enumerate(('Gauben', 'Kamine')):
        ist = np.array([len(daten.get(str(haus), {}).get('gk'[k], [])) for haus in soll])
        zahl, von, bis = np.array([w[k] for w in soll.values()]).T
        gut, unsicher = np.abs(ist - zahl) <= 1, (ist >= von - 1) & (ist <= bis + 1)
        print(f'{name}: {zahl.sum()} gezählt, {ist.sum()} in der Datei, höchstens eins daneben bei {gut.mean():.0%} von {len(ist)} Häusern '
              f'(mit der Unsicherheit der Zählung {unsicher.mean():.0%}), nur Häuser mit {name}: {gut[zahl > 0].mean():.0%}')


if __name__ == '__main__':
    argumente = sys.argv[1:]
    if argumente[:1] == ['pruefen']:
        pruefen()
    else:
        schreiben(Path(argumente[0]) if argumente else WURZEL / 'daten')
