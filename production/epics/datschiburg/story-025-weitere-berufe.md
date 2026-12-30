# Story 025: Weitere Berufe

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 29`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. Welche Berufe es werden, ist selbst ein Vorschlag. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] In der Bäckerei kann man einen Lieferauftrag annehmen (Vorschlag). Das Ziel wird nur genannt, nichts ist markiert.
- [ ] Ausliefern geht mit dem Auto und zu Fuß, Ziele in engen Gassen erreicht man nur zu Fuß.
- [ ] Kommt die Lieferung rechtzeitig und heil an, gibt es Geld, sonst weniger.
- [ ] Die Straßenbahn übernimmt man an einer Haltestelle (Vorschlag) und steuert Fahren und Bremsen selbst, lenken muss man nicht.
- [ ] Wer höchstens 3 m neben der Haltemarke hält (Vorschlag), bekommt den vollen Lohn, sonst weniger.
- [ ] Zu frühes oder zu spätes Abfahren kostet Lohn.
- [ ] Die anderen Bahnen, der Verkehr und die Passanten laufen dabei weiter.

---

## Implementation Notes

- Bahnen folgen ihrer Kurve (`scripts/tram.gd`, `_stops`, `STOP`). Linien stehen in `city.data.linien`.
- Zielliste und Fragen nach dem Weg aus Story 002 mitnutzen.
- Eine Bahn in Handsteuerung muss weiter vor den anderen bremsen (`_look_ahead`).

---

## Out of Scope

- Lenken der Straßenbahn und Weichen stellen
- Mitfahren als Fahrgast (im Spielplan offen)

---

## Files

- `scripts/delivery.gd` (neu)
- `scripts/tram.gd`
- `scripts/main.gd`
- `scripts/hud.gd`
- `werkzeuge/pruefung_berufe.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_berufe.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder von Lieferung und Führerstand in `production/qa/evidence/story-025-weitere-berufe/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-002-taxi-ohne-navi.md`, `production/epics/datschiburg/story-005-spielstand.md`
- Unlocks: None
