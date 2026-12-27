# Story 014: Restliche Jakobervorstadt

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 18`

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
- Fotos von Wikimedia Commons und Panoramax, nicht aus Google Street View.

---

## Out of Scope

- Story 015: alle weiteren Stadtteile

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
- Bilder der neuen Ansichten in `production/qa/evidence/story-014-jakobervorstadt/`, mit Abnahme in `production/qa/evidence/story-014-jakobervorstadt-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-013-karte-nachladen.md`
- Unlocks: `production/epics/datschiburg/story-015-uebrige-stadtteile.md`
