# Datschiburg

Open-World-Spiel im Comic-Look, spielt in Augsburg. Bisher ist es ein Third-Person-Prototyp in Godot 4.8. Du läufst über den Rathausplatz, steigst ins Auto und fährst durch die ganze Innenstadt: vom Hauptbahnhof über Königsplatz und Staatstheater zum Dom, den Perlachberg hinunter ins Lechviertel, zur Fuggerei und hinauf nach St. Ulrich.

Unterwegs triffst du auf rund 270 Leute, allein oder in Gruppen, auf Plätzen, an Haltestellen und auf den echten Fußwegen. Durch sie hindurchlaufen kann man nicht. Sie weichen dir, einander und Autos aus und lassen Straßenbahnen vorbei.

Auf den Straßen fahren je nach Gegend bis zu 44 Autos um dich herum. Sie halten sich an Fahrspuren und Einbahnstraßen, gewähren an Kreuzungen Vorfahrt und bremsen für Passanten, Straßenbahnen und dich. Wer sie mit dem eigenen Auto rammt, schiebt sie weg, danach fahren sie weiter. Einsteigen kann man nur in geparkte Autos.

## Starten

1. Godot 4.8 (Standardversion) von https://godotengine.org/download laden.
2. Im Projektmanager auf „Importieren“ gehen und die Datei `project.godot` auswählen.
3. Beim ersten Öffnen kurz warten, bis die Modelle importiert sind, dann F5 drücken.

## Steuerung

| Aktion | Tastatur und Maus | Gamepad |
|---|---|---|
| Bewegen, Gas und Bremse | WASD | linker Stick, im Auto auch Trigger |
| Kamera | Maus | rechter Stick |
| Rennen | Umschalt | linken Stick drücken |
| Springen, Handbremse | Leertaste | A |
| Ein- und Aussteigen | E | Y |
| Auto aufrichten, sonst zurück auf die nächste Straße | R | Zurück |
| Maus freigeben | Esc | Start |
| Bild speichern | F12 | |

## Was echt ist und was geschätzt

Das Spielgebiet misst 1,6 × 1,6 km. Rundherum stehen noch 900 m weit Häuser, die man nur sieht.

| | Stand |
|---|---|
| Gelände | echt, aus dem amtlichen Höhenmodell mit einem Messpunkt je Meter; Baugruben sind zugeschüttet, Kanalbetten nachgezogen |
| Häuser | Grundriss, Höhe und Dachform echt, 11.902 amtliche Gebäude |
| Fassaden von 469 Häusern und der Fuggerei | Farbe, Geschosse, Fensterachsen, Giebel und Erker von Fotos abgelesen; die Fotos sind von 2002 bis 2022, ein neuer Anstrich kann fehlen |
| Fassaden aller anderen Häuser | geschätzt, die Anteile stammen aus den abgelesenen |
| Straßen, Plätze, Gleise, Haltestellen, Bäume, Laternen, Läden, Mauern, Stege, Kanäle | aus OpenStreetMap; Breiten sind geschätzt, wo sie dort fehlen |
| Dom | Baukörper aus dem amtlichen 3D-Modell; Türme, Portale, Pfeiler und Fenster von Hand nach freien Fotos |
| Augustus-, Merkur- und Herkulesbrunnen | von Hand modelliert nach freien Fotos; alle Figuren sind bekleidet, statt der Kinderfiguren gibt es nur Delfine und Gänse |
| Rathaus, St. Ulrich und Afra mit der evangelischen Ulrichskirche | Grundriss, Dächer und Höhen nach den amtlichen Daten, Einzelheiten nach freien Fotos; die Südseite des Rathauses ist unten ergänzt, dort fehlt ein Foto |
| Perlachturm und St. Peter am Perlach | Grundriss und Dächer nach den amtlichen Daten, Turmhöhe und Einzelheiten nach freien Fotos; der Turm trägt noch die Haube, die seit Juli 2025 zur Sanierung abgenommen ist |
| Fahrbahnmarkierungen | Zahl der Fahrstreifen, Radstreifen, Abbiegepfeile und Überwege aus OpenStreetMap; wo genau die Linien liegen, ist aus der Breite der Fahrbahn berechnet |
| Oberleitung | hängt über den echten Gleisen; wo Masten stehen und wo Drähte an Hauswänden hängen, ist hergeleitet |
| Bänke, Papierkörbe, Fahrradständer, Poller, Litfaßsäulen, Wartehäuschen, Briefkästen | Standorte aus OpenStreetMap; nur jede vierte Bank hat dort eine Blickrichtung, bei den übrigen ist sie aus Hauswand, Rasen und Wegen geschlossen; die Räder an den Ständern sind erfunden |
| Verkehr | Straßen, Einbahnstraßen und Tempolimits aus OpenStreetMap; Fahrspuren und Vorfahrt sind daraus abgeleitet, Ampeln gibt es nicht, enge Straßen führen im Spiel nur in eine Richtung |
| Autos | acht frei erfundene Modelle und ein Taxi, alle fahrbar |
| Passanten | erfunden; sie gehen auf den Fußwegen aus OpenStreetMap, zwischen Läden sind es mehr als in Wohnstraßen |

## Häuser und Gelände neu erzeugen

Zum Spielen ist das nicht nötig, alles liegt fertig im Repo. Wer Hausfarben ändert oder die Karte auffrischen will, braucht die Quellen. Sie sind zu groß fürs Repo, zusammen rund 400 MB. Im Projektordner in PowerShell:

```powershell
$amt = "https://download1.bayernwolke.de/a"
foreach ($k in "640_5358", "638_5358", "640_5356", "638_5356") { curl.exe --fail -o "daten/lod2/$k.gml" "$amt/lod2/citygml/$k.gml" }
foreach ($e in 638..641) { foreach ($n in 5357..5360) { curl.exe --fail --create-dirs -o "daten/dgm1/${e}_$n.tif" "$amt/dgm/dgm1/${e}_$n.tif" } }
foreach ($q in "augsburg", "linien", "laeden", "strassenraum") { curl.exe --fail -A "osm-abruf/1.0" --data-urlencode "data@daten/osm/$q.txt" -o "daten/osm/$q.json" https://overpass-api.de/api/interpreter }
```

- **Farben und Bauart eines Hauses:** `daten/fassaden.json` ändern und das Spiel starten. Es baut die Häuser dann neu, auf einem schnellen Rechner in etwa 15 Sekunden. Alle Felder erklärt `daten/lod2/LIESMICH.txt`. Dafür reichen die vier `.gml`-Dateien.
- **Gelände, Straßen, Bäume, Ortsnamen, Minikarte:** `godot --headless --path . --script werkzeuge/gebiet_bauen.gd` und danach `godot --headless --path . --import`. Dauert zusammen gut eine Minute. Nur Fahrspuren, Markierungen, Oberleitung und Straßenmöbel in gut 20 Sekunden: `-- --nur-strassen` an den ersten Befehl anhängen.

## Aufbau

| Ordner | Inhalt |
|---|---|
| `scripts/` | Spiellogik: `main.gd` (Ablauf), `player.gd`, `car.gd`, `camera_rig.gd`, `traffic.gd`, `driver.gd` (Verkehr), `tram.gd`, `passerby.gd`, `walker.gd`, `hud.gd`; Stadt: `city.gd`, `terrain.gd`, `lod2_import.gd`, `barriers.gd`, `tree_mesh.gd`, `road_marks.gd` (Markierungen), `overhead.gd` (Oberleitung), `furniture.gd` (Straßenmöbel) |
| `shaders/` | Comic-Look: Fassaden, Dächer, Boden, Markierungen, Wasser, Laub, Figuren, Tuschelinien, Himmel |
| `daten/` | bekannte Fassaden (`fassaden.json`), Abfragen für OpenStreetMap und Ablage für die amtlichen Dateien |
| `assets/stadt/` | erzeugte Karten, Gelände, Wasser und fertige Häuser |
| `assets/wahrzeichen/`, `assets/requisiten/`, `assets/fahrzeuge/` | Modelle als `.glb`, lassen sich in Blender weiter bearbeiten |
| `werkzeuge/` | `gebiet_bauen.gd` für Gelände und Karten, `strassennetz.gd` für die Fahrspuren, `strassenraum.gd`, `oberleitung.gd` und `moebel.gd` für alles, was auf, über und neben der Straße ist, Python-Skripte für die Wahrzeichen (`wahrzeichen.py` ruft `rathaus.py`, `perlach.py`, `dom.py` und `ulrich.py` auf, gemeinsame Bauteile in `kirche.py`, für Blender `brunnen.py` und `statuen.py`), die Autos (`autos.py`, `blech.py`) und die Straßenmöbel (`moebel.py`), Selbsttest |

Wahrzeichen, Autos und Straßenmöbel neu erzeugen, bei den ersten beiden einzelne mit Namen dahinter:

    cd werkzeuge
    pip install numpy shapely
    python wahrzeichen.py ../assets/wahrzeichen
    python autos.py ../assets/fahrzeuge
    python moebel.py ../assets/requisiten

Die drei Brunnen entstehen in Blender (gebaut mit 5.3), das dauert etwa anderthalb Minuten. Im Projektordner:

    blender --background --factory-startup --python werkzeuge/brunnen.py -- assets/wahrzeichen

Danach immer `godot --headless --path . --import`.

Selbsttest und Vergleichsbilder:

    godot --path . -- --test --bilder=.bilder
    godot --path . -- --fotos --bilder=.bilder
    godot --path . -- --fotos --autos --bilder=.bilder

Unter Windows dafür die Konsolen-Variante von Godot nehmen (`..._console.exe`). Hinweise für die Arbeit mit Claude Code stehen in `CLAUDE.md`.

## Figuren austauschen

Das Skelett passt zu den kostenlosen Universal Base Characters von Quaternius (https://quaternius.com). Modell und Kleidung stecken in `scripts/figure.gd`.

## Lizenzen und Quellen

| Teil | Lizenz |
|---|---|
| Code, Shader und Werkzeuge | MIT, siehe `LICENSE` |
| Selbst erstellte Modelle (Wahrzeichen, Fahrzeuge, Requisiten, Frisuren) | MIT |
| Kartendaten in `assets/stadt` | © OpenStreetMap-Mitwirkende, ODbL 1.0 (https://www.openstreetmap.org/copyright) |
| Häuser (`assets/stadt/haeuser`), Baukörper des Doms (`werkzeuge/daten/dom.json`, `dom.glb`), des Rathauses (`werkzeuge/rathaus.py`, `rathaus.glb`), des Perlachturms mit St. Peter (`werkzeuge/perlach.py`, `perlachturm.glb`) und der beiden Ulrichskirchen (`werkzeuge/ulrich.py`, `st_ulrich.glb`) und Gelände (`gelaende*.res`, `wasser.res`) aus 3D-Gebäudemodell LoD2, Oberflächenmodell DOM20 und Geländemodell DGM1 | Datenquelle: Bayerische Vermessungsverwaltung – www.geodaten.bayern.de, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/deed.de), für das Spiel verändert |
| Farben und Bauart in `daten/fassaden.json` | abgelesen von freien Fotos aus den Denkmallisten der Wikipedia, der Dateiname auf Wikimedia Commons steht im Feld `bild`; die Fotos selbst sind nicht enthalten |
| Figur und Animationen (`assets/figur/figur.glb`), Körper der Brunnenfiguren | Universal Animation Library von Quaternius, CC0 |

Die Hinweise auf OpenStreetMap und die Vermessungsverwaltung im Spiel müssen sichtbar bleiben. Neue Assets nur aufnehmen, wenn ihre Lizenz die Weitergabe der Dateien erlaubt, und hier eintragen.
