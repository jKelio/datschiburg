"""Erzeugt die Wahrzeichen: python wahrzeichen.py ../assets/wahrzeichen [rathaus perlachturm dom st_ulrich]
Jedes steht in einem eigenen Skript, gemeinsame Bauteile in kirche.py. Die drei Brunnen baut brunnen.py in Blender."""
import sys
import dom, perlach, rathaus, ulrich
from geo import schreibe_glb

WAHRZEICHEN = {
    'rathaus': (rathaus.rathaus, rathaus.FUSS),
    'perlachturm': (perlach.perlach, perlach.FUSS),
    'dom': (dom.dom, dom.FUSS),
    'st_ulrich': (ulrich.ulrich, ulrich.FUSS),
}

if __name__ == '__main__':
    for name in sys.argv[2:] or WAHRZEICHEN:
        baue, fuss = WAHRZEICHEN[name]
        print(name, schreibe_glb(f'{sys.argv[1]}/{name}.glb', baue(), hoehe=fuss), 'Dreiecke')
