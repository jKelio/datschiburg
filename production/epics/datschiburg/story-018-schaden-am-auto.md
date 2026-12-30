# Story 018: Schaden am Auto

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 22`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`, „Goal & fail state“. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Nach einem Unfall ab 10 km/h hat das Auto an der getroffenen Seite sichtbare Beulen.
- [ ] Mit dem Schaden sinken Beschleunigung und Höchsttempo, bei vollem Schaden auf die Hälfte (Vorschlag), nie auf null.
- [ ] Der Schaden bleibt am Auto, auch nach Aus- und Einsteigen.
- [ ] Die Reparatur kostet Geld, danach sind Beulen und Motor wie neu (Vorschlag: an einer Werkstatt anhalten).
- [ ] Reicht das Geld nicht, bleibt der Schaden, und man kann weiterfahren.
- [ ] Alle Modelle aus `Car.MODELS` zeigen Schaden.
- [ ] Der Spielstand merkt sich den Schaden des eigenen Taxis.

---

## Implementation Notes

- Die Unfallerkennung aus Story 004 benutzen.
- Fahrwerte `pull` und `top` stehen in `Car.MODELS`.
- Beulen lassen sich eher im `fahrzeug.gdshader` verschieben als als eigene Netze bauen. Blinker und Bremslichter erkennt der Shader an den Stoffen, das muss bleiben.
- Die Kollisionskästen bleiben, der Selbsttest vergleicht Tabelle und Netz.

---

## Out of Scope

- Verletzungen der Fahrer
- Abfallende Teile: stehen nicht im Spielplan

---

## Files

- `scripts/car.gd`
- `shaders/fahrzeug.gdshader`
- `scripts/savegame.gd`
- `scripts/hud.gd`
- `werkzeuge/pruefung_schaden.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_schaden.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder beschädigter Autos in `production/qa/evidence/story-018-schaden-am-auto/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-004-fuehrerschein-punkte.md`, `production/epics/datschiburg/story-005-spielstand.md`
- Unlocks: None
