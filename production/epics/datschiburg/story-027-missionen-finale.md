# Story 027: Übrige Missionen und Finale

> **Epic**: Datschiburg
> **Status**: Blocked — BLOCKED: Die Missionen zwischen Mission 3 und dem Finale sind noch nicht entworfen (`design/game-brief.md`, „Story“)
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 31`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Die Geschichte führt lückenlos von Mission 3 bis zum Finale. Die Zwischenmissionen stehen vor dem Bauen im Spielplan.
- [ ] Finale: Am Stadtrand wird gebacken, das riesige Blech muss von dort auf den Rathausplatz.
- [ ] Backkette und Streife sind hinter einem her.
- [ ] Ist das Blech hin, misslingt das Finale und lässt sich sofort wiederholen.
- [ ] Sind Rezept, Zwetschgen und Blech auf dem Rathausplatz, ist die Geschichte geschafft und das freie Spiel geht weiter.
- [ ] Am Ziel steht die Friedenstafel auf dem Rathausplatz (Vorschlag).

---

## Implementation Notes

- Zum Entsperren die Zwischenmissionen in `design/game-brief.md` beschreiben, dann den Status auf Ready setzen.
- Solange Story 030 fehlt, liegt der „Stadtrand“ am Rand des Gebiets, das dann schon gebaut ist.

---

## Out of Scope

- Zwischenszenen mit Mimik (im Spielplan ausgeschlossen)

---

## Files

- `scripts/missions.gd`
- `scripts/main.gd`, `scripts/hud.gd`
- `werkzeuge/pruefung_finale.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_finale.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder des Finales in `production/qa/evidence/story-027-missionen-finale/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-003-erste-missionen.md`, `production/epics/datschiburg/story-019-verfolger-polizei.md`, `production/epics/datschiburg/story-024-schusswaffen.md`
- Unlocks: None
