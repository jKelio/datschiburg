# Story 006: Himmel, Tag und Nacht

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 10`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Die Tageszeit läuft im Spiel weiter (Vorschlag: ein Tag in 48 Minuten), Sonne, Schatten und Himmel ändern sich mit. — Offen: Die Uhr steht, nur Taste T stellt sie auf eine von fünf Tageszeiten weiter
- [x] Der Himmel ist berechnet statt fotografiert: Blau, Dunst und Abendrot folgen dem Sonnenstand, nachts sieht man Mond und Sterne (Vorschlag). — `pruefung_himmel.gd`, Bilder zu fünf Tageszeiten
- [ ] Die Wolken haben Tiefe, ziehen mit dem Wind, und ihre Schatten wandern über die Stadt (Vorschlag). — Offen: die Schatten, Tiefe und Wind sind da
- [x] Nachts leuchten Fenster, Straßenlaternen und Scheinwerfer, mit sichtbarem Lichtschein. — `pruefung_himmel.gd`, 1.274 Lampen, Lücken siehe unten
- [x] Rathaus und Perlachturm erkennt man vom Rathausplatz auch nachts. — Bild `rathausplatz` um 23.30 Uhr, beide sind angestrahlt
- [ ] Nachts sind weniger Leute und Autos unterwegs als am Tag.
- [ ] Ab 22 Uhr sind die Tore der Fuggerei zu, der Nachtwächter lässt einen für 50 Cent hinein, nach Mitternacht für 1 Euro (Vorschlag, wie in Wirklichkeit).
- [ ] Perlachturm, Dom und St. Ulrich schlagen und läuten nach der Spielzeit (Vorschlag).
- [ ] Im Pausenmenü stehen Grafikstufen (Vorschlag: niedrig, mittel, hoch). Die Wahl gilt sofort und bleibt nach dem Neustart.
- [ ] Ein Bild braucht auf dem Messrechner auf der höchsten Stufe höchstens 8 ms, auch nachts (Vorschlag). — Stand: 6,1 bis 7,9 ms bei 3840 × 1600, nach den Wolkenschatten neu messen

*Offen geblieben bei der Probe vom 2026-12-30:*

- [ ] Auf dem Königsplatz gibt es nachts genug Licht, heute liegen große Teile nur im Mondlicht.
- [ ] In den Wahrzeichen leuchten nachts Fenster, vor allem am Hauptbahnhof. Heute sind dort alle dunkel.
- [ ] Auf der niedrigsten Grafikstufe läuft das Spiel auch auf einer schwächeren Grafikkarte flüssig. Erprobt ist bisher nur eine RTX 4090, dafür braucht es einen zweiten Rechner.

---

## Implementation Notes

**Stand 2026-12-30:** Himmel, Wolken und Nachtlicht sind gebaut, außer der Reihe als Probe. Abgehakte Kriterien nicht neu bauen, nur gegenprüfen.

- `scripts/daylight.gd` rechnet Sonne, Mond, Dunst und Helligkeit zu jeder Uhrzeit (`show_time`), Taste T setzt das Ziel der Uhr (`goal`). Für eine Uhr, die von selbst läuft, vorher messen: Nach jeder Änderung rechnet Godot die Himmelskarte über viele Bilder verteilt neu.
- Die Zahlen zur Lufthülle stehen in `luft.py`, `himmel.gdshader` und `daylight.gd` und müssen gleich sein.
- Was nachts leuchtet, hängt am globalen Shader-Wert `stadtlicht`. Fenster der Häuser zeichnet `fassade.gdshader`, die der Wahrzeichen `stein.gdshader`, dort fehlt das Licht dahinter noch. Dasselbe in `strahlen.glsl` nachziehen, sonst bleiben sie im Spiegelbild dunkel.
- Laternen, Strahler und Leuchten über den Straßen stellt `scripts/lamps.gd` auf. Am Königsplatz stehen in Wirklichkeit moderne Lichtstelen.
- Weniger Autos: `Traffic.limit` gilt sofort. Für Passanten gibt es noch nichts Vergleichbares.
- Grafikstufen, Kandidaten zum Sparen: Raytracing (bis 0,9 ms, dazu 0,8 GB Grafikspeicher, die aber nur frei bleiben, wenn es schon beim Start aus ist), Wolken, Kantenglättung, Schatten. In Godot 4.8 eingebaut und noch aus: Kontaktschatten (`rendering/lights_and_shadows/contact_shadow/enabled`).
- Die Helligkeitsgrenzen in `werkzeuge/pruefung_look.gd` mit nachstellen.
- Der Perlachturm schlägt heute nach der Uhr des Rechners, in Prüfungen `sound.clock` stellen.
- Prüfen, ob die Häuser der Fuggerei die Durchgänge für Tore offen lassen.

---

## Out of Scope

- Wetter und Jahreszeiten: stehen nicht im Spielplan

---

## Files

- `scripts/daylight.gd`, `scripts/lamps.gd`
- `shaders/himmel.gdshader`, `shaders/fassade.gdshader`, `shaders/stein.gdshader`, `shaders/strahlen.glsl`
- `scripts/sound.gd`
- `scripts/traffic.gd`, `scripts/crowd.gd`
- `scripts/city.gd`
- `scripts/pause_menu.gd`, `scripts/savegame.gd`
- `werkzeuge/pruefung_himmel.gd` (gibt es seit 2026-12-30, um die offenen Kriterien ergänzen)
- `werkzeuge/pruefung_look.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder von Rathausplatz und Herkulesbrunnen zu vier Tageszeiten in `production/qa/evidence/story-006-himmel-tag-und-nacht/`, mit Abnahme in `production/qa/evidence/story-006-himmel-tag-und-nacht-evidence.md`
- `werkzeuge/pruefung_himmel.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-001-pausenmenue.md`, `production/epics/datschiburg/story-005-spielstand.md`
- Unlocks: `production/epics/datschiburg/story-010-raytracing.md`, `production/epics/datschiburg/story-013-partikel-bewegung.md`
