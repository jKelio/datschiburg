"""Rechnet vor, was himmel.gdshader für Luft und Wolken braucht. Ohne Fotos, dauert eine halbe Minute.
cd werkzeuge && python luft.py ../assets/material    danach --import

luft_durch.hdr    Wie viel Sonnenlicht durch die Lufthülle kommt. Rechts die Richtung: u = 0,5 + 0,5 · Vorzeichen(m) · Wurzel(|m|), m = Sinus
                  der Höhe über dem Horizont. Nach unten die Höhe des Punktes: v = Wurzel(km / 100).
luft_mehrfach.hdr Licht, das schon mehrmals gestreut wurde, bezogen auf eine Sonne der Stärke 1 (nach Hillaire 2020). Dieselben Achsen.
wolken.png        Räumliches Rauschen, 128 Schichten zu 128 × 128, nahtlos in alle Richtungen: r Form der Wolken, g und b gröbere und
                  feinere Blasen für ihre Ränder, a wo überhaupt welche stehen.
Die Zahlen zur Luft stehen noch einmal in himmel.gdshader und daylight.gd und müssen dort gleich sein."""
import os
import sys
import numpy as np
from PIL import Image

ERDE, OBEN = 6360., 6460.                             # Halbmesser in km
RAYLEIGH = np.array([5.802e-3, 13.558e-3, 33.1e-3])   # Streuung je km am Boden
MIE, MIE_WEG = 3.996e-3 * 1.6, 4.44e-3 * 1.6          # Dunst: gestreut und insgesamt verloren, 1,6-mal so trüb wie ganz klare Luft
OZON = np.array([.650e-3, 1.881e-3, .085e-3])
BODEN = .25


def hdr(pfad, a):
    """Radiance-Datei ohne Lauflängen"""
    h, w, _ = a.shape
    a = np.maximum(a, 0)
    m = a.max(2)
    mant, e = np.frexp(m)
    mal = np.where(m > 1e-32, mant * 256 / np.maximum(m, 1e-38), 0)
    b = np.dstack([np.clip(a * mal[..., None], 0, 255), np.where(m > 1e-32, e + 128, 0)]).astype(np.uint8)
    with open(pfad, 'wb') as f:
        f.write(b'#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n' + f'-Y {h} +X {w}\n'.encode() + b.tobytes())


def medium(h):
    r, m, o = np.exp(-h / 8.), np.exp(-h / 1.2), np.maximum(1 - abs(h - 25) / 15, 0)
    streu_r, streu_m = r[..., None] * RAYLEIGH, m[..., None] * MIE
    return streu_r, streu_m, streu_r + m[..., None] * MIE_WEG + o[..., None] * OZON


def weg(r, mu):
    """Strecke bis zum Rand der Luft und ob vorher der Boden kommt"""
    d = r * r * (mu * mu - 1) + OBEN ** 2
    raus = -r * mu + np.sqrt(np.maximum(d, 0))
    b = r * r * (mu * mu - 1) + ERDE ** 2
    boden = (b > 0) & (mu < 0)
    return np.where(boden, -r * mu - np.sqrt(np.maximum(b, 0)), raus), boden


def achsen(w, h):
    u = (np.arange(w) + .5) / w * 2 - 1
    v = (np.arange(h) + .5) / h
    return np.meshgrid(np.sign(u) * u * u, v * v * 100)


def durchlass(w=256, h=64, n=400):
    mu, hoch = achsen(w, h)
    r = ERDE + hoch
    weit, boden = weg(r, mu)
    tau = np.zeros((h, w, 3))
    for i in range(n):
        t = weit * ((i + .5) / n) ** 2
        dt = weit * (((i + 1) / n) ** 2 - (i / n) ** 2)
        tau += medium(np.sqrt(r * r + t * t + 2 * r * t * mu) - ERDE)[2] * dt[..., None]
    return np.exp(-tau) * ~boden[..., None]


def lesen(a, mu, hoch):
    h, w, _ = a.shape
    x = np.clip((.5 + .5 * np.sign(mu) * np.sqrt(abs(mu))) * w - .5, 0, w - 1.001)
    y = np.clip(np.sqrt(np.clip(hoch, 0, 100) / 100) * h - .5, 0, h - 1.001)
    i, j = x.astype(int), y.astype(int)
    fx, fy = (x - i)[..., None], (y - j)[..., None]
    return (a[j, i] * (1 - fx) + a[j, i + 1] * fx) * (1 - fy) + (a[j + 1, i] * (1 - fx) + a[j + 1, i + 1] * fx) * fy


def mehrfach(durch, w=64, h=32, n=40, m=12):
    mu_s, hoch = achsen(w, h)
    r = (ERDE + np.maximum(hoch, .01))[..., None]
    ct = (np.arange(m) + .5) / m * 2 - 1
    ph = (np.arange(m) + .5) / m * 2 * np.pi
    ct, ph = [x.ravel() for x in np.meshgrid(ct, ph)]
    st = np.sqrt(1 - ct * ct)
    sonne = np.stack([np.sqrt(1 - mu_s ** 2), mu_s], -1)       # in der Ebene x, y
    cs = st * np.cos(ph) * sonne[..., :1] + ct * sonne[..., 1:]
    weit, boden = weg(r, ct)
    licht, weiter = np.zeros((h, w, m * m, 3)), np.zeros((h, w, m * m, 3))
    t_b = np.ones((h, w, m * m, 3))
    for i in range(n):
        t, dt = weit * ((i + .5) / n) ** 2, weit * (((i + 1) / n) ** 2 - (i / n) ** 2)
        x, y = st * np.cos(ph) * t, r + ct * t
        z = st * np.sin(ph) * t
        rr = np.sqrt(x * x + y * y + z * z)
        mu = (x * sonne[..., :1] + y * sonne[..., 1:]) / rr
        sr, sm, ext = medium(rr - ERDE)
        s = (sr + sm) / (4 * np.pi) * lesen(durch, mu, rr - ERDE)
        weg_t = np.exp(-ext * dt[..., None])
        licht += t_b * (s - s * weg_t) / ext
        weiter += t_b * ((sr + sm) - (sr + sm) * weg_t) / ext
        t_b = t_b * weg_t
    x, y, z = st * np.cos(ph) * weit, r + ct * weit, st * np.sin(ph) * weit
    mu = np.clip((x * sonne[..., :1] + y * sonne[..., 1:]) / ERDE, -1, 1)
    licht += t_b * (boden * np.maximum(mu, 0))[..., None] * lesen(durch, mu, np.zeros_like(mu)) * BODEN / np.pi
    return licht.mean(2) / (1 - weiter.mean(2))


def blasen(zellen, n, z):
    """Abstand zum nächsten Punkt (0 bis 1), in jeder Zelle des Würfels sitzt einer"""
    punkte = z.random((zellen,) * 3 + (3,)).astype(np.float32)
    x = (np.arange(n, dtype=np.float32) + .5) / n * zellen
    g = np.stack(np.meshgrid(x, x, x, indexing='ij'), -1)
    i = np.floor(g).astype(np.int32)
    f = g - i
    d = np.full((n,) * 3, 9., np.float32)
    for a in range(-1, 2):
        for b in range(-1, 2):
            for c in range(-1, 2):
                k = (i + (a, b, c)) % zellen
                e = punkte[k[..., 0], k[..., 1], k[..., 2]] + np.array((a, b, c), np.float32) - f
                np.minimum(d, (e * e).sum(-1), out=d)
    return 1 - np.minimum(np.sqrt(d), 1)


def perlin(zellen, n, z):
    w = z.normal(size=(zellen,) * 3 + (3,)).astype(np.float32)
    w /= np.linalg.norm(w, axis=-1, keepdims=True)
    x = (np.arange(n, dtype=np.float32) + .5) / n * zellen
    g = np.stack(np.meshgrid(x, x, x, indexing='ij'), -1)
    i = np.floor(g).astype(np.int32)
    f = g - i
    s = f * f * f * (f * (f * 6 - 15) + 10)
    aus = np.zeros((n,) * 3, np.float32)
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                k = (i + (a, b, c)) % zellen
                wert = (w[k[..., 0], k[..., 1], k[..., 2]] * (f - np.array((a, b, c), np.float32))).sum(-1)
                aus += wert * (s[..., 0] if a else 1 - s[..., 0]) * (s[..., 1] if b else 1 - s[..., 1]) * (s[..., 2] if c else 1 - s[..., 2])
    return aus


def strecken(a):
    u, o = np.percentile(a, (.5, 99.5))
    return np.clip((a - u) / (o - u), 0, 1)


def wolken(n=128):
    z = np.random.default_rng(4)
    p = strecken(sum(.5 ** k * perlin(4 * 2 ** k, n, z) for k in range(5)))
    b = {k: blasen(k, n, z) for k in (4, 8, 16, 32)}
    grob = .625 * b[4] + .25 * b[8] + .125 * b[16]
    form = strecken(np.clip((p - (1 - grob) * .62) / (1 - (1 - grob) * .62), 0, 1))          # Perlin, in Blasen gedrückt: rund wie Blumenkohl
    mittel = strecken(.625 * b[8] + .25 * b[16] + .125 * b[32])
    fein = strecken(.6 * b[16] + .4 * b[32])
    karte = strecken(sum(.55 ** k * perlin(3 * 2 ** k, n, z) for k in range(4)))
    a = (np.stack([form, mittel, fein, karte], -1) * 255 + .5).astype(np.uint8)               # Achsen: Schicht, Zeile, Spalte
    return a.reshape(8, 16, n, n, 4).transpose(0, 2, 1, 3, 4).reshape(8 * n, 16 * n, 4)


if __name__ == '__main__':
    ziel = sys.argv[1] if len(sys.argv) > 1 else '../assets/material'
    d = durchlass()
    m = mehrfach(d)
    hdr(os.path.join(ziel, 'luft_durch.hdr'), d)
    hdr(os.path.join(ziel, 'luft_mehrfach.hdr'), m)
    Image.fromarray(wolken(), 'RGBA').save(os.path.join(ziel, 'wolken.png'))
    for hoehe in (60, 47.9, 30, 15, 8, 3, 0, -3, -6, -9):
        s = np.sin(np.radians(hoehe))
        print(f'{hoehe:6} Grad: Sonne', lesen(d, np.array([s]), np.array([.49]))[0].round(3), 'mehrfach', lesen(m, np.array([s]), np.array([.49]))[0])
