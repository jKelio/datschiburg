# Story 005: Spielstand

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 9`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Nach Beenden und Neustart sind geschaffte Missionen, Geld und Führerschein-Punkte wieder da.
- [ ] Auch die Restzeit eines Führerscheinentzugs bleibt, ein Neustart verkürzt sie nicht.
- [ ] Gespeichert wird von selbst: nach jeder Mission, Fahrt und jedem Punkt, und beim Beenden über das Pausenmenü.
- [ ] Ohne Spielstand beginnt ein neues Spiel.
- [ ] Ein beschädigter Spielstand führt nicht zum Absturz. Das Spiel beginnt neu und hebt die alte Datei als Kopie auf (Vorschlag).
- [ ] Mitten in einer Mission beendet, beginnt sie nach dem Neustart von vorn (Vorschlag).
- [ ] `--test` und `--fotos` lassen den echten Spielstand unangetastet.

---

## Implementation Notes

- Ablage unter `user://`, dort liegen heute schon die Bilder von F12.
- `scripts/main.gd` erkennt Prüfläufe an `--test` und `--fotos`. Dann eine eigene Datei benutzen oder gar nicht speichern.
- Eine Versionsnummer im Spielstand, damit spätere Aufgaben Felder ergänzen können.

---

## Out of Scope

- Mehrere Spielstände und „Neues Spiel“ im Menü: stehen nicht im Spielplan

---

## Files

- `scripts/savegame.gd` (neu)
- `scripts/main.gd`
- `scripts/missions.gd`
- `scripts/licence.gd`
- `werkzeuge/pruefung_spielstand.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_spielstand.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-001-pausenmenue.md`, `production/epics/datschiburg/story-003-erste-missionen.md`, `production/epics/datschiburg/story-004-fuehrerschein-punkte.md`
- Unlocks: `production/epics/datschiburg/story-018-schaden-am-auto.md`, `production/epics/datschiburg/story-022-weitere-berufe.md`, `production/epics/datschiburg/story-006-himmel-tag-und-nacht.md`
