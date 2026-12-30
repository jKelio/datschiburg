# Story 014: Pfersee und Antonsviertel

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

*From `design/game-brief.md`, „Look and references“, Features und Build order. „(Vorschlag)“ steht für Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Der Stadtteil erfüllt, was Story 008 für die Jakobervorstadt verlangt.
- [ ] Bekannte Bauten sind einzeln modelliert, etwa Herz-Jesu in Pfersee (Vorschlag).
- [ ] Der Übergang zu den Nachbarn hat weder Stufe noch Lücke.
- [ ] Startzeit und Grafikspeicher bleiben in den Grenzen von Story 007.
- [ ] Danach ist das Spiel spielbar, `--test` meldet „alles in Ordnung“.

---

## Implementation Notes

- Augsburg hat rund 147 km², das Spielgebiet heute 2,56 km². Außerhalb der 12 km², für die Daten schon vorliegen, Höhenmodell, Gebäude und Luftbild neu laden (Quellen in der README und im Kopf von `dachdaten.py`).
- Fotos als Vorlage: Panoramax hat in Pfersee mindestens 1000 Bilder und im Antonsviertel 98, die Denkmallisten der Wikipedia 23 und 45 Baudenkmäler mit Foto (gezählt am 2026-12-29). Mapillary hat in Pfersee 24.766 Fotos, davon 440 seit 2022, und im Antonsviertel 2774 Fotos, davon 733 seit 2022 (gezählt am 2026-12-30). Google Street View scheidet aus.
- Die amtlichen Daten sind größtenteils schon heruntergeladen.

---

## Out of Scope

- Gebäude betreten (im Spielplan offen)

---

## Files

- `daten/osm/*.txt`, `daten/fassaden.json`
- `werkzeuge/gebiet_bauen.gd`, `werkzeuge/wahrzeichen.py` und neue Bauten
- `scripts/city.gd`
- `werkzeuge/selbsttest.gd` (`VIEWS`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder der neuen Ansichten in `production/qa/evidence/story-014-pfersee-antonsviertel/`, mit Abnahme in `production/qa/evidence/story-014-pfersee-antonsviertel-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-008-jakobervorstadt.md`
- Unlocks: None
