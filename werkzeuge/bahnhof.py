"""Augsburger Hauptbahnhof: Empfangsgebäude von 1846, Vorhalle zur Stadt und Bahnsteigdächer.

Grundriss und Dachhöhen nach dem amtlichen Gebäudemodell, geprüft am amtlichen Oberflächenmodell. Fassaden, Vorhalle und Türmchen
sind an freien Fotos von 2006 bis 2023 ausgemessen. Dächer, Dachaufbauten und Bahnsteige zeigen den Stand des amtlichen Luftbilds
vom 23. Mai 2026. Ein Foto der fertig umgebauten Stadtseite gab es Ende 2026 nicht, Bauzäune und Container sind weggelassen.

Maße im Achsenkreuz des Baus: a von Nord nach Süd ab der Mitte des Mittelbaus, n zur Stadt ab seiner Schauseite, z über dem
Rathausplatz. An den Wänden zählt x von außen gesehen nach rechts: zur Stadt ist x = -a, zum Gleis x = a."""
import json
from bisect import bisect
from pathlib import Path
from kirche import *
from rathaus import kante, kasten, profilzug, rechteck, schieben, simsstueck

FUSS = 2.0
PUTZ, STEIN, SCHATTIG, GRANIT, STUFE = '#F0D294', '#DDD0B0', '#D2C4A2', '#ABA69B', '#9C968A'
RAHMEN, TUER, SAEULE, SPARREN, LEIBHOLZ, BRETT = '#3B2A26', '#4B3630', '#24272E', '#3A2D27', '#DAD6CB', '#B8A985'
BLECH, BLECH_ALT, KUPFER_NEU, RINNE, ANSCHLUSS, KIES = '#8F989D', '#6E6A66', '#94705D', '#3C4145', '#4C5257', '#B9B4A8'
WEISSDACH, DACHGLAS, STAHL, WELLBLECH = '#DADCDA01', '#8FA3A502', '#8B8D89', '#C3C6C3'  # 01 = Dachbahn mit Nähten, 02 = Oberlicht (stein.gdshader)

W0 = math.radians(-59.34)
U = np.array((math.cos(W0), math.sin(W0)))
V = np.array((-U[1], U[0]))
MITTE = np.array((-853.24, -373.70))

# Grundriss: Enden von Mittelbau, Flügeln und Kopfbauten, Rückwand und Schauseite der Kopfbauten
MITTELBAU, NORDKOPF, SUEDKOPF = (-8.90, 8.95), (-55.93, -44.67), (44.82, 56.05)
HINTEN, VORN = -19.35, 5.93
# Je Flügel 13 Achsen: Beginn des ersten Felds und Achsmaß, an Fenstern und Säulen der Fotos 14, 22, 24 und 26 gemessen
SUEDFLUEGEL, NORDFLUEGEL = (9.18, 2.633), (-9.18, -2.640)
ENDWAND = 43.5                   # von hier bis zum Kopfbau springt das Erdgeschoss bis zur Säulenreihe vor
VOR, TIEF = .05, -.20            # Gewände stehen so weit vor, Fenster so weit zurück

BODEN = 3.56                     # Boden der Vorhalle, drei Stufen über dem Vorplatz
BAHNSTEIG_Z = 3.40               # hier beginnen die Wände am Gleis, der Belag aus gleise.json liegt ein paar Zentimeter höher
KAEMPFER, BOGEN = 7.0, .965      # Mitte und Radius der Rundbögen im Erdgeschoss
BALKEN, DECKE = 8.97, 9.22       # Unterkante der Deckenbalken und Bretterdecke der Vorhalle
DACHWAND, DACHKANTE = 10.21, 9.50   # Pultdach der Vorhalle an der Wand und vorn
SOHLE, SCHEITEL = 10.30, 12.58   # Fenster im Obergeschoss
GURT = [(0, 13.98), (.10, 14.02), (.10, 14.08), (.17, 14.12), (.17, 14.17), (0, 14.21)]
OBERGURT = [(0, 18.22), (.07, 18.24), (.07, 18.30), (0, 18.32)]   # am Mittelbau unter den Luken
ATTIKA = 15.11
# Traufen in zwei Stufen, Ausladung und Höhe: vorn die Rinne vor der weißen Untersicht, dahinter zurückgesetzt das Dachsims, auf
# dem das Blech beginnt. Gemessen an den Fotos 14, 22 und 26.
MITTELTRAUFE = [(.80, 19.14), (.92, 19.15), (.98, 19.21), (.98, 19.28), (.72, 19.29), (.74, 19.34), (.87, 19.42), (.87, 19.46), (.76, 19.55)]
KOPFTRAUFE = [(.66, 15.50), (.74, 15.51), (.80, 15.55), (.80, 15.61), (.29, 15.63), (.31, 15.75), (.47, 15.85), (.47, 15.88), (.34, 15.91)]


def ort(a, n):
    return MITTE + U * a + V * n


def punkt(a, n, z):
    return (*ort(a, n), z)


def stadt(n=0.):
    return Rahmen(ort(0, n), -U)


def gleis(n=0.):
    return Rahmen(ort(0, n), U)


def sued(a):
    """Wand, die nach Süden schaut, x = n"""
    return Rahmen(ort(a, 0), V)


def nord(a):
    """Wand, die nach Norden schaut, x = -n"""
    return Rahmen(ort(a, 0), -V)


def achsen(fluegel):
    a, w = fluegel
    return [a + w * (k + .5) for k in range(13)]


def pfeiler(fluegel):
    a, w = fluegel
    return [a + w * k for k in range(14)]


# ---------------------------------------------------------------- Bauteile
class Fein:
    """Zierrat in Abschnitten. City._landmark blendet jeden Teil nach dem Abstand zu seiner Mitte aus, am Stück wäre das
    nahe Ende des langen Baus kahl."""
    ENDEN = (-44, -26.5, -9, 9, 26.5, 44)

    def __init__(s):
        s.teile = {}

    def flaeche(s, P, *rest, **mehr):
        d = np.mean([np.asarray(p, float)[:2] for p in P], 0) - MITTE
        n = d @ V
        reihe = 'Stadt' if n > -9.7 else 'Gleis' if n > -34 else 'Steig'
        s.teile.setdefault(f'{reihe}{bisect(s.ENDEN, d @ U)}', Netz()).flaeche(P, *rest, **mehr)


def block(m, a0, a1, n0, n1, z0, z1, farbe, **mehr):
    quader(m, gleis(), a0, a1, -n1, -n0, z0, z1, farbe, **mehr)


def kette(m, R, punkte, n0, n1, farbe):
    """Schmale Flächen entlang eines offenen Linienzugs von der Tiefe n0 bis n1, sichtbar von links des Wegs"""
    for (a, z), (b, y) in zip(punkte, punkte[1:]):
        m.flaeche([R.p(a, n0, z), R.p(b, n0, y), R.p(b, n1, y), R.p(a, n1, z)], farbe)


def halbrund(x, z, r, k=8, von=0, bis=180):
    """Punkte auf einem Bogen von rechts nach links"""
    return [(x + r * math.cos(math.radians(von + (bis - von) * i / k)), z + r * math.sin(math.radians(von + (bis - von) * i / k))) for i in range(k + 1)]


class Wand:
    """Ebene Wand: Fenster und Bögen melden ihre Öffnung an, putz() schneidet sie aus"""

    def __init__(s, m, mf, R):
        s.m, s.mf, s.R, s.loecher, s.boegen = m, mf, R, [], []

    def putz(s, x0, x1, z0, z1, farbe=PUTZ, n=0.):
        p = [(x0, z0)]
        for x, r, zk in sorted(s.boegen):
            fuss = [(x - r, z0), (x + r, z0)] if zk > z0 + .01 else []
            p += fuss[:1] + halbrund(x, zk, r)[::-1] + fuss[1:]
        p += [(x1, z0), (x1, z1), (x0, z1)]
        lochwand(s.m, s.R, [q for i, q in enumerate(p) if math.dist(q, p[i - 1]) > .001], s.loecher, n, farbe)

    def fenster(s, x, b, z0, z1, ra, felder=3):
        """Rundbogenfenster: schmales Gewände, flacher Bogen mit waagerechten Ohren, dunkler Rahmen mit zwei Flügeln und Fächer"""
        m, mf, R, r, zk, ri = s.m, s.mf, s.R, b / 2, z1 - b / 2, b / 2 + .085
        vor = VOR if z0 < 9 else .03  # die schmalen Seiten des Gewändes sieht man nur unten
        loch = schieben(x, bogenrund(b, z0, z1))
        s.loecher.append(loch)
        laibung(m, R, loch, vor, loch, TIEF, SCHATTIG)
        aussen = [(x + ri, z0), (x + ri, zk), *halbrund(x, zk, ra), (x - ri, zk), (x - ri, z0)]
        lochwand(m, R, aussen + [(x - r, z0), *halbrund(x, zk, r)[::-1], (x + r, z0)], [], vor, STEIN)
        if z0 < 9:
            kette(mf, R, aussen[::-1], vor, 0, STEIN)
        s.scheiben(x, r, z0 + .09, zk, TIEF, felder)
        blatt(m, R, loch, TIEF, RAHMEN)

    def scheiben(s, x, r, z0, zk, n, felder, rand=.07):
        """Glas vor dem dunklen Rahmen, der ringsum, als Mittelpfosten und als Kämpferholz stehen bleibt"""
        i, g = r - rand, n + .015
        for q in (-1, 1):
            tafel(s.m, s.R, *sorted((x + q * .04, x + q * i)), z0, zk - .08, g, GLAS)
        blatt(s.m, s.R, halbrund(x, zk + .04, i, 6), g, GLAS)
        for k in range(1, felder):
            z = z0 + (zk - .08 - z0) * k / felder
            tafel(s.mf, s.R, x - i, x + i, z - .014, z + .014, g + .01, RAHMEN)
        for w in (45, 90, 135):
            c, t = math.cos(math.radians(w)), math.sin(math.radians(w))
            band(s.mf, s.R, [(x, zk + .04), (x + i * c, zk + .04 + i * t)], .032, g + .01, RAHMEN)

    def arkade(s, x, art='fenster', r=BOGEN, ra=1.331, z0=BODEN, zk=KAEMPFER, tief=-.30, schlicht=False):
        """Hoher Rundbogen im Erdgeschoss mit Archivolte; art: 'fenster' mit Brüstung oder 'tuer'; schlicht: ohne feine Sprossen"""
        m, mf, R = s.m, s.mf, s.R
        s.boegen.append((x, ra, zk))
        kette(m, R, [(x + r, z0), *halbrund(x, zk, r), (x - r, z0)], VOR, tief, SCHATTIG)
        lochwand(m, R, halbrund(x, zk, ra) + halbrund(x, zk, r)[::-1], [], VOR, STEIN)
        kette(mf, R, halbrund(x, zk, ra)[::-1], VOR, 0, STEIN)
        zs = z0
        if art == 'fenster':
            zs = z0 + 1.11
            tafel(m, R, x - r, x + r, z0, zs - .1, -.07, STEIN)
            kasten(m, R, x - r, x + r, -.3, .02, zs - .1, zs, STEIN)
        blatt(m, R, schieben(x, bogenrund(2 * r, zs, zk + r)), tief, RAHMEN)
        i, g, unten = r - .09, tief + .015, zs + (.10 if art == 'fenster' else 1.05)
        for q in (-1, 1):
            a, b = sorted((x + q * .05, x + q * i))
            tafel(m, R, a, b, unten, zk - .2, g, GLAS)
            for c in () if schlicht else (a + .11, b - .11):
                tafel(mf, R, c - .012, c + .012, unten, zk - .2, g + .01, RAHMEN)
            for z in ((unten + zk - .2) / 2,) if schlicht else (unten + .14, (unten + zk - .2) / 2, zk - .34):
                tafel(mf, R, a, b, z - .012, z + .012, g + .01, RAHMEN)
            if art != 'fenster':
                tafel(mf, R, a + .1, b - .1, zs + .15, unten - .12, g, TUER)
        blatt(m, R, halbrund(x, zk + .03, i, 7), g, GLAS)
        if not schlicht:
            band(mf, R, halbrund(x, zk + .03, i * .42, 6), .035, g + .01, RAHMEN)
        for w in (45, 90, 135) if schlicht else (30, 60, 90, 120, 150):
            c, t = math.cos(math.radians(w)), math.sin(math.radians(w))
            band(mf, R, [(x + i * h * c, zk + .03 + i * h * t) for h in (0 if schlicht else .42, 1)], .03, g + .01, RAHMEN)

    def vorlage(s, x0, x1, z0=BODEN, zk=KAEMPFER, enden=(False, False)):
        """Pfeiler zwischen zwei Bögen mit Kämpferplatte; enden: Seiten, an denen die Vorlage frei endet"""
        tafel(s.m, s.R, x0, x1, z0, zk, VOR, STEIN)
        for x, rechts in ((x0, False), (x1, True)):
            if enden[rechts]:
                kante(s.m, s.R, x, 0, VOR, z0, zk, STEIN, rechts)
        kasten(s.m, s.R, x0 - .06, x1 + .06, -.12, VOR + .08, zk - .22, zk - .08, STEIN)
        if z0 == BODEN:
            kasten(s.mf, s.R, x0 - .03, x1 + .03, -.12, VOR + .04, zk - .38, zk - .22, STEIN)
            kasten(s.mf, s.R, x0 - .02, x1 + .02, -.12, VOR + .03, z0, z0 + .48, STEIN, unten=False)

    def luke(s, x, b, z0, z1, tief=-.16, n=0.):
        """Kleines rechteckiges Dachgeschossfenster"""
        u = rechteck(x, b, z0, z1)
        s.loecher.append(u)
        laibung(s.m, s.R, u, n, u, n + tief, SCHATTIG)
        blatt(s.m, s.R, u, n + tief, RAHMEN)
        for q in (-1, 1):
            tafel(s.m, s.R, *sorted((x + q * .03, x + q * (b / 2 - .06))), z0 + .06, z1 - .06, n + tief + .015, GLAS)

    def feld(s, x0, x1, z0, z1, n, tief=.035):
        """Vertieftes Feld in einer Fläche, die um n vorsteht"""
        u = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
        s.loecher.append(u)
        laibung(s.m, s.R, u, n, u, n - tief, SCHATTIG)
        blatt(s.m, s.R, u, n - tief, STEIN)

    def lisene(s, x0, x1, z0, z1, n=.06, frei=False):
        """Flacher Pfeiler von der Ecke x0 bis x1, ohne Ober- und Unterseite. An der Ecke trifft er den Pfeiler der anderen Wand,
        frei = dort steht keiner"""
        r = 1 if x1 > x0 else -1
        ecke = x0 if frei else x0 - r * n
        tafel(s.m, s.R, *sorted((ecke, x1)), z0, z1, n, STEIN)
        kante(s.m, s.R, x1, 0, n, z0, z1, STEIN, r > 0)
        if frei:
            kante(s.m, s.R, ecke, 0, n, z0, z1, STEIN, r < 0)


def umlauf(m, pfad, profil, farbe=STEIN, zu=False):
    """Gesims um die Ecken eines Baus, pfad in (a, n) gegen den Uhrzeigersinn"""
    profilzug(m, [ort(*p) for p in pfad], profil, farbe, zu)


# ---------------------------------------------------------------- Dächer
def falze(mf, p, q, oben, zahl):
    """Stehfalze auf einer Dachfläche: Traufe von p nach q, darüber der Linienzug oben von q zurück nach p"""
    p, q = np.array(p, float), np.array(q, float)
    e = (q - p) / np.linalg.norm(q - p)
    s = [0., *(((np.array(o) - p) @ e) for o in oben[::-1]), np.linalg.norm(q - p)]
    h = [p, *(np.array(o, float) for o in oben[::-1]), q]
    for i in range(1, zahl):
        x = s[-1] * i / zahl
        k = min(max(j for j in range(len(s)) if s[j] <= x + 1e-6), len(s) - 2)
        ende = h[k] + (h[k + 1] - h[k]) * (x - s[k]) / max(s[k + 1] - s[k], 1e-6)
        fuss = p + e * x
        if np.linalg.norm(ende - fuss) > .5:
            for a, b in ((e * .028, 0), (0, -e * .028)):  # zwei schräge Seiten
                g = [fuss + a, ende + a, ende + b, fuss + b]
                hoch = (0, 0, .05)
                mf.flaeche([g[0] + (hoch if np.all(a == 0) else 0), g[1] + (hoch if np.all(a == 0) else 0),
                            g[2] + (hoch if np.all(b == 0) else 0), g[3] + (hoch if np.all(b == 0) else 0)], BLECH)


def walmdach(m, mf, waende, first, traufe, wand_z, kopf, abstand):
    """Flaches Blechdach: waende = (a0, a1, n0, n1), first = (a, n hinten, n vorn, z), traufe = Profil von der Untersicht bis zum Blech,
    wand_z = Höhe der Untersicht an der Wand, kopf = Länge und Höhe der Sparrenköpfe darunter"""
    a0, a1, n0, n1 = waende
    af, nh, nv, zf = first
    ecken = lambda ue: [(a0 - ue, n0 - ue), (a1 + ue, n0 - ue), (a1 + ue, n1 + ue), (a0 - ue, n1 + ue)]
    (vor, z_vor), (ue, rand) = traufe[0], traufe[-1]
    innen, sicht, blech = ecken(0), ecken(vor), ecken(ue)
    h, v = (af, nh, zf), (af, nv, zf)
    oben = [[h], [v, h] if nv > nh else [h], [v], [h, v] if nv > nh else [v]]
    lang, hoch = kopf
    ende = wand_z + (z_vor - wand_z) * lang / vor
    for i in range(4):
        p, q, pi, qi = blech[i], blech[(i + 1) % 4], innen[i], innen[(i + 1) % 4]
        spitze = [punkt(*o) for o in oben[i]]
        m.flaeche([punkt(*p, rand), punkt(*q, rand), *spitze], BLECH)
        falze(mf, punkt(*p, rand), punkt(*q, rand), spitze, round(math.dist(p, q) / .6))
        m.flaeche([punkt(*sicht[(i + 1) % 4], z_vor), punkt(*sicht[i], z_vor), punkt(*pi, wand_z), punkt(*qi, wand_z)], LEIBHOLZ)
        laenge = math.dist(pi, qi)
        e = np.subtract(qi, pi) / laenge
        r = np.array((e[1], -e[0]))
        zahl = round(laenge / abstand)
        for k in range(zahl + 1):
            balken(m, np.array(pi) + e * (.14 + (laenge - .28) * k / zahl), r, e, lang, wand_z, ende, hoch)
        d = (r + e) / math.sqrt(2)  # Gratsparren an der Ecke
        balken(m, np.array(qi), d, np.array((-d[1], d[0])), lang * math.sqrt(2), wand_z, ende, hoch)
    umlauf(m, innen, traufe, RINNE, True)


def balken(m, fuss, r, e, lang, z_wand, z_ende, h, b=.075):
    """Sparrenkopf unter der Untersicht, die vordere Hälfte läuft schräg aus"""
    stelle = lambda s, q, z: punkt(*(fuss + r * s + e * q), z)
    unten = [(0, z_wand - h), (lang / 2, z_wand - h), (lang, z_ende - h * .45)]
    for q in (-b, b):
        f = [stelle(s, q, z) for s, z in [*unten, (lang, z_ende + .01), (0, z_wand + .01)]]
        m.flaeche(f if q < 0 else f[::-1], SPARREN)
    for (s0, z0), (s1, z1) in zip(unten, unten[1:]):
        m.flaeche([stelle(s0, -b, z0), stelle(s0, b, z0), stelle(s1, b, z1), stelle(s1, -b, z1)], SPARREN)
    m.flaeche([stelle(lang, -b, unten[2][1]), stelle(lang, b, unten[2][1]), stelle(lang, b, z_ende + .01), stelle(lang, -b, z_ende + .01)], SPARREN)


# ---------------------------------------------------------------- Bauteile des Bahnhofs
def mittelbau(m, mf):
    """Dreigeschossiger Block mit Walmdach. Alle Fensterachsen an den Fotos 04, 22, 24 und 26 gemessen."""
    a0, a1 = MITTELBAU
    R = stadt()
    w = Wand(m, mf, R)
    for x in (-5.28, 0, 5.28):
        w.arkade(x, 'tuer', .915, 1.24)
        for q in (-1, 1):
            w.vorlage(*sorted((x + q * .915, x + q * 1.24)), enden=(q < 0, q > 0))
    for x in (-5.28, -1.67, 0, 1.67, 5.28):
        w.fenster(x, 1.19, SOHLE, 12.81, .98 if abs(x) > 3 else .82)
        w.fenster(x, 1.06, 14.25, 16.47, .92 if abs(x) > 3 else .82)
    for x in (-5.28, -1.67, 1.67, 5.28):
        w.luke(x, 1.15, 18.42, 18.95)
    w.putz(-a1, -a0, BODEN, 19.22)
    for x0, x1 in ((-a1, -a1 + .95), (-a0, -a0 - .95)):
        w.lisene(x0, x1, DACHWAND, 18.24)
        kante(m, R, x0 + math.copysign(.06, x0), 0, .06, DACHWAND, 15.0, STEIN, x0 > 0)  # neben den Flügeln
    simsstueck(m, R, -a1, -a0, OBERGURT, STEIN)
    simsstueck(m, R, -a1, -a0, [(0, 14.07), (.09, 14.10), (.09, 14.18), (0, 14.21)], STEIN)
    lochwand(m, R, ring(0, 17.55, .61, 16), [ring(0, 17.55, .50, 16)], .03, STEIN)
    uhr(m, R, 0, 17.55, .47, .05, '#ECEBE3', '#2A2C30')
    for q in (-1, 1):  # Fallrohre im Winkel zu den Flügeln und an den Seiten, Foto 16 und 01
        x, y = (a1 + .26, 0) if q > 0 else (a0 - .26, 0)
        stange(m, punkt(x, .13, DACHWAND), punkt(x, .13, 15.0), .05, RINNE)
        x = a1 + .08 if q > 0 else a0 - .08
        stange(m, punkt(x, -1.1, 15.0), punkt(x, -1.1, 19.2), .05, RINNE)
    # Seiten über den Flügeln: drei Fensterpaare, von den Attiken halb verdeckt
    for wand, s in ((sued(a1), 1), (nord(a0), -1)):
        w = Wand(m, mf, wand)
        for d in (1.07, 4.62, 6.83):
            for q in (-1, 1):
                w.fenster(s * (HINTEN / 2 + q * d), 1.06, 14.25, 16.47, .84)
        x = sorted((s * HINTEN, 0))
        w.putz(*x, 13.4, 19.22)
        w.lisene(0, -s * .95, 13.4, 18.24)
        simsstueck(m, wand, *x, OBERGURT, STEIN)
    # Gleisseite: oben eins, zwei, eins, darunter drei Paare
    R = gleis(HINTEN)
    w = Wand(m, mf, R)
    for x in (-6.2, -4.75, -.85, .85, 4.75, 6.2):
        w.fenster(x, 1.05, SOHLE, SCHEITEL, .72)
    for x in (-5.4, -.85, .85, 5.4):
        w.fenster(x, 1.05, 14.25, 16.45, .80)
        w.luke(x, 1.15, 18.42, 18.95)
    for x in (-5.28, 0, 5.28):
        w.arkade(x, 'tuer', z0=BAHNSTEIG_Z, schlicht=True)
        for q in (-1, 1):
            w.vorlage(*sorted((x + q * BOGEN, x + q * 1.331)), z0=BAHNSTEIG_Z, enden=(q < 0, q > 0))
    w.putz(a0, a1, BAHNSTEIG_Z, 19.22)
    for x0, x1 in ((a0, a0 + .95), (a1, a1 - .95)):
        w.lisene(x0, x1, BAHNSTEIG_Z, 18.24, frei=True)
    simsstueck(m, R, a0, a1, GURT, STEIN)
    simsstueck(m, R, a0, a1, OBERGURT, STEIN)
    uhr(m, R, 0, 17.55, .47, .05, '#ECEBE3', '#2A2C30')
    walmdach(m, mf, (a0, a1, HINTEN, 0), (.03, HINTEN / 2, HINTEN / 2, 21.64), MITTELTRAUFE, 19.20, (.72, .17), .88)
    block(m, -8.3, -7.2, -13.5, -12.0, 19.5, 21.05, '#A58D78')
    block(m, -8.4, -7.1, -13.6, -11.9, 21.05, 21.17, GRANIT, boden=True)
    block(m, -5.1, -3.9, -11.1, -9.9, 20.2, 20.75, '#C9CCCB')
    tuermchen(m, .10, -9.58)
    # Kamin im Nordwesten, Lage und Höhe aus den Fotos 22 und 26 geschnitten, im Oberflächenmodell steht er an derselben Stelle
    block(m, -8.48, -7.40, -13.25, -12.45, 19.7, 21.62, '#5E5A56', deckel=False)
    block(m, -8.54, -7.34, -13.31, -12.39, 21.62, 21.87, '#6B655F', boden=True)


def tuermchen(m, a, n):
    """Offenes Glockentürmchen auf der Dachspitze, nach den Fotos 22, 24 und 26. Das Oberflächenmodell zeigt dort 24,1 m."""
    G, D = '#5A5F63', '#4C5155'
    s, h, p, z0, z1 = .76, .72, .15, 22.17, 24.08  # halbe Breite des Kastens und der Pfosten, Pfostenstärke, Kasten und Untersicht
    block(m, a - s, a + s, n - s, n + s, 21.2, z0, G)
    block(m, a - s - .04, a + s + .04, n - s - .04, n + s + .04, z0 - .10, z0 + .07, D, boden=True)
    for x in (-1, 1):
        for y in (-1, 1):
            block(m, *sorted((a + x * h, a + x * (h - p))), *sorted((n + y * h, n + y * (h - p))), z0 + .07, z1, G, deckel=False)
    for R in (Rahmen(ort(a, n + h), -U), Rahmen(ort(a, n - h), U), Rahmen(ort(a + h, n), V), Rahmen(ort(a - h, n), -V)):
        u, b = halbrund(0, 23.28, h - p, 8), h - p
        umriss = [(b, z1), (-b, z1), *u[::-1]]
        lochwand(m, R, umriss, [], -.03, G)
        lochwand(m, versetzt(Rahmen(R.o, -R.u), 0, .13), [(-x, z) for x, z in umriss[::-1]], [], 0, G)
        kette(m, R, u, -.03, -.13, D)
    x, y = ort(a, n)
    drehkoerper(m, x, y, [(.02, 23.82), (.10, 23.77), (.16, 23.47), (.26, 23.25), (.27, 23.19), (.02, 23.22)][::-1], 8, '#3E3A33')
    stange(m, (x, y, 23.8), (x, y, z1), .03, D)
    # Sehr flaches Zeltdach, seine Untersicht steigt von den Pfosten zur Kante an
    ue, ze, zs = 1.23, 24.32, 24.58
    e, i = [[(a - u, n - u), (a + u, n - u), (a + u, n + u), (a - u, n + u)] for u in (ue, h - .02)]
    for k in range(4):
        q, r = k, (k + 1) % 4
        m.flaeche([punkt(*e[q], ze), punkt(*e[r], ze), punkt(a, n, zs)], '#8E8076')
        m.flaeche([punkt(*e[r], ze - .05), punkt(*e[q], ze - .05), punkt(*i[q], z1), punkt(*i[r], z1)], D)
    m.flaeche([punkt(*q, z1) for q in i[::-1]], D)
    umlauf(m, e, [(0, ze - .05), (.02, ze - .04), (.02, ze - .005), (0, ze)], '#6B625C', True)
    stange(m, (x, y, zs - .05), (x, y, 24.86), .04, D)
    stange(m, (x, y, 24.8), (x, y, 26.50), .022, D)
    kugel(m, x, y, 26.10, .085, GOLD, 8, 4)


def fluegel(m, mf, seite):
    """Zweigeschossiger Flügel mit 13 Achsen, hohe Bögen unten, Attika mit einem Feld je Achse. seite: 1 = Süden, -1 = Norden"""
    lage = SUEDFLUEGEL if seite > 0 else NORDFLUEGEL
    innen, aussen = (MITTELBAU[1], SUEDKOPF[0]) if seite > 0 else (MITTELBAU[0], NORDKOPF[1])
    halb = abs(lage[1]) / 2
    for hinten in (False, True):
        R, v = (gleis(HINTEN), 1) if hinten else (stadt(), -1)
        z0 = BAHNSTEIG_Z if hinten else BODEN
        w = Wand(m, mf, R)
        for k, a in enumerate(achsen(lage)):
            tuer = k in ((1, 4, 8, 11) if hinten else (1, 4, 7, 9, 12))  # auf der Stadtseite nach den Fotos 01 und 14
            w.arkade(v * a, 'tuer' if tuer else 'fenster', ra=halb, z0=z0, schlicht=hinten)
            w.fenster(v * a, 1.05, SOHLE, SCHEITEL, .92)
        for k, a in enumerate(pfeiler(lage)):
            x0, x1, frei = v * a - halb + BOGEN, v * a + halb - BOGEN, (False, False)
            if k in (0, 13):  # halbe Vorlage am Mittelbau und an der Endwand
                links, rand = (v * seite > 0) == (k == 0), v * (innen if k == 0 else seite * ENDWAND)
                x0, x1, frei = (rand, x1, (True, False)) if links else (x0, rand, (False, True))
            w.vorlage(x0, x1, z0, enden=frei)
        x = sorted((v * innen, v * aussen))
        w.putz(*x, KAEMPFER, 14.0)
        rest = sorted((v * seite * ENDWAND, v * aussen))
        tafel(m, R, *rest, z0, KAEMPFER, 0, PUTZ)
        simsstueck(m, R, *x, GURT, STEIN)
        if hinten:  # zum Gleis nur ein schlichtes Traufgesims
            tafel(m, R, *x, 14.1, 14.72, 0, PUTZ)
            simsstueck(m, R, *x, [(0, 14.60), (.10, 14.64), (.22, 14.74), (.24, 14.86), (-.1, 14.92)], STEIN, BLECH)
            m.flaeche([R.p(x[1], -.1, 14.4), R.p(x[0], -.1, 14.4), R.p(x[0], -.1, 14.92), R.p(x[1], -.1, 14.92)], ANSCHLUSS)
            continue
        w = Wand(m, mf, R)
        for a in achsen(lage):
            w.feld(v * a - halb + .16, v * a + halb - .16, 14.34, 14.86, .05)
        w.putz(*x, 14.17, 14.95, STEIN, .05)
        kante(m, R, x[0], 0, .05, 14.17, 14.95, STEIN, False)
        kante(m, R, x[1], 0, .05, 14.17, 14.95, STEIN, True)
        simsstueck(m, R, *x, [(.05, 14.93), (.10, 14.96), (.12, 15.03), (.12, ATTIKA), (-.34, ATTIKA + .03)], STEIN, ANSCHLUSS)
        m.flaeche([R.p(x[1], -.34, 14.9), R.p(x[0], -.34, 14.9), R.p(x[0], -.34, ATTIKA + .03), R.p(x[1], -.34, ATTIKA + .03)], ANSCHLUSS)
    # Dach fällt von beiden Seiten zu einer Rinne in der Mitte
    a0, a1 = sorted((innen, aussen))
    vorn, mitte, hinten = (15.03, 13.87, 14.90) if seite < 0 else (14.88, 13.72, 14.62)
    for p, q in (((-.34, vorn), (-7.95, mitte)), ((HINTEN, hinten), (-7.95, mitte))):
        f = [punkt(a0, *p), punkt(a1, *p), punkt(a1, *q), punkt(a0, *q)]
        m.flaeche(f if p[0] < q[0] else f[::-1], BLECH)
        falze(mf, *((f[0], f[1], f[2:]) if p[0] < q[0] else (f[1], f[0], [f[3], f[2]])), 58)


def dachaufbauten(m, mf):
    """Aufbau am Südflügel, Lüfter, Kamine und Luken nach dem Luftbild"""
    block(m, 34.93, 44.80, -12.94, -5.66, 13.6, 15.40, '#8D8478')
    block(m, 34.80, 44.80, -13.05, -5.55, 15.28, 15.44, BLECH, boden=True)
    block(m, 35.0, 44.80, -12.85, -5.75, 15.44, 15.47, KIES)
    for a in (37.0, 39.4, 41.8):
        x, y = ort(a, -9.3)
        drehkoerper(m, x, y, [(.62, 15.4), (.62, 15.62), (.46, 15.82), (.2, 15.92), (0, 15.94)], 8, WEISSDACH[:7])
    for a, n, b, t, h in ((-28.7, -12.3, 2.4, 1.7, .75), (-26.0, -10.0, 1.3, 1.6, .7), (16.8, -7.4, 2.2, 1.3, .7), (15.4, -12.6, 1.1, 2.2, .8),
                          (15.5, -15.6, 1.0, 1.0, .9), (25.4, -10.2, 1.3, 1.4, .6), (29.9, -5.4, 1.0, 3.6, .9)):
        z = 13.85 + .085 * abs(n + 7.95)
        block(m, a - b / 2, a + b / 2, n - t / 2, n + t / 2, z - .1, z + h, '#C9CCCB')
    # Lüfterhaube hinter der Attika, auf den Fotos 12, 14 und 22 das Einzige über dem Südflügel. Lage aus 14 und 22 geschnitten.
    a, n = 29.96, -3.6
    block(m, a - .32, a + .32, n - .32, n + .32, 14.0, 15.6, '#7E868A', deckel=False)
    ringe = [[(a - r, n - r, z), (a + r, n - r, z), (a + r, n + r, z), (a - r, n + r, z)] for r, z in ((.42, 15.55), (.60, 15.92), (.50, 16.14))]
    m.flaeche([punkt(*p) for p in ringe[0][::-1]], '#7E868A')
    for u, o in zip(ringe, ringe[1:]):
        for i in range(4):
            m.flaeche([punkt(*p) for p in (u[i], u[(i + 1) % 4], o[(i + 1) % 4], o[i])], '#A3ABAE')
    m.flaeche([punkt(*p) for p in ringe[2]], '#A3ABAE')


def kopfbau(m, mf, seite):
    """Kopfbau mit drei Achsen zur Stadt. seite: 1 = Süden, -1 = Norden"""
    a0, a1 = SUEDKOPF if seite > 0 else NORDKOPF
    c, innen, aussen = (a0 + a1) / 2, *((a0, a1) if seite > 0 else (a1, a0))
    achse = 3.365
    # Stadtseite
    R = stadt(VORN)
    w = Wand(m, mf, R)
    for x in (-c - achse, -c, -c + achse):
        w.fenster(x, 1.35, 4.47, 7.47, 1.05)
        w.fenster(x, 1.05, 10.40, 12.74, .915)
        kasten(m, R, x - .62, x + .62, 0, .05, 9.30, 10.16, STEIN)
        band(mf, R, rechteck(x, 1.0, 9.42, 10.02), .035, .06, SCHATTIG, True)
    w.putz(-a1, -a0, FUSS, 14.12)
    ecken(w, -a1, -a0)
    attika(m, mf, R, -a1, -a0, [-c - achse, -c, -c + achse])
    # Seiten: innen über der Vorhalle zwei Achsen, außen acht über dem Nachbarhaus
    for a, dort in ((innen, False), (aussen, True)):
        nach_sueden = (a == a1)
        R, v = (sued(a), 1) if nach_sueden else (nord(a), -1)
        w = Wand(m, mf, R)
        ns = [3.8 - 3 * k for k in range(8)] if dort else [4.07, 1.16]
        for n in ns:
            w.fenster(v * n, 1.05, 10.40, 12.74, .915)
        if dort:
            w.putz(*sorted((v * HINTEN, v * VORN)), FUSS, 14.12)
        else:
            w.putz(*sorted((0, v * VORN)), FUSS, 14.12)
            tafel(m, R, *sorted((v * HINTEN, 0)), 13.4, 14.12, 0, PUTZ)
        w.lisene(v * VORN, v * (VORN - .94), FUSS, 14.1)
        if dort:
            w.lisene(v * HINTEN, v * (HINTEN + .94), FUSS, 14.1)
        attika(m, mf, R, *sorted((v * HINTEN, v * VORN)), [v * n for n in (ns if dort else [4.07, 1.16, -2.2, -5.2, -8.2, -11.2, -14.2, -17.2])])
    # Gleisseite
    R = gleis(HINTEN)
    w = Wand(m, mf, R)
    for x in (c - achse, c, c + achse):
        w.fenster(x, 1.35, BAHNSTEIG_Z + 1.1, 7.30, 1.05)
        w.fenster(x, 1.05, 10.40, 12.74, .915)
    w.putz(a0, a1, FUSS, 14.12)
    ecken(w, a0, a1, (seite > 0, seite < 0))
    attika(m, mf, R, a0, a1, [c - achse, c, c + achse])
    # Gesimse laufen außen herum, über dem Dach des Flügels nur die oberen
    rund = [(innen, 0), (innen, VORN), (aussen, VORN), (aussen, HINTEN), (innen, HINTEN)][::-seite]
    ganz = [(a0, HINTEN), (a1, HINTEN), (a1, VORN), (a0, VORN)]
    umlauf(m, rund, [(0, 9.20), (.07, 9.22), (.08, 9.31), (.17, 9.37), (.17, 9.43), (0, 9.48)])
    umlauf(m, rund, [(0, 10.12), (.07, 10.15), (.07, 10.22), (.16, 10.28), (.16, 10.34), (0, 10.39)])
    umlauf(m, rund, [(.17, FUSS), (.17, 3.40), (.09, 3.55), (.09, 4.32), (.15, 4.35), (.15, 4.44), (0, 4.47)], SCHATTIG)
    umlauf(m, ganz, [(0, 14.08), (.08, 14.10), (.08, 14.16), (.15, 14.20), (.15, 14.25), (0, 14.28)], zu=True)
    umlauf(m, ganz, [(.05, 15.07), (.11, 15.10), (.12, 15.15), (.18, 15.18), (.18, 15.23), (0, 15.27)], zu=True)
    umlauf(m, ganz, [(0, 15.25), (0, 15.58)], PUTZ, zu=True)
    nh, nv, zf = ((-13.75, .33, 17.85) if seite > 0 else (-13.63, .18, 17.77))
    walmdach(m, mf, (a0, a1, HINTEN, VORN), (c, nh, nv, zf), KOPFTRAUFE, 15.56, (.57, .15), .87)
    if seite > 0:
        block(m, 45.2, 47.7, -6.3, -3.4, 15.9, 17.02, ANSCHLUSS)
    else:
        block(m, -49.4, -47.0, -14.0, -12.5, 16.4, 18.75, '#A58D78')
        block(m, -49.5, -46.9, -14.1, -12.4, 18.75, 18.88, GRANIT, boden=True)
        block(m, -47.9, -45.7, .9, 1.7, 16.2, 16.95, '#C9CCCB')


def ecken(w, x0, x1, frei=(False, False)):
    w.lisene(x0, x0 + .94, FUSS, 14.1, frei=frei[0])
    w.lisene(x1, x1 - .94, FUSS, 14.1, frei=frei[1])


def attika(m, mf, R, x0, x1, fenster):
    """Heller Streifen unter dem Dach: kleine Fenster, dazwischen vertiefte Felder"""
    w = Wand(m, mf, R)
    for x in fenster:
        w.luke(x, .68, 14.28, 15.01, n=.05)
    raender = [x0 + .98, *sorted(q for x in fenster for q in (x - .44, x + .44)), x1 - .98]
    for p, q in zip(raender[::2], raender[1::2]):
        if q - p > .5:
            w.feld(p + .08, q - .08, 14.42, 14.92, .05)
    w.putz(x0 - .05, x1 + .05, 14.22, 15.10, STEIN, .05)  # an den Ecken treffen sich die Streifen


def vorhalle(m, mf, mt):
    """Pultdach auf gusseisernen Säulen vor der ganzen Stadtseite, an beiden Enden geschlossen. mt nimmt die sichtbaren Stufen auf."""
    n0, n1 = NORDKOPF[1], SUEDKOPF[0]
    R, kante_n = stadt(), 5.16
    # Boden, darunter eine schiefe Ebene für alle, die laufen, darüber die sichtbaren Stufen
    block_oben = lambda netz, a0, a1, p0, p1, z, farbe: netz.flaeche([punkt(a0, p0, z), punkt(a1, p0, z), punkt(a1, p1, z), punkt(a0, p1, z)], farbe)
    block_oben(m, n0, n1, -.35, 5.0, BODEN, GRANIT)  # bis hinter die Türblätter, sonst haben die Nischen keinen Boden
    m.flaeche([punkt(n0, 5.0, BODEN), punkt(n1, 5.0, BODEN), punkt(n1, 6.62, BODEN - .81), punkt(n0, 6.62, BODEN - .81)], STUFE)
    block_oben(mt, n0, n1, 5.0, 5.35, BODEN + .004, GRANIT)
    for k in range(3):
        p, z = 5.35 + .35 * k, BODEN - .17 * k
        tafel(mt, stadt(p), -n1, -n0, z - .17 if k < 2 else FUSS, z, 0, STUFE)
        if k < 2:
            block_oben(mt, n0, n1, p, p + .35, z - .17, GRANIT)
    # Bretterdecke auf Balken von jeder Säule zur Wand, dazwischen zwei schwächere
    m.flaeche([punkt(n0, 0, DECKE), punkt(n0, 4.8, DECKE), punkt(n1, 4.8, DECKE), punkt(n1, 0, DECKE)], '#CBBD9C')
    stellen = sorted([*pfeiler(SUEDFLUEGEL)[:13], *pfeiler(NORDFLUEGEL)[:13], *(q * a for a in (1.17, 4.03, 6.39) for q in (-1, 1))])
    for a in stellen:
        deckenbalken(m, a, .11, BALKEN)
        saeule(m, *ort(a, 4.80))
        konsole(m, R, -a)
    for a, b in zip([n0, *stellen], [*stellen, n1]):
        for k in (1, 2):
            deckenbalken(mf, a + (b - a) * k / 3, .055, DECKE - .13)
    for a in (5.21, 15.76, 26.29, 36.83):  # nach den Fotos 01, 14 und 25 in jedem vierten Feld
        laterne(mf, a, 2.4)
        laterne(mf, -a, 2.4)
    # Blende mit Gesims, Rinne und Dach
    B = stadt(4.94)
    simsstueck(m, B, -n1, -n0, [(-.26, 8.94), (.02, 8.94), (.02, 9.10), (.06, 9.14), (.06, 9.25), (.13, 9.32), (.17, 9.42), (.17, 9.45), (-.1, 9.46)], STEIN)
    m.flaeche([B.p(-n0, -.26, 8.94), B.p(-n1, -.26, 8.94), B.p(-n1, -.26, DECKE), B.p(-n0, -.26, DECKE)], STEIN)
    for a0, a1, farbe in ((n0, -11.82, BLECH_ALT), (-11.82, 11.81, KUPFER_NEU), (11.81, n1, BLECH_ALT)):  # über dem Mittelbau 2023 erneuert
        m.flaeche([punkt(a0, kante_n, DACHKANTE), punkt(a0, 0, DACHWAND), punkt(a1, 0, DACHWAND), punkt(a1, kante_n, DACHKANTE)], farbe)
        tafel(m, stadt(kante_n), -a1, -a0, DACHKANTE - .06, DACHKANTE, 0, farbe)
        m.flaeche([punkt(a0, 4.8, DACHKANTE - .06), punkt(a0, kante_n, DACHKANTE - .06), punkt(a1, kante_n, DACHKANTE - .06), punkt(a1, 4.8, DACHKANTE - .06)], RINNE)
        zahl = round((a1 - a0) / .62)
        for i in range(zahl):
            a = a0 + (a1 - a0) * (i + .5) / zahl
            falz(mf, punkt(a, kante_n, DACHKANTE), punkt(a, 0, DACHWAND), farbe)
    tafel(m, R, -n1, -n0, DACHWAND - .02, SOHLE, .065, ANSCHLUSS)
    m.flaeche([R.p(-n1, .065, SOHLE), R.p(-n0, .065, SOHLE), R.p(-n0, 0, SOHLE), R.p(-n1, 0, SOHLE)], ANSCHLUSS)
    # Enden: das Erdgeschoss springt bis zur Säulenreihe vor, zwei Bögen öffnen sich zur Vorhalle
    for seite in (1, -1):
        lage = SUEDFLUEGEL if seite > 0 else NORDFLUEGEL
        a = seite * ENDWAND
        ende = n1 if seite > 0 else n0
        hoch = [(0, DACHWAND), (kante_n, DACHKANTE)]  # Blechanschluss, wo das Dach auf den Kopfbau trifft
        f = [punkt(ende - seite * .012, n, z + h) for h, zug in ((0, hoch), (.12, hoch[::-1])) for n, z in zug]
        m.flaeche(f if seite < 0 else f[::-1], ANSCHLUSS)
        tafel(m, stadt(4.94), *sorted((-a, -ende)), FUSS, 8.94, 0, PUTZ)
        S, v = (nord(a), -1) if seite > 0 else (sued(a), 1)
        w = Wand(m, mf, S)
        w.arkade(v * 1.24, 'tuer', .88, 1.23)
        w.arkade(v * 3.70, 'fenster', .88, 1.23)
        w.putz(*sorted((0, v * 4.94)), KAEMPFER, DECKE)
        for x0, x1 in ((0, .36), (2.12, 2.82), (4.58, 4.94)):
            w.vorlage(*sorted((v * x0, v * x1)), enden=(v < 0 and x1 > 4.9, v > 0 and x1 > 4.9))
        # gusseiserne Geländer in den vier äußeren Feldern
        for k in range(9, 13):
            gelaender(m, mf, lage[0] + k * lage[1], lage[0] + (k + 1) * lage[1])


def falz(mf, p, q, farbe):
    """Stehfalz: zwei schräge Seiten"""
    p, q = np.array(p, float), np.array(q, float)
    s = np.cross(q - p, (0, 0, 1))
    s = s / np.linalg.norm(s) * .03
    hoch = np.array((0, 0, .05))
    mf.flaeche([p + s, q + s, q + hoch, p + hoch], farbe)
    mf.flaeche([q - s, p - s, p + hoch, q + hoch], farbe)


def saeule(m, x, y):
    """Säule aus Gusseisen: achteckiger Sockel, schlanker Schaft, Ringkapitell und Block unter der Blende"""
    drehkoerper(m, x, y, [(.125, BODEN), (.125, BODEN + .85), (.145, BODEN + .88), (.145, BODEN + .95), (.105, BODEN + .99)], 8, SAEULE, math.pi / 8 + W0)
    drehkoerper(m, x, y, [(.105, BODEN + .98), (.095, 8.34), (.20, 8.51), (.225, 8.54), (.225, 8.59), (.175, 8.62), (.175, 8.95)], 16, SAEULE)


def deckenbalken(m, a, halb, z):
    """Balken unter der Decke der Vorhalle, nur die drei sichtbaren Seiten"""
    p = lambda q, n, h: punkt(a + q * halb, n, h)
    m.flaeche([p(-1, 0, z), p(-1, 4.7, z), p(1, 4.7, z), p(1, 0, z)], BRETT)
    for q in (-1, 1):
        m.flaeche([p(q, 0, z), p(q, 4.7, z), p(q, 4.7, DECKE), p(q, 0, DECKE)][::q], BRETT)


def laterne(m, a, n):
    """Sechseckige Laterne mit Kupferhaube an einer Stange"""
    x, y = ort(a, n)
    stange(m, (x, y, 7.5), (x, y, BALKEN + .1), .012, SAEULE)
    kupfer = '#6E5140'
    drehkoerper(m, x, y, [(0, 6.78), (.17, 6.86), (.20, 6.92), (.17, 6.93), (.20, 7.30), (.25, 7.31), (.13, 7.42), (.10, 7.49), (0, 7.56)], 6, kupfer,
                cols=[kupfer, kupfer, kupfer, '#D8CFB4', kupfer, kupfer, kupfer, kupfer])


def konsole(m, R, x):
    """Kleine dunkle Konsole unter jedem Balken"""
    p = R.p
    f = [(0, 8.58), (.10, 8.62), (.12, 8.74), (.34, 8.88), (.34, BALKEN), (0, BALKEN)]
    for s in (-1, 1):
        for t in ((0, 1, 2), (0, 2, 5), (2, 3, 4), (2, 4, 5)):
            q = [p(x + s * .07, *f[i]) for i in t]
            m.flaeche(q[::-1] if s > 0 else q, SAEULE)
    for (n0, z0), (n1, z1) in zip(f[:4], f[1:5]):
        m.flaeche([p(x - .07, n0, z0), p(x + .07, n0, z0), p(x + .07, n1, z1), p(x - .07, n1, z1)], SAEULE)


def gelaender(m, mf, a0, a1):
    """Brüstungsgitter zwischen zwei Säulen, die Holme mit Kollision, die Füllung nur aus der Nähe"""
    a0, a1 = sorted((a0, a1))
    a0, a1 = a0 + .12, a1 - .12
    for z, r in ((BODEN + .08, .028), (BODEN + .74, .018), (BODEN + .92, .032)):
        stange(m, punkt(a0, 4.8, z), punkt(a1, 4.8, z), r, SAEULE)
    zahl = 6
    w = (a1 - a0) / zahl
    for i in range(zahl + 1):
        stange(mf, punkt(a0 + i * w, 4.8, BODEN + .08), punkt(a0 + i * w, 4.8, BODEN + .92), .014, SAEULE)
    for R in (stadt(4.8), gleis(4.8)):
        s = -1 if R.u @ np.array((*U, 0)) < 0 else 1
        for i in range(zahl):
            c = s * (a0 + (i + .5) * w)
            band(mf, R, ring(c, BODEN + .50, w * .36, 8), .025, .004, SAEULE, True)
            for q in (-1, 1):
                band(mf, R, [(c - q * w / 2, BODEN + .50 - .40), (c, BODEN + .50 - w * .36 * 1), (c + q * w / 2, BODEN + .50 - .40)][:2], .022, .004, SAEULE)
                band(mf, R, [(c - q * w / 2, BODEN + .50 + .40), (c, BODEN + .50 + w * .36)], .022, .004, SAEULE)


# ---------------------------------------------------------------- Bahnsteige
# Lage und Höhe der Inseldächer nach dem amtlichen Modell (nördliches und südliches Ende, hinten und vorn, z), Art und Stand nach
# dem Luftbild vom Mai 2026: in der Mitte neue weiße Dächer, an den Enden alte. Bahnsteig 3 hat die alten verloren, Bahnsteig 5
# fehlt im amtlichen Modell und ist nach dem Luftbild gesetzt. Die letzte Zahl schiebt die Stützen an den Bänken aus OpenStreetMap vorbei.
NEUE_DAECHER = [
    (-39.4, 47.6, -46.2, -38.1, 8.36, ((-27.5, -17.5), (-15.5, -6.5), (6.0, 14.0), (15.5, 20.2), (22.0, 30.0))),
    (-30.9, 47.7, -61.1, -53.4, 8.35, ((-27.5, -17.5), (-15.5, -6.5), (6.0, 14.0), (15.5, 20.2), (22.0, 30.0)), -1.0),
    (-39.3, 47.7, -77.0, -69.0, 8.30, ((-27.5, -17.5), (-15.5, -6.5), (6.0, 14.0), (15.5, 20.2), (22.0, 30.0)), -1.5),
    (-39.4, 48.0, -92.1, -84.4, 8.36, ((-27.5, -17.5), (-15.5, -6.5), (6.0, 14.0), (15.5, 20.2), (22.0, 30.0)), -1.0),
    (-52.0, 73.7, -109.3, -101.2, 8.35, ((-48.0, -42.2), (-40.0, -34.0), (-30.0, -21.5), (-4.0, 4.0), (17.0, 23.0), (28.0, 32.5), (34.5, 42.0), (44.0, 51.0), (60.0, 70.0)), -1.3),
]
ALTE_DAECHER = [
    (-143.4, -103.4, -45.9, -37.8, 7.2), (-95.4, -39.5, -46.1, -37.9, 7.2), (47.7, 98.6, -46.3, -38.2, 7.1), (106.4, 118.6, -46.0, -38.1, 7.1),
    (-143.3, -103.3, -61.1, -53.2, 7.1), (-96.0, -31.0, -61.1, -53.3, 7.1), (47.8, 118.6, -61.3, -53.5, 7.1),
    (-143.4, -103.4, -77.0, -69.1, 7.1),
    (-132.5, -104.9, -92.1, -84.5, 7.1), (-95.5, -39.5, -92.1, -84.4, 7.1), (48.1, 79.0, -92.1, -84.3, 7.0),
]


def dachplatte(m, a0, a1, n0, n1, z0, z1, dick, oben, unten, rand):
    """Ebene Dachfläche mit der Höhe z0 bei n0 und z1 bei n1"""
    p = lambda a, n, h=0.: punkt(a, n, (z0 if n == n0 else z1) + h)
    e = [(a0, n0), (a1, n0), (a1, n1), (a0, n1)]
    m.flaeche([p(*q) for q in e], oben, uv=e)
    m.flaeche([p(*q, -dick) for q in e[::-1]], unten)
    for q, r in zip(e, e[1:] + e[:1]):
        m.flaeche([p(*q, -dick), p(*r, -dick), p(*r), p(*q)], rand)


def neues_dach(m, a0, a1, n0, n1, z, glas, schub=0., reihen=None, feld=8.7):
    """Weißes Dach von 2023: zu den Kanten leicht ansteigend, in der Mitte ein erhöhter Streifen mit Glasfeldern, darunter zwei
    Längsträger auf schlanken Kastenstützen mit kurzen Kragarmen"""
    c, tief, d = (n0 + n1) / 2, z - .09, .34
    reihen = reihen or (c - 1.9, c + 1.9)
    dachplatte(m, a0, a1, n0, c, z, tief, d, WEISSDACH, WELLBLECH, STAHL)
    dachplatte(m, a0, a1, c, n1, tief, z, d, WEISSDACH, WELLBLECH, STAHL)
    def liegend(x0, x1, y0, y1, h, farbe, f=1):
        e = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)][::f]
        m.flaeche([punkt(*q, h) for q in e], farbe, uv=[(x - x0, y - y0) for x, y in e] if farbe == DACHGLAS else e)
    block(m, a0 + .4, a1 - .4, c - 1.35, c + 1.35, tief - .02, tief + .06, WEISSDACH[:7], deckel=False)
    liegend(a0 + .4, a1 - .4, c - 1.35, c + 1.35, tief + .06, WEISSDACH)
    for g0, g1 in glas:
        block(m, g0 - .07, g1 + .07, c - 1.17, c + 1.17, tief + .05, tief + .13, STAHL, deckel=False)
        liegend(g0 - .07, g1 + .07, c - 1.17, c + 1.17, tief + .13, STAHL)
        liegend(g0, g1, c - 1.1, c + 1.1, tief + .135, DACHGLAS)
        liegend(g0, g1, c - 1.1, c + 1.1, tief - d - .012, DACHGLAS, -1)
    zahl = round((a1 - a0) / feld)
    unten = tief - d
    for n in reihen:
        block(m, a0 + .5, a1 - .5, n - .11, n + .11, unten - .30, unten + .08, STAHL, boden=True, deckel=False)
        aussen = n0 + .35 if n < c else n1 - .35
        for i in range(zahl):
            a = a0 + (a1 - a0) * (i + .5) / zahl + schub
            block(m, a - .13, a + .13, n - .13, n + .13, FUSS, unten - .28, STAHL, deckel=False)
            for q in (-1, 1):  # Kragarm bis zur Dachkante, außen flacher
                f = [punkt(a + q * .07, n, unten - .30), punkt(a + q * .07, aussen, unten), punkt(a + q * .07, aussen, unten + .17), punkt(a + q * .07, n, unten + .11)]
                m.flaeche(f if (aussen > n) == (q > 0) else f[::-1], STAHL)
            for u, o, r in ((n, aussen, -.30), (aussen, aussen, .17)):  # Unterseite und Spitze
                f = [punkt(a - .07, u, unten + min(r, 0)), punkt(a + .07, u, unten + min(r, 0)), punkt(a + .07, o, unten + max(r, 0)), punkt(a - .07, o, unten + max(r, 0))]
                m.flaeche(f if aussen < n else f[::-1], STAHL)


def altes_dach(m, a0, a1, n0, n1, z, reihen=None, farbe='#A89C92', feld=8.):
    """Dünnes altes Dach mit Kiesbelag auf zwei Reihen Stahlstützen"""
    c = (n0 + n1) / 2
    dachplatte(m, a0, a1, n0, n1, z, z, .26, farbe + '01', '#9B958A', '#6A6762')
    zahl = max(2, round((a1 - a0) / feld))
    for n in reihen or (c - 1.8, c + 1.8):
        block(m, a0 + .2, a1 - .2, n - .09, n + .09, z - .52, z - .25, '#59615F', boden=True, deckel=False)
        for i in range(zahl):
            a = a0 + (a1 - a0) * (i + .5) / zahl
            block(m, a - .10, a + .10, n - .10, n + .10, FUSS, z - .5, '#59615F', deckel=False)


def umrisse():
    """Bahnsteige aus gleise.json im Achsenkreuz des Baus: [[(a, n), ...], ...]"""
    daten = json.loads((Path(__file__).parent.parent / 'assets/stadt/gleise.json').read_text('utf8'))
    return [[(float((np.array(p) - MITTE) @ U), float((np.array(p) - MITTE) @ V)) for p in b['umriss']] for b in daten['bahnsteige']]


def breite(ring, a):
    """Von wo bis wo ein Bahnsteig an der Stelle a reicht: [(n0, n1), ...]"""
    n = sorted(n0 + (n1 - n0) * (a - a0) / (a1 - a0) for (a0, n0), (a1, n1) in zip(ring, ring[1:] + ring[:1]) if (a0 <= a) != (a1 <= a))
    return list(zip(n[::2], n[1::2]))


def ueber(ringe, a0, a1, n0, n1):
    """Dachkanten so weit zurücknehmen, dass sie nicht über den Bahnsteig hinausragen, sonst streifen sie die Züge"""
    for i in range(33):
        a = a0 + (a1 - a0) * i / 32
        steige = [s for r in ringe for s in breite(r, a) if s[0] < (n0 + n1) / 2 < s[1]]
        for s in steige:
            n0, n1 = max(n0, s[0] + .16), min(n1, s[1] - .16)
    return a0, a1, n0, n1


def leuchte(m, a, n, z):
    """Schlanker Mast mit zwei flachen Leuchten quer zum Bahnsteig"""
    block(m, a - .16, a + .16, n - .16, n + .16, z - .3, z + .06, '#8E8B84', boden=False)
    block(m, a - .045, a + .045, n - .045, n + .045, z, z + 5.1, '#6F7678', deckel=False)
    block(m, a - .03, a + .03, n - 1.25, n + 1.25, z + 5.06, z + 5.12, '#6F7678', boden=True)
    for q in (-1, 1):
        block(m, a - .13, a + .13, *sorted((n + q * .55, n + q * 1.3)), z + 5.0, z + 5.08, '#E9ECEA', boden=True)


def bahnsteige(m):
    """Dächer über den Bahnsteigen und Leuchten, wo keines ist. Die Bahnsteige selbst baut platforms.gd aus gleise.json."""
    ringe = umrisse()
    daecher = []
    for art, liste in ((neues_dach, NEUE_DAECHER), (altes_dach, ALTE_DAECHER)):
        for d in liste:
            daecher.append(ueber(ringe, *d[:4]))
            art(m, *daecher[-1], *d[4:])
    for ring in ringe:
        von, bis = min(a for a, _ in ring), max(a for a, _ in ring)
        mitte = sum(n for _, n in ring) / len(ring)
        haus = mitte > -35  # dort stehen die Leuchten vor dem Gebäude im Weg, nur die freien Enden bekommen welche
        for i in range(int((bis - von - 12) // 22) + 1):
            a = von + 8 + i * 22
            if haus and -92 < a < 86 or any(d[0] - 3 < a < d[1] + 3 and d[2] - 3 < mitte < d[3] + 3 for d in daecher):
                continue
            n0, n1 = max(breite(ring, a), key=lambda s: s[1] - s[0])
            if n1 - n0 > 4.5:
                leuchte(m, a, (n0 + n1) / 2, 3.45)
    # Hausbahnsteig: neues Dach vor den Flügeln, an beiden Enden das alte in zwei Höhen
    vorn = ueber(ringe, -89.8, 83.0, -31.0, -19.5)[2]
    neues_dach(m, -37.2, 35.1, vorn, -19.62, 8.45, ((-32.9, -24.6), (-22.9, -15.8), (-3.6, 4.2), (16.3, 23.3), (25.0, 30.2)), -.2, (-28.6, -22.4))
    for a0, a1, n1, z1 in ((-55.8, -37.3, -19.38, 9.1), (35.2, 71.0, -19.36, 9.1), (71.0, 83.0, -22.72, 8.9)):
        dachplatte(m, a0, a1, -27.0, n1, 8.6, z1, .30, '#A39A8F01', '#9B958A', '#6A6762')
        dachplatte(m, a0, a1, vorn, -27.0, 7.5, 7.1, .24, '#A39A8F01', '#9B958A', '#6A6762')
        block(m, a0, a1, -27.02, -26.98, 7.05, 8.35, '#8D877C', boden=True, deckel=False)
    dachplatte(m, -89.8, -55.8, max(vorn, -30.3), -26.2, 7.5, 7.1, .24, '#8F8A8401', '#9B958A', '#6A6762')
    hof = [(-57.6, -19.4), (-60, -16.9), (-60, -16.4), (-78.2, -16.4), (-78.2, -19.7), (-75.1, -22.6), (-74.3, -21.6), (-63.4, -21.6), (-61.9, -23.2),
           (-58.2, -23.2), (-55.8, -25.5), (-55.8, -19.4)]
    for z, unten in ((7.5, False), (7.2, True)):
        platte(m, [ort(*p) for p in hof], z, '#9B958A' if unten else '#8F8A84', unten)
    for p, q in zip(hof, hof[1:] + hof[:1]):
        m.flaeche([punkt(*p, 7.2), punkt(*q, 7.2), punkt(*q, 7.5), punkt(*p, 7.5)], '#6A6762')
    for a0, a1 in ((-89.8, -37.6), (35.6, 83.0)):
        zahl = round((a1 - a0) / 5.3)
        for i in range(zahl):
            a = a0 + (a1 - a0) * (i + .5) / zahl
            block(m, a - .10, a + .10, -27.1, -26.9, FUSS, 7.0, '#59615F', deckel=False)


def hauptbahnhof():
    m, mb, mf, mt = Netz(), Netz(), Fein(), Netz()
    mittelbau(m, mf)
    for seite in (-1, 1):
        fluegel(m, mf, seite)
        kopfbau(m, mf, seite)
    dachaufbauten(m, mf)
    vorhalle(m, mf, mt)
    bahnsteige(mb)
    for n in (m, mb, mt, *mf.teile.values()):
        n.v = [(x, z - FUSS, y) for x, z, y in n.v]
    return {'Bahnhof': {'Stein': m}, 'Bahnsteige': {'Stein': mb}, 'Bahnhof_figuren': {'Stein': mt},
            **{f'Bahnhof_{k}_fein': {'Stein': n} for k, n in sorted(mf.teile.items())}}
