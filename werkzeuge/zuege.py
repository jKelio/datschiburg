"""Züge: python zuege.py ../assets/fahrzeuge   schreibt zuege.glb, danach --import. Alle Formen und Farben sind frei erfunden.

Je Wagen ein Knoten mit dem Material Zug. x = rechts, y = vorn (in Godot -Z), z = oben ab Schienenoberkante, Nullpunkt in der
Wagenmitte. Was eine Fläche ist, liest zug.gdshader aus UV, UV2 und CUSTOM0 (mehr):
  UV.x = 0  gestrichenes Blech: Aufbauten, Fahrwerk, Güterwagen
  UV.x = 1  Türflügel: UV2 = Meter, um die er sich beim Öffnen längs verschiebt, und Seite (1 rechts, -1 links). UV.y = 1 seine Scheibe
  UV.x = 2  Rad: UV2 = Lage der Achse längs, Radius
  UV.x = 3  Seitenfenster in der Farbe der Sitze, mehr = Mitte längs und hoch, halbe Länge und halbe Höhe. Ebenso die Scheiben der Türen.
            UV.y = 0 Sitze in Reihen, 1 keine, 2 je Fenster eine Gruppe, in der man sich anschaut
  UV.x = 4  Lampe, mehr = Ort in der Lampe und ihre halben Maße
  UV.x = 5  Kopf, mehr = Frontscheibe: Unterkante, Oberkante, halbe Breite unten und oben. UV2 = Lage der Rückwand des Führerstands
  UV.x = 6  Gummiwulst zwischen den Wagen
  UV.x = 7  Wagenkasten
Weiß (LACK) nimmt im Spiel die Farbe des Wagens an, LICHT und ROT leuchten vorn und hinten. Längen, Drehzapfen und Türen stehen
auch in scripts/train.gd, der Selbsttest vergleicht beide."""
import json
import math
import sys

import numpy as np

from blech import drehteil, kurve
from geo import Netz, schreibe_glb

LACK, LICHT, ROT = '#FFFFFF', '#F6F8F4', '#D42A20'
GLAS, BAND, RAHMEN, GUMMI, DUNKEL, STAHL, RADSTAHL = '#22303D', '#262C33', '#15181C', '#1C1E22', '#33383D', '#54585B', '#8F9498'
INNEN, INNENLICHT, BODEN = '#C9C4B8', '#F3E9CF', '#5B5D61'
R = .46            # Radius aller Räder
TUER = .86, 2.88   # Unterkante und Oberkante der Türen
SPALT = .55        # so tief ist der Vorraum hinter der Tür

# Querschnitte, rechte Hälfte von unten nach oben: (x, z)
EINSTOCK = [(1.30, .34), (1.38, .60), (1.43, TUER[0]), (1.43, 1.60), (1.43, 2.70), (1.43, TUER[1]), (1.40, 3.08), (1.31, 3.36), (1.12, 3.62), (.82, 3.80), (.42, 3.90), (0, 3.93)]
SCHNELL = [(1.22, .30), (1.36, .58), (1.44, TUER[0]), (1.45, 1.72), (1.42, 2.62), (1.39, TUER[1]), (1.34, 3.06), (1.22, 3.32), (1.02, 3.55), (.74, 3.71), (.38, 3.80), (0, 3.83)]
DOPPEL = [(1.32, .30), (1.40, .55), (1.42, TUER[0]), (1.42, 1.02), (1.42, 1.74), (1.42, 2.44), (1.42, TUER[1]), (1.42, 3.62), (1.38, 3.86), (1.22, 4.14), (.94, 4.38), (.50, 4.52), (0, 4.56)]


class Wagen(Netz):
    # -------------------------------- Bausteine
    def platte(w, x, y0, y1, z0, z1, farbe, x1=None, uv=None, uv2=(0., 0.), mehr=None):
        """Rechteck auf der rechten Seite, das Gegenstück links kommt dazu. x1 = Abstand oben, falls die Wand sich neigt"""
        x1 = x if x1 is None else x1
        for s in (1, -1):
            P = [(s * x, y0, z0), (s * x, y1, z0), (s * x1, y1, z1), (s * x1, y0, z1)]
            w.flaeche(P[::s], farbe, uv and [uv] * 4, (uv2[0], uv2[1] * s), mehr=mehr)

    def kiste(w, x0, x1, y0, y1, z0, z1, farbe, unten=True, art=0., fase=0.):
        """Quader, mit fase sind die oberen Kanten gebrochen"""
        uv = [(art, 0.)] * 4
        ring = lambda e, z: [(x0 + e, y0 + e, z), (x1 - e, y0 + e, z), (x1 - e, y1 - e, z), (x0 + e, y1 - e, z)]
        lagen = [ring(0, z0), ring(0, z1 - fase), *([ring(fase, z1)] if fase else [])]
        for A, B in zip(lagen, lagen[1:]):
            for k in range(4):
                w.flaeche([A[k], A[(k + 1) % 4], B[(k + 1) % 4], B[k]], farbe, uv)
        w.flaeche(lagen[-1], farbe, uv)
        if unten:
            w.flaeche(lagen[0][::-1], farbe, uv)

    def stab(w, a, b, r, farbe):
        a, b = np.array(a, float), np.array(b, float)
        l = (b - a) / np.linalg.norm(b - a)
        u = np.cross(l, (0, 0, 1) if abs(l[2]) < .9 else (1, 0, 0))
        u = u / np.linalg.norm(u) * r
        v = np.cross(l, u)
        E = [u + v, v - u, -u - v, u - v]
        for p, q in zip(E, E[1:] + E[:1]):
            w.flaeche([a + p, a + q, b + q, b + p], farbe)
        w.flaeche([b + e for e in E], farbe)
        w.flaeche([a + e for e in E[::-1]], farbe)

    def haut(w, P, farbe, uv=None, uv2=(0., 0.), mehr=None):
        """Gewölbte Fläche aus Punkten P[i][j] mit weichen Normalen. farbe = Funktion (i, j) der Felder, None lässt ein Loch,
        mehr = Funktion (i, j) der Punkte oder für alle gleich.
        Gerade, wo sich zwei Felder um mehr als 40 Grad knicken, bleibt die Kante scharf."""
        P = np.asarray(P, float)
        d = np.cross(P[1:, 1:] - P[:-1, :-1], P[:-1, 1:] - P[1:, :-1])  # Normale je Feld
        n = d / np.maximum(np.linalg.norm(d, axis=2, keepdims=True), 1e-9)
        for i in range(P.shape[0] - 1):
            for j in range(P.shape[1] - 1):
                f = farbe(i, j)
                if f is None:
                    continue
                b = len(w.v)
                rgb = tuple(int(f.lstrip('#')[k:k + 2], 16) / 255 for k in (0, 2, 4))
                ecken = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                for a, c in ecken:
                    q = np.zeros(3)
                    for u in (a - 1, a):
                        for v in (c - 1, c):
                            if 0 <= u < n.shape[0] and 0 <= v < n.shape[1] and n[u, v] @ n[i, j] > .76:
                                q += d[u, v]
                    q /= max(np.linalg.norm(q), 1e-9)
                    p = P[a, c]
                    w.v.append((p[0], p[2], -p[1]))
                    w.n.append((q[0], q[2], -q[1]))
                    w.u.append(uv or (0., 0.))
                    w.w.append(uv2)
                    w.c.append((*rgb, 1.))
                    if mehr:
                        w.x[len(w.v) - 1] = mehr(a, c) if callable(mehr) else mehr
                w.i += [b, b + 1, b + 2, b, b + 2, b + 3]

    # -------------------------------- Fahrwerk
    def rad(w, x, y, dick=.13, seg=22):
        """Radscheibe mit Spurkranz innen und erhabener Nabe außen"""
        s = 1 if x > 0 else -1
        for k in range(seg):
            t = [2 * math.pi * q / seg for q in (k, k + 1)]
            p = lambda q, r, d: (x + s * d, y + r * math.cos(t[q]), R + r * math.sin(t[q]))
            art = [(2., 0.)] * 4, (y, R)
            for r0, d0, r1, d1, f in ((R, 0, R, dick, RADSTAHL), (R, dick, R * .80, dick, RADSTAHL), (R * .80, dick, R * .72, dick * .55, STAHL), (R * .72, dick * .55, .15, dick * .6, '#55534F' if k % 11 else '#77736B'),
                                      (.15, dick * .6, .12, dick * 1.3, STAHL), (.12, dick * 1.3, 0, dick * 1.3, STAHL), (R + .028, -.028, R + .028, 0, RADSTAHL), (R + .028, 0, R, 0, RADSTAHL), (0, -.028, R + .028, -.028, STAHL)):
                P = [p(0, r0, d0), p(1, r0, d0), p(1, r1, d1), p(0, r1, d1)]
                P = [P[0], P[2], P[3]] if r0 == 0 else P[:3] if r1 == 0 else P
                w.flaeche(P if s > 0 else P[::-1], f, art[0][:len(P)], art[1])

    def drehgestell(w, y, abstand=2.5, farbe=DUNKEL, achsen=2):
        for k in range(achsen):
            a = y + abstand * (k / (achsen - 1) - .5) if achsen > 1 else y
            for s in (1, -1):
                w.rad(s * .69, a)
                w.kiste(*sorted((s * .98, s * 1.16)), a - .20, a + .20, .28, .62, STAHL)
            w.stab((-.69, a, R), (.69, a, R), .08, STAHL)
        h = abstand / 2 + .45 if achsen > 1 else .7
        for s in (1, -1):
            x0, x1 = sorted((s * .92, s * 1.10))
            w.kiste(x0, x1, y - h, y + h, .62, .80, farbe)
            w.kiste(x0, x1, y - .42, y + .42, .30, .62, farbe)
            for a in (-.24, .24):
                w.stab((s * 1.13, y + a, .36), (s * 1.13, y + a, .84), .07, '#4B5056')
        w.kiste(-.92, .92, y - .3, y + .3, .55, .82, farbe)

    def puffer(w, y, s):
        """Puffer und Kupplung am Ende y, s = 1 vorn"""
        k = Netz()
        for x in (-.87, .87):  # Hülse, Stößel und gewölbter Teller
            drehteil(k, (x, 0, 1.05), 'y', [(-.05, .15), (.02, .15), (.02, .115), (.24, .115), (.24, .075), (.42, .075)], DUNKEL, 16)
            drehteil(k, (x, 0, 1.05), 'y', [(.415, .08), (.42, .215), (.445, .225), (.462, .20), (.48, .001)], STAHL, 24)
        k.v = [(s * a, b, s * c - y) for a, b, c in k.v]
        k.n = [(s * a, b, s * c) for a, b, c in k.n]
        w.plus(k)
        w.stab((0, y, 1.0), (0, y + s * .40, .95), .06, STAHL)

    def balg(w, y, s, halb=.62, hoch=3.0, tief=.42):
        w.kiste(-halb, halb, *sorted((y - s * .02, y + s * tief)), .95, hoch, GUMMI, art=6., fase=.08)

    # -------------------------------- Wagenkasten
    def kasten(w, profil, y0, y1, farben, tueren=(), stirn=(True, True), zeilen=None):
        """Gerader Wagenkasten. farben = Farbe je Streifen des Querschnitts von unten nach oben, tueren = Mitten der Türen,
        zeilen = {Streifen: [(y0, y1, Farbe), …]} für Flächen, die nur über einen Teil der Länge gehen"""
        ys = {y0, y1}
        for t in tueren:
            ys |= {t - w.halb, t + w.halb}
        for z in (zeilen or {}).values():
            for a, b, _ in z:
                ys |= {max(y0, a), min(y1, b)}
        ys = sorted(ys)
        rund = [(x, z) for x, z in profil] + [(-x, z) for x, z in profil[-2::-1]]
        P = [[(x, y, z) for x, z in rund] for y in ys]
        n = len(profil) - 1

        def farbe(i, j):
            k = j if j < n else 2 * n - 1 - j
            m = (ys[i] + ys[i + 1]) / 2
            if any(abs(m - t) < w.halb for t in tueren) and TUER[0] <= (profil[k][1] + profil[k + 1][1]) / 2 <= TUER[1]:
                return None
            for a, b, f in (zeilen or {}).get(k, ()):
                if a < m < b:
                    return f
            return farben[k]
        # haut() erwartet P[i][j] mit der Außenseite links herum: Umlauf im Querschnitt vorn gesehen gegen den Uhrzeiger
        w.haut(P, farbe, (7., 0.))
        for y, s, da in ((y1, 1, stirn[0]), (y0, -1, stirn[1])):
            if da:
                Q = [(x, y, z) for x, z in rund]
                w.flaeche(Q[::-1] if s > 0 else Q, da if isinstance(da, str) else DUNKEL)
        w.flaeche([(profil[0][0], y0, profil[0][1]), (-profil[0][0], y0, profil[0][1]), (-profil[0][0], y1, profil[0][1]), (profil[0][0], y1, profil[0][1])], '#2B2E32')
        for t in tueren:
            w.tuer(t, profil)

    halb = .66  # halbe Breite der Türöffnung
    tuerfarbe, polster, sitze = '#F0B73A', '#3A4A5C', 2.
    stirn = 0.      # so weit vorn endet der Kopf
    anzeige = None  # Zielanzeige: vorn, oben, Neigung in Grad

    def tuer(w, t, profil):
        x0, x1 = (float(np.interp(z, [q[1] for q in profil[:-1]], [q[0] for q in profil[:-1]])) for z in TUER)
        z0, z1, h = *TUER, w.halb
        innen = x0 - SPALT
        # Vorraum
        for s in (1, -1):
            q = lambda x, y, z: (s * x, y, z)
            w.flaeche([q(innen, t - h, z0), q(innen, t + h, z0), q(innen, t + h, z1), q(innen, t - h, z1)][::s], INNEN)
            w.flaeche([q(innen, t - h, z0), q(x0, t - h, z0), q(x0, t + h, z0), q(innen, t + h, z0)][::s], BODEN)
            w.flaeche([q(innen, t + h, z1), q(x1, t + h, z1), q(x1, t - h, z1), q(innen, t - h, z1)][::s], INNENLICHT)
            w.flaeche([q(innen, t - h, z0), q(innen, t - h, z1), q(x1, t - h, z1), q(x0, t - h, z0)][::s], INNEN)
            w.flaeche([q(innen, t + h, z0), q(x0, t + h, z0), q(x1, t + h, z1), q(innen, t + h, z1)][::s], INNEN)
        for s in (1, -1):  # Durchgang in den Wagen: Durch ihn gehen die Reisenden zur Seite weg
            for e in (1, -1):
                P = [(s * (innen + .04), t + e * (h - .008), z0 + .01), (s * (x0 - .05), t + e * (h - .008), z0 + .01), (s * (x0 - .05), t + e * (h - .008), z1 - .1), (s * (innen + .04), t + e * (h - .008), z1 - .1)]
                w.flaeche(P[::s * e], '#3B3A3C')
        w.platte(innen + .01, t - .36, t + .36, z0 + .02, z1 - .12, '#8B9196')
        w.platte(innen + .02, t - .24, t + .24, z0 + .75, z1 - .28, GLAS)
        w.platte(x0 + .012, t - h - .05, t + h + .05, z0 - .05, z0, STAHL)  # Trittkante
        for a, b, u, o in ((t - h - .035, t - h, z0, z1 + .035), (t + h, t + h + .035, z0, z1 + .035), (t - h, t + h, z1, z1 + .035)):  # Dichtung
            w.auf(profil, a, b, u, o, GUMMI, .010)
        # zwei Flügel, sie gleiten nach außen und dann zur Seite
        for s in (-1, 1):
            a, b = sorted((t, t + s * h))
            art = dict(uv=(1., 0.), uv2=(s * (h - .04), 1.))
            zu = lambda d, y0, y1, u, o, f: w.auf(profil, y0, y1, u, o, f, d, **art)
            zu(.016, a, b, z0, z1, w.tuerfarbe)
            y, z, l, k = (a + b) / 2, (z0 + z1) / 2 + .23, h / 2 - .10, (z1 - z0) / 2 - .39
            w.auf(profil, y - l, y + l, z - k, z + k, w.polster, .026, uv=(1., 1.), uv2=art['uv2'], mehr=(y, z, l, k))
            zu(.024, *sorted((t, t + s * .022)), z0, z1, GUMMI)
            if s > 0:  # Türöffner
                zu(.028, t + .035, t + .095, 1.78, 1.98, RAHMEN)
                zu(.034, t + .045, t + .085, 1.86, 1.90, '#49A45C')

    def auf(w, profil, y0, y1, z0, z1, farbe, vor=.008, **kw):
        """Fläche knapp vor der Wand, folgt den Knicken des Querschnitts"""
        x = lambda z: float(np.interp(z, [q[1] for q in profil[:-1]], [q[0] for q in profil[:-1]]))
        zs = [z0, *(z for _, z in profil if z0 + .02 < z < z1 - .02), z1]
        for a, b in zip(zs, zs[1:]):
            w.platte(x(a) + vor, y0, y1, a, b, farbe, x(b) + vor, **kw)

    def fenster(w, profil, y0, y1, z0, z1, rand=None, vor=.008):
        if rand:
            w.auf(profil, y0 - .05, y1 + .05, z0 - .05, z1 + .05, rand, vor, uv=(7., 0.))
            vor += .008
        w.auf(profil, y0, y1, z0, z1, w.polster, vor, uv=(3., w.sitze), mehr=((y0 + y1) / 2, (z0 + z1) / 2, (y1 - y0) / 2, (z1 - z0) / 2))

    def reihe(w, profil, felder, z0, z1, breite, luecke=.18, **kw):
        """Fenster gleichmäßig in jedem Feld [(y0, y1), …]"""
        for a, b in felder:
            zahl = max(1, round((b - a + luecke) / (breite + luecke)))
            l = (b - a + luecke) / zahl
            for k in range(zahl):
                w.fenster(profil, a + k * l, a + (k + 1) * l - luecke, z0, z1, **kw)

    # -------------------------------- Kopfform
    def nase(w, profil, y, laenge, farben, breite, dach, sohle, haube, scheibe, kante, wand=.9, seg=26):
        """Kopf vor y. breite, dach und sohle = Verlauf über t von 0 bis 1 (Anteil der halben Breite, Höhe des Dachs, Unterkante).
        haube = Farbe der Front, wo sie nicht die des Wagens hat. scheibe = Frontscheibe von vorn gesehen: Unterkante, Oberkante, halbe
        Breite unten und oben. kante = diese Stellen von t bekommen eigene Ecken, dort wechselt die Farbe.
        wand = so weit hinter dem Anfang des Kopfs steht die Rückwand des Führerstands"""
        ts = sorted({*np.linspace(0, 1, seg + 1), *kante})
        verlauf = {id(q): kurve(q) for q in (breite, dach, sohle)}
        lies = lambda liste, t: float(verlauf[id(liste)](t))
        n = len(profil) - 1
        halb, oben, unten = profil[0][0], profil[-1][1], profil[0][1]
        rund = [(x, z) for x, z in profil] + [(-x, z) for x, z in profil[-2::-1]]
        P = []
        for t in ts:
            b, o, u = lies(breite, t), lies(dach, t), lies(sohle, t)
            P.append([(x * b, y + laenge * t, u + (z - unten) * (o - u) / (oben - unten)) for x, z in rund])

        def farbe(i, j):
            k = j if j < n else 2 * n - 1 - j
            t = (ts[min(i, len(ts) - 2)] + ts[min(i + 1, len(ts) - 1)]) / 2
            return haube(1., 0) or farben[0] if i >= len(ts) - 1 else haube(t, k) or farben[k]
        w.kopf = np.array(P), np.array(ts)
        # Die Stirn schließt mit einer gerundeten Kante an
        m = np.array(P[-1]).mean(0) * (0, 1, 1)
        for vor, zu in ((.022, .985), (.036, .955)):
            P.append([tuple(m + (np.array(p) - m) * (zu, 1, zu) + (0, vor, 0)) for p in P[len(ts) - 1]])
        w.haut(P, farbe, (5., 0.), (y - wand, 0.), scheibe)
        w.stirn = P[-1][0][1]
        o = scheibe[1] - .21  # hier sitzt hinter der Scheibe die Zielanzeige
        k = int(np.argmin(np.abs(np.array([p[n][2] for p in P]) - o)))
        a, b = np.array(P[k - 1][n]), np.array(P[k + 1][n])
        w.anzeige = [round(float(P[k][n][1]) + .03, 3), round(float(P[k][n][2]), 3), round(math.degrees(math.atan2(b[1] - a[1], a[2] - b[2])), 1)]
        w.flaeche([(x, y_, z) for x, y_, z in P[-1]][::-1], haube(1., 0) or farben[0], [(7., 0.)] * len(P[-1]))
        w.flaeche([P[0][0], P[0][-1], *[p[-1] for p in P[1:]], *[p[0] for p in P[:0:-1]]], '#2B2E32')
        return P

    def auf_kopf(w, t, j):
        """Punkt und Normale auf dem Kopf: t wie in nase(), j zählt im Querschnitt von rechts unten über das Dach nach links"""
        P, ts = w.kopf
        def q(t, j):
            i = min(int(np.searchsorted(ts, t, 'right')) - 1, len(ts) - 2)
            u, k = (t - ts[i]) / (ts[i + 1] - ts[i]), min(int(j), P.shape[1] - 2)
            v = j - k
            return (P[i, k] * (1 - u) + P[i + 1, k] * u) * (1 - v) + (P[i, k + 1] * (1 - u) + P[i + 1, k + 1] * u) * v
        n = np.cross(q(min(t + .01, 1), j) - q(t - .01, j), q(t, j + .05) - q(t, max(j - .05, 0)))
        return q(t, j), n / np.linalg.norm(n)

    def aufkleber(w, t0, t1, j0, j1, farbe, vor=.012, teile=(4, 2), schraeg=0.):
        """Gewölbtes Feld auf dem Kopf, rechts und spiegelbildlich links. schraeg verschiebt es nach vorn hin im Querschnitt"""
        ende = w.kopf[0].shape[1] - 1
        for links in (False, True):
            g = []
            for t in np.linspace(t0, t1, teile[0] + 1):
                js = np.linspace(j0, j1, teile[1] + 1) + schraeg * (t - t0) / (t1 - t0)
                g.append([(lambda p, n: p + n * vor)(*w.auf_kopf(t, ende - j if links else j)) for j in (js[::-1] if links else js)])
            g = np.array(g)
            lang, hoch = (np.linalg.norm(np.diff(q, axis=0), axis=1).sum() / 2 for q in (g[:, teile[1] // 2], g[teile[0] // 2]))
            w.haut(g, lambda i, k: farbe, (4., 0.) if farbe in (LICHT, ROT) else (5., 0.), mehr=(lambda a, c: ((a / teile[0] * 2 - 1) * lang, (c / teile[1] * 2 - 1) * hoch, lang, hoch)) if farbe in (LICHT, ROT) else (9., 9.1, 0., 0.))

    def wischer(w, t, j0, j1, vor=.03):
        for links in (False, True):
            ende = w.kopf[0].shape[1] - 1
            a, b = (w.auf_kopf(q, ende - j if links else j) for q, j in ((t, j0), (t - .10, j1)))
            w.stab(a[0] + a[1] * vor, b[0] + b[1] * vor, .012, GUMMI)

    # -------------------------------- Dachaufbauten
    def buegel(w, y, gehoben, dach, richtung=1):
        """Einholmstromabnehmer auf Isolatoren. Gehoben liegt das Schleifstück am Fahrdraht, 5,5 m über der Schiene"""
        o = 5.47 if gehoben else dach + .62
        f = '#4B5154'
        for x in (-.55, .55):
            for d in (-.8, .8):
                w.stab((x, y + d, dach - .1), (x, y + d, dach + .24), .06, '#5E4036')
            w.stab((x, y - .95, dach + .28), (x, y + .95, dach + .28), .035, f)
        for d in (-.8, .8):
            w.stab((-.55, y + d, dach + .28), (.55, y + d, dach + .28), .035, f)
        r = richtung
        knie = (0, y + r * (1.15 if gehoben else 1.5), dach + .28 + (o - dach - .28) * (.48 if gehoben else .5))
        w.stab((0, y - r * .75, dach + .30), knie, .05, f)
        for x in (-.42, .42):
            w.stab((0, knie[1], knie[2]), (x, y - r * .1, o - .06), .028, f)
        for d in (-.17, .17):
            w.stab((-.75, y - r * .1 + d, o), (.75, y - r * .1 + d, o), .026, DUNKEL)
            for x in (-1, 1):
                w.stab((x * .75, y - r * .1 + d, o), (x * .98, y - r * .1 + d, o - .20), .022, DUNKEL)

    def dachkasten(w, y0, y1, dach, hoch=.26, halb=.72, farbe='#A9ACAB'):
        w.kiste(-halb, halb, y0, y1, dach - .16, dach + hoch - .12, farbe, unten=False, fase=min(.10, hoch * .4))
        zahl = max(1, round((y1 - y0) / .9))
        for k in range(zahl):  # Lüftergitter
            a = y0 + (y1 - y0) * (k + .5) / zahl
            w.flaeche([(.4, a - .3, dach + hoch - .115), (.4, a + .3, dach + hoch - .115), (-.4, a + .3, dach + hoch - .115), (-.4, a - .3, dach + hoch - .115)], '#5D6163')

    def scheinwerfer(w, punkte, b=.17, h=.10, farbe=LICHT):
        y, s = w.stirn + .010, 1
        for x, z in punkte:
            P = [(x - b, y, z - h), (x + b, y, z - h), (x + b, y, z + h), (x - b, y, z + h)]
            w.flaeche([(p[0], p[1] - s * .004, p[2]) for p in ([(x - b - .03, y, z - h - .03), (x + b + .03, y, z - h - .03), (x + b + .03, y, z + h + .03), (x - b - .03, y, z + h + .03)])][::-s], RAHMEN, [(7., 0.)] * 4)
            w.flaeche(P[::-s], farbe, [(4., 0.)] * 4, mehr=[(-b, -h, b, h), (b, -h, b, h), (b, h, b, h), (-b, h, b, h)][::-s])


def felder(y0, y1, tueren, rand=.35, halb=.66):
    """Stücke der Seitenwand zwischen den Türen"""
    aus, a = [], y0 + rand
    for t in sorted(tueren):
        if t - halb - rand > a + .5:
            aus.append((a, t - halb - rand))
        a = t + halb + rand
    if y1 - rand > a + .5:
        aus.append((a, y1 - rand))
    return aus


# ------------------------------------------------------------------------------------------------ Fernzug

WEISS, PETROL, SCHUERZE, DACH = '#F1F0EA', '#12737C', '#8D9398', '#C3C7C7'
FERN = [SCHUERZE, PETROL, WEISS, BAND, WEISS, WEISS, WEISS, DACH, DACH, DACH, DACH]


def fern_mitte(buegel=False):
    w = Wagen()
    w.halb, w.tuerfarbe, w.polster, w.sitze = .48, '#DDE3E4', '#2E3B4E', 0.
    tueren = (-11.25, 11.25)
    w.kasten(SCHNELL, -12.4, 12.4, FERN, tueren)
    w.reihe(SCHNELL, [(-10.35, 10.35)], 1.80, 2.54, 1.55, .32)
    for y in (-8.9, 8.9):
        w.drehgestell(y)
    w.kiste(-1.12, 1.12, -6.4, 6.4, .28, .62, '#4A4E53')
    w.balg(12.4, 1)
    w.balg(-12.4, -1)
    if buegel:
        w.kiste(-.8, .8, 4.6, 10.4, 3.70, 3.80, '#6B6F70', unten=False)
        w.buegel(7.4, True, 3.80)
    for y0, y1 in ((-9.5, -5.2), (-2.2, 2.2), *(() if buegel else ((5.2, 9.5),))):
        w.dachkasten(y0, y1, 3.80, .24)
    return w


def fern_kopf():
    w = Wagen()
    w.halb, w.tuerfarbe, w.polster, w.sitze = .48, '#DDE3E4', '#2E3B4E', 0.
    w.kasten(SCHNELL, -12.4, 6.4, FERN, (-11.25,), (False, True))
    w.reihe(SCHNELL, [(-10.35, 5.9)], 1.80, 2.54, 1.55, .32)
    verlauf = dict(breite=[(0, 1), (.22, .985), (.45, .93), (.65, .83), (.82, .67), (.93, .48), (1, .30)],
                   dach=[(0, 3.83), (.12, 3.78), (.24, 3.62), (.36, 3.28), (.50, 2.74), (.66, 2.16), (.82, 1.68), (.93, 1.33), (1, 1.02)],
                   sohle=[(0, .30), (.6, .30), (.85, .36), (1, .50)])
    w.nase(SCHNELL, 6.4, 7.0, FERN, haube=lambda t, k: PETROL if t == 1 else None if k < 2 or t < .12 else WEISS, scheibe=(2.72, 3.60, .98, .74), kante=(.12,), wand=.3, seg=36, **verlauf)
    w.aufkleber(.60, .84, 2.25, 3.35, RAHMEN, .010, (6, 2))
    w.aufkleber(.71, .82, 2.45, 3.15, LICHT, .020, (6, 2))
    w.aufkleber(.625, .695, 2.45, 3.15, ROT, .020, (4, 2))
    w.wischer(.452, 10.2, 8.6)
    w.drehgestell(-8.9)
    w.drehgestell(6.6)
    w.kiste(-1.12, 1.12, -6.4, 4.2, .28, .62, '#4A4E53')
    w.balg(-12.4, -1)
    for y0, y1 in ((-9.5, -5.2), (-2.2, 2.2)):
        w.dachkasten(y0, y1, 3.80, .24)
    return w


# ------------------------------------------------------------------------------------------------ Regionaltriebzug

BLAU, HELL, GELB = '#2A63A8', '#EFF1F0', '#F2BC3C'
REGIO = ['#4A5058', BLAU, HELL, BAND, BAND, HELL, BLAU, '#B9BEC0', '#B9BEC0', '#B9BEC0', '#B9BEC0']


def regio(kopf):
    w = Wagen()
    w.tuerfarbe, w.polster = GELB, '#28508C'
    y0, y1 = (-9.4, 7.4) if kopf else (-8.5, 8.5)
    tueren = (-2.9, 2.9) if kopf else (-2.5, 2.5)
    w.kasten(EINSTOCK, y0, y1, REGIO, tueren, (not kopf, True))
    w.reihe(EINSTOCK, felder(y0, y1 - (.9 if kopf else 0), tueren), 1.68, 2.72, 1.55, .16)
    z = 6.3 if kopf else 6.0
    for y in (-z, z):
        w.drehgestell(y, 2.4)
    w.kiste(-1.15, 1.15, -4.2, 4.2, .30, .60, '#3F444A')
    w.dachkasten(y0 + 1.2, y0 + 5.0, 3.90, .34)
    w.dachkasten(-1.6, 2.0, 3.90, .34)
    if kopf:
        w.nase(EINSTOCK, y1, 2.4, REGIO, breite=[(0, 1), (.4, .97), (.7, .90), (.9, .79), (1, .68)], dach=[(0, 3.93), (.18, 3.88), (.34, 3.70), (.62, 2.95), (.84, 2.02), (1, 1.30)],
               sohle=[(0, .34), (1, .42)], haube=lambda t, k: None if k == 0 or t < .16 else (GELB if k == 1 else BLAU), scheibe=(1.98, 3.62, 1.12, 1.06), kante=(.16,))
        w.wischer(.78, 9.6, 8.2)
        w.scheinwerfer([(-.62, 1.02), (.62, 1.02)], .22, .075)
        w.scheinwerfer([(-.62, .80), (.62, .80)], .15, .05, farbe=ROT)
        w.stab((0, y1 + 2.3, .72), (0, y1 + 2.75, .72), .13, STAHL)
    else:
        w.buegel(5.0, False, 3.93)
        w.balg(y1, 1)
    w.balg(y0, -1)
    return w


# ------------------------------------------------------------------------------------------------ Doppelstockzug

GRUEN, SAND = '#2E6A55', '#E6DFC9'
DOSTO = ['#4B5053', GRUEN, GRUEN, GRUEN, SAND, SAND, GRUEN, GRUEN, '#A7ACAA', '#A7ACAA', '#A7ACAA', '#A7ACAA']


def dosto(steuer):
    w = Wagen()
    w.tuerfarbe, w.polster = SAND, '#2F6E58'
    y0, y1 = -13.2, (11.2 if steuer else 13.2)
    tueren = (-7.0, 7.0)
    oben = (-12.7, 9.4 if steuer else 12.7)
    w.kasten(DOPPEL, y0, y1, DOSTO, tueren, (not steuer, True), {3: [(-6.1, 6.1, BAND)], 6: [(*oben, BAND)]})
    w.reihe(DOPPEL, [(-6.0, 6.0)], 1.08, 1.70, 1.55, .16)
    w.reihe(DOPPEL, [oben], 2.94, 3.56, 1.55, .16)
    for a, b in ((-12.4, -8.3), *(() if steuer else ((8.3, 12.4),))):  # über den Drehgestellen liegt das Zwischendeck
        w.reihe(DOPPEL, [(a, b)], 1.84, 2.42, 1.5, .5, rand=BAND)
    for y in (-10.0, 10.0):
        w.drehgestell(y)
    w.kiste(-1.2, 1.2, -5.6, 5.6, .26, .56, '#3F4447')
    w.balg(y0, -1, .62, 3.0)
    if steuer:
        w.nase(DOPPEL, y1, 2.3, DOSTO, breite=[(0, 1), (.4, .98), (.75, .93), (1, .86)], dach=[(0, 4.56), (.2, 4.50), (.38, 4.28), (.60, 3.70), (.86, 2.30), (1, 1.75)], sohle=[(0, .30), (1, .38)],
               haube=lambda t, k: None if k == 0 or t < .2 else SAND if k in (4, 5) else GRUEN, scheibe=(2.16, 3.62, 1.16, 1.10), kante=(.2,))
        w.fenster(DOPPEL, 10.1, 10.9, 1.84, 2.42, rand=BAND)
        w.wischer(.84, 10.6, 9.2)
        w.scheinwerfer([(-.86, 1.40), (.86, 1.40)], .19, .085)
        w.scheinwerfer([(-.50, 1.40), (.50, 1.40)], .11, .06, farbe=ROT)
        w.puffer(y1 + 2.2, 1)
    else:
        w.balg(y1, 1, .62, 3.0)
    for a in (-9.6, 0, 9.0 if not steuer else 6.0):
        w.dachkasten(a - 1.6, a + 1.6, 4.52, .26, .5)
    return w


# ------------------------------------------------------------------------------------------------ Lok

def lok():
    w = Wagen()
    P = [(1.38, .55), (1.44, .95), (1.46, 1.30), (1.46, 1.62), (1.44, 2.55), (1.40, 3.0), (1.30, 3.35), (1.08, 3.60), (.78, 3.72), (.40, 3.78), (0, 3.80)]
    farben = [DUNKEL, '#D9D5C8', LACK, LACK, LACK, LACK, '#7E8385', '#7E8385', '#7E8385', '#7E8385']
    w.kasten(P, -7.5, 7.5, farben, (), (False, False))
    # Kopf vorn und derselbe gedreht hinten
    k = Wagen()
    k.sitze = 1.
    k.nase(P, 7.5, 1.75, farben, breite=[(0, 1), (.4, .98), (.8, .92), (1, .84)], dach=[(0, 3.80), (.15, 3.74), (.30, 3.52), (.72, 2.50), (.86, 1.95), (1, 1.72)], sohle=[(0, .55), (1, .55)],
           haube=lambda t, j: None if j < 2 or t < .15 else LACK, scheibe=(2.28, 3.44, 1.20, 1.10), kante=(.15,), wand=.6, seg=20)
    k.fenster(P, 6.55, 7.25, 1.95, 2.70, rand=RAHMEN)
    k.auf(P, 5.6, 6.3, 1.0, 2.85, '#B9BDBE', .012)
    k.fenster(P, 5.72, 6.18, 2.05, 2.65, vor=.022)
    k.wischer(.70, 8.6, 7.4)
    k.scheinwerfer([(-.84, 1.44), (.84, 1.44)], .20, .09)
    k.scheinwerfer([(-.44, 1.44), (.44, 1.44)], .11, .06, farbe=ROT)
    k.puffer(9.2, 1)
    k.kiste(-1.2, 1.2, 8.9, 9.22, .30, .62, DUNKEL)
    w.plus(k)
    k.v, k.n = [(-x, y, -z) for x, y, z in k.v], [(-x, y, -z) for x, y, z in k.n]
    k.x = {i: (-q[0], *q[1:]) if k.u[i][0] == 3. else q for i, q in k.x.items()}
    k.w = [(-q[0], q[1]) if u[0] == 5. else q for q, u in zip(k.w, k.u)]
    w.plus(k)
    for a in np.arange(-4.6, 4.7, 1.15):  # Lüfter in der Seitenwand
        w.platte(1.462, a - .46, a + .46, 1.95, 2.50, '#6C7174', 1.449)
        for z in (2.03, 2.16, 2.29, 2.42):
            w.platte(1.470, a - .42, a + .42, z - .025, z + .025, '#3F4447', 1.468)
    for y in (-4.9, 4.9):
        w.drehgestell(y, 2.8)
    w.kiste(-1.1, 1.1, -2.6, 2.6, .35, .95, '#44494D')
    w.dachkasten(-2.6, 2.6, 3.80, .28, .85, '#8E9394')
    w.buegel(5.0, False, 3.80, -1)
    w.buegel(-5.0, True, 3.80, 1)
    return w


# ------------------------------------------------------------------------------------------------ Dieseltriebwagen

ORANGE, CREME = '#D9772B', '#F3EEDF'


def diesel():
    w = Wagen()
    w.tuerfarbe, w.polster = ORANGE, '#7A4A34'
    y0, y1 = -10.2, 8.0
    tueren = (-3.7, 3.3)
    farben = ['#4B4F53', ORANGE, CREME, BAND, CREME, CREME, CREME, '#A9ADAC', '#A9ADAC', '#A9ADAC', '#A9ADAC']
    w.kasten(EINSTOCK, y0, y1, farben, tueren, (False, True))
    w.reihe(EINSTOCK, felder(y0, y1 - .6, tueren), 1.68, 2.62, 1.6, .16)
    for y in (-6.9, 6.9):
        w.drehgestell(y, 2.1)
    w.kiste(-1.18, 1.18, -5.0, 5.0, .30, .62, '#3F4447')
    w.nase(EINSTOCK, y1, 2.3, farben, breite=[(0, 1), (.35, .96), (.65, .86), (.88, .70), (1, .56)], dach=[(0, 3.93), (.2, 3.86), (.36, 3.62), (.66, 2.70), (.86, 1.80), (1, 1.34)], sohle=[(0, .34), (1, .42)],
           haube=lambda t, k: None if k == 0 or t < .2 else ORANGE if k == 1 else CREME, scheibe=(2.02, 3.52, 1.02, .96), kante=(.2,))
    w.wischer(.76, 9.6, 8.2)
    w.scheinwerfer([(-.52, 1.06), (.52, 1.06)], .16, .08)
    w.scheinwerfer([(-.52, .84), (.52, .84)], .11, .05, farbe=ROT)
    w.stab((0, y1 + 2.2, .74), (0, y1 + 2.65, .74), .12, STAHL)
    w.balg(y0, -1)
    w.dachkasten(-8.6, -4.6, 3.90, .42)
    w.dachkasten(-1.4, 1.2, 3.90, .34)
    w.dachkasten(4.6, 6.8, 3.90, .42)
    for x in (-.5, .5):
        w.stab((x, 2.1, 3.7), (x, 2.1, 4.22), .07, '#55534F')
    return w


# ------------------------------------------------------------------------------------------------ Güterwagen

def rahmen(w, halb, zapfen, farbe='#504640', hoch=1.18, tief=.92):
    for s in (1, -1):
        w.kiste(*sorted((s * 1.22, s * 1.34)), -halb, halb, tief, hoch, farbe)
        w.kiste(*sorted((s * .28, s * .42)), -halb, halb, tief - .12, hoch - .04, farbe)
        w.kiste(-1.34, 1.34, *sorted((s * halb, s * (halb - .16))), tief - .04, hoch, farbe)
        w.puffer(s * halb, s)
        w.drehgestell(s * zapfen, 1.8, '#4A3D36')
    for y in np.linspace(-halb + 1.2, halb - 1.2, 7):
        w.kiste(-1.24, 1.24, y - .06, y + .06, tief, hoch - .06, farbe)


def kessel():
    w = Wagen()
    rahmen(w, 7.0, 4.9)
    r, z, seg = 1.40, 2.66, 20
    ring = lambda y, q: [(q * r * math.sin(2 * math.pi * k / seg), y, z - q * r * math.cos(2 * math.pi * k / seg)) for k in range(seg + 1)]
    lagen = [(-6.62, .02), (-6.58, .42), (-6.44, .72), (-6.20, .92), (-5.9, 1), (-3.0, 1), (-2.8, 1), (2.8, 1), (3.0, 1), (5.9, 1), (6.20, .92), (6.44, .72), (6.58, .42), (6.62, .02)]
    w.haut([ring(y, q) for y, q in lagen], lambda i, j: '#C8582F' if i in (5, 7) else LACK)
    for y in (-4.6, -1.5, 1.5, 4.6):
        w.kiste(-1.0, 1.0, y - .16, y + .16, 1.12, 1.62, '#504640')
    w.kiste(-.42, .42, -2.4, 2.4, 4.10, 4.14, '#8D9294')   # Laufsteg und Dom
    w.stab((0, 0, 3.9), (0, 0, 4.34), .30, '#8D9294')
    for x in (-.42, .42):
        w.stab((x, -2.4, 4.62), (x, 2.4, 4.62), .02, GELB)
        for y in (-2.4, 0, 2.4):
            w.stab((x, y, 4.12), (x, y, 4.62), .02, GELB)
    for x in (-.24, .24):
        w.stab((x, 6.86, 1.15), (x, 6.66, 3.4), .025, '#8D9294')
    for q in np.linspace(1.4, 3.3, 7):
        w.stab((-.24, 6.86 - (q - 1.15) * .089, q), (.24, 6.86 - (q - 1.15) * .089, q), .018, '#8D9294')
    return w


def kiste_mit_rippen(w, y0, y1, z0, z1, farbe, halb=1.22):
    """Seecontainer: Wellblech zwischen Eckpfosten und Holmen, Türen am einen Ende"""
    w.kiste(-halb + .06, halb - .06, y0 + .001, y1 - .001, z0 + .02, z1 - .03, farbe)
    for s in (1, -1):
        for a, b, u, o in ((y0, y1, z0, z0 + .15), (y0, y1, z1 - .09, z1), (y0, y0 + .12, z0 + .15, z1 - .09), (y1 - .12, y1, z0 + .15, z1 - .09)):
            w.kiste(*sorted((s * (halb - .09), s * halb)), a, b, u, o, farbe)
    zahl = round((y1 - y0 - .24) / .28)
    teil = (y1 - y0 - .24) / zahl
    for k in range(zahl):
        a = y0 + .12 + k * teil
        for u, o, x, x1 in ((0, .28, 0, 0), (.28, .5, 0, .036), (.5, .78, .036, .036), (.78, 1, .036, 0)):  # außen, Schräge, innen, Schräge
            for s in (1, -1):
                A, B, x_, y_ = a + u * teil, a + o * teil, s * (halb - .012 - x), s * (halb - .012 - x1)
                w.flaeche([(x_, A, z0 + .15), (y_, B, z0 + .15), (y_, B, z1 - .09), (x_, A, z1 - .09)][::s], farbe)
    for y, s in ((y1, 1), (y0, -1)):
        for x in (-.75, -.25, .25, .75):
            w.flaeche([(x - .03, y + s * .015, z0 + .1), (x + .03, y + s * .015, z0 + .1), (x + .03, y + s * .015, z1 - .1), (x - .03, y + s * .015, z1 - .1)][::-s], '#B9BDBE')


def container():
    w = Wagen()
    rahmen(w, 9.4, 7.1, '#4D5357')
    kiste_mit_rippen(w, -9.1, -3.1, 1.20, 3.79, '#B4683A')
    kiste_mit_rippen(w, -2.95, 9.15, 1.20, 3.79, '#4E7387')
    return w


def schiebewand():
    w = Wagen()
    rahmen(w, 7.6, 5.3)
    P = [(1.34, 1.18), (1.40, 1.30), (1.40, 3.35), (1.30, 3.72), (.95, 4.00), (.5, 4.12), (0, 4.15)]
    w.kasten(P, -7.45, 7.45, ['#5A463C', '#B9BEBF', '#B9BEBF', '#CDD0CF', '#CDD0CF', '#CDD0CF'], (), ('#A4553C', '#A4553C'))
    for a in np.arange(-7.2, 7.3, .72):
        w.platte(1.415, a - .035, a + .035, 1.32, 3.34, '#8E9496')
    w.platte(1.425, -.05, .05, 1.25, 3.40, '#4D5357')
    for y in (-3.7, 3.7):
        w.platte(1.43, y - .30, y + .30, 2.10, 2.18, '#4D5357')
    return w


def hochbord():
    w = Wagen()
    rahmen(w, 6.7, 4.5)
    f, i = '#664739', '#4A362D'
    w.kiste(-1.40, 1.40, -6.55, 6.55, 1.18, 1.30, f)
    for s in (1, -1):
        w.kiste(*sorted((s * 1.34, s * 1.42)), -6.55, 6.55, 1.30, 3.20, f)
        w.kiste(-1.40, 1.40, *sorted((s * 6.47, s * 6.55)), 1.30, 3.20, f)
        w.kiste(*sorted((s * 1.32, s * 1.47)), -6.6, 6.6, 3.16, 3.28, i)
        w.kiste(-1.47, 1.47, *sorted((s * 6.44, s * 6.6)), 3.16, 3.28, i)
    for a in np.linspace(-6.2, 6.2, 11):
        w.kiste(1.42, 1.50, a - .05, a + .05, 1.2, 3.2, i)
        w.kiste(-1.50, -1.42, a - .05, a + .05, 1.2, 3.2, i)
    # Ladung: ein unruhiger Haufen Schrott
    z = np.random.default_rng(3).uniform(2.2, 2.9, (12, 5))
    w.haut([[(1.33 - 2.66 * k / 4, -6.45 + 12.9 * m / 11, z[m, k]) for k in range(5)] for m in range(12)], lambda m, k: ('#6B5A4E', '#7D7168', '#5B5653', '#8A6A52')[(m * 3 + k * 5) % 4])
    return w


WAGEN = {
    'Fern_Kopf': fern_kopf, 'Fern_Mitte': fern_mitte, 'Fern_Buegel': lambda: fern_mitte(True), 'Regio_Kopf': lambda: regio(True), 'Regio_Mitte': lambda: regio(False),
    'Dosto_Steuer': lambda: dosto(True), 'Dosto_Mitte': lambda: dosto(False), 'Lok': lok, 'Diesel': diesel, 'Kessel': kessel, 'Container': container, 'Schiebewand': schiebewand, 'Hochbord': hochbord,
}

if __name__ == '__main__':
    netze, anzeigen = {}, {}
    for name, baue in WAGEN.items():
        w = baue()
        if w.anzeige:
            anzeigen[name] = w.anzeige
        netze[name] = {'Zug': w}
        z = np.array(w.v)[:, 2]
        print(f'{name:13s} {len(w.i) // 3:6d} Dreiecke, y {-z.max():.2f} bis {-z.min():.2f}')
    with open(sys.argv[1] + '/zuege.json', 'w', encoding='utf8', newline='\n') as f:
        json.dump(anzeigen, f)
    print(schreibe_glb(sys.argv[1] + '/zuege.glb', netze, 400), 'Dreiecke zusammen')
