# Story 003: Die ersten drei Missionen

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 7`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`, Abschnitt „Story“. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Mission 1 „Taxischein“: Eine Prüferin sitzt im Taxi und nennt nacheinander drei Wahrzeichen, das erste ist der Dom. Nichts ist markiert. Nach dem dritten ist die Mission geschafft.
- [ ] Danach steigt die Bäckerin ein und erzählt, dass ihr Rezept verschwunden ist.
- [ ] Mission 2 „Die Marktfrau weiß was“: Die Bäckerin beschreibt den Weg zum Stadtmarkt nur mit Worten. Die Marktfrau erzählt erst, wenn man ihr ein Stück Datschi bringt.
- [ ] Mission 3 „Zwetschgen am Gleis“: Am Hauptbahnhof kommt ein Zug mit der Ladung an, sie muss vor Ablauf der Zeit ins Lechviertel.
- [ ] Harte Stöße beschädigen die Ladung. Ist sie hin, misslingt die Mission.
- [ ] Aus demselben Zug steigen die Schläger der Backkette. Hier sieht man sie nur.
- [ ] Gesprochenes steht während der Fahrt als Text auf dem Bildschirm und verschwindet von selbst.
- [ ] Eine misslungene Mission lässt sich sofort wiederholen, ohne das Spiel neu zu starten.
- [ ] Die Missionen folgen aufeinander. Dazwischen kann man frei fahren und Taxi fahren.
- [ ] Auf dem Bildschirm steht, wie viele Tage bis zum Friedensfest bleiben. Weiter zählt nur eine geschaffte Mission, nicht die Uhr (Vorschlag).

---

## Implementation Notes

- Stadtmarkt: `Crowd.PLACES` führt ihn bei Ost −185, Süd 70. Das Lechviertel zeigt die Ansicht `lechviertel` in `VIEWS`.
- Züge führt `scripts/railway.gd` (`PLAN`). Die Zeilen stehen in der Reihenfolge der `fahrwege` in `gleise.json`.
- Harte Stöße erkennt man an der Tempoänderung des eigenen Autos. Story 004 braucht dasselbe, also nur einmal bauen.
- Texte als Konstanten in GDScript, keine eigenen Datendateien.
- Die Backkette ist frei erfunden, keine echte Firma und keine lebende Person.
- Alle neuen Figuren sind erwachsen und bekleidet, Mimik gibt es nicht.

---

## Out of Scope

- Story 004: Punkte und Fahrgäste, die aussteigen
- Story 007: Schaden am Auto
- Story 008: Kämpfe mit den Schlägern
- Story 012: die übrigen Missionen und das Finale

---

## Files

- `scripts/missions.gd` (neu)
- `scripts/taxi.gd`
- `scripts/hud.gd`
- `scripts/main.gd`
- `scripts/railway.gd`
- `werkzeuge/pruefung_missionen.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_missionen.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Je Mission ein Bild in `production/qa/evidence/story-003-erste-missionen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-002-taxi-ohne-navi.md`
- Unlocks: `production/epics/datschiburg/story-005-spielstand.md`, `production/epics/datschiburg/story-012-missionen-finale.md`
