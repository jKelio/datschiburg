"""Baut die Menschen: Körper, Kleidung und Haare aus den freien Daten von MakeHuman, gebunden an das Skelett von figur.glb.
Die Bilder dazu macht figurbilder.py, von dort kommt auch, welches Stück auf welchem Blatt liegt.
blender --background --factory-startup --python werkzeuge/figuren.py -- <MPFB data> <Pakete> assets/figur [name ...]"""
import json
import math
import os
import struct
import sys
import types
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
import figurbilder
import makehuman

HIER = os.path.dirname(os.path.abspath(__file__))
A = np.array
FINGER = ('thumb', 'index', 'middle', 'ring', 'pinky')
# Nummern der Stoffe, figur.gdshader färbt danach
HAUT, AUGE, HAAR, OBERTEIL, AKZENT, HOSE, SCHUH, STRUMPF, SOCKE, HUT, KRAWATTE, BRILLE, WIMPER, BART = range(14)


def einheit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def rahmen(a, b):
    """Drehmatrix mit erster Achse a und zweiter Achse nahe b"""
    a = einheit(a)
    b = einheit(b - a * np.dot(a, b))
    return np.stack([a, b, np.cross(a, b)], 1)


def kuerzeste(a, b):
    """Kleinste Drehung, die a auf b bringt"""
    a, b = einheit(a), einheit(b)
    n, c = np.cross(a, b), np.dot(a, b)
    k = A([[0, -n[2], n[1]], [n[2], 0, -n[0]], [-n[1], n[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


# ---------------------------------------------------------------- Skelett
class Skelett:
    """Knochen von figur.glb: Namen, Eltern und Ruhepose im Raum der Figur"""

    def __init__(s, pfad):
        b = open(pfad, 'rb').read()
        j = json.loads(b[20:20 + struct.unpack('<I', b[12:16])[0]])
        N = j['nodes']
        eltern = {c: i for i, k in enumerate(N) for c in k.get('children', [])}
        s.namen, s.eltern, s.dreh, s.ort = [], [], [], []
        for i in j['skins'][0]['joints']:  # Eltern stehen immer vor ihren Kindern
            x, y, z, w = einheit(N[i].get('rotation', [0, 0, 0, 1]))
            r = A([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            e = N[eltern[i]]['name']
            e = s.namen.index(e) if e in s.namen else -1
            t = A(N[i].get('translation', [0, 0, 0]))
            s.namen.append(N[i]['name'])
            s.eltern.append(e)
            s.ort.append(t if e < 0 else s.ort[e] + s.dreh[e] @ t)
            s.dreh.append(r if e < 0 else s.dreh[e] @ r)
        s.ort = A(s.ort)

    def nr(s, name):
        return s.namen.index(name)


class Haltung:
    """Bringt den Körper mit dem Skelett zusammen. Das Netz bleibt in der Haltung von MakeHuman mit locker gebeugten Armen,
    nur die Knochen ruhen wie in figur.glb mit ausgebreiteten Armen. So verformen sich Schultern und Ellbogen beim
    Gehen kaum, denn die Haltung liegt nahe an den Bewegungen."""

    def __init__(s, sk, daten, v):
        s.sk = sk
        g = {('Head' if n == 'head' else n): p for n, p in daten.gelenke(v).items()}
        P = {n: g[n][0].copy() for n in g if n != 'Root'}
        for f in FINGER:
            for q in '_l', '_r':
                P[f + '_04_leaf' + q] = g[f + '_03' + q][1].copy()
        for q in '_l', '_r':
            P['ball_leaf' + q] = g['ball' + q][1].copy()
        P['root'] = np.zeros(3)
        s.P, s.D = P, {}
        Q = lambda n: sk.ort[sk.nr(n)]
        for q, seite in ('_l', 1.), ('_r', -1.):
            u, f = P['lowerarm' + q] - P['upperarm' + q], P['hand' + q] - P['lowerarm' + q]
            hoch = A((0, -seite, 0.))  # um diese Achse beugt sich der Ellbogen in der Ruhepose
            uq, fq = Q('lowerarm' + q) - Q('upperarm' + q), Q('hand' + q) - Q('lowerarm' + q)
            beuge = einheit(np.cross(u, f))
            s.D['upperarm' + q] = rahmen(uq, hoch) @ rahmen(u, beuge).T
            s.D['lowerarm' + q] = rahmen(fq, hoch) @ rahmen(f, beuge).T
            quer = lambda R: R('index_01' + q) - R('pinky_01' + q)
            s.D['hand' + q] = rahmen(Q('middle_01' + q) - Q('hand' + q), quer(Q)) @ rahmen(P['middle_01' + q] - P['hand' + q], quer(P.get)).T
            for f in FINGER:
                d = s.D['hand' + q]
                for k in '01', '02', '03':
                    n, m = '%s_%s%s' % (f, k, q), '%s_%s%s' % (f, {'01': '02', '02': '03', '03': '04_leaf'}[k], q)
                    d = s.D[n] = kuerzeste(d @ (P[m] - P[n]), Q(m) - Q(n)) @ d
                s.D[f + '_04_leaf' + q] = d
            t, c = P['calf' + q] - P['thigh' + q], P['foot' + q] - P['calf' + q]
            knie = np.cross(t, c) * (1, .2, .2)
            s.D['thigh' + q] = rahmen(Q('calf' + q) - Q('thigh' + q), (1., 0, 0)) @ rahmen(t, knie).T
            s.D['calf' + q] = rahmen(Q('foot' + q) - Q('calf' + q), (1., 0, 0)) @ rahmen(c, knie).T
        # Hüfthöhe über dem Boden in der Ruhepose gibt den Maßstab der Bewegungen vor
        bein = -sum((s.D[n + '_l'] @ (P[m + '_l'] - P[n + '_l']))[1] for n, m in (('thigh', 'calf'), ('calf', 'foot')))
        s.huefte = bein + P['foot_l'][1]
        s.mass = s.huefte / Q('thigh_l')[1]
        P['pelvis'] = (P['thigh_l'] + P['thigh_r']) / 2 + s.mass * (Q('pelvis') - (Q('thigh_l') + Q('thigh_r')) / 2)
        # Ruhepose der neuen Knochen
        s.hebung = s.huefte - P['thigh_l'][1]
        s.ruhe = np.zeros((len(sk.namen), 3))
        for i, n in enumerate(sk.namen):
            e = sk.eltern[i]
            if n == 'pelvis':
                s.ruhe[i] = P[n] + (0, s.hebung, 0)
            elif e >= 0:
                s.ruhe[i] = s.ruhe[e] + s.D.get(sk.namen[e], np.eye(3)) @ (P[n] - P[sk.namen[e]])

    def knoten(s):
        """Knochen als glTF-Knoten: Lage zum Elternknochen"""
        for i, n in enumerate(s.sk.namen):
            e = s.sk.eltern[i]
            r = s.sk.dreh[i] if e < 0 else s.sk.dreh[e].T @ s.sk.dreh[i]
            t = s.ruhe[i] if e < 0 else s.sk.dreh[e].T @ (s.ruhe[i] - s.ruhe[e])
            yield n, e, r, t

    def bindung(s):
        """Kehrwerte der Knochenlagen in der Haltung des Netzes"""
        out = []
        for i, n in enumerate(s.sk.namen):
            r = s.D.get(n, np.eye(3)).T @ s.sk.dreh[i]
            m = np.eye(4)
            m[:3, :3], m[:3, 3] = r.T, -r.T @ s.P[n]
            out.append(m)
        return A(out)

    def pose(s, p, w):
        """Punkte in der Ruhepose des Skeletts, nur zum Nachsehen"""
        out = np.zeros_like(p)
        for i, n in enumerate(s.sk.namen):
            k = w[:, i:i + 1]
            if k.any():
                out += k * ((p - s.P[n]) @ s.D.get(n, np.eye(3)).T + s.ruhe[i])
        return out


# ---------------------------------------------------------------- Netze
class Teil:
    """Dreiecksnetz mit allem, was der Shader braucht. Jeder Punkt trägt seine Knochengewichte. t ist die Lage auf dem Blatt
    je Ecke jedes Dreiecks, denn an Nähten springt sie, mass sagt, wie viele Meter eine Einheit davon ist."""

    def __init__(s, p, f, w, art, uv=None, uv2=None, n=None, schnitt=0, saum=None, t=None, blatt=figurbilder.GLATT, mass=1.):
        s.p, s.f, s.w = np.asarray(p, float), np.asarray(f, int).reshape(-1, 3), np.asarray(w, float)
        s.art = np.full(len(s.p), art) if np.isscalar(art) else np.asarray(art)
        s.schnitt = np.full(len(s.p), schnitt) if np.isscalar(schnitt) else np.asarray(schnitt)
        s.saum = np.ones(len(s.p)) if saum is None else np.asarray(saum, float)  # Abstand zum Rand des Stoffs
        s.uv = np.zeros((len(s.p), 2)) if uv is None else np.asarray(uv, float)
        s.uv2 = np.zeros((len(s.p), 2)) if uv2 is None else np.asarray(uv2, float)
        s.n = normalen(s.p, s.f) if n is None else np.asarray(n, float)
        s.t = np.zeros((len(s.f), 3, 2)) if t is None else np.asarray(t, float)
        s.blatt = np.full(len(s.p), blatt) if np.isscalar(blatt) else np.asarray(blatt)
        s.mass = np.full(len(s.p), mass) if np.isscalar(mass) else np.asarray(mass)

    def nimm(s, flaechen):
        """Nur diese Flächen behalten, übrige Punkte fallen weg"""
        f = s.f[flaechen]
        i, neu = np.unique(f, return_inverse=True)
        return Teil(s.p[i], neu.reshape(-1, 3), s.w[i], s.art[i], s.uv[i], s.uv2[i], s.n[i], s.schnitt[i], s.saum[i], s.t[flaechen], s.blatt[i], s.mass[i])

    def __add__(s, o):
        return Teil(np.concatenate([s.p, o.p]), np.concatenate([s.f, o.f + len(s.p)]), *(np.concatenate([getattr(s, a), getattr(o, a)]) for a in ('w', 'art', 'uv', 'uv2', 'n', 'schnitt', 'saum', 't', 'blatt', 'mass')))

    def baum(s):
        return BVHTree.FromPolygons([tuple(p) for p in s.p], [tuple(map(int, f)) for f in s.f])


def normalen(p, f):
    n = np.zeros_like(p)
    a, b, c = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
    k = np.cross(b - a, c - a)
    for i in range(3):
        np.add.at(n, f[:, i], k)
    return einheit(n)


inseln = figurbilder.inseln


def naht(teil):
    """Punkte, an denen die Lage auf dem Blatt springt"""
    e = np.concatenate([np.stack([teil.f[:, i], teil.f[:, j]], 1) for i, j in ((0, 1), (1, 2), (2, 0))])
    u = np.concatenate([np.concatenate([teil.t[:, i], teil.t[:, j]], 1) for i, j in ((0, 1), (1, 2), (2, 0))])
    um = e[:, 0] > e[:, 1]
    e[um], u[um] = e[um][:, ::-1], u[um][:, [2, 3, 0, 1]]
    o = np.lexsort((e[:, 1], e[:, 0]))
    e, u = e[o], u[o]
    springt = (e[1:] == e[:-1]).all(1) & (abs(u[1:] - u[:-1]).max(1) > 1e-4)
    out = np.zeros(len(teil.p), bool)
    out[e[1:][springt].ravel()] = True
    return out


_strahlen = [einheit(A((math.cos(a) * r, math.sin(a) * r, math.sqrt(1 - r * r)))) for r, n in ((0., 1), (.45, 6), (.8, 9)) for a in 2 * np.pi * np.arange(n) / n]


def verdeckt(teil, decken, weit=.16, frei=0, vor=-.002):
    """Welche Punkte liegen unter den anderen Netzen? Von jedem gehen Strahlen nach außen, höchstens frei davon dürfen
    ins Freie gelangen. Sie beginnen etwas hinter der Fläche (vor), denn enge Kleidung liegt manchmal darauf."""
    b = [d.baum() for d in decken]
    zu = np.zeros(len(teil.p), bool)
    for i, (p, n) in enumerate(zip(teil.p, teil.n)):
        r = rahmen(n, (.3, .8, .52) if abs(n[1]) < .8 else (1, 0, 0))
        offen = 0
        for s in _strahlen:
            d = Vector(r @ (s[2], s[0], s[1]))
            o = Vector(p + n * vor)
            if not any(t.ray_cast(o, d, weit)[0] for t in b):
                offen += 1
                if offen > frei:
                    break
        zu[i] = offen <= frei
    return zu


def rand(f, weg, ringe):
    """Verdeckte Punkte bis auf ein paar Ringe am Rand wegnehmen: liefert die Flächen, die bleiben"""
    bleibt = ~weg
    for _ in range(ringe):
        k = bleibt[f].any(1)
        bleibt[f[k]] = True
    return bleibt[f].all(1) if ringe else bleibt[f].any(1)


def einfacher(teil, ziel, wichtig=None):
    """Mit Blender auf rund ziel Dreiecke vereinfachen, wichtig schont Punkte (1 = unantastbar, dann bleibt vom Rest oft
    nichts übrig). Neue Punkte bekommen Gewichte, Farben und Normale von der Stelle des alten Netzes, auf der sie liegen."""

    if len(teil.f) <= ziel:
        return teil
    m = bpy.data.meshes.new('x')
    m.from_pydata([tuple(p) for p in teil.p], [], [tuple(map(int, f)) for f in teil.f])
    m.uv_layers.new(name='t').data.foreach_set('uv', teil.t.ravel())
    wichtig = np.maximum(np.zeros(len(teil.p)) if wichtig is None else wichtig, .55 * naht(teil))
    o = bpy.data.objects.new('x', m)
    bpy.context.collection.objects.link(o)
    d = o.modifiers.new('d', 'DECIMATE')
    d.ratio = ziel / len(teil.f)
    d.use_collapse_triangulate = True
    g = o.vertex_groups.new(name='w')
    for i, w in enumerate(wichtig):
        g.add([i], float(w), 'REPLACE')
    d.vertex_group, d.invert_vertex_group, d.vertex_group_factor = 'w', True, .002
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    e.calc_loop_triangles()
    p = A([v.co[:] for v in e.vertices])
    f = A([t.vertices[:] for t in e.loop_triangles])
    ecken = np.empty(2 * len(e.loops))
    e.uv_layers['t'].data.foreach_get('uv', ecken)
    ecken = ecken.reshape(-1, 2)[A([t.loops[:] for t in e.loop_triangles])]
    bpy.data.objects.remove(o)
    bpy.data.meshes.remove(m)
    # Zurück auf das alte Netz: nächste Stelle, dort zwischen den drei Ecken mischen
    b = teil.baum()
    q = np.empty(len(p), int)
    for i, x in enumerate(p):
        q[i] = b.find_nearest(Vector(x))[2]
    ecke = teil.f[q]
    g = flaechenanteile(p, *(teil.p[ecke[:, i]] for i in range(3)))
    misch = lambda x: np.einsum('ij,ijk->ik', g, x[ecke])
    e = ecke[np.arange(len(q)), g.argmax(1)]
    return Teil(p, f, misch(teil.w), teil.art[e], misch(teil.uv), misch(teil.uv2), einheit(misch(teil.n)), teil.schnitt[e], misch(teil.saum[:, None])[:, 0], ecken, teil.blatt[e], teil.mass[e])


def flaechenanteile(p, a, b, c):
    """Anteile der drei Ecken an den Punkten p, auf das Dreieck begrenzt"""
    u, v, w = b - a, c - a, p - a
    uu, uv, vv, wu, wv = ((x * y).sum(1) for x, y in ((u, u), (u, v), (v, v), (w, u), (w, v)))
    d = np.maximum(uu * vv - uv * uv, 1e-18)
    s, t = (vv * wu - uv * wv) / d, (uu * wv - uv * wu) / d
    g = np.clip(np.stack([1 - s - t, s, t], 1), 0, 1)
    return g / g.sum(1, keepdims=True)


# ---------------------------------------------------------------- Ausgabe
def schreibe(pfad, haltung, teile, zusatz=None):
    """Alle Teile einer Figur in eine .glb, jedes als eigenes Netz am selben Skelett"""
    bin_, ansichten, zugriffe, netze, knoten = bytearray(), [], [], [], []

    def dazu(arr, ct, typ, ziel=None, norm=False, grenzen=False):
        while len(bin_) % 4:
            bin_.append(0)
        ansichten.append({'buffer': 0, 'byteOffset': len(bin_), 'byteLength': arr.nbytes, **({'target': ziel} if ziel else {})})
        bin_.extend(arr.tobytes())
        d = {'bufferView': len(ansichten) - 1, 'componentType': ct, 'count': len(arr), 'type': typ}
        if norm:
            d['normalized'] = True
        if grenzen:
            d['min'], d['max'] = arr.min(0).tolist(), arr.max(0).tolist()
        zugriffe.append(d)
        return len(zugriffe) - 1
    for i, (n, e, r, t) in enumerate(haltung.knoten()):
        knoten.append({'name': n, 'translation': t.tolist(), 'rotation': quaternion(r)})
        if e >= 0:
            knoten[e].setdefault('children', []).append(i)
    nk = len(knoten)
    haut = {'joints': list(range(nk)), 'inverseBindMatrices': dazu(haltung.bindung().transpose(0, 2, 1).astype(np.float32).reshape(-1, 16), 5126, 'MAT4')}
    kinder = [0]
    for name, t in teile.items():
        # Punkte an den Nähten der Blätter verdoppeln, sonst hätten sie zwei Lagen zugleich
        lage = t.t.reshape(-1, 2) * (1, -1) + (0, 1)  # glTF zählt von oben
        _, erst, neu = np.unique(np.column_stack([t.f.ravel(), np.round(lage * 1e5).astype(int)]), axis=0, return_index=True, return_inverse=True)
        punkt = t.f.ravel()[erst]
        lage, flaechen = lage[erst], neu.reshape(-1)
        t = types.SimpleNamespace(**{a: getattr(t, a)[punkt] for a in ('p', 'n', 'w', 'art', 'schnitt', 'saum', 'uv', 'uv2', 'blatt', 'mass')})
        assert len(punkt) < 65536, name
        # höchstens vier Knochen je Punkt, zusammen genau 255
        j = np.argsort(-t.w, 1, kind='stable')[:, :4]
        g = np.take_along_axis(t.w, j, 1)
        g = np.floor(g / g.sum(1, keepdims=True) * 255 + .5)
        g[:, 0] += 255 - g.sum(1)
        j[g == 0] = 0
        farbe = np.stack([t.art, t.schnitt, np.clip(t.saum / .064, 0, 1) * 255 + .5, t.blatt], 1).astype(np.uint8)
        at = {'POSITION': dazu(t.p.astype(np.float32), 5126, 'VEC3', 34962, grenzen=True), 'NORMAL': dazu(t.n.astype(np.float32), 5126, 'VEC3', 34962),
              'TEXCOORD_0': dazu(lage.astype(np.float32), 5126, 'VEC2', 34962), 'TEXCOORD_1': dazu(t.uv.astype(np.float32), 5126, 'VEC2', 34962),
              'TEXCOORD_2': dazu(t.uv2.astype(np.float32), 5126, 'VEC2', 34962), 'TEXCOORD_3': dazu(np.stack([t.mass, 0 * t.mass], 1).astype(np.float32), 5126, 'VEC2', 34962),
              'COLOR_0': dazu(farbe, 5121, 'VEC4', 34962, norm=True), 'JOINTS_0': dazu(j.astype(np.uint8), 5121, 'VEC4', 34962),
              'WEIGHTS_0': dazu(g.astype(np.uint8), 5121, 'VEC4', 34962, norm=True)}
        netze.append({'name': name, 'primitives': [{'attributes': at, 'indices': dazu(flaechen.astype(np.uint16), 5123, 'SCALAR', 34963), 'material': 0}]})
        kinder.append(len(knoten))
        knoten.append({'name': name, 'mesh': len(netze) - 1, 'skin': 0})
    knoten.append({'name': 'Armature', 'children': kinder, **({'extras': zusatz} if zusatz else {})})
    j = json.dumps({'asset': {'version': '2.0', 'generator': 'figuren.py'}, 'scene': 0, 'scenes': [{'nodes': [len(knoten) - 1]}], 'nodes': knoten, 'meshes': netze, 'skins': [haut],
                    'materials': [{'name': 'Figur', 'pbrMetallicRoughness': {'metallicFactor': 0, 'roughnessFactor': 1}}], 'accessors': zugriffe, 'bufferViews': ansichten,
                    'buffers': [{'byteLength': len(bin_)}]}, separators=(',', ':')).encode()
    j += b' ' * (-len(j) % 4)
    bin_ += b'\0' * (-len(bin_) % 4)
    with open(pfad, 'wb') as d:
        d.write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(bin_)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(bin_), 0x004E4942) + bin_)


def quaternion(r):
    w = math.sqrt(max(0, 1 + r[0, 0] + r[1, 1] + r[2, 2])) / 2
    x = math.copysign(math.sqrt(max(0, 1 + r[0, 0] - r[1, 1] - r[2, 2])) / 2, r[2, 1] - r[1, 2])
    y = math.copysign(math.sqrt(max(0, 1 - r[0, 0] + r[1, 1] - r[2, 2])) / 2, r[0, 2] - r[2, 0])
    z = math.copysign(math.sqrt(max(0, 1 - r[0, 0] - r[1, 1] + r[2, 2])) / 2, r[1, 0] - r[0, 1])
    return (A((x, y, z, w)) / math.sqrt(x * x + y * y + z * z + w * w)).tolist()


# ---------------------------------------------------------------- Figuren
# Gemalt wird in den Koordinaten eines mittleren Körpers, des Eichkörpers. Lippen, Brauen, Nähte und Taschen liegen darin
# bei allen Figuren an derselben Stelle: uv = (x, y), uv2 = (z, s). s läuft den Arm entlang: 0 Schulter, 1 Ellbogen,
# 2 Handgelenk, am Rumpf 0. In der Datei stehen Lage auf dem Blatt, uv, uv2 und mass als TEXCOORD_0 bis TEXCOORD_3.
# Farbe: R = Stoff, G = Schnitt, B = Abstand zum Saum (1 = 64 mm), A = Nummer des Blatts aus figurbilder.py.
SCHULTER, ELLBOGEN, HANDGELENK = A((.172, 1.336, .021)), A((.334, 1.154, .022)), A((.456, 1.031, .184))


def armlauf(p):
    """s für Punkte des Eichkörpers"""
    q = p * (1, 1, 1)
    q[:, 0] = abs(q[:, 0])
    t1 = (q - SCHULTER) @ (ELLBOGEN - SCHULTER) / ((ELLBOGEN - SCHULTER) ** 2).sum()
    t2 = (q - ELLBOGEN) @ (HANDGELENK - ELLBOGEN) / ((HANDGELENK - ELLBOGEN) ** 2).sum()
    return np.where(t2 > 0, 1 + t2, np.clip(t1, 0, 1))


class Mensch:
    """Ein Körper samt Skelett. Er selbst wird nie ausgegeben, nur die Haut, die neben der Kleidung zu sehen ist."""

    def __init__(s, daten, sk, regler, name, sohle=.022):
        s.d, s.sk, s.blatt, s.mann = daten, sk, figurbilder.blatt(name), regler['mann'] > .5
        s.v = daten.koerper(**regler)
        s.v[:, 1] += sohle - s.v[:makehuman.HAUT, 1].min()
        s.eich = daten.koerper(.5, .5)
        s.eich[:, 1] -= s.eich[:makehuman.HAUT, 1].min()
        s.w = daten.gewichtstafel(sk.namen)
        s.h = Haltung(sk, daten, s.v)
        s.armig = [i for i, n in enumerate(sk.namen) if n.split('_')[0] in FINGER + ('upperarm', 'lowerarm', 'hand')]
        s.haut = s._haut()

    def malen(s, p, w):
        lauf = np.where(w[:, s.armig].sum(1) > .3, armlauf(p), 0)
        return p[:, :2], np.stack([p[:, 2], lauf], 1)

    def _haut(s):
        """Haut nach Gegenden: Kopf mit Hals, ganze Arme, nur Hände, Unterschenkel. Rumpf, Hüfte und Oberschenkel werden
        gar nicht erst übernommen."""
        n = makehuman.HAUT
        f = makehuman.dreiecke([s.d.f[k] for k in s.d.haut])
        t = Teil(s.v[:n], f, s.w[:n], HAUT, *s.malen(s.eich[:n], s.w[:n]), t=figurbilder.hautlage(s.d.uv[makehuman.dreiecke([s.d.fuv[k] for k in s.d.haut])]), blatt=s.blatt, mass=1.5)
        t.saum[:] = 0  # bei Haut steht hier, wie weit ein Punkt im Vollbart liegt
        x, y, z, lauf = abs(t.uv[:, 0]), t.uv[:, 1], t.uv2[:, 0], t.uv2[:, 1]
        arm = s.w[:n, s.armig].sum(1)
        kopf = t.nimm(((y > 1.33) & (arm < .5))[f].all(1))
        kopf = kopf.nimm(rand(kopf.f, verdeckt(kopf, [kopf], .05, 0, .001), 2))  # Mundhöhle und Nase von innen braucht niemand
        x, y, z = abs(kopf.uv[:, 0]), kopf.uv[:, 1], kopf.uv2[:, 0]
        wichtig = np.where((y > 1.47) & (z > .09) & (x < .055), .95, np.where((y > 1.49) & (y < 1.58) & (x > .062), .8, np.where(y > 1.6, .1, .3)))  # Gesicht, Ohren, Schädel, Rest
        wichtig[(abs(y - 1.5028 + 2.8 * x * x) < .012) & (x < .034) & (z > .100)] = 1  # sonst reißen die Mundwinkel auf
        arme = t.nimm((lauf > .2)[f].all(1))
        # Mund schließen
        spalt = np.exp(-((y - 1.5028 + 2.8 * x * x) / .0022) ** 2) * (z > .13) * (x < .026)
        kopf.p[:, 1] += .0014 * spalt * np.clip(kopf.n[:, 1] * 1.6, -1, 1)
        return dict(kopf=einfacher(kopf, 3600, wichtig), arme=einfacher(arme, 1800, np.where(arme.uv2[:, 1] > 1.9, .95, .1)),
                    haende=einfacher(t.nimm((lauf > 1.72)[f].all(1)), 1200), beine=einfacher(t.nimm(((t.uv[:, 1] < .60) & (arm < .1))[f].all(1)), 1200))

    def kleid(s, name, art, insel=None):
        """Kleidungsstück auf diesem Körper. insel = Nummern der zusammenhängenden Stücke, die gebraucht werden"""
        k = s.d.kleid(name) if isinstance(name, str) else name
        w = np.maximum(np.einsum('ijk,ij->ik', s.w[k['ref']], k['gew']), 0)
        w /= w.sum(1, keepdims=True)
        lage = k['uv'][makehuman.dreiecke(k['fuv'])] if 'fuv' in k else k.get('t')
        t = Teil(s.d.anpassen(k, s.v), makehuman.dreiecke(k['f']), w, art, *s.malen(s.d.anpassen(k, s.eich), w), t=lage, blatt=figurbilder.blatt(k.get('name')))
        if insel is not None:
            t = t.nimm(np.isin(inseln(len(t.p), t.f), insel)[t.f[:, 0]])
        if 'fuv' in k:
            kreuz = lambda a: np.linalg.norm(np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), axis=1).sum()
            t.mass[:] = math.sqrt(kreuz(t.p[t.f]) / max(kreuz(np.concatenate([t.t, 0 * t.t[..., :1]], 2)), 1e-9))
        return t

    def binde(s, p, f, bezug, t=None):
        """Selbst gebautes Netz, entworfen am Eichkörper, wie ein Kleidungsstück an den Körper binden.
        bezug = zwei Punktnummern je Achse, deren Abstand den Maßstab vorgibt"""
        n = makehuman.HAUT
        g = makehuman.dreiecke([s.d.f[k] for k in s.d.haut])
        b = BVHTree.FromPolygons([tuple(q) for q in s.eich[:n]], [tuple(map(int, q)) for q in g])
        ref = g[[b.find_nearest(Vector(q))[2] for q in p]]
        gew = flaechenanteile(p, *(s.eich[ref[:, i]] for i in range(3)))
        ab = p - np.einsum('ijk,ij->ik', s.eich[ref], gew)
        return dict(f=[list(q) for q in f], t=t, ref=ref, gew=gew, ab=ab, skala=[(a, c, abs(s.eich[a, i] - s.eich[c, i])) for i, (a, c) in enumerate(bezug)])

    def augen(s):
        """Zwei Augäpfel, vorn halb zu sehen, das Bild liegt von vorn darauf"""
        out = []
        for g in 'helper-l-eye', 'helper-r-eye':
            f = makehuman.dreiecke([s.d.f[k] for k in s.d.gruppen[g]])
            i, f = np.unique(f, return_inverse=True)
            p = s.v[i]
            m = (p.min(0) + p.max(0)) / 2
            q = (p - m) / (np.ptp(p, axis=0) / 2)
            f = f.reshape(-1, 3)
            t = Teil(p, f, s.w[i], AUGE, q[:, :2], np.stack([q[:, 2], np.zeros(len(p))], 1), t=figurbilder.feldlage(q[f][..., :2] * (np.sign(m[0]) * .5, .5) + .5, figurbilder.AUGE), blatt=s.blatt)
            out.append(t.nimm(q[t.f][:, :, 2].min(1) > .05))
        return out[0] + out[1]


    def wimpern(s):
        t = s.kleid('eyelashes02' if s.mann else 'eyelashes01', WIMPER)
        t.t, t.blatt[:] = figurbilder.feldlage(t.t, figurbilder.WIMPERN), s.blatt
        return t


def saeumen(t):
    """Abstand jedes Punkts zum nächsten Rand des Stoffs merken, danach zeichnet der Shader Säume und Bündchen"""
    k, frei = nachbarn(len(t.p), t.f)
    k = k[frei]
    if len(k):  # Knopflöcher und andere kleine Öffnungen zählen nicht
        ring = inseln(len(t.p), np.stack([k[:, 0], k[:, 1], k[:, 1]], 1))[k[:, 0]]
        lang = np.bincount(ring, np.linalg.norm(t.p[k[:, 0]] - t.p[k[:, 1]], axis=1))
        k = k[lang[ring] > .2]
    a, b = t.p[k[:, 0]], t.p[k[:, 1]]
    t.saum[:] = 1.
    for i, p in enumerate(t.p) if len(a) else ():
        g = np.clip(((p - a) * (b - a)).sum(1) / np.maximum(((b - a) ** 2).sum(1), 1e-12), 0, 1)
        t.saum[i] = np.linalg.norm(a + (b - a) * g[:, None] - p, axis=1).min()
    return t


def nachbarn(n, f):
    k = np.unique(np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1), axis=0, return_counts=True)
    return k[0], k[1] == 1


def glaetten(t, runden, staerke=.5, fest=None):
    """Unebenheiten glätten. Ränder glätten sich nur in sich, fest (0 bis 1) hält Punkte an ihrem Ort"""
    k, rand_ = nachbarn(len(t.p), t.f)
    am = np.zeros(len(t.p), bool)
    am[k[rand_].ravel()] = True
    nimm = np.concatenate([k, k[:, ::-1]])
    nimm = nimm[~am[nimm[:, 0]] | (am[nimm[:, 1]] & np.concatenate([rand_, rand_]))]
    frei = staerke * (1 - (np.zeros(len(t.p)) if fest is None else fest))[:, None]
    z = np.maximum(np.bincount(nimm[:, 0], minlength=len(t.p)), 1)[:, None]
    q = np.concatenate([t.p, t.uv, t.uv2], 1)  # auch die Malkoordinaten, sonst laufen Streifen im Zickzack
    for _ in range(runden):
        m = np.zeros_like(q)
        np.add.at(m, nimm[:, 0], q[nimm[:, 1]])
        q = q + frei * (m / z - q)
    t.p, t.uv, t.uv2 = q[:, :3], q[:, 3:5], q[:, 5:]
    t.n = normalen(t.p, t.f)
    return t


def heraus(t, unten, luft, tief=.06, umkreis=.03, schub_max=1.):
    """Punkte so weit nach außen schieben, dass sie überall mindestens luft vor den Netzen unten liegen. Die Nachbarn im
    Umkreis gehen mit, sonst fallen Taschen, Knopfleisten und Kragen mit dem Stoff darunter zusammen."""
    luft = np.broadcast_to(luft, len(t.p))
    for u in unten:
        b = u.baum()
        schub, richtung = np.zeros(len(t.p)), np.zeros_like(t.p)
        for i, p in enumerate(t.p):
            q, n, _, d = b.find_nearest(Vector(p), tief)
            a = np.dot(p - A(q), A(n)) if q is not None else 0
            if q is not None and abs(a) >= .5 * d:  # sonst liegt der Punkt neben dem Rand des anderen Netzes
                schub[i], richtung[i] = min(max(0, luft[i] - a), schub_max), n
        kd = KDTree(len(t.p))
        for i, p in enumerate(t.p):
            kd.insert(Vector(p), i)
        kd.balance()
        neu = schub.copy()
        for i in np.where(schub > 0)[0]:
            for _, j, d in kd.find_range(Vector(t.p[i]), umkreis):
                x = schub[i] * (1 - (d / umkreis) ** 2)
                if x > neu[j]:
                    neu[j] = x
                    if not richtung[j].any():
                        richtung[j] = richtung[i]
        t.p = t.p + neu[:, None] * richtung
    t.n = normalen(t.p, t.f)
    return t


def schritt(m, t, beine):
    """Punkte eines Netzes mitten im Schritt und die Drehung an jedem Punkt. beine = Winkel von Hüfte (vor) und Knie, links und rechts"""
    p, r = t.p.copy(), np.tile(np.eye(3), (len(t.p), 1, 1))
    dreh = lambda a: A([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    for q, (h, k) in zip(('_l', '_r'), beine):
        R, S, o, u = dreh(-h), dreh(k - h), m.h.P['thigh' + q], m.h.P['calf' + q]
        wade = t.w[:, [m.sk.nr(n + q) for n in ('calf', 'foot', 'ball', 'ball_leaf')]].sum(1)
        for w, D, a, b in (t.w[:, m.sk.nr('thigh' + q)], R, o, o), (wade, S, u, o + R @ (u - o)):
            p += w[:, None] * ((t.p - a) @ D.T + b - t.p)
            r += w[:, None, None] * (D - np.eye(3))
    return p, r


def im_gehen(m, t, unten, luft):
    """Wie heraus, aber mitten im Schritt, denn dann stechen Hose und Knie zuerst durch den Saum"""
    vor, zurueck, hoch, steht = (.50, .15), (-.35, .55), (.40, 1.0), (0., 0.)
    k = nachbarn(len(t.p), t.f)[0]
    k = np.concatenate([k, k[:, ::-1]])
    zahl = 1 + np.bincount(k[:, 0], minlength=len(t.p))[:, None]
    for beine in (vor, zurueck), (zurueck, vor), (hoch, steht), (steht, hoch):
        p, r = schritt(m, t, beine)
        q = Teil(p.copy(), t.f, t.w, 0)
        for u in unten:
            heraus(q, [Teil(schritt(m, u, beine)[0], u.f, u.w, 0)], luft)
        schub = np.einsum('ijk,ik->ij', np.linalg.inv(r), q.p - p)
        for _ in range(5):  # weich verteilen, sonst wird der Saum zackig
            s = schub.copy()
            np.add.at(s, k[:, 0], schub[k[:, 1]])
            schub = s / zahl
        t.p = t.p + schub
    t.n = normalen(t.p, t.f)
    return t


def gewichte(p, von):
    """Knochengewichte an der nächsten Stelle eines anderen Netzes"""
    b = von.baum()
    e = von.f[[b.find_nearest(Vector(x))[2] for x in p]]
    return np.einsum('ij,ijk->ik', flaechenanteile(p, *(von.p[e[:, i]] for i in range(3))), von.w[e])


def weich(a, b, x):
    x = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def gitter(p):
    """Dreiecke eines Rasters von Punkten, Form (Zeilen, Spalten, 3)"""
    z, s = p.shape[:2]
    n = np.arange(z * s).reshape(z, s)
    a, b, c, d = n[:-1, :-1].ravel(), n[:-1, 1:].ravel(), n[1:, 1:].ravel(), n[1:, :-1].ravel()
    return p.reshape(-1, 3), np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])


def stofflage(p, f):
    """Lage auf dem Stoff in Metern für ein Raster: die mittleren Wege entlang der Zeilen und der Spalten"""
    weg = lambda q: np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=-1).mean(1))])
    u, v = np.meshgrid(weg(p), weg(p.transpose(1, 0, 2)), indexing='ij')
    return np.stack([u.ravel(), v.ravel()], 1)[f]


def schlauch(weg, r, ecken=5):
    """Dünner Schlauch entlang der Punkte weg, r = Halbmesser je Punkt. Beide Enden laufen spitz zu"""
    weg, r = A(weg, float), np.broadcast_to(r, len(weg)).copy()
    d = einheit(np.gradient(weg, axis=0))
    q = einheit(np.cross(d, (.0, .1, 1.)))
    h = np.cross(d, q)
    w = np.linspace(0, 2 * np.pi, ecken + 1)
    r[0] = r[-1] = 0
    return gitter(weg[:, None] + r[:, None, None] * (np.cos(w)[None, :, None] * q[:, None] + np.sin(w)[None, :, None] * h[:, None]))



def hoodie(m, unten):
    """Kapuzenpulli: weites Langarmshirt mit Bündchen, dazu Kapuze und Kordeln. Entworfen am Eichkörper."""
    t = m.kleid('male_casualsuit02', OBERTEIL, [886])
    y, lauf = t.uv[:, 1], t.uv2[:, 1]
    glaetten(t, 12, .5)
    bund = np.maximum(weich(.885, .87, y), weich(1.84, 1.88, lauf))
    weit = .015 + .010 * weich(1.0, .90, y) + .005 * weich(1.5, 1.8, lauf) - .008 * weich(1.30, 1.42, y) * (lauf < .05)
    t.p += t.n * (weit * (1 - bund) + .006 * bund)[:, None]
    heraus(t, [m.haut['kopf'], m.haut['arme']] + unten, np.where(bund > .5, .005, .010))
    glaetten(t, 2, .4, bund)
    return [t, kapuze(m, t)] + kordeln(m, t)


def kapuze(m, t):
    """Kapuze, die auf dem Rücken liegt. Sie folgt der Fläche des Pullis t: Strahlen aus der Brustmitte in jede Richtung
    sagen, wo er ist, darüber liegt der Stoff verschieden dick."""
    b = t.baum()
    mitte = (m.h.P['upperarm_l'] + m.h.P['upperarm_r']) / 2 + (0, -.05, 0)
    hals = lambda f: A((math.sin(f), 0, -math.cos(f)))
    zeilen = []
    for f in np.linspace(-2.75, 2.75, 45):
        aus = hals(f)
        hinten, vorn = math.exp(-(f / .95) ** 2), float(weich(1.5, 2.7, abs(f)))
        # Halsausschnitt des Pullis in dieser Richtung: von oben her die erste Höhe, in der er getroffen wird
        for w in np.radians(np.arange(86, 20, -1.)):
            d = aus * math.cos(w) + A((0, math.sin(w), 0))
            q = b.ray_cast(Vector(mitte), Vector(d), .6)[0]
            if q is not None:
                break
        rand_ = A(q)
        lang = .035 + .035 * (1 - vorn) + .15 * hinten
        dick = .012 + .012 * (1 - vorn) + .026 * hinten
        z = [rand_ + aus * .004 + (0, -.012, 0), rand_ + aus * .003 + (0, .004, 0), rand_ + aus * (.3 * dick) + (0, .010 + .012 * hinten, 0)]
        weg, w0 = 0., w
        ziele = [.0, .12, .3, .5, .7, .85, .95, 1.]
        profil = [.75, 1., 1.05, 1.1, 1.12, .95, .55, -.35]
        letzte = rand_
        while ziele:
            w -= math.radians(.5)
            d = aus * math.cos(w) + A((0, math.sin(w), 0))
            q, n, _, _ = b.ray_cast(Vector(mitte), Vector(d), .6)
            if q is None or w < -.6:
                q, n = Vector(letzte), Vector(d)
                weg = 9.
            weg += np.linalg.norm(A(q) - letzte)
            letzte = A(q)
            while ziele and weg >= ziele[0] * lang:
                ziele.pop(0)
                z.append(letzte + einheit(A(n) + d * .6) * dick * profil.pop(0))
        zeilen.append(z)
    p, f = gitter(A(zeilen))
    k = Teil(p, f[:, ::-1], np.zeros((len(p), len(m.sk.namen))), OBERTEIL, t=stofflage(A(zeilen), f[:, ::-1]))
    k = uebernimm(k, t)
    glaetten(k, 1, .4)
    return k


def uebernimm(k, von):
    """Gewichte und Malkoordinaten von der nächsten Stelle eines anderen Netzes übernehmen"""
    b = von.baum()
    e = von.f[[b.find_nearest(Vector(p))[2] for p in k.p]]
    g = flaechenanteile(k.p, *(von.p[e[:, i]] for i in range(3)))
    k.w, k.uv, k.uv2 = (np.einsum('ij,ijk->ik', g, x[e]) for x in (von.w, von.uv, von.uv2))
    return k


def kordeln(m, t):
    """Zwei Kordeln vorn aus dem Kapuzenrand"""
    b, out = t.baum(), []
    oben = m.h.P['neck_01'][1] - .045
    for s, lang in (1, .155), (-1, .135):
        weg = []
        for i in range(9):
            a = i / 8
            q = b.ray_cast(Vector((s * (.034 + .010 * a - .012 * a * a), oben - lang * a, 1)), Vector((0, 0, -1)), 2)[0]
            weg.append(A(q) + (0, 0, .0045))
        p, f = schlauch(weg, [.0026] * 7 + [.0042, .0036])
        out.append(uebernimm(Teil(p, f, np.zeros((len(p), len(m.sk.namen))), AKZENT), t))
    return out


def haare(m, name, ziel, ohne=None):
    """Frisur. Die Normalen zeigen zum Teil vom Kopf weg, sonst zerfällt das Licht auf den Strähnen in Splitter.
    ohne(p) = Strähnen, die ganz in diesem Bereich beginnen, fallen weg"""
    t = m.kleid(name, HAAR)
    if ohne:
        nr = inseln(len(t.p), t.f)
        weg = [i for i in np.unique(nr) if ohne(np.concatenate([t.uv[nr == i], t.uv2[nr == i][:, :1]], 1))]
        t = t.nimm(~np.isin(nr, weg)[t.f[:, 0]])
    t = einfacher(t, ziel)
    mitte = m.h.P['Head'] + (0, .07, .02)
    aussen = einheit(t.p - mitte)
    t.n = einheit(np.where((t.n * aussen).sum(1, keepdims=True) < 0, -t.n, t.n) + .9 * aussen)
    return t


def anlegen(h, drauf, luft):
    """Zopf Stück für Stück als Ganzes vor den Rücken schieben, dann bleibt er rund"""
    wo = np.where(h.uv[:, 1] < 1.49)[0]
    noetig = np.zeros(len(wo))
    for u in drauf:
        b = u.baum()
        for i, p in enumerate(h.p[wo]):
            q, n, _, _ = b.find_nearest(Vector(p), .15)
            if q is not None and n[2] < -.2:
                noetig[i] = max(noetig[i], (luft - np.dot(p - A(q), A(n))) / -n[2])
    y = h.p[wo, 1]
    stufen = np.arange(y.min(), y.max() + .01, .01)
    s = A([noetig[abs(y - a) < .02].max(initial=0) for a in stufen])
    s = np.convolve(np.pad(s, 4, 'edge'), np.ones(9) / 9, 'valid')
    h.p[wo, 2] -= np.interp(y, stufen, s) * weich(1.49, 1.46, h.uv[wo, 1])
    return h


def abschneiden(t, d):
    """Netz an der Linie d = 0 sauber abschneiden, d je Punkt, was größer ist, bleibt"""
    innen = d[t.f] > 0
    zahl = innen.sum(1)
    neu, paare, f, lage = {}, [], [tuple(x) for x in t.f[zahl == 3]], list(t.t[zahl == 3])

    def schnitt(a, b):
        k = (min(a, b), max(a, b))
        if k not in neu:
            neu[k] = len(t.p) + len(paare)
            paare.append(k)
        return neu[k]
    for q, drin, u in zip(t.f, innen, t.t):
        n = drin.sum()
        if n in (1, 2):
            i = int(np.where(drin if n == 1 else ~drin)[0][0])
            a, b, c = q[i], q[(i + 1) % 3], q[(i + 2) % 3]
            ua, ub, uc = u[i], u[(i + 1) % 3], u[(i + 2) % 3]
            x, y = schnitt(a, b), schnitt(a, c)
            ux, uy = ua + (ub - ua) * d[a] / (d[a] - d[b]), ua + (uc - ua) * d[a] / (d[a] - d[c])
            f += [(a, x, y)] if n == 1 else [(x, b, c), (x, c, y)]
            lage += [(ua, ux, uy)] if n == 1 else [(ux, ub, uc), (ux, uc, uy)]
    if not paare:
        return t.nimm(zahl == 3)
    i, j = A(paare).T
    g = (d[i] / (d[i] - d[j]))[:, None]
    m = lambda x: np.concatenate([x, x[i] * (1 - g) + x[j] * g])
    o = np.where(d[i] > 0, i, j)
    r = Teil(m(t.p), f, m(t.w), np.concatenate([t.art, t.art[o]]), m(t.uv), m(t.uv2), einheit(m(t.n)), np.concatenate([t.schnitt, t.schnitt[o]]), m(t.saum[:, None])[:, 0],
             A(lage), np.concatenate([t.blatt, t.blatt[o]]), np.concatenate([t.mass, t.mass[o]]))
    return r.nimm(np.ones(len(r.f), bool))


def hinein(t, unten, luft, wo):
    """Gegenstück zu heraus: Punkte aus wo hinter die Netze unten schieben, für alles, was im Bund steckt"""
    for u in unten:
        b = u.baum()
        for i in np.where(wo)[0]:
            q, n, _, _ = b.find_nearest(Vector(t.p[i]), .08)
            if q is not None:
                a = np.dot(t.p[i] - A(q), A(n))
                if a > -luft:
                    t.p[i] -= (a + luft) * A(n)
    t.n = normalen(t.p, t.f)
    return t


# ---------------------------------------------------------------- Kleiderschrank
# Stücke eines Pakets als (Nummer der Insel, Stoff), dazu der Schnitt für den Shader und die Zahl der Dreiecke
OBEN = {
    'pulli': None,  # selbst gebaut, siehe hoodie()
    'shirt': ('male_casualsuit02', [(886, OBERTEIL)], 1, 2400),
    'hemd': ('male_casualsuit03', [(0, OBERTEIL)], 2, 3100),
    'tshirt': ('male_casualsuit06', [(0, OBERTEIL)], 1, 2400),
    'polo': ('namuhekam_male_polo_shirt', [(0, OBERTEIL), (64, OBERTEIL)], 7, 2700),  # ohne die lose Blende am Saum
    'jacke': ('male_casualsuit05', [(236, OBERTEIL), (0, OBERTEIL), (1545, AKZENT)], 3, 3400),
    'strick': ('toigo_fisherman_sweater', [(0, OBERTEIL)], 4, 3200),
    'sakko': ('toigo_male_suit_3', [(1831, OBERTEIL), (1065, AKZENT), (390, KRAWATTE)], 5, 3400),

    'damenshirt': ('female_casualsuit01', [(0, OBERTEIL)], 1, 2100),
    'bluse': ('female_elegantsuit01', [(395, OBERTEIL)], 2, 3000),
    'steckshirt': ('toigo_basic_tucked_t-shirt', [(0, OBERTEIL)], 1, 2100),
    'blazer': ('toigo_female_suit_2', [(1831, OBERTEIL), (1065, AKZENT)], 5, 3400),
    'kleid': ('toigo_shift_dress', [(0, OBERTEIL)], 6, 2900),
}
GESTECKT = ('steckshirt',)  # endet über der Hüfte, braucht also einen hohen Bund
UNTEN = {
    'jeans': ('male_casualsuit02', [(0, HOSE)], 0, 2100),
    'kurz': ('male_casualsuit02', [(0, HOSE)], 3, 1500),
    'wollhose': ('toigo_wool_pants', [(0, HOSE)], 1, 2100),
    'pluderhose': ('toigo_harem_pants', [(0, HOSE)], 1, 2200),
    'anzughose': ('toigo_male_suit_3', [(6268, HOSE)], 1, 2100),
    'rock': ('toigo_female_suit', [(3549, HOSE)], 2, 1200),
    'langrock': ('toigo_long_full_skirt', [(0, HOSE)], 2, 2500),
    'stufenrock': ('toigo_tiered_skirt', [(0, HOSE)], 2, 2900),
    'beine': None,  # nur Beine und Schuhe, zum Kleid
}
HOCH = ('wollhose', 'pluderhose', 'langrock', 'stufenrock')
WEIT = ('langrock', 'stufenrock')  # nur zu Oberteilen, die knapp anliegen
ENG = ('steckshirt', 'damenshirt', 'bluse', 'strick', 'tshirt')
LANGHAAR = ('lang', 'pferdeschwanz', 'zopf')  # vertragen sich nicht mit einer Kapuze
SCHUHE = {  # am Ende: bis zu dieser Höhe steckt der Fuß unsichtbar im Schuh
    'turnschuh': ('shoes02', [(0, SCHUH), (4, SCHUH), (1306, SOCKE), (1450, SOCKE)], 0, 1500, .08),
    'halbschuh': ('shoes01', [(0, SCHUH), (717, SCHUH), (1434, SOCKE), (1578, SOCKE)], 1, 1500, .08),
    'stiefelette': ('toigo_ankle_boots_female', [(0, SCHUH), (1042, SCHUH)], 2, 1500, .115),
    'boots': ('toigo_ankle_boots_male', [(0, SCHUH), (1042, SCHUH)], 2, 1500, .15),
    'ballerina': ('toigo_ballet_flats', [(0, SCHUH), (2279, SCHUH)], 3, 1500, .012),
}
BRILLE_ = 'spamrakuen_tbm_glasses_frames_01'
FRISUREN = {
    'kurz': ('short01', 3700), 'glatt': ('short02', 3400),
    'scheitel': ('short03', 1900), 'stoppel': ('short04', 1300), 'kraus': None, 'kranz': ('short04', 1300),
    'bob': ('bob02', 2300), 'bob_schraeg': ('bob01', 4400), 'pferdeschwanz': ('ponytail01', 3800), 'zopf': ('braid01', 3600), 'lang': ('long01', 4000), 'dutt': ('ponytail01', 2600),
    'bob_kinn': ('toigo_curled_under_bob', 2900), 'bob_pony': ('toigo_blunt_bob_with_bangs', 3600),
}


def stueck(m, eintrag):
    """Die Inseln eines Eintrags, je Stoff ein Netz"""
    quelle, liste, schnitt, *_ = eintrag
    out = {}
    for nr, stoff in liste:
        t = saeumen(m.kleid(quelle, stoff, [nr]))
        t.schnitt[:] = schnitt
        out[stoff] = out[stoff] + t if stoff in out else t
    return list(out.values())


def oberteil(m, name, unten):
    """Liefert die feinen Netze eines Oberteils mit ihren Dreieckszahlen, das erste ist das große"""
    if name == 'pulli':
        t = hoodie(m, unten)
        return [(saeumen(saum_folgt(m, t[0], unten)), 2300)] + [(x, 9999) for x in t[1:]]
    t, *drunter = stueck(m, OBEN[name])
    if name == 'polo':
        t = saeumen(abschneiden(t, t.uv[:, 1] - .888))  # der Rand des Netzes ist gezackt
    haut, ziel = [m.haut['kopf']], OBEN[name][3]
    if name in ('kleid', 'bluse'):  # Trägerkleid über einem Shirt, Bluse mit etwas im Ausschnitt
        x = stueck(m, OBEN['damenshirt'])[0]
        x.art[:], x.schnitt[:] = AKZENT, 1
        x = abschneiden(x, x.uv[:, 1] - 1.12 if name == 'kleid' else np.minimum(np.minimum(x.uv[:, 1] - 1.2, .06 - abs(x.uv[:, 0])), x.uv2[:, 0] - .03))
        drunter = [heraus(x, haut + [m.haut['arme']], .004, schub_max=.018)]
    elif drunter:
        heraus(drunter[0], haut, .003)
    if name == 'kleid':
        haengen(m, t)
    if name == 'strick':
        glaetten(t, 6, .5, .6 * (t.uv[:, 1] < 1.36))  # der umgelegte Kragen steht sonst in sich verknotet
        k = nachbarn(len(t.p), t.f)[0]
        k = np.concatenate([k, k[:, ::-1]])
        for _ in range(6):  # weichere Übergänge an der Schulter
            w = t.w.copy()
            np.add.at(w, k[:, 0], t.w[k[:, 1]])
            t.w = w / w.sum(1, keepdims=True)
    if name in GESTECKT:
        hinein(t, unten, .004, t.uv[:, 1] < 1.035)
        heraus(t, haut, .004)
    else:
        heraus(t, haut, .005, schub_max=.018)
        heraus(t, unten if name != 'kleid' else [], np.where(t.uv[:, 1] < 1.06, np.where(t.uv2[:, 0] < 0, .013, .009), .005))
        heraus(t, drunter, .011 if name == 'kleid' else np.where(t.uv[:, 1] < 1.27, .006, -1.), schub_max=.018)  # am Kragen liegt es umgekehrt
    if name == 'jacke':  # die Aufschläge liegen auf dem Rumpf, bei Frauen stach er durch
        nr = inseln(len(t.p), t.f)[t.f[:, 0]]
        rumpf = nr == np.bincount(nr).argmax()
        t = t.nimm(rumpf) + heraus(t.nimm(~rumpf), [t.nimm(rumpf)], .004, schub_max=.02)
    if name == 'kleid':  # die Träger stehen sonst von der Schulter ab
        b = drunter[0].baum()
        for i in np.where(t.uv[:, 1] > 1.30)[0]:
            q, n, _, _ = b.find_nearest(Vector(t.p[i]), .05)
            if q is not None:
                t.p[i] -= .7 * max(0, np.dot(t.p[i] - A(q), A(n)) - .008) * weich(1.30, 1.36, t.uv[i, 1]) * A(n)
        t.n = normalen(t.p, t.f)
    if name == 'bluse':
        hinein(drunter[0], [t], .006, drunter[0].uv[:, 1] < 1.38)
    if name not in GESTECKT and name != 'kleid':
        saum_folgt(m, t, unten)
    out = [(t, ziel)]
    for x in drunter:  # Hemd oder Krawatte nur, soweit man sie sieht
        x = x.nimm(rand(x.f, verdeckt(x, [t], .16, 0, -.010), 4 if name == 'jacke' else 2))
        out.append((x, 700 if name == 'jacke' else 450))
    return out


def saum_folgt(m, t, unten):
    """Der Saum bewegt sich wie Hose oder Rock darunter"""
    ab, k = weich(1.07, .97, t.uv[:, 1]) * (t.uv2[:, 1] < .05), nachbarn(len(t.p), t.f)[0]
    i = np.where(ab > 0)[0]
    w = t.w.copy()
    w[i] = np.mean([gewichte(t.p[i], u) for u in unten], axis=0)
    k = np.concatenate([k, k[:, ::-1]])
    for _ in range(8):  # zwischen den Beinen fließend
        s = w.copy()
        np.add.at(s, k[:, 0], w[k[:, 1]])
        w = s / s.sum(1, keepdims=True)
    t.w = t.w * (1 - ab[:, None]) + w * ab[:, None]
    return im_gehen(m, t, unten, np.where(ab > 0, np.where(t.uv2[:, 0] < 0, .010, .006), -1.))


def haengen(m, t, weit=False):
    """Röcke folgen links dem linken Bein, rechts dem rechten, dazwischen fließend. Weite fallen vom Knie an mit der Wade."""
    x, y, z = t.uv[:, 0], t.uv[:, 1], t.uv2[:, 0]
    breit = .13 if weit else .08
    bein, links = weich(1.0, .55, y), weich(-breit, breit, x)
    wade = weit * (.6 + .25 * weich(.06, -.05, z)) * weich(.55, .30, y)
    w = np.zeros_like(t.w)
    w[:, m.sk.nr('pelvis')] = 1 - bein
    for q, s in ('_l', links), ('_r', 1 - links):
        w[:, m.sk.nr('thigh' + q)] = bein * s * (1 - wade)
        w[:, m.sk.nr('calf' + q)] = bein * s * wade
    ab = weich(1.04, .94, y)[:, None]  # beim Kleid bleibt es über der Hüfte, wie es ist
    t.w = t.w * (1 - ab) + w * ab
    heraus(t, [m.haut['beine']], .012)
    im_gehen(m, t, [m.haut['beine']], .008)


def unterteil(m, name):
    name, schuh = name.split('+')
    if name == 'beine':
        t = None
    else:
        t, ziel = stueck(m, UNTEN[name])[0], UNTEN[name][3]
        if name == 'kurz':
            t.p += t.n * (.010 * weich(.75, .52, t.uv[:, 1]))[:, None]  # unten weiter, das Bein steht frei darin
            t = saeumen(abschneiden(t, t.uv[:, 1] - .475))
        if UNTEN[name][2] == 2:
            if name in WEIT:  # im Bund glatt, sonst stehen die Falten durch das Oberteil
                glaetten(t, 25, .5, weich(.94, .70, t.uv[:, 1]))
            haengen(m, t, name in WEIT)
        t = einfacher(t, ziel)
    *_, ziel, fuss = SCHUHE[schuh]
    netze = stueck(m, SCHUHE[schuh])
    if t is not None and UNTEN[name][2] == 1 or name == 'jeans':  # lange Hosen: Was darin steckt, liegt innen, und man sieht es nicht
        netze = [hinein(x, [t], .005, x.uv[:, 1] > t.uv[:, 1].min() + .008) for x in netze]
        netze = [x.nimm(rand(x.f, verdeckt(x, [t], .16, 1, -.012), 2)) for x in netze]
    if t is None or UNTEN[name][2] == 2:
        for x in netze:
            x.art[x.art == SOCKE] = STRUMPF  # zum Rock gibt es keine Socken
    s = einfacher(netze[0], ziel if len(netze) == 1 else ziel - 240)
    for x in netze[1:]:
        s = s + einfacher(x, 240)
    b = abschneiden(m.haut['beine'], m.haut['beine'].uv[:, 1] - fuss)
    if t is None or name in WEIT:  # unter Kleid und weitem Rock nur so viel Bein, wie beim Gehen zu sehen ist
        saum = (stueck(m, OBEN['kleid'])[0] if t is None else t).uv[:, 1].min()
        b = abschneiden(b, saum + (.05 if t is None else .18) - b.uv[:, 1])
    b = b.nimm(rand(b.f, verdeckt(b, [t or s], .16, 2, -.012), 1))
    b.art[:] = STRUMPF
    return t, s + b if len(b.f) else s


def passen(ober, unter):
    """Darf dieses Oberteil zu dieser Hose?"""
    u = unter.split('+')[0]
    if ober == 'kleid' or u == 'beine':
        return ober == 'kleid' and u == 'beine'
    if u == 'anzughose':
        return ober in ('sakko', 'hemd')
    if u == 'kurz' and ober in ('sakko', 'blazer'):
        return False
    return (ober not in GESTECKT or u in HOCH) and (u not in WEIT or ober in ENG)


def kopf(m, name, oben, brille=False):
    """Kopf mit Frisur. name = Frisur, dahinter nach + noch Bart, Mütze, Kappe oder Hut"""
    frisur, *dazu = name.split('+')
    k = m.haut['kopf']
    k = k.nimm(rand(k.f, np.all([verdeckt(k, [n for n, _ in x], .16, 2, -.012) for x in oben.values()], axis=0), 1))
    teile = [m.augen(), m.wimpern()]
    if frisur == 'kraus':
        h = kraus(m)
    else:
        quelle, ziel = FRISUREN[frisur]
        h = haare(m, quelle, ziel, (lambda q: q[:, 1].min() < 1.45) if frisur == 'dutt' else None)
        x, y, z = abs(h.uv[:, 0]), h.uv[:, 1], h.uv2[:, 0]
        h = abschneiden(h, np.maximum(np.maximum(y - 1.592 + .12 * x, x - .053), .100 - z))  # nichts vor den Augen
    if frisur == 'kranz':
        h = abschneiden(h, np.maximum(1.612 - h.uv[:, 1], .020 - h.uv2[:, 0]) - .15 * np.maximum(h.uv2[:, 0] - .02, 0))
    if frisur == 'dutt':
        h = h + knoten(m)
    if frisur in LANGHAAR:  # fällt über den Rücken, was immer dort liegt
        drauf = [x[0][0] for n, x in oben.items() if n != 'pulli']
        ab = weich(1.51, 1.42, h.uv[:, 1])[:, None]
        h.w = h.w * (1 - ab) + gewichte(h.p, drauf[0]) * ab  # unten bewegen sie sich mit dem Rücken, nicht mit dem Kopf
        if frisur != 'lang':
            anlegen(h, drauf, .004)
        heraus(h, drauf, np.interp(h.uv[:, 1], (1.40, 1.48), (.010 if frisur == 'lang' else .002, -.03)))
        if frisur == 'lang':
            glaetten(h, 14, .5, weich(1.42, 1.50, h.uv[:, 1]))  # sonst knicken die Strähnen auf der Schulter
            heraus(h, drauf, np.interp(h.uv[:, 1], (1.40, 1.48), (.006, -.03)))
            glaetten(h, 5, .5, weich(1.44, 1.52, h.uv[:, 1]))
    for x in dazu:
        if x in HUETE:
            hut, kante = HUETE[x]
            hut = hut(m)
            h = abschneiden(h, kante(np.arctan2(h.uv[:, 0], h.uv2[:, 0] - .05)) + .004 - h.uv[:, 1])  # was über den Rand stünde, steckt darunter
            teile.append(hut)
    if len(teile) > 2:
        k = k.nimm(rand(k.f, verdeckt(k, teile[2:], .05), 1))
    if frisur != 'kraus':
        unter = verdeckt(k, [h], .05, 4) & (k.uv[:, 1] > 1.47)
        k.p = k.p - k.n * (.003 * unter)[:, None]
    teile.append(h)
    if 'bart' in dazu:
        k.saum = np.maximum(0, -bartfeld(k))
        teile += [einfacher(bart(m, dick, i), 550) for i, dick in enumerate((.0011, .0024, .0040))]
    if brille:
        teile.append(einfacher(m.kleid(BRILLE_, BRILLE), 420))
    for x in teile:
        k = k + x
    return k


def kraus(m):
    """Kurze Locken: sieben Lagen über dem Schädel, nach außen immer lichter. Die Löcher rechnet der Shader"""
    k = m.haut['kopf']
    x, y, z = abs(k.uv[:, 0]), k.uv[:, 1], k.uv2[:, 0]
    d = np.interp(z, (-.08, .0, .045, .075, .12, .16), (1.475, 1.500, 1.560, 1.600, 1.622, 1.634)) - y  # Haaransatz
    d = np.maximum(d, .030 - np.sqrt(((x - .082) / 1.) ** 2 + ((y - 1.555) / 1.25) ** 2 + ((z - .018) / 1.1) ** 2))  # die Ohren bleiben frei
    hoch = np.sqrt(np.clip(-d / .035, 0, 1)) * (.8 + .2 * weich(1.60, 1.68, y))
    aus = None
    for i, u in enumerate((.12, .30, .46, .61, .75, .88, 1.)):
        t = Teil(k.p + k.n * (np.where(d < 0, .0005 + .021 * u * hoch, .0003))[:, None], k.f, k.w, BART, k.uv, k.uv2, k.n, 10 + i, -np.minimum(d, 0))
        t = einfacher(t.nimm((d[k.f] < .001).any(1)), 560)
        aus = t if aus is None else aus + t
    return aus


def bartfeld(k):
    """Abstand zum Rand eines Vollbarts in Metern, kleiner als 0 ist innen"""
    x, y, z = abs(k.uv[:, 0]), k.uv[:, 1], k.uv2[:, 0]
    wange = 1.509 + .058 * weich(.112, .046, z)  # läuft vom Ohr zum Mundwinkel
    oben = np.maximum(wange, 1.5235 - .08 * x - 20 * np.maximum(0, x - .031))  # darüber der Schnurrbart
    d = np.maximum(np.maximum(y - oben, 1.462 - y + .5 * np.maximum(0, .11 - z)), .048 - z)
    return np.maximum(d, .0100 - np.hypot(x * .44, (y - 1.5005) * 1.15))


def bart(m, dick, lage):
    """Vollbart: das Kinn noch einmal, ein paar Millimeter davor. Drei solche Lagen übereinander, nach außen immer lichter, geben Haare"""
    k = m.haut['kopf']
    d = bartfeld(k)
    t = Teil(k.p + k.n * (np.where(d < 0, dick * (.35 + .65 * weich(0, -.012, d)), .0004))[:, None], k.f, k.w, BART, k.uv, k.uv2, k.n, lage, -np.minimum(d, 0))
    return t.nimm((d[k.f] < .002).any(1))


# ---------------------------------------------------------------- Kopfbedeckungen
def schaedel(m, phi, winkel):
    """Strahlen aus der Kopfmitte des Eichkörpers: Treffpunkte auf dem Schädel"""
    if not hasattr(m, 'schaedel_'):
        n = makehuman.HAUT
        g = makehuman.dreiecke([m.d.f[k] for k in m.d.haut])
        g = g[m.eich[g][:, :, 1].min(1) > 1.45]
        m.schaedel_ = BVHTree.FromPolygons([tuple(q) for q in m.eich[:n]], [tuple(map(int, q)) for q in g])
    mitte = A((0, 1.585, .050))
    d = A((math.sin(phi) * math.cos(winkel), math.sin(winkel), math.cos(phi) * math.cos(winkel)))
    q = m.schaedel_.ray_cast(Vector(mitte), Vector(d), .5)[0]
    return A(q), d


def haube(m, unterkante, profil, spalten=40):
    """Hülle um den Schädel. unterkante(phi) = Höhe des Randes, phi = 0 vorn. profil = (Anteil zwischen Rand und Scheitel,
    Abstand vom Schädel) je Reihe"""
    zeilen = []
    for phi in np.linspace(0, 2 * np.pi, spalten + 1):
        w = np.radians(np.arange(-30, 90, 1.))
        h = A([schaedel(m, phi, x)[0][1] for x in w])
        w0 = float(np.interp(unterkante(phi), h, w))
        zeilen.append([])
        for u, dick in profil:
            q, d = schaedel(m, phi, w0 + (math.pi / 2 - w0) * u)
            zeilen[-1].append(q + d * (dick(phi) if callable(dick) else dick))
    return A(zeilen)


def aufsetzen(m, p, art, schnitt=0):
    q, f = gitter(p)
    if not hasattr(m, 'kopfbezug'):
        m.kopfbezug = m.d.bezug(1.52, 1.70, .065)
    t = m.kleid(m.binde(q, f, m.kopfbezug, stofflage(p, f)), art)
    t.schnitt[:] = schnitt
    if (t.n * (t.p - t.p.mean(0))).sum() < 0:
        t = Teil(t.p, t.f[:, ::-1], t.w, t.art, t.uv, t.uv2, None, t.schnitt, None, t.t[:, ::-1], t.blatt, t.mass)
    return t


def knoten(m):
    """Dutt am Hinterkopf"""
    u, v = np.meshgrid(np.linspace(0, math.pi, 9), np.linspace(0, 2 * math.pi, 15), indexing='ij')
    r = 1 + .05 * np.cos(3 * v + 5 * u)
    p = np.stack([.036 * np.sin(u) * np.cos(v) * r, .033 * np.sin(u) * np.sin(v) * r, -.027 * np.cos(u)], -1) + (0, 1.622, -.066)
    return aufsetzen(m, p, HAAR)


def muetzenrand(phi):
    return 1.601 + .023 * np.cos(phi)


def kappenrand(phi):
    return 1.606 + .012 * np.cos(phi)


def muetze(m):
    """Strickmütze mit umgeschlagenem Rand"""
    return aufsetzen(m, haube(m, muetzenrand, [(0, .004), (0, .013), (.04, .017), (.17, .017), (.21, .013), (.23, .011), (.4, .015), (.6, .020), (.8, .024), (.93, .025), (1, .025)]), HUT, 1)


def kappe(m):
    """Schirmmütze: Kappe und Schirm"""
    vorn = lambda x: (lambda phi: x + .010 * max(0, math.cos(phi)) ** 2)
    p = haube(m, kappenrand, [(0, .003), (0, .011), (.1, vorn(.012)), (.3, vorn(.013)), (.5, vorn(.013)), (.7, vorn(.012)), (.85, .013), (1, .014)])
    t = aufsetzen(m, p, HUT, 0)
    zeilen = []
    for a in np.linspace(-1, 1, 15):
        phi = a * math.radians(62)
        w = np.radians(np.arange(-30, 90, 1.))
        w0 = float(np.interp(kappenrand(phi) + .004, [schaedel(m, phi, x)[0][1] for x in w], w))
        q, d = schaedel(m, phi, w0)
        q = q + d * .010
        lang = .074 * math.sqrt(max(0, 1 - a * a)) ** .8
        zeilen.append([q + A((.15 * math.sin(phi) * lang * s, -(.10 + .16 * s) * lang * s - .012 * a * a * s, lang * s)) for s in (0, .3, .6, .85, 1.)])
    schirm = A(zeilen)
    return t + aufsetzen(m, schirm, HUT, 0) + aufsetzen(m, (schirm - (0, .0035, 0))[:, ::-1], HUT, 0)


def hut(m):
    t = m.kleid('fedora01', HUT)
    t.schnitt[:] = 2
    return einfacher(t, 800)


HUETE = {'muetze': (muetze, muetzenrand), 'kappe': (kappe, kappenrand), 'hut': (hut, lambda phi: 1.604 + 0 * phi)}  # Netz und Höhe des Randes


# ---------------------------------------------------------------- Menschen
# Regler von makehuman.koerper, dazu die Auswahl aus dem Kleiderschrank. Jahre = 25 + (alter - 0,5) * 130
HELL, MITTEL, OLIV, DUNKEL = ('c4977f', 'cba089', 'bb8c74', 'cfa891'), ('ba8c6c', 'b28364'), ('b08361', 'a27553', 'b78b6b'), ('784f3a', '654232', '875c44')
def freundlich(laecheln, brauen=.3, art='caucasian', lider=.14):
    """Ein ruhiges Gesicht von MakeHuman schaut streng und starrt, darum lächeln alle ein wenig, haben die Brauen etwas oben
    und die Lider etwas tiefer"""
    return {'expression/units/%s/%s' % (art, n): w for n, w in (('mouth-corner-puller', laecheln), ('eyebrows-left-inner-up', brauen), ('eyebrows-right-inner-up', brauen),
                                                                ('eye-left-closure', lider), ('eye-right-closure', lider))}


MENSCHEN = {
    'spieler': dict(regler=dict(mann=1., alter=.52, muskel=.62, gewicht=.5, groesse=.555, zuege={**freundlich(.30), 'eyes/*eye-scale-incr': .05}),
                    koepfe=['kurz'], oben=['pulli'], unten=['jeans+turnschuh'], haut=['c4977f'], haar=['382c25']),
    'frau1': dict(regler=dict(mann=0., alter=.515, muskel=.5, gewicht=.42, groesse=.566, proportion=.6, busen=.42, zuege={**freundlich(.45), 'eyes/*eye-scale-incr': .05, 'nose/nose-point-up': .4, 'head/head-oval': .4}),
                  koepfe=['pferdeschwanz', 'lang', 'bob'], oben=['damenshirt', 'jacke', 'pulli', 'kleid'], unten=['jeans+turnschuh', 'langrock+ballerina', 'beine+ballerina'],
                  haut=HELL, haar=['a69379', '88735c', '574335', '634233', '352a24']),
    'frau2': dict(regler=dict(mann=0., alter=.577, muskel=.5, gewicht=.5, groesse=.58, busen=.4, herkunft={'asian': .85, 'caucasian': .15}, zuege={**freundlich(.35, art='asian'), 'eyes/*eye-scale-incr': .05, 'head/head-round': .3}),
                  koepfe=['lang', 'dutt', 'bob_pony'], oben=['bluse', 'strick', 'blazer', 'steckshirt'], unten=['wollhose+stiefelette', 'rock+ballerina', 'jeans+stiefelette'],
                  haut=MITTEL + HELL[:2], haar=['1b1919', '241f1c', '31261f']),
    'frau3': dict(regler=dict(mann=0., alter=.715, muskel=.45, gewicht=.78, groesse=.54, busen=.6, zuege={**freundlich(.40), 'eyes/*eye-scale-incr': .05, 'head/head-round': .5, 'nose/nose-volume-incr': .3}),
                  koepfe=['bob_schraeg', 'bob_kinn', 'glatt'], oben=['strick', 'bluse', 'tshirt', 'hemd'], unten=['wollhose+halbschuh', 'jeans+turnschuh', 'stufenrock+stiefelette'],
                  haut=HELL + MITTEL, haar=['5b382d', '504034', '7f664e', '84807e'], mit_brille=['glatt']),
    'frau4': dict(regler=dict(mann=0., alter=.862, muskel=.4, gewicht=.58, groesse=.49, busen=.5, zuege={**freundlich(.40), 'eyes/*eye-scale-incr': .05}),
                  koepfe=['bob_kinn', 'glatt', 'dutt'], oben=['strick', 'bluse', 'blazer'], unten=['rock+halbschuh', 'wollhose+halbschuh', 'langrock+stiefelette'],
                  haut=HELL, haar=['cecbc8', 'afaba8', 'dcd9d2', '949290'], mit_brille=['glatt']),
    'frau5': dict(regler=dict(mann=0., alter=.54, muskel=.62, gewicht=.46, groesse=.565, busen=.42, herkunft={'african': .9, 'caucasian': .1}, zuege={**freundlich(.45, art='african'), 'eyes/*eye-scale-incr': .05}),
                  koepfe=['kraus', 'dutt', 'zopf'], oben=['damenshirt', 'blazer', 'steckshirt', 'kleid'], unten=['jeans+turnschuh', 'wollhose+ballerina', 'pluderhose+turnschuh', 'beine+stiefelette'],
                  haut=DUNKEL, haar=['1a1618', '211918', '2e201b']),
    'mann1': dict(regler=dict(mann=1., alter=.508, muskel=.5, gewicht=.38, groesse=.617, zuege={**freundlich(.25), 'eyes/*eye-scale-incr': .05, 'head/head-rectangular': .4, 'nose/nose-scale-vert-incr': .3}),
                  koepfe=['scheitel', 'glatt', 'kurz+muetze'], oben=['pulli', 'tshirt', 'hemd', 'jacke'], unten=['jeans+turnschuh', 'kurz+turnschuh', 'wollhose+boots'],
                  haut=HELL, haar=['947f62', '574335', '352a24', '6f553f']),
    'mann2': dict(regler=dict(mann=1., alter=.623, muskel=.75, gewicht=.62, groesse=.522, herkunft={'caucasian': .7, 'african': .15, 'asian': .15}, zuege={**freundlich(.30), 'eyes/*eye-scale-incr': .05, 'nose/nose-hump-incr': .4, 'head/head-square': .4}),
                  koepfe=['kurz+bart', 'stoppel+bart', 'stoppel+kappe+bart'], oben=['polo', 'jacke', 'tshirt', 'hemd'], unten=['jeans+boots', 'wollhose+halbschuh', 'kurz+turnschuh'],
                  haut=OLIV, haar=['1b1919', '241f1c', '342a25']),
    'mann3': dict(regler=dict(mann=1., alter=.754, muskel=.5, gewicht=.82, groesse=.536, zuege={**freundlich(.35), 'eyes/*eye-scale-incr': .05, 'head/head-round': .4, 'nose/nose-volume-incr': .4, 'stomach/stomach-tone-decr': .5}),
                  koepfe=['kranz', 'scheitel', 'scheitel+hut'], oben=['hemd', 'strick', 'sakko', 'polo'], unten=['wollhose+halbschuh', 'jeans+halbschuh', 'anzughose+halbschuh'],
                  haut=HELL + MITTEL, haar=['84807e', '63564b', '443830', 'a7a39f'], mit_brille=['scheitel']),
    'mann4': dict(regler=dict(mann=1., alter=.885, muskel=.4, gewicht=.42, groesse=.47, zuege={**freundlich(.35, lider=.05), 'eyes/*eye-scale-incr': .05, 'nose/nose-hump-incr': .5, 'ears/*ear-scale-incr': .3}),
                  koepfe=['glatt', 'kranz', 'glatt+hut'], oben=['strick', 'jacke', 'hemd', 'sakko'], unten=['wollhose+halbschuh', 'anzughose+halbschuh', 'jeans+boots'],
                  haut=HELL, haar=['d6d4d0', 'bebbb7', '9c9894'], mit_brille=['kranz']),
    'mann5': dict(regler=dict(mann=1., alter=.585, muskel=.68, gewicht=.48, groesse=.535, herkunft={'african': .85, 'caucasian': .15}, zuege={**freundlich(.35, art='african'), 'eyes/*eye-scale-incr': .05}),
                  koepfe=['stoppel', 'kraus', 'stoppel+bart'], oben=['sakko', 'shirt', 'pulli', 'tshirt'], unten=['anzughose+halbschuh', 'jeans+turnschuh', 'kurz+turnschuh'],
                  haut=DUNKEL + ('966549',), haar=['1a1618', '211918']),
}


def figur(m, name, e, ziel):
    unten = {n: unterteil(m, n) for n in e['unten']}
    hosen = {n: t for n, (t, _) in unten.items() if t is not None}
    passt = {o: [n for n in e['unten'] if passen(o, n)] for o in e['oben']}
    assert all(passt.values()), (name, passt)
    oben = {o: oberteil(m, o, [hosen[n] for n in passt[o] if n in hosen]) for o in e['oben']}
    teile = {}
    for k in e['koepfe']:
        teile['kopf_' + k.replace('+', '_')] = kopf(m, k, oben, k in e.get('mit_brille', ()))
    for o, netze in oben.items():
        t = None
        for x, z in netze:
            x = einfacher(x, z, np.where(x.saum < .012, .7, .1) if OBEN[o] and OBEN[o][2] == 5 else None)  # glatte Knopfleiste am Sakko
            t = x if t is None else t + x
        lang = np.quantile(netze[0][0].uv2[:, 1], .995) > 1.7
        a = m.haut['haende' if lang else 'arme']
        teile['oben_' + o] = t + a.nimm(rand(a.f, verdeckt(a, [n for n, _ in netze], .16, 2, -.012), 1))
    for n, (t, s) in unten.items():
        if t is not None:
            zu = np.all([verdeckt(t, [x[0] for x in oben[o]], .16, 1, -.008) for o in e['oben'] if n in passt[o]], axis=0)
            s = t.nimm(rand(t.f, zu, 1)) + s
        teile['unten_' + n.replace('+', '_')] = s
    zahl = lambda n: len(teile[n.replace('+', '_')].f)
    meist = max(zahl('kopf_' + k) for k in e['koepfe']) + max(zahl('oben_' + o) + zahl('unten_' + u) for o, p in passt.items() for u in p)
    hoch = float(np.ptp(m.v[:makehuman.HAUT, 1]))
    print('%-8s %.2f m, %d Jahre, höchstens %d Dreiecke' % (name, hoch, round(25 + (e['regler']['alter'] - .5) * 130), meist))
    for n, t in teile.items():
        print('   %-26s %5d' % (n, len(t.f)))
    schreibe(os.path.join(ziel, name + '.glb'), m.h, teile)
    return dict(groesse=round(hoch, 3), jahre=round(25 + (e['regler']['alter'] - .5) * 130), mann=e['regler']['mann'] > .5, haut=list(e['haut']), haar=list(e['haar']),
                oben={o: dict(unten=[n.replace('+', '_') for n in p], koepfe=[k.replace('+', '_') for k in e['koepfe'] if o != 'pulli' or k.split('+')[0] not in LANGHAAR]) for o, p in passt.items()})


def main():
    ordner, pakete, ziel, *namen = sys.argv[sys.argv.index('--') + 1:]
    daten = makehuman.Daten(ordner, pakete)
    sk = Skelett(os.path.join(ziel, 'figur.glb'))
    daten.rumpf = daten.bezug()
    liste = os.path.join(ziel, 'leute.json')
    leute = json.load(open(liste, encoding='utf-8')) if os.path.exists(liste) else {}
    for name, e in MENSCHEN.items():
        if not namen or name in namen:
            leute[name] = figur(Mensch(daten, sk, e['regler'], name), name, e, ziel)
    leute = {n: leute[n] for n in MENSCHEN if n in leute}
    with open(liste, 'w', encoding='utf-8', newline='\n') as d:
        json.dump(leute, d, ensure_ascii=False, indent=1)


if __name__ == '__main__':
    main()
