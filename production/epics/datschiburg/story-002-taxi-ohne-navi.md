# Story 002: Taxi ohne Navi

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 6`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Zu Beginn steht neben der Figur ein Taxi statt des Kompaktwagens.
- [ ] Hält man mit dem leeren Taxi, kommt nach wenigen Sekunden ein Fahrgast und steigt sichtbar ein (Vorschlag).
- [ ] Der Fahrgast nennt sein Ziel beim Namen, der Auftrag bleibt als Text auf dem Bildschirm.
- [ ] Weder Minikarte noch Bild zeigen, wo das Ziel liegt.
- [ ] Hält man auf der genannten Straße oder dem Platz, bei Bauten im Umkreis von 30 m (Vorschlag), steigt der Fahrgast aus und zahlt. Das Geld steht auf dem Bildschirm.
- [ ] Der Fahrpreis richtet sich nach der Luftlinie, Umwege bringen nicht mehr (Vorschlag).
- [ ] Jedes mögliche Ziel ist mit dem Auto erreichbar.
- [ ] Die ersten Fahrten führen zu Wahrzeichen, später kommen Straßen und Gassen dazu.
- [ ] Zu Fuß oder aus dem stehenden Taxi kann man einen Passanten nach dem Weg fragen.
- [ ] Der Gefragte bleibt stehen, dreht sich zum Ziel, zeigt hin und sagt einen kurzen Satz. Die Richtung ist die Luftlinie (Vorschlag).

---

## Implementation Notes

- Straßen und Plätze stehen in `stadt.json` (`orte`, 283 Namen mit Punkten). `Hud.place_at` und `Hud.street_near` suchen darin. Bauten wie Dom oder Rathaus fehlen dort und brauchen eine eigene Liste.
- 57 dieser Orte haben keine Fahrspur in 15 m Nähe. Vor dem Aufnehmen prüfen, ob das Taxi hinkommt.
- Das Modell `taxi` steht in `Car.MODELS`, drei Taxis stehen schon an festen Plätzen (`CAR_WISHES` in `scripts/main.gd`).
- `Car.MODELS` kennt nur den Fahrersitz (`seat`), der Fahrgast braucht einen Platz hinten. Vorbild `Car.seat_driver` mit `Figure.still`, ohne Grafik bleibt das Netz leer.
- `E` steigt im stehenden Auto aus. Fragen braucht eine eigene Taste (Vorschlag F) mit Hinweis, nur wenn jemand in Reichweite ist.
- Passanten: `Crowd.near` findet sie, `Passerby.wait` hält sie an. Eine Bewegung zum Zeigen fehlt, `Interact` aus `figur.glb` ist nicht ausprobiert. Neue Bewegungen in `Figure.UPRIGHT` eintragen.
- Vor dem plötzlichen Hinstellen eines Fahrgasts `Crowd.is_in_way` fragen.
- Zufall mit festem Start wie in `Traffic.setup`, damit die Prüfung wiederholbar ist.
- Prüfung: Nach dem Versetzen der Spielfigur zwei `process_frame` abwarten.
- Preise und Umkreise als Konstanten im Skript.

---

## Out of Scope

- Story 003: Missionen und Gespräche während der Fahrt
- Story 004: Trinkgeld nach Fahrweise, Aussteigen aus Ärger
- Story 005: Geld speichern
- Linie oder Punkt zum Ziel auf der Minikarte (im Spielplan ausgeschlossen)

---

## Files

- `scripts/taxi.gd` (neu)
- `scripts/main.gd`
- `scripts/hud.gd`
- `scripts/car.gd`
- `scripts/passerby.gd`, `scripts/crowd.gd`
- `scripts/figure.gd`
- `project.godot` (Taste zum Fragen)
- `werkzeuge/pruefung_taxi.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_taxi.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder von Auftrag, Fahrgast und zeigendem Passanten in `production/qa/evidence/story-002-taxi-ohne-navi/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/datschiburg/story-003-erste-missionen.md`, `production/epics/datschiburg/story-004-fuehrerschein-punkte.md`, `production/epics/datschiburg/story-010-weitere-berufe.md`
