# Story 019: Prügeleien und Waffen aus der Backstube

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 23`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Zu Fuß schlägt die linke Maustaste zu, mit Fäusten oder Nudelholz. Gegner der Backkette schlagen zurück.
- [ ] Nach genug Treffern geht ein Gegner k. o. und bleibt liegen. Daran stirbt niemand.
- [ ] Das Backblech fängt Schläge von vorn ab, solange man es hält.
- [ ] Die Zwetschgenschleuder trifft auf Abstand, gezielt wird mit der rechten Maustaste.
- [ ] Mehl nimmt Verfolgern für einige Sekunden die Sicht.
- [ ] Zwetschgenmus auf der Straße bringt Autos ins Rutschen.
- [ ] Wer selbst k. o. geht, wacht vor der Bäckerei auf und verliert Geld. Eine laufende Mission ist misslungen.
- [ ] Passanten laufen vor einer Schlägerei weg, treffen kann man sie nicht.
- [ ] Sieht eine Streife die Schlägerei oder ruft jemand die Polizei, verfolgt sie einen.

---

## Implementation Notes

- `Punch_Jab`, `Punch_Cross`, `Hit_Chest`, `Hit_Head` und `Roll` liegen ungenutzt in `figur.glb`. In `Figure.UPRIGHT` eintragen, sonst werden sie beim Start entfernt.
- `scripts/main.gd` fängt bei jedem Mausklick die Maus. Geschlagen wird nur, wenn sie schon gefangen ist.
- Nudelholz und Backblech kommen aus `werkzeuge/requisiten.py`.
- Passanten liegen auf Kollisionsebene 8, sie weichen über `Passerby` selbst aus.
- Das Ausweichen der Verfolger aus Story 016 mitnutzen.

---

## Out of Scope

- Story 021: Schusswaffen und Sterben

---

## Files

- `scripts/combat.gd` (neu)
- `scripts/fighter.gd` (neu)
- `scripts/player.gd`
- `scripts/figure.gd`
- `scripts/passerby.gd`
- `scripts/police.gd`
- `scripts/hud.gd`, `scripts/sound.gd`
- `project.godot` (Tasten)
- `werkzeuge/requisiten.py`, `werkzeuge/toene.py`
- `werkzeuge/pruefung_kampf.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_kampf.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder einer Schlägerei in `production/qa/evidence/story-019-backstuben-waffen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-016-verfolger-polizei.md`
- Unlocks: `production/epics/datschiburg/story-021-schusswaffen.md`
