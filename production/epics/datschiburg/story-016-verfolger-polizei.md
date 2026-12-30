# Story 016: Verfolger und Polizeistreife

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 20`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Streife und Lieferwagen der Backkette fahren frei, auch durch Gassen und über Plätze, und bleiben nirgends dauerhaft hängen.
- [ ] Ein Verstoß, den eine Streife sieht (Vorschlag: bis 60 m, kein Haus dazwischen), löst eine Verfolgung aus.
- [ ] Punkte gibt es jetzt nur noch für Verstöße, die eine Streife sieht.
- [ ] Stellt die Streife den Spieler, muss er anhalten und zahlt ein Bußgeld (Vorschlag).
- [ ] Man kann entkommen: 20 Sekunden außer Sicht beenden die Verfolgung (Vorschlag).
- [ ] Ein Stück Datschi stimmt die Streife einmal milde (Vorschlag).
- [ ] In Missionen verfolgen die Lieferwagen das Taxi und drängen es ab.
- [ ] Passanten werden nicht überfahren: Sie springen weg wie heute, Verfolger bremsen oder weichen aus.
- [ ] Höchstens zwei Streifen und zwei Lieferwagen zugleich. Die Verfolgung kostet auf dem Messrechner höchstens 1 ms je Bild (Vorschlag).

---

## Implementation Notes

- `Driver` (`scripts/driver.gd`) fährt eingefroren auf der Spur. Verfolger sind `Car` mit Physik wie das eigene Auto, gelenkt vom Programm.
- Für den groben Weg eignet sich das Spurnetz aus `strassen.json` mit seinen Anschlüssen, nah am Ziel fahren sie frei.
- Tempo immer über `Car.motion()`.
- Vor dem Hinstellen eines Wagens `Crowd.is_in_way` fragen.
- Streifenwagen ohne Landeswappen und echte Marke. Neue Modelle kommen aus `werkzeuge/autos.py`, das Martinshorn aus `werkzeuge/toene.py`.

---

## Out of Scope

- Story 018: Schaden am Auto
- Story 021: Schüsse aus der Streife

---

## Files

- `scripts/chaser.gd` (neu)
- `scripts/police.gd` (neu)
- `scripts/traffic.gd`
- `scripts/licence.gd`
- `scripts/car.gd`
- `scripts/sound.gd`
- `werkzeuge/autos.py`, `werkzeuge/toene.py`
- `werkzeuge/pruefung_verfolger.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_verfolger.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder einer Verfolgung in `production/qa/evidence/story-016-verfolger-polizei/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-004-fuehrerschein-punkte.md`
- Unlocks: `production/epics/datschiburg/story-019-backstuben-waffen.md`, `production/epics/datschiburg/story-021-schusswaffen.md`, `production/epics/datschiburg/story-024-missionen-finale.md`
