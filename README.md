# Datschiburg

Open-World-Spiel im Comic-Look, spielt in Augsburg. Bisher ist es ein Third-Person-Prototyp in Godot 4.8. Du läufst über den Rathausplatz, steigst ins Auto und fährst die Achse vom Dom über die Maximilianstraße bis St. Ulrich.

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
| Auto aufrichten | R | Zurück |
| Maus freigeben | Esc | Start |
| Bild speichern | F12 | |

## Was echt ist und was geschätzt

| | Stand |
|---|---|
| Grundrisse, Straßen, Plätze, Tramverlauf, Bäume, Laternen | aus einer gerenderten OpenStreetMap-Karte abgelesen, etwa auf einen Meter genau |
| Aufteilung langer Häuserzeilen in einzelne Häuser | teilweise geschätzt |
| Rathaus, Perlachturm mit St. Peter, Brunnen, Dom, St. Ulrich | von Hand modelliert, Dom und St. Ulrich vereinfacht |
| Höhe, Dachform und Farbe der übrigen Häuser | geschätzt, am Rathausplatz nach Fotos |
| Häuser am Horizont | frei erfundene Kulisse |
| Gelände | noch flach, der Perlachberg fehlt |

## Amtliche Häuser einsetzen

Lege die LoD2-Dateien der Bayerischen Vermessungsverwaltung (`.gml`) in `daten/lod2`. Beim Start ersetzt das Spiel dort die geschätzten Häuser durch die echten Höhen und Dachformen. Die Anleitung liegt in dem Ordner. Getestet ist der Import mit einer selbst erzeugten Datei im gleichen Aufbau, nicht mit den Originaldaten.

## Aufbau

| Ordner | Inhalt |
|---|---|
| `scripts/` | Spiellogik: `main.gd` (Ablauf), `player.gd`, `car.gd`, `camera_rig.gd`, `city.gd`, `tram.gd`, `passerby.gd`, `hud.gd`, `lod2_import.gd` |
| `shaders/` | Comic-Look: Fassaden, Dächer, Boden, Figuren, Tuschelinien, Himmel |
| `assets/wahrzeichen/` | Modelle als `.glb`, lassen sich in Blender weiter bearbeiten |
| `werkzeuge/` | Python-Skripte, die Stadt und Modelle erzeugen, und der Selbsttest |

Stadt oder Wahrzeichen neu erzeugen:

    cd werkzeuge
    pip install numpy shapely opencv-python-headless
    python stadt_bauen.py daten ../assets/stadt
    python wahrzeichen.py daten ../assets/wahrzeichen

Selbsttest und Vergleichsbilder:

    godot --path . -- --test --bilder=.bilder
    godot --path . -- --fotos --bilder=.bilder

Unter Windows dafür die Konsolen-Variante von Godot nehmen (`..._console.exe`). Hinweise für die Arbeit mit Claude Code stehen in `CLAUDE.md`.

## Figuren austauschen

Das Skelett passt zu den kostenlosen Universal Base Characters von Quaternius (https://quaternius.com). Modell und Kleidung stecken in `scripts/figure.gd`.

## Lizenzen und Quellen

| Teil | Lizenz |
|---|---|
| Code, Shader und Werkzeuge | MIT, siehe `LICENSE` |
| Selbst erstellte Modelle (Wahrzeichen, Fahrzeuge, Requisiten, Frisuren) | MIT |
| Kartendaten in `werkzeuge/daten` und `assets/stadt` | © OpenStreetMap-Mitwirkende, ODbL 1.0 (https://www.openstreetmap.org/copyright) |
| Figur und Animationen (`assets/figur/figur.glb`) | Universal Animation Library von Quaternius, CC0 |

Der OpenStreetMap-Hinweis im Spiel muss sichtbar bleiben. Neue Assets nur aufnehmen, wenn ihre Lizenz die Weitergabe der Dateien erlaubt, und hier eintragen.
