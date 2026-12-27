"""Räume hinter den Fenstern: 16 Läden, ihre Auslagen und acht Wohnungen, eingerichtet und gerechnet in Blender.

blender --background --factory-startup --python werkzeuge/laeden.py -- <Modelle> <Schuhe> <Schriften> <Ziel> [laden3 ware3 wohnung1 …]
  Modelle: je Modell von Poly Haven (CC0) ein Ordner mit <Name>.gltf, die Namen stehen unten in den Räumen
  Schuhe:  Ordner clothes aus dem MakeHuman-Paket shoes01, benutzt werden nur die Modelle unter CC0
  Schriften: Oswald.ttf, Lobster-Regular.ttf, PlayfairDisplay.ttf und Montserrat.ttf von Google Fonts (OFL)
  Ziel:    Ordner für die Bilder, material.py fügt sie zu laeden.webp und auslagen.webp zusammen

Ein Laden ist 7 m breit, 3,2 m hoch und 5,5 m tief, eine Wohnung 4,2 × 2,6 × 4,5 m. Die Kamera steht so weit vor dem Fenster, wie der
Raum tief ist. Darum liegt ein Punkt des Raums im Bild bei (x, z) · T / (T + Tiefe), damit findet fassade.gdshader jede Stelle wieder.
Auslagen sind 3,3 × 2,2 m groß, von vorn ohne Fluchtpunkt aufgenommen und freigestellt.
x = rechts, y = in den Raum hinein, z = oben. Die Reihenfolge der Läden steht auch in material.py (Schilder)."""
import bpy, sys, os, math, random, glob
from mathutils import Matrix, Vector

HIER = os.path.dirname(os.path.abspath(__file__))
MODELLE, SCHUHE, SCHRIFTEN, ZIEL, *NUR = sys.argv[sys.argv.index('--') + 1:]
LADEN, WOHNUNG, WARE = (7., 5.5, 3.2), (4.2, 4.5, 2.6), (3.3, 2.2)

# ------------------------------------------------------------------ Farben und Körper
_stoffe, _vorlagen = {}, {}


def lin(h):
    h = h.lstrip('#')
    return tuple((int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1.,)


def stoff(farbe, rau=.65, metall=0., licht=0.):
    """Einfarbiges Material, farbe als Hexzahl. licht > 0 leuchtet."""
    k = (farbe, rau, metall, licht)
    if k not in _stoffe:
        m = bpy.data.materials.new('S'); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = lin(farbe); b.inputs['Roughness'].default_value = rau; b.inputs['Metallic'].default_value = metall
        if licht:
            b.inputs['Emission Color'].default_value = lin(farbe); b.inputs['Emission Strength'].default_value = licht
        _stoffe[k] = m
    return _stoffe[k]


def fliesen(a, b, breit, hoch, fuge='8a857c', rau=.45, dreh=0., versatz=.5):
    """Dielen, Parkett oder Fliesen: zwei Farbtöne im Wechsel, Maße in Metern."""
    k = (a, b, breit, hoch, fuge, rau, dreh, versatz)
    if k not in _stoffe:
        m = bpy.data.materials.new('F'); m.use_nodes = True; n = m.node_tree.nodes; l = m.node_tree.links
        z = n.new('ShaderNodeTexBrick'); g = n.new('ShaderNodeNewGeometry'); r = n.new('ShaderNodeMapping'); s = n.new('ShaderNodeTexNoise'); x = n.new('ShaderNodeMix')
        x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs['Factor'].default_value = .35; s.inputs['Scale'].default_value = 2.4; s.inputs['Detail'].default_value = 6
        r.inputs['Rotation'].default_value = (0, 0, math.radians(dreh)); z.offset = versatz
        for i, v in (('Color1', lin(a)), ('Color2', lin(b)), ('Mortar', lin(fuge)), ('Scale', 1.), ('Mortar Size', .004), ('Brick Width', breit), ('Row Height', hoch)): z.inputs[i].default_value = v
        l.new(g.outputs['Position'], r.inputs['Vector']); l.new(r.outputs['Vector'], z.inputs['Vector']); l.new(g.outputs['Position'], s.inputs['Vector'])
        l.new(z.outputs['Color'], x.inputs['A']); l.new(s.outputs['Color'], x.inputs['B']); l.new(x.outputs['Result'], n['Principled BSDF'].inputs['Base Color'])
        n['Principled BSDF'].inputs['Roughness'].default_value = rau
        _stoffe[k] = m
    return _stoffe[k]


class Haufen:
    """Viele Quader in einem Netz, jeder mit eigener Farbe."""
    def __init__(s, rau=.6): s.p, s.f, s.c, s.rau, s.m = [], [], [], rau, Matrix()

    def an(s, x=0., y=0., dreh=0.):
        """Alles Weitere steht an dieser Stelle, dreh = 90 an der linken und -90 an der rechten Wand"""
        s.m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(dreh), 4, 'Z'); return s

    def quader(s, x, y, z, b, t, h, farbe, dreh=0., kipp=0., oben=1.):
        """x, y = Mitte, z = Unterkante, oben = Verjüngung nach oben"""
        i = len(s.p); m = s.m @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(dreh, 4, 'Z') @ Matrix.Rotation(kipp, 4, 'Y')
        for k, w in ((0, 1.), (h, oben)):
            for a, c in ((-.5, -.5), (.5, -.5), (.5, .5), (-.5, .5)): s.p.append(tuple(m @ Vector((a * b * w, c * t * w, k))))
        s.f += [(i, i + 3, i + 2, i + 1), (i + 4, i + 5, i + 6, i + 7)] + [(i + k, i + (k + 1) % 4, i + 4 + (k + 1) % 4, i + 4 + k) for k in range(4)]
        s.c += [lin(farbe)] * 6

    def rund(s, x, y, z, profil, farben, n=12):
        """Drehkörper aus (Radius, Höhe), farben je Abschnitt oder eine für alle"""
        i = len(s.p)
        for r, h in profil: s.p += [tuple(s.m @ Vector((x + r * math.cos(2 * math.pi * k / n), y + r * math.sin(2 * math.pi * k / n), z + h))) for k in range(n)]
        for a in range(len(profil) - 1):
            for k in range(n):
                s.f.append((i + a * n + k, i + a * n + (k + 1) % n, i + (a + 1) * n + (k + 1) % n, i + (a + 1) * n + k)); s.c.append(lin(farben if isinstance(farben, str) else farben[a]))

    def fertig(s, glatt=False):
        if not s.p: return
        m = bpy.data.meshes.new('H'); m.from_pydata(s.p, [], s.f); a = m.color_attributes.new('farbe', 'FLOAT_COLOR', 'CORNER')
        for f, c in zip(m.polygons, s.c):
            f.use_smooth = glatt
            for k in f.loop_indices: a.data[k].color = c
        o = bpy.data.objects.new('H', m); bpy.context.scene.collection.objects.link(o)
        k = ('haufen', s.rau)
        if k not in _stoffe:
            t = bpy.data.materials.new('H'); t.use_nodes = True; n = t.node_tree; q = n.nodes.new('ShaderNodeVertexColor'); q.layer_name = 'farbe'
            n.links.new(q.outputs['Color'], n.nodes['Principled BSDF'].inputs['Base Color']); n.nodes['Principled BSDF'].inputs['Roughness'].default_value = s.rau; _stoffe[k] = t
        m.materials.append(_stoffe[k])
        if not glatt:
            b = o.modifiers.new('B', 'BEVEL'); b.width = .004; b.segments = 1; b.limit_method = 'ANGLE'
        return o


def kasten(x, y, z, b, t, h, s, dreh=0., rund=.006):
    m = bpy.data.meshes.new('K'); v = [(i * b / 2, j * t / 2, k * h) for k in (0, 1) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    m.from_pydata(v, [], [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]); m.materials.append(s)
    o = bpy.data.objects.new('K', m); o.location = (x, y, z); o.rotation_euler.z = math.radians(dreh); bpy.context.scene.collection.objects.link(o)
    if rund:
        q = o.modifiers.new('B', 'BEVEL'); q.width = min(rund, min(b, t, h) * .3); q.segments = 2
    return o


def rolle(x, y, z, r, h, s, r2=None, n=32):
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r if r2 is None else r2, depth=h, location=(x, y, z + h / 2)); o = bpy.context.object; o.data.materials.append(s)
    for f in o.data.polygons: f.use_smooth = len(f.vertices) == 4
    return o


def modell(name, x, y, z=0., dreh=0., mass=1., teil=None):
    """Modell von Poly Haven, Mitte der Grundfläche auf x, y, z. dreh in Grad, 0 = Vorderseite zur Kamera. teil = Nummer eines Einzelstücks."""
    k = (name, teil)
    if k not in _vorlagen:
        vorher = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{MODELLE}/{name}/{name}.gltf'); neu = [o for o in bpy.data.objects if o not in vorher]
        bpy.context.view_layer.update()
        if teil is not None:
            netze = sorted((o for o in neu if o.type == 'MESH'), key=lambda o: o.name); nimm = [netze[teil % len(netze)]]
        else: nimm = [o for o in neu if o.type == 'MESH']
        ecken = [o.matrix_world @ Vector(e) for o in nimm for e in o.bound_box]
        u, v = Vector(map(min, zip(*ecken))), Vector(map(max, zip(*ecken))); weg = Matrix.Translation((-(u.x + v.x) / 2, -(u.y + v.y) / 2, -u.z))
        s = bpy.data.collections.new(name); welt = {o: weg @ o.matrix_world for o in nimm}
        for o in nimm:
            o.parent = None; o.matrix_world = welt[o]
            for c in list(o.users_collection): c.objects.unlink(o)
            s.objects.link(o)
        for o in neu:
            if o not in nimm: bpy.data.objects.remove(o)
        _vorlagen[k] = s
    o = bpy.data.objects.new(name, None); o.instance_type = 'COLLECTION'; o.instance_collection = _vorlagen[k]
    o.location = (x, y, z); o.rotation_euler.z = math.radians(dreh); o.scale = (mass,) * 3; bpy.context.scene.collection.objects.link(o)
    return o


def schuh(name, x, y, z, dreh=0., mass=1.):
    """Ein Paar Schuhe aus dem MakeHuman-Paket (Einheit dort: Dezimeter)"""
    k = ('schuh', name)
    if k not in _vorlagen:
        p = glob.glob(f'{SCHUHE}/{name}/*.obj')[0]; vorher = set(bpy.data.objects); bpy.ops.wm.obj_import(filepath=p); o = [q for q in bpy.data.objects if q not in vorher][0]
        bpy.context.view_layer.update(); o.data.materials.clear(); m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree
        bild = [b for b in glob.glob(f'{SCHUHE}/{name}/*.png') if 'spec' not in b.lower() and 'norm' not in b.lower() and 'bump' not in b.lower()]
        if bild:
            t = n.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(bild[0]); n.links.new(t.outputs['Color'], n.nodes['Principled BSDF'].inputs['Base Color'])
        n.nodes['Principled BSDF'].inputs['Roughness'].default_value = .4; o.data.materials.append(m)
        o.data.transform(o.matrix_world); o.matrix_world = Matrix(); o.data.transform(Matrix.Scale(.1, 4))
        e = [v.co for v in o.data.vertices]; u, v = Vector(map(min, zip(*e))), Vector(map(max, zip(*e))); o.data.transform(Matrix.Translation((-(u.x + v.x) / 2, -(u.y + v.y) / 2, -u.z)))
        s = bpy.data.collections.new(name)
        for c in list(o.users_collection): c.objects.unlink(o)
        s.objects.link(o); _vorlagen[k] = s
    o = bpy.data.objects.new(name, None); o.instance_type = 'COLLECTION'; o.instance_collection = _vorlagen[k]; o.location = (x, y, z); o.rotation_euler.z = math.radians(dreh); o.scale = (mass,) * 3
    bpy.context.scene.collection.objects.link(o)


SCHUHMODELLE = ['toigo_flats', 'toigo_ballet_flats', 'toigo_ballet_flats_with_bows', 'toigo_mj_cloth_shoes', 'toigo_stiletto_booties', 'toigo_ankle_boots_female', 'toigo_ankle_boots_male', 'culturalibre_male_boots']


def puppe(figur, oben, unten, farben, x, y, z=.0, dreh=0., haut='e9e4da'):
    """Schaufensterpuppe ohne Kopf aus unseren eigenen Figuren. farben: {Stoffnummer aus figuren.py: Hexzahl}"""
    vorher = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{HIER}/../assets/figur/{figur}.glb'); neu = [o for o in bpy.data.objects if o not in vorher]
    ger = next(o for o in neu if o.type == 'ARMATURE')  # steht mit ausgebreiteten Armen
    bpy.context.view_layer.objects.active = ger
    for b in ger.pose.bones:
        n = b.name.lower()
        if n.startswith('upperarm'):
            w = b.matrix.copy(); kopf = b.head.copy(); achse = Vector((0, 1, 0)); s = 1 if kopf.x > 0 else -1
            b.matrix = Matrix.Translation(kopf) @ Matrix.Rotation(s * math.radians(74 if s > 0 else 70), 4, achse) @ Matrix.Translation(-kopf) @ w
            bpy.context.view_layer.update()
    behalten = {f'oben_{oben}', f'unten_{unten}'}
    for o in neu:
        if o.type == 'MESH':
            if o.name.split('.')[0] not in behalten:
                bpy.data.objects.remove(o); continue
            o.data.materials.clear(); a = o.data.color_attributes[0]; nr = {}
            for f in o.data.polygons:
                c = a.data[f.loop_indices[0]].color if a.domain == 'CORNER' else a.data[f.vertices[0]].color
                k = int(round(c[0] * 255))  # die Stoffzahl steht unverändert in der Farbe
                if k not in nr:
                    nr[k] = len(o.data.materials); o.data.materials.append(stoff(farben.get(k, haut if k in (0, 7) else '3b3b40'), .35 if k in (0, 7) else .85))
                f.material_index = nr[k]
    ger.location = (x, y, z); ger.rotation_euler = (0, 0, math.radians(dreh)) if ger.rotation_mode != 'QUATERNION' else ger.rotation_euler
    if ger.rotation_mode == 'QUATERNION': ger.rotation_quaternion = Matrix.Rotation(math.radians(dreh), 3, 'Z').to_quaternion()
    bpy.context.view_layer.update()
    hals = max((ger.matrix_world @ b.head for b in ger.pose.bones if 'neck' in b.name.lower()), key=lambda v: v.z)
    rolle(hals.x, hals.y, hals.z - .05, .058, .14, stoff(haut, .35), .050); bpy.ops.mesh.primitive_uv_sphere_add(radius=.05, location=(hals.x, hals.y, hals.z + .09)); k = bpy.context.object; k.scale.z = .5; k.data.materials.append(stoff(haut, .35))
    kasten(x, y, z - .01, .46, .34, .014, stoff('b9bcc0', .25, .9))


# ------------------------------------------------------------------ Licht, Raum, Kamera
def flaeche(ort, ziel, b, h, watt, farbe='ffffff'):
    l = bpy.data.lights.new('L', 'AREA'); l.shape = 'RECTANGLE'; l.size, l.size_y, l.energy, l.color = b, h, watt, lin(farbe)[:3]
    o = bpy.data.objects.new('L', l); o.location = ort; o.rotation_euler = (Vector(ziel) - Vector(ort)).to_track_quat('-Z', 'Y').to_euler(); o.visible_camera = False; bpy.context.scene.collection.objects.link(o)


def strahler(x, y, z, watt=28, farbe='ffe9cc', winkel=75):
    """Einbaustrahler: helle Scheibe in der Decke und ein Lichtkegel"""
    rolle(x, y, z - .012, .075, .02, stoff('e8e8e6', .4)); rolle(x, y, z - .016, .055, .02, stoff('fff3dc', .5, 0, 9.))
    l = bpy.data.lights.new('S', 'SPOT'); l.energy, l.color, l.spot_size, l.spot_blend, l.shadow_soft_size = watt, lin(farbe)[:3], math.radians(winkel), .6, .05
    o = bpy.data.objects.new('S', l); o.location = (x, y, z - .05); bpy.context.scene.collection.objects.link(o)


def pendel(x, y, z, decke, s, r=.18, licht='ffe2b0'):
    """Hängelampe mit Schirm, z = Unterkante"""
    rolle(x, y, z, .006, decke - z, stoff('202022')); rolle(x, y, z, r, r * .9, s, r * .28); bpy.ops.mesh.primitive_uv_sphere_add(radius=r * .38, location=(x, y, z + .03)); bpy.context.object.data.materials.append(stoff(licht, .5, 0, 5.))
    l = bpy.data.lights.new('P', 'POINT'); l.energy, l.color, l.shadow_soft_size = 14, lin(licht)[:3], .06; o = bpy.data.objects.new('P', l); o.location = (x, y, z - .08); bpy.context.scene.collection.objects.link(o)


def leeren():
    global _stoffe, _vorlagen
    _stoffe, _vorlagen = {}, {}; bpy.ops.wm.read_factory_settings(use_empty=True); s = bpy.context.scene; s.world = bpy.data.worlds.new('W'); s.world.use_nodes = True
    s.world.node_tree.nodes['Background'].inputs[0].default_value = (.32, .34, .38, 1); s.world.node_tree.nodes['Background'].inputs[1].default_value = .35
    s.render.engine = 'CYCLES'; p = bpy.context.preferences.addons['cycles'].preferences
    for art in ('OPTIX', 'CUDA', 'HIP', 'ONEAPI', 'METAL'):
        try: p.compute_device_type = art
        except TypeError: continue
        p.get_devices(); gut = [d for d in p.devices if d.type == art]
        if gut:
            for d in p.devices: d.use = d.type == art
            s.cycles.device = 'GPU'; break
    s.cycles.samples = 160; s.cycles.use_denoising = True; s.cycles.max_bounces = 6; s.view_settings.view_transform = 'Standard'; s.render.image_settings.file_format = 'PNG'


def huelle(masse, boden, wand, seite, decke):
    B, T, H = masse
    for o in (kasten(0, T / 2, -.1, B + .4, T + .2, .1, boden, rund=0), kasten(0, T / 2, H, B + .4, T + .2, .1, decke, rund=0), kasten(0, T + .05, 0, B + .4, .1, H, wand, rund=0),
              kasten(-B / 2 - .05, T / 2, 0, .1, T + .2, H, seite, rund=0), kasten(B / 2 + .05, T / 2, 0, .1, T + .2, H, seite, rund=0)): o.name = 'Huelle'


def aufnehmen(name, masse, px, watt=170, tag=110):
    B, T, H = masse; s = bpy.context.scene
    flaeche((0, T * .5, H - .06), (0, T * .5, 0), B * .7, T * .7, watt, 'fff1de'); flaeche((0, -.15, H * .55), (0, T, H * .35), B, H * .9, tag, 'eaf2ff')
    k = bpy.data.objects.new('K', bpy.data.cameras.new('K')); s.collection.objects.link(k); s.camera = k; k.location = (0, -T, H / 2); k.rotation_euler = (math.pi / 2, 0, 0)
    k.data.sensor_fit = 'HORIZONTAL'; k.data.sensor_width = 36.; k.data.lens = 36. * T / B; k.data.clip_start = .1
    s.render.resolution_x, s.render.resolution_y = px; s.render.pixel_aspect_x = 1.; s.render.pixel_aspect_y = 1.
    v = (B / px[0]) / (H / px[1])  # Verhältnis der Bildpunkte, Blender verlangt Werte ab 1
    if v >= 1: s.render.pixel_aspect_x = v
    else: s.render.pixel_aspect_y = 1 / v
    s.render.filepath = f'{ZIEL}/{name}.png'; bpy.ops.render.render(write_still=True)


def freistellen(name, px=(768, 512)):
    s = bpy.context.scene; s.render.film_transparent = True; s.render.image_settings.color_mode = 'RGBA'
    flaeche((-1.6, -3., 3.2), (0, .5, .8), 3., 2., 230, 'f3f6ff'); flaeche((2.4, -2.4, 1.6), (0, .5, .9), 2., 2., 70); flaeche((0, .5, 3.1), (0, .5, 0), 3., .8, 90, 'ffe9cc')
    k = bpy.data.objects.new('K', bpy.data.cameras.new('K')); s.collection.objects.link(k); s.camera = k; k.location = (0, -4, WARE[1] / 2); k.rotation_euler = (math.pi / 2, 0, 0); k.data.type = 'ORTHO'; k.data.ortho_scale = WARE[0]
    s.render.resolution_x, s.render.resolution_y = px; s.render.filepath = f'{ZIEL}/{name}.png'; bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------------ Waren in Reihen
BUNT = ['b33a32', '2f5d8a', 'd9a441', '3f6b4a', 'e8e2d2', '6d3b5a', '2b2b30', 'c9662f', '7fa3b8', 'a8956f', 'efe9dc', '8c2f39']
KLEID = ['2b3442', 'b9a98c', '7a2f33', 'e6e1d6', '46574a', '1f1f22', '8a97a6', 'c98b6b', '5b4a6a', 'd7c9b0', '93342c', '3d5a73']
FLASCHE = [(.036, 0), (.037, .19), (.014, .25), (.014, .31), (.016, .312), (.016, .325)]
Z = random.Random(5)


def regal(h, x, y, b, hoch, t, faecher, farbe, unten=.08):
    """Regal aus Brettern, die Front zeigt nach vorn. Rückgabe: Höhen der Böden und die Höhe eines Fachs"""
    d = .026
    for q in (x - b / 2 + d / 2, x + b / 2 - d / 2): h.quader(q, y, 0, d, t, hoch, farbe)
    h.quader(x, y + t / 2 - .006, 0, b, .012, hoch, farbe); z = [unten + (hoch - unten - d) * i / faecher for i in range(faecher + 1)]
    for q in z: h.quader(x, y, q, b - 2 * d, t, d, farbe)
    return [q + d for q in z[:-1]], (hoch - unten) / faecher - d


def buecher(h, x0, x1, y, z, hoch, dicht=.93):
    x = x0
    while x < x1 - .05:
        b, g = Z.uniform(.016, .048), min(hoch * .92, Z.uniform(.19, .30))
        if Z.random() < dicht: h.quader(x + b / 2, y - Z.uniform(0, .015), z, b, Z.uniform(.13, .19), g, Z.choice(BUNT), kipp=0. if Z.random() < .96 else .13)
        x += b + .001


def buchstapel(h, x, y, z, n, dreh=0.):
    for i in range(n):
        d = Z.uniform(.018, .045); h.quader(x + Z.uniform(-.012, .012), y, z, Z.uniform(.15, .20), Z.uniform(.21, .26), d, Z.choice(BUNT), dreh + Z.uniform(-.15, .15)); z += d
    return z


def kartons(h, x0, x1, y, z, hoch, farben, lage=1):
    x = x0
    while x < x1 - .09:
        b, g = Z.uniform(.06, .17), Z.uniform(.45, .92) * hoch / lage; f = Z.choice(farben)
        for i in range(lage):
            h.quader(x + b / 2, y, z + i * g, b * .96, .14, g * .97, f); h.quader(x + b / 2, y - .071, z + i * g + g * .3, b * .7, .003, g * .3, Z.choice(['f4f2ec', 'e3b23c', '2d4f7c', 'ba3b35']))
        x += b


def flaschen(h, x0, x1, y, z, farben=('1f3324', '2a2118', '3b1a1e', '55602f'), schritt=.088):
    x = x0 + schritt / 2
    while x < x1:
        h.rund(x, y, z, FLASCHE, [Z.choice(farben)] * 3 + [Z.choice(['7a1f28', 'b8912f', '222222'])] * 2); h.rund(x, y, z + .06, [(.0375, 0), (.0375, .085)], Z.choice(['f1ecdc', 'e6d9b8', 'f5f5f2'])); x += schritt


def stapel(h, x0, x1, y, z, hoch):
    """zusammengelegte Pullover und Hemden"""
    x = x0 + .17
    while x < x1 - .12:
        q, f = z, Z.choice(KLEID)
        for i in range(Z.randint(2, max(2, int(hoch * .8 / .042)))):
            if Z.random() < .35: f = Z.choice(KLEID)
            h.quader(x + Z.uniform(-.008, .008), y, q, .27, .30, .038, f, oben=.97); q += .042
        x += .33


def stange(h, x, y, breit, z=1.62, laenge=(.62, 1.05)):
    """Kleiderstange, die Bügel hängen quer, man sieht die Ärmelseite"""
    h.quader(x, y, z, breit, .024, .024, 'b8bbc0')
    for q in (-1, 1): h.quader(x + q * breit / 2, y, 0, .026, .026, z, 'b8bbc0'); h.quader(x + q * breit / 2, y, 0, .03, .5, .024, 'b8bbc0')
    a = x - breit / 2 + .06; f = Z.choice(KLEID); g = Z.uniform(*laenge)
    while a < x + breit / 2 - .05:
        if Z.random() < .3: f, g = Z.choice(KLEID), Z.uniform(*laenge)
        d = Z.uniform(.028, .055); h.quader(a, y, z - .05 - g, d * 1.5, .46, g, f, Z.uniform(-.10, .10), oben=.62); h.quader(a, y, z - .05, .006, .012, .06, '9a9da2'); a += d + .012


def laib(x, y, z, l, b, hoch, farbe='b87a3e', dreh=0.):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=.5, location=(x, y, z + hoch * .42)); o = bpy.context.object; o.scale = (l, b, hoch * 1.15); o.rotation_euler.z = math.radians(dreh)
    k = ('brot', farbe)
    if k not in _stoffe:
        m = bpy.data.materials.new('B'); m.use_nodes = True; n = m.node_tree; t = n.nodes.new('ShaderNodeTexNoise'); r = n.nodes.new('ShaderNodeValToRGB'); g = n.nodes.new('ShaderNodeNewGeometry')
        t.inputs['Scale'].default_value = 16; r.color_ramp.elements[0].color = tuple(c * .45 for c in lin(farbe)[:3]) + (1,); r.color_ramp.elements[1].color = lin('e4bd82'); r.color_ramp.elements[0].position = .38; r.color_ramp.elements[1].position = .72
        n.links.new(g.outputs['Position'], t.inputs['Vector']); n.links.new(t.outputs['Fac'], r.inputs['Fac']); n.links.new(r.outputs['Color'], n.nodes['Principled BSDF'].inputs['Base Color']); _stoffe[k] = m
    o.data.materials.append(_stoffe[k])
    for f in o.data.polygons: f.use_smooth = True


def plakat(x, y, z, b, h, art, dreh=0., rahmen='2a2a2c'):
    """Bild an der Wand: 0 Meer, 1 Berge, 2 Stadt am Abend, 3 Farbflächen"""
    import numpy as np
    n = 512; v, u = np.mgrid[0:n, 0:n] / (n - 1.); r = np.random.default_rng(art * 7 + int(abs(x) * 10)); f = lambda c: np.array(lin(c)[:3]); c = f('9fc6e2') * (1 - v[..., None]) + f('2f6fae') * v[..., None]
    if art == 0:
        c[v < .42] = f('1f7f96'); c[v < .16 + .05 * np.sin(u * 5)] = f('e2cb9a'); c[(u - .72) ** 2 + (v - .78) ** 2 < .006] = f('fff2b8')
    elif art == 1:
        for h0, a, fa in ((.62, .16, 'b9c6d6'), (.45, .20, '6f8aa0'), (.26, .12, '3f6a45')):
            linie = h0 + sum(a / k * np.sin(u * k * 6.3 + r.uniform(0, 6)) * .5 for k in (1, 2, 5, 11)); c[v < linie] = f(fa)
    elif art == 2:
        c = f('f0a05a') * (1 - v[..., None]) + f('35305e') * v[..., None]
        for i in range(14): c[(abs(u - r.random()) < r.uniform(.02, .06)) & (v < r.uniform(.2, .6))] = f('17182a')
    elif art == 3:
        c = np.ones((n, n, 3)) * f('ece4d4')
        for i in range(5): c[(abs(u - r.uniform(.1, .9)) < r.uniform(.05, .25)) & (abs(v - r.uniform(.1, .9)) < r.uniform(.05, .22))] = f(Z.choice(BUNT))
    i = bpy.data.images.new('P', n, n, float_buffer=True); i.pixels.foreach_set(np.dstack([c, np.ones((n, n))]).astype('f4').ravel()); m = bpy.data.materials.new('P'); m.use_nodes = True; t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = i
    m.node_tree.links.new(t.outputs['Color'], m.node_tree.nodes['Principled BSDF'].inputs['Base Color']); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .4
    w = math.radians(dreh); q = lambda a, c, e: (x + a * math.cos(w) - c * math.sin(w), y + a * math.sin(w) + c * math.cos(w), z + e)
    e = bpy.data.meshes.new('P'); e.from_pydata([q(-b / 2, -.022, 0), q(b / 2, -.022, 0), q(b / 2, -.022, h), q(-b / 2, -.022, h)], [], [(0, 1, 2, 3)]); l = e.uv_layers.new()
    for k, uv in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))): l.data[k].uv = uv
    e.materials.append(m); o = bpy.data.objects.new('P', e); bpy.context.scene.collection.objects.link(o); kasten(x, y, z - .02, b + .04, .03, h + .04, stoff(rahmen, .4), dreh)


def text(x, y, z, zeile, hoch, farbe='f4f1ea', schrift='Oswald', dreh=0., breit=9., licht=0.):
    """Schrift an der Wand oder auf einem Schild, x = Mitte, z = Grundlinie, breit = höchstens so lang"""
    k = ('schrift', schrift)
    if k not in _stoffe: _stoffe[k] = bpy.data.fonts.load(f'{SCHRIFTEN}/{schrift}.ttf')
    c = bpy.data.curves.new('T', 'FONT'); c.body, c.font, c.size, c.align_x, c.offset, c.extrude = zeile, _stoffe[k], hoch * 1.35, 'CENTER', 0., .001; o = bpy.data.objects.new('T', c); c.materials.append(stoff(farbe, .6, 0, licht))
    o.location = (x, y, z); o.rotation_euler = (math.pi / 2, 0, math.radians(dreh)); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.update()
    if o.dimensions.x > breit: o.scale = (breit / o.dimensions.x,) * 3


def anschlag(x, y, z, b, h, zeilen, grund, farbe='f7f4ec', schrift='Oswald', dreh=0.):
    """Plakat mit Text, zeilen = [(Text, Anteil an der Höhe), …] von oben nach unten"""
    w = math.radians(dreh); kasten(x, y, z, b, .012, h, stoff(grund, .55), dreh); hier = z + h * .92
    for zeile, teil in zeilen: hier -= h * teil * 1.25; text(x + .010 * math.sin(w), y - .010 * math.cos(w), hier, zeile, h * teil, farbe, schrift, dreh, b * .84)


def bluete(x, y, z, r, farbe):
    for i in range(5):
        a = 2 * math.pi * i / 5 + x * 9; bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=r * .62, location=(x + r * .55 * math.cos(a), y + r * .55 * math.sin(a), z)); o = bpy.context.object; o.scale.z = .55; o.data.materials.append(stoff(farbe, .75))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=r * .36, location=(x, y, z + r * .22)); bpy.context.object.data.materials.append(stoff('e8b830', .8))


def raster(nx, ny, H, B=5.4, T=4.4, **k):
    for i in range(nx):
        for j in range(ny): strahler(-B / 2 + B * i / max(nx - 1, 1), .7 + (T - .7) * j / max(ny - 1, 1), H, **k)


DIELE, PARKETT = lambda: fliesen('a98258', '8f6b45', .14, 1.4, '4a3826', .4, 0, .37), lambda: fliesen('7a5638', '654630', .12, .9, '2e2219', .35, 0, .43)
WEISS, CREME = 'eeece6', 'e9e0cd'


# ------------------------------------------------------------------ Die Läden
def laden0():  # Mode
    huelle(LADEN, DIELE(), stoff('cdbfae'), stoff(WEISS), stoff('f1f0ec')); raster(4, 3, 3.2); h = Haufen(.85)
    for i in range(2):
        z, f = regal(h.an(-3.25, 1.3 + 2.1 * i, 90), 0, 0, 1.9, 2.3, .36, 6, 'e2ddd4')
        for q in z: stapel(h, -.9, .9, -.02, q, f)
    stange(h.an(3.1, 1.5, -90), 0, 0, 2.0); stange(h.an(3.1, 3.8, -90), 0, 0, 1.8); stange(h.an(-1.0, 4.6), 0, 0, 1.9); stange(h.an(.2, 2.9), 0, 0, 1.5, 1.42, (.5, .8))
    h.an(-1.1, 2.0); h.quader(0, 0, .72, 1.4, .8, .05, 'c8ad86')
    for q in (-.62, .62): h.quader(q, 0, 0, .05, .7, .72, 'c8ad86')
    stapel(h, -.68, .72, -.18, .77, .26); stapel(h, -.68, .72, .2, .77, .3); h.fertig()
    kasten(1.9, 4.5, 0, 1.8, .55, 1.02, stoff('f3f1ec', .35)); modell('CashRegister_01', 2.3, 4.5, 1.02, 180, .8); modell('ornate_mirror_01', -2.6, 5.4, .75, 0, 2.2); plakat(1.9, 5.44, 1.45, 1.3, 1.0, 3); modell('Ottoman_01', 1.3, 1.6, 0, 20); modell('potted_plant_01', 3.0, 5.0)


def laden1():  # Bäckerei
    huelle(LADEN, fliesen('d8d0c0', 'cbc1ae', .3, .3, 'a59b8a', .3, 0, 0), fliesen('f0ebdf', 'e8e1d1', .15, .075, 'cfc7b6', .2), stoff(CREME), stoff('f3efe6')); raster(4, 2, 3.2, T=2.8); h = Haufen(.7)
    for i in range(3):
        z, f = regal(h.an(-2.2 + 2.2 * i, 5.25), 0, 0, 2.05, 2.35, .4, 4, 'a87a4a', .95)
        for q in z:
            for k in range(6): laib(-2.2 + 2.2 * i - .84 + .335 * k + Z.uniform(-.02, .02), 5.18, q, Z.uniform(.26, .32), Z.uniform(.15, .30), Z.uniform(.10, .16), Z.choice(['b87a3e', '9a5f2e', 'c58d50']), 90 + Z.uniform(-14, 14))
    h.an(); h.quader(0, 3.4, 0, 5.6, .75, .95, 'b98a58'); h.quader(0, 3.0, .12, 5.4, .02, .72, 'dcc7a4'); h.quader(0, 3.4, .95, 5.7, .85, .04, 'efe8da')
    for i in range(5):
        x = -2.3 + 1.05 * i; h.quader(x, 3.35, .99, .92, .55, .015, 'd8d9da'); modell('wicker_basket_01' if i % 2 else 'wicker_basket_02', x, 3.4, 1.0, 0, 1.25)
        for k in range(5): modell('croissant', x + Z.uniform(-.13, .13), 3.35 + Z.uniform(-.08, .08), 1.06 + .035 * (k // 2), Z.uniform(0, 180), 1.1)
    h.quader(0, 3.06, 1.30, 5.4, .30, .012, 'cfe0e4'); h.fertig()
    for x in (-2, -.7, .7, 2): pendel(x, 3.3, 2.2, 3.2, stoff('3a3733', .4, .6))
    modell('CashRegister_01', 2.55, 3.4, .99, 180, .75); modell('round_wooden_table_02', -2.4, 1.3); modell('dining_chair_02', -3.0, 1.2, 0, 90); modell('dining_chair_02', -1.8, 1.4, 0, -90); modell('potted_plant_02', 3.0, .9); modell('standing_chalkboard_01', 2.3, 1.6, 0, 0); [text(2.3, 1.18, z, w, g, 'f2efe6', 'Lobster-Regular', 0, .66) for z, w, g in ((1.16, 'Heute frisch', .09), (.93, 'Zwetschgen-', .08), (.79, 'datschi', .10), (.55, 'Stück 2,80 €', .07))]


def laden2():  # Buchhandlung
    huelle(LADEN, PARKETT(), stoff('d9cdb8'), stoff('d9cdb8'), stoff('efeae0')); raster(4, 3, 3.2); h = Haufen(.75)
    for x, y, d in [(-3.27, .9, 90), (-3.27, 2.25, 90), (-3.27, 3.6, 90), (3.27, .9, -90), (3.27, 2.25, -90), (3.27, 3.6, -90), (-2.2, 5.28, 0), (-.85, 5.28, 0), (.5, 5.28, 0), (1.85, 5.28, 0)]:
        z, f = regal(h.an(x, y, d), 0, 0, 1.3, 2.55, .32, 7, '8a6442')
        for q in z: buecher(h, -.61, .61, -.02, q, f)
    for x, y in ((-1.2, 1.7), (1.1, 2.2), (-.6, 3.6)):
        h.an(x, y); h.quader(0, 0, .68, 1.35, .85, .05, 'b78d5e'); h.quader(0, 0, 0, 1.1, .6, .68, '8a6442')
        for i in range(5):
            for j in range(3): buchstapel(h, -.52 + .26 * i, -.27 + .27 * j, .73, Z.randint(1, 7))
    h.fertig(); modell('modern_arm_chair_01', 2.0, 3.7, 0, -35); modell('hanging_industrial_lamp', -.1, 2.6, 1.95); modell('side_table_01', 2.6, 4.5); modell('desk_lamp_arm_01', 2.6, 4.5, .55, 0, .7)


def laden3():  # Café
    huelle(LADEN, DIELE(), stoff('5b6b60'), stoff('e5ddcc'), stoff('eeeae0')); raster(3, 2, 3.2); h = Haufen(.5)
    h.quader(.6, 4.55, 0, 4.6, .6, 1.06, '7d5a3c'); h.quader(.6, 4.5, 1.06, 4.8, .75, .05, '2e2a27')
    for i in range(3): h.quader(.6, 5.36, 1.45 + .42 * i, 3.8, .26, .035, '9a7046')
    flaschen(h, -1.2, .4, 5.34, 1.485); kartons(h, .6, 2.4, 5.34, 1.485, .32, ['e8dcc4', '4a3a2c', '9a3f34', 'd9b27a'])
    for i in range(14): h.rund(-1.15 + .26 * i, 5.32, 1.905, [(.035, 0), (.045, .085), (.041, .085), (.03, .012)], 'f2efe8')
    h.fertig(); modell('CoffeeCart_01', -2.55, 4.3, 0, 20, .8); modell('CashRegister_01', 2.4, 4.5, 1.11, 180, .7)
    for x in (-.6, .6, 1.8): pendel(x, 4.3, 2.05, 3.2, stoff('b5793a', .35, .9), .16); modell('bar_chair_round_01', x, 3.75)
    for i, (x, y) in enumerate(((-2.3, 1.2), (-.2, 1.5), (2.1, 1.1), (-1.6, 2.9), (1.0, 2.7))):
        modell('round_wooden_table_02', x, y)
        for a in ((20, 200) if i % 2 else (100, 280, 190)): w = math.radians(a); modell('dining_chair_02' if i % 2 else 'GreenChair_01', x + .68 * math.sin(w), y - .68 * math.cos(w), 0, a + 180)
        pendel(x, y, 1.95, 3.2, stoff('2b2d2e', .4), .2)
    for i, x in enumerate((-2.9, -2.1)): modell(('hanging_picture_frame_01', 'hanging_picture_frame_03')[i], x, 5.44, 1.5, 0, 1.1)
    modell('potted_plant_01', 3.05, 3.4); modell('potted_plant_02', -3.0, 2.2)


def laden4():  # Blumen
    huelle(LADEN, fliesen('9d968a', '8a8479', .6, .6, '6a655c', .5, 0, 0), stoff('7f9179'), stoff('e7e6dc'), stoff('eef0ea')); raster(4, 2, 3.2, farbe='fff4e2'); h = Haufen(.8)
    pfl = ['potted_plant_01', 'potted_plant_02', 'potted_plant_04']
    for s, d in ((-1, 90), (1, -90)):
        for k in range(3): h.an(s * (3.2 - .36 * k), 2.6, d).quader(0, 0, 0, 4.2, .36, 1.05 - .33 * k, 'a88259')
        for k in range(3):
            for i in range(7): modell(Z.choice(['potted_plant_02', 'potted_plant_04', 'potted_plant_04']), s * (3.2 - .36 * k), .8 + .6 * i + Z.uniform(-.08, .08), 1.05 - .33 * k, Z.uniform(0, 360), Z.uniform(.55, .8) if Z.random() < .5 else 1.25)
    h.an(); h.quader(0, 5.2, 1.0, 5., .35, .04, 'a88259'); h.quader(0, 5.2, 1.7, 5., .3, .04, 'a88259'); h.quader(.3, 3.9, 0, 2.2, .7, .95, 'c7b18c')
    for i in range(12): h.rund(-1.2 + .42 * (i % 6) - .1, 2.1 + .42 * (i // 6), 0, [(.11, 0), (.15, .32), (.14, .32)], Z.choice(['5f6a70', '9ba6aa', '4d5b52']))
    h.fertig()
    for i in range(12):
        for k in range(9):
            a, r = Z.uniform(0, 6.3), Z.uniform(0, .13); x, y = -1.3 + .42 * (i % 6) + r * math.cos(a), 2.1 + .42 * (i // 6) + r * math.sin(a); g = Z.uniform(.45, .62); kasten(x, y, .28, .006, .006, g - .28, stoff('4f7a3a')); bluete(x, y, g, .042, ['d8434e', 'f0c23c', 'e88ab0', 'f4f1ea', 'e2703a', '8c5bb0'][i % 6])
    for i, n in enumerate(['ceramic_vase_01', 'ceramic_vase_02', 'brass_vase_01', 'ceramic_vase_04', 'antique_ceramic_vase_01', 'ceramic_vase_03', 'brass_vase_02', 'ceramic_vase_01']): modell(n, -2.2 + .62 * i, 5.18, 1.04)
    for i in range(7): modell('potted_plant_04', -2.1 + .7 * i, 5.18, 1.74, 50 * i, 1.4)
    modell('pachira_aquatica_01', -2.0, 4.4, 0, 0, .9, 0); modell('watering_can_metal_01', .9, 3.9, .95)


def laden5():  # Optik
    huelle(LADEN, fliesen('d9d8d4', 'd1d0cb', .8, .8, 'b9b8b3', .25, 0, 0), stoff('e9ecee'), stoff('f3f3f1'), stoff('f7f7f5')); raster(5, 3, 3.2, farbe='fff8ee', watt=13); h = Haufen(.4); hell = stoff('f3efe4', .5, 0, .22)
    for x, y, d in [(-3.3, 1.5, 90), (-3.3, 3.6, 90), (3.3, 1.5, -90), (3.3, 3.6, -90), (0, 5.3, 0)]:
        w = math.radians(d); kasten(x + .08 * math.sin(w) * (1 if d else 0), y + (.08 if not d else 0), .75, 1.9, .03, 1.7, hell, d, 0)
        for k in range(6):
            h.an(x, y, d).quader(0, -.06, .85 + .27 * k, 1.8, .14, .012, 'dfe5e8')
            for i in range(9): h.quader(-.76 + .19 * i - .034, -.10, .885 + .27 * k, .058, .008, .040, Z.choice(['1c1c1f', '4a3022', '7d1f2a', '2a3a55', '8a6a3a'])); h.quader(-.76 + .19 * i + .034, -.10, .885 + .27 * k, .058, .008, .040, '2a2a2e')
        h.an(x, y, d).quader(0, 0, 0, 1.9, .3, .72, 'f2f1ee')
    h.fertig(); modell('metal_office_desk', .4, 3.2, 0, 180, .75); modell('modern_arm_chair_01', .4, 2.3, 0, 180, .9); modell('dining_chair_02', .4, 4.2); modell('ornate_mirror_01', .9, 3.2, .60, 0, .6); modell('potted_plant_01', -2.7, 5.0); anschlag(2.4, 5.44, 1.0, 1.0, 1.4, [('Sehtest', .17), ('A', .15), ('E F P', .09), ('T O Z L', .06), ('P E D F D', .04)], 'fbfaf6', '23252a')


def laden6():  # Apotheke
    huelle(LADEN, fliesen('cfd2cd', 'c5c9c3', .6, .6, 'a9ada6', .3, 0, 0), stoff('eef0ec'), stoff('eef0ec'), stoff('f6f6f3')); raster(4, 3, 3.2, farbe='fffaf0', watt=15); h = Haufen(.5); f = ['f5f5f2', 'eef3f6', 'dbe9f0', 'f3e3d6', 'd9e8d4', 'f7f2da', 'c94a45', '3b74a8', '4f9a68']
    for x, y, d in [(-3.28, 1.2, 90), (-3.28, 2.7, 90), (3.28, 1.2, -90), (3.28, 2.7, -90)]:
        z, q = regal(h.an(x, y, d), 0, 0, 1.45, 2.3, .3, 7, 'f4f4f1')
        for a in z: kartons(h, -.69, .69, -.05, a, q, f)
    for i in range(3):
        z, q = regal(h.an(-1.95 + 1.95 * i, 5.3), 0, 0, 1.9, 2.5, .3, 6, 'c9a878', 1.2)
        for a in z: kartons(h, -.92, .92, -.05, a, q, f)
        for a in range(8):
            for b in range(5): h.quader(-.83 + .237 * a, -.17, .06 + .225 * b, .225, .02, .21, 'd8ba8b'); h.quader(-.83 + .237 * a, -.185, .15 + .225 * b, .05, .012, .02, '8a8d90')
        h.quader(0, 0, 0, 1.9, .3, 1.2, 'c9a878')
    for x in (-1.6, .2, 2.0): h.an(x, 3.8).quader(0, 0, 0, 1.4, .55, 1.0, 'f7f7f5'); h.quader(0, -.02, 1.0, 1.5, .65, .04, 'cda878'); h.quader(.35, 0, 1.04, .34, .03, .28, '26282b'); kartons(h, -.6, 0, -.1, 1.04, .22, f)
    h.fertig(); modell('potted_plant_02', -2.6, 4.6); modell('modern_arm_chair_01', 2.5, 3.0, 0, -60, .85)


def laden7():  # Schuhe
    huelle(LADEN, DIELE(), stoff('b9b2a6'), stoff(WEISS), stoff('f2f1ed')); raster(5, 3, 3.2); h = Haufen(.6)
    for x, y, d in [(-3.28, 1.2, 90), (-3.28, 3.2, 90), (3.28, 1.2, -90), (3.28, 3.2, -90), (-1.6, 5.3, 0), (.4, 5.3, 0), (2.4, 5.3, 0)]:
        z, q = regal(h.an(x, y, d), 0, 0, 1.9, 2.25, .32, 6, 'd9c6a5'); w = math.radians(d)
        for a in z:
            for i in range(6): e = -.78 + .312 * i; schuh(Z.choice(SCHUHMODELLE), x + e * math.cos(w) + .04 * math.sin(w), y + e * math.sin(w) - .04 * math.cos(w), a, d + Z.choice([20, -20, 160]), .92)
    h.an(); h.quader(-1.2, 2.2, 0, 1.6, .55, .40, '6d5a4a'); h.quader(-1.2, 2.2, .40, 1.6, .55, .08, 'a34b3a'); h.quader(1.2, 2.6, .5, 1.2, .7, .04, 'c9ab7c'); h.quader(1.2, 2.6, 0, .9, .5, .5, 'e9e4da')
    for i in range(3): kasten(-2.9 + 0 * i, 4.7, .28 * i, .34, .22, .13, stoff(['b34b3a', '2f4d6a', 'e8e2d4'][i]))
    h.fertig(); schuh('toigo_stiletto_booties', .95, 2.55, .54, 30); schuh('culturalibre_male_boots', 1.45, 2.6, .54, -20); modell('ornate_mirror_01', .9, 5.15, 0, 0, .1); modell('Ottoman_01', .3, 1.2, 0, -15)


def laden8():  # Uhren & Schmuck
    huelle(LADEN, fliesen('4b423c', '40382f', .6, .6, '2a2521', .2, 45, 0), stoff('2c3140'), stoff('363b4b'), stoff('e9e4d8')); raster(5, 3, 3.2, watt=34); h = Haufen(.35)
    for x, y, d in [(-3.2, 1.4, 90), (-3.2, 3.4, 90), (3.2, 1.4, -90), (3.2, 3.4, -90)]:
        h.an(x, y, d).quader(0, 0, 0, 1.7, .5, .92, '5a4030'); h.quader(0, 0, .92, 1.7, .5, .02, 'e7ddc6')
        for i in range(10): h.quader(-.72 + .16 * i, -.02, .94, .09, .12, Z.uniform(.03, .16), Z.choice(['e9e2d2', '1f2536', '7a2430'])); h.rund(-.72 + .16 * i, -.05, 1.0 + .06, [(.012, 0), (.022, .012), (.012, .024)], Z.choice(['d8ac4a', 'c9ced3']), 10)
        kasten(x, y, 1.35, .02, .02, .02, stoff('c9ced3'))
    h.an(0, 3.9).quader(0, 0, 0, 3.0, .6, 1.0, '5a4030'); h.quader(0, 0, 1.0, 3.1, .7, .03, 'cfdfe3'); h.fertig()
    for i in range(11): modell('wall_clock', -2.6 + .52 * i, 5.44, 1.55 + .5 * (i % 2), 0, 1.15)
    for x in (-3.0, 2.95): modell('vintage_grandfather_clock_01', x, 5.0, 0, 0)
    for i, x in enumerate((-1.1, -.4, .5, 1.1)): modell(('mantel_clock_01', 'alarm_clock_01')[i % 2], x, 3.85, 1.03, 0, 1.1)
    modell('Chandelier_01', 0, 2.2, 2.35, 0, 1.0); modell('ArmChair_01', -1.0, 2.6, 0, 170); modell('ArmChair_01', .9, 2.6, 0, 190); kasten(0, 5.42, .9, 6., .02, .06, stoff('b8923e', .3, .9))


def laden9():  # Friseur
    huelle(LADEN, fliesen('b7b4ae', '3b3c3f', .4, .4, '8d8b86', .25, 45, 0), stoff('d7c7b8'), stoff(WEISS), stoff('f4f3f0')); raster(4, 3, 3.2, farbe='fff6ea'); h = Haufen(.4); spiegel = stoff('eef2f4', .04, 1.)
    for i, y in enumerate((1.0, 2.4, 3.8)):
        for s in (-1, 1):
            kasten(s * 3.42, y, .95, .85, .03, 1.35, stoff('2b2b2d', .4), -s * 90); kasten(s * 3.40, y, 1.0, .75, .03, 1.25, spiegel, -s * 90, 0); h.an(s * 3.28, y, -s * 90).quader(0, 0, .78, 1.0, .32, .05, 'a77f56')
            for k in range(6): h.rund(-.4 + .1 * k, 0, .83, [(.024, 0), (.024, .13), (.01, .15), (.01, .18)], Z.choice(['f2f2f0', '2d2f33', 'c06a4a', '7ea3a8']), 10)
            modell('BarberShopChair_01', s * 2.35, y, 0, s * 90, .92)
    h.an(0, 4.6).quader(0, 0, 0, 2.2, .5, 1.05, 'a77f56'); h.quader(0, -.02, 1.05, 2.3, .6, .04, 'f1efea')
    for i in range(3):
        h.an(0, 5.35).quader(0, 0, 1.45 + .42 * i, 2.6, .22, .03, 'a77f56')
        for k in range(19): h.rund(-1.2 + .133 * k, 0, 1.48 + .42 * i, [(.03, 0), (.03, .17), (.012, .19), (.012, .23)], Z.choice(['f2f2f0', '2d2f33', 'c06a4a', '7ea3a8', 'd9c49a']), 10)
    h.fertig(); modell('potted_plant_01', 2.6, 5.0); anschlag(-2.4, 5.44, 1.0, 1.0, 1.4, [('Waschen', .08), ('Schneiden', .08), ('Föhnen', .08), ('ab 34 €', .13)], '2b2b2e'); modell('CashRegister_01', .7, 4.6, 1.09, 180, .7)


def laden10():  # Wohnen
    huelle(LADEN, DIELE(), stoff('4f6470'), stoff('ebe6dc'), stoff('f3f1ec')); raster(3, 3, 3.2); h = Haufen(.8); h.quader(-1.4, 2.5, .0, 3.4, 2.3, .012, 'c9bba2'); h.quader(2.1, 2.2, 0, 2.0, 1.7, .012, '9b4a3c')
    for i in range(3): h.quader(2.2, 5.3, 1.2 + .5 * i, 2.2, .28, .04, 'b08a5c')
    h.fertig(); modell('sofa_03', -1.5, 3.5); modell('modern_coffee_table_01', -1.5, 2.3); modell('throw_pillows_01', -1.5, 3.45, .45, 0, .9); modell('mid_century_lounge_chair', -3.0, 2.0, 0, 60, .85); modell('modern_arm_chair_01', 2.1, 2.7, 0, -15); modell('side_table_tall_01', 2.95, 2.6); modell('desk_lamp_arm_01', 2.95, 2.6, .76, 0, .8)
    for i in range(12): modell(Z.choice(['ceramic_vase_01', 'ceramic_vase_02', 'ceramic_vase_03', 'ceramic_vase_04', 'brass_vase_01', 'brass_vase_03', 'antique_ceramic_vase_01']), 1.3 + .58 * (i % 4), 5.27, 1.24 + .5 * (i // 4))
    for x, y in ((-1.5, 2.4), (2.0, 2.0), (.4, 3.9)): modell('modern_ceiling_lamp_01', x, y, 2.25)
    modell('modern_wooden_cabinet', 2.2, 5.1); modell('hanging_picture_frame_02', -2.4, 5.45, 1.5, 0, 1.3); modell('hanging_picture_frame_01', -.9, 5.45, 1.35, 0, 1.2); modell('potted_plant_01', .4, 4.8); modell('dining_table', .4, 1.0, 0, 90, .6)


def laden11():  # Spielwaren
    huelle(LADEN, fliesen('d8c08a', 'cbb27a', .5, .5, 'a8925e', .35, 0, 0), stoff('7fb0c8'), stoff('f0ead8'), stoff('f5f3ec')); raster(4, 3, 3.2); h = Haufen(.5); f = ['e04a3f', 'f2c230', '3c8fd0', '56b05a', 'e883ac', 'f28a30', '7a58b0', 'f4f2ea']
    for x, y, d in [(-3.28, 1.1, 90), (-3.28, 2.7, 90), (3.28, 1.1, -90), (3.28, 2.7, -90), (-2.3, 5.3, 0), (-.7, 5.3, 0), (.9, 5.3, 0), (2.5, 5.3, 0)]:
        z, q = regal(h.an(x, y, d), 0, 0, 1.55, 2.2, .34, 5, 'e9d9b4')
        for a in z: kartons(h, -.74, .74, -.05, a, q, f)
    for x, y in ((-1.1, 2.2), (1.2, 2.6)):
        h.an(x, y).quader(0, 0, 0, 1.3, .8, .55, 'e9d9b4')
        for i in range(22): b = Z.uniform(.05, .09); h.quader(Z.uniform(-.5, .5), Z.uniform(-.3, .3), .55 + b * Z.choice([0, 0, 0, 1]), b, b, b, Z.choice(f), Z.uniform(0, 1.5))
    h.fertig(); modell('rubber_duck_toy', -1.3, 1.95, .62, 30, 1.1); modell('chess_set', 1.2, 2.4, .56, 10, .8); modell('football', .9, 1.5, 0, 0, 1., 0); modell('garden_gnome', -2.2, 3.8, 0, 20, 1.2); modell('Ukulele_01', 1.7, 2.75, .56, 0, 1.)
    for i in range(7): bpy.ops.mesh.primitive_uv_sphere_add(radius=Z.uniform(.12, .2), location=(-2.6 + .85 * i, 3.9 + Z.uniform(-.3, .3), Z.choice([.15, 2.6, 2.7]))); o = bpy.context.object; o.data.materials.append(stoff(Z.choice(f), .3)); [setattr(q, 'use_smooth', True) for q in o.data.polygons]


def laden12():  # Weinhandlung
    huelle(LADEN, fliesen('8d7a66', '7b6955', .4, .2, '55483a', .6), fliesen('9a5b43', '86492f', .24, .07, 'b3a792', .85), stoff('d9cdb6'), stoff('5b4632')); raster(4, 3, 3.2, watt=36); h = Haufen(.35)
    for x, y, d in [(-3.28, 1.2, 90), (-3.28, 2.9, 90), (3.28, 1.2, -90), (3.28, 2.9, -90), (-1.7, 5.3, 0), (0, 5.3, 0), (1.7, 5.3, 0)]:
        z, q = regal(h.an(x, y, d), 0, 0, 1.6, 2.5, .32, 6, '7a5535')
        for a in z: flaschen(h, -.76, .76, -.05, a)
    h.an(); h.quader(1.2, 4.1, 0, 2.0, .55, 1.0, '7a5535'); h.quader(1.2, 4.1, 1.0, 2.1, .65, .05, '3a2a1d'); flaschen(h, .4, 1.2, 4.1, 1.05); h.fertig()
    for x, y in ((-1.6, 1.6), (-.7, 1.8), (-2.2, 4.2), (1.7, 2.1)): modell('wine_barrel_01', x, y, 0, Z.uniform(0, 90))
    modell('wooden_crate_01', -1.2, 2.6, 0, 15); modell('wooden_crate_02', .5, 2.7, 0, -10); modell('wine_bottles_01', -1.15, 1.7, .87); modell('CheeseBox_01', 1.7, 2.0, .87); modell('wooden_crate_01', -1.15, 2.6, .35, 5)
    for x in (-1.2, .3, 1.7): modell('hanging_industrial_lamp', x, 2.3, 2.0, 0, .9)


def laden13():  # Reisebüro
    huelle(LADEN, fliesen('9fa5a8', '959b9e', .5, .5, '888d90', .7, 0, 0), stoff('e9edf0'), stoff('f1f2f2'), stoff('f6f6f5')); raster(4, 3, 3.2, farbe='fffaf2'); h = Haufen(.6)
    for i, (x, a) in enumerate(((-2.4, 0), (-.8, 1), (.8, 2), (2.4, 0))): plakat(x, 5.44, 1.05, 1.25, 1.65, a)
    for s in (-1, 1): plakat(s * 3.45, 3.9, 1.0, 1.3, 1.6, 1 if s < 0 else 0, -s * 90); plakat(s * 3.45, .9, 1.0, 1.0, 1.4, 2, -s * 90)
    for s in (-1, 1):
        for k in range(5):
            h.an(s * 3.36, 2.3, -s * 90).quader(0, .02, .5 + .32 * k, 1.2, .1, .02, 'd0d4d6')
            for i in range(5): h.quader(-.46 + .23 * i, 0, .52 + .32 * k, .19, .03, .27, Z.choice(['3b86b8', 'e8a83a', 'd9534a', '58a87a', 'f1efe8']))
    h.fertig()
    for x, y in ((-1.7, 2.9), (1.5, 3.2)): modell('metal_office_desk', x, y, 0, 180, .8); modell('classic_laptop', x + .3, y + .05, .63, 180, .8); modell('modern_arm_chair_01', x - .3, y - .9, 0, 170, .85); modell('dining_chair_02', x, y + .85); buchstapel_h = Haufen(); buchstapel(buchstapel_h, x - .5, y, .63, 4); buchstapel_h.fertig()
    modell('potted_plant_01', .1, 4.8); modell('vintage_suitcase', 2.7, 1.3, 0, -20, .7)


def laden14():  # Antiquitäten
    huelle(LADEN, PARKETT(), stoff('6e2f2f'), stoff('6e2f2f'), stoff('e6dfd0')); raster(3, 2, 3.2, watt=34)
    modell('GothicCabinet_01', -2.4, 4.8); modell('vintage_cabinet_01', 2.3, 5.0); modell('GothicCommode_01', .2, 5.1); modell('marble_bust_01', -.1, 5.05, 1.21, 15); modell('brass_candleholders', .1, 4.0, .74, 0, .8); modell('vintage_grandfather_clock_01', -3.0, 3.2, 0, 90); modell('ArmChair_01', -1.5, 2.7, 0, 25); modell('ArmChair_01', 1.6, 2.6, 0, -30)
    modell('ClassicConsole_01', .1, 3.9, 0, 0, .8); modell('chinese_commode', 2.9, 2.0, 0, -90, .8, 0); modell('Chandelier_01', -1.1, 2.6, 2.3); modell('Chandelier_03', 1.4, 2.4, 2.1); modell('side_table_01', 0, 2.0); modell('horse_statue_01', 0, 2.0, .55, 0, 1.4); modell('antique_ceramic_vase_01', 2.0, 5.0, 2.24); modell('Ottoman_01', -2.6, 1.6, 0, 40)
    for i, (n, x, z) in enumerate((('fancy_picture_frame_01', -.9, 1.9), ('fancy_picture_frame_02', 1.0, 1.7), ('ornate_mirror_01', .1, 1.85))): modell(n, x, 5.43, z, 0, 1.1)
    for s in (-1, 1): plakat(s * 3.45, 4.2, 1.4, .8, .6, 1, -s * 90, 'a8842f'); plakat(s * 3.45, 1.4, 1.5, .8, .6, 2, -s * 90, 'a8842f')


def laden15():  # Gasthaus
    huelle(LADEN, DIELE(), stoff('e3d6b8'), stoff('e3d6b8'), stoff('6a4d33')); raster(3, 2, 3.2, watt=24); h = Haufen(.6)
    for i in range(25): h.an(0, 5.44).quader(-3.4 + .283 * i, 0, 0, .27, .03, 1.25, '7a5333')
    for s in (-1, 1):
        for i in range(19): h.an(s * 3.44, 2.75, -s * 90).quader(-2.6 + .283 * i, 0, 0, .27, .03, 1.25, '7a5333')
    for i in range(6): h.an().quader(0, .45 + .95 * i, 3.02, 7., .16, .18, '573d28')
    h.quader(1.7, 4.8, 0, 2.8, .55, 1.08, '6a4529'); h.quader(1.7, 4.75, 1.08, 3., .7, .05, '3c2819'); flaschen(h, .6, 2.9, 5.3, 1.72); h.quader(1.75, 5.3, 1.68, 2.5, .24, .035, '6a4529')
    for x, y in ((-2.1, 1.3), (.3, 1.7), (2.4, 1.6), (-1.7, 3.4), (.4, 3.5)):
        h.an(x, y).quader(0, 0, .72, .95, .95, .045, '8a5f3a'); h.quader(0, 0, 0, .09, .09, .72, '6a4529'); h.quader(0, 0, .765, .98, .60, .006, 'f1ede2')
        for a in (-1, 1): h.rund(a * .2, 0, .77, [(.035, 0), (.04, .12), (.037, .12)], 'dfe6e6'); h.quader(a * .3, 0, .772, .12, .2, .01, '8c2f39')
        for a in (90, 270): w = math.radians(a); modell('dining_chair_02', x + .72 * math.sin(w), y - .72 * math.cos(w), 0, a + 180)
        pendel(x, y, 1.75, 3.05, stoff('b98a3f', .4, .8), .2)
    h.fertig(); modell('fancy_picture_frame_01', -2.3, 5.4, 1.6, 0, 1.2); modell('hanging_picture_frame_02', -.9, 5.4, 1.6, 0, 1.1); modell('wall_clock', .1, 5.4, 1.9)


# ------------------------------------------------------------------ Die Auslagen
def podest(x, y, b, hoch, farbe='efece5', t=.36): kasten(x, y, 0, b, t, hoch, stoff(farbe, .45))


def ware0():
    puppe('frau1', 'kleid', 'beine_ballerina', {3: '9c2f38', 4: 'efe6d8', 6: '2a2326'}, -1.05, .45, dreh=14); puppe('mann1', 'jacke', 'jeans_turnschuh', {3: '3c4a3e', 4: 'e8e3d8', 5: '2f3e57', 6: 'e6e3da'}, .05, .6, dreh=-10); puppe('frau2', 'blazer', 'rock_ballerina', {3: 'c9ab7f', 4: 'f3efe6', 5: '1f2028', 6: '1c1a1c'}, 1.08, .45, dreh=-16)
    podest(-.5, .75, .34, .4); podest(.62, .8, .34, .62)


def ware1():
    h = Haufen(.6)
    for i, (y, z) in enumerate(((.3, .22), (.55, .55), (.8, .9))): h.quader(0, y, 0, 3.1, .26, z, 'b58a5a')
    h.fertig()
    for i, (x, y, z) in enumerate(((-1.2, .3, .22), (0, .3, .22), (1.2, .3, .22), (-.65, .55, .55), (.65, .55, .55))):
        modell('wicker_basket_01', x, y, z, 0, 1.3)
        for k in range(8): modell(('croissant', 'hamburger_buns')[i % 2], x + Z.uniform(-.17, .17), y + Z.uniform(-.07, .07), z + .05 + .035 * (k // 3), Z.uniform(0, 180), 1. if i % 2 else 1.2)
    for x, n in ((-1.3, 'carrot_cake'), (1.3, 'strawberry_chocolate_cake')): rolle(x, .55, .55, .05, .14, stoff('f3f1ec', .2)); rolle(x, .55, .69, .19, .015, stoff('f3f1ec', .2)); modell(n, x, .55, .705, 0, 1.35)
    for k in range(9): laib(-1.32 + .33 * k, .8, .9, Z.uniform(.27, .33), Z.uniform(.18, .28), Z.uniform(.12, .17), Z.choice(['b87a3e', '9a5f2e', 'c58d50']), Z.uniform(-20, 20))
    for x in (-.4, .4): modell('wicker_basket_02', x, .3, .22, 0, .01)


def ware2():
    h = Haufen(.6); h.quader(0, .65, 0, 3.0, .3, .5, 'c9a97a'); h.quader(-.8, .85, 0, 1.1, .2, .95, 'c9a97a'); h.quader(.9, .85, 0, .9, .2, .85, 'c9a97a')
    for i in range(9): z = buchstapel(h, -1.3 + .32 * i, .35, 0, Z.randint(1, 8)); h.quader(-1.3 + .32 * i, .36, z, .16, .03, .23, Z.choice(BUNT)) if i % 2 else None
    for i in range(11): h.quader(-1.38 + .276 * i, .62, .5, .17, .03, Z.uniform(.22, .28), Z.choice(BUNT), Z.uniform(-.1, .1)); h.quader(-1.38 + .276 * i, .603, .62, .11, .003, .05, 'f4efe2')
    for i in range(4): h.quader(-1.2 + .26 * i, .85, .95, .17, .03, .25, Z.choice(BUNT)); h.quader(.55 + .22 * i, .85, .85, .16, .03, .24, Z.choice(BUNT))
    h.fertig(); modell('potted_plant_04', 1.45, .6, .5, 0, 1.2); plakat(.05, .9, 1.05, .45, .65, 2)


def ware3():
    for x in (-.95, .95):
        modell('round_wooden_table_02', x, .7, 0, 0, .95); modell('GreenChair_01', x - .62, .7, 0, 70, .95); modell('GreenChair_01', x + .62, .7, 0, -70, .95); h = Haufen(.3)
        for a in (-.16, .16): h.rund(x + a, .6, .72, [(.06, 0), (.065, .008), (.03, .01), (.042, .07), (.038, .07)], 'f4f2ec')
        h.fertig()
    modell('potted_plant_01', 0, .85, 0, 0, .95); modell('strawberry_chocolate_cake', -.95, .8, .72, 0, .8); modell('ceramic_vase_03', .95, .8, .71, 0, .7)


def ware4():
    h = Haufen(.7); h.quader(0, .8, 0, 3., .35, .55, 'a88259'); h.quader(0, .5, 0, 3., .3, .26, 'a88259'); h.fertig()
    for i in range(6): modell(['potted_plant_02', 'potted_plant_01', 'potted_plant_02'][i % 3], -1.3 + .52 * i, .8, .55, 70 * i, .62 if i % 3 == 1 else .75)
    for i in range(8): modell('potted_plant_04', -1.4 + .4 * i, .5, .26, 40 * i, 1.35)
    for i in range(5): modell('planter_box_01' if i % 2 else 'planter_box_02', -1.25 + .63 * i, .25, 0, 0, .55)
    for i in range(5):
        for k in range(13): bluete(-1.25 + .63 * i + Z.uniform(-.23, .23), .25 + Z.uniform(-.08, .08), .24 + Z.uniform(0, .10), .038, ['d8434e', 'f0c23c', 'e88ab0', 'f4f1ea', '8c5bb0'][i])


def ware5():
    for i, (x, z) in enumerate(((-1.35, .45), (-.8, .8), (-.25, .5), (.3, .95), (.85, .6), (1.38, .85))):
        podest(x, .6, .42, z, 'f5f4f0'); modell('round_spectacles', x, .55, z + .08, 20 - 8 * i, 1.75); kasten(x, .62, z, .10, .10, .08, stoff(['2f6f8a', 'b8553f', 'd9b04a'][i % 3], .4))
    anschlag(-.55, .95, 1.15, .75, .95, [('Neue', .13), ('Sonnenbrillen', .10), ('sind da', .13)], 'd98a3a'); anschlag(1.0, .95, 1.25, .7, .85, [('Sehtest', .15), ('kostenlos', .15)], '2f5f7a')


def ware6():
    h = Haufen(.45); f = ['f5f5f2', 'dbe9f0', '3b74a8', '4f9a68', 'f3e3d6', 'c94a45']
    for j, x in enumerate((-1.0, .15, 1.15)):
        c = Z.choice(f[1:4])
        for r in range(5 - j % 2):
            for i in range(5 - j % 2 - r): h.quader(x + (i - (4 - j % 2 - r) / 2) * .17, .6, .3 + .15 * r, .16, .1, .145, c); h.quader(x + (i - (4 - j % 2 - r) / 2) * .17, .548, .34 + .15 * r, .11, .003, .05, 'f6f4ee')
        h.quader(x, .62, 0, 1.0, .35, .3, 'f3f3f0')
    h.fertig(); modell('medical_box', -.42, .4, .0, 0, .7); modell('potted_plant_04', .65, .45, 0, 0, 1.5); plakat(.6, .95, 1.1, .85, 1.0, 1); anschlag(-.55, .95, 1.15, .7, .95, [('Heuschnupfen?', .09), ('Wir beraten', .10), ('Sie gern', .10)], '3f8a63')


def ware7():
    for i, (x, y, z) in enumerate(((-1.4, .5, .30), (-.95, .75, .62), (-.45, .5, .20), (.0, .75, .85), (.48, .5, .35), (.95, .75, .70), (1.4, .5, .25))): podest(x, y, .42, z, ['f1eee8', 'd8c6a6'][i % 2]); schuh(SCHUHMODELLE[i % len(SCHUHMODELLE)], x, y - .02, z, [25, -25, 155][i % 3], 1.15)
    for i, x in enumerate((-1.2, -.7, -.22, .25, .72, 1.2)): schuh(SCHUHMODELLE[(i + 5) % len(SCHUHMODELLE)], x, .24, 0, [160, 20, -30][i % 3], 1.05)
    anschlag(0, .95, 1.50, 2.2, .42, [('Sommerschlussverkauf', .42)], 'a63a34')


def ware8():
    kasten(0, .75, 0, 3.1, .35, .55, stoff('262c3d', .8)); kasten(0, .42, 0, 3.1, .35, .28, stoff('2f3750', .8))
    for i, n in enumerate(('mantel_clock_01', 'alarm_clock_01', 'mantel_clock_01', 'alarm_clock_01', 'mantel_clock_01')): modell(n, -1.25 + .62 * i, .75, .55, 0, 1.2)
    h = Haufen(.3)
    for i in range(9):
        x = -1.36 + .34 * i; h.rund(x, .42, .28, [(.085, 0), (.092, .05), (.080, .11), (.040, .15), (.034, .21), (.0, .212)], ['e9e3d6', '7a2430'][i % 2], 20); h.rund(x, .42, .395, [(.080, 0), (.070, .018), (.058, .026)], Z.choice(['d8ac4a', 'cfd4d8']), 20)
    for i in range(12): h.quader(-1.4 + .255 * i, .27, .28, .12, .09, .03, 'efe9dc'); h.rund(-1.4 + .255 * i, .27, .31, [(.013, 0), (.018, .008), (.010, .022)], Z.choice(['d8ac4a', 'cfd4d8']), 12)
    h.fertig(); modell('wall_clock', -.9, .95, 1.2, 0, 1.3); modell('wall_clock', .1, .95, 1.35, 0, 1.5); modell('wall_clock', 1.05, .95, 1.15, 0, 1.2)


def ware9():
    anschlag(-.95, .9, .80, .8, 1.1, [('Neue', .12), ('Farben', .12), ('neuer Schnitt', .09), ('ohne Termin', .07)], '26282c'); plakat(.95, .9, .80, .8, 1.1, 3); podest(0, .6, .9, .5, 'a77f56'); h = Haufen(.35)
    for i in range(7): h.rund(-.36 + .12 * i, .6, .5, [(.035, 0), (.035, .19), (.012, .21), (.012, .26)], Z.choice(['f2f2f0', '2d2f33', 'c06a4a', '7ea3a8']), 14)
    h.fertig(); modell('potted_plant_02', -.05, .8, .5, 0, .7); modell('potted_plant_04', -1.35, .4, 0, 0, 1.6); modell('potted_plant_04', 1.35, .4, 0, 90, 1.6)


def ware10():
    modell('mid_century_lounge_chair', -.85, .75, 0, 20, .95); modell('side_table_tall_01', .05, .65); modell('ceramic_vase_01', .05, .65, .76, 0, .9); modell('modern_arm_chair_01', .95, .75, 0, -22); modell('throw_pillows_01', .95, .62, .45, 0, .55); modell('potted_plant_02', -1.45, .5, 0, 0, .8); pendel(.35, .7, 1.75, 2.3, stoff('d8a23c', .4), .2); kasten(0, .6, -.012, 3.1, .9, .014, stoff('b9ac95', .95))


def ware11():
    h = Haufen(.45); f = ['e04a3f', 'f2c230', '3c8fd0', '56b05a', 'e883ac', 'f28a30', '7a58b0']; h.quader(0, .8, 0, 3.1, .3, .5, 'e9d9b4'); kartons(h, -1.5, -.3, .8, .5, .5, f); kartons(h, .5, 1.5, .8, .5, .45, f)
    for i in range(7):  # Holzeisenbahn
        x = -1.3 + .30 * i; h.quader(x, .3, .05, .24, .12, .11 if i else .2, f[i % 7]); [h.rund(x + a, .23, .0, [(.04, .02), (.04, .06)], '3a2c20', 12) for a in (-.07, .07)]
    for i in range(12): b = .09; h.quader(.95 + b * 1.05 * (i % 4) + .05 * (i // 4), .35, b * (i // 4), b, b, b, f[i % 7])
    h.fertig(); modell('rubber_duck_toy', .05, .78, .5, 0, 1.0); modell('garden_gnome', .62, .5, 0, 0, .8); modell('football', -.35, .5, 0, 0, 1., 0); modell('carved_wooden_elephant', .32, .72, .5, 0, 2.2)
    for i, x in enumerate((-1.3, -.95, .95, 1.3)):  # Luftballons
        z = 1.78 + .12 * (i % 2); bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, radius=.14, location=(x, .6, z)); o = bpy.context.object; o.scale.z = 1.15; o.data.materials.append(stoff(f[i % 7], .22)); bpy.ops.object.shade_smooth(); kasten(x, .6, .9, .003, .003, z - 1.05, stoff('d8d8d8'), 0, 0)


def ware12():
    modell('wine_barrel_01', -1.0, .75); modell('wine_barrel_01', 1.05, .75, 0, 60); modell('wooden_crate_02', 0, .7, 0, 0, .9); modell('wooden_crate_01', 0, .7, .41, 0, .95); modell('wine_bottles_01', 0, .62, .75, 0, 1.1); h = Haufen(.3); flaschen(h, -1.3, -.7, .75, .87); flaschen(h, .8, 1.35, .75, .87)
    for i in range(12): h.rund(-1.35 + .245 * i, .28, 0, FLASCHE, [Z.choice(['1f3324', '2a2118', '3b1a1e', '55602f'])] * 3 + ['7a1f28'] * 2, 16); h.rund(-1.35 + .245 * i, .28, .06, [(.0375, 0), (.0375, .085)], 'f1ecdc', 16)
    h.fertig(); modell('CheeseBox_01', .45, .45, .0, 10, 1.3)


def ware13():
    plakat(-1.05, .9, .8, .9, 1.2, 0); plakat(0, .9, .8, .9, 1.2, 1); plakat(1.05, .9, .8, .9, 1.2, 2); modell('vintage_suitcase', -.75, .55, 0, 0, .8); modell('vintage_suitcase', .85, .5, 0, 180, .6); h = Haufen()
    for i in range(6): h.quader(.1 + .02 * i, .35, 0, .19, .02, .27, Z.choice(['3b86b8', 'e8a83a', 'd9534a', '58a87a'])) if i < 1 else h.quader(-.1 + .22 * (i - 1), .32, 0, .19, .03, .27, Z.choice(['3b86b8', 'e8a83a', 'd9534a', '58a87a']))
    h.fertig()


def ware14():
    modell('GothicCommode_01', -.85, .7, 0, 0, .8); modell('marble_bust_01', -.85, .65, .97, 12); modell('brass_vase_01', -1.2, .6, .97, 0, .7); modell('ArmChair_01', .35, .65, 0, 18, .95); modell('ClassicConsole_01', 1.2, .8, 0, 0, .55); modell('mantel_clock_01', 1.2, .7, .52, 0, 1.); modell('antique_ceramic_vase_01', 1.35, .35); modell('horse_statue_01', .9, .4, 0, 0, 1.3)
    modell('ornate_mirror_01', .4, .95, 1.2, 0, 1.1); modell('fancy_picture_frame_02', 1.2, .95, 1.15); modell('brass_vase_02', -.35, .35)


def ware15():
    modell('standing_chalkboard_01', -1.1, .7, 0, 0, .9); [text(-1.1, .33, z, w, g, 'f2efe6', 'Lobster-Regular', 0, .62) for z, w, g in ((1.06, 'Mittagstisch', .08), (.86, 'Schupfnudeln', .07), (.70, 'mit Kraut  9,80 €', .055), (.50, 'Käsespätzle', .07), (.34, '10,50 €', .055))]; modell('wine_barrel_01', .1, .75); modell('potted_plant_04', .1, .7, .87, 0, 1.6); h = Haufen(.4); h.quader(1.05, .75, .72, .95, .5, .045, '8a5f3a'); h.quader(1.05, .75, 0, .09, .09, .72, '6a4529'); h.quader(1.05, .75, .765, .98, .40, .006, 'f1ede2')
    for a in (-.22, .22): h.rund(1.05 + a, .62, .77, [(.03, 0), (.006, .01), (.006, .09), (.038, .14), (.034, .21), (.031, .21)], 'dfe6e6', 16); h.rund(1.05 + a, .62, .772, [(.11, 0), (.12, .012), (.1, .013)], 'f4f2ec', 20)
    flaschen(h, .98, 1.12, .8, .77); h.fertig(); modell('wooden_crate_01', -.35, .35, 0, 0, .7); modell('potted_plant_02', 1.45, .35, 0, 0, .55)


# ------------------------------------------------------------------ Wohnungen und Büros
def wohnung0():
    huelle(WOHNUNG, DIELE(), stoff('e9e3d6'), stoff('e9e3d6'), stoff('f4f3ef')); modell('Sofa_01', -.3, 3.9, 0, 0, 1.1); modell('modern_coffee_table_01', -.3, 2.9, 0, 0, .9); modell('hanging_picture_frame_02', -.9, 4.45, 1.45, 0, 1.2); modell('hanging_picture_frame_01', .3, 4.45, 1.35); modell('modern_ceiling_lamp_01', 0, 2.2, 1.65); modell('potted_plant_01', 1.6, 3.9); modell('modern_wooden_cabinet', -1.8, 2.2, 0, 90, .7)
def wohnung1():
    huelle(WOHNUNG, PARKETT(), stoff('c9b89a'), stoff('dccfb8'), stoff('f3f0e8')); h = Haufen(.75)
    for i in range(3):
        z, f = regal(h.an(-1.35 + 1.35 * i, 4.3), 0, 0, 1.3, 2.3, .3, 6, '6e4c30')
        for q in z: buecher(h, -.6, .6, -.02, q, f)
    h.fertig(); modell('Chandelier_01', 0, 2.1, 1.75, 0, .85); modell('ArmChair_01', .9, 3.0, 0, -25); modell('side_table_01', .2, 3.2); modell('desk_lamp_arm_01', .2, 3.2, .55, 0, .6)
def wohnung2():
    huelle(WOHNUNG, fliesen('cfc8ba', 'c4bcad', .3, .3, 'a39c8e', .3, 0, 0), fliesen('f0eee8', 'e9e6de', .15, .15, 'd0ccc2', .2, 0, 0), stoff('f0eadc'), stoff('f6f5f1')); h = Haufen(.4); h.quader(0, 4.2, 0, 3.6, .6, .88, 'dfe4e2'); h.quader(0, 4.18, .88, 3.7, .64, .04, '6d5a48')
    for i in range(6): h.quader(-1.5 + .6 * i, 4.32, 1.45, .58, .34, .75, 'dfe4e2') if i != 3 else h.quader(-1.5 + .6 * i, 4.3, 1.6, .58, .4, .5, 'a9adaf')
    h.fertig(); modell('dining_table', 0, 2.1, 0, 0, .6); modell('dining_chair_02', -.7, 2.1, 0, 90); modell('dining_chair_02', .7, 2.1, 0, -90); modell('hanging_industrial_lamp', 0, 2.1, 1.55, 0, .77); modell('tea_set_01', -.9, 4.15, .92, 0, .6)
def wohnung3():
    huelle(WOHNUNG, DIELE(), stoff('9fb0b4'), stoff('e6e6e0'), stoff('f4f4f1')); h = Haufen(.7); h.quader(-1.75, 2.9, 0, .6, 2.2, 2.2, 'f1efe9'); h.quader(.5, 3.4, .1, 1.7, 2., .3, '8a6a4a'); h.quader(.5, 3.4, .4, 1.65, 1.95, .2, 'eceae4'); h.quader(.5, 3.1, .58, 1.75, 1.3, .08, '6d8296'); h.quader(.5, 4.4, 0, 1.8, .06, 1.1, '8a6a4a')
    for x in (.05, .95): h.quader(x, 4.1, .6, .62, .4, .13, 'f6f4ef')
    h.fertig(); pendel(.2, 2.1, 1.9, 2.6, stoff('ede6d6', .7), .24); modell('hanging_picture_frame_03', .5, 4.45, 1.5, 0, 1.3)
def wohnung4():
    huelle(WOHNUNG, fliesen('8d9296', '858a8e', .5, .5, '7c8185', .8, 0, 0), stoff('e7e9e9'), stoff('eceded'), fliesen('f2f2f0', 'eeeeec', .6, .6, 'b9bab8', .6, 0, 0)); h = Haufen(.6)
    for i in range(2):
        z, f = regal(h.an(-1.0 + 2.0 * i, 4.3), 0, 0, 1.8, 2.1, .35, 5, 'd9dcdc')
        for q in z: buecher(h, -.86, .86, -.04, q, f, .8)
    h.fertig()
    for x in (-1.1, .1, 1.3):
        for y in (.9, 2.4): kasten(x, y, 2.585, .56, 1.16, .02, stoff('fbfdff', .5, 0, 2.6), rund=0)
    for x in (-1., 1.): modell('metal_office_desk', x, 2.6, 0, 180, .75); modell('classic_laptop', x, 2.6, .59, 180, .85); modell('modern_arm_chair_01', x, 3.4, 0, 0, .8)
    modell('potted_plant_01', 1.8, 1.2, 0, 0, .95)
def wohnung5():
    huelle(WOHNUNG, PARKETT(), stoff('b9543f'), stoff('ead9c0'), stoff('f3efe5')); modell('dining_table', 0, 2.6, 0, 0, .85); modell('Chandelier_03', 0, 2.5, 1.55, 0, 1.)
    for x in (-.6, .6): modell('dining_chair_02', x, 1.95, 0, 180); modell('dining_chair_02', x, 3.3)
    modell('vintage_cabinet_01', .3, 4.1, 0, 0, .95); modell('fancy_picture_frame_02', -1.5, 4.42, 1.4); modell('brass_candleholders', 0, 2.6, .74, 0, .7)
def wohnung6():
    huelle(WOHNUNG, PARKETT(), stoff('5f7a66'), stoff('5f7a66'), stoff('f1eee6')); modell('GothicCabinet_01', -.9, 4.0, 0, 0, .95); modell('vintage_grandfather_clock_01', .9, 4.1, 0, 0, .95); modell('mid_century_lounge_chair', 1.1, 2.8, 0, -30, .85); modell('ornate_mirror_01', .25, 4.44, 1.2, 0, 1.2); pendel(0, 2.0, 1.85, 2.6, stoff('c9a24a', .35, .8), .26); modell('potted_plant_02', -1.6, 2.6); plakat(-2.06, 2.9, 1.2, .8, .6, 1, 90, 'a8842f')
def wohnung7():
    huelle(WOHNUNG, DIELE(), stoff('e8c76a'), stoff('f1ead9'), stoff('f7f6f2')); h = Haufen(.5); z, f = regal(h.an(-.9, 4.3), 0, 0, 1.9, 1.7, .34, 4, 'f3f1ea')
    for q in z: kartons(h, -.9, .9, -.05, q, f, ['e04a3f', 'f2c230', '3c8fd0', '56b05a', 'e883ac'])
    h.an(1.2, 3.6).quader(0, 0, .25, .95, 1.7, .25, 'c94f63'); h.quader(0, 0, 0, 1., 1.8, .25, 'f3f1ea'); h.fertig(); bpy.ops.mesh.primitive_uv_sphere_add(radius=.24, location=(0, 2.1, 1.95)); o = bpy.context.object; o.data.materials.append(stoff('fbf6ea', .6, 0, .5)); [setattr(q, 'use_smooth', True) for q in o.data.polygons]; kasten(0, 2.1, 2.1, .008, .008, .5, stoff('333333')); plakat(1.1, 4.44, 1.3, .7, .7, 3)


if __name__ == '__main__':
    os.makedirs(ZIEL, exist_ok=True)
    for i in range(16):
        for art in ('laden', 'ware'):
            if NUR and f'{art}{i}' not in NUR: continue
            leeren(); Z.seed(100 * i + (art == 'ware')); globals()[f'{art}{i}']()
            aufnehmen(f'laden{i}', LADEN, (1024, 512)) if art == 'laden' else freistellen(f'ware{i}')
            print('FERTIG', art, i, flush=True)
    for i in range(8):
        if NUR and f'wohnung{i}' not in NUR: continue
        leeren(); Z.seed(1000 + i); globals()[f'wohnung{i}'](); aufnehmen(f'wohnung{i}', WOHNUNG, (512, 512), 22, 34); print('FERTIG wohnung', i, flush=True)
