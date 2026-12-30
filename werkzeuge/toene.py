"""Alle Geräusche: Motoren, Straßenbahn, Wasser und Glocken sind gerechnet, Schritte, Stimmen, Vögel, quietschende Reifen und Züge
kommen aus freien Aufnahmen.
blender --background --factory-startup --python werkzeuge/toene.py -- assets/ton [Name ...] [--aufnahmen=daten/ton]
Läuft in Blender, weil dessen Modul aud OGG lesen und schreiben kann. Fehlen die Aufnahmen (Adressen in der README), bleiben deren
fertige Dateien, wie sie sind. Danach --import.

Schleifen entstehen auf einem Ring: Rauschen wird im Spektrum geformt, und was hinten überhängt, klingt vorn weiter. So gibt es keine
Naht. WAV-Dateien tragen die Schleife in sich, bei OGG stellt sound.gd sie ein.
Alle Schleifen sind gleich laut (LAUT), alle einzelnen Töne einer Art ebenso. Wie laut etwas im Spiel ist, steht nur in sound.gd."""
import os
import struct
import sys
import zlib
import numpy as np

RATE = 44100
LAUT = -20            # LUFS
SPITZE = -1.5         # dBFS
VORLAUF, NACHLAUF = 1024, 16
KAMMERTON = 435       # darauf beziehen sich die Schlagtöne der Glockentabellen, nicht auf 440
ZIEL, AUFNAHMEN = '', 'daten/ton'
PI2 = 2 * np.pi


# ------------------------------------------------------------------------------------------------ Bausteine

def zufall(name):
    return np.random.default_rng(zlib.crc32(name.encode()))


def freq(n):
    return np.fft.rfftfreq(n, 1 / RATE)


def kurve(f, *punkte):
    """Verstärkung aus Stützpunkten (Hz, dB), dazwischen gerade im logarithmischen Maß"""
    hz, db = zip(*punkte)
    return 10 ** (np.interp(np.log(np.maximum(f, 1)), np.log(hz), db) / 20)


def filtern(x, h):
    return np.fft.irfft(np.fft.rfft(x) * h, len(x))


def eins(x):
    return x / x.std()


def rauschen(z, n, *punkte):
    f = freq(n)
    s = (z.standard_normal(len(f)) + 1j * z.standard_normal(len(f))) * kurve(f, *punkte)
    s[0] = 0
    return eins(np.fft.irfft(s, n))


def schwanken(z, n, hz, db):
    """Langsames Auf und Ab der Lautstärke, nicht schneller als etwa hz"""
    f = freq(n)
    s = (z.standard_normal(len(f)) + 1j * z.standard_normal(len(f))) * np.exp(-(f / hz) ** 2)
    s[0] = 0
    return 10 ** (db * eins(np.fft.irfft(s, n)) / 20)


def reso(f, hz, guete):
    return 1 / (1 + 1j * guete * (f / hz - hz / np.maximum(f, 1e-3)))


def tief(f, hz, ordnung=1):
    return 1 / (1 + 1j * f / hz) ** ordnung


def dazu(x, t, y):
    """Setzt y an die Stelle t (in Abtastwerten), was überhängt, läuft vorn weiter"""
    x[(int(t) + np.arange(len(y))) % len(x)] += y


def stoesse(n, zeiten, staerken):
    x = np.zeros(n)
    k = np.floor(zeiten).astype(int)
    np.add.at(x, k % n, staerken * (1 - (zeiten - k)))
    np.add.at(x, (k + 1) % n, staerken * (zeiten - k))
    return x


def ausklang(hz, t60, sek, phase=0.):
    """Gedämpfte Schwingung, nach t60 Sekunden 60 dB leiser"""
    t = np.arange(int(sek * RATE)) / RATE
    return np.sin(PI2 * hz * t + phase) * 10 ** (-3 * t / t60)


def streuen(z, f, spanne):
    """Dreht die Phasen: Aus harten Stößen wird ein durchgehender Ton gleicher Farbe, etwa 1/spanne Sekunden verschmiert.
    Das besorgen in Wirklichkeit Auspuff, Motorraum und Hauswände."""
    k = np.arange(0, RATE / 2 + 2 * spanne, spanne)
    return np.exp(1j * np.interp(f, k, z.uniform(-np.pi, np.pi, len(k))))


def rums(z, sek, *baender):
    """Dumpfer oder klappernder Schlag aus Rauschbändern: Hz, Stärke in dB, Sekunden bis 60 dB leiser"""
    n = int(sek * RATE)
    return sum(10 ** (db / 20 - 3 * np.arange(n) / RATE / t60) * rauschen(z, n, (hz / 9, -110), (hz / 1.3, -3), (hz, 0), (hz * 1.3, -3), (hz * 9, -110))
               for hz, db, t60 in baender)


def einsetzen(x, sek, y):
    k = int(sek * RATE)
    m = min(len(y), len(x) - k)
    x[k:k + m] += y[:m]


def raender(x, vorn, hinten):
    """Blendet Anfang und Ende in Millisekunden weich ein und aus"""
    for ms, seite in ((vorn, 1), (hinten, -1)):
        n = min(int(ms * RATE / 1000), len(x))
        if n:
            teil = x[::seite][:n]
            teil *= (.5 - .5 * np.cos(np.pi * np.arange(n) / n)).reshape(-1, *[1] * (x.ndim - 1))
    return x


# ------------------------------------------------------------------------------------------------ Pegel und Dateien

def lautheit(x, ganz=False):
    """LUFS nach ITU-R BS.1770, über die ganze Schleife oder in den lautesten 0,4 s"""
    x = x.reshape(len(x), -1)
    z = np.exp(-1j * PI2 * freq(len(x)) / 48000)
    ohr = np.abs((1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + .73248077421585 * z * z)
                 * (1 - z) ** 2 / (1 - 1.99004745483398 * z + .99007225036621 * z * z))
    y = np.fft.irfft(np.fft.rfft(x, axis=0) * ohr[:, None], len(x), axis=0)
    e, w = np.concatenate([[0], np.cumsum((y ** 2).sum(axis=1))]), int(.4 * RATE)
    if ganz:
        w = len(x)
    return -.691 + 10 * np.log10(((e[w:] - e[:-w]).max() if len(x) >= w else e[-1]) / w + 1e-12)


def pegeln(x, lufs=LAUT, ganz=False):
    """Bringt den Ton auf die Lautheit. Spitzen darüber werden weich gestaucht statt abgeschnitten."""
    grenze = 10 ** (SPITZE / 20)
    for _ in range(8):
        x = x * 10 ** ((lufs - lautheit(x, ganz)) / 20)
        a, k = np.abs(x), grenze * .6
        if a.max() <= grenze:
            break
        x = np.where(a > k, np.sign(x) * (k + (grenze - k) * np.tanh((a - k) / (grenze - k))), x)
    return x


def melden(name, x, ganz):
    print('TON %-20s %6.2f s  %6.1f LUFS  Spitze %5.1f dB' % (name, len(x) / RATE, lautheit(x, ganz), 20 * np.log10(np.abs(x).max())))


def anlauf(x):
    """Räumliche Abspieler blenden in Godot die ersten 10 ms ein. Ohne etwas Stille davor fehlte Schritten und Schlägen der Einsatz."""
    return np.concatenate([np.zeros((512, *x.shape[1:])), x])


def wav(name, x, schleife=False):
    """Godot packt WAV beim Import in Blöcke, die erst nach einigen Werten genau werden, und liest beim Umrechnen der Tonhöhe über das
    Ende hinaus. Darum steht vor der Schleife ein eingeblendeter Vorlauf und dahinter noch einmal ihr Anfang."""
    melden(name, x, schleife)
    n, marke = len(x), b''
    if schleife:
        x = np.concatenate([raender(x[-VORLAUF:].copy(), 1000 * VORLAUF / RATE, 0), x, x[:NACHLAUF]])
        s = struct.pack('<15I', 0, 0, round(1e9 / RATE), 60, 0, 0, 0, 1, 0, 0, 0, VORLAUF, VORLAUF + n, 0, 0)
        marke = b'smpl' + struct.pack('<I', len(s)) + s
    else:
        x = anlauf(x)
    daten = (np.clip(x, -1, 1) * 32767).round().astype('<i2').tobytes()
    inhalt = b'WAVEfmt ' + struct.pack('<IHHIIHH', 16, 1, 1, RATE, RATE * 2, 2, 16) + marke + b'data' + struct.pack('<I', len(daten)) + daten
    with open(os.path.join(ZIEL, name + '.wav'), 'wb') as d:
        d.write(b'RIFF' + struct.pack('<I', len(inhalt)) + inhalt)


def ogg(name, x, kbit, schleife=False):
    import aud
    melden(name, x, schleife)
    x = x if schleife else anlauf(x)
    pfad = os.path.abspath(os.path.join(ZIEL, name + '.ogg'))
    aud.Sound.buffer(x.reshape(len(x), -1).astype(np.float32), RATE).write(pfad, container=aud.CONTAINER_OGG, codec=aud.CODEC_VORBIS, bitrate=kbit * 1000)
    # Die Seriennummer ist gewürfelt. Fest gesetzt ändert sich die Datei nur, wenn sich der Ton ändert.
    tafel = []
    for i in range(256):
        c = i << 24
        for _ in range(8):
            c = (c << 1 ^ (0x04c11db7 if c >> 31 else 0)) & 0xffffffff
        tafel.append(c)
    with open(pfad, 'rb') as d:
        b = bytearray(d.read())
    i = 0
    while i < len(b):
        n = 27 + b[i + 26] + sum(b[i + 27:i + 27 + b[i + 26]])
        b[i + 14:i + 18], b[i + 22:i + 26] = b'TON\0', bytes(4)
        c = 0
        for w in b[i:i + n]:
            c = (c << 8 & 0xffffffff) ^ tafel[c >> 24 ^ w]
        b[i + 22:i + 26] = struct.pack('<I', c)
        i += n
    with open(pfad, 'wb') as d:
        d.write(b)


# ------------------------------------------------------------------------------------------------ Autos

def motor(name, upm, last, kraft=1., dauer=2.4):
    """Vierzylinder als Schleife: Zündstöße durch Auspuff und Motorblock, dazu Ventile und Ansaugrauschen. last 0 ist Schub, 1 Vollgas.
    Die Zylinder sind ungleich stark und zünden nicht ganz im Takt, erst das macht aus dem Summen einen Motor. Die Farbe folgt
    Messungen an Aufnahmen eines Kleinwagens."""
    z = zufall(name)
    spiele = round(dauer * upm / 120)
    n = round(spiele * 120 / upm * RATE)
    f, takt = freq(n), n / (4 * spiele)
    i = np.arange(4 * spiele)
    zeit = (i + np.array([0, .016, -.013, .007])[i % 4] + z.normal(0, .005, len(i))) * takt
    s = np.fft.rfft(stoesse(n, zeit, np.array([1, .83, 1.08, .92])[i % 4] * (1 + z.normal(0, .06, len(i)))))
    auspuff = s * streuen(z, f, 30) * tief(f, 120 + 260 * last * kraft + upm / 30, 2) * (
        reso(f, 64, .9) + .9 * reso(f, 128, 1.6) + .8 * reso(f, 245, 2) + (.6 + .3 * last) * reso(f, 455, 2)
        + (.5 + .4 * last * kraft) * reso(f, 830, 1.8) + (.2 + .4 * last * kraft) * reso(f, 1500, 1.8))
    j = np.arange(8 * spiele)
    ticken = np.fft.rfft(stoesse(n, (j / 2 + .21 + z.normal(0, .02, len(j))) * takt, z.uniform(.4, 1, len(j))))
    block = (s * .8 + ticken) * streuen(z, f, 150) * (reso(f, 1150, 3) + .8 * reso(f, 2250, 4) + .6 * reso(f, 3700, 4)) * tief(f, 5500, 2)
    puls = .35 + (.5 + .5 * np.cos(PI2 * np.arange(n) / takt)) ** 2
    ansaugen = rauschen(z, n, (60, -24), (180, -5), (380, 0), (750, -3), (1500, -8), (3000, -13), (5500, -20), (9000, -30), (16000, -46)) * puls
    x = eins(np.fft.irfft(auspuff, n)) + (.13 - .03 * last) * eins(np.fft.irfft(block, n)) + (.12 + .3 * last * kraft) * eins(ansaugen)
    return x * schwanken(z, n, 3, .3)


def reifen(z, n):
    x = rauschen(z, n, (20, -46), (90, -26), (250, -14), (500, -5), (780, 0), (1100, 0), (1700, -7), (3000, -16), (6000, -27), (12000, -42), (20000, -60))
    return x * schwanken(z, n, 4, .7)


def blechschlag(z, wucht, sek, stoesse_, glas):
    """Aufprall: dumpfer Schlag, dann Blech, das in vielen kleinen Stößen nachgibt, bei Wucht dazu Scherben"""
    x = 1.4 * wucht * rums(z, sek, (52, 0, .34), (85, 0, .28), (140, -2, .22), (230, -5, .18), (400, -7, .15), (700, -10, .12), (1300, -14, .1), (2600, -19, .08), (5200, -26, .06))
    hz = np.exp(z.uniform(np.log(170), np.log(5200), 46))
    moden = np.array([ausklang(h, .30 * (h / 400) ** -.45, .7, z.uniform(0, PI2)) * (h / 400) ** -.35 for h in hz])
    for i in range(stoesse_):
        t = 0 if i == 0 else z.exponential(.055 + .05 * wucht)
        einsetzen(x, t, (z.normal(0, 1, len(hz)) * (z.random(len(hz)) < .5)) @ moden * (1. if i == 0 else .55 * np.exp(-t / .16) * z.uniform(.4, 1)) * .25)
    for _ in range(glas):
        einsetzen(x, .05 + min(z.exponential(.13), .6), ausklang(np.exp(z.uniform(np.log(2600), np.log(8500))), z.uniform(.03, .09), .12, z.uniform(0, PI2)) * z.uniform(.03, .13))
    return raender(x, .3, 60)


def tuer(z):
    """Griff und Schloss, eine halbe Sekunde später fällt die Tür zu: erst klappert der Fanghaken, dann schlägt das Blech in die Dichtung"""
    x = np.zeros(int(1.1 * RATE))
    einsetzen(x, 0, .13 * rums(z, .2, (350, -6, .08), (520, -3, .07), (1000, -6, .06), (2100, -10, .04), (4200, -18, .03)))
    einsetzen(x, .045, .1 * rums(z, .2, (180, -8, .1), (420, -4, .07), (1400, -8, .04), (3000, -14, .03)))
    einsetzen(x, .55, .16 * rums(z, .1, (450, -4, .06), (1300, -6, .04), (3300, -10, .03)))
    einsetzen(x, .572, rums(z, .5, (45, -10, .3), (68, -4, .27), (105, -3, .23), (165, -5, .19), (255, -8, .16), (380, -10, .14), (530, -8, .13),
                            (760, -11, .12), (1100, -13, .1), (1600, -15, .09), (2300, -17, .08), (3400, -20, .07), (5200, -24, .06)))
    return raender(x, .5, 40)


def hupe(z, n):
    """Zwei Hörner, 400 und 500 Hz: kräftiger Grundton, dazu die scharfe Lage um 3 kHz, die durch geschlossene Scheiben dringt"""
    t, x = np.arange(n) / RATE, np.zeros(n)
    for hz in (400, 500):
        for k in range(1, 17):
            x += kurve(np.array([hz * k]), (450, 0), (900, -13), (1700, -16), (2400, -13), (3000, -9), (3600, -10), (4600, -24), (8000, -38))[0] * np.sin(PI2 * hz * k * t + z.uniform(0, PI2))
    return eins(x * schwanken(z, n, 40, .35)) + .03 * rauschen(z, n, (500, -20), (2500, 0), (6000, -12), (15000, -40))


# ------------------------------------------------------------------------------------------------ Straßenbahn

def bahn_motor(z, n):
    """Heulen des Antriebs bei 30 km/h, dem Combino abgemessen: ein Ton bei 741 Hz mit doppelter und dreifacher Frequenz, dazu die
    Seitenbänder der Motorwelle und das Getriebe darunter. sound.gd ändert die Tonhöhe mit dem Tempo."""
    t, x = np.arange(n) / RATE, np.zeros(n)
    rund = lambda hz: round(hz * n / RATE) * RATE / n
    for hz, a in ((185, .3), (247, .3), (370, .35), (741, 1.), (1482, .26), (2223, .32), (2964, .06)):
        for seite, b in ((0, 1.), (-30, .22), (30, .2), (-60, .07), (60, .06)):
            x += a * b * np.sin(PI2 * rund(hz + seite) * t + z.uniform(0, PI2)) * schwanken(z, n, 9, 1.2)
    f = freq(n)
    band = sum(a * np.exp(-((f - hz) / (.02 * hz)) ** 2) for hz, a in ((247, .6), (741, 1.), (2223, .4)))
    s = (z.standard_normal(len(f)) + 1j * z.standard_normal(len(f))) * band
    return eins(x) + .45 * eins(np.fft.irfft(s, n)) + .2 * rauschen(z, n, (60, -14), (200, 0), (900, -8), (3000, -22), (12000, -48))


def bahn_rollen(z, n):
    """Stahl auf Stahl, im Takt der Radumdrehung leicht an- und abschwellend, darüber leise die festen Töne des Umrichters"""
    x = rauschen(z, n, (20, -20), (45, -6), (90, 0), (180, 2), (330, 0), (560, 0), (900, -3), (1300, -6), (2200, -11), (4200, -19), (9000, -30), (20000, -52))
    t, umlauf = np.arange(n) / RATE, round(4.5 * n / RATE)
    x = x * 10 ** (.9 * np.sin(PI2 * umlauf * np.arange(n) / n) / 20) * schwanken(z, n, 5, .9)
    for hz, a in ((3000, .06), (3040, .02), (6000, .025)):
        x += a * np.sin(PI2 * hz * t + z.uniform(0, PI2)) * schwanken(z, n, 6, 1.5)
    return x


def bahn_glocke(z):
    """Zwei Schläge der Warnglocke, Teiltöne wie beim Combino"""
    x = np.zeros(int(2.1 * RATE))
    for t, a in ((0, 1.), (.27, .9)):
        for hz, t60, db in ((893, 2.1, 0), (895.5, 2.1, -6), (1592, 1.7, 0), (1597, 1.7, -7), (2411, 1.2, -5), (3189, .8, -15), (3379, .8, -18), (4003, .6, -16), (4896, .5, -20)):
            einsetzen(x, t, ausklang(hz, t60, 2, z.uniform(0, PI2)) * a * 10 ** (db / 20))
        einsetzen(x, t, .6 * a * rums(z, .05, (1200, -8, .02), (3500, 0, .015), (7500, -6, .012)))
    return raender(x, .6, 300)


# ------------------------------------------------------------------------------------------------ Umgebung

def blasen(z, x, je_sekunde, von, bis, laut):
    """Plätschern: Luftblasen im Wasser klingen als kurze, kaum merklich steigende Töne, kleine hoch und große tief"""
    for _ in range(int(je_sekunde * len(x) / RATE)):
        hz = np.exp(z.uniform(np.log(von), np.log(bis)))
        dauer = min(z.uniform(7, 20) / hz, .05)
        t = np.arange(int(dauer * 5 * RATE)) / RATE
        y = np.sin(PI2 * hz * (t + z.uniform(.2, 1) * t * t)) * np.exp(-t / dauer) * np.minimum(t / (.6 / hz), 1)
        # keine Ausreißer: Ein einzelner lauter Tropfen verriete bei jeder Runde die Schleife
        dazu(x, z.uniform(0, len(x)), y * laut * np.exp(np.clip(z.normal(0, .7), -2, 1.1)) * (von / hz) ** .35)


def brunnen(z, n):
    x = rauschen(z, n, (30, -26), (63, -15), (126, -7), (250, 0), (500, 0), (1000, 0), (2000, -1), (4000, -6), (8000, -10), (16000, -16)) * schwanken(z, n, 2.5, .6)
    blasen(z, x, 45, 260, 900, 1.2)
    blasen(z, x, 260, 900, 7000, 1.1)
    return x


def bach(z, n):
    x = rauschen(z, n, (30, -26), (110, -6), (260, 0), (520, -1), (1100, -5), (2600, -11), (6000, -19), (20000, -36)) * schwanken(z, n, .9, 1.)
    blasen(z, x, 70, 200, 900, 1.3)
    blasen(z, x, 60, 900, 3000, .8)
    return x


def platsch(z, wucht):
    """Jemand fällt ins Wasser: dumpfer Schlag, die aufreißende Oberfläche, dann blubbert es und die Tropfen fallen zurück"""
    n = int((1.1 + .7 * wucht) * RATE)
    t = np.arange(n) / RATE
    x = rauschen(z, n, (40, -20), (90, -2), (170, 0), (420, -8), (1200, -26), (9000, -60)) * np.minimum(t / .004, 1) * np.exp(-t / (.07 + .05 * wucht)) * 1.5
    x += rauschen(z, n, (200, -30), (700, -7), (1800, 0), (4200, -2), (9000, -10), (16000, -24)) * np.minimum(t / .02, 1) * np.exp(-t / (.13 + .12 * wucht))
    blubb = np.zeros(n)
    blasen(z, blubb, 230, 220, 1500, .9)
    x += blubb * np.clip((t - .05) / .1, 0, 1) * np.exp(-np.maximum(t - .15, 0) / (.22 + .2 * wucht))
    tropfen = np.zeros(n)
    blasen(z, tropfen, 150, 1500, 6500, 1.1)
    x += tropfen * np.clip((t - .2) / .15, 0, 1) * np.exp(-np.maximum(t - .4, 0) / (.2 + .15 * wucht)) * .8
    return raender(x, 1, 180)


def schwimmzug(z):
    """Ein Zug mit den Armen: das Wasser rauscht auf und gluckst"""
    n = int(1.05 * RATE)
    t = np.arange(n) / RATE
    x = rauschen(z, n, (90, -24), (260, -6), (600, 0), (1500, -4), (3600, -12), (9000, -30)) * np.sin(np.pi * np.clip(t / .75, 0, 1)) ** 1.6
    x += rauschen(z, n, (900, -26), (2200, -4), (4500, 0), (9000, -10), (16000, -26)) * np.clip((t - .1) / .08, 0, 1) * np.exp(-np.maximum(t - .18, 0) / .13) * .35
    blubb = np.zeros(n)
    blasen(z, blubb, 60, 260, 1300, .9)
    x += blubb * np.sin(np.pi * np.clip((t - .15) / .8, 0, 1))
    return raender(x, 30, 160)


def stadt(z, n):
    """Ferner Verkehr, links und rechts verschieden, dazwischen ziehen einzelne Autos in der Ferne vorbei"""
    form = ((20, -24), (45, -6), (90, 0), (200, -4), (420, -9), (900, -14), (2000, -24), (5000, -40), (20000, -70))
    mitte = rauschen(z, n, *form)
    x = np.stack([.6 * mitte + .8 * rauschen(z, n, *form) for _ in range(2)], axis=1) * schwanken(z, n, .25, .8)[:, None]
    for i in range(9):
        m = int(z.uniform(6, 11) * RATE)
        y = rauschen(z, m, (40, -4), (63, 6), (126, 8), (250, 2), (500, -2), (1000, 0), (1425, -3), (2000, -9), (4000, -24), (8000, -40), (20000, -70)) * np.hanning(m) ** 2 * z.uniform(.35, .9)
        seite, ort = z.uniform(-.8, .8), (i + z.uniform(0, .8)) * n / 9
        for k, g in enumerate((np.sqrt(.5 - .5 * seite), np.sqrt(.5 + .5 * seite))):
            dazu(x[:, k], ort, y * g)
    return x


def fluegel(z):
    """Ein kleiner Schwarm fliegt auf: Klatschen der ersten Schläge, dann leiser werdendes Flattern"""
    n = int(1.7 * RATE)
    x = np.zeros(n)
    for _ in range(6):
        t, takt, laut = z.uniform(0, .25), 1 / z.uniform(7.5, 10), z.uniform(.5, 1)
        for i in range(12):
            m = int(.07 * RATE)
            huelle = np.sin(np.pi * np.arange(m) / m) ** 2
            y = rauschen(z, m, (120, -20), (450, -3), (1100, 0), (2600, -7), (6000, -18), (16000, -40)) * huelle * laut * np.exp(-i / 5)
            if i < 5:
                k = m // 2
                y[k:] += 1.6 * laut * rauschen(z, m - k, (400, -14), (1500, 0), (3500, -6), (12000, -34)) * np.exp(-np.arange(m - k) / RATE / .004) * (1 - i / 6)
            k = int(t * RATE)
            if k + m < n:
                x[k:k + m] += y
            t += takt * z.uniform(.94, 1.08)
    return raender(x, 4, 200)


# ------------------------------------------------------------------------------------------------ Glocken
# Teiltöne einer Kirchenglocke im Verhältnis zum Schlagton, Stärke in dB, Sekunden bis 60 dB leiser bei einem Meter Durchmesser:
# Unterton, Prime, Mollterz, Quinte, Oktave, Dezime, Duodezime, Doppeloktave, darüber die Teiltöne der Mixtur
TEILTOENE = [(.4975, -7, 27), (1, -4, 15), (1.189, 0, 13), (1.504, -15, 6.5), (2, -3, 7.5), (2.538, -15, 4.5), (2.997, -8, 4.2), (4.117, -10, 3),
             (5.365, -12, 2.2), (6.685, -15, 1.7), (8.05, -18, 1.35), (9.44, -21, 1.1), (10.84, -25, .9), (12.24, -29, .75), (13.64, -34, .6), (15., -39, .5)]
# Halbtöne über a′, Sechzehntel, Durchmesser in mm (Wikipedia: Augsburger Dom, St. Ulrich und Afra).
# Die zwei alten Glocken im Nordturm des Doms (b′ −3, a′ +2) fehlen: Sie läuten nur zu besonderen Anlässen, von Hand.
DOM = [(-10, -6, 1695), (-7, -3, 1385), (-5, 1, 1235), (-3, 2, 1096), (0, 2, 925), (2, -3, 818)]
ST_ULRICH = [(-13, -2, 1980), (-11, -3, 1765), (-9, -4, 1560), (-6, -4, 1305), (-4, -8, 1148), (-1, -4, 940), (1, -2, 879), (4, 0, 778), (8, -2, 630), (13, -7, 630)]
# Schlagglocken des Perlachturms, gemessen im Ton eines Videos vom Turamichele (Wikimedia Commons, „Turamichele 2006.ogv“):
# Stunde f′ +2, Viertel g″ +2. Die Prime der Stundenglocke war nicht sicher zu erkennen.
PERLACH_STUNDE = [175.6, 347.8, 416.5, 547.8, 695.5, 939., 1038.3, 1434.3, 1865.7, 2324.6, 2799.7, 3282.1, 3771., 4257.9, 4742., 5217.1]
PERLACH_VIERTEL = [423.9, 727.9, 945.4, 0, 1561.2, 0, 2299.4, 3132.7, 4031., 4983., 5969.2]


def schlagton(halbtoene, sechzehntel):
    return KAMMERTON * 2 ** ((halbtoene + sechzehntel / 16) / 12)


def glocke(z, linien, mm, sek):
    """Ein Schlag. Jeder Teilton besteht aus zwei dicht beieinander liegenden, weil keine Glocke ganz rund ist, daher das Schweben."""
    x = np.zeros(int(sek * RATE))
    for hz, (_, db, t60) in zip(linien, TEILTOENE):
        if hz and hz < 9000:
            a, t60, neben = 10 ** (db / 20), t60 * mm / 1000, z.uniform(.12, .45) * (hz / 400) ** .3
            for h, b in ((hz, 1.), (hz + neben, .4)):
                x += a * b * ausklang(h, t60, sek, z.uniform(0, PI2))[:len(x)]
    m = int(.03 * RATE)
    x[:m] += .7 * rauschen(z, m, (300, -20), (1200, -6), (3000, 0), (7000, -14), (16000, -40)) * np.exp(-np.arange(m) / RATE / .004)
    return raender(x, .8, 1000 * min(3, sek / 3))


def laeuten(z, glocken, einsatz, voll):
    """Die Glocken setzen nacheinander ein, die kleinste zuerst, klingen zusammen und schwingen aus. Große schwingen langsamer."""
    aus = einsatz * len(glocken) + voll
    x = np.zeros(int((aus + 24) * RATE))
    for i, (ton, sechzehntel, mm) in enumerate(glocken[::-1]):
        einzeln = glocke(z, [v * schlagton(ton, sechzehntel) for v, _, _ in TEILTOENE], mm, 15) * (mm / 1000) ** .5
        takt = 60 / (72 - 24 * (mm - 630) / 1350)
        t, k, rest = i * einsatz, 0, 6
        while rest > 0:
            if t > aus + i * .7:
                rest -= 1
            a = min(1, .3 + k / 8) * (rest / 6) ** .8 * z.uniform(.86, 1) * (.93 if k % 2 else 1)
            s = int((t + z.normal(0, .012) + (.02 * takt if k % 2 else 0)) * RATE)
            m = min(len(einzeln), len(x) - s)
            x[max(s, 0):s + m] += einzeln[max(-s, 0):m] * a
            t, k = t + takt, k + 1
    return raender(x, 0, 3000)


# ------------------------------------------------------------------------------------------------ Aufnahmen

def aufnahme(datei):
    """Liest eine fremde Aufnahme und rechnet sie auf RATE um, None, wenn sie fehlt"""
    import aud
    pfad = os.path.abspath(os.path.join(AUFNAHMEN, datei))
    if not os.path.exists(pfad):
        print('FEHLT', pfad)
        return None
    ton = aud.Sound(pfad)
    x, von = np.array(ton.data(), float), ton.specs[0]
    if von == RATE:
        return x
    n = round(len(x) * RATE / von)
    s = np.fft.rfft(x, axis=0)
    y = np.zeros((n // 2 + 1, x.shape[1]), complex)
    m = min(len(s), len(y))
    y[:m] = s[:m]
    return np.fft.irfft(y, n, axis=0) * n / len(x)


def schritte(art, quelle):
    """Fünf Schritte einer Art, gleich laut und ohne den tiefen Druckstoß am Anfang"""
    toene = [aufnahme('footstep_%s_%03d.ogg' % (quelle, i)) for i in range(5)]
    if any(t is None for t in toene):
        return
    for i, t in enumerate(toene, 1):
        x = np.concatenate([t.mean(axis=1), np.zeros(2048)])
        x = filtern(x, kurve(freq(len(x)), (20, -40), (60, -12), (110, 0), (1500, 0), (3000, 3), (20000, 3)))
        ende = np.nonzero(np.abs(x) > .004 * np.abs(x).max())[0][-1]
        wav('schritt_%s_%d' % (art, i), pegeln(raender(x[:ende + 1], .3, 25), -26))


def quietschen():
    """Rutschende Reifen. Die Aufnahme ist schon eine Schleife, unter 400 Hz ist darin nur Rumpeln."""
    x = aufnahme('tires_squal_loop.wav')
    if x is None:
        return
    x = x.mean(axis=1)
    wav('quietschen', pegeln(filtern(x, kurve(freq(len(x)), (150, -60), (400, -12), (650, 0), (20000, 0))), ganz=True), True)


def menge():
    """Aus einer Minute Stimmengewirr eine Schleife: Anfang und Ende laufen vier Sekunden lang ineinander. Bei Sekunde 38 quietscht
    etwas, so weit reicht das Stück nicht."""
    x = aufnahme('360703_eguobyte_large-crowd-medium-distance-stereo.wav')
    if x is None:
        return
    n, b, a = 31 * RATE, 4 * RATE, 2 * RATE
    h = kurve(freq(len(x)), (40, -40), (110, -9), (190, 0), (2500, 0), (6000, -4), (20000, -12))
    x = np.stack([filtern(x[:, k], h) for k in (0, 1)], axis=1)
    y, w = x[a:a + n].copy(), np.sqrt(np.arange(b) / b)[:, None]
    y[:b] = y[:b] * w + x[a + n:a + n + b] * w[::-1]
    ogg('menge', pegeln(y, ganz=True), 112, True)


def spatzen():
    """Schneidet einzelne Rufe aus der Aufnahme. Unter 1,8 kHz ist dort nur Wind und Verkehr."""
    x = aufnahme('House_Sparrow_202279702.wav')
    if x is None:
        return
    x = filtern(x.mean(axis=1), kurve(freq(len(x)), (900, -80), (1500, -36), (2000, 0), (9000, 0), (13000, -20), (20000, -60)))
    w = int(.008 * RATE)
    h = np.sqrt(np.convolve(x * x, np.ones(w) / w, 'same'))
    laut = np.nonzero(h > 9 * np.median(h))[0]
    rufe = []
    for teil in np.split(laut, np.nonzero(np.diff(laut) > .13 * RATE)[0] + 1):
        a, b = teil[0] - int(.02 * RATE), teil[-1] + int(.05 * RATE)
        if .09 * RATE < b - a < .6 * RATE and a > 0:
            rufe.append((h[a:b].max(), a, b))
    for i, (_, a, b) in enumerate(sorted(rufe, reverse=True)[:10], 1):
        wav('spatz_%d' % i, pegeln(raender(x[a:b].copy(), 8, 30), -24))


def buchfink():
    """Drei Strophen aus einer Minute Gesang"""
    x = aufnahme('Fringilla_coelebs_singing_in_Norfolk,_England.ogg')
    if x is None:
        return
    x = filtern(x.mean(axis=1), kurve(freq(len(x)), (1200, -80), (1900, -40), (2400, 0), (9000, 0), (13000, -20), (20000, -60)))
    for i, (a, b) in enumerate(((7., 9.6), (12., 14.5), (47., 49.6)), 1):
        ogg('buchfink_%d' % i, pegeln(raender(x[int(a * RATE):int(b * RATE)].copy(), 80, 250), -24), 80)


def ring(x, von, sek, ueber):
    """Schneidet eine Schleife aus einer Aufnahme: Ihr Anfang läuft mit dem ineinander, was nach ihrem Ende kommt. Langsame
    Änderungen der Lautstärke werden vorher ausgeglichen, denn der Zug in der Aufnahme kommt näher oder entfernt sich."""
    a, n, b, w = (int(q * RATE) for q in (von, sek, ueber, .75))
    leise = np.cumsum(np.concatenate([[0], x * x]))
    i = np.arange(a, a + n + b)
    y = x[a:a + n + b] / np.sqrt((leise[i + w] - leise[i - w]) / (2 * w))
    blende = np.sqrt(np.arange(b) / b)
    y[:b] = y[:b] * blende + y[n:n + b] * blende[::-1]
    return y[:n]


def zuege():
    """Züge am Hauptbahnhof. Rollen und Lok stammen vom selben Fernzug: Bei 16 s fährt er ein, ab 121 s fährt er an, und man hört
    vor allem die Stromrichter. Der Güterzug rollt ab 80 s über Schienenstöße vorbei."""
    x = aufnahme('WWS_TrainStoppingAtTheTrainStation.ogg')
    if x is not None:
        x = x.mean(axis=1)
        f = freq(len(x))
        wav('zug_rollen', pegeln(ring(filtern(x, kurve(f, (30, -40), (70, -6), (120, 0), (20000, 0))), 16.4, 6, 2), ganz=True), True)
        wav('zug_lok', pegeln(ring(filtern(x, kurve(f, (40, -50), (80, -14), (180, -3), (400, 0), (20000, 0))), 125, 5, 2), ganz=True), True)
    x = aufnahme('Train_passing_by_in_the_Wirikuta_Desert_(Mexico,_SLP).wav')
    if x is not None:
        x = x.mean(axis=1)
        wav('zug_gueter', pegeln(ring(filtern(x, kurve(freq(len(x)), (25, -40), (60, -8), (110, 0), (20000, 0))), 97, 9, 2), ganz=True), True)
    x = aufnahme('Nmbs_class41-departing.ogg')
    if x is not None:
        wav('zug_diesel', pegeln(ring(x.mean(axis=1), 3.2, 4, 1.2), ganz=True), True)
    x = aufnahme('WWS_Metro.ogg')
    if x is not None:  # Reisende reden dazwischen, darum bleiben vom Zischen nur die hohen Töne
        x = x.mean(axis=1)
        f = freq(len(x))
        zischen, schlag = filtern(x, kurve(f, (900, -70), (2200, -6), (3000, 0), (20000, 0))), filtern(x, kurve(f, (50, -30), (110, 0), (20000, 0)))
        teil = lambda y, a, b, vorn, hinten: raender(y[int(a * RATE):int(b * RATE)].copy(), vorn, hinten)
        einzeln('zug_tueren_auf', teil(zischen, 27.4, 28.6, 60, 120), -24)
        zu = np.concatenate([teil(schlag, 44.93, 45.45, 25, 200), np.zeros(int(1.3 * RATE))])
        einsetzen(zu, .55, 1.6 * teil(zischen, 45.7, 46.9, 80, 350))
        einzeln('zug_tueren_zu', zu, -22)
    x = aufnahme('WWS_Signalhorntrainhorn.ogg')
    if x is not None:
        einzeln('zug_pfiff', raender(x.mean(axis=1)[int(.26 * RATE):int(2.1 * RATE)].copy(), 3, 500), -18)
    t = np.arange(int(2.2 * RATE)) / RATE  # der Warnton der Türen ist auch in Wirklichkeit nur ein elektronisches Piepen
    an = np.clip(np.minimum(t % .25, .13 - t % .25) / .006, 0, 1)
    einzeln('zug_piepen', an * (np.sin(PI2 * 1760 * t) + .25 * np.sin(PI2 * 3520 * t) + .1 * np.sin(PI2 * 5280 * t)), -30)


# ------------------------------------------------------------------------------------------------ Liste

def schleife(name, bau, sek, kbit=0):
    x = pegeln(bau(zufall(name), int(sek * RATE)), ganz=True)
    ogg(name, x, kbit, True) if kbit else wav(name, x, True)


def einzeln(name, x, lufs=LAUT, kbit=0):
    x = pegeln(x, lufs)
    ogg(name, x, kbit) if kbit else wav(name, x)


def verkehr(name, upm, rollen):
    x = eins(motor(name, upm, .35, .35, 2.8))
    wav(name, pegeln(x + rollen * eins(reifen(zufall(name + 'r'), len(x))) if rollen else x, ganz=True), True)


def motoren():
    for upm in (850, 1700, 3000, 5000):
        for art, last in (('leer', 0.), ('last', 1.)):
            name = 'motor_%s_%d' % (art, upm)
            wav(name, pegeln(motor(name, upm, last), ganz=True), True)


TOENE = {
    'motor': motoren,
    'verkehr': lambda: (verkehr('verkehr_stand', 820, 0), verkehr('verkehr_fahrt', 1900, 1.3)),
    'reifen': lambda: schleife('reifen', reifen, 3),
    'quietschen': quietschen,
    'aufprall': lambda: (einzeln('aufprall_klein', blechschlag(zufall('klein'), .5, .55, 5, 0)), einzeln('aufprall_gross', blechschlag(zufall('gross'), 1., 1.5, 26, 70), -17)),
    'tuer': lambda: einzeln('tuer', tuer(zufall('tuer')), -24),
    'hupe': lambda: schleife('hupe', hupe, 1),
    'bahn': lambda: (schleife('bahn_motor', bahn_motor, 3), schleife('bahn_rollen', bahn_rollen, 4), einzeln('bahn_glocke', bahn_glocke(zufall('glocke')))),
    'brunnen': lambda: schleife('brunnen', brunnen, 11, 96),
    'bach': lambda: schleife('bach', bach, 13, 80),
    'platsch': lambda: [einzeln('platsch_%d' % (i + 1), platsch(zufall('platsch%d' % i), w), -18) for i, w in enumerate((.5, 1.))],
    'schwimmen': lambda: [einzeln('schwimmen_%d' % i, schwimmzug(zufall('schwimmen%d' % i)), -24) for i in (1, 2, 3, 4)],
    'stadt': lambda: schleife('stadt', stadt, 40, 96),
    'tauben': lambda: [einzeln('tauben_%d' % i, fluegel(zufall('tauben%d' % i))) for i in (1, 2)],
    'perlach': lambda: (einzeln('perlach_viertel', glocke(zufall('viertel'), PERLACH_VIERTEL, 620, 6), kbit=96),
                        einzeln('perlach_stunde', glocke(zufall('stunde'), PERLACH_STUNDE, 1200, 11), kbit=96)),
    'dom': lambda: einzeln('dom', laeuten(zufall('dom'), DOM, 5, 34), kbit=96),
    'st_ulrich': lambda: einzeln('st_ulrich', laeuten(zufall('st_ulrich'), ST_ULRICH, 3.6, 34), kbit=96),
    'schritte': lambda: [schritte(*a) for a in (('stein', 'concrete'), ('wiese', 'grass'), ('kies', 'snow'), ('holz', 'wood'))],
    'menge': menge,
    'spatzen': spatzen,
    'buchfink': buchfink,
    'zug': zuege,
}

if __name__ == '__main__' and '--' in sys.argv:
    ZIEL, *rest = sys.argv[sys.argv.index('--') + 1:]
    AUFNAHMEN = next((a.split('=', 1)[1] for a in rest if a.startswith('--aufnahmen=')), AUFNAHMEN)
    nur = [a for a in rest if not a.startswith('--')]
    os.makedirs(ZIEL, exist_ok=True)
    for name, bau in TOENE.items():
        if not nur or name in nur:
            bau()
