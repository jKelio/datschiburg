# Story 007: Karte mit Nachladen

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 11`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Die Karte besteht aus Kacheln, geladen ist nur die Umgebung. Häuser sieht man so weit wie heute.
- [ ] Bei 170 km/h entsteht keine Lücke im Boden, und kein Haus taucht näher als 300 m auf (Vorschlag).
- [ ] Beim Nachladen gibt es auf dem Messrechner keinen Hänger über 50 ms (Vorschlag).
- [ ] Die Innenstadt sieht aus wie vorher: Die Bilder aller festen Standpunkte zeigen keine Unterschiede an Häusern, Straßen und Gelände.
- [ ] Verkehr, Passanten, Ampeln und Möbel kommen und gehen mit ihren Kacheln, Straßenbahnen und Züge fahren über Kachelgrenzen.
- [ ] Der Start dauert nicht länger als heute (16 s bis zum ersten Bild auf dem Messrechner).
- [ ] Der Grafikspeicher bleibt bei 1600 × 900 unter 3 GB, ohne Raytracing unter 2 GB (Vorschlag, heute 2,3 und 1,5 GB).
- [ ] Alle bisherigen Prüfungen bestehen.

---

## Implementation Notes

- Die feste Karte steckt in 23 Dateien: `city`, `crowd`, `hud`, `lod2_import`, `quays`, `rails`, `signal_lamps`, `terrain`, die Shader `boden`, `markierung`, `rasen` und die Werkzeuge des Kartenbaus samt drei Prüfungen.
- Seit 2026-12-30 kommen Himmel, Wasser und Raytracing dazu, alle drei gelten fest für die ganze Karte. `scripts/reflections.gd` sammelt beim Start sämtliche Netze ein, `scripts/lamps.gd` stellt beim Start alle Lampen auf, das Wasser liegt für das ganze Gebiet vorgerechnet in `ufer.res` (`Quays.bake`), und `strahlen.glsl` und `wasser.gdshader` kennen Ecke und Größe der Karte als feste Zahlen (`ECKE`, `SEITE`).
- `City.AREA` muss quadratisch sein, das verlangt die Kollision des Geländes.
- Erzeugte Dateien nie von Hand ändern, `VERSION` in `lod2_import.gd` erhöhen, wenn sich der Import ändert.
- Vorher entscheiden, wo die Kacheln liegen: `assets/stadt` hat heute 37 MB, für ganz Augsburg grob 1 GB (Schätzung). Git LFS, ein eigenes Paket zum Herunterladen oder beim Nutzer erzeugen.
- Texturen kann Godot 4.8 selbst nachladen (`rendering/textures/streaming/enabled`), das ist noch aus.
- Vor dem ersten weit entfernten Gebiet OpenStreetMap über UTM32 umrechnen wie `luftbild.gps`. Die einfache Formel in `gebiet_bauen.gd` weicht mit der Entfernung immer stärker ab: am Hauptbahnhof 1,7 m, am Flughafen (Story 017) 5 bis 10 m.
- In Story 018 fliegt man mit rund 200 km/h über die Stadt und sieht sie ganz. Grobe Kacheln für die Ferne gleich mit vorsehen.

---

## Out of Scope

- Neue Gebiete: ab Story 008 je Stadtteil eine Aufgabe

---

## Files

- `scripts/city.gd`, `scripts/terrain.gd`, `scripts/lod2_import.gd`
- `scripts/hud.gd`, `scripts/crowd.gd`, `scripts/quays.gd`, `scripts/water.gd`, `scripts/rails.gd`, `scripts/signal_lamps.gd`, `scripts/lamps.gd`, `scripts/reflections.gd`
- `shaders/boden.gdshader`, `shaders/markierung.gdshader`, `shaders/rasen.gdshader`, `shaders/wasser.gdshader`, `shaders/strahlen.glsl`
- `werkzeuge/gebiet_bauen.gd` und die übrigen Werkzeuge des Kartenbaus
- `werkzeuge/pruefung_nachladen.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_nachladen.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Vergleichsbilder vorher und nachher in `production/qa/evidence/story-007-karte-nachladen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/datschiburg/story-008-jakobervorstadt.md`, `production/epics/datschiburg/story-011-fassaden-nah.md`, `production/epics/datschiburg/story-015-lech-jetski.md`, `production/epics/datschiburg/story-017-flughafen.md`, `production/epics/datschiburg/story-018-fliegen.md`
