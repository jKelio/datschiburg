# Story 005: Spielstand

> **Epic**: Datschiburg
> **Status**: Complete
> **Layer**: Foundation
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-30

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
- [ ] „Neues Spiel“ im Pausenmenü beginnt nach einer Rückfrage von vorn und hebt den alten Spielstand als Kopie auf. Ohne Bestätigung ändert sich nichts.

---

## Implementation Notes

- Ablage unter `user://`, dort liegen heute schon die Bilder von F12.
- `scripts/main.gd` erkennt Prüfläufe an `--test` und `--fotos`. Dann eine eigene Datei benutzen oder gar nicht speichern.
- Eine Versionsnummer im Spielstand, damit spätere Aufgaben Felder ergänzen können.
- „Neues Spiel“ im Pausenmenü kam am 2026-12-30 auf Wunsch dazu.
- Noch nicht geprüft: „Neues Spiel“ mit einem echten Gamepad, in einer exportierten Version und beim Start aus dem Godot-Editor. Laut Godot startet es dort nicht von selbst neu, sondern schließt sich nur.

---

## Out of Scope

- Mehrere Spielstände und das Zurückholen eines alten Stands im Spiel: stehen nicht im Spielplan

---

## Files

- `scripts/savegame.gd` (neu: liest und schreibt den Spielstand, prüft ihn beim Laden, hebt beschädigte und alte Stände als Kopie auf, startet für „Neues Spiel“ das Spiel neu)
- `scripts/main.gd` (lädt den Spielstand, aber nur bei einem gewöhnlichen Start)
- `scripts/missions.gd` (`restore`: Nach dem Laden stehen Personen und Dinge so, wie die letzte geschaffte Mission sie hinterlässt)
- `scripts/pause_menu.gd` („Neues Spiel“ mit Rückfrage, „Beenden“ speichert vorher)
- `README.md` (Absatz zum Speichern unter „Steuerung“)
- `werkzeuge/pruefung_spielstand.gd` (neu)
- `werkzeuge/pruefung_menue.gd` (vierter Eintrag im Menü)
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

---

## Completion Notes
**Completed**: 2026-12-30
**Criteria**: 8/8 passing (deferred: die eigene Spielprobe für die Kriterien 1, 2, 3, 4, 6 und 8)
**Deviations**: ADVISORY: „Neues Spiel“ ist nicht mit echtem Gamepad, in einer exportierten Version und beim Start aus dem Godot-Editor geprüft (TD-005). ADVISORY: `CLAUDE.md` nannte den Spielstand noch als offen, am selben Tag nachgetragen.
**Test Evidence**: `werkzeuge/pruefung_spielstand.gd` (52 von 52, ganzer Selbsttest am Stück 477 OK, dazu `menue` 24 OK); Bilder in `production/qa/evidence/story-005-spielstand/`
**Reviewed by**: self, no independent review

## Calls beyond the design
- Ein einziger Spielstand, `user://spielstand.json` (`savegame.gd`, `PATH`) · kept 2026-12-30
- Auch Taxifahrten und ein gekauftes Datschi werden gespeichert, Standort, laufende Fahrt und Einstellungen (Ton aus, Tageszeit, Raytracing) nicht (`savegame.gd`, `_state`) · kept 2026-12-30
- Auch Schließen des Fensters und Alt+F4 speichern (`savegame.gd`, `_notification`) · kept 2026-12-30
- Während eines Entzugs alle 10 s gespeichert, ein aufgeschobener oder beginnender Entzug zählt voll (`savegame.gd`, `TICK`, `_ban_left`) · kept 2026-12-30
- Die 5 sauberen Minuten bis zum Verfall eines Punkts beginnen nach jedem Start neu (nicht gespeichert, `licence.gd`) · kept 2026-12-30
- Beschädigt oder andere Version: neues Spiel, die Datei bleibt als Kopie, Hinweis nur in der Konsole (`savegame.gd`, `open`, `read`) · kept 2026-12-30
- Lässt sich die kaputte Datei nicht umbenennen, wird in diesem Lauf nicht gespeichert (`savegame.gd`, `open`) · kept 2026-12-30
- Kopien werden nie gelöscht (`savegame.gd`, `_keep`) · kept 2026-12-30
- „Neues Spiel“ steht zwischen „Ton“ und „Beenden“, die Rückfrage ersetzt das Menü, „Abbrechen“ ist vorgewählt, Esc, B und Start führen zurück (`pause_menu.gd`) · kept 2026-12-30
- Wortlaut der Rückfrage, die Knöpfe „Abbrechen“ und „Neu beginnen“ und die Meldung, wenn sich der alte Stand nicht aufheben lässt (`pause_menu.gd`, `QUESTION`, `STUCK`) · kept 2026-12-30
- Nach „Neu beginnen“ schließt sich das Fenster und öffnet neu (`savegame.gd`, `_restart`) · kept 2026-12-30
- Nach dem Laden keine Dialoge, der Auftrag steht sofort da, Personen und Dinge stehen wie nach der letzten Mission (`missions.gd`, `restore`, `_resume`) · kept 2026-12-30
- Ein gekauftes Datschi ist nach dem Laden gleich in den Händen (`missions.gd`, `restore`) · kept 2026-12-30
