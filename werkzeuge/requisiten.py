"""Requisiten: python requisiten.py ../assets/requisiten   schreibt requisiten.glb, danach --import.
Laterne, zwei Sonnenschirme mit Tisch und Stühlen und die Taube (stehend, fliegend, Flügel).
x = rechts, y = vorn (in Godot -Z), z = oben, alles in Metern. Die Nummer hinter der Farbe ist der Stoff, siehe moebel.gdshader.
Die Laterne ist nach freien Fotos vom Fuggerplatz und aus dem Wittelsbacher Park gebaut."""
import math
import sys
import numpy as np
from blech import KLAR, abgerundet, drehform, gitter, kissen, rohr
from geo import Netz, schreibe_glb

STEIN, ZINK, TUCH, GEFIEDER, LAMPE = '01', '05', '07', '09', '0A'


def setze(m, teil, x, y, dreh):
    """Fertiges Teil um die Hochachse gedreht an die Stelle x, y stellen"""
    c, s = math.cos(dreh), math.sin(dreh)
    neu = Netz()
    neu.plus(teil)
    neu.v = [(a * c + b * s + x, z, -a * s + b * c - y) for a, z, b in teil.v]
    neu.n = [(a * c + b * s, z, -a * s + b * c) for a, z, b in teil.n]
    m.plus(neu)


def laterne():
    m, g, guss = Netz(), Netz(), '#2B3633'
    drehform(m, 0, 0, [(.215, -.25), (.215, .07), (.195, .10), (.180, .115), (.172, .16), (.165, .20), (.158, .96), (.172, .985)], guss, 8, kantig=True, knick=5)
    for k in range(8):  # erhabene Felder am Sockel
        w = math.pi / 8 + k * math.pi / 4
        r = .1515
        abgerundet(m, (r * math.cos(w), r * math.sin(w), .58), (.005, .040, .30), guss, .004, math.degrees(w))
    drehform(m, 0, 0, [(.170, .98), (.205, 1.01), (.212, 1.03), (.205, 1.05), (.165, 1.075), (.135, 1.10), (.120, 1.15), (.118, 1.18), (.128, 1.195), (.128, 1.215), (.108, 1.24)], guss, 18)
    drehform(m, 0, 0, [(.108, 1.23), (.112, 1.32), (.098, 1.50), (.084, 2.00)], guss, 12, kantig=True)
    drehform(m, 0, 0, [(.084, 1.99), (.098, 2.01), (.102, 2.03), (.098, 2.05), (.084, 2.07), (.090, 2.10), (.076, 2.13)], guss, 16)
    drehform(m, 0, 0, [(.072, 2.12), (.056, 3.42)], guss, 12, kantig=True)
    drehform(m, 0, 0, [(.056, 3.41), (.072, 3.425), (.074, 3.445), (.060, 3.465), (.057, 3.55), (.076, 3.575), (.084, 3.60), (.080, 3.62), (.050, 3.64), (.030, 3.665), (0, 3.67)], guss, 16)
    for k in range(4):  # Gabel, darauf sitzt das Gehäuse
        c, s = math.cos(k * math.pi / 2 + .5), math.sin(k * math.pi / 2 + .5)
        rohr(m, [(r * c, r * s, z) for r, z in ((.02, 3.645), (.075, 3.665), (.118, 3.71), (.145, 3.77), (.150, 3.845))], .010, guss, seg=6)
    drehform(m, 0, 0, [(0, 3.825), (.172, 3.825), (.182, 3.84), (.176, 3.858), (0, 3.86)], guss, 6, kantig=True, knick=5)
    unten, oben, zu, zo = .160, .292, 3.855, 4.33
    ecke = [(math.cos(k * math.pi / 3), math.sin(k * math.pi / 3)) for k in range(7)]
    for (a, b), (c, d) in zip(ecke, ecke[1:]):
        rohr(m, [(a * unten, b * unten, zu), (a * oben, b * oben, zo)], .0095, guss, seg=6, deckel=False)
        for vz in (1, -1):  # beide Seiten der Scheibe
            q = 1 - .010 * (vz < 0)
            P = [(a * unten * q, b * unten * q, zu), (c * unten * q, d * unten * q, zu), (c * oben * q, d * oben * q, zo), (a * oben * q, b * oben * q, zo)]
            g.flaeche(P[::vz], KLAR)
    drehform(m, 0, 0, [(.285, 4.32), (.306, 4.322), (.306, 4.345)], guss, 6, kantig=True, knick=5)
    drehform(m, 0, 0, [(0, 4.336), (.335, 4.336)], '#D9D6CC', 20)  # weiß emaillierter Reflektor
    drehform(m, 0, 0, [(.335, 4.336), (.346, 4.345), (.340, 4.356), (.260, 4.395), (.185, 4.455), (.135, 4.52), (.112, 4.555), (.112, 4.585), (.136, 4.60), (.130, 4.615), (.074, 4.64), (.058, 4.665), (.058, 4.71), (.080, 4.722),
                      (.046, 4.75), (.016, 4.772), (.014, 4.798), (.025, 4.808), (.031, 4.825), (.027, 4.843), (.014, 4.857), (0, 4.86)], guss, 20)
    drehform(m, 0, 0, [(.030, 4.25), (.034, 4.336)], '#3A3D3E', 10)
    kissen(m, (0, 0, 4.185), (.058, .058, .085), '#F4EFE0' + LAMPE, .95, 12, 8)
    return {'Stein': m, 'Glas': g}


# ------------------------------------------------------------------------------------------------ Straßencafé

def stuhl():
    """Bistrostuhl mit Geflecht auf einem dünnen Gestell, die Lehne liegt bei +y"""
    m, stahl, flecht = Netz(), '#34383A', '#94805F' + TUCH
    kissen(m, (0, 0, .455), (.212, .205, .016), flecht, .35, 14, 4)
    for x in (-.175, .175):
        rohr(m, [(x * 1.12, -.19, 0), (x, -.165, .44)], .010, stahl, seg=6)
        rohr(m, [(x * 1.15, .235, 0), (x * 1.03, .185, .44), (x * 1.03, .225, .68), (x * .92, .262, .86)], .010, stahl, seg=6)
    w = np.linspace(-1, 1, 9)
    for vz, tief in ((1, 0.), (-1, .008)):
        P = np.array([[(q * .172, .205 + .40 * (z - .56) + .045 * (1 - q * q) - tief, z) for q in w[::vz]] for z in (.60, .67, .74, .81, .865)])
        gitter(m, P[::-1], flecht)
    rohr(m, [(q * .176, .327 + .045 * (1 - q * q) - .004, .868) for q in w], .011, stahl, seg=6)
    return m


def tisch():
    m = Netz()
    drehform(m, 0, 0, [(.0, .715), (.385, .715), (.395, .722), (.395, .738), (.387, .745), (0, .745)], '#CFC8BA' + STEIN, 28)
    drehform(m, 0, 0, [(.24, -.02), (.24, .012), (.20, .022), (.05, .035), (.026, .06), (.024, .70), (.09, .716)], '#34383A', 18)
    for x, y in ((-.17, .08), (.16, -.12)):  # zwei Kaffeetassen
        drehform(m, x, y, [(.030, .746), (.062, .754), (.066, .760), (.035, .753), (0, .752)], '#ECEAE4', 16)
        drehform(m, x, y, [(.020, .752), (.034, .775), (.038, .806), (.035, .806), (.033, .795), (0, .795)], '#ECEAE4', 14, ['#ECEAE4'] * 4 + ['#4A3020'])
        rohr(m, [(x + .036, y, .795), (x + .054, y, .790), (x + .052, y, .772), (x + .033, y, .768)], .0035, '#ECEAE4', seg=5)
    abgerundet(m, (.02, .16, .80), (.045, .003, .055), '#8C2F28', .001, 20)  # Karte
    return m


def schirm(tuch):
    """Quadratischer Sonnenschirm mit acht Streben, darunter Tisch und vier Stühle. City.TABLE nennt die Stelle des Tischs."""
    m, holz = Netz(), '#B79C72'  # lackiert
    rand = [(1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    spitze, kante, halb = 3.02, 2.36, 1.70
    t = np.linspace(.16, 1, 8)
    s = np.linspace(0, 1, 7)

    def bahn(p, q, r, z0, z1, tief):
        """Tuch zwischen zwei Streben, hängt dazwischen ein wenig durch"""
        a, b = np.array(p, float) * halb, np.array(q, float) * halb
        return np.array([[(*((a * (1 - v) + b * v) * u), z0 + (z1 - z0) * u - tief * math.sin(math.pi * v) * u - .05 * math.sin(math.pi * u)) for v in s] for u in r])
    for p, q in zip(rand, rand[1:]):
        for vz, ab in ((1, 0.), (-1, .006)):
            P = bahn(p, q, t, spitze, kante, .05) - (0, 0, ab)
            gitter(m, P[:, ::vz], tuch)
            H = bahn(p, q, np.linspace(.03, .24, 3), spitze + .075, kante + .075, .01) - (0, 0, ab)  # Lüftungshaube
            gitter(m, H[:, ::vz], tuch)
            a, b = np.array(p, float) * halb, np.array(q, float) * halb
            aus = np.array([(a + b)[0], (a + b)[1]])
            aus = aus * (np.abs(aus) >= np.abs(aus).max() - 1e-6) / np.abs(aus).max()
            V = np.array([[(*(a * (1 - v) + b * v + aus * (.012 * math.sin(v * math.pi * 6) * u - .004 * (vz < 0))), kante - .05 * math.sin(math.pi * v) - .20 * u) for v in np.linspace(0, 1, 25)] for u in (0, .5, 1)])
            gitter(m, V[:, ::vz], tuch)
        a = np.array(p, float) * halb
        rohr(m, [(*(a * u), spitze + (kante - spitze) * u - .05 * math.sin(math.pi * u) - .022) for u in (.03, .3, .6, 1)], .011, holz, seg=6)
        rohr(m, [(*(a * .03), 2.22), (*(a * .52), spitze + (kante - spitze) * .52 - .085)], .010, holz, seg=6)
    drehform(m, 0, 0, [(.028, .06), (.028, 2.16), (.055, 2.17), (.055, 2.25), (.028, 2.26), (.028, 3.05), (.045, 3.07), (.030, 3.12), (.012, 3.16), (0, 3.165)], holz, 14)
    for x in (-.255, .255):
        for y in (-.255, .255):  # Gehwegplatten im Schirmständer
            abgerundet(m, (x, y, .035), (.245, .245, .045), '#A39E92' + STEIN, .008)
    drehform(m, 0, 0, [(.045, .05), (.045, .34), (.040, .35), (.028, .35)], '#7F8588' + ZINK, 14)
    setze(m, tisch(), .95, .2, 0.)
    for w in (.4, 2.0, 3.7, 5.2):
        setze(m, stuhl(), .95 + .72 * math.cos(w), .2 + .72 * math.sin(w), w - math.pi / 2 + .12 * math.sin(w * 7))
    return {'Stein': m}


# ------------------------------------------------------------------------------------------------ Taube

def glatt(stuetzen, t):
    """Weiche Kurve durch Stützwerte [(a, b, …), …] bei t = 0 bis 1 (Catmull-Rom)"""
    p = np.array(stuetzen, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    x = np.clip(t, 0, 1) * (len(p) - 3)
    i = np.minimum(x.astype(int), len(p) - 4)
    f = (x - i)[:, None]
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    return b + .5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)))


def taube(flug):
    """Stehend mit angelegten Flügeln, die malt der Shader auf den Körper. Im Flug gestreckt, die Beine angezogen, die Flügel sind extra."""
    m, haut = Netz(), '#7A3530'
    # Vom Schwanz bis zur Stirn: y, z, halbe Breite, halbe Höhe
    s = glatt([(-.185, .073, .034, .003), (-.130, .081, .033, .007), (-.085, .087, .036, .022), (-.040, .093, .047, .040), (.005, .099, .054, .048), (.048, .107, .050, .047), (.082, .117, .039, .037),
               (.106, .126, .028, .027), (.124, .133, .0225, .0225), (.139, .137, .0205, .0205), (.150, .1385, .0190, .0190), (.160, .137, .0160, .0165), (.169, .134, .0110, .0120), (.175, .131, .004, .005)] if flug else
              [(-.178, .043, .021, .003), (-.125, .065, .026, .007), (-.080, .083, .034, .022), (-.038, .100, .047, .041), (.004, .116, .055, .052), (.042, .137, .053, .052), (.066, .161, .041, .040),
               (.077, .185, .0285, .0275), (.082, .204, .0230, .0230), (.0875, .2175, .0205, .0205), (.0955, .2255, .0193, .0193), (.106, .2280, .0163, .0168), (.1155, .2260, .0112, .0122), (.1215, .2230, .004, .005)], np.linspace(0, 1, 40))
    d = np.gradient(s[:, :2], axis=0)
    d /= np.linalg.norm(d, axis=1)[:, None]
    w = np.linspace(0, 2 * math.pi, 18, endpoint=False)
    P = np.stack([np.outer(s[:, 2], np.cos(w)), s[:, :1] - d[:, 1:] * s[:, 3:] * np.sin(w), s[:, 1:2] + d[:, :1] * s[:, 3:] * np.sin(w)], 2)
    U = np.stack([np.repeat(np.linspace(0, 1, 40)[:, None], 18, 1), np.zeros((40, 18))], 2)
    gitter(m, P, '#FFFFFF' + GEFIEDER, (False, True), uv=U, uv2=(0. if flug else 1., 0.))
    y, z = (.153, .1325) if flug else (.0995, .2220)  # Ansatz des Schnabels
    rohr(m, [(0, y + .0145, z + .0010), (0, y + .0260, z - .0005), (0, y + .0340, z - .0035), (0, y + .0375, z - .0075)], [.0050, .0033, .0023, .0008], '#2E2C2B', seg=8)
    kissen(m, (0, y + .0232, z + .0030), (.0033, .0038, .0019), '#B4AEA3', 1., 8, 4)  # helle Wachshaut
    for x in (-1, 1):
        kissen(m, (x * .0170, y - .0055, z + .0068), (.0026, .0033, .0033), '#7E3A12', 1., 8, 5)
        kissen(m, (x * .0189, y - .0053, z + .0069), (.0011, .0019, .0019), '#0C0B0A', 1., 6, 4)
        if flug:
            rohr(m, [(x * .018, -.02, .058), (x * .017, -.055, .054), (x * .016, -.095, .056)], [.0052, .0032, .0018], haut, seg=6)
            continue
        rohr(m, [(x * .021, -.004, .072), (x * .022, .008, .042), (x * .023, .002, .007)], [.0075, .0034, .0030], haut, seg=7)
        for dx, dy in ((-.014, .030), (0, .036), (.014, .030), (0, -.018)):
            rohr(m, [(x * .023, .002, .007), (x * .023 + dx * .6, .002 + dy * .6, .0048), (x * .023 + dx, .002 + dy, .0018)], [.0032, .0026, .0011], haut, seg=6)
    return {'Stein': m}


def fluegel():
    """Offener rechter Flügel, angesetzt im Ursprung. Den linken spiegelt pigeons.gd."""
    m = Netz()
    u, v = np.linspace(0, 1, 13), np.linspace(0, 1, 7)
    vorn = .045 + .040 * np.sin(np.pi * np.minimum(u * 1.25, 1)) - .115 * np.maximum(u - .55, 0) ** 1.2 * 1.6
    tief = np.interp(u, (0, .15, .45, .7, .88, 1), (.095, .118, .112, .092, .055, .012))
    P = np.stack([np.repeat(u[:, None] * .31, 7, 1), vorn[:, None] - np.outer(tief, v), .010 * np.sin(np.pi * u)[:, None] + .010 * np.sin(np.pi * v)[None] * (1 - u)[:, None]], 2)
    U = np.stack([np.repeat(u[:, None], 7, 1), np.repeat(v[None], 13, 0)], 2)
    for vz in (1, -1):
        gitter(m, (P - (0, 0, .003 * (vz < 0)))[:, ::-vz], '#FFFFFF' + GEFIEDER, uv=U[:, ::-vz], uv2=(2., 0.))
    return {'Stein': m}


if __name__ == '__main__':
    netze = {'Laterne': laterne(), 'Schirm_hell': schirm('#E9DFC6' + TUCH), 'Schirm_gruen': schirm('#2C5E46' + TUCH), 'Taube': taube(False), 'Taube_flug': taube(True), 'Fluegel': fluegel()}
    schreibe_glb(f'{sys.argv[1]}/requisiten.glb', netze, raster=5000)
    print(', '.join(f'{name} {sum(len(n.i) for n in teile.values()) // 3}' for name, teile in netze.items()))
