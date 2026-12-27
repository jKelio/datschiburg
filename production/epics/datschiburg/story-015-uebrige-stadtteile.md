# Story 015: Alle übrigen Stadtteile

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

**Zu groß für eine Aufgabe.** Vor `/dev-story` je Stadtteil eine eigene Aufgabe anlegen.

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

*From `design/game-brief.md`, „Look and references“, Features und Build order. „(Vorschlag)“ steht für Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Jeder Stadtteil erfüllt, was Story 014 für die Jakobervorstadt verlangt.
- [ ] Reihenfolge: Antonsviertel und Pfersee, dann Textilviertel, Göggingen, Oberhausen, Lechhausen, Hochzoll, Haunstetten, zuletzt der Stadtrand.
- [ ] Nach jedem Stadtteil ist das Spiel spielbar, `--test` meldet „alles in Ordnung“.
- [ ] Bekannte Bauten sind einzeln modelliert, etwa Herz-Jesu in Pfersee, der Glaspalast und das Kurhaus Göggingen (Vorschlag).
- [ ] Startzeit und Grafikspeicher bleiben in den Grenzen von Story 013.

---

## Implementation Notes

- Augsburg hat rund 147 km², das Spielgebiet heute 2,56 km².
- Außerhalb der 12 km², für die Daten schon vorliegen, Höhenmodell, Gebäude und Luftbild neu laden (Quellen in der README und im Kopf von `dachdaten.py`).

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
- Bilder je Stadtteil in `production/qa/evidence/story-015-uebrige-stadtteile/`, mit Abnahme in `production/qa/evidence/story-015-uebrige-stadtteile-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-014-jakobervorstadt.md`
- Unlocks: None
