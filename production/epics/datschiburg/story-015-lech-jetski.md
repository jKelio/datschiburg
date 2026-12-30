# Story 015: Der Lech mit Jetski

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 19`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Der Lech ist zwischen Eisenbahnerwehr und Wolfzahnauwehr befahrbar, das sind knapp 5 km.
- [ ] Beide Ufer und alle Brücken dazwischen sind da, vom Wasser aus sieht man keine Lücke in der Stadt.
- [ ] Am Ufer liegen Jetskis (Vorschlag). Man steigt sichtbar auf und ab, wie beim Auto mit E.
- [ ] Der Jetski liegt auf genau den Wellen, die man sieht, springt über sie und legt sich in die Kurve.
- [ ] Flussabwärts ist man schneller als flussaufwärts.
- [ ] Wer herunterfällt, schwimmt und kann wieder aufsteigen.
- [ ] Über die Wehre kommt man nicht, vorher warnt etwas Sichtbares (Vorschlag: eine Bojenkette).
- [ ] Motor, Wellen und Gischt sind zu hören und zu sehen.

---

## Implementation Notes

- Der Fluss liegt 488 m außerhalb der Karte, am nächsten bei Ost 882, Nord 998. Eisenbahnerwehr bei (2897, −1377), Wolfzahnauwehr bei (−36, 2395).
- Brücken dazwischen: Eisenbahn (2260, −15), Amagasaki-Allee (1960, 302), Ulrichsbrücke (1130, 795) und die Hauptstraße bei (420, 1470).
- Wellen nach Gerstner einmal beschreiben und in Shader und Physik gleich rechnen (Wasserhöhe und Strömung aus Story 009).
- Freie Gestaltung ohne echte Marke. Modell aus `werkzeuge/autos.py` mit dem Baukasten `blech.py`.

---

## Out of Scope

- Die Stadtteile hinter den Ufern: Story 017 und 025
- Rennen und Aufträge auf dem Wasser: stehen nicht im Spielplan

---

## Files

- `scripts/jetski.gd` (neu)
- `scripts/water.gd`, `scripts/player.gd`, `scripts/main.gd`, `scripts/sound.gd`
- `shaders/wasser.gdshader`
- `werkzeuge/autos.py`, `werkzeuge/toene.py`, `werkzeuge/gebiet_bauen.gd`
- `daten/osm/*.txt`
- `werkzeuge/pruefung_jetski.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, `VIEWS`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_jetski.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder von Fahrt, Sprung und beiden Ufern in `production/qa/evidence/story-015-lech-jetski/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-007-karte-nachladen.md`, `production/epics/datschiburg/story-009-wasser-schwimmen.md`
- Unlocks: None
