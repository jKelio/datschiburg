"""Fotomaterialien und Himmel für die Shader, alles CC0 von Poly Haven und ambientCG.

python material.py [Ordner mit den Fotos] [--nur-raeume]   im Ordner werkzeuge, danach --import. Nötig sind numpy und pillow. Lädt fehlende Fotos nach daten/material
(rund 600 MB, liegt nicht im Repo) und dauert danach etwa eine Minute.

Heraus kommen assets/material/farbe.webp und relief.jpg mit je SPALTEN × ZEILEN Feldern, die Godot als Texture2DArray einliest, und himmel.hdr.
  farbe.rgb   Foto geteilt durch seine mittlere Farbe, mal STUFE: Die Farbe kommt vom Haus, das Foto bringt nur die Struktur
  farbe.a     Rauheit
  relief.rg   Normale (OpenGL), relief.b  Verschattung in Fugen und Mulden
Die Reihenfolge von SCHICHTEN steht noch einmal in shaders/material.gdshaderinc, dort mit der Größe einer Kachel in Metern.

Liegen in daten/material/raeume Bilder aus laeden.py, macht es daraus, was hinter den Fenstern zu sehen ist (fassade.gdshader):
  laeden.webp 16 Läden, wohnungen.webp 8 Zimmer, auslagen.webp 16 Auslagen mit Deckung, die Farbe schon damit malgenommen,
  schilder.png 16 Schriftzüge. Alle vier haben dieselbe Reihenfolge der Läden wie LAEDEN.
"""
import io, json, os, sys, urllib.request, zipfile
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HIER = os.path.dirname(os.path.abspath(__file__))
QUELLEN = os.path.join(HIER, '..', 'daten', 'material')
ZIEL = os.path.join(HIER, '..', 'assets', 'material')
FELD, SPALTEN, ZEILEN, STUFE = 1024, 4, 6, 0.25
# Schriftzug, Schrift von Google Fonts (OFL) in daten/material/schriften, Strichstärke bei veränderlichen Schriften
LAEDEN = [('MODE', 'JosefinSans', 600), ('Bäckerei', 'Lobster-Regular', 0), ('Buchhandlung', 'PlayfairDisplay', 700), ('Café', 'Pacifico-Regular', 0),
          ('Blumen', 'GreatVibes-Regular', 0), ('OPTIK', 'Montserrat', 600), ('Apotheke', 'Lora', 600), ('Schuhe', 'AbrilFatface-Regular', 0),
          ('UHREN · SCHMUCK', 'Cinzel', 600), ('FRISEUR', 'Oswald', 500), ('wohnen', 'Comfortaa', 600), ('Spielwaren', 'Comfortaa', 700),
          ('WEINHANDLUNG', 'Cinzel', 700), ('Reisebüro', 'Montserrat', 700), ('Antiquitäten', 'PlayfairDisplay', 500), ('Gasthaus', 'AbrilFatface-Regular', 0)]
HIMMEL = 'kloofendal_48d_partly_cloudy_puresky'
LAUB = ['linde', 'ahorn', 'platane', 'hainbuche', 'hecke', 'rasen']  # Schichten wie in TreeMesh.LAYERS
# Name, Quelle, Sättigung, Anteil der großen Flecken, der entfernt wird (sonst sieht man die Wiederholung), Stärke des Reliefs
SCHICHTEN = [
    ('putz', 'plastered_wall', 0.3, 0.8, 1.0), ('pflaster', 'cobblestone_03', 0.5, 0.6, 1.0),
    ('platten', 'rock_tile_floor', 0.5, 0.5, 1.0), ('gehweg', 'concrete_pavement', 0.4, 0.6, 1.0),
    ('asphalt', 'Asphalt015', 0.3, 0.9, 1.0), ('risse', 'Asphalt027C', 0.3, 0.3, 1.0),
    ('biber', 'RoofingTiles004', 0.3, 0.6, 1.0), ('falz', 'RoofingTiles012B', 0.35, 0.5, 1.0),
    ('schotter', 'gravel_stones', 0.6, 0.7, 1.0), ('kies', 'gravel_floor_02', 0.6, 0.8, 1.0),
    ('gras', 'Grass004', 0.8, 0.8, 1.0), ('stein', 'beige_wall_002', 0.5, 0.6, 1.0),
    ('beton', 'concrete_wall_008', 0.5, 0.4, 1.0), ('backstein', 'medieval_red_brick', 0.6, 0.6, 1.0),
    ('quader', 'medieval_blocks_03', 0.5, 0.5, 1.0), ('kopfstein', 'cobblestone_floor_08', 0.5, 0.5, 1.0),
    ('rinde', 'Bark001', 0.7, 0.6, 1.0), ('holz', 'weathered_planks', 0.6, 0.5, 1.0),
    ('jersey', 'Fabric030', 0.0, 0.8, 1.0), ('denim', 'Fabric069', 0.3, 0.7, 1.0),
    ('strick', 'Fabric085', 0.0, 0.8, 1.0), ('gewebe', 'Fabric036', 0.0, 0.8, 1.0),
    ('platane', 'Bark009', 0.8, 0.4, 1.0), ('leder', 'brown_leather', 0.2, 0.7, 1.0),
]


def netz(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'asset-download/1.0'}), timeout=150).read()


def holen(name):
    """Fotos eines Materials laden: Farbe, Relief (OpenGL), Rauheit, Verschattung oder Höhe"""
    ordner = os.path.join(QUELLEN, name)
    if os.path.isdir(ordner) and os.listdir(ordner):
        return
    os.makedirs(ordner, exist_ok=True)
    if name[0].isupper():  # ambientCG schreibt groß, Poly Haven klein
        paket = zipfile.ZipFile(io.BytesIO(netz(f'https://ambientcg.com/get?file={name}_2K-JPG.zip')))
        for eintrag in paket.infolist():
            if eintrag.filename.endswith('.jpg'):
                open(os.path.join(ordner, os.path.basename(eintrag.filename)), 'wb').write(paket.read(eintrag))
    else:
        dateien = json.loads(netz(f'https://api.polyhaven.com/files/{name}'))
        for art, kurz in (('Diffuse', 'farbe'), ('nor_gl', 'relief'), ('arm', 'arm')):
            open(os.path.join(ordner, kurz + '.jpg'), 'wb').write(netz(dateien[art]['2k']['jpg']['url']))


def bild(name, *arten, modus='RGB'):
    """Das erste vorhandene Foto auf ein Feld verkleinert, Werte 0 bis 1. Flache Bilder werden zweimal übereinandergelegt."""
    for art in arten:
        for datei in (art + '.jpg', f'{name}_2K-JPG_{art}.jpg'):
            pfad = os.path.join(QUELLEN, name, datei)
            if os.path.exists(pfad):
                foto = Image.open(pfad).convert(modus)
                mal = 2 if foto.height * 2 < foto.width else 1
                klein = np.asarray(foto.resize((FELD, FELD // mal), Image.BOX), dtype=np.float32) / 255
                return np.concatenate([klein] * mal)
    return None


def unscharf(a, weite):
    """Gaußfilter, der über die Ränder hinweg weitergeht, damit die Kachel nahtlos bleibt"""
    f = np.fft.fftfreq(FELD)
    filt = np.exp(-2 * (np.pi * weite) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a, axes=(0, 1)) * (filt if a.ndim == 2 else filt[..., None]), axes=(0, 1))).astype(np.float32)


def schicht(eintrag):
    _, name, satt, glatt, tief = eintrag
    holen(name)
    c = bild(name, 'farbe', 'Color')
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    c = c / c.mean(axis=(0, 1))
    grau = c @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    c = grau[..., None] + (c - grau[..., None]) * satt
    c = c / np.maximum(unscharf(grau, FELD / 10), 0.05)[..., None] ** glatt
    c = c / c.mean(axis=(0, 1)) * STUFE
    c = np.clip(np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055), 0, 1)
    arm = bild(name, 'arm')
    rau = arm[..., 1] if arm is not None else bild(name, 'Roughness', modus='L')
    ao = arm[..., 0] if arm is not None else bild(name, 'AmbientOcclusion', modus='L')
    if ao is None:  # aus der Höhe: was tiefer liegt als seine Umgebung, ist verschattet
        h = bild(name, 'Displacement', modus='L')
        ao = np.clip(1 - 3.0 * np.maximum(unscharf(h, 9) - h, 0), 0.25, 1)
    r = bild(name, 'relief', 'NormalGL')[..., :2] * 2 - 1
    r = np.clip((r - r.mean(axis=(0, 1))) * tief, -1, 1) * 0.5 + 0.5
    farbe = np.dstack([c, np.clip(rau, 0.02, 1)])
    return tuple((np.clip(b, 0, 1) * 255 + 0.5).astype(np.uint8) for b in (farbe, np.dstack([r, ao])))


def himmel():
    """Obere Hälfte des Himmelsfotos als Radiance-Datei: Unter dem Horizont ist nichts zu sehen, das spart die Hälfte."""
    pfad = os.path.join(QUELLEN, HIMMEL + '.hdr')
    if not os.path.exists(pfad):
        open(pfad, 'wb').write(netz(json.loads(netz(f'https://api.polyhaven.com/files/{HIMMEL}'))['hdri']['4k']['hdr']['url']))
    roh = open(pfad, 'rb').read()
    ende = roh.index(b'\n\n') + 2
    zeile = roh.index(b'\n', ende) + 1
    _, hoch, _, breit = roh[ende:zeile].split()
    hoch, breit = int(hoch), int(breit)
    lage = zeile
    for _ in range(hoch // 2):  # jede Bildzeile: vier Kopfbytes, dann vier Farbkanäle lauflängenkodiert
        assert roh[lage] == 2 and roh[lage + 1] == 2
        lage += 4
        for _ in range(4):
            x = 0
            while x < breit:
                n = roh[lage]
                if n > 128:
                    x, lage = x + n - 128, lage + 2
                else:
                    x, lage = x + n, lage + 1 + n
    with open(os.path.join(ZIEL, 'himmel.hdr'), 'wb') as f:
        f.write(roh[:ende] + f'-Y {hoch // 2} +X {breit}\n'.encode() + roh[zeile:lage])


def laub():
    """Bilder aus baeume.py untereinander legen. Unter den durchsichtigen Stellen geht die Farbe der Blätter weiter, sonst bekämen sie aus der Ferne dunkle Ränder."""
    ordner = os.path.join(QUELLEN, 'zweige')
    if not os.path.isdir(ordner):
        return
    def fuellen(a, deckt):
        summe, gewicht = a * deckt[..., None], deckt
        aus, rest = summe.copy(), 1 - deckt
        for weite in (2, 6, 20, 80):
            g = unscharf(gewicht, weite)
            w = np.clip(g * 8, 0, 1) * rest
            aus += unscharf(summe, weite) / np.maximum(g, 1e-4)[..., None] * w[..., None]
            rest = rest - w
        return aus + a[deckt > 0.9].mean(axis=0) * rest[..., None]
    farben, reliefs = [], []
    for name in LAUB:
        f = np.asarray(Image.open(os.path.join(ordner, name + '_farbe.png')).convert('RGBA'), np.float32) / 255
        n = np.asarray(Image.open(os.path.join(ordner, name + '_normale.png')).convert('RGB'), np.float32) / 255
        fest = (f[..., 3] > 0.75).astype(np.float32)
        farben.append(np.dstack([fuellen(f[..., :3], fest), f[..., 3]]))
        reliefs.append(np.dstack([fuellen(n, fest)[..., :2], np.ones_like(fest)]))
    for datei, felder, modus, mehr in (('laub.webp', farben, 'RGBA', dict(quality=90, alpha_quality=95, exact=True)), ('laub_relief.webp', reliefs, 'RGB', dict(quality=86))):
        Image.fromarray((np.clip(np.concatenate(felder), 0, 1) * 255 + 0.5).astype(np.uint8), modus).save(os.path.join(ZIEL, datei), method=5, **mehr)


def raeume():
    """Bilder aus laeden.py zu Texturarrays zusammenlegen, dazu die Schriftzüge der Läden"""
    ordner = os.path.join(QUELLEN, 'raeume')
    if not os.path.isdir(ordner):
        return
    def bogen(name, zahl, spalten, modus='RGB'):
        felder = [np.asarray(Image.open(os.path.join(ordner, f'{name}{i}.png')).convert(modus)) for i in range(zahl)]
        return np.concatenate([np.concatenate(felder[i:i + spalten], axis=1) for i in range(0, zahl, spalten)])
    Image.fromarray(bogen('laden', 16, 2)).save(os.path.join(ZIEL, 'laeden.webp'), quality=86, method=5)
    Image.fromarray(bogen('wohnung', 8, 4)).save(os.path.join(ZIEL, 'wohnungen.webp'), quality=86, method=5)
    w = bogen('ware', 16, 4, 'RGBA').astype(np.float32) / 255
    linear = np.where(w[..., :3] <= 0.04045, w[..., :3] / 12.92, ((w[..., :3] + 0.055) / 1.055) ** 2.4) * w[..., 3:]
    w[..., :3] = np.where(linear <= 0.0031308, linear * 12.92, 1.055 * np.maximum(linear, 1e-7) ** (1 / 2.4) - 0.055)
    Image.fromarray((np.clip(w, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGBA').save(os.path.join(ZIEL, 'auslagen.webp'), quality=88, method=5, alpha_quality=90, exact=True)
    B, H, MAL = 1024, 128, 4  # etwas weichgezeichnet, die scharfe Kante zieht der Shader bei 0,5
    schild = Image.new('L', (2 * B, 8 * H))
    for i, (text, schrift, dick) in enumerate(LAEDEN):
        gross = 200
        while True:
            f = ImageFont.truetype(os.path.join(QUELLEN, 'schriften', schrift + '.ttf'), gross * MAL // 2)
            if dick:
                f.set_variation_by_axes([dick])
            l, o, r, u = f.getbbox(text, anchor='ls')
            if r - l < (B - 40) * MAL and u - o < (H - 26) * MAL:
                break
            gross -= 2
        feld = Image.new('L', (B * MAL, H * MAL))
        ImageDraw.Draw(feld).text(((B * MAL - r - l) / 2, (H * MAL - o - u) / 2), text, fill=255, font=f, anchor='ls')
        schild.paste(feld.filter(ImageFilter.GaussianBlur(1.6 * MAL)).resize((B, H), Image.BOX), (i % 2 * B, i // 2 * H))
    schild.save(os.path.join(ZIEL, 'schilder.png'), optimize=True)


def main():
    global QUELLEN
    if len(sys.argv) > 1 and sys.argv[1][0] != '-':
        QUELLEN = sys.argv[1]
    os.makedirs(QUELLEN, exist_ok=True)
    os.makedirs(ZIEL, exist_ok=True)
    assert len(SCHICHTEN) == SPALTEN * ZEILEN
    if '--nur-raeume' in sys.argv:
        return raeume()
    if '--nur-laub' in sys.argv:
        return laub()
    with ThreadPoolExecutor(6) as werker:
        felder = list(werker.map(schicht, SCHICHTEN))
    bogen = [np.concatenate([np.concatenate([felder[z * SPALTEN + s][i] for s in range(SPALTEN)], axis=1) for z in range(ZEILEN)]) for i in (0, 1)]
    Image.fromarray(bogen[0], 'RGBA').save(os.path.join(ZIEL, 'farbe.webp'), quality=88, method=4, alpha_quality=70, exact=True)
    Image.fromarray(bogen[1], 'RGB').save(os.path.join(ZIEL, 'relief.jpg'), quality=82, subsampling=0)
    himmel()
    laub()
    raeume()
    for datei in sorted(os.listdir(ZIEL)):
        print(datei, os.path.getsize(os.path.join(ZIEL, datei)) // 1024, 'KB')


main()
