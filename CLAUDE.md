# Datschiburg: Open-World-Spiel in Godot 4.8

## Ziel

Third-Person-Spiel in offener Welt: zu Fuß und im Auto frei durch die Augsburger Innenstadt. Am wichtigsten ist, dass man die Stadt sofort wiedererkennt. Der Look ist realistisch: Licht, Schatten und Spiegelungen rechnet die Engine, die Oberflächen kommen aus freien Fotos, gezeichnete Linien gibt es nicht. Menschen sollen natürlich wirken. Das Spiel selbst und die Engine sind Open Source. „Datschiburg“ ist Augsburgs Spitzname.

## Befehle

Unter Windows die Konsolen-Variante benutzen (`Godot_v4.8-stable_win64_console.exe`), sonst fehlt die Ausgabe. Sie braucht die normale `.exe` im selben Ordner. Hier heißt sie `godot`.

```
godot --headless --path . --import                  # nach dem Klonen und nach neuen Assets
godot --path . -- --test --bilder=.bilder           # spielt sich selbst durch, Rückgabewert = Anzahl Fehler
godot --path . -- --fotos --bilder=.bilder          # Bilder von 30 festen Standpunkten, mit Rechenzeit
godot --path . -- --fotos --nur=rathausplatz,herkules --bilder=.bilder
godot --path . -- --fotos --uhr=16,20.3,23.5 --bilder=.bilder   # dieselben Bilder zu mehreren Uhrzeiten
godot --path . -- --strahlen=aus    # ohne Raytracing. =bild zeichnet die ganze Stadt mit Strahlen, eine Zahl sind Strahlen je Bildpunkt
godot --path . -- --fotos --autos --bilder=.bilder  # alle Automodelle auf zwei Bögen
godot --path . -- --fotos "--blick=500,1.8,-33,447,3,-28" --bilder=.bilder   # von Ost,Höhe,Nord nach Ost,Höhe,Nord, mehrere mit ;
godot --headless --path . --script werkzeuge/gebiet_bauen.gd   # Gelände, Karten, stadt.json, strassen.json neu, danach --import
godot --headless --path . --script werkzeuge/gebiet_bauen.gd -- --nur-strassen   # nur Fahrspuren, Ampeln, Markierungen, Oberleitung und Möbel, 27 s
godot --headless --path . --script werkzeuge/gebiet_bauen.gd -- --nur-ufer   # nur ufer.res, also Mauern und Bett der Kanäle, 3 s
godot --path . -- --test --nur-strasse --bilder=.bilder   # nur die Prüfungen von Markierungen, Oberleitung und Möbeln, 10 s
godot --path . -- --test --nur-verkehr --bilder=.bilder   # dieselben und die des Verkehrs
godot --path . -- --test --nur-figuren --bilder=.bilder   # nur werkzeuge/pruefung_figuren.gd, ebenso leute, ampeln (45 s), haeuser, look (Shader, Materialien, Helligkeit), himmel, strahlen, wasser, ufer, ton, bahnhof, zuege, moritz und zeughaus
godot --path . -- --fotos --figuren --bilder=.bilder      # Bögen dazu: Figuren, Leute, Gesichter, Spielfigur, Cabrio. Mit --haeuser drei Blicke von oben, mit --ampeln Leuchten, Masten und Kreuzungen (2 min), mit --himmel zwei Orte zu allen Tageszeiten, mit --strahlen drei Orte mit und ohne Raytracing
cd werkzeuge && python wahrzeichen.py ../assets/wahrzeichen [rathaus]   # alle Wahrzeichen außer den Figuren aus Blender, danach --import
cd werkzeuge && python autos.py ../assets/fahrzeuge [kombi]    # die acht Autos, danach --import
cd werkzeuge && python strassenbahn.py ../assets/fahrzeuge    # die Straßenbahn, danach --import
cd werkzeuge && python zuege.py ../assets/fahrzeuge    # die Eisenbahnwagen, danach --import
cd werkzeuge && python moebel.py ../assets/requisiten    # die Straßenmöbel, danach --import. Ebenso requisiten.py: Laterne, Sonnenschirme, Taube
cd werkzeuge && python material.py    # Oberflächen, Laub und Räume, lädt fehlende Fotos nach daten/material (600 MB), danach --import
cd werkzeuge && python luft.py ../assets/material    # Luft und Wolken für den Himmel, 41 s, danach --import. Die Wellen macht material.py --nur-wasser
cd werkzeuge && python plakate.py <Schriften> <Bilder> ../assets/material    # Plakate und Aushänge, danach --import
cd werkzeuge && python gleise.py    # Bahngleise, Bahnsteige, Fahrwege und Gögginger Brücke, danach gebiet_bauen.gd, wahrzeichen.py mit hauptbahnhof und --import
cd werkzeuge && python dachdaten.py    # Dächer neu vermessen, gut 3 min, Quellen im Kopf der Datei
blender --background --factory-startup --python werkzeuge/brunnen.py -- assets/wahrzeichen [augustusbrunnen]   # die drei Brunnen, danach --import
blender --background --factory-startup --python werkzeuge/michael.py -- assets/wahrzeichen   # die Michaelsgruppe am Zeughaus, 1 min, danach --import
blender --background --factory-startup --python werkzeuge/baeume.py -- kronen assets/baeume [linde0]   # die zwölf Bäume, danach --import. Neue Zweige: siehe Kopf der Datei
blender --background --factory-startup --python werkzeuge/laeden.py -- <Modelle> <Schuhe> <Schriften> daten/material/raeume [laden3]   # Läden und Zimmer hinter den Fenstern, danach material.py --nur-raeume
cd werkzeuge && python figurbilder.py <MPFB>/data <Pakete>    # Haut, Haare und Stoffe der Menschen, vor figuren.py, gut 2 min
blender --background --factory-startup --python werkzeuge/figuren.py -- <MPFB>/data <Pakete> assets/figur [mann1]   # die elf Menschen, danach --import
godot --path . --script werkzeuge/fahrgaeste.gd   # Fahrgäste für die Zugfenster, nach Änderungen an den Menschen, nicht mit --headless, danach --import
blender --background --factory-startup --python werkzeuge/toene.py -- assets/ton [dom]   # die Geräusche, Aufnahmen vorher nach daten/ton, danach --import
```

Eine Änderung ist fertig, wenn `--test` „alles in Ordnung“ meldet und du die Bilder in `.bilder/` angesehen hast. `rathausplatz` und `herkules` sind die wichtigsten Ansichten. Neue Spielmechanik bekommt eine Prüfung in `werkzeuge/selbsttest.gd` oder in der `pruefung_<thema>.gd` ihres Themas (`THEMES`), neue Orte einen Eintrag in `VIEWS`. Mit `--audio-driver Dummy` vor `--path` läuft alles stumm.

## Koordinaten

- Spiel: x = Osten, y = oben, z = Süden, 1 Einheit = 1 Meter. Ursprung ist der Rathausplatz (48.36895 N, 10.898 O).
- Python-Werkzeuge, alle JSON-Daten, `VIEWS` und `--blick`: Osten, Norden (Nord = -z). `geo.py` rechnet beim Export um, `gebiet_bauen.gd` erst beim Schreiben, intern arbeitet es mit Spielkoordinaten. Höhen in `VIEWS` zählen ab dem Boden.
- Höhe 0 ist der Rathausplatz, 486,5 m über Normalhöhennull (`Terrain.SEA`). Spielgebiet ist `City.AREA`.
- UTM32 in Spielkoordinaten: `Lod2Import.to_local`, mit Drehung für die Meridiankonvergenz.
- Vorne ist immer -Z.

## Aufbau

- `scripts/main.gd` steuert den Ablauf, `city.gd` baut die Welt, `daylight.gd` setzt Sonne, Himmel und Luft, `car.gd` / `player.gd` / `camera_rig.gd` die Steuerung, `tram.gd`, `crowd.gd` und `pigeons.gd` das Leben in der Stadt, `hud.gd` Minikarte und Ortsnamen.
- Spiel: `taxi.gd` (Fahrgäste, Ziele ohne Markierung, Preis und Trinkgeld, Fragen nach dem Weg), `missions.gd` (die Geschichte: Missionen, Dialoge, Datschi und Zwetschgenkiste), `licence.gd` (Punkte für Rot und Unfälle, Entzug, Rückkauf, Verfall), `pause_menu.gd` (Esc), `savegame.gd` (Spielstand in `user://spielstand.json`, nur bei einem gewöhnlichen Start, nicht bei `--test`, `--fotos` oder `--script`. Er liest nur seine `VERSION`: Wer das Format ändert, zählt hoch und rechnet ältere Stände um). Ihre Prüfungen: `--nur-taxi`, `--nur-missionen`, `--nur-punkte`, `--nur-menue` und `--nur-spielstand`.
- Oberflächen: `material.py` packt Fotomaterialien als Schichten in `assets/material/farbe.webp` und `relief.jpg`. Shader holen sie mit `stoff(Meter auf der Fläche, PUTZ)` aus `material.gdshaderinc`. Das Foto bringt nur die Struktur, die Farbe kommt aus den Ecken des Netzes. Angemeldet sind alle Bildsammlungen in `project.godot` unter `[shader_globals]`.
- Himmel und Tageszeiten: `daylight.gd` rechnet Sonne, Mond, Dunst und Helligkeit zu jeder Uhrzeit (`TIMES`, Taste T), `himmel.gdshader` zeichnet Luft und Wolken aus den Tabellen von `luft.py`. `lamps.gd` stellt Laternen, Strahler und Scheinwerfer auf.
- Raytracing: `reflections.gd` sammelt beim Start alle Netze ein, `strahlen_packen.glsl` packt sie auf der Grafikkarte um. Vor dem Zeichnen verfolgt `strahlen.glsl` je Bildpunkt die Spiegelstrahlen, und die Materialien holen das Ergebnis mit `spiegelbild()` als `RADIANCE`. Die nächsten 25 Menschen verformt `strahlen_figur.glsl`. Kann die Grafikkarte kein Ray Query, bleibt es bei Godots Spiegelung im Bildraum. Taste V schaltet um.
- Räume hinter den Fenstern: `laeden.py` richtet in Blender 16 Läden mit Auslagen und acht Zimmer ein, `material.py` fügt die Bilder zusammen, `fassade.gdshader` rechnet den Blick hinein.
- `terrain.gd` liefert Bodennetz, Kollision und die Höhe an jeder Stelle: `Terrain.height` für den Boden, `Terrain.walk` für Passanten, die auch über Stege und Treppen gehen. Alles, was auf dem Boden steht, holt sich seine Höhe dort.
- `lod2_import.gd` baut aus den amtlichen Kacheln fertige Häuser und legt sie in `assets/stadt/haeuser` ab. Diese Dateien gehören ins Repo, die `.gml` nicht. Fehlen die `.gml`, benutzt das Spiel die abgelegten Häuser. Beide Fälle prüfen.
- Dächer: `dachdaten.py` misst im Luftbild Farbe und Deckung jeder Dachfläche, `gaubennetz.py` sucht Gauben und Kamine, `luftbild.py` liest die Kacheln. Geschosse, Deckung und Putz kommen teils aus OpenStreetMap. Alles steht in `assets/stadt/daecher.json`, das Format oben in `dachdaten.py`. Es gilt Foto vor OpenStreetMap vor Messung vor Schätzung.
- `barriers.gd` stellt Mauern, Hecken, Zäune und Stege auf, `quays.gd` baut die Ufer der Kanäle. `baeume.py` lässt je drei Linden, Ahorne, Platanen und Hainbuchen wachsen, `tree_mesh.gd` macht daraus Netze mit Detailstufen. `lawn.gd` setzt Grashalme rund um die Kamera.
- Wasser: `gebiet_bauen.gd` übergibt die Läufe in Fließrichtung an `Quays.bake`, das Strömung, Tiefe und Schaum in die Ecken des Wasserspiegels schreibt. `Water.at` (Physik) und `wasser.gdshader` (Bild) lesen dieselben Zahlen. Schwimmen und Hochziehen stehen in `player.gd`, `Car._float` lässt Autos treiben.
- `werkzeuge/gebiet_bauen.gd` erzeugt aus DGM1, LoD2 und OpenStreetMap alles Übrige in `assets/stadt`. Die Quellen in `daten/` liegen nicht im Repo, Download siehe README.
- Wahrzeichen: `wahrzeichen.py` ruft je Bau ein Skript auf: `rathaus.py`, `perlach.py` (Perlachturm, St. Peter, Stützmauer und Treppe), `ulrich.py` (beide Ulrichskirchen), `dom.py`, `zeughaus.py`, `schaezler.py` (Schaezlerpalais mit Rokokogarten), `bahnhof.py` (mit Vorhalle und Bahnsteigdächern), `moritz.py` (St. Moritz mit Markthalle) und `rotes_tor.py` (mit Stadtmauer, beiden Wassertürmen und Kastenturm). Das Achsenkreuz jedes Baus steht oben im Skript. Beim Dom kommt der Baukörper aus dem amtlichen Auszug `werkzeuge/daten/dom.json`, bei den anderen stehen die amtlichen Maße im Skript. Gemeinsame Bauteile liegen in `kirche.py`. `brunnen.py` und `michael.py` (Michaelsgruppe am Zeughaus) laufen in Blender, mit dem Figurenbaukasten `statuen.py`. `City._landmark` stellt alles auf, die Brunnen nach dem Gelände, die anderen bringen ihre Höhe mit (`FUSS`). Knoten mit der Endung `_fein` sieht man bis 70 m, sie haben weder Schatten noch Kollision, `_figuren` hat keine Kollision.
- Passanten: `crowd.gd` stellt sie auf (`PLACES`, `STOPS`, `WALKERS`), bewegt sie und weiß, wer oder was im Weg ist. `passerby.gd` entscheidet und weicht aus, `walker.gd` folgt den Fußwegen.
- Verkehr: `werkzeuge/strassennetz.gd` leitet aus OpenStreetMap die Fahrspuren ab (`strassen.json`, je Zeile Tempo, Rang, Kreuzung, Anschlüsse, Punkte) und lässt weg, wo kein Auto durchpasst oder das Gelände schief liegt. `traffic.gd` setzt Autos in die Umgebung und regelt die Kreuzungen (`may_cross`), `driver.gd` ist das einzelne Auto: ein `Car`, das eingefroren auf der Spur geführt wird. Kurz bevor das Auto des Spielers es trifft, übernimmt die Physik (`crash`).
- Ampeln: `werkzeuge/ampeln.gd` macht aus den Ampeln in OpenStreetMap Anlagen mit Zufahrten, Überwegen, Phasen und Masten (`ampeln.json`, Format oben in der Datei). `signals.gd` schaltet nach Bedarf und hält Bahnen den Weg frei, `signal_lamps.gd` zeigt die Lichter. Autos halten nach `Driver._way_to_red`, Passanten nach `Signals.barrier`. Vor Kreuzungen mit Pfeilen hat jeder Fahrstreifen eine eigene Spur (`Lane.aim`: Richtung einer reinen Abbiegespur).
- Straßenraum: `strassenraum.gd` läuft nach `strassennetz.gd`, leitet aus den Querschnitten die Fahrbahnmarkierungen ab und ruft `moebel.gd` (Bänke, Papierkörbe, Räder, Poller und so weiter aus `daten/osm/strassenraum.json`) und `oberleitung.gd` (Fahrdraht, Spanndrähte, Masten) auf. Alles steht in `assets/stadt/strassenraum.json`, das Format oben in `strassenraum.gd`. Im Spiel stellen es `road_marks.gd`, `overhead.gd` und `furniture.gd` dar. Die Modelle der Möbel baut `moebel.py`, Laterne, Sonnenschirme und Taube `requisiten.py`.
- Straßenbahn: `strassenbahn.py` baut Kopf, Mittelteil und Heck mit Innenraum, `tram.json` sagt, wo Leute sitzen und stehen und wo die Zielanzeige hängt. `tram.gd` setzt den Zug zusammen, `faltenbalg.gdshader` biegt die Bälge dazwischen.
- Eisenbahn: `gleise.py` leitet aus `daten/osm/bahn.json` und dem Höhenmodell Gleise, Weichen, Bahnsteige, Fahrdraht, Signale, Fahrwege, Abstellgleise und die Gögginger Brücke ab (`gleise.json`, Format oben im Skript). `rails.gd` legt Schotter, Schwellen und Schienen, `platforms.gd` die Bahnsteige, `catenary.gd` Masten und Fahrdraht. `railway.gd` ist Stellwerk, Fahrplan (`PLAN`) und Lichtsignale: Ein Zug rückt nur bis zum nächsten Halteplatz vor und erst, wenn kein anderer Zug einen Teil des Abschnitts beansprucht. `train.gd` ist der einzelne Zug, `departures.gd` die Zugzielanzeiger, `traveller.gd` die Reisenden (ein `Passerby`, `Crowd.TRAVELLERS`). Die Wagen baut `zuege.py`. Türen und Räder bewegt `zug.gdshader`, er zeichnet auch Abteile und Fahrgäste hinter den Scheiben (Bilder aus `fahrgaeste.gd`).
- Autos: `autos.py` baut acht Modelle mit dem Baukasten `blech.py`, das Taxi ist die Limousine mit Dachschild. Maße, Fahrwerte, Farben und Häufigkeit stehen in `Car.MODELS`. Durch die Scheiben sieht man bis 70 m weit den Innenraum (`Car.FAR`), am Steuer sitzt ein festes Netz einer Figur (`Figure.still`). `main.gd` parkt ein Auto nur dort, wo es nichts berührt (`_fits`).
- Menschen: `figurbilder.py` rechnet die Texturen von MakeHuman in zwei Bildsammlungen um, `figuren.py` baut mit `makehuman.py` je Mensch eine `.glb` mit mehreren Köpfen, Oberteilen und Hosen am Skelett von `figur.glb`. Was zusammenpasst, steht in `leute.json`. `Figure.setup` behält je ein Teil, `Figure.random_look` würfelt Kleidung und Farben. Alle Animationen kommen aus `figur.glb`.
- Geräusche: `sound.gd` spielt alles, Lautstärke der Gruppen in `VOLUME`, Pegel und Reichweite in `PLACED`. `toene.py` macht alle Schleifen gleich laut, gemischt wird nur in `sound.gd`.
- Es gibt fast keine Szenendateien. Die Welt entsteht im Code, damit Änderungen als Text im Diff sichtbar sind.
- Bezeichner in GDScript sind englisch, Kommentare deutsch. Die Python-Werkzeuge und Shader sind deutsch benannt.

## Regeln und Stolperfallen

- **Erzeugte Dateien nicht von Hand ändern:** `assets/stadt/*`, `assets/wahrzeichen/*`, `assets/fahrzeuge/*`, `assets/requisiten/*`, `assets/material/*`, `assets/baeume/*`, `assets/ton/*` und `assets/figur/*` (außer `figur.glb`) kommen aus `werkzeuge/`, die Häuser aus `lod2_import.gd`. Skript ändern, neu erzeugen, importieren. Ausnahme: Wer ein Wahrzeichen in Blender übernimmt, entfernt es aus `wahrzeichen.py`.
- **Fassaden sind glatte Wände.** `fassade.gdshader` zeichnet Fenster, Läden und Türen aus UV (Meter auf der Wand), UV2 (Wandlänge, Traufhöhe), COLOR.a (16 × Fassadentyp + 8 × Fenstergröße) und CUSTOM0 bis CUSTOM3. Die Belegung steht oben in der Datei. Tiefe entsteht, weil der Blickstrahl hinter der Wand weiterläuft.
- **Flimmern sieht man auf keinem Standbild.** MSAA glättet nur die Kanten von Netzen, nicht Muster im Shader. Muster müssen verblassen, bevor sie kleiner als ein Bildpunkt werden. An der Fassade läuft deshalb jedes Rechteck durch `raster()` oder `streifen()`, und ferne Fenster zeichnet `aus_der_ferne()` als Mittelwert. Wer Fenster oder Läden heller oder dunkler macht, gleicht diese Mittelwerte an, `--nur-look` vergleicht beide.
- **Farben gedeckt wählen:** In der Sonne wirken sie deutlich heller und bunter als ihr Wert, unter 0,02 laufen sie im Schatten schwarz zu. Wer das Licht in `daylight.gd` ändert, stellt die Grenzen in `pruefung_look.gd` nach.
- **Nachts:** Was von selbst leuchtet, hängt am globalen Shader-Wert `stadtlicht` (Tageslicht, Lampen, Anteil heller Fenster, Anteil heller Läden), sonst glüht es im Dunkeln. Das Auge gewöhnt sich an die Dämmerung (`Daylight.EYE`), nur Lampen und Fenster behalten feste Werte.
- **Die Zahlen zur Lufthülle** stehen in `luft.py`, `himmel.gdshader` und `daylight.gd` und müssen gleich sein.
- **Kein `OmniLight3D` anlegen.** Schon das erste meldet Godot Schatten in Würfelform an, dann bereitet es jede Oberfläche der Stadt noch einmal dafür vor, und das Laden dauert 2,5 s länger. Rundumlichter macht `Lamps.Bulb` direkt am `RenderingServer`.
- **Himmelskarte:** Godot rechnet sie nach jeder Änderung über viele Bilder verteilt, kurz nach dem Start ist sie leer. Wer sie ausliest, muss warten (`Reflections._settling`), sonst glühen die Spiegelbilder.
- **Strahlen sehen vereinfachte Materialien:** Wer Farben in `fassade`, `stein`, `dach`, `moebel`, `fahrzeug`, `zug`, `boden` oder `laub` ändert, zieht `strahlen.glsl` nach. `--nur-strahlen` vergleicht beide Punkt für Punkt bei Tag und Nacht.
- **Rechenshader (`.glsl`):** Übersetzungsfehler meldet der Import nicht, `--nur-look` prüft sie. Bilder, die Materialien benutzen, nur in `RenderingServer.frame_pre_draw` austauschen und danach den globalen Shader-Wert neu setzen.
- **Auge der Kamera:** `get_camera_transform().origin` nehmen, nicht `global_position`, denn `CameraRig` schiebt das Bild zur Seite.
- **Neues Material:** Zeile in `SCHICHTEN` (`material.py`), dieselbe Nummer in `material.gdshaderinc`, Zahl der Felder in `farbe.webp.import` und `relief.jpg.import`, Quelle in die README.
- **Stoffnummern:** Bei Fahrzeugen, Möbeln und Bahnsteigdächern steht hinter der Farbe als letztes Zahlenpaar der Stoff (`#RRGGBBNN`), er landet im Alphakanal der Ecken. Die Listen stehen oben in `blech.py`, `moebel.gdshader` und `bahnhof.py`. Bei Glas ist dieser Wert die Deckung.
- **Geschosse werden zweimal gerechnet:** in `fassade.gdshader` und in `Lod2Import._storeys`. Weichen sie ab, sitzen Erker neben den Fenstern. Mehr als 7 passen nicht in `CUSTOM1`, solche Häuser werden nach der Traufhöhe geschätzt.
- **`VERSION` in `lod2_import.gd` erhöhen,** wenn sich das Ergebnis des Imports ändert, sonst bleiben die alten Häuser stehen. Änderungen an `fassaden.json`, `daecher.json`, `stadt.json`, `boden_sdf.png` und `gelaende.res` erkennt das Spiel selbst.
- **Bekannte Fassaden** stehen in `daten/fassaden.json`, die Felder erklärt `daten/lod2/LIESMICH.txt`. Vorlage sind freie Fotos von Wikimedia Commons, Panoramax und Mapillary. Mapillary gibt den Standort oft 10 m daneben an, deshalb vor dem Eintragen an den Nachbarhäusern prüfen, welches Haus man sieht. Google Street View scheidet aus, die Richtlinien verbieten das Ablesen von Daten.
- **Feld `dach` nur eintragen, wenn man das Dach auf dem Foto gut sieht.** Rote Dächer wirken von unten oft grau, sonst gilt das Luftbild.
- **Dachflächen sind durchnummeriert:** `daecher.json` zählt die RoofSurface-Vielecke der `.gml`. Nach neuen `.gml` muss `dachdaten.py` laufen. `COLOR.a` der Dächer ist die Deckung, dazu 8 für Gauben und 16 für Überstände (`dach.gdshader`), daran erkennt sie der Selbsttest.
- **Wasser:** Das Gelände läuft eben über Bäche und Kanäle hinweg (`Terrain._near`), `boden.gdshader` spart das Wasser entlang der Bodenkarte aus. `Quays` legt den Wasserspiegel darunter und stellt Mauern mit Platten an die Kante. Das Bett (`Terrain._bed`) kennen nur die Physik und `Terrain.height`. Vorgerechnet liegt alles in `ufer.res`, Vorstufe sind `boden_belag.png` und die Wasserstände in `wasser.res`. Kartenwert 0 heißt dort: kein Kanal in der Nähe, dann malt `boden.gdshader` ein Brunnenbecken.
- **Am Ufer:** `Quays.depth` sagt, wie weit eine Stelle im Wasser liegt, `Quays.land` die Höhe des Landes daneben, `Quays.dry` und `Quays.inland` rücken Dinge zurück. Aus dem Kanal zieht sich die Spielfigur mit der Leertaste an der Mauer hoch (`Player.landing`). Tiefe und Tempo des Wassers sind geschätzt (`SHALLOW`, `DEEPEST` und `SPEED` in `quays.gd`), wer sie ändert, ruft `gebiet_bauen.gd -- --nur-ufer` auf.
- **Wahrzeichen:** `stein.gdshader` erkennt Glas, Wasser, Ziegel, Kupfer, Bronze, Backstein, Holz und Gold am Farbton. Wer dort Farben ändert, prüft das in den Bildern. Vitrinen und Plakate bekommen das Material `Requisite` oder `Scheibe`.
- **Runde Körper:** `geo.drehkoerper` glättet ab zehn Seiten, mit weniger bleiben die Kanten stehen wie an einem achteckigen Turm.
- **Inschriften** setzt `lettern.inschrift` aus den Umrissen der Schrift Cinzel zusammen.
- **Bäume stecken zweimal im Spiel:** nah in Feldern von 64 m, ab 300 m in solchen von 256 m (`City._scatter`), sonst kosten sie zu viele Zeichenaufrufe.
- **Laub und Haare** brauchen `msaa_3d`, denn ihre Ränder glättet `alpha_to_coverage`.
- **Neues Wahrzeichen:** Skript mit `FUSS`, Zeile in `WAHRZEICHEN` (`wahrzeichen.py`), Name in `City.LANDMARKS`, Umriss in `LANDMARKS` (`gebiet_bauen.gd`), Portalstufen in `City.STEPS`, Ansicht in `VIEWS`. Ein amtliches Haus entfällt, wenn seine Mitte im Umriss liegt. Bei langen Bahnsteigdächern reicht deshalb ein schmaler Streifen, dann bleiben die Kioske darunter stehen. Rathaus und Perlachturm bleiben die ersten beiden Umrisse, an allen übrigen hängen keine Fahrdrähte. Der Schlitz im Umriss des Schaezlerpalais ist Absicht, ohne ihn steht ein Mast vor dem Portal.
- **`_fein` zählt 70 m ab der Mitte des Netzes.** Lange Bauten teilen es in Abschnitte.
- **Dachziegel** legt `stein.gdshader` nur auf Flächen mit `n.y` zwischen 0,25 und 0,95 und nur auf Rottönen.
- **Baugrube am Bahnhof:** Das Gelände fällt unter dem Gebäude bis −4 m ab. Den Boden bringt `hauptbahnhof.glb` mit. Wer in `bahnhof.py` `BODEN` ändert, ändert auch `City.STEPS`. Der Belag der Bahnsteige kommt aus `gleise.json`.
- **Reihenfolge bei der Bahn:** `gleise.py`, dann `gebiet_bauen.gd`, denn das Gelände liegt knapp unter Schotter und Bahnsteigen, dann der Hauptbahnhof, denn seine Dächer dürfen nicht über die Bahnsteigkanten ragen.
- **Zwei Umrechnungen für OpenStreetMap:** `gleise.py` geht über UTM32 (`luftbild.gps`) und passt damit zu den amtlichen Daten. `gebiet_bauen.gd` rechnet einfacher und liegt am Hauptbahnhof 1,5 m weiter westlich. Wer Gleise mit Punkten aus `stadt.json` vergleicht, muss das wissen.
- **Gleise freihalten:** Züge brauchen 1,5 m zu jeder Seite der Gleismitte und 4,6 m Höhe. Zäune, Laternen und Fußwege hält `gebiet_bauen.gd` fern (`_on_railway`, `_crosses_railway`), der Selbsttest fährt alle Fahrwege ab.
- **Fahrplan:** Die Zeilen von `Railway.PLAN` stehen in derselben Reihenfolge wie die `fahrwege` in `gleise.json`.
- **Neuer Wagen:** Funktion in `zuege.py`, Maße in `Train.WAGONS`, Zug in `Train.KINDS`, höchstens 215 m lang. Was eine Fläche ist, sagen UV, UV2 und CUSTOM0, siehe Kopf von `zuege.py`. Der Selbsttest vergleicht Tabelle und Netz.
- **Gögginger Brücke:** Darunter fahren Züge, `Terrain.height` meldet dort die Fahrbahn. Im Gelände liegt an dieser Stelle der Schotter. Hinter den Widerlagern hebt `gebiet_bauen.gd` das Gelände bis an die Fahrbahn an (`Terrain.bridge_ramp`), weil dort Straßen einmünden. Ein Geländer steht nur, wo es daneben hinuntergeht.
- **Stützmauer an Gleis 12:** Die Gütergleise daneben liegen bis zu 2,8 m tiefer. Ihr Verlauf ist im Höhenmodell gemessen (`MAUER` in `gleise.py`). Der Absatz im Gelände liegt hinter der Mauer unter Schotter (`Rails._wall`), sonst schaut er im Metertakt gezackt heraus.
- **Kartenrand:** Genaues und grobes Gelände teilen sich dort die Punkte (`_far_ground`, `_seam` in `gebiet_bauen.gd`). Wer am Rand Höhen ändert, tut es vor `_far_ground`, sonst klafft eine Lücke.
- **Parkende Autos sind ausgelost:** Fällt in `_parking` ein einziger Bewerber weg, parken fast alle 130 Autos woanders, und die Fahrspuren verschieben sich mit. Nach jedem Kartenbau im Diff von `stadt.json` nachsehen, ob sich `parkplaetze` ohne Grund geändert hat.
- **Rotes Tor:** Südlich von Nord −998 gibt es nur das grobe Ferngelände, bis 3 m zu hoch oder zu tief. `rotes_tor.py` bringt dort in `rampe()` eigenes Pflaster mit und steht auf `FUSS` −10.
- **Sitze in Wahrzeichen:** Knoten mit der Endung `_scheu` sind unsichtbare Wände darum, `Furniture.build` legt sie auf Ebene 16. Bänke aus OpenStreetMap fallen in den Umrissen von `LANDMARKS` weg.
- **Rokokogarten:** `schaezler.py` liest die Wege aus `stadt.json`. Nach `gebiet_bauen.gd` also das Palais neu bauen.
- **`intersect_shape`** meldet eine Stütze genau in der Mitte des Prüfkastens nicht. Kästen überlappen lassen.
- **Maße aus Fotos:** Kamera aus Passpunkten lösen, Brennweite aus den EXIF-Daten nehmen, Hauptpunkt frei lassen, denn viele Fotos sind beschnitten. Jede Kante in ihrer eigenen Wandebene messen und an einem Bauteil weit dahinter gegenprüfen, sonst liegen Maße bis 0,9 m daneben. Vergleichsbilder in Blender höchstens 4096 Bildpunkte groß rechnen, größere haben die Grafikkarte minutenlang blockiert.
- **Fenster am Dom** mit `an_wand()` setzen, nicht mit `an()`. Die amtlichen Wände stehen leicht schief, sonst flimmern sie oder schweben. `Netz.flaeche` kann nur konvexe Vielecke und zeigt nur ihre Vorderseite. Überstände und freistehende Giebel brauchen deshalb Unter- und Rückseiten, sonst scheint der Himmel durch.
- **Treppen:** Die Spielfigur steigt keine Stufen. Sichtbare Stufen gehören in einen Knoten mit der Endung `_figuren`, darunter liegt eine schiefe Ebene, die oben bündig anschließt. Vorbild ist `stuetzmauer()` in `perlach.py`. Passanten gehen nach `Terrain.walk`, ihre Treppen und Portalstufen stehen in `City.STEPS`. Der Selbsttest vergleicht die Tabelle mit den Modellen.
- **Neues Auto:** Funktion in `autos.py` und Eintrag in `Car.MODELS`, `seat` ist der Platz des Fahrers. `door` sind Scharnier und Hinterkante der Tür, die im Spiel aufgeht: `hintertuer()` (dann auch `back` eintragen) oder `vordertuer()` trennt sie vom Blech ab, ohne sie lässt sich in Mission 3 die Kiste nicht einladen. `track / sway` muss mindestens 1,24 × `grip` sein, sonst kippt es. Der Selbsttest vergleicht Tabelle und Netz.
- **Verkehrsautos haben kein brauchbares `linear_velocity`,** solange sie auf der Spur fahren. Tempo immer über `Car.motion()` holen. `main.cars` enthält nur geparkte Autos, `Traffic.cars` die fahrenden.
- **Unfälle nur aus Berührungen erkennen** (`Licence._see_crash`), nie aus Tempoänderungen: Eine scharfe Kurve sieht darin aus wie ein Aufprall, so gab es Punkte, ohne dass etwas getroffen war. Wer wen berührt und wie schnell beide vor dem Stoß waren, sagt `PhysicsServer3D.body_get_direct_state` (braucht `max_contacts_reported`). Der Boden (`Terrain.body`) zählt nie. `Car.jolted` ist nur für die Ladung in Mission 3 da. Messfahrten müssen auch lenken, nicht nur geradeaus fahren.
- **Zufall im Verkehr hat einen festen Start** (`rng.seed` in `Traffic.setup`). Wer mehrere Läufe vergleichen will, muss ihn nach dem Start ändern, `seed()` allein reicht nicht.
- **`Terrain.on` und `Terrain.height` erwarten Ost und Süd,** nicht Nord.
- **Leute und Autos plötzlich hinstellen:** Vorher `Crowd.is_in_way` fragen, sonst taucht jemand in einem Auto oder einer Bahn auf. `Passerby._put` und `Traffic._appear` rufen danach `look_up()` auf, denn Ungesehene entscheiden sonst nur alle 0,7 s.
- **Spieler im Zeitraffer versetzen:** Seinen Standort meldet `main.gd` nur einmal je gezeichnetem Bild (`Passerby.viewer`). Prüfungen warten deshalb erst zwei `process_frame` ab, sonst rechnen Ampeln und Leute auf langsamen Rechnern noch mit der alten Stelle.
- **Kollisionsebene 8 gehört den Passanten,** nur die Spielfigur stößt daran. Ebene 16 (`Furniture.SHY`) ist für sie da: unsichtbare hohe Wände um Bänke, denn sie prüfen den Weg in Brusthöhe und liefen sonst darüber.
- **Neues Straßenmöbel:** Funktion in `moebel.py`, Maße in `Furniture.SIZES`, Regel in `moebel.gd`. Der Selbsttest vergleicht Maße und Netz.
- **Reihenfolge im Straßenraum:** Fahrspuren, Ampeln, Markierungen, Möbel, Oberleitungsmasten, jedes weicht den vorigen aus.
- **Ampeln weiter als 300 m vom Spieler ruhen** (`Signals.REACH`), Prüfungen dürfen nur nahe zählen.
- **Blinker und Bremslichter** erkennt `fahrzeug.gdshader` an den Stoffen `BLINKER`, `ROT` und `DUNKELROT`, geschaltet werden sie über `leuchten`.
- **Räder** stellt Godots Physik auf einer Seite gespiegelt auf, `fahrzeug.gdshader` gleicht das aus.
- **Gebackene Figuren** (`Figure.still`) für Fahrer und Fahrgäste bleiben mit `--headless` leer.
- **Vulkan spiegelt die Projektion:** `PROJECTION_MATRIX[1][1]` ist negativ. `markierung.gdshader` und `draht.gdshader` nehmen den Betrag, damit Linien und Drähte in der Ferne nicht dünner als ein Bildpunkt werden.
- **Hauswände und Dächer halten Strahlen nur von außen auf.** Ob eine Stelle im Freien liegt, sagt `Crowd.is_outside`.
- **Animationen:** Neue in `Figure.UPRIGHT` eintragen, alle anderen werden beim Start entfernt.
- **Zeitraffer im Selbsttest** nur mit `_fast()`, das erhöht auch die Physiktakte. Wer mit `time_scale` allein beschleunigt, rechnet in zu großen Schritten.
- **Zufall in Shadern** nur mit `zufall()` und `rauschen()` aus `rauschen.gdshaderinc`. Mit der üblichen `sin()`-Formel zerfallen große Flächen in Rechtecke.
- **Sonnenrichtung:** `daylight.gd` gibt sie als globalen Shader-Parameter `sonne` weiter, für die Schatten in den Fensterlaibungen. Nachts ist es die Richtung zum Mond.
- **Haut, Haare und Kleidung** zeichnet `figur.gdshaderinc`: `COLOR.a` ist das Blatt in `assets/figur/farbe.webp` (255 = keins), Stoff und Schnitt stehen als Zahl in `COLOR.r` und `COLOR.g`. Muster und Säume rechnet er in den Koordinaten eines mittleren Körpers, die `figuren.py` in UV2 und CUSTOM0 schreibt.
- **Neue Kleidung oder Haare:** Lizenz im Kopf jeder `.mhclo` lesen, auch in CC0-Paketen steckt AGPL3 und CC BY. Figuren sind immer erwachsen und bekleidet.
- **Tempo der Spielfigur:** Wer die Grenzen in `player.gd` ändert, ändert auch `Sound.GAITS`. Wie weit ein Schritt trägt, sagt `Figure.step`, es folgt aus `PACE` und `STRIDE`.
- **Neue Schleife:** in `ENDLESS` von `pruefung_ton.gd` eintragen, OGG auch in `Sound.ENDLESS`. WAV wird beim Import zu QOA und braucht den Vorlauf aus `toene.py`, sonst knackt es. 3D-Abspieler blenden 10 ms ein, darum `anlauf()`.
- **Reifenquietschen** richtet sich danach, wie schnell die Räder quer über den Boden rutschen (`Sound.SQUEAL`), nicht nach `get_skidinfo()`. Mit der Tastatur lenkt man immer ganz ein, dieser Wert bricht deshalb in jeder normalen Kurve ein.
- **Autos im Selbsttest nur einmal anschieben:** Wer `linear_velocity` in jedem Takt setzt, hebt die Federung auf, und der Wagen liegt auf dem Bauch.
- **Prüfungen räumen hinter sich auf:** Bleibt die Spielfigur gedreht, versetzt oder angehalten zurück, fallen erst viel spätere Prüfungen durch, die einzeln bestehen. Mehrere `--nur-…` in einem Aufruf laufen nacheinander in der Reihenfolge von `THEMES`, so findet man die schuldige.
- **Uhr im Selbsttest:** `sound.clock` stellen, sonst schlägt der Perlachturm mitten in einer Prüfung.
- **Materialnamen zählen:** `Fassade` und `Dach` bei Häusern, `Stein`, `Requisite` und `Scheibe` bei Wahrzeichen, `Stein` und `Glas` bei Möbeln, dazu `Lack` bei Autos, `Zug` und `Figur`. Danach werden die Shader zugewiesen.
- **`boden_sdf.png.import` nicht zurücksetzen.** Die Datei ist eine Abstandskarte, kein Bild. „Fix Alpha Border“ und die 3D-Erkennung müssen aus bleiben.
- **Nur Forward+ ist erprobt.** Verschattung in Ecken, Spiegelungen und Dunst kommen von dort.
- **Shapely:** `polygon.exterior` liefert bei jedem Zugriff ein neues Objekt, `is`-Vergleiche schlagen fehl. Daran hingen schon einmal alle Hauswände.
- **Auf Rechnern mit zwei Kernen** kann Godot beim Beenden hängen. Dann hilft eine `override.cfg` mit `[threading]` und `worker_pool/max_threads=8`.
- **Lizenzen:** Das Repo ist Open Source (Code MIT, Kartendaten ODbL). Der OpenStreetMap-Hinweis im HUD muss sichtbar bleiben, mit amtlichen Häusern auch die Bayerische Vermessungsverwaltung (CC BY 4.0). `--test` prüft beides. Fremde Assets nur, wenn ihre Lizenz die Weitergabe der Dateien erlaubt (CC0, CC BY, MIT, Schriften auch OFL mit ihrem Lizenztext daneben), mit Eintrag in der README. Gekaufte Asset-Pakete gehören nicht ins Repo. Keine echten Automarken, Firmenlogos, Vereinswappen und keine Anspielung auf geschützte Spieltitel im Namen.

## Baukasten „Claude Code Game Studios“ (Test auf dem Branch `baukasten-test`)

Version 1.3.0 liegt in `.claude/`, `project.yaml`, `design/`, `docs/` und `production/`. Er soll beim Spielplan und bei den Aufgaben helfen: `/reverse-document design scripts`, `/create-stories`, `/dev-story`, `/story-done`, `/next-step` nennt den nächsten Schritt. Wo er dieser Datei widerspricht, gilt diese Datei:

- **Ordner:** Code in `scripts/`, Shader in `shaders/`, Werkzeuge und Prüfungen in `werkzeuge/`. Die Ordner `src/`, `tests/` und `tools/` aus seinen Vorlagen gibt es hier nicht, gdUnit4 auch nicht.
- **Prüfung:** Im leichten Modus erlässt er Tests. Hier bekommt neue Spielmechanik trotzdem ihre Prüfung im Selbsttest und ist erst fertig, wie es unter „Befehle“ steht. Belegbilder macht `--fotos` mit `--bilder=production/qa/evidence/<Aufgabe>`.
- **Werte** stehen wie bisher als Konstanten im Skript, nicht in eigenen Datendateien. Der Hinweis „may contain hardcoded gameplay values“ beim Commit meint meist nur Zeilen wie `speed = 0.0`.
- **Sprache:** Spielplan und Aufgaben auf Deutsch. Überschriften und Feldnamen aus seinen Vorlagen bleiben englisch, denn seine Skripte suchen danach. Shader behalten ihre deutschen Namen.
- **Umfang:** `modes.rigor` bleibt `minimal`, höhere Stufen verlangen Dutzende Dokumente.
- **Commits:** Spiel und Baukasten nie im selben Commit, sonst lassen sie sich nicht mehr trennen. Der Branch wird nur auf ausdrücklichen Wunsch gepusht.
- **Zwischenstand:** `production/session-state/active.md` ist sein Merkzettel. Nach einem Neustart oder einer Zusammenfassung zuerst lesen, falls vorhanden.

## Stand und offene Punkte

Geht: laufen, rennen, springen, schwimmen, ein- und aussteigen, fahren, fünf Tageszeiten mit Nachtlicht, Spiegelungen mit Raytracing, 18 Straßenbahnen auf den Linien 1, 2, 3, 4 und 6, am Hauptbahnhof Züge auf zwölf Fahrwegen mit Signalen, Türen, Anzeigen und 66 Reisenden, rund 270 Passanten, die Platz einnehmen und ausweichen, 115 geparkte Autos zum Einsteigen, bis zu 44 fahrende Autos in der Umgebung, 40 Ampelanlagen, Blinker, Fahrbahnmarkierungen, Oberleitung, 500 Bänke und andere Straßenmöbel, Tauben, Geräusche, Minikarte, Ortsnamen. Gelände, Häuser, Straßen, Kanäle und Stege der Innenstadt sind echt, siehe Tabelle in der README. Dazu das Spiel selbst: Taxifahren ohne Navi mit Fragen an Passanten, die ersten drei Missionen, Führerschein-Punkte, ein Pausenmenü und ein Spielstand.

1. **Fassaden:** 772 Häuser und die Fuggerei sind nach Fotos beschrieben (Feld `bild`), die übrigen geschätzt. Weitere in `daten/fassaden.json` nachtragen.
2. **Verkehr:** In fahrende Autos kann man nicht einsteigen. Am Königsplatz dauert Rot wegen der vielen Bahnen bis zu 100 s. An der Halderstraße (−710, −402) und einigen Böschungen ist das Gelände auf der Fahrbahn uneben, dort fährt niemand.
3. **Bahnhof:** Die Unterführung fehlt, denn das Gelände kennt je Stelle nur eine Höhe. Auf die mittleren Bahnsteige kommt man über die Rampen an den Enden. Mitfahren geht nicht, an Gleis 12 fährt nichts.
4. **Straßenraum:** Weitere Möbel wie Pflanzkübel brauchen erst einen Eintrag in `daten/osm/strassenraum.txt` und einen neuen Abruf. Am Königsplatz stehen in Wirklichkeit moderne Lichtstelen statt der alten Laternen.
5. **Figuren:** Mimik, Lidschlag und bewegte Finger fehlen.
6. **Look:** Im Spiegelbild fehlen Markierungen, Drähte, Gras und Tauben, und durchsichtige Autoscheiben spiegeln nur den Himmel. Ohne Raytracing sieht man nur, was gerade im Bild ist. Schatten auf dem Pflaster sind recht blau, Dachrinnen flache Streifen.
7. **Danach:** Polizei, Schaden am Auto, die weiteren Missionen, eine Uhr, die von selbst läuft, der Lech, weitere Stadtteile mit Nachladen.

Gemessen auf einer RTX 4090 bei 1600 × 900, je nach Ansicht: 3,5 bis 5,3 ms je Bild bei Tag, 3,9 bis 6,2 ms bei Nacht, 2,3 GB Grafikspeicher, 16 s vom Start bis zum ersten Bild. Ohne Raytracing sind es bei Tag 3,2 bis 4,7 ms, 1,5 GB und 14 s. Bei 3840 × 1600 braucht ein Bild am Tag 6,1 bis 7,1 ms, nachts 6,5 bis 7,9 ms, dazu 3,4 GB. Der Verkehr kostet davon 0,4 bis 1,4 ms, am Bahnhof kosten Züge und Reisende 1 bis 1,5 ms. Ungeprüft: schwächere Grafikkarten, Gamepad, exportierte Version.
