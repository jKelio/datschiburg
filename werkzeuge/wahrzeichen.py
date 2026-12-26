"""Erzeugt die Wahrzeichen: python wahrzeichen.py ../assets/wahrzeichen [Namen aus WAHRZEICHEN]
Jedes steht in einem eigenen Skript, gemeinsame Bauteile in kirche.py. Die drei Brunnen baut brunnen.py, die Michaelsgruppe am
Zeughaus michael.py, beide in Blender."""
import sys
import bahnhof, dom, moritz, perlach, rathaus, rotes_tor, schaezler, ulrich, zeughaus
from geo import schreibe_glb

WAHRZEICHEN = {
    'rathaus': (rathaus.rathaus, rathaus.FUSS),
    'perlachturm': (perlach.perlach, perlach.FUSS),
    'dom': (dom.dom, dom.FUSS),
    'st_ulrich': (ulrich.ulrich, ulrich.FUSS),
    'hauptbahnhof': (bahnhof.hauptbahnhof, bahnhof.FUSS),
    'st_moritz': (moritz.moritz, moritz.FUSS),
    'zeughaus': (zeughaus.zeughaus, zeughaus.FUSS),
    'schaezlerpalais': (schaezler.schaezlerpalais, schaezler.FUSS),
    'rotes_tor': (rotes_tor.rotes_tor, rotes_tor.FUSS),
}

if __name__ == '__main__':
    for name in sys.argv[2:] or WAHRZEICHEN:
        baue, fuss = WAHRZEICHEN[name]
        print(name, schreibe_glb(f'{sys.argv[1]}/{name}.glb', baue(), hoehe=fuss), 'Dreiecke')
