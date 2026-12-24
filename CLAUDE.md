# Datschiburg: Open-World-Spiel in Godot 4.8

## Ziel

Third-Person-Spiel in offener Welt: zu Fuß und im Auto frei durch die Augsburger Innenstadt. Am wichtigsten ist, dass man die Stadt sofort wiedererkennt. Der Look ist ein Comic-Stil mit Tuschelinien, Figuren sollen menschlich und gut gestaltet wirken. Fotorealismus ist kein Ziel. Das Spiel selbst und die Engine sind Open Source. „Datschiburg“ ist Augsburgs Spitzname.

## Befehle

Unter Windows die Konsolen-Variante benutzen (`Godot_v4.8-stable_win64_console.exe`), sonst fehlt die Ausgabe. Sie braucht die normale `.exe` im selben Ordner. Hier heißt sie `godot`.

```
godot --headless --path . --import                  # nach dem Klonen und nach neuen Assets
godot --path . -- --test --bilder=.bilder           # spielt sich selbst durch, Rückgabewert = Anzahl Fehler
godot --path . -- --fotos --bilder=.bilder          # Bilder von 9 festen Standpunkten
godot --path . -- --fotos --nur=rathausplatz,herkules --bilder=.bilder
```

Eine Änderung ist fertig, wenn `--test` „alles in Ordnung“ meldet und du die Bilder in `.bilder/` angesehen hast. `rathausplatz` und `herkules` sind die wichtigsten Ansichten. Neue Spielmechanik bekommt eine Prüfung in `werkzeuge/selbsttest.gd`, neue Orte einen Eintrag in `VIEWS`.

## Koordinaten

- Spiel: x = Osten, y = oben, z = Süden, 1 Einheit = 1 Meter. Ursprung ist der Rathausplatz (48.36895 N, 10.898 O).
- Python-Werkzeuge und alle JSON-Daten: x = Osten, y = Norden. `geo.py` rechnet beim Export um.
- UTM32 in Spielkoordinaten: `Lod2Import.to_local`, mit Drehung für die Meridiankonvergenz.
- Vorne ist immer -Z.

## Aufbau

- `scripts/main.gd` steuert den Ablauf, `city.gd` baut die Welt, `car.gd` / `player.gd` / `camera_rig.gd` die Steuerung, `tram.gd`, `passerby.gd` und `pigeons.gd` das Leben in der Stadt, `hud.gd` Minikarte und Ortsnamen.
- Es gibt fast keine Szenendateien. Die Welt entsteht im Code, damit Änderungen als Text im Diff sichtbar sind.
- Bezeichner in GDScript sind englisch, Kommentare deutsch. Die Python-Werkzeuge und Shader sind deutsch benannt.

## Regeln und Stolperfallen

- **Erzeugte Dateien nicht von Hand ändern:** `assets/stadt/*` und `assets/wahrzeichen/*` kommen aus `werkzeuge/`. Skript ändern, neu erzeugen, importieren. Ausnahme: Wer ein Wahrzeichen in Blender übernimmt, entfernt es aus `wahrzeichen.py`.
- **Fassaden haben keine Texturen.** `fassade.gdshader` zeichnet Fenster und Läden aus UV (Meter auf der Wand), UV2 (Wandlänge, Traufhöhe) und COLOR.a (Fassadentyp × 16 + 8).
- **Kleidung und Gesicht** malt `figur.gdshader` nach der Ruhepose, die `figur_vorbereiten.py` in die UVs geschrieben hat.
- **Materialnamen in den .glb zählen:** `Fassade`, `Dach`, `Stein`, `Lack`. Danach werden die Shader zugewiesen.
- **`boden_sdf.png.import` nicht zurücksetzen.** Die Datei ist eine Abstandskarte, kein Bild. „Fix Alpha Border“ und die 3D-Erkennung müssen aus bleiben.
- **Tuschelinien brauchen Forward+**, im Kompatibilitätsmodus fehlen sie.
- **Shapely:** `polygon.exterior` liefert bei jedem Zugriff ein neues Objekt, `is`-Vergleiche schlagen fehl. Daran hingen schon einmal alle Hauswände.
- **Auf Rechnern mit zwei Kernen** kann Godot beim Beenden hängen. Dann hilft eine `override.cfg` mit `[threading]` und `worker_pool/max_threads=8`.
- **Lizenzen:** Das Repo ist Open Source (Code MIT, Kartendaten ODbL). Der OpenStreetMap-Hinweis im HUD muss sichtbar bleiben. Fremde Assets nur, wenn ihre Lizenz die Weitergabe der Dateien erlaubt (CC0, CC BY, MIT), mit Eintrag in der README. Gekaufte Asset-Pakete gehören nicht ins Repo. Keine echten Automarken, Firmenlogos, Vereinswappen und keine Anspielung auf geschützte Spieltitel im Namen.

## Stand und offene Punkte

Geht: laufen, rennen, springen, ein- und aussteigen, fahren, drei Straßenbahnen mit Haltestellen, Passanten, Tauben, Minikarte, Ortsnamen.

1. **Amtliche Gebäude (LoD2):** Der Import in `lod2_import.gd` ist nur mit einer selbst erzeugten Datei getestet. Echte `.gml` für Augsburg nach `daten/lod2` legen, prüfen, Fehler beheben.
2. **Gelände:** Die Stadt ist flach. Mit dem Geländemodell DGM1 bekommt der Perlachberg sein Gefälle. Betrifft Boden, Häuser, Gleise und Passanten.
3. **Verkehr:** Es gibt nur geparkte Autos. Nötig ist ein Straßennetz mit Fahrspuren.
4. **Figuren:** Austausch gegen die Universal Base Characters von Quaternius (gleiches Skelett) in `figure.gd`.
5. **Umrisse:** Sie sind aus einem Kartenbild abgelesen. Besser direkt aus OSM-Daten ziehen (Geofabrik-Auszug Schwaben), dann stimmen auch Hausteilungen, Geschosse und Dachformen, soweit eingetragen.
6. **Danach:** Ton, Missionen, Tag und Nacht, Dom und St. Ulrich genauer, weitere Stadtteile mit Nachladen.

Ungeprüft: Leistung auf einer echten Grafikkarte, Gamepad, exportierte Version.
