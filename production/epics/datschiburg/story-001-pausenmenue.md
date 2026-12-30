# Story 001: Pausenmenü

> **Epic**: Datschiburg
> **Status**: Complete
> **Layer**: Presentation
> **Type**: UI
> **Estimate**: S
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-27

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 5`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Esc und Start am Gamepad halten das Spiel an und öffnen das Menü. Figur, Autos, Verkehr, Bahnen, Züge, Passanten, Ampeln und Tauben stehen still.
- [ ] Die Geräusche verstummen, solange das Menü offen ist, auch Motor und Glocken.
- [ ] Das Menü hat „Fortsetzen“, „Ton aus/an“ und „Beenden“, bedienbar mit Maus, Tastatur und Gamepad.
- [ ] „Fortsetzen“ oder nochmals Esc führt an dieselbe Stelle zurück, die Maus ist wieder gefangen, das Auto behält sein Tempo.
- [ ] „Ton“ schaltet wie die Taste M, beide zeigen denselben Stand.
- [ ] „Beenden“ schließt das Spiel.
- [ ] Ein Klick neben die Schaltflächen setzt das Spiel nicht fort und fängt die Maus nicht.
- [ ] Die Quellenangaben unten bleiben im Menü sichtbar (Lizenzpflicht).

---

## Implementation Notes

- Die Aktion `pause` gibt es schon. `scripts/main.gd`, `_unhandled_input`, gibt heute nur die Maus frei.
- Dort fängt jeder Mausklick die Maus wieder. Bei offenem Menü abschalten.
- Die Taste M liegt in `scripts/sound.gd`, `_unhandled_input`. Bei angehaltenem Baum bekommt der Knoten keine Eingaben, Menü und Taste sollten dieselbe Funktion benutzen.
- `get_tree().paused`, das Menü mit `PROCESS_MODE_ALWAYS`. Die Prüfung hängt unter `main` und braucht das auch, sonst hält sie sich selbst an.
- Ob laufende `AudioStreamPlayer` mit dem Baum pausieren, in 4.8 prüfen. Die Engine-Referenz endet bei 4.7.
- `--fotos` blendet das HUD aus. Das Bild vom Menü speichert deshalb die Prüfung mit `shot()`.

---

## Out of Scope

- Story 005: Spielstand
- Einstellungen für Grafik, Tasten oder Lautstärke: stehen nicht im Spielplan

---

## Files

- `scripts/pause_menu.gd` (neu)
- `scripts/main.gd`
- `scripts/sound.gd`
- `scripts/hud.gd` (eine Zeile in `note()`, stand nicht im Plan)
- `werkzeuge/pruefung_menue.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: UI
**Required evidence**:
- `werkzeuge/pruefung_menue.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bild des offenen Menüs in `production/qa/evidence/story-001-pausenmenue/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/datschiburg/story-005-spielstand.md`, `production/epics/datschiburg/story-006-himmel-tag-und-nacht.md`

---

## Completion Notes
**Completed**: 2026-12-27
**Criteria**: 8/8 passing (deferred: eigenes Ausprobieren, auch mit echtem Gamepad)
**Deviations**: Advisory: eine Zeile in `scripts/hud.gd` stand nicht im Plan; beim Öffnen steht der Mauszeiger auf „Ton“; Start am Gamepad aus einem anderen Fenster fängt bei offenem Menü die Maus; Wind, Wasser und Blinker laufen im Menü weiter; README und Spielplan („Controls“) nennen für Esc noch „Maus freigeben“
**Test Evidence**: `production/qa/evidence/story-001-pausenmenue/pausenmenue.png`, dazu `werkzeuge/pruefung_menue.gd`
**Reviewed by**: self, no independent review (Solo-Modus); die Engine-Prüfung zweier Fachagenten lief in `/dev-story`

## Calls beyond the design
- Das Bild ist im Menü zu 60 % abgedunkelt (`#221c26`), die Schaltflächen sind Godots Standard (320 breit, Schrift 30) ohne Überschrift (`scripts/pause_menu.gd`) · kept 2026-12-27
- Minikarte, Ortsname, Tacho und Hinweise bleiben hell über dem Menü (`scripts/pause_menu.gd`, `layer = 0`) · kept 2026-12-27
- Die Ton-Schaltfläche zeigt den Stand: „Ton an“ heißt, der Ton läuft (`scripts/sound.gd`, `mute_text`) · kept 2026-12-27
- „Fortsetzen“ ist beim Öffnen gewählt, A bestätigt an jedem Gamepad, Start schließt auch, B tut nichts (`scripts/pause_menu.gd`) · kept 2026-12-27
- Taste M wirkt auch im Menü, nach dem Schließen ist die Maus immer gefangen (`scripts/pause_menu.gd`) · kept 2026-12-27
- Im offenen Menü speichert F12 kein Bild, beim Fensterwechsel hält das Spiel nicht von selbst an (`scripts/main.gd`) · kept 2026-12-27
- Das Menü macht keine Geräusche (`scripts/pause_menu.gd`) · kept 2026-12-27
