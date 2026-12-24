"""Baukasten für Bronzefiguren, läuft in Blender. Grundlage ist der freie Körper aus assets/figur/figur.glb (CC0).

Modelliert wird in der Ruhepose: Die Figur ist 1,83 m groß und breitet die Arme aus, x zeigt zu ihrer linken Hand,
-y nach vorn, z nach oben. Muskeln, Haare und Rüstung hängen an einem Knochen und wandern mit, wenn die Figur ihre
Haltung bekommt. Weite Gewänder entstehen erst an der fertigen Haltung. Ein Teil ist immer (Ecken, Dreiecke)."""
import math
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

L, R = 1, -1  # linke und rechte Seite der Figur
FINGER = ('index', 'middle', 'ring', 'pinky', 'thumb')


def einheit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def dreh(x=0., y=0., z=0.):
    """Drehung in Grad: um x nach vorn neigen, um y zur linken Seite der Figur neigen, um z nach links drehen"""
    return np.array(Matrix.Rotation(math.radians(z), 3, 'Z') @ Matrix.Rotation(math.radians(y), 3, 'Y') @ Matrix.Rotation(math.radians(x), 3, 'X'))


def rahmen(a, b):
    """Drehmatrix mit erster Achse a und zweiter Achse nahe b"""
    a = einheit(a)
    b = np.asarray(b, float) - a * np.dot(a, b)
    if np.linalg.norm(b) < 1e-6:
        b = np.cross(a, (.3, .5, .8))
    b = einheit(b)
    return np.stack([a, b, np.cross(a, b)], 1)


# ---------------------------------------------------------------- Grundformen
def _drei(vielecke):
    return np.array([(q[0], q[i], q[i + 1]) for q in vielecke for i in range(1, len(q) - 1)], int)


def zusammen(teile):
    n = np.cumsum([0] + [len(v) for v, _ in teile])
    return np.concatenate([np.asarray(v, float) for v, _ in teile]), np.concatenate([np.asarray(f) + k for (_, f), k in zip(teile, n)])


def richtig(teil):
    """Dreiecke eines geschlossenen Teils so drehen, dass sie nach außen zeigen"""
    v, f = teil
    a, b, c = (v[f[:, i]] - v.mean(0) for i in range(3))
    return (v, f) if np.einsum('ij,ij->', a, np.cross(b, c)) > 0 else (v, f[:, ::-1])


_icos = {}


def kugel(mitte, radien, drehung=None, fein=2):
    if fein not in _icos:
        t = (1 + 5 ** .5) / 2
        v = [einheit(p) for p in [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]]
        f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
        for _ in range(fein):
            halb, neu = {}, []

            def mitte_von(a, b):
                k = (min(a, b), max(a, b))
                if k not in halb:
                    halb[k] = len(v)
                    v.append(einheit(v[a] + v[b]))
                return halb[k]
            for a, b, c in f:
                p, q, r = mitte_von(a, b), mitte_von(b, c), mitte_von(c, a)
                neu += [(a, p, r), (b, q, p), (c, r, q), (p, q, r)]
            f = neu
        _icos[fein] = (np.array(v), np.array(f))
    v, f = _icos[fein]
    v = v * np.asarray(radien, float)
    return (v if drehung is None else v @ np.asarray(drehung).T) + np.asarray(mitte, float), f


def kurve(punkte, n):
    """Glatte Linie durch die Punkte mit n Stützstellen"""
    p = np.asarray(punkte, float)
    p = np.concatenate([2 * p[:1] - p[1:2], p, 2 * p[-1:] - p[-2:-1]])
    t = np.linspace(0, len(p) - 3 - 1e-9, n)
    i = t.astype(int)
    u = (t - i).reshape((-1,) + (1,) * (p.ndim - 1))
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    return .5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3)


def verteilt(werte, n):
    return np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(werte)), werte)


def schlauch(punkte, radien, n=20, seiten=10, flach=1., hoch=(0, 0, 1)):
    """Rohr entlang einer Kurve, radien verteilen sich über die Länge. hoch ist die Richtung der vollen Dicke, quer dazu wirkt flach."""
    m, r = kurve(punkte, n), verteilt(radien, n)
    g, q = np.empty((n, seiten, 3)), np.asarray(hoch, float)
    w = 2 * np.pi * np.arange(seiten) / seiten
    for i in range(n):
        t = einheit(m[min(i + 1, n - 1)] - m[max(i - 1, 0)])
        s = np.cross(t, q)
        s = einheit(s if np.linalg.norm(s) > 1e-3 else np.cross(t, (.3, .9, .2)))
        q = np.cross(s, t)
        g[i] = m[i] + r[i] * (np.cos(w)[:, None] * s * flach + np.sin(w)[:, None] * q)
    return huelle(g)


def huelle(ringe):
    """Geschlossener Körper aus Ringen gleicher Punktzahl (n, seiten, 3)"""
    g = np.asarray(ringe, float)
    n, k = g.shape[:2]
    a = np.arange(k)
    b, i = (a + 1) % k, np.arange(n - 1)[:, None] * k
    f = np.concatenate([np.stack([i + a, i + b, i + k + b], -1).reshape(-1, 3), np.stack([i + a, i + k + b, i + k + a], -1).reshape(-1, 3),
                        np.stack([np.full(k, n * k), b, a], 1), np.stack([np.full(k, n * k + 1), a + (n - 1) * k, b + (n - 1) * k], 1)])
    return richtig((np.concatenate([g.reshape(-1, 3), g[0].mean(0)[None], g[-1].mean(0)[None]]), f))


def flaeche(kurven, nu, nw):
    """Glatte Fläche durch mehrere Kurven: Gitter (nu, nw, 3), u läuft entlang der Kurven, w von der ersten zur letzten"""
    return np.swapaxes(kurve(np.stack([kurve(k, nu) for k in kurven]), nw), 0, 1)


def gitternormalen(g, rund=False):
    du = np.roll(g, -1, 0) - np.roll(g, 1, 0) if rund else np.gradient(g, axis=0)
    n = np.cross(du, np.gradient(g, axis=1))
    return n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)


def tuch(gitter, dicke=.012, rund=False):
    """Dickes Tuch aus einem Gitter; rund schließt es in der ersten Richtung"""
    g = np.asarray(gitter, float)
    nu, nv = g.shape[:2]
    d = gitternormalen(g, rund) * dicke / 2
    e = nu * nv
    o = lambda i, k: (i % nu) * nv + k
    f = []
    for i in range(nu if rund else nu - 1):
        for k in range(nv - 1):
            f += [(o(i, k), o(i + 1, k), o(i + 1, k + 1), o(i, k + 1)), (e + o(i, k + 1), e + o(i + 1, k + 1), e + o(i + 1, k), e + o(i, k))]
        f += [(o(i + 1, 0), o(i, 0), e + o(i, 0), e + o(i + 1, 0)), (o(i, nv - 1), o(i + 1, nv - 1), e + o(i + 1, nv - 1), e + o(i, nv - 1))]
    if not rund:
        for k in range(nv - 1):
            f += [(o(0, k), o(0, k + 1), e + o(0, k + 1), e + o(0, k)), (o(nu - 1, k + 1), o(nu - 1, k), e + o(nu - 1, k), e + o(nu - 1, k + 1))]
    return richtig((np.concatenate([(g + d).reshape(-1, 3), (g - d).reshape(-1, 3)]), _drei(f)))


def falten(gitter, anzahl, tiefe, drift=.6, start=0., rund=False):
    """Faltenwurf: runde Rücken, scharfe Täler. tiefe gilt von oben nach unten, anzahl zählt über die Breite."""
    nu, nw = gitter.shape[:2]
    u, w = np.linspace(0, 1, nu, endpoint=not rund)[:, None], np.linspace(0, 1, nw)[None]
    t = verteilt(tiefe, nw)[None]
    # Nicht jede Falte ist gleich breit und tief, und ein Teil läuft nach unten in der Nachbarfalte aus
    eng = .16 * np.sin(2 * np.pi * 2 * u + start) + .11 * np.sin(2 * np.pi * 3 * u + 2.3 * start + 1)
    lauf = np.pi * (anzahl * u + (.0 if rund else 1.) * eng * 3) + start + (0 if rund else drift * np.sin(2.1 * w + 5 * u + start) + drift * w)
    breit = .80 + .40 * np.sin(2 * np.pi * 2 * u + 1.7 * start) * np.sin(2 * np.pi * u + 2.2 * w * (not rund))
    h = np.abs(np.sin(lauf)) ** .8 - .55 + .22 * np.sin(2 * lauf + 1.3) * w * (not rund)
    return gitter + gitternormalen(gitter, rund) * (t * breit * h)[..., None]


# ---------------------------------------------------------------- Brücke zu Blender
def _objekt(v, f):
    me = bpy.data.meshes.new('teil')
    f = np.asarray(f, np.int32)
    me.vertices.add(len(v))
    me.vertices.foreach_set('co', np.asarray(v, np.float32).ravel())
    me.loops.add(f.size)
    me.loops.foreach_set('vertex_index', f.ravel())
    me.polygons.add(len(f))
    me.polygons.foreach_set('loop_start', np.arange(0, f.size, 3, dtype=np.int32))
    me.update(calc_edges=True)
    o = bpy.data.objects.new('teil', me)
    bpy.context.scene.collection.objects.link(o)
    return o


def _umformen(v, f, schritte):
    """Blenders Modifikatoren auf ein Netz anwenden, schritte = [(Art, Werte)]"""
    o = _objekt(v, f)
    for art, werte in schritte:
        m = o.modifiers.new(art, art)
        for k, x in werte.items():
            setattr(m, k, x)
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    p, t = np.empty(len(me.vertices) * 3, np.float32), np.empty(len(me.loop_triangles) * 3, np.int32)
    me.vertices.foreach_get('co', p)
    me.loop_triangles.foreach_get('vertices', t)
    alt = o.data
    bpy.data.objects.remove(o)
    bpy.data.meshes.remove(alt)
    bpy.data.meshes.remove(me)
    return p.reshape(-1, 3).astype(float), t.reshape(-1, 3).astype(int)


def _lupe(v, lupen, zurueck=None):
    """Stellen vergrößern, alles andere rückt nach außen. lupen = [(Mitte, Radius, Faktor)]. So rechnet Blender dort
    feiner. Liefert die neuen Ecken und das, was der Rückweg braucht."""
    def eine(v, c, r, s, zurueck):
        d = v - c
        l = np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        return c + d * (np.where(l < r * s, l / s, l - r * (s - 1)) if zurueck else np.where(l < r, l * s, l + r * (s - 1))) / l
    if zurueck is not None:
        for q in reversed(zurueck):
            v = eine(v, *q, True)
        return v
    lauf = []
    for c, r, s in lupen:
        c = np.asarray(c, float)[None]
        for q in lauf:  # frühere Lupen haben auch diese Mitte verschoben
            c = eine(c, *q, False)
        lauf.append((c[0], r, s))
        v = eine(v, *lauf[-1], False)
    return v, lauf


def verschmelzen(teile, voxel=.006, glatt=3, fuge=0., lupen=()):
    """Alle Teile zu einer geschlossenen Oberfläche machen. fuge schließt Lücken bis zur doppelten Breite."""
    netz = ('REMESH', {'mode': 'VOXEL', 'voxel_size': voxel})
    schritte = [netz]
    if fuge:  # aufblasen, neu vernetzen, wieder schrumpfen
        schritte += [('DISPLACE', {'strength': fuge, 'mid_level': 0}), netz, ('DISPLACE', {'strength': -fuge, 'mid_level': 0}), netz]
    if glatt:
        schritte.append(('SMOOTH', {'factor': .5, 'iterations': glatt}))
    v, f = zusammen(teile)
    v, weg = _lupe(v, lupen)
    v, f = _umformen(v, f, schritte)
    return _lupe(v, (), weg), f


def vereinfachen(v, f, dreiecke, lupen=()):
    """Auf die gewünschte Zahl von Dreiecken bringen, unter den Lupen bleibt mehr Feinheit"""
    if len(f) <= dreiecke:
        return v, f
    v, weg = _lupe(v, lupen)
    v, f = _umformen(v, f, [('DECIMATE', {'ratio': dreiecke / len(f), 'use_collapse_triangulate': True})])
    return _lupe(v, (), weg), f


def normalen(v, f):
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    aus = np.zeros_like(v)
    for k in range(3):
        np.add.at(aus, f[:, k], n)
    return aus / np.maximum(np.linalg.norm(aus, axis=1, keepdims=True), 1e-12)


# ---------------------------------------------------------------- Körper und Haltung
class Koerper:
    """Netz, Gewichte und Knochen der Ruhepose"""

    def __init__(s, pfad):
        vorher = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=pfad)
        neu = [o for o in bpy.data.objects if o not in vorher]
        arm = next(o for o in neu if o.type == 'ARMATURE')
        netz = next(o for o in neu if o.name.startswith('Mannequin'))
        s.eltern = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
        s.ruhe = {b.name: np.array(arm.matrix_world @ b.matrix_local) for b in arm.data.bones}
        s.namen = list(s.ruhe)
        me, m = netz.data, np.array(netz.matrix_world)
        v = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get('co', v)
        v = v.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
        w = np.zeros((len(v), len(s.namen)))
        gruppe = [s.namen.index(g.name) if g.name in s.ruhe else -1 for g in netz.vertex_groups]
        for e in me.vertices:
            for g in e.groups:
                if gruppe[g.group] >= 0:
                    w[e.index, gruppe[g.group]] = g.weight
        # Das Netz ist an harten Kanten aufgetrennt, hier wieder zusammennähen
        _, erst, inv = np.unique(np.round(v, 5), axis=0, return_index=True, return_inverse=True)
        s.v, s.w = v[erst].astype(float), w[erst] / np.maximum(w[erst].sum(1, keepdims=True), 1e-6)
        me.calc_loop_triangles()
        f = inv.reshape(-1)[np.array([tuple(t.vertices) for t in me.loop_triangles])]
        s.f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        # Finger sind eigene Teile. Sie dürfen beim Schließen der Fugen nicht zusammenwachsen.
        g = s.w[:, [i for i, n in enumerate(s.namen) if n.startswith(FINGER)]].sum(1)
        gruppe = np.arange(len(s.v))
        while True:
            m = gruppe[s.f].min(1)
            neu_ = gruppe.copy()
            for k in range(3):
                np.minimum.at(neu_, s.f[:, k], m)
            if (neu_ == gruppe).all():
                break
            gruppe = neu_
        anteil = np.bincount(gruppe, g) / np.maximum(np.bincount(gruppe), 1)
        s.finger = anteil[gruppe[s.f[:, 0]]] > .6
        # Welcher Knochen den Teil führt, zu dem ein Dreieck gehört. Rumpf, Arme und Beine sind getrennte Teile.
        gewicht = np.stack([np.bincount(gruppe, s.w[:, i], len(gruppe)) for i in range(len(s.namen))], 1)
        s.teil = np.array(s.namen)[gewicht.argmax(1)][gruppe[s.f[:, 0]]]
        s.baum = BVHTree.FromPolygons(s.v.tolist(), s.f.tolist())
        for o in neu:
            bpy.data.objects.remove(o)

    def strahl(s, von, nach):
        """Wo der Strahl zuerst auf die Haut trifft"""
        t = s.baum.ray_cast(Vector(von), Vector(einheit(np.subtract(nach, von))))
        return (np.array(t[0]), np.array(t[1])) if t[0] else (np.asarray(nach, float), einheit(np.subtract(von, nach)))


class Figur:
    """Eine Haltung samt allem, was am Körper hängt. mass: Knochen -> (dick, lang) oder (breit, lang, tief)"""

    def __init__(s, koerper, **mass):
        s.k, s.dr, s.wurzel = koerper, {}, np.zeros(3)
        s.fleisch, s.mulden, s.zier, s.einzeln, s.antlitz, s.ohne, s.stoff = [], [], [], [], None, (), None
        s.mass = {}
        for n, m in mass.items():
            for q in ([n] if n in koerper.ruhe else [n + '_l', n + '_r']):
                s.mass[q] = np.array((m[0], m[1], m[2] if len(m) > 2 else m[0]), float)

    # -------- Haltung. Drehungen gelten gegenüber der Ruhepose, nicht gegenüber dem Elternknochen.
    def _drehung(s, n):
        while n and n not in s.dr:
            n = s.k.eltern[n]
        return s.dr[n] if n else np.eye(3)

    def anfang(s, n):
        """Wo der Knochen beginnt"""
        p, b = s.k.eltern[n], s.k.ruhe
        if p is None:
            return s.wurzel + b[n][:3, 3]
        o = b[p][:3, :3].T @ (b[n][:3, 3] - b[p][:3, 3]) * s.mass.get(p, np.ones(3))
        return s.anfang(p) + s._drehung(p) @ b[p][:3, :3] @ o

    def matrix(s, n):
        """Ruhepose -> Haltung für alles, was an diesem Knochen hängt"""
        b, m = s.k.ruhe[n], np.eye(4)
        m[:3, :3] = s._drehung(n) @ b[:3, :3] @ np.diag(s.mass.get(n, np.ones(3))) @ b[:3, :3].T
        m[:3, 3] = s.anfang(n) - m[:3, :3] @ b[:3, 3]
        return m

    def ort(s, knochen, p):
        m = s.matrix(knochen)
        return np.asarray(p, float) @ m[:3, :3].T + m[:3, 3]

    def rumpf(s, becken=(0, 0, 0), brust=(0, 0, 0), kopf=(0, 0, 0), ort=(0, 0, 0)):
        s.wurzel = np.asarray(ort, float)
        b, r, k = (np.asarray(q, float) for q in (becken, brust, kopf))
        s.dr['pelvis'] = dreh(*b)
        for n, t in (('spine_01', .35), ('spine_02', .7), ('spine_03', 1.)):
            s.dr[n] = dreh(*(b + (r - b) * t))
        s.dr['neck_01'], s.dr['Head'] = dreh(*(r + (k - r) * .5)), dreh(*k)
        return s

    def schulter(s, seite, heben=0., vor=0.):
        s.dr['clavicle_l' if seite == L else 'clavicle_r'] = s.dr['spine_03'] @ dreh(0, -seite * heben, -seite * vor)
        return s

    def _glied(s, oben, unten, ende, ziel, knick, a0, n0):
        """Beide Knochen so stellen, dass das Ende am Ziel liegt; knick sagt, wohin Ellbogen oder Knie weisen"""
        p, b = s.anfang(oben), s.k.ruhe
        l1, l2 = (np.linalg.norm(b[y][:3, 3] - b[x][:3, 3]) * s.mass.get(x, np.ones(3))[1] for x, y in ((oben, unten), (unten, ende)))
        d = np.asarray(ziel, float) - p
        w = np.clip(np.linalg.norm(d), abs(l1 - l2) * 1.001, (l1 + l2) * .9995)
        d, k = einheit(d), np.asarray(knick, float)
        k = einheit(k - d * np.dot(k, d))
        c = (l1 * l1 + w * w - l2 * l2) / (2 * l1 * w)
        e = p + d * l1 * c + k * l1 * math.sqrt(max(1 - c * c, 0.))
        n, ruhe = -np.cross(d, k), rahmen(a0, n0)
        s.dr[oben], s.dr[unten] = rahmen(e - p, n) @ ruhe.T, rahmen(p + d * w - e, n) @ ruhe.T
        return s

    def arm(s, seite, hand, ellbogen):
        q = '_l' if seite == L else '_r'
        return s._glied('upperarm' + q, 'lowerarm' + q, 'hand' + q, hand, ellbogen, (seite, 0, 0), (0, 0, -seite))

    def bein(s, seite, fuss, knie=(0, -1, 0)):
        q = '_l' if seite == L else '_r'
        return s._glied('thigh' + q, 'calf' + q, 'foot' + q, fuss, knie, (0, 0, -1), (1, 0, 0))

    def hand(s, seite, richtung, flaeche, beugung=(0, 0, 0, 0), daumen=0., spreizen=0.):
        """Finger zeigen nach richtung, die Handfläche schaut nach flaeche; beugung für Zeige- bis kleinen Finger in Grad"""
        q = '_l' if seite == L else '_r'
        s.dr['hand' + q] = h = rahmen(richtung, flaeche) @ rahmen((seite, 0, 0), (0, 0, -1)).T
        for i, (f, b) in enumerate(zip(FINGER, beugung)):
            for j in range(3):
                s.dr[f'{f}_0{j + 1}{q}'] = h @ dreh(0, 0, seite * spreizen * (i - 1.2)) @ dreh(0, seite * b * (.7, 1.7, 2.4)[j], 0)
        for j in range(3):
            s.dr[f'thumb_0{j + 1}{q}'] = h @ dreh(0, seite * daumen * .35 * (j + 1), seite * daumen * .5 * (j + 1))
        return s

    def fuss(s, seite, richtung, sohle=(0, 0, -1), zehen=0.):
        q = '_l' if seite == L else '_r'
        s.dr['foot' + q] = d = rahmen(richtung, sohle) @ rahmen((0, -1, 0), (0, 0, -1)).T
        s.dr['ball' + q] = d @ dreh(-zehen)
        return s

    # -------- Aufbau
    def an(s, knochen, teil, wohin=None):
        """Ein Teil aus der Ruhepose an den Knochen hängen. fleisch verschmilzt mit der Haut, zier bleibt als Form
        erkennbar, einzeln bleibt ein eigenes Netz."""
        v = s.ort(knochen, teil[0])
        (s.zier if wohin is None else wohin).append((v, teil[1]))
        return v

    def mulde(s, knochen, p, r, tiefe, richtung=(0, 1, 0)):
        """Vertiefung in der Haut, etwa eine Augenhöhle"""
        s.mulden.append((s.ort(knochen, p), r, s._drehung(knochen) @ einheit(richtung) * tiefe))

    def leib(s, voxel=.006, fuge=.013):
        """Haut und Muskeln verschmelzen. Die Fugen der Gliederpuppe verschwinden dabei."""
        m = np.stack([s.matrix(n) for n in s.k.namen])
        haut = np.einsum('vb,bij,vj->vi', s.k.w, m, np.concatenate([s.k.v, np.ones((len(s.k.v), 1))], 1))[:, :3]
        da = ~s.k.finger & ~np.isin(s.k.teil, s.ohne)
        v, f = verschmelzen([(haut, s.k.f[da])] + s.fleisch, voxel, 5, fuge)
        if s.antlitz or s.mulden or s.stoff:
            v, f = verschmelzen([(v, f)], .0045, 0, 0, s.lupen())
        for p, r, d in s.mulden:
            v = v + np.exp(-((v - p) ** 2).sum(1) / (2 * r * r))[:, None] * d
        if s.antlitz:
            m = s.matrix('Head')
            q = (v - m[:3, 3]) @ np.linalg.inv(m[:3, :3]).T
            v = v + (s.antlitz(q[:, 0], q[:, 2]) * np.clip((-.02 - q[:, 1]) / .03, 0, 1))[:, None] * (m[:3, :3] @ (0, -1, 0))
        if s.stoff:  # anliegendes Gewand: wo liegt jede Ecke in der Ruhepose?
            baum, ruhe = BVHTree.FromPolygons(haut.tolist(), s.k.f[da].tolist()), np.empty_like(v)
            ecken, flaechen = s.k.v, s.k.f[da]
            kopf = np.zeros(len(v), bool)  # Kopf und Hände bleiben frei, das spart die meiste Rechenzeit
            for c, r, _ in s.lupen():
                kopf |= ((v - c) ** 2).sum(1) < (r * .92) ** 2
            ruhe[kopf] = (0, 0, 9)
            for i in np.flatnonzero(~kopf):
                q, _, k, _ = baum.find_nearest(Vector(v[i]))
                e = flaechen[k]
                g = 1 / np.maximum(np.linalg.norm(haut[e] - np.array(q), axis=1), 1e-5)
                ruhe[i] = (ecken[e] * g[:, None]).sum(0) / g.sum()
            v = v + normalen(v, f) * s.stoff(ruhe)[:, None]
        s.haut = (v, f)
        s.finger = (haut, s.k.f[s.k.finger & ~np.isin(s.k.teil, s.ohne)])
        s.baum = BVHTree.FromPolygons(v.tolist(), f.tolist())
        return s

    def aussen(s, punkte, abstand=.01):
        """Punkte, die im Körper oder zu dicht an der Haut liegen, nach außen schieben"""
        g = np.array(punkte, float)
        for i in np.ndindex(g.shape[:-1]):
            q, n, _, d = s.baum.find_nearest(Vector(g[i]))
            if (Vector(g[i]) - q).dot(n) < abstand:
                g[i] = np.array(q + n * abstand)
        return g

    def lupen(s):
        """Kopf und Hände brauchen mehr Feinheit als der Rest"""
        r = s.k.ruhe
        return [(s.ort('Head', r['Head'][:3, 3] + (0, -.02, .12)), .16, 2.4)] + [(s.ort(q, r[q][:3, 3] + (x, 0, 0)), .12, 1.6) for q, x in (('hand_l', .1), ('hand_r', -.1))]

    def guss(s, dreiecke, voxel=.0055, glatt=2):
        """Alles zu einem Stück verschmelzen und vereinfachen"""
        l = s.lupen()
        return [vereinfachen(*verschmelzen([s.haut, s.finger] + s.zier, voxel, glatt, 0, l), dreiecke, l)] + s.einzeln


# ---------------------------------------------------------------- Anatomie, alles in der Ruhepose
def paarweise(f, knochen, teil, wohin=None):
    """Teil der linken Seite und sein Spiegelbild. Endet der Knochenname auf _, hängt jede Seite an ihrem eigenen."""
    v, d = teil
    f.an(knochen + 'l' if knochen[-1] == '_' else knochen, (v, d), wohin)
    f.an(knochen + 'r' if knochen[-1] == '_' else knochen, (v * (-1, 1, 1), d[:, ::-1]), wohin)


def muskeln(f, kraft=1.):
    """Muskeln eines Mannes; kraft 1 ist sportlich, 2 ein Herkules"""
    k = .82 + .18 * kraft

    def m(knochen, p, r, *d):
        paarweise(f, knochen, kugel(p, np.array(r) * k, dreh(*d) if d else None), f.fleisch)
    m('spine_03', (.080, -.080, 1.368), (.085, .045, .058), 0, 12, 0)     # Brust
    m('spine_03', (.045, .105, 1.475), (.090, .035, .035), 0, 14, 0)      # Nacken
    m('spine_03', (.090, .130, 1.375), (.060, .030, .075), 0, -12, 0)     # Schulterblatt
    m('spine_02', (.118, .070, 1.275), (.052, .055, .105), 0, 14, 0)      # breiter Rückenmuskel
    m('spine_02', (.034, .098, 1.170), (.032, .032, .160))                # Rückenstrecker
    for i in range(3):
        m('spine_02', (.035, -.108, 1.250 - .054 * i), (.036 / k, .024, .029 / k))  # Bauch

    m('spine_01', (.036, -.096, 1.065), (.038, .030, .065))
    m('spine_01', (.098, -.012, 1.075), (.036, .080, .055))               # Flanke
    m('pelvis', (.074, .058, .950), (.074, .074, .076))                   # Gesäß
    m('upperarm_', (.218, .065, 1.452), (.064, .068, .064))
    m('upperarm_', (.338, .040, 1.462), (.085, .040, .036))               # Bizeps
    m('upperarm_', (.318, .098, 1.428), (.095, .038, .040))
    m('lowerarm_', (.535, .052, 1.455), (.090, .038, .038), 0, 4, 0)
    m('lowerarm_', (.545, .086, 1.424), (.085, .038, .034))
    m('thigh_', (.116, -.048, .755), (.047, .046, .165), 0, 3, 0)
    m('thigh_', (.070, -.054, .725), (.042, .042, .150), 0, -4, 0)
    m('thigh_', (.060, -.044, .598), (.027, .031, .046))
    m('thigh_', (.120, -.042, .612), (.024, .031, .052))
    m('thigh_', (.090, .050, .720), (.060, .046, .155))
    m('thigh_', (.056, .002, .820), (.046, .062, .090))
    m('thigh_', (.089, -.058, .537), (.027, .020, .030))                  # Kniescheibe
    waden_und_fuesse(f, k)


def waden_und_fuesse(f, k=1.):
    m = lambda knochen, p, r: paarweise(f, knochen, kugel(p, np.array(r) * k), f.fleisch)
    m('calf_', (.070, .076, .398), (.037, .043, .088))
    m('calf_', (.110, .070, .412), (.033, .041, .080))
    m('foot_', (.058, .038, .097), (.014, .018, .017))
    m('foot_', (.120, .046, .087), (.014, .018, .017))
    m('foot_', (.089, .088, .040), (.030, .032, .036))                    # Ferse
    m('foot_', (.080, -.060, .060), (.030, .060, .030))                   # Rist


def zehen(f):
    for i, (x, y, r) in enumerate(((.062, -.226, .0165), (.084, -.230, .0125), (.101, -.222, .0115), (.116, -.208, .011), (.130, -.190, .0105))):
        paarweise(f, 'ball_', schlauch([(x * .93 + .006, -.150, .022), (x, y + .030, .024 if i else .022), (x, y, .012)], [r * .95, r * 1.05, r * .8], 7, 8))


def frauenkoerper(f):
    def m(knochen, p, r, *d):
        paarweise(f, knochen, kugel(p, r, dreh(*d) if d else None), f.fleisch)
    m('spine_03', (.074, -.100, 1.338), (.062, .060, .062))
    m('spine_03', (.040, .105, 1.470), (.080, .030, .030), 0, 16, 0)
    m('spine_01', (.030, -.085, 1.055), (.080, .045, .075))
    m('spine_01', (.092, .000, 1.060), (.042, .080, .070))
    m('pelvis', (.105, .015, .955), (.066, .090, .085))
    m('pelvis', (.074, .064, .945), (.080, .080, .082))
    m('upperarm_', (.210, .065, 1.447), (.055, .060, .058))
    m('upperarm_', (.330, .068, 1.443), (.110, .046, .044))
    m('lowerarm_', (.535, .070, 1.440), (.095, .044, .042))
    m('thigh_', (.098, -.010, .800), (.074, .082, .160))
    m('thigh_', (.088, -.020, .660), (.054, .056, .120))
    m('thigh_', (.089, -.052, .537), (.026, .020, .030))
    waden_und_fuesse(f, .95)


def gesicht(f, weich=False, alt=False):
    """Das Gesicht als Relief über dem glatten Kopf der Gliederpuppe, dazu Ohren. weich für Frauen und Knaben."""
    hart = 0. if weich else 1.

    def relief(x, z):
        x = np.abs(x)
        g = lambda x0, z0, sx, sz, h: h * np.exp(-((x - x0) / sx) ** 2 / 2 - ((z - z0) / sz) ** 2 / 2)
        strich = lambda z0, sz, bis, h: h * np.exp(-((z - z0) / sz) ** 2 / 2) * np.clip(1 - (x / bis) ** 2, 0, 1) ** .5
        h = g(.034, 1.7035, .0145, .0095, -.0125) + g(.017, 1.7055, .006, .008, -.0045)                  # Augenhöhle, innen am tiefsten
        d2 = ((x - .0335) / 1.12) ** 2 + (z - 1.6995) ** 2
        h += np.sqrt(np.maximum(.0118 ** 2 - d2, 0)) * .80 + g(.0335, 1.7000, .0026, .0026, -.0032)    # Augapfel mit Pupille
        a = np.clip((x - .016) / .037, 0, 1)
        im = (x > .014) & (x < .055)
        h += im * .0042 * np.exp(-((z - (1.6985 + .0098 * np.sin(np.pi * a ** .8))) / .0017) ** 2 / 2)  # Lider
        h += im * .0028 * np.exp(-((z - (1.6985 - .0068 * np.sin(np.pi * a))) / .0016) ** 2 / 2)
        braue = 1.7185 + .0055 * np.sin(np.pi * np.clip((x - .004) / .070, 0, 1))
        h += (.0030 + .0045 * hart) * np.exp(-((z - braue) / (.0052 if weich else .0060)) ** 2 / 2) * np.clip(1.25 - np.abs(x - .030) / .032, 0, 1)
        lang = np.interp(z, [1.6510, 1.6575, 1.6640, 1.6700, 1.690, 1.712, 1.728, 1.742], [0, .0140, .0235, .0245, .0165, .0095, .0060, 0])
        breit = np.interp(z, [1.655, 1.668, 1.690, 1.715, 1.735], [.0100, .0104, .0084, .0086, .0120]) * (.88 if weich else 1.)
        h += lang * (.90 if weich else 1.) * np.exp(-np.abs(x / breit) ** 2.6)                          # Nase
        h += g(.0135, 1.6605, .0050, .0055, .0105)
        h += g(0, 1.6340, .026, .017, .0045) + g(.047, 1.6745, .015, .011, .0052) + g(.050, 1.642, .014, .014, -.0045 * hart)
        bogen = 1.6400 + .0014 * np.sin(np.clip(x / .024, 0, 1) * np.pi) - .006 * np.clip(x / .026, 0, 1) ** 2
        h += np.clip(1 - (x / .0265) ** 2, 0, 1) * (.0064 * np.exp(-((z - bogen) / .0033) ** 2 / 2) - .0060 * np.exp(-((z - bogen + .0062) / .0017) ** 2 / 2))
        h += strich(1.6283, .0036, .0215, .0078) + g(0, 1.6165, .017, .0045, -.0040) + g(0, 1.5985, .0175 - .002 * weich, .0115, .0088 if hart else .0060)
        if alt:  # Falten
            h += g(0, 1.752, .045, .0022, -.0022) + g(0, 1.763, .040, .0022, -.0020) + .0045 * np.exp(-((x - .030 - (1.665 - z) * .35) / .0035) ** 2 / 2) * np.exp(-((z - 1.650) / .012) ** 2 / 2)
        return h
    f.antlitz = relief
    p = lambda teil: paarweise(f, 'Head', teil)
    p(kugel((.0850, .004, 1.690), (.0065, .017, .028), dreh(8, 0, 0)))
    p(schlauch([(.087, -.010, 1.690), (.090, -.012, 1.710), (.092, .004, 1.722), (.093, .020, 1.712), (.090, .019, 1.692), (.086, .002, 1.664)], [.004, .0048, .005, .005, .0045, .006], 14, 7))


def kopfhaut(f, hoch, seite, abstand=0.):
    """Punkt auf dem Schädel: hoch in Grad über der Waagerechten, seite in Grad, 0 ist vorn und 90 die linke Seite"""
    m, a, b = np.array((0, .0, 1.715)), math.radians(hoch), math.radians(seite)
    d = np.array((math.cos(a) * math.sin(b), -math.cos(a) * math.cos(b), math.sin(a)))
    p, n = f.k.strahl(m + d, m)
    return p + n * abstand, n


def locken(f, dichte=150, r=.017, ansatz=30, nacken=-32, seed=1, lang=1.):
    """Kurze Locken. ansatz: Haaransatz über der Stirn in Grad, zu den Schläfen und zum Nacken hin tiefer"""
    z = np.random.default_rng(seed)
    f.an('Head', kugel((0, .004, 1.735), (.089, .114, .104), None, 3))
    for i in range(dichte):
        hoch, seite = math.degrees(math.asin(1 - 1.62 * (i + .5) / dichte)), (i * 137.508) % 360 - 180
        s = abs(seite)
        if hoch < np.interp(s, [0, 45, 68, 88, 105, 180], [ansatz, ansatz - 3, 12, -2, -14, nacken]):
            continue
        p, n = kopfhaut(f, hoch, seite, .004)
        t = einheit(np.cross(n, (0, 0, 1) + z.normal(0, .5, 3)))
        q, w, a = np.cross(n, t), z.uniform(0, 6.28), r * z.uniform(.8, 1.2)
        bahn = [p + n * (a * .30 + a * .16 * j) + (t * math.cos(w + j * 1.15) + q * math.sin(w + j * 1.15)) * a * (.95 - .15 * j) * lang for j in range(6)]
        f.an('Head', schlauch(bahn, [a * .30, a * .46, a * .46, a * .40, a * .26], 11, 6))


def bart(f, laenge=.05, seed=3, straehnen=30, voll=.0125):
    """Vollbart aus gewellten Strähnen, laenge in Metern ab dem Kinn"""
    z = np.random.default_rng(seed)
    f.an('Head', kugel((0, -.078, 1.592), (.056, .046, .034)))
    for reihe, (tief, viel, kurz) in enumerate(((1.655, 1., .55), (1.628, .8, .8), (1.600, .55, 1.))):
        for i in range(straehnen // 3):
            u = -1 + 2 * (i + .5) / (straehnen // 3) + z.uniform(-.05, .05)
            seite = u * 74 * (viel * .35 + .65)
            if reihe == 0 and abs(seite) < 24:
                continue
            p, n = f.k.strahl((.4 * math.sin(math.radians(seite)), -.4 * math.cos(math.radians(seite)), tief), (0, -.01, tief))
            l = laenge * kurz * z.uniform(.8, 1.15) * (1 - .45 * abs(u))
            zur_mitte = np.array((-p[0] * .55, -.018 - .012 * math.cos(u), -l))
            welle, w = einheit(np.cross(zur_mitte, n)), z.uniform(0, 6.28)
            bahn = [p + n * .004 + zur_mitte * t + n * .010 * math.sin(3 * t) + welle * .010 * math.sin(w + 7 * t) * (.4 + t) * (1 + laenge * 4) for t in np.linspace(0, 1, 6)]
            f.an('Head', schlauch(bahn, [voll * .7, voll, voll * .95, voll * .75, voll * .25], 13, 7))
    for x in (1, -1):  # Schnurrbart
        f.an('Head', schlauch([(x * .002, -.129, 1.6495), (x * .016, -.128, 1.6465), (x * .032, -.113, 1.6330), (x * .040, -.104, 1.6140)], [.0055, .0085, .008, .003], 11, 7))


def blatt(p, richtung, normale, lang, breit, dick=.0035):
    """Spitzes Blatt, p ist der Stiel"""
    m, b = rahmen(richtung, normale), breit / 2
    v = np.array([(0, 0, 0), (.30, 0, b * .8), (.62, .05, b), (1, .16, 0), (.62, .05, -b), (.30, 0, -b * .8), (.40, .03, 0), (.40, .01, 0)]) * (lang, lang, 1)
    v[6, 1] += dick
    v[7, 1] -= dick
    return richtig((v @ m.T + np.asarray(p, float), np.array([(a, (a + 1) % 6, 6) for a in range(6)] + [((a + 1) % 6, a, 7) for a in range(6)])))


def kranz(f, reihen=3, je=15, lang=.052, seed=5, hoch=34, neigung=9):
    """Lorbeerkranz: Blätter zeigen nach oben und zur Stirnmitte"""
    z = np.random.default_rng(seed)
    for r in range(reihen):
        for i in range(je * 2):
            seite = (i + .5 * (r % 2)) * 180 / je - 180
            h = hoch + (r - 1) * 6 - neigung * (1 - math.cos(math.radians(seite))) * 1.6
            p, n = kopfhaut(f, h, seite, .020)
            vorn = -np.sign(seite or 1) * einheit(np.cross((0, 0, 1), n))
            d = einheit(vorn * z.uniform(.35, .75) + np.array((0, 0, 1.)) * (.75 + .18 * r) + n * z.uniform(.18, .42))
            f.an('Head', blatt(p, d, n, lang * z.uniform(.85, 1.15), lang * .42), f.einzeln)


# ---------------------------------------------------------------- Rüstung und Gewand
def platte(p, unten, normale, breit, lang, dick=.010, spitze=1., n=7):
    """Lasche: oben gerade, unten rund. spitze ist die Höhe der Rundung im Verhältnis zur halben Breite."""
    m = rahmen(unten, normale)  # x nach unten, y nach außen, z quer
    b, h = breit / 2, min(breit / 2 * spitze, lang)
    w = np.linspace(-np.pi / 2, np.pi / 2, n if spitze > .5 else 4)
    rand = np.concatenate([[(0, b), (0, -b)], np.stack([lang - h + h * np.cos(w), b * np.sin(w)], 1)])[:, ::-1]
    mitte = rand.mean(0)
    ringe = [np.stack([(mitte + (rand - mitte) * s)[:, 1], np.full(len(rand), t), (mitte + (rand - mitte) * s)[:, 0]], 1) for s, t in ((1, -dick), (1, dick * .35), (.86, dick))]
    v, f = huelle(ringe)
    return richtig((v @ m.T + np.asarray(p, float), f))


def umfang(f, z, winkel, abstand=0., mitte=(0, .0), weit=.6):
    """Punkt auf der Haut in Höhe z der Ruhepose, winkel 0 ist vorn und 90 die linke Seite"""
    a = math.radians(winkel)
    d, m = np.array((math.sin(a), -math.cos(a), 0)), np.array((mitte[0], mitte[1], z))
    p, _ = f.k.strahl(m + d * weit, m)
    return p + d * abstand, d


def guertel(f, knochen, hoehe, dick=.02, abstand=.0, breit=1.5, n=40, wohin=None):
    """Band um den Rumpf, hoehe(winkel) gibt die Höhe an"""
    p = [umfang(f, hoehe(w), w, abstand)[0] for w in np.linspace(0, 360, n, endpoint=False)]
    f.an(knochen, ringwulst(np.array(p), dick, breit), wohin)


def ringwulst(p, dick, hoch=1., seiten=8):
    """Geschlossener Wulst durch die Punkte p, hoch streckt ihn senkrecht"""
    n = len(p)
    v = []
    for i in range(n):
        t = einheit(p[(i + 1) % n] - p[i - 1])
        a = einheit(np.cross(t, (0, 0, 1)))
        for k in range(seiten):
            w = 2 * math.pi * k / seiten
            v.append(p[i] + dick * (math.cos(w) * a + math.sin(w) * hoch * np.cross(a, t)))
    f = [q for i in range(n) for k in range(seiten) for q in [(i * seiten + k, ((i + 1) % n) * seiten + k, ((i + 1) % n) * seiten + (k + 1) % seiten, i * seiten + (k + 1) % seiten)]]
    return richtig((np.array(v), _drei(f)))


def fransen(p, quer, unten, normale, breit, lang=.028, n=5, r=.0055):
    """Reihe kurzer Quasten an einer Unterkante"""
    orte = [p + quer * breit * ((i + .5) / n - .5) for i in range(n)]
    return zusammen([schlauch([o, o + unten * lang * .55 + normale * r * .6, o + unten * lang], [r * .7, r, r * .5], 3, 4) for o in orte])


def stiefel(f, seite, hoch=.35):
    """Schaft bis zur Wade mit umgeschlagenen Laschen und Riemen, Zehen frei"""
    q, x, nah = ('_l' if seite == L else '_r'), .089 * seite, .115  # nah: sonst trifft der Strahl das andere Bein
    ringe = [[umfang(f, z, w, .009 + .004 * (z > hoch - .03), (x, .035), nah)[0] for w in np.linspace(0, 360, 18, endpoint=False)] for z in np.linspace(.105, hoch, 9)]
    f.an('calf' + q, huelle(ringe))
    for w in range(0, 360, 45):
        p, d = umfang(f, hoch + .004, w, .012, (x, .035), nah)
        f.an('calf' + q, platte(p, d * .35 + (0, 0, -1), d + (0, 0, .2), .058, .070, .008), f.einzeln)
        f.an('calf' + q, kugel(p + d * .022 + (0, 0, -.040), (.013, .013, .015), None, 0), f.einzeln)
    p, d = umfang(f, hoch - .015, 0, .022, (x, .035), nah)
    f.an('calf' + q, kugel(p, (.024, .020, .028)), f.einzeln)
    for z in (.30, .24, .18):
        p, d = umfang(f, z, 0, .014, (x, .035), nah)
        f.an('calf' + q, kugel(p, (.030, .008, .012), None, 1), f.einzeln)
    for a, b in (((.052, -.060, .075), (.128, -.010, .060)), ((.128, -.070, .055), (.052, -.010, .080)), ((.048, -.110, .040), (.132, -.100, .034))):
        a, b = (np.array(k) * (seite, 1, 1) for k in (a, b))
        m = (a + b) / 2
        oben = f.k.strahl(m + (0, -.02, .2), m)[0] + (0, 0, .004)
        f.an('foot' + q, schlauch([a, oben, b], [.007, .008, .007], 9, 6, 1.4))
    f.an('foot' + q, kugel((.089 * seite, -.030, .013), (.048, .130, .014)))


def schurz(f, oben, unten, weit=.03, anzahl=14, tief=.014, n=56, zeilen=8, abstand=.012, knochen='pelvis', dick=.012):
    """Tuch um die Hüften: oben(w) und unten(w) geben die Höhe je Winkel in der Ruhepose, weit den Abstand am Saum"""
    g = []
    for w in np.linspace(0, 360, n, endpoint=False):
        a, b = oben(w), unten(w)
        p, d = umfang(f, a, w, .012)
        q, _ = umfang(f, min(b, .99), w, .012)
        aus = max(np.dot(p[:2], d[:2]), .75 * np.dot(q[:2], d[:2]) + .25 * np.dot(p[:2], d[:2])) + weit
        ziel = np.array((0, 0, b)) + d * aus
        g.append([p + (ziel - p) * t for t in np.linspace(0, 1, zeilen)])
    g = f.aussen(f.ort(knochen, np.array(g)), abstand)
    g = falten(g, anzahl, (.3 * tief, tief, 1.3 * tief), rund=True)
    f.einzeln.append(tuch(g, dick, True))
    return g


def fluegel(p, laengs, federn, normale, lang, tief, n=9, dick=.006):
    """Vogelschwinge aus drei Reihen Federn. laengs: Richtung des Arms, federn: Richtung der Schwungfedern"""
    p, a, b, q = np.asarray(p, float), einheit(laengs), einheit(federn), einheit(normale)
    arm = kurve([p, p + a * lang * .28 + b * -.07 * lang, p + a * lang * .62 + b * .02 * lang, p + a * lang * .86 + b * .20 * lang], 16)
    teile = [schlauch(arm, [lang * .055, lang * .060, lang * .045, lang * .020], 9, 7, .6, q)]
    for reihe, (von, bis, l, z) in enumerate(((.10, 1., 1., 0), (.05, .92, .62, 1), (.02, .85, .34, 2))):
        for i in range(n):
            t = (i + .5) / n
            wo = arm[int((von + (bis - von) * t) * 15)]
            r = einheit(b * (1.05 - .55 * t ** 2) + a * (.05 + .95 * t ** 1.7))
            teile.append(blatt(wo + q * dick * (1.6 * z - 1.2), r, q, tief * l * (.72 + .5 * t), lang * 1.35 / n, dick))
    return teile


def kralle(p, richtung, hoch, r=.05, zehen=3, lang=.075):
    """Pranke mit gebogenen Krallen"""
    p, d, h = np.asarray(p, float), einheit(richtung), einheit(hoch)
    q = np.cross(h, d)
    teile = [kugel(p, (r, r, r * .8), rahmen(d, q), 2)]
    for i in range(zehen):
        w = (i - (zehen - 1) / 2) * .62
        e = einheit(d * math.cos(w) + q * math.sin(w))
        teile.append(schlauch([p, p + e * lang * .75 + h * r * .35, p + e * lang * 1.25 - h * r * .15, p + e * lang * 1.65 - h * r * .75], [r * .5, r * .42, r * .30, r * .05], 10, 7))
    return teile


def gewand(f, ausschnitt=1.452, arm=.30, dick=.014, faltentiefe=.0045):
    """Oberteil eines Kleids: Die Haut wird dort angehoben und in Falten gelegt. Dazu gehört ein rock()."""
    def stoff(p):
        x, y, z = p[:, 0], p[:, 1], p[:, 2]
        weich = lambda t: np.clip(t, 0, 1) ** 2 * (3 - 2 * np.clip(t, 0, 1))
        hals = ausschnitt + .030 * np.abs(x) / .1 - .035 * (y < 0) * (1 - np.clip(np.abs(x) / .12, 0, 1))
        da = weich((hals - z) / .010) * weich((arm - np.abs(x)) / .012) * weich((z - .84) / .05)
        w = np.arctan2(x, -(y - .01))
        lauf = w * 8 + 2.2 * np.sin(z * 9) + 9 * np.abs(x) * (z > 1.12)
        # Unter der Brust ist es gebunden
        band = np.exp(-((z - 1.235) / .011) ** 2 / 2) * (np.abs(x) < .2)
        return da * (dick + faltentiefe * (np.abs(np.sin(lauf)) ** .8 - .4) * (1 - band) + .010 * band)
    f.stoff = stoff


def rock(f, saum=.62, anzahl=15, tiefe=.024, haengt=.10, seite=1.):
    """Rock einer Sitzenden: über Schoß und Schenkel gelegt, hinter den Knien fällt er herab. saum: Anteil am Unterschenkel"""
    bahnen = []
    def punkt(q, t, r, w):
        """Punkt rund ums Bein: t entlang des Knochens, w in Grad, 0 ist vorn und 90 außen"""
        b, u = f.k.ruhe, (('thigh', 'calf'), ('calf', 'foot'))[t > 1]
        a, e = b[u[0] + q][:3, 3], b[u[1] + q][:3, 3]
        s, w = (1 if q == '_l' else -1), math.radians(w)
        return f.ort(u[0] + q, a + (e - a) * (t - (t > 1)) + r * np.array((s * math.sin(w), -math.cos(w), 0)))
    taille = [f.ort('pelvis', umfang(f, 1.075, w, .016)[0]) for w in (112, 80, 45, 15, 0, -15, -45, -80, -112)]
    bahnen.append(taille)
    for t, r in ((.12, .125), (.45, .112), (.80, .096), (1.02, .092)):
        l = [punkt('_l', t, r, w) for w in (115, 80, 35, -5)]
        m = [punkt('_r', t, r, w) for w in (-5, 35, 80, 115)]
        mitte = (l[3] + m[0]) / 2 + (f.ort('thigh_l', f.k.ruhe['thigh_l'][:3, 3] + (0, -.02, 0)) - f.ort('thigh_l', f.k.ruhe['thigh_l'][:3, 3])) * (1. if t < 1 else -.5)
        bahnen.append(l + [mitte] + m)
    for t in (saum * .5, saum):
        unten = []
        for k, p in enumerate(bahnen[4]):
            q = '_l' if k < 4 else '_r'
            bein = f.ort('calf' + q, f.k.ruhe['calf' + q][:3, 3] * (1 - t) + f.k.ruhe['foot' + q][:3, 3] * t) - f.ort('calf' + q, f.k.ruhe['calf' + q][:3, 3])
            fall = np.array((0, 0, -.43 * t))
            unten.append(p + (fall if k == 4 else bein * (1 - haengt * 5 * abs(k - 4) / 4 * .5) + fall * haengt * 5 * abs(k - 4) / 4 * .5) * seite)
        bahnen.append(unten)
    g = f.aussen(flaeche(bahnen, 46, 24), .014)
    f.einzeln.append(tuch(f.aussen(falten(g, anzahl, (.003, .010, .8 * tiefe, tiefe, 1.2 * tiefe), 1.1), .010), .013))
    w = np.radians(np.linspace(70, 290, 9))
    h = [f.ort('pelvis', np.stack([x * np.sin(w), -y * np.cos(w), np.full(9, z)], 1)) for x, y, z in ((.142, .104, 1.085), (.172, .150, 1.010), (.190, .172, .940), (.192, .176, .870), (.180, .160, .800))]
    f.einzeln.append(tuch(falten(f.aussen(flaeche(h, 40, 10), .012), 9, (.002, .007, .010)), .012))


def haartracht(f, knoten=True, seed=2, straehnen=26):
    """Gewelltes, zurückgenommenes Frauenhaar mit Mittelscheitel und Knoten im Nacken"""
    z = np.random.default_rng(seed)
    f.an('Head', kugel((0, .010, 1.738), (.090, .110, .101), None, 3))
    ziel = np.array((0, .125, 1.700))
    for s in (L, R):
        for i in range(straehnen // 2):
            t = (i + .5) / (straehnen // 2)
            hoch, seite = 60 - 58 * t, 14 + 62 * t ** .7
            weg = []
            for j in range(6):
                u = j / 5
                p, n = kopfhaut(f, hoch + (2 - hoch) * u + 26 * math.sin(math.pi * u) * (1 - t), seite + (172 - seite) * u, .010 + .012 * math.sin(math.pi * u))
                weg.append(p + n * .005 * math.sin(7 * u + z.uniform(0, 2)) + (0, 0, .006 * math.sin(9 * u + i)))
            f.an('Head', schlauch([w * (s, 1, 1) for w in weg] + [ziel + (0, 0, .01 * math.cos(i))], [.009, .013, .014, .013, .012, .010], 20, 6))
    if knoten:
        f.an('Head', kugel(ziel + (0, .012, -.004), (.040, .036, .038)))
        for i in range(3):
            f.an('Head', schlauch([ziel + (.040 * math.cos(w + i), .020 + .034 * math.sin(w * 1. + i * 2) * .4, .038 * math.sin(w + i)) for w in np.linspace(0, 5.4, 9)], [.010, .013, .013, .008], 18, 6))


def loewenkopf(s=1., wasser=True):
    """Löwenmaske, schaut nach -y, hinten offen für die Wand; etwa 0,4 m hoch bei s = 1"""
    t = [kugel((0, .02, 0), (.125, .10, .150)), kugel((0, -.075, -.045), (.062, .070, .046)), kugel((0, -.070, -.105), (.045, .050, .022)),
         schlauch([(0, -.060, .080), (0, -.098, .030), (0, -.140, -.018)], [.030, .028, .030], 9, 9), kugel((0, -.146, -.020), (.026, .016, .014))]
    for x in (1, -1):
        t += [kugel((.052 * x, -.082, .035), (.018, .014, .013)), schlauch([(.012 * x, -.095, .060), (.050 * x, -.100, .066), (.090 * x, -.070, .050)], [.012, .016, .010], 9, 7),
              kugel((.034 * x, -.122, -.052), (.034, .030, .028)), kugel((.108 * x, -.030, .118), (.032, .020, .036))]
    for reihe, (r, n, l) in enumerate(((.125, 15, .085), (.160, 17, .100))):
        for i in range(n):
            w = 2 * math.pi * (i + .5 * reihe) / n
            a = np.array((math.sin(w), 0, math.cos(w) * 1.12))
            p = a * r + (0, -.030 + .055 * reihe, 0)
            q = np.array((math.cos(w), 0, -math.sin(w))) * (.030 if i % 2 else -.030)
            t.append(schlauch([p * .8, p + a * l * .35 + (0, -.030, 0), p + a * l * .75 + q + (0, .004, 0), p + a * l * .95 + q * .2 + (0, .020, 0)], [.020, .030, .020, .003], 9, 7))
    v, f = vereinfachen(*verschmelzen(t, .009, 2), 1500)
    aus = [(v * s, f)]
    return aus + ([schlauch(np.array([(0, -.10, -.085), (0, -.175, -.090)]) * s, [.012 * s, .012 * s], 3, 7)] if wasser else [])


def delfin(s=1.):
    """Delfin, wie ihn die Bildhauer der Renaissance sahen: runder Kopf unten, Schwanz in die Höhe geringelt; schaut nach -y"""
    t = [schlauch([(0, -.30, .09), (0, -.17, .13), (0, -.02, .16), (0, .12, .25), (0, .10, .42), (0, -.03, .52), (0, -.02, .66), (0, .08, .74)], [.060, .115, .120, .095, .070, .052, .036, .024], 34, 12),
         schlauch([(0, -.26, .085), (0, -.36, .070), (0, -.42, .085)], [.050, .034, .014], 9, 9, 1.5), schlauch([(0, -.22, .040), (0, -.32, .022), (0, -.37, .028)], [.040, .024, .010], 9, 8, 1.6)]
    for x in (1, -1):
        t += [kugel((.082 * x, -.225, .165), (.024, .026, .022)), schlauch([(.085 * x, -.10, .10), (.175 * x, -.07, .06), (.225 * x, -.01, .055)], [.030, .038, .004], 9, 8, .3),
              schlauch([(0, .06, .73), (.075 * x, .11, .82), (.155 * x, .09, .87)], [.022, .040, .004], 10, 8, .3, (0, 1, 0))]
    for i in range(5):
        p = kurve([(0, -.10, .27), (0, .05, .30), (0, .20, .36)], 5)[i]
        t.append(schlauch([p - (0, .01, .05), p + (0, .035, .045)], [.028, .003], 5, 6, .35, (0, 1, 0)))
    v, f = vereinfachen(*verschmelzen(t, .010, 2), 1700)
    return [(v * s, f)]
