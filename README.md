# Datschiburg

Open-World-Spiel, das Ende Juli in Augsburg spielt. Bisher ist es ein Third-Person-Prototyp in Godot 4.8. Du läufst über den Rathausplatz, steigst ins Auto und fährst durch die ganze Innenstadt: vom Hauptbahnhof über Königsplatz und Staatstheater zum Dom, den Perlachberg hinunter ins Lechviertel, zur Fuggerei und hinauf nach St. Ulrich.

Unterwegs triffst du auf rund 270 Leute, allein oder in Gruppen, auf Plätzen, an Haltestellen und auf den echten Fußwegen. Durch sie hindurchlaufen kann man nicht. Sie weichen dir, einander und Autos aus, warten an roten Ampeln und lassen Straßenbahnen vorbei.

Auf den Straßen fahren je nach Gegend bis zu 44 Autos um dich herum. Sie halten sich an Fahrspuren, Einbahnstraßen und Ampeln, blinken vor dem Abbiegen, gewähren Vorfahrt und bremsen für Passanten, Straßenbahnen und dich. Wer sie mit dem eigenen Auto rammt, schiebt sie weg, danach fahren sie weiter. Einsteigen kann man nur in geparkte Autos.

Am Rathausplatz steht ein Taxi. Wer damit anhält, bekommt Fahrgäste, die ihr Ziel nur beim Namen nennen. Ein Navi gibt es nicht, dafür zeigen einem Passanten die Richtung. Wer bei Rot fährt oder etwas rammt, bekommt weniger Trinkgeld und Punkte auf dem Führerschein, bei acht geht es drei Minuten lang nur zu Fuß weiter, oder man kauft den Führerschein für 3 € zurück. Im Taxi beginnt auch eine Geschichte um Zwetschgendatschi und Friedensfest, ihre ersten drei Missionen sind spielbar.

Am Hauptbahnhof fahren Züge nach Fahrplan ein und aus. Sie warten an Signalen, bis ihr Weg frei ist, halten am Bahnsteig und öffnen die Türen, 66 Reisende steigen ein und aus. Güterzüge fahren durch. Wer auf dem Gleis steht, wird angepfiffen, und der Zug bremst. Mitfahren kann man nicht.

Durch die Altstadt fließen fast fünf Kilometer Bäche und Kanäle, jeder in seine echte Richtung. Man kann hineinspringen, sich treiben lassen, gegen die Strömung schwimmen und sich an der Ufermauer wieder hochziehen.

Auf Tastendruck wird es Abend, Nacht und wieder Morgen. Wolken ziehen über die Stadt, die Sonne steht wie Ende Juli, und wenn sie untergeht, gehen Laternen, Fenster, Schaufenster und Scheinwerfer an.

Pflaster, Putz, Ziegel, Laub und Kleidung haben ihre Struktur aus freien Fotos, Glas, Lack und Wasser spiegeln. Kann die Grafikkarte Raytracing, zeigen Fenster, Autos und Kanäle die Häuser gegenüber, die Passanten und dich selbst, sonst nur den Himmel und was gerade im Bild ist. Hinter den Schaufenstern liegen eingerichtete Läden, hinter den Fenstern Wohnungen, und in Autos, Straßenbahnen und Zügen sitzen Leute.

Zu hören sind Motoren, Straßenbahnen, Züge, Schritte, Stimmen, Brunnen und Vögel. Der Perlachturm schlägt nach der Uhr deines Rechners, Dom und St. Ulrich läuten mittags und abends.

## Starten

1. Godot 4.8 (Standardversion) von https://godotengine.org/download laden.
2. Im Projektmanager auf „Importieren“ gehen und die Datei `project.godot` auswählen.
3. Beim ersten Öffnen kurz warten, bis die Modelle importiert sind, dann F5 drücken.

Das Spiel zeichnet mit Forward+ und belegt bei 1600 × 900 rund 2,3 GB Grafikspeicher, ohne Raytracing 1,5 GB. Gemessen ist es bisher nur auf einer RTX 4090, dort braucht ein Bild 3,5 bis 6,2 ms, ohne Raytracing 0,2 bis 0,6 ms weniger.

## Steuerung

| Aktion | Tastatur und Maus | Gamepad |
|---|---|---|
| Bewegen, Gas und Bremse | WASD | linker Stick, im Auto auch Trigger |
| Kamera | Maus | rechter Stick |
| Rennen | Umschalt | linken Stick drücken |
| Springen, sich aus dem Wasser ziehen, Handbremse | Leertaste | A |
| Ein- und Aussteigen, Zwetschgenkiste einladen, Datschi kaufen, Führerschein zurückkaufen | E | Y |
| Nach dem Weg fragen | F | X |
| Misslungene Mission wiederholen | N | B |
| Hupen | H | linken Stick drücken (im Auto) |
| Auto aufrichten, sonst zurück auf die nächste Straße | R | Zurück |
| Ton aus und an | M | |
| Nächste Tageszeit | T | |
| Raytracing aus und an | V | |
| Pausenmenü | Esc | Start |
| Bild speichern | F12 | |

Das Spiel speichert von selbst, sobald sich Missionen, Geld, Führerschein oder Fahrten ändern. Dein Standort und die Autos gehören nicht dazu. „Neues Spiel“ im Pausenmenü beginnt von vorn und hebt den alten Stand als Kopie auf. Unter Windows liegt alles in `%APPDATA%\Godot\app_userdata\Datschiburg`. Um einen alten Stand zurückzuholen, benennst du die Kopie in `spielstand.json` um.

## Was echt ist und was geschätzt

Das Spielgebiet misst 1,6 × 1,6 km. Rundherum stehen noch 900 m weit Häuser, die man nur sieht.

| | Stand |
|---|---|
| Gelände | echt, aus dem amtlichen Höhenmodell mit einem Messpunkt je Meter; Baugruben sind zugeschüttet, Kanalbetten nachgezogen |
| Häuser | Grundriss, Höhe und Dachform echt, 11.854 amtliche Gebäude |
| Dächer | Farbe, Deckung, Gauben und Kamine von 2.452 der 2.506 größeren Häuser im amtlichen Luftbild vom 23. Mai 2026 vermessen; kleine Gauben fehlen zum Teil |
| Fassaden von 772 Häusern und der Fuggerei | Farbe, Geschosse, Fensterachsen, Giebel und Erker von Fotos abgelesen; die Fotos sind von 2002 bis 2026, ein neuer Anstrich kann fehlen |
| Fassaden aller anderen Häuser | geschätzt, die Anteile stammen aus den abgelesenen; bei 820 Häusern ist die Zahl der Geschosse aus OpenStreetMap |
| Straßen, Plätze, Gleise, Haltestellen, Bäume, Laternen, Läden, Mauern, Stege, Kanäle | aus OpenStreetMap; Breiten sind geschätzt, wo sie dort fehlen; ob ein Baum Linde, Ahorn, Platane oder Hainbuche ist, ist ausgelost |
| Bäche und Kanäle | Verlauf und Fließrichtung aus OpenStreetMap, Höhen aus dem amtlichen Höhenmodell; Mauern, Abdeckplatten, Wassertiefe und Tempo der Strömung sind geschätzt |
| Räume hinter den Fenstern, Auslagen, Ladenschilder, Plakate | erfunden: 16 Arten von Läden und acht Zimmer; welcher Laden in einem Haus ist, ist ausgelost |
| Geschichte und ihre Leute, Bäckerei in der Barfüßerstraße, Stand am Stadtmarkt | erfunden; Friedensfest, Stadtmarkt und Zwetschgendatschi gibt es wirklich |
| Oberflächen | Struktur von Pflaster, Putz, Ziegeln, Rinde und so weiter aus freien Fotos anderer Orte, die Farben der Häuser wie oben |
| Himmel und Nacht | Lauf der Sonne für Augsburg Ende Juli berechnet, daraus auch die Farben des Himmels; Wolken, Mond und Sterne sind erfunden; Laternen stehen wie in OpenStreetMap, wie hell sie sind und welche Fenster leuchten, ist geschätzt |
| Dom | Baukörper aus dem amtlichen 3D-Modell; Türme, Portale, Pfeiler und Fenster von Hand nach freien Fotos |
| Augustus-, Merkur- und Herkulesbrunnen | von Hand modelliert nach freien Fotos; alle Figuren sind bekleidet, statt der Kinderfiguren gibt es nur Delfine und Gänse |
| Rathaus, St. Ulrich und Afra mit der evangelischen Ulrichskirche | Grundriss, Dächer und Höhen nach den amtlichen Daten, Einzelheiten nach freien Fotos; die Südseite des Rathauses ist unten ergänzt, dort fehlt ein Foto |
| Perlachturm und St. Peter am Perlach | Grundriss und Dächer nach den amtlichen Daten, Turmhöhe und Einzelheiten nach freien Fotos; der Turm trägt noch die Haube, die seit Juli 2025 zur Sanierung abgenommen ist |
| Zeughaus mit Michaelsgruppe, Schaezlerpalais | Grundriss, Dächer und Höhen nach den amtlichen Daten, Einzelheiten nach freien Fotos; der obere Südgiebel des Zeughauses und die meisten Hofwände des Palais sind ergänzt, dort fehlen Fotos; alle Figuren sind bekleidet |
| Hauptbahnhof mit Bahnsteigdächern | Grundriss und Dächer nach den amtlichen Daten, Einzelheiten nach freien Fotos von 2006 bis 2023, Bahnsteigdächer nach dem Luftbild vom Mai 2026; ein Foto der fertig umgebauten Stadtseite fehlt |
| St. Moritz mit Markthalle, Rotes Tor mit Wassertürmen | Grundriss und Dächer nach den amtlichen Daten, Höhen und Einzelheiten nach freien Fotos; die Hofseite von St. Moritz ist ergänzt, dort fehlt ein Foto; das Rote Tor steht knapp außerhalb des begehbaren Gebiets |
| Fahrbahnmarkierungen | Zahl der Fahrstreifen, Radstreifen, Abbiegepfeile und Überwege aus OpenStreetMap; wo genau die Linien liegen, ist aus der Breite der Fahrbahn berechnet |
| Bahngleise mit Weichen, Bahnsteige, Stützmauer an Gleis 12, Gögginger Brücke | Lage aus OpenStreetMap, Höhen aus dem amtlichen Höhenmodell; wie hoch die Bahnsteige über den Schienen liegen, ist geschätzt; die Unterführung fehlt, auf die mittleren Bahnsteige führen Rampen an den Enden |
| Züge | frei erfundene Fahrzeuge ohne echte Bahngesellschaft; Fahrwege und Signale folgen OpenStreetMap, Fahrplan und Ziele sind ausgedacht |
| Straßenbahnen | Linien, Gleise und Haltestellen aus OpenStreetMap; das Fahrzeug ist frei gestaltet, in den Augsburger Farben, aber ohne Wappen und Werbung |
| Oberleitung der Straßenbahn | hängt über den echten Gleisen; wo Masten stehen und wo Drähte an Hauswänden hängen, ist hergeleitet |
| Bänke, Papierkörbe, Fahrradständer, Poller, Litfaßsäulen, Wartehäuschen, Briefkästen | Standorte aus OpenStreetMap; nur jede vierte Bank hat dort eine Blickrichtung, bei den übrigen ist sie aus Hauswand, Rasen und Wegen geschlossen; die Räder an den Ständern sind erfunden |
| Verkehr | Straßen, Einbahnstraßen und Tempolimits aus OpenStreetMap; Fahrspuren und Vorfahrt sind daraus abgeleitet, enge Straßen führen im Spiel nur in eine Richtung |
| Ampeln | Standorte aus OpenStreetMap; Phasen, Haltlinien und Masten sind daraus abgeleitet, Straßenbahnen haben Vorrang |
| Autos | acht frei erfundene Modelle und ein Taxi, alle fahrbar |
| Passanten | erfunden, zehn Erwachsene von 26 bis 75 Jahren in wechselnder Kleidung; sie gehen auf den Fußwegen aus OpenStreetMap, zwischen Läden sind es mehr als in Wohnstraßen |
| Geräusche | Schlagtöne von Dom, St. Ulrich und Perlachturm echt, Läutezeiten geschätzt; Motoren, Straßenbahn, Wasser und Schwimmen berechnet, Schritte, Stimmen, Vögel, quietschende Reifen und Züge aufgenommen, die Züge an anderen Orten |

## Häuser und Gelände neu erzeugen

Zum Spielen ist das nicht nötig, alles liegt fertig im Repo. Wer Hausfarben ändert oder die Karte auffrischen will, braucht die Quellen. Sie sind zu groß fürs Repo, zusammen rund 400 MB. Im Projektordner in PowerShell:

```powershell
$amt = "https://download1.bayernwolke.de/a"
foreach ($k in "640_5358", "638_5358", "640_5356", "638_5356") { curl.exe --fail -o "daten/lod2/$k.gml" "$amt/lod2/citygml/$k.gml" }
foreach ($e in 638..641) { foreach ($n in 5357..5360) { curl.exe --fail --create-dirs -o "daten/dgm1/${e}_$n.tif" "$amt/dgm/dgm1/${e}_$n.tif" } }
foreach ($q in "augsburg", "linien", "laeden", "strassenraum", "gebaeude", "bahn") { curl.exe --fail -A "osm-abruf/1.0" --data-urlencode "data@daten/osm/$q.txt" -o "daten/osm/$q.json" https://overpass-api.de/api/interpreter }
```

- **Farben und Bauart eines Hauses:** `daten/fassaden.json` ändern und das Spiel starten. Es baut die Häuser dann neu, auf einem schnellen Rechner in etwa 15 Sekunden. Alle Felder erklärt `daten/lod2/LIESMICH.txt`. Dafür reichen die vier `.gml`-Dateien.
- **Dächer neu vermessen:** im Ordner `werkzeuge` `python dachdaten.py` aufrufen, dauert gut drei Minuten. Nötig sind numpy, shapely, die `.gml` und 0,7 GB Luftbild und Höhenmodell, die Befehle dafür stehen oben in der Datei.
- **Bahngleise, Bahnsteige, Signale, Fahrdraht der Bahn:** im Ordner `werkzeuge` `python gleise.py` aufrufen, dauert wenige Sekunden. Danach das Gelände neu bauen, es folgt den Gleisen, und den Bahnhof mit `python wahrzeichen.py ../assets/wahrzeichen hauptbahnhof`, seine Dächer enden an den Bahnsteigkanten.
- **Gelände, Straßen, Bäume, Ortsnamen, Minikarte:** `godot --headless --path . --script werkzeuge/gebiet_bauen.gd` und danach `godot --headless --path . --import`. Dauert zusammen gut eine Minute. Nur Fahrspuren, Ampeln, Markierungen, Oberleitung und Straßenmöbel in knapp 30 Sekunden: `-- --nur-strassen` an den ersten Befehl anhängen. Nur die Ufer der Kanäle in wenigen Sekunden: `-- --nur-ufer`.

## Aufbau

| Ordner | Inhalt |
|---|---|
| `scripts/` | Spiellogik: `main.gd` (Ablauf), `player.gd`, `car.gd`, `camera_rig.gd`, `traffic.gd`, `driver.gd` (Verkehr), `signals.gd`, `signal_lamps.gd` (Ampeln), `tram.gd`, `railway.gd`, `train.gd`, `departures.gd` (Züge, Fahrplan und Anzeigen), `traveller.gd`, `passerby.gd`, `walker.gd`, `figure.gd` (Aussehen der Leute), `sound.gd` (Geräusche), `hud.gd`; Stadt: `city.gd`, `daylight.gd` (Sonne und Himmel), `terrain.gd`, `lod2_import.gd`, `barriers.gd`, `quays.gd` (Ufer), `water.gd` (Strömung), `lamps.gd` (Licht bei Nacht), `reflections.gd` (Spiegelungen mit Raytracing), `tree_mesh.gd`, `lawn.gd` (Grashalme), `road_marks.gd` (Markierungen), `overhead.gd` (Oberleitung), `furniture.gd` (Straßenmöbel), `rails.gd`, `platforms.gd`, `catenary.gd` (Gleise, Bahnsteige und Fahrdraht der Bahn) |
| `shaders/` | Oberflächen: Fassaden mit Räumen dahinter, Dächer, Boden, Markierungen, Wasser, Laub, Rasen, Figuren, Fahrzeuge, Möbel, Wahrzeichen, Himmel; die Fotomaterialien liest `material.gdshaderinc`, die Spiegelungen rechnen `strahlen.glsl`, `strahlen_packen.glsl` und `strahlen_figur.glsl` |
| `daten/` | bekannte Fassaden (`fassaden.json`), Abfragen für OpenStreetMap und Ablage für die amtlichen Dateien |
| `assets/stadt/` | erzeugte Karten, Gelände, Wasser und fertige Häuser |
| `assets/wahrzeichen/`, `assets/requisiten/`, `assets/fahrzeuge/` | Modelle als `.glb`, lassen sich in Blender weiter bearbeiten |
| `assets/material/` | Bildsammlungen für die Shader: Oberflächen, Laub, Wasser, Luft und Wolken, Räume hinter den Fenstern, Ladenschilder, Plakate, Fahrgäste |
| `assets/baeume/`, `assets/schrift/` | Bäume als `.glb`, Schriften mit ihren Lizenztexten |
| `assets/figur/`, `assets/ton/` | Menschen mit Animationen als `.glb` und ihre Bilder, Geräusche |
| `werkzeuge/` | `gebiet_bauen.gd` für Gelände und Karten, `strassennetz.gd` für die Fahrspuren, `ampeln.gd` für die Ampeln, `strassenraum.gd`, `oberleitung.gd` und `moebel.gd` für alles, was auf, über und neben der Straße ist, `gleise.py` für die Bahngleise, `dachdaten.py` für die Dächer, `luft.py` für Luft und Wolken, Python-Skripte für die Wahrzeichen (`wahrzeichen.py` ruft für jeden Bau ein eigenes Skript auf, gemeinsame Bauteile in `kirche.py`, für Blender `brunnen.py`, `michael.py` und `statuen.py`), die Autos (`autos.py`, `blech.py`), die Straßenbahn (`strassenbahn.py`), die Züge (`zuege.py`, Fahrgäste `fahrgaeste.gd`), die Straßenmöbel (`moebel.py`, `requisiten.py`), die Bäume (`baeume.py`), die Menschen (`figurbilder.py`, `figuren.py`), Oberflächen (`material.py`), Läden und Wohnungen (`laeden.py`), Plakate (`plakate.py`) und Geräusche (`toene.py`), Selbsttest |

Wahrzeichen, Fahrzeuge und Straßenmöbel neu erzeugen, bei den ersten beiden einzelne mit Namen dahinter:

    cd werkzeuge
    pip install numpy shapely pillow
    python wahrzeichen.py ../assets/wahrzeichen
    python autos.py ../assets/fahrzeuge
    python strassenbahn.py ../assets/fahrzeuge
    python zuege.py ../assets/fahrzeuge
    python moebel.py ../assets/requisiten
    python requisiten.py ../assets/requisiten

Die drei Brunnen und die Michaelsgruppe am Zeughaus entstehen in Blender (gebaut mit 5.3), das dauert zusammen gut zwei Minuten. Im Projektordner:

    blender --background --factory-startup --python werkzeuge/brunnen.py -- assets/wahrzeichen
    blender --background --factory-startup --python werkzeuge/michael.py -- assets/wahrzeichen

Oberflächen und Laub fügt `python material.py` im Ordner `werkzeuge` zusammen. Fehlende Fotos lädt es selbst nach `daten/material`, rund 600 MB. Bäume und Räume entstehen vorher in Blender. Welche Quellen dafür nötig sind, steht oben in den Dateien:

    blender --background --factory-startup --python werkzeuge/baeume.py -- kronen assets/baeume
    blender --background --factory-startup --python werkzeuge/laeden.py -- <Modelle> <Schuhe> <Schriften> daten/material/raeume

Luft und Wolken für den Himmel rechnet `python luft.py ../assets/material` vor, das dauert knapp eine Minute und braucht keine Fotos.

Auch die Geräusche rechnet Blender aus, weil es OGG-Dateien schreiben kann. Für Schritte, Stimmen, Vögel, quietschende Reifen und Züge gehören die Aufnahmen aus der Lizenztabelle vorher nach `daten/ton`, sonst bleiben diese Dateien, wie sie sind:

    blender --background --factory-startup --python werkzeuge/toene.py -- assets/ton

Danach immer `godot --headless --path . --import`.

Selbsttest und Vergleichsbilder:

    godot --path . -- --test --bilder=.bilder
    godot --path . -- --fotos --bilder=.bilder
    godot --path . -- --fotos --autos --bilder=.bilder
    godot --path . -- --fotos --uhr=16,23.5 --bilder=.bilder
    godot --path . -- --test --nur-figuren --bilder=.bilder

`--uhr` macht die Bilder zu mehreren Uhrzeiten. Der letzte Befehl prüft nur ein Thema, zur Wahl stehen `ampeln`, `figuren`, `haeuser`, `look` (Shader, Materialien, Helligkeit), `himmel` (Tageszeiten und Lampen), `strahlen` (Raytracing), `wasser` (Strömung und Schwimmen), `ufer`, `ton`, `bahnhof`, `zuege`, `moritz` (auch Rotes Tor), `zeughaus` (auch Schaezlerpalais), `taxi`, `missionen`, `punkte` und `menue`. Mit `--audio-driver Dummy` vor `--path` bleibt das Spiel dabei stumm.

Unter Windows dafür die Konsolen-Variante von Godot nehmen (`..._console.exe`). Hinweise für die Arbeit mit Claude Code stehen in `CLAUDE.md`.

## Figuren

`werkzeuge/figuren.py` baut die Menschen in Blender aus dem Ordner `data` von MPFB 2.0.18 (https://extensions.blender.org/add-ons/mpfb/) und den Paketen makehuman_system_assets, hair01, shirts01, pants01, skirts01, dress01, suits01, shoes01 und glasses01 von MakeHuman (https://static.makehumancommunity.org/assets/assetpacks.html):

    blender --background --factory-startup --python werkzeuge/figuren.py -- <MPFB>/data <Pakete> assets/figur

Haut, Haare und Stoffe rechnet vorher `figurbilder.py` aus denselben Daten in zwei Bilder um. Das dauert gut zwei Minuten und ist nur nötig, wenn Stücke dazukommen:

    cd werkzeuge
    python figurbilder.py <MPFB>/data <Pakete>

Hinter den Fenstern der Züge sitzen Bilder dieser Figuren. Nach Änderungen an den Menschen macht sie `godot --path . --script werkzeuge/fahrgaeste.gd` neu, das geht nur mit Fenster.

Welche Köpfe, Oberteile und Hosen zusammenpassen, steht danach in `assets/figur/leute.json`. Kleidung und Farben würfelt `scripts/figure.gd` aus. Wer neue Kleidung aufnimmt, liest vorher die Lizenz im Kopf der `.mhclo`-Datei: Auch in den CC0-Paketen stecken Stücke unter AGPL oder CC BY.

## Lizenzen und Quellen

| Teil | Lizenz |
|---|---|
| Code, Shader und Werkzeuge | MIT, siehe `LICENSE` |
| Selbst erstellte Modelle (Wahrzeichen, Fahrzeuge, Requisiten, Bäume), berechnete Geräusche in `assets/ton`, Wellen, Luft und Wolken (`wasser.png`, `luft_durch.hdr`, `luft_mehrfach.hdr`, `wolken.png` in `assets/material`) | MIT; der Himmel ist nach dem Verfahren von Sébastien Hillaire (2020) selbst programmiert |
| Oberflächen (`assets/material/farbe.webp`, `relief.jpg`) | CC0 von Poly Haven (https://polyhaven.com): plastered_wall, cobblestone_03, rock_tile_floor, concrete_pavement, gravel_stones, gravel_floor_02, beige_wall_002, concrete_wall_008, medieval_red_brick, medieval_blocks_03, cobblestone_floor_08, weathered_planks, brown_leather; CC0 von ambientCG (https://ambientcg.com): Asphalt015, Asphalt027C, RoofingTiles004, RoofingTiles012B, Grass004, Bark001, Bark009, Fabric030, Fabric036, Fabric069, Fabric085 |
| Laub (`assets/material/laub.webp`, `laub_relief.webp`) | gerechnet aus LeafSet002, LeafSet004, LeafSet010 und LeafSet014 von ambientCG, CC0 |
| Läden, Wohnungen und Auslagen (`assets/material/laeden.webp`, `wohnungen.webp`, `auslagen.webp`) | in Blender gerechnet mit 79 Modellen von Poly Haven, CC0, die Namen stehen in `werkzeuge/laeden.py`, und Schuhen von MRT und culturalibre aus dem MakeHuman-Paket shoes01, CC0 |
| Schriften Bebas Neue, Cinzel und Doto (`assets/schrift`) | SIL Open Font License 1.1, die Texte liegen daneben |
| Schriftzüge auf Ladenschildern und Plakaten (`assets/material/schilder.png`, `plakate.webp`) | gesetzt in Abril Fatface, Bebas Neue, Cinzel, Comfortaa, Great Vibes, Josefin Sans, Lobster, Lora, Montserrat, Oswald, Pacifico und Playfair Display von Google Fonts, SIL Open Font License 1.1; alle Läden und Veranstaltungen sind erfunden |
| Kartendaten in `assets/stadt` | © OpenStreetMap-Mitwirkende, ODbL 1.0 (https://www.openstreetmap.org/copyright) |
| Häuser (`assets/stadt/haeuser`), Baukörper von Dom (`werkzeuge/daten/dom.json`), Rathaus, Perlachturm mit St. Peter, beiden Ulrichskirchen, Zeughaus, Schaezlerpalais, Hauptbahnhof, St. Moritz und Rotem Tor (je ein Skript in `werkzeuge` und ein Modell in `assets/wahrzeichen`), Gelände (`gelaende*.res`, `wasser.res`, `ufer.res`) und Höhe der Gleise (`gleise.json`) aus 3D-Gebäudemodell LoD2, Oberflächenmodell DOM20 und Geländemodell DGM1 | Datenquelle: Bayerische Vermessungsverwaltung – www.geodaten.bayern.de, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/deed.de), für das Spiel verändert |
| Dächer (`assets/stadt/daecher.json`, `werkzeuge/daten/gauben_*`) aus Luftbild DOP20 und Oberflächenmodell DOM20, Geschosse, Deckung und Putz teils aus OpenStreetMap | Bayerische Vermessungsverwaltung – www.geodaten.bayern.de, CC BY 4.0, für das Spiel verändert; © OpenStreetMap-Mitwirkende, ODbL 1.0 |
| Farben und Bauart in `daten/fassaden.json` | abgelesen von freien Fotos auf Wikimedia Commons, Panoramax und [Mapillary](https://www.mapillary.com) (die letzten beiden CC BY-SA 4.0), welches Foto es war, steht im Feld `bild`; die Fotos selbst sind nicht enthalten |
| Menschen (`assets/figur`, außer `figur.glb`) und ihre Bilder in den Zügen (`assets/material/fahrgaeste.webp`) | gebaut aus Daten von MakeHuman (MakeHuman-Team, MRT, Namuhekam, spamrakuen), CC0, siehe `assets/figur/LIZENZ-MakeHuman-CC0.txt` |
| Skelett und Animationen (`assets/figur/figur.glb`), Körper der Brunnenfiguren und der Michaelsgruppe | Universal Animation Library von Quaternius, CC0 |
| Schritte (`assets/ton/schritt_*`) | Impact Sounds von Kenney, CC0 (https://kenney.nl/assets/impact-sounds), daraus footstep_concrete, grass, snow und wood |
| Quietschende Reifen (`assets/ton/quietschen.wav`) | „tires_squal_loop“ von Tom Haigh (audible-edge), CC BY 3.0 (https://creativecommons.org/licenses/by/3.0/), https://opengameart.org/content/car-tire-squeal-skid-loop, tiefe Töne herausgefiltert und Lautstärke angepasst |
| Stimmen, Spatzen, Buchfink (`assets/ton`) | CC0 von eguobyte, *ngoomie und Adam Clark, auf Wikimedia Commons: 360703_eguobyte_large-crowd-medium-distance-stereo.wav, House_Sparrow_202279702.wav, Fringilla_coelebs_singing_in_Norfolk,_England.ogg |
| Züge (`assets/ton/zug_rollen.wav`, `zug_lok.wav`, `zug_tueren_*.wav`, `zug_pfiff.wav`) | CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/) von Work With Sounds auf Wikimedia Commons: WWS_TrainStoppingAtTheTrainStation.ogg (Werstas), WWS_Metro.ogg (La Fonderie) und WWS_Signalhorntrainhorn.ogg (Konrad Gutkowski); Ausschnitte, gefiltert, Lautstärke angepasst, die ersten beiden zu Schleifen geschnitten |
| Güterzug und Dieseltriebwagen (`assets/ton/zug_gueter.wav`, `zug_diesel.wav`) | CC0 von felix.blume und Bert76, auf Wikimedia Commons: Train_passing_by_in_the_Wirikuta_Desert_(Mexico,_SLP).wav und Nmbs_class41-departing.ogg |

Die Hinweise auf OpenStreetMap und die Vermessungsverwaltung im Spiel müssen sichtbar bleiben. Neue Assets nur aufnehmen, wenn ihre Lizenz die Weitergabe der Dateien erlaubt, und hier eintragen.
