# Story 008: Restliche Jakobervorstadt

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 12`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`, „Look and references“ und Features.*

- [ ] Die Jakobervorstadt ist ganz begehbar und befahrbar: Gelände, Häuser, Dächer, Straßen und Kanäle aus amtlichen Daten und OpenStreetMap.
- [ ] Das Jakobertor ist einzeln modelliert und von der Jakoberstraße aus sofort erkennbar.
- [ ] Fassaden folgen freien Fotos, wo es welche gibt, sonst sind sie geschätzt. Beschriebene Häuser stehen in `daten/fassaden.json`.
- [ ] Die Dächer sind aus dem Luftbild vermessen.
- [ ] Verkehr, Passanten, Ampeln, Möbel und Oberleitung wie in der Innenstadt.
- [ ] Der Übergang zum alten Gebiet hat weder Stufe noch Lücke.
- [ ] Die Hinweise auf OpenStreetMap und die Vermessungsverwaltung bleiben sichtbar.
- [ ] Neue Ansichten stehen in `VIEWS`, ihre Bilder sind angesehen, `--test` meldet „alles in Ordnung“.

---

## Implementation Notes

- Höhen- und Gebäudedaten dafür liegen schon in `daten/`. OpenStreetMap neu abrufen, mit größerem Ausschnitt in `daten/osm/*.txt`.
- Neues Wahrzeichen: Skript mit `FUSS`, Zeile in `WAHRZEICHEN`, Name in `City.LANDMARKS`, Umriss in `LANDMARKS` (`gebiet_bauen.gd`), Stufen in `City.STEPS`, Ansicht in `VIEWS`.
- Nach neuen `.gml` muss `dachdaten.py` laufen.
- Nach dem Kartenbau in `stadt.json` nachsehen, ob sich `parkplaetze` ohne Grund geändert hat.
- Fotos von Wikimedia Commons und Mapillary, nicht aus Google Street View. Mapillary hat hier 6585 Fotos, davon 598 seit 2022. Außerhalb des heutigen Gebiets haben 298 von 577 größeren Häusern eines in ihre Richtung, in einer Stichprobe von 20 waren davon nur 5 gut zu erkennen, oft stehen Bäume und Hecken davor (gezählt am 2026-12-30). Zugang und Regeln: siehe Story 011. Panoramax hat kein einziges Bild, die Denkmallisten der Wikipedia nur 21 Häuser außerhalb des heutigen Gebiets (gezählt am 2026-12-29). Am meisten helfen weiter eigene Fotos in `.bilder/fotos`, mit Straße und Hausnummer im Dateinamen.
- Die Augsburger Kahnfahrt (Ost 573, Nord 716) liegt 116 m nördlich des heutigen Kartenrands und kommt mit dazu.

---

## Out of Scope

- Alle weiteren Stadtteile: eigene Aufgaben ab Story 014
- Ruderboote an der Kahnfahrt: nur vorgeschlagen, vor dem Bauen fragen

---

## Files

- `daten/osm/*.txt`, `daten/fassaden.json`
- `werkzeuge/gebiet_bauen.gd`
- `werkzeuge/wahrzeichen.py`, `werkzeuge/jakobertor.py` (neu)
- `scripts/city.gd`
- `werkzeuge/selbsttest.gd` (`VIEWS`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder der neuen Ansichten in `production/qa/evidence/story-008-jakobervorstadt/`, mit Abnahme in `production/qa/evidence/story-008-jakobervorstadt-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-007-karte-nachladen.md`
- Unlocks: `production/epics/datschiburg/story-014-pfersee-antonsviertel.md`, `production/epics/datschiburg/story-017-textilviertel.md`, `production/epics/datschiburg/story-020-goeggingen.md`, `production/epics/datschiburg/story-023-oberhausen.md`, `production/epics/datschiburg/story-025-lechhausen.md`, `production/epics/datschiburg/story-026-hochzoll.md`, `production/epics/datschiburg/story-027-haunstetten.md`, `production/epics/datschiburg/story-028-stadtrand.md`
