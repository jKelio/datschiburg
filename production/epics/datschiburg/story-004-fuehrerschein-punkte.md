# Story 004: Führerschein-Punkte und Fahrgäste

> **Epic**: Datschiburg
> **Status**: Complete
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-29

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
- [ ] Bei 8 Punkten ist der Führerschein weg: Man steigt aus, kann 3 Minuten lang nicht ans Steuer, die Restzeit steht auf dem Bildschirm, danach stehen die Punkte auf 0. Für 3 € bekommt man ihn sofort zurück.
- [ ] Nach 5 Minuten am Steuer ohne Verstoß verfällt ein Punkt.
- [ ] Punkte gibt es auch beim freien Fahren ohne Fahrgast.
- [ ] Grobe Fahrweise (scharfes Bremsen, Unfälle, Rot) senkt das Trinkgeld, man sieht es bei der Abrechnung.
- [ ] Nach dem dritten Unfall einer Fahrt steigt der Fahrgast aus (Vorschlag). Die Fahrt ist verloren, es gibt kein Geld.
- [ ] Ein mitgeführtes Stück Datschi besänftigt ihn einmal, er bleibt sitzen. Datschi gibt es in der Bäckerei (Vorschlag).

---

## Implementation Notes

- Gerammte Verkehrsautos meldet schon `Driver.crash`. Für geparkte Autos, Bahnen und Wände fehlt eine Erkennung. Die Tempoänderung des eigenen Autos taugt dafür nicht: In scharfen Kurven ist sie so groß wie bei einem Aufprall. Es zählt nur, was der Wagen wirklich berührt.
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

- `scripts/licence.gd` (neu: Punkte, Entzug, Rückkauf für 3 €, Verfall; erkennt Rotlicht, scharfes Bremsen und Unfälle, diese an echten Berührungen)
- `scripts/taxi.gd` (Trinkgeld; der Fahrgast steigt nach dem dritten Unfall oder beim Entzug aus)
- `scripts/missions.gd` (Datschi kaufen, tragen und aufessen; der Entzug wartet auf das Ende der Mission; die Leute aus einer Mission gehen vor einer wartenden Bahn vorbei)
- `scripts/car.gd` (`seized` bremst den Wagen beim Entzug)
- `scripts/terrain.gd` (`body`: der Boden für die Physik, damit er nie als Hindernis zählt)
- `scripts/hud.gd` (Punktestand, Restzeit, Meldungen)
- `scripts/main.gd` (kein Einsteigen ohne Führerschein, E kauft Datschi oder den Führerschein zurück)
- `scripts/passerby.gd` (`bold`: geht vor einer stehenden Bahn vorbei)
- `scripts/tram.gd` (Fehler aus Aufgabe 002 behoben: Der Weg einer Bahn endet jetzt vor dem Auto, hinter dem sie wartet, sonst kam kaum jemand an die Türen)
- `README.md` (Einleitung, Tabelle unter „Steuerung“)
- `werkzeuge/pruefung_punkte.gd` (neu)
- `werkzeuge/pruefung_taxi.gd` (Trinkgeld, neue Prüfung mit einer Bahn hinter dem Taxi)
- `werkzeuge/pruefung_missionen.gd` (die Bahn kommt mit Reisetempo hinter dem Taxi an; Züge, Bahnen, Verkehr und Leute, die gerade vorbeikommen, werfen die Prüfung nicht mehr um)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, in den anderen Prüfungen sind die Strafen abgeschaltet, das Taxi steht nach der Prüfung der Zusammenstöße wieder an seinem Platz)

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

---

## Completion Notes
**Completed**: 2026-12-29
**Criteria**: 3/9 im Bild gesehen (3, 6, 7), 6 zurückgestellt (1, 2, 4, 5, 8, 9: die Person prüft sie beim Spielen). Zu allen neun gibt es Prüfungen im Selbsttest, auf dem Endstand bestanden.
**Deviations**: keine. Nebenbei ein Fehler aus Aufgabe 002 behoben (`tram.gd`, Bahn hinter dem Taxi).
**Test Evidence**: waived at qa.level minimal. Nach CLAUDE.md trotzdem vorhanden: `werkzeuge/pruefung_punkte.gd` (68 Prüfungen ohne Fehler), Bilder in `production/qa/evidence/story-004-fuehrerschein-punkte/`
**Reviewed by**: self, no independent review. Der GDScript-Fachagent hat nur den Stand vor der Nachbesserung geprüft.

Nach dem ersten Spielen gemeldet: Unfallpunkte in scharfen Kurven, ohne etwas zu treffen (behoben, seitdem zählen nur echte Berührungen), und der Wunsch, den Entzug für 3 € zu überspringen (eingebaut). Die Korrektur der Unfälle hat die Person noch nicht selbst gefahren.

## Calls beyond the design
- Rot zählt erst, wenn die Vorderräder über die Linie rollen (auch Rot-Gelb), je Kreuzung einmal, nichts, wenn eine befahrene Spur Grün hat (`scripts/licence.gd`, `_see_red`) · kept 2026-12-29
- Unfall nur, wenn man selbst in etwas hineinfährt, auch in Laternen, Bäume und Zäune; flaches Schrammen, Boden und Rampen nie; bis 3 s nach dem letzten Stoß derselbe (`scripts/licence.gd`, `_see_crash`) · kept 2026-12-29
- Scharfes Bremsen aus über 60 km/h kostet nur Trinkgeld; die 5 Minuten bis zum Verfall laufen nur am Steuer (`scripts/licence.gd`) · kept 2026-12-29
- Beim Entzug bremst der Wagen selbst und bleibt stehen, Verkehr und Bahnen warten dahinter, ein Fahrgast steigt ohne Zahlung aus (`scripts/licence.gd`, `scripts/taxi.gd`) · kept 2026-12-29
- Gute Fahrten bringen 20 % Trinkgeld, jeder grobe Fehler ein Drittel weniger (`scripts/taxi.gd`) · kept 2026-12-29
- Datschi gibt es erst nach Mission 2, höchstens ein Stück; E kauft erst den Datschi (`scripts/missions.gd`, `scripts/main.gd`) · kept 2026-12-29
- Mission 3 beginnt nicht ohne Führerschein, eine misslungene darf man mit N trotzdem wiederholen (`scripts/missions.gd`, `scripts/licence.gd`) · kept 2026-12-29
- Zurückkaufen geht an jedem Auto; der Punktestand steht unter dem Geld; „Mission 1“ verschwindet mit der Prüferin (`scripts/licence.gd`, `scripts/hud.gd`, `scripts/missions.gd`) · kept 2026-12-29
