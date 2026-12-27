# Story 004: Führerschein-Punkte und Fahrgäste

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 8`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`, „Goal & fail state“. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Überfährt das eigene Auto bei Rot die Haltlinie, gibt es 2 Punkte (Vorschlag). Warten vor Rot gibt keine.
- [ ] Ein Unfall ab 10 km/h mit Auto, Bahn oder Wand gibt 2 Punkte (Vorschlag), leichtes Anstoßen keine. Ein Unfall zählt nur einmal.
- [ ] Der Punktestand steht auf dem Bildschirm, jeder Zuwachs wird mit Grund gemeldet.
- [ ] Bei 8 Punkten ist der Führerschein weg: Man steigt aus, kann 3 Minuten lang nicht ans Steuer, die Restzeit steht auf dem Bildschirm, danach stehen die Punkte auf 0.
- [ ] Nach 5 Minuten am Steuer ohne Verstoß verfällt ein Punkt.
- [ ] Punkte gibt es auch beim freien Fahren ohne Fahrgast.
- [ ] Grobe Fahrweise (scharfes Bremsen, Unfälle, Rot) senkt das Trinkgeld, man sieht es bei der Abrechnung.
- [ ] Nach dem dritten Unfall einer Fahrt steigt der Fahrgast aus (Vorschlag). Die Fahrt ist verloren, es gibt kein Geld.
- [ ] Ein mitgeführtes Stück Datschi besänftigt ihn einmal, er bleibt sitzen. Datschi gibt es in der Bäckerei (Vorschlag).

---

## Implementation Notes

- Gerammte Verkehrsautos meldet schon `Driver.crash`. Für geparkte Autos, Bahnen und Wände fehlt eine Erkennung, etwa über die Tempoänderung des eigenen Autos.
- `Signals` kennt je Gruppe die Haltlinien (`halts`), `_note_player` sucht die passenden schon. Anlagen weiter als `Signals.REACH` ruhen.
- Bis es Streifen gibt, zählt jeder Verstoß. Die Frage „wird das gesehen?“ an einer einzigen Stelle beantworten, Story 006 ändert nur diese.
- Werte als Konstanten im Skript.
- Prüfung: Autos nur einmal anschieben, Tempo der Verkehrsautos über `Car.motion()`.

---

## Out of Scope

- Story 005: Punkte speichern
- Story 006: Polizei und „nur was eine Streife sieht“
- Story 007: Beulen und Motorschaden

---

## Files

- `scripts/licence.gd` (neu)
- `scripts/car.gd`
- `scripts/driver.gd`
- `scripts/signals.gd`
- `scripts/main.gd`
- `scripts/taxi.gd`
- `scripts/hud.gd`
- `werkzeuge/pruefung_punkte.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- `werkzeuge/pruefung_punkte.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-002-taxi-ohne-navi.md`
- Unlocks: `production/epics/datschiburg/story-005-spielstand.md`, `production/epics/datschiburg/story-006-verfolger-polizei.md`, `production/epics/datschiburg/story-007-schaden-am-auto.md`
