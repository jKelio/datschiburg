"""Liest die freien Daten von MakeHuman (CC0): Grundnetz, Zielformen, Skelett, Gewichte und Kleidung.

Alles Textdateien, das Programm MakeHuman oder MPFB braucht es dafür nicht. Längen kommen in Metern heraus, y zeigt nach
oben, z nach vorn, x zur linken Hand der Figur. Woher die Daten stammen, steht in der README."""
import glob
import gzip
import itertools
import json
import os
import numpy as np

HAUT = 13380  # so viele Punkte hat der Körper, danach folgen Augen und unsichtbare Hilfsflächen für Kleidung


def lies_obj(pfad):
    """Punkte, UV-Punkte, Flächen, Flächen in UV-Punkten, Gruppen (Name -> Flächennummern)"""
    v, vt, f, ft, gruppen, g = [], [], [], [], {}, ''
    with open(pfad, encoding='utf-8', errors='replace') as datei:
        for zeile in datei:
            t = zeile.split()
            if not t:
                continue
            if t[0] == 'v':
                v.append([float(a) for a in t[1:4]])
            elif t[0] == 'vt':
                vt.append([float(a) for a in t[1:3]])
            elif t[0] == 'g':
                g = ' '.join(t[1:])
            elif t[0] == 'f':
                e = [a.split('/') for a in t[1:]]
                gruppen.setdefault(g, []).append(len(f))
                f.append([int(a[0]) - 1 for a in e])
                ft.append([int(a[1]) - 1 if len(a) > 1 and a[1] else 0 for a in e])
    return np.array(v), np.array(vt or [(0., 0.)]), f, ft, gruppen


def dreiecke(flaechen):
    return np.array([(q[0], q[i], q[i + 1]) for q in flaechen for i in range(1, len(q) - 1)], int)


class Daten:
    def __init__(s, ordner, pakete):
        """ordner = data aus MPFB, pakete = Ordner mit den ausgepackten Kleidungspaketen"""
        s.ordner = ordner
        s.v, s.uv, s.f, s.fuv, s.gruppen = lies_obj(os.path.join(ordner, '3dobjs', 'base.obj'))
        s.haut = [k for k in s.gruppen['body']]
        rig = json.load(open(os.path.join(ordner, 'rigs', 'standard', 'rig.game_engine.json'), encoding='utf-8'))
        s.rig = rig.get('bones', rig)
        s.gewichte = json.load(open(os.path.join(ordner, 'rigs', 'standard', 'weights.game_engine.json'), encoding='utf-8'))['weights']
        s.stuecke = {os.path.basename(p)[:-6]: p for p in glob.glob(os.path.join(pakete, '**', '*.mhclo'), recursive=True)}
        s._ziele, s._kleider = {}, {}

    # ------------------------------------------------------------ Körperform
    def ziel(s, name):
        if name not in s._ziele:
            pfad = os.path.join(s.ordner, 'targets', name + '.target.gz')
            if not os.path.exists(pfad):
                s._ziele[name] = None
            else:
                z = [t.split() for t in gzip.open(pfad, 'rt', encoding='utf-8') if t.strip() and t[0] != '#']
                s._ziele[name] = np.array([int(t[0]) for t in z], int), np.array([[float(a) for a in t[1:4]] for t in z]).reshape(-1, 3)
        return s._ziele[name]

    def koerper(s, mann, alter, muskel=.5, gewicht=.5, groesse=.5, proportion=.5, busen=.5, fest=.5, herkunft=None, zuege=None):
        """Punkte des Grundnetzes für diese Regler, alle von 0 bis 1 wie in MakeHuman. Der Altersregler steht bei 0,5 für
        25 und bei 1 für 90 Jahre. Jüngere Zielformen fasst dieses Werkzeug nicht an.
        zuege = einzelne Zielformen, etwa {'nose/nose-hump-incr': .4}. Ein * am Anfang des Namens steht für beide Seiten."""
        assert .5 <= alter <= 1., 'nur Erwachsene'
        v = s.v.copy()

        def dazu(name, w, muss=False):
            if abs(w) > 1e-4:
                z = s.ziel(name)
                assert z is not None or not muss, name
                if z is not None:
                    v[z[0]] += w * z[1]

        def stufen(w, namen):
            """Regler auf die beiden benachbarten Stufen verteilen"""
            x = w * (len(namen) - 1)
            k = min(int(x), len(namen) - 2)
            return [(namen[k], 1 - x + k), (namen[k + 1], x - k)]
        G, A = stufen(mann, ['female', 'male']), stufen((alter - .5) * 2, ['young', 'old'])
        for (r, wr), (g, wg), (a, wa) in itertools.product((herkunft or {'caucasian': 1.}).items(), G, A):
            dazu('macrodetails/%s-%s-%s' % (r, g, a), wr * wg * wa)
        for (g, wg), (a, wa), (m, wm), (w, ww) in itertools.product(G, A, stufen(muskel, ['minmuscle', 'averagemuscle', 'maxmuscle']), stufen(gewicht, ['minweight', 'averageweight', 'maxweight'])):
            x, n = wg * wa * wm * ww, '%s-%s-%s-%s' % (g, a, m, w)
            dazu('macrodetails/universal-' + n, x)
            for h, wh in stufen(groesse, ['minheight', '', 'maxheight']):
                dazu('macrodetails/height/%s-%s' % (n, h), x * wh)
            for p, wp in stufen(proportion, ['uncommonproportions', '', 'idealproportions']):
                dazu('macrodetails/proportions/%s-%s' % (n, p), x * wp)
            if g == 'female':
                for (c, wc), (f, wf) in itertools.product(stufen(busen, ['mincup', 'averagecup', 'maxcup']), stufen(fest, ['minfirmness', 'averagefirmness', 'maxfirmness'])):
                    dazu('breast/%s-%s-%s' % (n, c, f), x * wc * wf)
        for n, w in (zuege or {}).items():
            for name in ([n.replace('*', 'l-'), n.replace('*', 'r-')] if '*' in n else [n]):
                dazu(name, w, True)
        return v * .1

    # ------------------------------------------------------------ Skelett
    def gelenke(s, v):
        """Knochen -> (Anfang, Ende)"""
        def lage(q):
            if q['strategy'] == 'CUBE':
                return v[sorted({e for k in s.gruppen[q['cube_name']] for e in s.f[k]})].mean(0)
            return v[q['vertex_indices']].mean(0) if q['strategy'] == 'MEAN' else v[q['vertex_index']]
        return {n: (lage(b['head']), lage(b['tail'])) for n, b in s.rig.items()}

    def gewichtstafel(s, namen):
        """Gewichte aller Punkte, eine Spalte je Knochen aus namen"""
        w = np.zeros((len(s.v), len(namen)))
        klein = {n.lower(): i for i, n in enumerate(namen)}
        for n, liste in s.gewichte.items():
            if liste:
                q = np.array(liste)
                w[q[:, 0].astype(int), klein[n.lower()]] += q[:, 1]
        return w / np.maximum(w.sum(1, keepdims=True), 1e-9)

    # ------------------------------------------------------------ Kleidung
    def bezug(s, unten=1.0, oben=1.45, breit=.25):
        """Je Achse zwei Punkte der Haut, deren Abstand die Größe dieses Körperteils angibt, gemessen am mittleren Körper"""
        v = s.koerper(.5, .5)[:HAUT]
        v[:, 1] -= v[:, 1].min()
        i = np.where((v[:, 1] > unten) & (v[:, 1] < oben) & (abs(v[:, 0]) < breit))[0]
        return [(int(i[v[i, a].argmin()]), int(i[v[i, a].argmax()])) for a in range(3)]

    def kleid(s, name):
        """Kleidungsstück: Netz, dazu für jeden Punkt drei Punkte des Körpers mit Gewichten und ein Abstand"""
        if name not in s._kleider:
            pfad = s.stuecke[name]
            k, teil, ref, gew, ab = dict(name=name, skala=[None] * 3), '', [], [], []
            for zeile in open(pfad, encoding='utf-8', errors='replace'):
                w = zeile.split()
                if not w or w[0][0] == '#':
                    continue
                if w[0] in ('verts', 'weights', 'delete_verts'):
                    teil = w[0]
                elif w[0][1:] == '_scale':
                    k['skala']['xyz'.index(w[0][0])] = int(w[1]), int(w[2]), float(w[3]) * .1
                elif w[0] == 'obj_file':
                    k['v'], k['uv'], k['f'], k['fuv'], _ = lies_obj(os.path.join(os.path.dirname(pfad), w[1]))
                elif teil == 'verts' and w[0].isdigit():
                    ganz = len(w) == 1
                    ref.append([int(w[0])] * 3 if ganz else [int(a) for a in w[:3]])
                    gew.append([1., 0., 0.] if ganz else [float(a) for a in w[3:6]])
                    ab.append([0.] * 3 if len(w) < 9 else [float(a) * .1 for a in w[6:9]])
            k['ref'], k['gew'], k['ab'] = np.array(ref), np.array(gew), np.array(ab)
            s._kleider[name] = k
        return s._kleider[name]

    def anpassen(s, k, v):
        """Lage der Punkte eines Kleidungsstücks auf dem Körper v"""
        skala = [abs(v[a[0], i] - v[a[1], i]) / a[2] if a else 1. for i, a in enumerate(k['skala'])]
        return np.einsum('ijk,ij->ik', v[k['ref']], k['gew']) + k['ab'] * skala
