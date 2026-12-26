"""Amtliche Kacheln lesen, nur mit numpy: Luftbild (DOP20), Oberflächenmodell (DOM20) und 3D-Gebäude (LoD2).
Die beiden ersten sind GeoTIFF mit LZW in Blöcken zu 256 Bildpunkten, 20 cm je Bildpunkt, UTM32. Entpackt liegen sie als .npy
daneben, beim ersten Mal dauert das mit vier Prozessen etwa zwei Minuten."""
import re
import struct
from multiprocessing import Pool
from pathlib import Path

import numpy as np

G = .2  # Meter je Bildpunkt
KACHEL = 5000  # Bildpunkte je Seite
WEST, NORD = 639000, 5360000  # linke obere Ecke der sechs Kacheln, von hier zählen Spalten und Zeilen
PROZESSE = 4
# UTM32 in Spielkoordinaten (Ost, Nord), wie Lod2Import.to_local
E0, N0 = 640566.823, 5359049.318
M = np.array([[.99798338, .02471939], [-.02478216, .99981858]])
MI = np.linalg.inv(M)


def spiel(e, n):
    e, n = np.asarray(e) - E0, np.asarray(n) - N0
    return M[0, 0] * e + M[0, 1] * n, M[1, 0] * e + M[1, 1] * n


def utm(ost, nord):
    return E0 + MI[0, 0] * ost + MI[0, 1] * nord, N0 + MI[1, 0] * ost + MI[1, 1] * nord


def gps(laenge, breite):
    """Länge und Breite in Grad (WGS84) in Spielkoordinaten, über UTM32 und damit deckungsgleich mit den amtlichen Daten.
    Die einfache Umrechnung in gebiet_bauen.gd liegt am Hauptbahnhof 1,5 m weiter westlich."""
    a, f = 6378137., 1 / 298.257222101
    n = f / (2 - f)
    r = .9996 * a / (1 + n) * (1 + n ** 2 / 4 + n ** 4 / 64)
    alpha = n / 2 - 2 * n ** 2 / 3 + 5 * n ** 3 / 16, 13 * n ** 2 / 48 - 3 * n ** 3 / 5, 61 * n ** 3 / 240
    s, l, c = np.sin(np.radians(breite)), np.radians(np.asarray(laenge) - 9), 2 * n ** .5 / (1 + n)
    t = np.sinh(np.arctanh(s) - c * np.arctanh(c * s))
    x, y = np.arctan2(t, np.cos(l)), np.arctanh(np.sin(l) / np.sqrt(1 + t * t))
    e = y + sum(q * np.cos(2 * k * x) * np.sinh(2 * k * y) for k, q in enumerate(alpha, 1))
    n = x + sum(q * np.sin(2 * k * x) * np.cosh(2 * k * y) for k, q in enumerate(alpha, 1))
    return spiel(500000 + r * e, r * n)


def spalte(e):
    return (np.asarray(e) - WEST) / G


def zeile(n):
    return (NORD - np.asarray(n)) / G


# ------------------------------------------------------------------------------------------------ Luftbild und Höhen

def _lzw(daten):
    grund = [bytes([i]) for i in range(256)] + [b'', b'']
    tabelle, aus, alt = grund[:], [], None
    puffer = voll = 0
    breite = 9
    for byte in daten:
        puffer = puffer << 8 | byte
        voll += 8
        if voll < breite:
            continue
        voll -= breite
        code = puffer >> voll
        puffer &= (1 << voll) - 1
        if code == 256:  # von vorn
            tabelle, breite, alt = grund[:], 9, None
            continue
        if code == 257:  # Ende
            break
        if alt is None:
            stueck = tabelle[code]
        else:
            stueck = tabelle[code] if code < len(tabelle) else alt + alt[:1]
            tabelle.append(alt + stueck[:1])
            if len(tabelle) >= 511:
                breite = 10 if len(tabelle) < 1023 else 11 if len(tabelle) < 2047 else 12
        aus.append(stueck)
        alt = stueck
    return b''.join(aus)


def _kopf(pfad):
    with open(pfad, 'rb') as f:
        f.seek(struct.unpack('<I', f.read(8)[4:])[0])
        roh = f.read(12 * struct.unpack('<H', f.read(2))[0])
        tag = {}
        for i in range(0, len(roh), 12):
            nummer, typ, anzahl, wert = struct.unpack('<HHII', roh[i:i + 12])
            tag[nummer] = anzahl, wert & 0xffff if typ == 3 and anzahl == 1 else wert

        def liste(nummer):
            anzahl, stelle = tag[nummer]
            f.seek(stelle)
            return struct.unpack(f'<{anzahl}I', f.read(4 * anzahl))

        return tag[256][1], tag[257][1], tag[277][1], tag[258] == (1, 32), liste(324), liste(325)


def _block(auftrag):
    pfad, stelle, laenge, form, typ = auftrag
    with open(pfad, 'rb') as f:
        f.seek(stelle)
        roh = _lzw(f.read(laenge))
    return np.frombuffer(roh[:int(np.prod(form)) * np.dtype(typ).itemsize], typ).reshape(form)


def entpacken(ordner):
    """Alle Kacheln unter dem Ordner, die noch nicht als .npy daliegen"""
    offen = [p for p in sorted(Path(ordner).rglob('32*_*.tif')) if not p.with_suffix('.npy').exists()]
    if not offen:
        return
    with Pool(PROZESSE) as pool:
        for pfad in offen:
            breite, hoehe, kanaele, kommazahl, stellen, laengen = _kopf(pfad)
            typ, form = '<f4' if kommazahl else 'u1', (256, 256) if kanaele == 1 else (256, 256, kanaele)
            bild = np.zeros((hoehe, breite) + form[2:], typ)
            auftraege = [(pfad, s, l, form, typ) for s, l in zip(stellen, laengen)]
            for i, block in enumerate(pool.imap(_block, auftraege, 8)):
                z, s = divmod(i, -(-breite // 256))
                teil = bild[z * 256:z * 256 + 256, s * 256:s * 256 + 256]
                teil[:] = block[:teil.shape[0], :teil.shape[1]]
            np.save(pfad.with_suffix('.npy'), bild)
            print('entpackt', pfad.name, flush=True)


class Mosaik:
    """Die Kacheln einer Art als ein Bild. art = 'dop' oder 'dom'"""
    def __init__(self, ordner, art):
        self.kacheln = {}
        for p in Path(ordner).rglob('32*_*.npy'):
            if p.stem.endswith('_DOM') == (art == 'dom'):
                e, n = p.stem[2:].split('_')[:2]
                self.kacheln[(int(e) - WEST // 1000) * KACHEL, (NORD // 1000 - 1 - int(n)) * KACHEL] = np.load(p, mmap_mode='r')
        if not self.kacheln:
            raise SystemExit(f'Keine Kacheln ({art}) unter {ordner}. Woher sie kommen, steht oben in dachdaten.py.')

    def hole(self, s0, z0, breite, hoehe):
        """Ausschnitt ab Spalte s0 und Zeile z0. Wo keine Kachel liegt, ist er schwarz, bei Höhen nan."""
        erste = next(iter(self.kacheln.values()))
        aus = np.zeros((hoehe, breite) + erste.shape[2:], erste.dtype)
        if erste.ndim == 2:
            aus[:] = np.nan
        for (s, z), kachel in self.kacheln.items():
            a, b, c, d = max(s0, s), min(s0 + breite, s + KACHEL), max(z0, z), min(z0 + hoehe, z + KACHEL)
            if a < b and c < d:
                aus[c - z0:d - z0, a - s0:b - s0] = kachel[c - z:d - z, a - s:b - s]
        return aus

    def probe(self, e, n):
        """Werte an beliebigen Stellen, zwischen den Bildpunkten gemittelt"""
        s, z = spalte(e) - .5, zeile(n) - .5
        s0, z0 = int(s.min()) - 1, int(z.min()) - 1
        a = self.hole(s0, z0, int(s.max()) - s0 + 3, int(z.max()) - z0 + 3).astype(np.float32)
        s, z = s - s0, z - z0
        i, j = s.astype(int), z.astype(int)
        f, g = s - i, z - j
        if a.ndim == 3:
            f, g = f[..., None], g[..., None]
        return (a[j, i] * (1 - f) + a[j, i + 1] * f) * (1 - g) + (a[j + 1, i] * (1 - f) + a[j + 1, i + 1] * f) * g


# ------------------------------------------------------------------------------------------------ Gebäude

def haeuser(ordner):
    """[{nr, gebaeude, dach, wand, plan}] aus den LoD2-Dateien. dach, wand und plan sind Listen von Flächen [Außenring, Löcher …]
    in UTM und Metern über Normalhöhennull. Die Nummer einer Dachfläche ist ihr Platz in der Liste, Lod2Import zählt genauso."""
    aus = []
    for pfad in sorted(Path(ordner).glob('*.gml')):
        for text in pfad.read_text('utf-8').split('<bldg:Building gml:id="')[1:]:
            haus = dict(nr=int(text[:text.index('"')].rsplit('_', 1)[1]), gebaeude='<bldg:function>31001' in text, dach=[], wand=[], plan=[])
            for teil in re.finditer(r'<bldg:(Roof|Wall|Ground)Surface .*?</bldg:\1Surface>', text, re.S):
                for vieleck in re.findall(r'<gml:Polygon.*?</gml:Polygon>', teil[0], re.S):
                    ringe = []
                    for zahlen in re.findall(r'<gml:posList[^>]*>([^<]+)<', vieleck):
                        ring = np.array(zahlen.split(), float).reshape(-1, 3)
                        ringe.append(ring[:-1] if len(ring) > 1 and np.linalg.norm(ring[0] - ring[-1]) < .002 else ring)
                    if ringe and len(ringe[0]) >= 3:
                        haus[{'Roof': 'dach', 'Wall': 'wand', 'Ground': 'plan'}[teil[1]]].append(ringe)
            aus.append(haus)
    return aus


def normale(ring):
    """Einheitsnormale nach oben und Fläche im Grundriss"""
    b = ring - ring[0]
    n = np.cross(b, np.roll(b, -1, 0)).sum(0)
    laenge = np.linalg.norm(n)
    if laenge < 1e-9:
        return np.array([0, 0, 1.]), 0.
    return n / laenge * (np.sign(n[2]) or 1), abs(n[2]) / 2
