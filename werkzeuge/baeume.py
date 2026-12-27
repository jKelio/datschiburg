"""Bäume: rechnet aus Fotos einzelner Blätter ganze Zweige (Blender) und lässt daraus Bäume wachsen (numpy).

blender --background --factory-startup --python werkzeuge/baeume.py -- zweige <Quellen> <Ziel> [linde hecke …]
blender --background --factory-startup --python werkzeuge/baeume.py -- kronen <Ziel, also assets/baeume> [linde0 …]
  Quellen: je Blattsatz von ambientCG (CC0) ein Ordner, die Namen stehen in ZWEIGE
  zweige:  je Art vier Zweige auf einem Bild, Farbe mit Deckung und Normalen, material.py fügt sie zu laub.webp zusammen
  kronen:  je Baum eine .glb mit Holz und Laub in mehreren Stufen, tree_mesh.gd macht daraus ein Netz

Die Äste wachsen auf zufällige Punkte in der Krone zu (Space Colonization nach Runions, Lane und Prusinkiewicz 2007), ihre Dicke folgt
aus der Zahl der Zweige, die sie tragen. Laub: UV = Lage im Bild, UV2 = Zufall und Ausschlag im Wind, COLOR = Ton und Verschattung.
Holz: UV = Meter um den Ast und an ihm entlang. x = Osten, y = Norden, z = oben, der Stamm steht im Ursprung."""
import math, os, sys
import numpy as np

HIER = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HIER)
sys.dont_write_bytecode = True
# Blattsatz, Spalten, Reihen, Länge des Blatts mit Stiel, mittlere Farbe, Kante der Karte in Metern, Abstand der Blätter, gegenständig
ZWEIGE = {
    'linde': ('LeafSet004', 3, 2, .125, (70, 95, 41), .72, .040, False),
    'ahorn': ('LeafSet010', 2, 2, .175, (76, 99, 40), .86, .062, True),
    'platane': ('LeafSet010', 2, 2, .200, (98, 116, 58), .92, .066, False),
    'hainbuche': ('LeafSet014', 3, 2, .095, (74, 100, 44), .66, .030, False),
    'hecke': ('LeafSet002', 3, 2, .150, (66, 88, 42), .50, .040, False),
    'rasen': ('LeafSet002', 3, 2, .1, (66, 88, 42), .36, .1, False),  # nur Halme, der Blattsatz bleibt ungenutzt
}
RASEN = .14  # Höhe einer Karte mit Halmen in Metern, im Bild ist sie auf ein Quadrat gestreckt
# Kronenansatz, Wipfel, Halbmesser, Höhe der breitesten Stelle (0 bis 1), Form, Stammhalbmesser, Zug nach oben, Punkte, Karten je Stufe
KRONEN = {
    'linde': (2.5, 8.3, 2.75, .36, 1.7, .165, .20, 1150, (900, 470, 190, 60)),
    'ahorn': (2.6, 8.0, 2.95, .46, 2.0, .160, .14, 1000, (780, 410, 165, 52)),
    'platane': (2.9, 9.4, 3.35, .52, 2.2, .215, .10, 900, (760, 400, 165, 54)),
    'hainbuche': (2.3, 8.2, 1.75, .40, 2.4, .125, .34, 800, (760, 390, 150, 48)),
}


# ------------------------------------------------------------------ Zweige
def blaetter(quelle, satz, spalten, reihen):
    """Rahmen jedes Blatts auf dem Foto (Anteile, y nach oben) und die Lage seines Stielendes"""
    import bpy
    b = bpy.data.images.load(f'{quelle}/{satz}/{satz}_2K-JPG_Opacity.jpg'); px, py = b.size
    a = np.empty(px * py * 4, np.float32); b.pixels.foreach_get(a); a = a.reshape(py, px, 4)[..., 0]
    liste = []
    for z in range(reihen):
        for s in range(spalten):
            f = a[py * z // reihen:py * (z + 1) // reihen, px * s // spalten:px * (s + 1) // spalten] > .5
            y, x = np.nonzero(f); u0, u1, v0, v1 = x.min(), x.max() + 1, y.min(), y.max() + 1
            stiel = np.median(x[y < v0 + 6])
            o = (px * s // spalten, py * z // reihen)
            liste.append(((o[0] + u0 - 2) / px, (o[0] + u1 + 2) / px, (o[1] + v0 - 2) / py, (o[1] + v1 + 2) / py, (o[0] + stiel) / px, (u1 - u0) / (v1 - v0)))
    return liste, a


class Zweig:
    """Sammelt Blätter und Stängel in einem Netz. Karte: x nach rechts, y vom Ansatz zur Spitze, z zum Betrachter."""
    def __init__(s, rng, vorlagen, laenge): s.p, s.f, s.u, s.c, s.rng, s.vorlagen, s.laenge = [], [], [], [], rng, vorlagen, laenge

    def blatt(s, ort, richtung, gross):
        r = s.rng; u0, u1, v0, v1, us, breit = s.vorlagen[r.integers(len(s.vorlagen))]
        h = s.laenge * gross; b = h * breit * (u1 - u0) / (u1 - u0); d = np.array([richtung[0], richtung[1], 0.]); d /= np.linalg.norm(d)
        q = np.array([d[1], -d[0], 0.]); n = np.array([0., 0., 1.])
        nick, roll = r.normal(-.12, .42), r.normal(0., .46)
        d, n = d * math.cos(nick) + n * math.sin(nick), n * math.cos(nick) - d * math.sin(nick)
        q, n = q * math.cos(roll) + n * math.sin(roll), n * math.cos(roll) - q * math.sin(roll)
        falz, haengen, welle = r.uniform(.10, .55), r.uniform(.0, .45), r.uniform(-.25, .25)
        k = len(s.p); N = 6; ton = r.normal(1., .10); warm = r.normal(0., .05)
        for j in range(N + 1):
            for i in range(N + 1):
                u, v = i / N, j / N; x = (u0 + (u1 - u0) * u - us) / (u1 - u0) * b; y = v * h
                z = falz * abs(x) - haengen * v * v * h * .5 + welle * x * v
                s.p.append(ort + q * x + d * y + n * z); s.u.append((u0 + (u1 - u0) * u, v0 + (v1 - v0) * v)); s.c.append((ton * (1 + warm), ton, ton * (1 - warm), 1.))
        for j in range(N):
            for i in range(N): a = k + j * (N + 1) + i; s.f.append((a, a + 1, a + N + 2, a + N + 1))

    def stiel(s, punkte, dick, duenn):
        k = len(s.p); M = 5
        for i, p in enumerate(punkte):
            t = punkte[min(i + 1, len(punkte) - 1)] - punkte[max(i - 1, 0)]; t = t / np.linalg.norm(t); q = np.array([t[1], -t[0], 0.]); q /= max(np.linalg.norm(q), 1e-6); w = np.cross(q, t)
            r = dick + (duenn - dick) * i / (len(punkte) - 1)
            for m in range(M): a = 2 * math.pi * m / M; s.p.append(p + (q * math.cos(a) + w * math.sin(a)) * r); s.u.append((-1., -1.)); s.c.append((.055, .045, .022, 0.))
        for i in range(len(punkte) - 1):
            for m in range(M): a, b = k + i * M + m, k + i * M + (m + 1) % M; s.f.append((a, b, b + M, a + M))


def zweig(rng, vorlagen, laenge, K, abstand, paarig, mitte, hecke):
    """Ein Trieb mit Seitentrieben auf einer Karte der Kantenlänge K, der Ansatz liegt unten in der Mitte"""
    z = Zweig(rng, vorlagen, laenge); biegung = rng.uniform(-.10, .10) * K; platz = K * .5 - .012

    def trieb(a, richtung, lang, dick, krumm):
        n = max(3, int(lang / .03)); p = [a]; w = math.atan2(richtung[1], richtung[0])
        for i in range(n): w += krumm / n; p.append(p[-1] + np.array([math.cos(w), math.sin(w), rng.normal(0, .12)]) * lang / n)
        return p, dick

    def belauben(p, von, gross0):
        lang = len(p) - 1; strecke = np.linalg.norm(p[1] - p[0]); schritt = abstand / strecke; i = von * lang; seite = rng.integers(2) * 2 - 1
        while i < lang:
            k = int(i); o = p[k] + (p[k + 1] - p[k]) * (i - k); t = p[k + 1] - p[k]; w = math.atan2(t[1], t[0]); gross = gross0 * rng.uniform(.70, 1.08) * (1 - .22 * i / lang)
            for s in ((1, -1) if paarig else (seite,)):
                a = w + s * rng.uniform(.55, 1.15); setzen(o, a, gross)
            seite = -seite; i += schritt * rng.uniform(.8, 1.2)
        t = p[-1] - p[-2]; setzen(p[-1], math.atan2(t[1], t[0]) + rng.normal(0, .15), gross0 * rng.uniform(.6, .85))

    def setzen(o, w, gross):
        for _ in range(6):  # Was über die Karte hinausragt, wird kleiner oder dreht sich nach innen
            e = o[:2] + np.array([math.cos(w), math.sin(w)]) * laenge * gross
            if abs(e[0] - mitte[0]) < platz and 0.008 < e[1] - mitte[1] < 2 * platz: break
            gross *= .86; w += .22 * (1 if math.sin(w - math.atan2(K * .5 - (o[1] - mitte[1]), mitte[0] - o[0])) < 0 else -1)
        else: return
        z.blatt(o + np.array([0, 0, rng.uniform(-.03, .03)]), (math.cos(w), math.sin(w)), gross)

    haupt, _ = trieb(np.array([mitte[0], mitte[1] + .004, 0.]), (-biegung / K * 2, 1.), K * .84, .004, biegung / K * 5)
    z.stiel(haupt, .0052 if not hecke else .003, .0014)
    zahl = 9 if not hecke else 8; seite = 1
    for i in range(zahl):
        t = .10 + .80 * i / (zahl - 1) * rng.uniform(.96, 1.04); k = min(int(t * (len(haupt) - 1)), len(haupt) - 2); o = haupt[k]; ax = haupt[k + 1] - haupt[k]; w = math.atan2(ax[1], ax[0]) + seite * rng.uniform(.80, 1.08) * (1 - .30 * t)
        lang = K * .47 * (1 - .62 * t) * rng.uniform(.82, 1.08) * (.72 + .28 * min(t / .25, 1.)); p, _ = trieb(o, (math.cos(w), math.sin(w)), lang, .002, -seite * rng.uniform(.0, .55))
        z.stiel(p, .0026, .0010); belauben(p, .16, 1.)
        if lang > K * .26:
            k = len(p) // 2; w2 = math.atan2(*(p[k + 1] - p[k])[1::-1]) + seite * rng.uniform(.5, .8); q, _ = trieb(p[k], (math.cos(w2), math.sin(w2)), lang * .5, .0015, 0.); z.stiel(q, .0016, .0009); belauben(q, .25, .9)
        seite = -seite
    belauben(haupt, .12, 1.)
    return z


def rasen(rng, K, mitte, blumen):
    """Ein Streifen Wiese: Halme verschiedener Länge, dazwischen trockene, in einem der vier Bilder auch Gänseblümchen"""
    z = Zweig(rng, [], 0.); streck = K / RASEN; gruen = np.array([[.040, .088, .016], [.062, .120, .022], [.090, .140, .030], [.052, .098, .030]])
    for i in range(150):
        x = rng.uniform(-.5, .5) * K * .86; hoch = rng.uniform(.045, .118) * (1 - .35 * abs(2 * x / K) ** 3); breit = rng.uniform(.0014, .0027); neigung = rng.normal(0, .30); tief = rng.uniform(-.03, .03)
        neigung *= 1 if abs(x + neigung * hoch) < K * .47 else -.3; trocken = rng.random() < .07; c = (np.array([.30, .24, .11]) if trocken else gruen[rng.integers(4)]) * rng.uniform(.8, 1.25); k = len(z.p); N = 5
        for j in range(N + 1):
            f = j / N; m = np.array([mitte[0] + x + neigung * hoch * f * f, mitte[1] + .003 + hoch * f * (1 - .18 * abs(neigung) * f) * streck, tief + .012 * f]); b = breit * (1 - f ** 1.7) + .0002
            for q in (-1, 1): z.p.append(m + np.array([q * b, 0, .0006 * q])); z.u.append((-1., -1.)); z.c.append((*(c * (.40 + .80 * f)), 0.))
        for j in range(N): a = k + 2 * j; z.f.append((a, a + 1, a + 3, a + 2))
    for _ in range(4 if blumen else 0):
        o = np.array([mitte[0] + rng.uniform(-.38, .38) * K, mitte[1] + rng.uniform(.06, .105) * streck, .05]); r = .0085
        z.stiel([np.array([o[0], mitte[1], .02]), o - np.array([0, 0, .004])], .0007, .0006)
        for j in range(16):
            a = 2 * math.pi * j / 16; d = np.array([math.cos(a), math.sin(a) * streck * .62, 0.]); q = np.array([-math.sin(a), math.cos(a) * streck * .62, 0.]) * .0016; k = len(z.p)
            z.p += [o - q * .5, o + q * .5, o + d * r + q, o + d * r - q]; z.u += [(-1., -1.)] * 4; z.c += [(.72, .72, .70, 0.)] * 4; z.f.append((k, k + 1, k + 2, k + 3))
        k = len(z.p); z.p += [o + np.array([math.cos(a) * .003, math.sin(a) * .003 * streck * .62, .002]) for a in np.arange(8) * math.pi / 4]; z.u += [(-1., -1.)] * 8; z.c += [(.70, .42, .03, 0.)] * 8; z.f.append(tuple(range(k, k + 8)))
    return z


def zweige(quelle, ziel, nur):
    import bpy
    os.makedirs(ziel, exist_ok=True)
    for nr, (art, (satz, spalten, reihen, laenge, farbe, K, abstand, paarig)) in enumerate(ZWEIGE.items()):
        if nur and art not in nur: continue
        bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; rng = np.random.default_rng(100 + nr)
        vorlagen, deckung = blaetter(quelle, satz, spalten, reihen)
        bild = {n: bpy.data.images.load(f'{quelle}/{satz}/{satz}_2K-JPG_{n}.jpg', check_existing=True) for n in ('Color', 'Opacity', 'NormalGL')}
        for n in ('Opacity', 'NormalGL'): bild[n].colorspace_settings.name = 'Non-Color'
        px, py = bild['Color'].size; c = np.empty(px * py * 4, np.float32); bild['Color'].pixels.foreach_get(c); c = c.reshape(py, px, 4)[..., :3]; c = c[deckung > .8] ** 2.2
        soll = (np.array(farbe) / 255) ** 2.2; ausgleich = soll / c.mean(0)
        p, f, u, t = [], [], [], []
        for i in range(4):
            mitte = ((i % 2 - .5) * K, (i // 2 - 1) * K); z = rasen(rng, K, mitte, i == 3) if art == 'rasen' else zweig(rng, vorlagen, laenge, K, abstand, paarig, mitte, art == 'hecke'); k = len(p)
            p += z.p; f += [tuple(a + k for a in e) for e in z.f]; u += z.u; t += z.c
        m = bpy.data.meshes.new('Zweig'); m.from_pydata([tuple(v) for v in p], [], f); m.update()
        lage = m.uv_layers.new(name='UV'); ton = m.color_attributes.new('Ton', 'FLOAT_COLOR', 'POINT')
        ecken = np.empty(len(m.loops), np.int32); m.loops.foreach_get('vertex_index', ecken); lage.data.foreach_set('uv', np.array(u, np.float32)[ecken].ravel()); ton.data.foreach_set('color', np.array(t, np.float32).ravel())
        m.polygons.foreach_set('use_smooth', [True] * len(m.polygons))
        o = bpy.data.objects.new('Zweig', m); s.collection.objects.link(o)
        k = bpy.data.objects.new('K', bpy.data.cameras.new('K')); s.collection.objects.link(k); s.camera = k; k.location = (0, 0, 3); k.data.type = 'ORTHO'; k.data.ortho_scale = 2 * K
        s.render.engine = 'CYCLES'; s.cycles.samples = 48; s.cycles.use_denoising = False; s.cycles.transparent_max_bounces = 64; s.cycles.max_bounces = 0; s.render.film_transparent = True; s.cycles.pixel_filter_type = 'BOX'; s.cycles.filter_width = 1.
        s.render.resolution_x = s.render.resolution_y = 1024; s.render.image_settings.file_format = 'PNG'; s.render.image_settings.color_mode = 'RGBA'
        for lauf in ('farbe', 'normale'):
            w = bpy.data.materials.new(lauf); w.use_nodes = True; n = w.node_tree.nodes; l = w.node_tree.links; n.clear()
            aus, mix, durch, licht = n.new('ShaderNodeOutputMaterial'), n.new('ShaderNodeMixShader'), n.new('ShaderNodeBsdfTransparent'), n.new('ShaderNodeEmission')
            att = n.new('ShaderNodeAttribute'); att.attribute_name = 'Ton'
            def tafel(name): x = n.new('ShaderNodeTexImage'); x.image = bild[name]; return x
            deck = tafel('Opacity'); schwelle = n.new('ShaderNodeMath'); schwelle.operation = 'GREATER_THAN'; schwelle.inputs[1].default_value = .5; l.new(deck.outputs[0], schwelle.inputs[0])
            holz = n.new('ShaderNodeMath'); holz.operation = 'SUBTRACT'; holz.inputs[0].default_value = 1.; l.new(att.outputs['Alpha'], holz.inputs[1])
            voll = n.new('ShaderNodeMath'); voll.operation = 'MAXIMUM'; l.new(schwelle.outputs[0], voll.inputs[0]); l.new(holz.outputs[0], voll.inputs[1])
            l.new(voll.outputs[0], mix.inputs[0]); l.new(durch.outputs[0], mix.inputs[1]); l.new(licht.outputs[0], mix.inputs[2]); l.new(mix.outputs[0], aus.inputs['Surface'])
            geo = n.new('ShaderNodeNewGeometry')
            if lauf == 'farbe':
                def mal(a, b):
                    x = n.new('ShaderNodeVectorMath'); x.operation = 'MULTIPLY'; l.new(a, x.inputs[0])
                    if isinstance(b, tuple): x.inputs[1].default_value = b
                    else: l.new(b, x.inputs[1])
                    return x.outputs[0]
                blatt = mal(mal(tafel('Color').outputs[0], tuple(float(x) for x in ausgleich)), att.outputs['Color'])
                rueck = n.new('ShaderNodeMix'); rueck.data_type = 'RGBA'; l.new(geo.outputs['Backfacing'], rueck.inputs['Factor']); l.new(blatt, rueck.inputs['A']); l.new(mal(blatt, (1.35, 1.25, 1.45)), rueck.inputs['B'])  # Unterseite heller und matter
                wahl = n.new('ShaderNodeMix'); wahl.data_type = 'RGBA'; l.new(att.outputs['Alpha'], wahl.inputs['Factor']); l.new(att.outputs['Color'], wahl.inputs['A']); l.new(rueck.outputs['Result'], wahl.inputs['B'])
                ao = n.new('ShaderNodeAmbientOcclusion'); ao.samples = 8; ao.inputs['Distance'].default_value = .16
                stufe = n.new('ShaderNodeMapRange'); stufe.inputs['From Min'].default_value = .15; stufe.inputs['From Max'].default_value = .85; stufe.inputs['To Min'].default_value = .42; stufe.inputs['To Max'].default_value = 1.06; l.new(ao.outputs['AO'], stufe.inputs['Value'])
                l.new(mal(wahl.outputs['Result'], stufe.outputs['Result']), licht.inputs['Color'])
            else:
                nk = n.new('ShaderNodeNormalMap'); nk.inputs['Strength'].default_value = .8; l.new(tafel('NormalGL').outputs[0], nk.inputs['Color'])
                wahl = n.new('ShaderNodeMix'); wahl.data_type = 'VECTOR'; l.new(att.outputs['Alpha'], wahl.inputs['Factor']); l.new(geo.outputs['Normal'], wahl.inputs[4]); l.new(nk.outputs[0], wahl.inputs[5])
                kippe = n.new('ShaderNodeVectorMath'); kippe.operation = 'MULTIPLY_ADD'; kippe.inputs[1].default_value = (.5, .5, .5); kippe.inputs[2].default_value = (.5, .5, .5); l.new(wahl.outputs[1], kippe.inputs[0]); l.new(kippe.outputs[0], licht.inputs['Color'])
            m.materials.clear(); m.materials.append(w); s.view_settings.view_transform = 'Standard' if lauf == 'farbe' else 'Raw'
            s.render.filepath = f'{ziel}/{art}_{lauf}.png'; bpy.ops.render.render(write_still=True)
        print('ZWEIG', art, len(f), 'Flächen')


# ------------------------------------------------------------------ Kronen
def wachsen(art, nr):
    """Äste als Punkte mit Vorgänger, der Stamm beginnt bei 0"""
    h0, h1, R, breit, form, dick, zug, zahl, _ = KRONEN[art]; rng = np.random.default_rng(sum(map(ord, art)) * 10 + nr)
    beulen = [(rng.integers(2, 6), rng.uniform(0, 6.28), rng.uniform(1.5, 4.), rng.uniform(0, 6.28), rng.uniform(.03, .09)) for _ in range(5)]

    def huelle(t, w):
        lage = np.where(t < breit, (breit - t) / breit, (t - breit) / (1 - breit)); r = np.maximum(1 - lage ** form, 0) ** .62
        return R * r * (1 + sum(a * np.sin(k * w + p + q * t) for k, p, q, o, a in beulen))
    ziele = []
    while len(ziele) < zahl:
        t, w = rng.random(), rng.uniform(0, 2 * math.pi); r = math.sqrt(rng.uniform(.05, 1.))
        if rng.random() < (float(huelle(np.array(t), w)) / (1.25 * R)) ** 2: ziele.append((math.cos(w) * r * huelle(np.array(t), w), math.sin(w) * r * huelle(np.array(t), w), h0 + (h1 - h0) * t))
    ziele = np.array(ziele); D, WEIT, NAH = .20, 2.2, .40
    ort, vor = [np.zeros(3)], [-1]; w = rng.uniform(0, 6.28); neig = rng.uniform(.01, .035)
    gabel = h0 + (h1 - h0) * {'platane': .06, 'ahorn': .42, 'linde': .55, 'hainbuche': .72}[art]
    while ort[-1][2] < gabel: w += rng.normal(0, .5); ort.append(ort[-1] + np.array([math.cos(w) * neig, math.sin(w) * neig, 1.]) * D); vor.append(len(ort) - 2)
    # Hauptäste schraubenförmig um den Stamm, unten flacher
    stamm = len(ort); drall = rng.uniform(0, 6.28); zahl_ast = {'platane': 4, 'ahorn': 7, 'linde': 9, 'hainbuche': 12}[art]
    for i in range(zahl_ast):
        t = i / max(zahl_ast - 1, 1); h = h0 - .25 + (gabel - h0 + .2) * t; k = min(int(h / D), stamm - 1); w = drall + i * 2.4 + rng.normal(0, .25); steil = {'platane': .85, 'ahorn': .75, 'linde': .55, 'hainbuche': 1.25}[art] + .55 * t + rng.normal(0, .08); a = k
        for j in range(3 if art != 'platane' else 5):
            d = np.array([math.cos(w), math.sin(w), steil + .10 * j]); d /= np.linalg.norm(d); ort.append(ort[a] + d * D); vor.append(a); a = len(ort) - 1
    ort, vor = np.array(ort), list(vor); nah = np.full(len(ziele), 1e9); wer = np.zeros(len(ziele), int); lebt = np.ones(len(ziele), bool); neu = np.arange(len(ort))
    neu = neu[ort[neu, 2] > h0 - .4]
    for _ in range(90):
        if len(neu):
            d = np.linalg.norm(ziele[:, None] - ort[neu][None], axis=2); k = d.argmin(1); naeher = d[np.arange(len(ziele)), k] < nah; nah[naeher] = d[np.arange(len(ziele)), k][naeher]; wer[naeher] = neu[k][naeher]
        lebt &= nah > NAH; zieht = lebt & (nah < WEIT)
        if not zieht.any(): break
        summe = np.zeros_like(ort); v = ziele[zieht] - ort[wer[zieht]]; np.add.at(summe, wer[zieht], v / np.linalg.norm(v, axis=1)[:, None]); aktiv = np.unique(wer[zieht])
        richtung = summe[aktiv]; richtung /= np.maximum(np.linalg.norm(richtung, axis=1)[:, None], 1e-6)
        alt = np.array([ort[i] - ort[vor[i]] if vor[i] >= 0 else (0, 0, D) for i in aktiv]) / D
        richtung = richtung + alt * .55 + np.array([0, 0, zug]) + rng.normal(0, .12, richtung.shape); richtung /= np.linalg.norm(richtung, axis=1)[:, None]
        punkte = ort[aktiv] + richtung * D
        frei = np.array([np.min(np.linalg.norm(ort - q, axis=1)) > D * .55 for q in punkte]); 
        if not frei.any(): break
        neu = np.arange(len(ort), len(ort) + frei.sum()); ort = np.concatenate([ort, punkte[frei]]); vor += [int(i) for i in aktiv[frei]]
    vor = np.array(vor); n = len(ort); last = np.zeros(n); kinder = [[] for _ in range(n)]
    for i in range(1, n): kinder[vor[i]].append(i)
    HOCH = 2.35; duenn = .0065
    for i in range(n - 1, -1, -1): last[i] = max(sum(last[k] for k in kinder[i]), duenn ** HOCH)
    r = last ** (1 / HOCH); brust = r[min(int(1.3 / D), n - 1)]; r = duenn + (r - duenn) * (dick - duenn) / (brust - duenn)
    for _ in range(3):  # Knicke glätten
        g = ort.copy()
        for i in range(stamm, n):
            if kinder[i]: g[i] = .5 * ort[i] + .25 * ort[vor[i]] + .25 * ort[max(kinder[i], key=lambda k: last[k])]
        ort = g
    return ort, vor, r, kinder, huelle, rng


def aeste(ort, vor, r, kinder):
    """Zerlegt den Baum in Ketten: jede läuft vom Abzweig über das jeweils dickste Kind bis zur Spitze"""
    liste, offen = [], [(0, None)]
    while offen:
        i, von = offen.pop(); kette = [i] if von is None else [von, i]
        while kinder[i]:
            k = sorted(kinder[i], key=lambda a: -r[a]); offen += [(a, i) for a in k[1:]]; i = k[0]; kette.append(i)
        liste.append(kette)
    return liste


def rohr(netz, punkte, dicken, seiten, fuss):
    P = np.array(punkte); n = len(P); T = np.gradient(P, axis=0) if n > 1 else P; T /= np.maximum(np.linalg.norm(T, axis=1)[:, None], 1e-6)
    q = np.cross(T[0], (0, 1, 0) if abs(T[0][1]) < .9 else (1, 0, 0)); q /= np.linalg.norm(q); lang = 0.; b = len(netz.v)
    for i in range(n):
        q = q - T[i] * q.dot(T[i]); q /= np.linalg.norm(q); w = np.cross(T[i], q)
        if i: lang += np.linalg.norm(P[i] - P[i - 1])
        for k in range(seiten + 1):
            a = 2 * math.pi * k / seiten; d = dicken[i]
            if fuss: h = P[i][2]; d *= 1 + (.42 + .20 * math.sin(3 * a + 1.) + .12 * math.sin(5 * a)) * math.exp(-max(h, 0) / .16)  # Wurzelanlauf
            e = q * math.cos(a) + w * math.sin(a); p = P[i] + e * d
            netz.v.append((p[0], p[2], -p[1])); netz.n.append((e[0], e[2], -e[1])); netz.u.append((a * max(dicken[min(2, n - 1)], .03), lang)); netz.w.append((0., 0.)); netz.c.append((1., 1., 1., 1.))
    for i in range(n - 1):
        for k in range(seiten):
            a = b + i * (seiten + 1) + k; c = a + seiten + 1; netz.i += [a, a + 1, c + 1, a, c + 1, c]


def kronen(ziel, nur):
    from geo import Netz, schreibe_glb
    os.makedirs(ziel, exist_ok=True)
    for art in KRONEN:
        for nr in range(3):
            if nur and f'{art}{nr}' not in nur and art not in nur: continue
            ort, vor, r, kinder, huelle, rng = wachsen(art, nr); ketten = aeste(ort, vor, r, kinder); h0, h1, R, *_ , stufen = KRONEN[art]; netze = {}
            for stufe, (ab, schritt) in enumerate(((.0085, 1), (.022, 2), (.055, 3))):
                holz = Netz()
                for kette in ketten:
                    k = [i for i in kette[1:] if r[i] >= ab]
                    if not k or (len(k) < 2 and stufe): continue
                    k = [kette[0]] + k; stamm = kette[0] == 0
                    if stamm: k = sorted(set(k))
                    innen = k[1:-1]; k = [k[0]] + (innen if schritt == 1 else innen[::schritt]) + [k[-1]]; P = [ort[i] for i in k]; d = [min(r[i], r[k[1]]) if not stamm else r[i] for i in k]
                    if stamm: P = [np.array([0, 0, -.35]), np.array([0, 0, 0.]), np.array([0, 0, .07])] + ([np.array([0, 0, .16])] if stufe == 0 else []) + P[1:]; d = [r[0], r[0]] + [r[0]] * (2 if stufe == 0 else 1) + d[1:]
                    if len(kette) and not kinder[kette[-1]] and stufe == 0: d[-1] = .003
                    s = (12, 8, 5)[stufe] if d[0] > .08 else (7, 5, 4)[stufe] if d[0] > .035 else (4, 3, 3)[stufe]
                    rohr(holz, P, d, s, stamm and stufe < 2)
                netze[f'holz_{stufe}'] = {'Holz': holz}
            # Ansätze der Zweige: alle dünnen Äste
            duenn = [i for i in range(1, len(ort)) if r[i] < .020 and ort[i][2] > h0 - .1]; mitte = np.array([0, 0, h0 + (h1 - h0) * .42]); spitzen = [i for i in duenn if not kinder[i]]
            alle = []; feld = np.array([ort[i] for i in duenn])
            for stufe, zahl in enumerate(stufen):
                laub = Netz(); K = ZWEIGE[art][5] * (1., 1.30, 1.95, 3.4)[stufe]; wahl = list(spitzen); rng.shuffle(wahl)
                if len(wahl) < zahl: rest = [i for i in duenn if kinder[i]]; rng.shuffle(rest); wahl += rest
                while len(wahl) < zahl: wahl += wahl
                for i in wahl[:zahl]:
                    p = ort[i] + rng.normal(0, .05, 3); d = ort[i] - ort[vor[i]]; d /= np.linalg.norm(d); aus = (p - mitte) * np.array([1., 1., .8]); tief = np.linalg.norm(aus); aus /= max(tief, 1e-6)
                    d = d * .7 + aus * .55 + rng.normal(0, .42, 3) + np.array([0, 0, -.18]); d /= np.linalg.norm(d); n = aus * .5 + np.array([0, 0, .55]) + rng.normal(0, .55, 3); n -= d * n.dot(d); n /= np.linalg.norm(n); q = np.cross(d, n)
                    if stufe: p = p - d * K * (.12 + .10 * stufe)
                    k = K * rng.uniform(.80, 1.12)
                    # Verschattung: wie viel Laub liegt zwischen hier und dem Himmel?
                    v = feld - (p + d * k * .5); a = np.linalg.norm(v, axis=1); oben = (aus * .6 + np.array([0, 0, .8])); dicht = np.sum(np.exp(-(a / .85) ** 2) * np.clip((v @ oben) / np.maximum(a, .05), 0, 1)); licht = math.exp(-dicht * 2.6 * 6 / max(len(feld), 1) * 32 / 6)
                    ton = rng.normal(1., .07); warm = rng.normal(0, .035); farbe = tuple(np.clip(np.array([ton * (1 + warm), ton, ton * (1 - warm)]) * .8, 0, 1)); f = rng.integers(4); fu, fv = f % 2 * .5, f // 2 * .5; b = len(laub.v); phase = rng.random()
                    falz = .10 * k if stufe == 0 else 0.
                    for v_, w_ in ((0., 0.), (1., 1.)):
                        for u_ in ((0., .5, 1.) if stufe == 0 else (0., 1.)):
                            e = p + q * (u_ - .5) * k + d * v_ * k + n * (falz * (1 - 2 * abs(u_ - .5)) - .10 * k * v_ * v_); m = (e - mitte) * np.array([1., 1., .8]); m /= max(np.linalg.norm(m), 1e-6)
                            nn = m * .62 + n * (.45 if n.dot(m) > 0 else -.25) + q * (u_ - .5) * .35 + np.array([0, 0, .22]); nn /= np.linalg.norm(nn)
                            laub.v.append((e[0], e[2], -e[1])); laub.n.append((nn[0], nn[2], -nn[1])); laub.u.append((fu + .002 + .496 * u_, 1 - fv - .002 - .496 * v_)); laub.w.append((phase, w_)); laub.c.append((*farbe, max(licht, .22)))
                    laub.i += [b, b + 1, b + 4, b, b + 4, b + 3, b + 1, b + 2, b + 5, b + 1, b + 5, b + 4] if stufe == 0 else [b, b + 1, b + 3, b, b + 3, b + 2]
                    alle.append(licht)
                netze[f'laub_{stufe}'] = {'Laub': laub}
            zahl = schreibe_glb(f'{ziel}/{art}{nr}.glb', netze); print('BAUM', f'{art}{nr}', len(ort), 'Punkte', len(spitzen), 'Spitzen', zahl, 'Dreiecke', {k: len(list(v.values())[0].i) // 3 for k, v in netze.items()}, 'Licht', round(float(np.mean(alle)), 2), 'Fuß', round(float(r[0]), 3))


if __name__ == '__main__':
    was, *rest = sys.argv[sys.argv.index('--') + 1:]
    if was == 'zweige': zweige(rest[0], rest[1], rest[2:])
    else: kronen(rest[0], rest[1:])
