"""Gauben und Kamine auf den amtlichen Dachflächen finden, mit einem kleinen Faltungsnetz in reinem numpy.
Das Oberflächenmodell allein reicht nicht: Es ist so stark geglättet, dass kleine Gauben fehlen. Im Luftbild sieht man sie, aber
eine feste Regel verwechselt sie mit Dachfenstern, Schatten und Bäumen. Darum lernt das Netz an von Hand ausgezählten Dächern.

    python gaubennetz.py pruefen ORDNER   gefundene Gauben und Kamine gegen die unabhängige Zählung
    python gaubennetz.py lernen ORDNER    Gewichte neu berechnen, mit zwei Prozessen etwa eine halbe Stunde

ORDNER ist der mit den Kacheln, siehe dachdaten.py. Dort steht auch, wie die Funde ins Spiel kommen.
Gelernt wird an daten/gauben_zaehlung.txt (283 Häuser), geprüft an daten/gauben_pruefung.txt (45 andere Häuser). Diese Zählung
entstand allein aus dem Luftbild, ohne die Funde des Netzes zu kennen. Zum Lernen darf sie deshalb nicht dienen."""
import os
os.environ.setdefault('OPENBLAS_NUM_THREADS', '2')
import re
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import shapely
from luftbild import Mosaik, normale

HIER = Path(__file__).parent / 'daten'
GEWICHTE = HIER / 'gauben_gewichte.npz'
R = .2  # Raster in Metern
# Sonne beim Bildflug vom 23.05.2026, gemessen an den Schlagschatten: Azimut 221,5 Grad, Höhe 58,8 Grad
_az, _el = np.radians(221.5), np.radians(58.8)
SONNE = np.array([np.sin(_az) * np.cos(_el), np.cos(_az) * np.cos(_el), np.sin(_el)])
# Je Schicht: Kanäle hinein, hinaus, Abstand der 3 x 3 Punkte (0 = nur der Punkt selbst). Ein Punkt sieht damit 2,8 m weit
SCHICHTEN = [(11, 16, 1), (16, 16, 1), (16, 20, 2), (20, 20, 3), (20, 24, 5), (24, 24, 2), (24, 4, 0)]
KLASSEN = {'g': 1, 's': 2, 'k': 3}  # Gaube mit Giebel, Gaube mit Schleppdach oder flachem Dach, Kamin; 0 = nichts davon
ERSTE = 619  # so viele Dachflächen gehören zu den ersten 200 Häusern der Zählung
RAND = .35  # um so viel ist die gelernte Fläche kleiner als die Gaube, damit Nachbarn getrennt bleiben
SCHWELLE = {'g': .6, 'k': .5}


# ------------------------------------------------------------------------------------------------ Dachfläche als Bild

def lage(ringe):
    """Eine Dachfläche als schiefe Ebene: unterste Ecke o, Richtung entlang der Traufe (quer) und bergauf (auf), Steigung und Ausdehnung.
    None, wenn sie zu flach, zu steil oder zu klein ist."""
    a = ringe[0]
    n, inhalt = normale(a)
    hang = np.hypot(n[0], n[1])
    if hang < .3 or n[2] < .35 or inhalt < 8:  # 17,5 bis 69,5 Grad
        return None
    auf = -n[:2] / hang
    quer = np.array([auf[1], -auf[0]])
    o = a[a[:, 2].argmin()]
    p = a[:, :2] - o[:2]
    u, v = p @ quer, p @ auf
    return dict(o=o, quer=quer, auf=auf, steigung=hang / n[2], u=(u.min(), u.max()), v=(v.min(), v.max()),
                vieleck=shapely.make_valid(shapely.Polygon(a[:, :2], [r[:, :2] for r in ringe[1:]])))


def _punkte(f, us, vs):
    uu, vv = np.meshgrid(us, vs)
    return f['o'][0] + uu * f['quer'][0] + vv * f['auf'][0], f['o'][1] + uu * f['quer'][1] + vv * f['auf'][1]


def hoehe(f, e, n):
    """Höhe der amtlichen Fläche an einer Stelle"""
    return f['o'][2] + ((e - f['o'][0]) * f['auf'][0] + (n - f['o'][1]) * f['auf'][1]) * f['steigung']


def streifen(ringe, dom, dop):
    """Eine Dachfläche in ihrem eigenen Raster: Spalten entlang der Traufe (u), Zeilen waagrecht bergauf (v). farbe aus dem
    Luftbild, r = Abstand des Oberflächenmodells von der amtlichen Fläche. None, wenn sie für die Suche nicht taugt."""
    f = lage(ringe)
    if f is None:
        return None
    us, vs = np.arange(f['u'][0] + R / 2, f['u'][1], R), np.arange(f['v'][0] + R / 2, f['v'][1], R)
    if np.ptp(f['u']) < 3.5 or np.ptp(f['v']) < 2.4 or len(us) * len(vs) > 200000:
        return None
    e, n = _punkte(f, us, vs)
    maske = shapely.contains_xy(f['vieleck'], e, n)
    r = (dom.probe(e, n) - hoehe(f, e, n)).astype(np.float32)
    if maske.sum() * R * R < 9 or not np.isfinite(r[maske]).all():
        return None
    return dict(f, us=us, vs=vs, maske=maske, r=r, farbe=np.clip(dop.probe(e, n) + .5, 0, 255).astype(np.uint8))


def fenster(a, b, kante, dom, dop, weit=5.):
    """Wie streifen(), aber 5 m beiderseits der Brandmauer zwischen den Flächen a und b, im Raster von a. Kamine stehen gern genau auf
    dieser Grenze, und jede Fläche für sich zeigt nur einen halben. Farbe und Höhe zählen auf jeder Seite gegen das eigene Dach."""
    ecken = [(b['o'][:2] + b['quer'] * u + b['auf'] * v - a['o'][:2]) @ a['auf'] for u in b['u'] for v in b['v']]
    us, vs = np.arange(kante - weit + R / 2, kante + weit, R), np.arange(min(a['v'][0], *ecken) + R / 2, max(a['v'][1], *ecken), R)
    e, n = _punkte(a, us, vs)
    links = shapely.contains_xy(a['vieleck'].buffer(.12), e, n)
    rechts = shapely.contains_xy(b['vieleck'].buffer(.12), e, n) & ~links
    if min(links.sum(), rechts.sum()) < 50:
        return None
    r = (dom.probe(e, n) - np.where(rechts, hoehe(b, e, n), hoehe(a, e, n))).astype(np.float32)
    if not np.isfinite(r[links | rechts]).all():
        return None
    farbe = dop.probe(e, n)
    mitte = [np.median(farbe[m], 0) + 8 for m in (links, rechts)]
    farbe[rechts] = (farbe[rechts] + 8) * mitte[0] / mitte[1] - 8
    return dict(a, us=us, vs=vs, maske=links | rechts, r=r, farbe=np.clip(farbe + .5, 0, 255).astype(np.uint8))


def eingabe(f):
    """Die elf Kanäle: Helligkeit und Farbe gegen die Mitte der Fläche, Erhebung, Umriss, Richtung zur Sonne, Neigung,
    Abstand von Traufe und First, Helligkeit der ganzen Fläche"""
    m = f['maske']
    c = np.log(f['farbe'].astype(np.float32) + 8)
    mitte = np.median(c[m], 0)
    d = c - mitte
    hoch = np.clip(f['r'] - np.percentile(f['r'][m], 30), -1.5, 3)
    v = np.repeat((f['vs'] - f['vs'][0])[:, None], m.shape[1], 1)
    fest = [SONNE[:2] @ f['quer'] * 2, SONNE[:2] @ f['auf'] * 2, f['steigung'] - 1]
    x = np.stack([np.clip(d @ np.array([.3, .59, .11], np.float32), -1.5, 1.5) * 2, np.clip(d[..., 0] - d[..., 1], -.5, .5) * 6,
                  np.clip(d[..., 2] - d[..., 1], -.5, .5) * 6, hoch * 1.5, m, *(np.full(m.shape, w) for w in fest),
                  np.minimum(v, 6) / 3 - 1, np.minimum(v[-1:] - v, 6) / 3 - 1, np.full(m.shape, mitte.mean() - 4.4)]).astype(np.float32)
    x[:4] = np.nan_to_num(x[:4])
    return x


def spiegeln(x):
    x = x[:, :, ::-1].copy()
    x[5] *= -1  # die Sonne wechselt die Seite
    return x


# ------------------------------------------------------------------------------------------------ Netz

def _nachbarn(x, d):
    """Zu jedem Punkt die neun Werte im Abstand d, je Kanal"""
    if not d:
        return x.reshape(len(x), -1)
    _, h, b = x.shape
    p = np.pad(x, ((0, 0), (d, d), (d, d)))
    return np.concatenate([p[:, i:i + h, j:j + b] for i in (0, d, 2 * d) for j in (0, d, 2 * d)]).reshape(9 * len(x), -1)


def _nachbarn_rueck(g, form, d):
    if not d:
        return g.reshape(form)
    c, h, b = form
    g = g.reshape(9, c, h, b)
    p = np.zeros((c, h + 2 * d, b + 2 * d), np.float32)
    for k, (i, j) in enumerate((i, j) for i in (0, d, 2 * d) for j in (0, d, 2 * d)):
        p[:, i:i + h, j:j + b] += g[k]
    return p[:, d:-d, d:-d]


def vorwaerts(netz, x, merken=None):
    for k, ((w, b), (_, hinaus, d)) in enumerate(zip(netz, SCHICHTEN)):
        s = _nachbarn(x, d)
        y = (w @ s + b).reshape(hinaus, *x.shape[1:])
        if merken is not None:
            merken.append((s, x.shape, y > 0))
        x = np.maximum(y, 0) if k < len(SCHICHTEN) - 1 else y
    e = np.exp(x - x.max(0))
    return e / e.sum(0)


def rueckwaerts(netz, gemerkt, g):
    aus = []
    for k in range(len(SCHICHTEN) - 1, -1, -1):
        s, form, an = gemerkt[k]
        if k < len(SCHICHTEN) - 1:
            g = g * an
        q = g.reshape(len(g), -1)
        aus.append([q @ s.T, q.sum(1, keepdims=True)])
        if k:
            g = _nachbarn_rueck(netz[k][0].T @ q, form, SCHICHTEN[k][2])
    return aus[::-1]


def lade_netze():
    """Vier Netze, ihr Mittel irrt seltener als jedes allein. Die beiden, die nur die ersten Häuser kennen, übersehen eher eine Gaube,
    die beiden anderen sehen eher eine zu viel."""
    z = np.load(GEWICHTE)
    return [[[z[f'w{n}{k}'], z[f'b{n}{k}']] for k in range(len(SCHICHTEN))] for n in range(4)]


def karten(netze, f):
    """Wahrscheinlichkeit je Klasse und Punkt, gemittelt über die Netze und das Spiegelbild"""
    x = eingabe(f)
    y = spiegeln(x)
    return sum(vorwaerts(n, x) + vorwaerts(n, y)[:, :, ::-1] for n in netze) / 2 / len(netze) * f['maske']


# ------------------------------------------------------------------------------------------------ Kästen

def flecken(m):
    """Zusammenhängende Stellen, als Liste von Masken"""
    nr = np.zeros(m.shape, np.int32)
    aus = 0
    for start in zip(*np.nonzero(m)):
        if nr[start]:
            continue
        aus += 1
        nr[start] = aus
        offen = [start]
        while offen:
            y, x = offen.pop()
            for i, j in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= i < m.shape[0] and 0 <= j < m.shape[1] and m[i, j] and not nr[i, j]:
                    nr[i, j] = aus
                    offen.append((i, j))
    return [nr == k for k in range(1, aus + 1)]


def _teilen(karte, schwelle, klein):
    """Verwachsene Nachbarn trennen sich bei einer höheren Schwelle: geteilt wird, sobald zwei Teile groß genug bleiben"""
    offen = [(g, schwelle) for g in flecken(karte > schwelle) if g.sum() >= klein]
    fertig = []
    while offen:
        g, unten = offen.pop()
        for t in np.arange(unten + .04, .985, .04):
            kerne = [k for k in flecken(g & (karte > t)) if k.sum() >= max(klein, .12 * g.sum())]
            if len(kerne) < 2:
                continue
            y, x = np.nonzero(g)  # der Rest geht an den nächsten Kern
            naechster = np.argmin([np.min([(y - i) ** 2 + (x - j) ** 2 for i, j in zip(*np.nonzero(k))], 0) for k in kerne], 0)
            for k in range(len(kerne)):
                h = np.zeros_like(g)
                h[y[naechster == k], x[naechster == k]] = True
                offen.append((h, t))
            break
        else:
            fertig.append(g)
    return fertig


def kaesten(p, f):
    """[(Art, links, unten, Breite, Tiefe, Sicherheit)] in Metern ab der linken unteren Ecke des Streifens"""
    aus = []
    for karte, kamin in ((p[1] + p[2], False), (p[3], True)):
        rand = .05 if kamin else RAND
        for g in _teilen(karte, SCHWELLE['k' if kamin else 'g'], 4 if kamin else 6):
            art = 'k' if kamin else 'g' if p[1][g].sum() > p[2][g].sum() else 's'
            sicher = np.sort(karte[g])[-max(3, g.sum() // 3):].mean()
            spalten, zeilen = g.sum(0), g.sum(1)  # Ausläufer nicht mitmessen
            xs = np.nonzero(spalten >= max(1, spalten.max() * .25))[0]
            ys = np.nonzero(zeilen >= max(1, zeilen.max() * .25))[0]
            aus.append((art, xs[0] * R - rand, ys[0] * R - rand, (xs[-1] - xs[0] + 1) * R + 2 * rand, (ys[-1] - ys[0] + 1) * R + 2 * rand, float(sicher)))
    return aus


# ------------------------------------------------------------------------------------------------ Lernen und prüfen

def lies_zaehlung():
    """{(Haus, Fläche): [(Art, links, unten, Breite, Tiefe)]}, x = nicht werten"""
    aus = {}
    for zeile in open(HIER / 'gauben_zaehlung.txt', encoding='utf-8'):
        teile = zeile.split('#')[0].split()
        if teile:
            aus[tuple(map(int, teile[0].split('/')))] = [(t[0], *map(float, t[1:].split(','))) for t in teile[1:]]
    return aus


def lies_pruefung():
    """{(Haus, Fläche): ((Gauben, mindestens, höchstens), (Kamine, mindestens, höchstens))}"""
    aus = {}
    for zeile in open(HIER / 'gauben_pruefung.txt', encoding='utf-8'):
        teile = zeile.split('#')[0].split()
        if teile:
            werte = [re.match(r'(\d+)(?:\((\d+)-(\d+)\))?', t) for t in teile[1:3]]
            aus[tuple(map(int, teile[0].split('/')))] = tuple((int(w[1]), int(w[2] or w[1]), int(w[3] or w[1])) for w in werte)
    return aus


def ziel(f, gezaehlt):
    """Gesuchte Klasse und Gewicht je Punkt"""
    klasse, gewicht = np.zeros(f['maske'].shape, np.int8), f['maske'].astype(np.float32)
    u, v = f['us'] - f['us'][0] + .1, f['vs'] - f['vs'][0] + .1

    def feld(k, r):
        return np.ix_((v > k[2] - r) & (v < k[2] + k[4] + r), (u > k[1] - r) & (u < k[1] + k[3] + r))

    for k in gezaehlt:
        gewicht[feld(k, .4 if k[0] == 'x' else .3)] = 0
    gauben = [k for k in gezaehlt if k[0] in 'gs']
    for i, a in enumerate(gauben):  # die Fuge zwischen Nachbarn, neben- und übereinander, ist ausdrücklich keine Gaube
        for b in gauben[i + 1:]:
            for quer, hoch, ort in ((1, 2, u), (2, 1, v)):
                erste, zweite = (a, b) if a[quer] < b[quer] else (b, a)
                von, bis = max(a[hoch], b[hoch]), min(a[hoch] + a[hoch + 2], b[hoch] + b[hoch + 2])
                if bis - von >= .5 and abs(zweite[quer] - erste[quer] - erste[quer + 2]) < 1:
                    fuge = np.abs(ort - (erste[quer] + erste[quer + 2] + zweite[quer]) / 2) < .21
                    laengs = (v > von) & (v < bis) if quer == 1 else (u > von) & (u < bis)
                    gewicht[np.ix_(laengs, fuge) if quer == 1 else np.ix_(fuge, laengs)] = 6
    for k in gezaehlt:
        if k[0] != 'x':
            q = feld(k, -.05 if k[0] == 'k' else -RAND)
            klasse[q] = KLASSEN[k[0]]
            gewicht[q] = 8 if k[0] == 'k' else 3
    return klasse, gewicht * f['maske']


def lerne(beispiele, start, runden=110):
    wuerfel = np.random.default_rng(start)
    netz = [[(wuerfel.normal(size=(o, i * (9 if d else 1))) * np.sqrt(2 / (i * (9 if d else 1)))).astype(np.float32),
             np.zeros((o, 1), np.float32)] for i, o, d in SCHICHTEN]
    schwung, streuung = ([[np.zeros_like(p) for p in schicht] for schicht in netz] for _ in range(2))  # Adam
    wuerfel, schritt, stapel = np.random.default_rng(start + 4), 0, 6
    for runde in range(runden):
        reihenfolge, verlust = wuerfel.permutation(len(beispiele)), 0
        for a in range(0, len(beispiele), stapel):
            summe, teiler = None, 0
            for i in reihenfolge[a:a + stapel]:
                x, klasse, gewicht = beispiele[i]
                if wuerfel.random() < .5:
                    x, klasse, gewicht = spiegeln(x), klasse[:, ::-1], gewicht[:, ::-1]
                x = x.copy()  # etwas andere Belichtung und Höhe, damit es nicht auswendig lernt
                x[0] *= wuerfel.uniform(.85, 1.15)
                x[3] = x[3] * wuerfel.uniform(.8, 1.2) + wuerfel.normal() * .15
                x[1:3] *= wuerfel.uniform(.7, 1.2)
                gemerkt = []
                p = vorwaerts(netz, x, gemerkt)
                soll = np.eye(4, dtype=np.float32)[klasse].transpose(2, 0, 1)
                richtig = (p * soll).sum(0)
                w = gewicht * (1.1 - richtig)  # was schon sitzt, zählt weniger
                verlust -= float((np.log(richtig + 1e-7) * w).sum())
                g = rueckwaerts(netz, gemerkt, (p - soll) * w)
                teiler += float(w.sum())
                summe = g if summe is None else [[c + d for c, d in zip(s, t)] for s, t in zip(summe, g)]
            schritt += 1
            anteil = min(1, schritt / (runden * len(beispiele) // stapel))
            weite = 3e-3 * min(1, schritt / 40) * (.5 + .5 * np.cos(np.pi * anteil)) + 2e-5
            for k in range(len(netz)):
                for j in range(2):
                    d = summe[k][j] / max(teiler, 50)
                    schwung[k][j] = .9 * schwung[k][j] + .1 * d
                    streuung[k][j] = .999 * streuung[k][j] + .001 * d * d
                    d = schwung[k][j] / (1 - .9 ** schritt) / (np.sqrt(streuung[k][j] / (1 - .999 ** schritt)) + 1e-8)
                    netz[k][j] -= weite * (d + (0 if j else 1e-4 * netz[k][j]))
        if runde % 10 == 9:
            print(f'Netz {start}, Runde {runde + 1}: Verlust {verlust / len(beispiele):.1f}', flush=True)
    return netz


def pruefen(netze, flaechen):
    """Je Haus die Zahl der Funde gegen die unabhängige Zählung. flaechen = {(Haus, Fläche): Streifen}"""
    soll = lies_pruefung()
    je = {}
    for (haus, nr), w in soll.items():
        z = je.setdefault(haus, np.zeros((2, 4), int))
        z[:, :3] += w
        gefunden = [k[0] == 'k' for k in kaesten(karten(netze, flaechen[haus, nr]), flaechen[haus, nr])]
        z[:, 3] += gefunden.count(False), gefunden.count(True)
    alle = np.array(list(je.values()))
    for k, name in enumerate(('Gauben', 'Kamine')):
        gezaehlt, von, bis, gefunden = alle[:, k].T
        genau, unsicher = np.abs(gefunden - gezaehlt) <= 1, (gefunden >= von - 1) & (gefunden <= bis + 1)
        print(f'{name}: {gezaehlt.sum()} gezählt, {gefunden.sum()} gefunden, höchstens eins daneben bei {genau.mean():.0%} von {len(alle)} Häusern '
              f'(mit der Unsicherheit der Zählung {unsicher.mean():.0%}), nur Häuser mit {name}: {genau[gezaehlt > 0].mean():.0%}')


if __name__ == '__main__':
    from luftbild import entpacken, haeuser
    was, ordner = sys.argv[1], Path(sys.argv[2])
    entpacken(ordner)
    dom, dop = Mosaik(ordner, 'dom'), Mosaik(ordner, 'dop')
    gebaeude = {h['nr']: h for h in haeuser(Path(__file__).parent.parent / 'daten' / 'lod2')}
    if was == 'lernen':
        beispiele = []
        for (haus, nr), gezaehlt in lies_zaehlung().items():
            f = streifen(gebaeude[haus]['dach'][nr], dom, dop)
            beispiele.append((eingabe(f), *ziel(f, gezaehlt)))
        print(len(beispiele), 'Dachflächen')
        with Pool(2) as p:
            netze = p.starmap(lerne, [(teil, start) for teil in (beispiele[:ERSTE], beispiele) for start in (1, 2)], 1)
        np.savez_compressed(GEWICHTE, **{f'{"wb"[j]}{n}{k}': schicht[j] for n, netz in enumerate(netze) for k, schicht in enumerate(netz) for j in range(2)})
    pruefen(lade_netze(), {(haus, nr): streifen(gebaeude[haus]['dach'][nr], dom, dop) for haus, nr in lies_pruefung()})
