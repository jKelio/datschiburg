# Story 021: Schusswaffen

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 25`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Rechte Maustaste zielt mit Fadenkreuz, linke schießt. Genug Treffer töten einen Gegner.
- [ ] Mauern, Autos und Säulen decken, Kugeln gehen nicht hindurch.
- [ ] Man kann in Deckung gehen (Vorschlag: ducken mit Strg).
- [ ] Munition ist begrenzt und kostet Geld.
- [ ] Gegner der Backkette schießen zurück und suchen selbst Deckung.
- [ ] Nach einem Schuss schießt die Streife zurück.
- [ ] Passanten fliehen, Kugeln treffen sie nicht.
- [ ] Wer selbst zu oft getroffen wird, wacht vor der Bäckerei auf und verliert Geld. Eine laufende Mission ist misslungen.

---

## Implementation Notes

- `Pistol_Aim_Neutral`, `Pistol_Shoot`, `Pistol_Reload`, `Death01`, `Crouch_Idle_Loop` und `Crouch_Fwd_Loop` liegen in `figur.glb`. In `Figure.UPRIGHT` eintragen, dort ohne die Endung `_Loop`.
- Hauswände und Dächer halten Strahlen nur von außen auf. Ein Schuss aus dem Inneren eines Hauses ginge durch.
- Waffen frei gestaltet, ohne echte Marken oder Modelle.
- Offen: wie deutlich Treffer und Tod gezeigt werden (Blut, wie lange jemand liegen bleibt). Vor dem Bauen klären.

---

## Out of Scope

- Sprengstoff und Fahrzeugwaffen: stehen nicht im Spielplan

---

## Files

- `scripts/weapon.gd` (neu)
- `scripts/combat.gd`, `scripts/fighter.gd`
- `scripts/player.gd`, `scripts/camera_rig.gd`
- `scripts/figure.gd`
- `scripts/police.gd`
- `scripts/hud.gd`, `scripts/sound.gd`
- `project.godot` (Tasten)
- `werkzeuge/requisiten.py`, `werkzeuge/toene.py`
- `werkzeuge/pruefung_schuss.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_schuss.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder mit Fadenkreuz und Deckung in `production/qa/evidence/story-021-schusswaffen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-016-verfolger-polizei.md`, `production/epics/datschiburg/story-019-backstuben-waffen.md`
- Unlocks: `production/epics/datschiburg/story-024-missionen-finale.md`
