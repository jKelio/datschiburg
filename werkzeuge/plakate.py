"""Plakate für Litfaßsäulen und Wartehäuser, dazu die Aushänge: python plakate.py <Schriften> <Bilder> ../assets/material
Schreibt plakate.webp, 4 × 4 Felder zu 512 × 724 Bildpunkten. Nr. 0 bis 14 sind Plakate, 15 ist oben der Zettel am Briefkasten und unten
ein Fahrplan. Alle Veranstaltungen sind erfunden, die genannten Werke gemeinfrei.
  Schriften: AbrilFatface-Regular, BebasNeue-Regular, Cinzel, JosefinSans, Lobster-Regular, Montserrat, Oswald, Pacifico-Regular und
             PlayfairDisplay als .ttf von Google Fonts (OFL)
  Bilder:    rathausplatz.png und ulrich.png, eigene Aufnahmen aus dem Spiel mit --fotos --nur=rathausplatz,ulrich
Braucht numpy und pillow."""
import math
import random
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

SCHRIFTEN, BILDER, ZIEL = sys.argv[1:4]
B, H = 1024, 1448  # gezeichnet wird doppelt so groß


def schrift(name, gross, dick=None):
    f = ImageFont.truetype(f'{SCHRIFTEN}/{name}.ttf', gross)
    if dick:
        f.set_variation_by_axes([dick])
    return f


def passend(text, name, breit, dick=None):
    """Schrift so groß, dass die Zeile breit Bildpunkte füllt"""
    f = schrift(name, 200, dick)
    return schrift(name, int(200 * breit / f.getlength(text)), dick)


def verlauf(*farben):
    """Senkrechter Verlauf über [(Anteil, '#RRGGBB'), …]"""
    y = np.linspace(0, 1, H)
    c = np.array([[int(f[i:i + 2], 16) for i in (1, 3, 5)] for _, f in farben], float)
    zeile = np.stack([np.interp(y, [a for a, _ in farben], c[:, k]) for k in range(3)], 1)
    return Image.fromarray(np.broadcast_to(zeile[:, None], (H, B, 3)).round().astype(np.uint8))


def blatt(farbe):
    b = Image.new('RGB', (B, H), farbe) if isinstance(farbe, str) else farbe
    return b, ImageDraw.Draw(b, 'RGBA')


def leuchten(b, flecken, weich):
    """Weiche Lichtflecken [(x, y, r, Farbe), …] aufhellen"""
    l = Image.new('RGB', b.size)
    d = ImageDraw.Draw(l)
    for x, y, r, f in flecken:
        d.ellipse((x - r, y - r, x + r, y + r), fill=f)
    l = np.asarray(l.filter(ImageFilter.GaussianBlur(weich)), float) / 255
    a = np.asarray(b, float) / 255
    b.paste(Image.fromarray(((1 - (1 - a) * (1 - l)) * 255).round().astype(np.uint8)))


def silhouette(d, y, farbe):
    """Dächer der Altstadt mit den beiden Zwiebeltürmen des Rathauses und dem Perlachturm"""
    r = random.Random(5)
    x = -20
    while x < B:
        w, h = r.randint(60, 120), r.randint(40, 110)
        d.polygon([(x, H), (x, y - h * .5), (x + w / 2, y - h * .5 - w * .42), (x + w, y - h * .5), (x + w, H)], fill=farbe)
        x += w - 4
    d.rectangle((470, y - 260, 720, H), fill=farbe)
    d.polygon([(500, y - 260), (595, y - 350), (690, y - 260)], fill=farbe)
    for m, oben, w in ((470, 300, 34), (720, 300, 34), (360, 400, 30)):
        d.rectangle((m - w, y - oben, m + w, H), fill=farbe)
        d.ellipse((m - w * 1.25, y - oben - w * 1.9, m + w * 1.25, y - oben + w * .5), fill=farbe)
        d.polygon([(m - w * .5, y - oben - w * 1.5), (m, y - oben - w * 4.4), (m + w * .5, y - oben - w * 1.5)], fill=farbe)


# ------------------------------------------------------------------------------------------------ die Plakate

def sommernacht():
    b, d = blatt(verlauf((0, '#141B45'), (.45, '#4B2F6E'), (.72, '#C8574F'), (.86, '#F0A35A'), (1, '#F6C374')))
    d.ellipse((700, 110, 860, 270), fill='#F7E9C4')
    silhouette(d, 1290, '#1B1430')
    lampen = []
    for y0, tief in ((560, 90), (690, 120)):
        p = [(x, y0 + tief * math.sin(math.pi * x / B * 2) ** 2) for x in range(0, B + 1, 8)]
        d.line(p, fill='#120E22', width=5)
        lampen += [(x, y + 20, 11, '#FFD98A') for x, y in p[4::10]]
    for x, y, r, f in lampen:
        d.ellipse((x - r, y - r, x + r, y + r), fill='#FFF3CF')
    leuchten(b, [(x, y, 26, '#C98A38') for x, y, *_ in lampen] + [(780, 190, 100, '#4A4658')], 26)
    d = ImageDraw.Draw(b, 'RGBA')
    d.text((B / 2, 250), 'Sommernächte', font=passend('Sommernächte', 'Pacifico-Regular', 880), fill='#FFF4DC', anchor='mt')
    d.text((B / 2, 830), 'Musik unter freiem Himmel', font=schrift('JosefinSans', 58, 600), fill='#FFF4DC', anchor='mt')
    d.text((B / 2, 1385), 'jeden Freitag · 20 Uhr · Eintritt frei', font=schrift('JosefinSans', 44, 600), fill='#F9D9A0', anchor='ms')
    return b


def sturm():
    b, d = blatt('#0E2B33')
    y = np.arange(420, 1460, 22)
    x = np.arange(0, B + 8, 8)
    for i, y0 in enumerate(y):
        t = i / len(y)
        p = y0 + (60 + 70 * t) * np.sin(x / 150 + i * .35) * np.sin(x / 390 + i * .11 + 1) + 18 * np.sin(x / 47 + i)
        d.polygon([*zip(x.tolist(), p.tolist()), (B, H), (0, H)], fill=(int(18 + 60 * t), int(62 + 90 * t), int(74 + 84 * t), 255))
        d.line([*zip(x.tolist(), p.tolist())], fill=(222, 236, 226, int(70 + 120 * t)), width=3)
    d.polygon([(560, 640), (760, 600), (735, 668), (598, 700)], fill='#E8DFC8')
    d.line((655, 640, 628, 430), fill='#E8DFC8', width=9)
    d.polygon([(632, 440), (735, 596), (652, 612)], fill='#C8452F')
    d.text((70, 70), 'Der', font=schrift('AbrilFatface-Regular', 150), fill='#E8DFC8')
    d.text((70, 205), 'Sturm', font=passend('Sturm', 'AbrilFatface-Regular', 760), fill='#E8DFC8')
    d.rectangle((0, H - 170, B, H), fill='#0E2B33')
    d.text((70, H - 142), 'Schauspiel von William Shakespeare', font=schrift('Montserrat', 40, 600), fill='#E8DFC8')
    d.text((70, H - 84), 'Premiere im großen Haus', font=schrift('Montserrat', 34, 500), fill='#9FC4BE')
    return b


def flohmarkt():
    b, d = blatt('#E9B83A')
    rot, blau, hell = '#B8352A', '#234A5E', '#F6EBD0'
    d.text((B / 2, 60), 'FLOH', font=passend('FLOH', 'BebasNeue-Regular', 900), fill=rot, anchor='mt')
    f = passend('MARKT', 'BebasNeue-Regular', 900)
    d.text((B / 2, 1310), 'MARKT', font=f, fill=rot, anchor='ms')
    d.ellipse((90, 590, 430, 930), fill='#22201E')  # Schallplatte
    for r in range(70, 165, 9):
        d.ellipse((260 - r, 760 - r, 260 + r, 760 + r), outline='#4A4541', width=2)
    d.ellipse((200, 700, 320, 820), fill=rot)
    d.ellipse((250, 750, 270, 770), fill=hell)
    d.polygon([(560, 600), (740, 600), (800, 760), (500, 760)], fill=blau)  # Stehlampe
    d.rectangle((642, 760, 658, 960), fill='#22201E')
    d.ellipse((585, 930, 715, 965), fill='#22201E')
    d.rounded_rectangle((820, 800, 960, 930), 18, fill=hell)  # Kanne
    d.arc((925, 825, 1005, 905), -80, 100, fill=hell, width=16)
    d.polygon([(820, 820), (760, 780), (775, 850), (820, 880)], fill=hell)
    d.rectangle((0, 1330, B, H), fill=blau)
    d.text((B / 2, 1392), 'Samstag · 8 bis 15 Uhr · rund um den Platz', font=schrift('Oswald', 46, 500), fill=hell, anchor='mm')
    return b


def zauberfloete():
    b, d = blatt(verlauf((0, '#0B1030'), (.6, '#1C2C66'), (1, '#33457F')))
    for i in range(9):  # die Sternenkuppel der Königin der Nacht
        r = 190 + i * 112
        for k in range(8 + i * 5):
            w = math.pi * (k + .5) / (8 + i * 5)
            x, y, s = B / 2 + r * math.cos(w), 1010 - r * math.sin(w), 5 + i * .9
            d.polygon([(x + s * (1 if j % 2 == 0 else .4) * math.cos(math.pi * j / 5 - math.pi / 2), y + s * (1 if j % 2 == 0 else .4) * math.sin(math.pi * j / 5 - math.pi / 2)) for j in range(10)], fill='#F1D68A')
    d.ellipse((392, 850, 632, 1090), fill='#F1D68A')
    d.ellipse((410, 815, 614, 1019), fill='#1B2A62')
    d.polygon([(512, 860), (575, 1060), (449, 1060)], fill='#0B1030')
    d.ellipse((490, 830, 534, 880), fill='#0B1030')
    d.rectangle((0, 1120, B, H), fill='#0B1030')
    d.text((B / 2, 1165), 'DIE', font=schrift('Cinzel', 56, 600), fill='#F1D68A', anchor='mt')
    d.text((B / 2, 1238), 'ZAUBERFLÖTE', font=passend('ZAUBERFLÖTE', 'Cinzel', 860, 700), fill='#F1D68A', anchor='mt')
    d.text((B / 2, 1395), 'Oper von Wolfgang Amadeus Mozart', font=schrift('Cinzel', 36, 500), fill='#D9DDF0', anchor='ms')
    return b


def stadtlauf():
    b, d = blatt('#DD5B27')
    for i in range(9):
        x = -500 + i * 170
        d.line((x, H + 40, x + 980, 330), fill='#F4E9DA' if i % 4 else '#F0B13C', width=12)
    d.polygon([(0, 0), (B, 0), (B, 430), (0, 650)], fill='#1D2B3A')
    t = Image.new('RGBA', (B, 700))  # mit der Kante ansteigend und nach rechts geneigt
    ImageDraw.Draw(t).text((B / 2, 350), 'STADTLAUF', font=passend('STADTLAUF', 'Oswald', 860, 700), fill='#F4E9DA', anchor='mm')
    t = t.transform(t.size, Image.AFFINE, (1, .20, -70, .215, 1, -110), Image.BICUBIC)
    b.paste(t, (0, -60), t)
    d.ellipse((610, 610, 710, 710), fill='#1D2B3A')  # Läufer
    d.line([(640, 720), (560, 900), (680, 1010), (600, 1180)], fill='#1D2B3A', width=62, joint='curve')
    d.line([(560, 900), (440, 1010), (300, 990)], fill='#1D2B3A', width=58, joint='curve')
    d.line([(632, 760), (750, 850), (850, 790)], fill='#1D2B3A', width=42, joint='curve')
    d.line([(620, 760), (490, 790), (450, 900)], fill='#1D2B3A', width=42, joint='curve')
    d.rectangle((0, 1270, B, H), fill='#F4E9DA')
    d.text((60, 1358), '5 · 10 · 21 km', font=schrift('Oswald', 92, 700), fill='#DD5B27', anchor='lm')
    d.text((B - 60, 1358), 'jetzt anmelden', font=schrift('Oswald', 48, 500), fill='#1D2B3A', anchor='rm')
    return b


def bild(name, x, y, breit, hoch, zoom=1.):
    """Ausschnitt einer Aufnahme um die Stelle x, y (Anteile), auf breit × hoch gebracht"""
    i = Image.open(f'{BILDER}/{name}.png').convert('RGB')
    w = min(i.width, i.height * breit / hoch) / zoom
    h = w * hoch / breit
    l, o = min(max(x * i.width - w / 2, 0), i.width - w), min(max(y * i.height - h / 2, 0), i.height - h)
    return i.resize((breit, hoch), Image.LANCZOS, (l, o, l + w, o + h))


def ausstellung():
    b, d = blatt('#EDEAE3')
    foto = ImageOps.autocontrast(ImageOps.grayscale(bild('rathausplatz', .5, .42, 864, 900)), 1)
    b.paste(ImageOps.colorize(foto, '#14161A', '#F4F1EA'), (80, 80))
    d.text((80, 1040), 'Licht und Stein', font=passend('Licht und Stein', 'JosefinSans', 864, 300), fill='#1A1C20')
    d.text((80, 1218), 'Fotografien aus der Altstadt', font=schrift('JosefinSans', 50, 400), fill='#1A1C20')
    d.line((80, 1310, 944, 1310), fill='#1A1C20', width=3)
    d.text((80, 1335), 'Ausstellung · Dienstag bis Sonntag, 10–17 Uhr', font=schrift('JosefinSans', 38, 400), fill='#55585E')
    return b


def jazz():
    b, d = blatt('#EFE6D2')
    s, bunt = B // 4, ['#C93A2B', '#E3A92E', '#22506B', '#1C1B1E', '#EFE6D2', '#7FA7A0']
    r = random.Random(12)
    for j in range(4):
        for i in range(4):
            x, y, f, g = i * s, j * s, *r.sample(bunt, 2)
            d.rectangle((x, y, x + s, y + s), fill=f)
            art = r.randrange(4)
            if art == 0:
                d.ellipse((x + 18, y + 18, x + s - 18, y + s - 18), fill=g)
            elif art == 1:
                w = r.randrange(4)
                ex, ey = x + s * (w in (1, 2)), y + s * (w in (2, 3))
                d.pieslice((ex - s, ey - s, ex + s, ey + s), 90 * w, 90 * w + 90, fill=g)
            elif art == 2:
                for k in range(4):
                    d.rectangle((x, y + k * s / 4, x + s, y + k * s / 4 + s / 8), fill=g)
            else:
                d.polygon([(x, y), (x + s, y), (x, y + s)], fill=g)
    d.rectangle((0, 1024, B, H), fill='#1C1B1E')
    d.text((60, 1322), 'JAZZ', font=passend('JAZZ', 'BebasNeue-Regular', 500), fill='#EFE6D2', anchor='ls')
    d.text((620, 1322), 'im Hof', font=schrift('BebasNeue-Regular', 150), fill='#E3A92E', anchor='ls')
    d.text((62, 1404), 'Quartett · Donnerstag, 19 Uhr', font=schrift('Montserrat', 38, 600), fill='#7FA7A0', anchor='ls')
    return b


def kino():
    b, d = blatt(verlauf((0, '#0C0F1C'), (1, '#1B2036')))
    r = random.Random(3)
    for _ in range(240):
        x, y, s = r.uniform(0, B), r.uniform(0, 760), r.uniform(1, 3.4)
        d.ellipse((x - s, y - s, x + s, y + s), fill=(255, 255, 240, r.randint(90, 255)))
    d.polygon([(B / 2 - 14, 1230), (B / 2 + 14, 1230), (B + 40, 300), (-40, 300)], fill=(250, 226, 150, 60))
    d.polygon([(B / 2 - 10, 1230), (B / 2 + 10, 1230), (B - 90, 300), (90, 300)], fill=(250, 226, 150, 90))
    d.rectangle((90, 210, B - 90, 800), fill='#F6E7B6')
    d.text((B / 2, 505), 'KINO', font=passend('KINO', 'BebasNeue-Regular', 690), fill='#1B2036', anchor='mm')
    d.rounded_rectangle((420, 1200, 604, 1300), 14, fill='#C0392F')
    for x in (450, 574):
        d.ellipse((x - 58, 1090, x + 58, 1206), fill='#C0392F')
        d.ellipse((x - 20, 1128, x + 20, 1168), fill='#1B2036')
    d.text((B / 2, 1335), 'unter Sternen', font=schrift('Lobster-Regular', 92), fill='#F6E7B6', anchor='mm')
    d.text((B / 2, 1410), 'täglich bei Einbruch der Dunkelheit', font=schrift('Montserrat', 32, 500), fill='#B9BFD6', anchor='mm')
    return b


def faust():
    b, d = blatt('#141214')
    p = []
    for k in range(60):
        w = 2 * math.pi * k / 60
        r_ = 330 + 60 * math.sin(3 * w + .6) + 34 * math.sin(7 * w)
        p.append((560 + r_ * math.cos(w), 760 + (r_ * 1.35 + (210 if math.sin(w) < 0 else 0) * abs(math.sin(w)) ** 6) * math.sin(w)))
    d.polygon(p, fill='#B3261E')
    for i, z in enumerate('FAUST'):
        d.text((90 + (i % 2) * 330, 60 + i * 238), z, font=schrift('AbrilFatface-Regular', 330), fill='#EDE6DA')
    d.text((B - 60, H - 120), 'Der Tragödie erster Teil', font=schrift('PlayfairDisplay', 42, 500), fill='#EDE6DA', anchor='ra')
    d.text((B - 60, H - 185), 'Johann Wolfgang Goethe', font=schrift('PlayfairDisplay', 42, 700), fill='#EDE6DA', anchor='ra')
    return b


def buecher():
    b, d = blatt('#BFD6C9')
    r, y = random.Random(8), 1210
    for i in range(9):
        w, h = r.randint(480, 700), r.randint(54, 88)
        x, f = B / 2 - w / 2 + r.randint(-60, 60), ['#B4432F', '#2D4F63', '#E0AC45', '#6B3F5B', '#F0E7D6', '#3F6B54'][i % 6]
        d.rounded_rectangle((x, y - h, x + w, y), 8, fill=f)
        d.rectangle((x + w - 26, y - h + 7, x + w, y - 7), fill='#F7F1E4')
        for q in (.12, .18, .74):
            d.rectangle((x + w * q, y - h, x + w * q + 7, y), fill=(255, 255, 255, 90))
        y -= h
    d.text((B / 2, 100), 'Bücherfest', font=passend('Bücherfest', 'PlayfairDisplay', 860, 800), fill='#22333B', anchor='mt')
    d.text((B / 2, 330), 'Lesungen für Groß und Klein', font=schrift('PlayfairDisplay', 58, 500), fill='#22333B', anchor='mt')
    d.rectangle((0, 1210, B, H), fill='#22333B')
    d.text((B / 2, 1330), 'Samstag und Sonntag, 11 bis 18 Uhr', font=schrift('Montserrat', 44, 500), fill='#F0E7D6', anchor='mm')
    return b


def radlnacht():
    b, d = blatt(verlauf((0, '#1A1033'), (1, '#3B1C5A')))
    x, y = 620, 900
    for r_, w, f in ((560, 26, '#F25C8A'), (520, 6, '#F9C6D8'), (70, 14, '#F9C6D8')):
        d.ellipse((x - r_, y - r_, x + r_, y + r_), outline=f, width=w)
    for k in range(36):
        a = 2 * math.pi * k / 36
        c = a + (.35 if k % 2 else -.35)
        d.line((x + 66 * math.cos(c), y + 66 * math.sin(c), x + 520 * math.cos(a), y + 520 * math.sin(a)), fill='#F9C6D8', width=3)
    leuchten(b, [(x + 545 * math.cos(k / 20), y + 545 * math.sin(k / 20), 16, '#7A2450') for k in range(126)], 30)
    d = ImageDraw.Draw(b, 'RGBA')
    d.text((60, 70), 'RADL', font=passend('RADL', 'BebasNeue-Regular', 620), fill='#FFE9F1')
    d.text((60, 400), 'NACHT', font=passend('NACHT', 'BebasNeue-Regular', 620), fill='#F25C8A')
    d.text((60, 1330), 'Die Straße gehört dir', font=schrift('Lobster-Regular', 76), fill='#FFE9F1')
    return b


def fuehrung():
    b, d = blatt('#22303A')
    b.paste(bild('ulrich', .5, .45, B, 1090), (0, 0))
    d.rectangle((0, 1090, B, H), fill='#7A2E22')
    d.rectangle((0, 1090, B, 1100), fill='#D9A441')
    d.text((60, 1130), 'Auf den Spuren', font=schrift('PlayfairDisplay', 92, 700), fill='#F4E8D2')
    d.text((60, 1228), 'der Renaissance', font=schrift('PlayfairDisplay', 92, 700), fill='#F4E8D2')
    d.text((60, 1395), 'Stadtführung · täglich 14 Uhr', font=schrift('Montserrat', 42, 600), fill='#D9A441', anchor='ls')
    return b


def orgel():
    b, d = blatt('#2B1A17')
    n = 17
    for k in range(n):
        x, w = 40 + k * (B - 80) / n, (B - 80) / n - 10
        oben = 190 + 330 * (abs(k - n // 2) / (n // 2)) ** .8
        for i in range(int(w)):  # runde Pfeifen
            q = math.sin(math.pi * (i + .5) / w) ** .7 * (.75 + .25 * math.cos(math.pi * i / w))
            d.line((x + i, oben, x + i, 990), fill=(int(60 + 170 * q), int(40 + 130 * q), int(24 + 62 * q)))
        d.polygon([(x + 4, 905), (x + w / 2, 850), (x + w - 4, 905), (x + w / 2, 925)], fill='#1A0F0D')
    d.rectangle((0, 985, B, 1010), fill='#D9B26A')
    d.text((B / 2, 1050), 'Orgelsommer', font=passend('Orgelsommer', 'PlayfairDisplay', 880, 700), fill='#F1E2C4', anchor='mt')
    d.text((B / 2, 1262), 'Konzerte bei Kerzenlicht', font=schrift('PlayfairDisplay', 56, 400), fill='#D9B26A', anchor='mt')
    d.text((B / 2, 1390), 'sonntags, 18 Uhr', font=schrift('Montserrat', 40, 500), fill='#F1E2C4', anchor='ms')
    return b


def toepfer():
    b, d = blatt('#C46A3F')

    def vase(x, fuss, profil, farbe, band):
        l = [(x - r_, fuss - z) for z, r_ in profil]
        d.polygon(l + [(x + r_, fuss - z) for z, r_ in profil[::-1]], fill=farbe)
        for z0, z1 in band:
            r0, r1 = (np.interp(z, [p[0] for p in profil], [p[1] for p in profil]) for z in (z0, z1))
            d.polygon([(x - r0, fuss - z0), (x + r0, fuss - z0), (x + r1, fuss - z1), (x - r1, fuss - z1)], fill='#7C3420')

    def form(hoch, *r_):
        z = np.linspace(0, 1, 40)
        return [(hoch * a, float(np.interp(a, np.linspace(0, 1, len(r_)), r_)) if len(r_) < 3 else float(np.polyval(np.polyfit(np.linspace(0, 1, len(r_)), r_, len(r_) - 1), a))) for a in z]
    d.rectangle((0, 1130, B, H), fill='#F1E1C6')
    vase(290, 1140, form(560, 90, 190, 185, 90, 105), '#F1E1C6', ((300, 330), (350, 365)))
    vase(610, 1140, form(400, 100, 175, 160, 150), '#2F4B52', ((120, 150),))
    vase(850, 1140, form(640, 70, 110, 100, 60, 80), '#E2A64A', ((400, 420), (440, 480)))
    d.text((B / 2, 80), 'Töpfermarkt', font=passend('Töpfermarkt', 'Lobster-Regular', 880), fill='#F1E1C6', anchor='mt')
    d.text((B / 2, 1235), 'Handwerk aus der Region', font=schrift('Montserrat', 54, 600), fill='#7C3420', anchor='mm')
    d.text((B / 2, 1340), 'erstes Wochenende im Herbst', font=schrift('Montserrat', 42, 500), fill='#7C3420', anchor='mm')
    return b


def tanz():
    b, d = blatt('#F3EDE2')
    a = np.full((H, B, 3), [243, 237, 226], float) / 255
    y, x = np.mgrid[:H, :B]
    for i, (mx, my, r0, f) in enumerate(((330, 520, 300, (.90, .28, .24)), (640, 430, 260, (.16, .42, .62)), (700, 760, 330, (.95, .70, .20)), (360, 860, 270, (.20, .56, .42)))):
        w = np.arctan2(y - my, x - mx)
        r_ = np.hypot(x - mx, y - my)
        rand = r0 * (1 + .22 * np.sin(3 * w + i) + .10 * np.sin(5 * w + 2 * i))
        m = np.clip((rand - r_) / 3, 0, 1)[..., None] * (.55 + .45 * (np.sin(r_ / 17 + 3 * w) > 0)[..., None])
        a = a * (1 - m) + a * np.array(f) * m
    b = Image.fromarray((a * 255).round().astype(np.uint8))
    d = ImageDraw.Draw(b)
    d.text((60, 1130), 'Tanz im Park', font=passend('Tanz im Park', 'Montserrat', 900, 800), fill='#1D2430')
    d.text((62, 1300), 'Musik, Decken, Limonade', font=schrift('Montserrat', 48, 500), fill='#1D2430')
    d.text((62, 1368), 'mittwochs ab 18 Uhr', font=schrift('Montserrat', 40, 500), fill='#B8352A')
    return b


def aushang():
    b, d = blatt('#F5F4EF')
    dunkel = '#26282B'
    d.rectangle((0, 0, B, 128), fill=dunkel)  # Zettel am Briefkasten
    d.text((40, 64), 'Leerung', font=schrift('Montserrat', 84, 700), fill='#F5F4EF', anchor='lm')
    for i, (tag, zeit) in enumerate((('Montag – Freitag', '9:00   17:30'), ('Samstag', '12:15'), ('Sonn- und Feiertag', '–'))):
        y = 215 + i * 124
        d.text((40, y), tag, font=schrift('Montserrat', 56, 500), fill=dunkel, anchor='lm')
        d.text((B - 40, y), zeit, font=schrift('Montserrat', 60, 700), fill=dunkel, anchor='rm')
        d.line((40, y + 62, B - 40, y + 62), fill='#A9A9A4', width=3)
    d.text((40, 640), 'Bitte keine Pakete einwerfen', font=schrift('Montserrat', 42, 400), fill='#6A6C6E', anchor='lm')
    o = H // 2  # Fahrplan
    d.rectangle((0, o, B, o + 96), fill='#1F5E46')
    d.text((40, o + 48), 'Abfahrt', font=schrift('Montserrat', 58, 700), fill='#F5F4EF', anchor='lm')
    d.text((B - 40, o + 48), 'Montag – Freitag', font=schrift('Montserrat', 38, 500), fill='#F5F4EF', anchor='rm')
    r = random.Random(2)
    for i, stunde in enumerate(range(5, 24)):
        y = o + 110 + i * 32
        if i % 2:
            d.rectangle((0, y, B, y + 32), fill='#E3E7E1')
        d.text((70, y + 16), str(stunde), font=schrift('Montserrat', 27, 700), fill=dunkel, anchor='mm')
        takt, ab = (5 if 6 <= stunde < 19 else 10 if stunde < 21 else 20), r.randint(0, 4)
        for k, m in enumerate(range(ab, 60, takt)):
            d.text((150 + k * 70, y + 16), f'{m:02d}', font=schrift('Montserrat', 25, 500), fill=dunkel, anchor='mm')
    return b


PLAKATE = [sommernacht, sturm, flohmarkt, zauberfloete, stadtlauf, ausstellung, jazz, kino, faust, buecher, radlnacht, fuehrung, orgel, toepfer, tanz, aushang]

if __name__ == '__main__':
    bogen = Image.new('RGB', (4 * B // 2, 4 * H // 2))
    for i, male in enumerate(PLAKATE):
        bogen.paste(male().resize((B // 2, H // 2), Image.LANCZOS), (i % 4 * B // 2, i // 4 * H // 2))
    bogen.save(f'{ZIEL}/plakate.webp', quality=88, method=6)
    print('plakate.webp', bogen.size)
