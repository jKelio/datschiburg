# Story 002: Taxi ohne Navi

> **Epic**: Datschiburg
> **Status**: Complete
> **Layer**: Core
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-28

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
- `scripts/passerby.gd`
- `scripts/crowd.gd`
- `scripts/figure.gd`
- `shaders/tuer.gdshaderinc` (neu, dreht die hinteren Türen)
- `shaders/fahrzeug.gdshader`
- `shaders/scheibe.gdshader`
- `project.godot` (Aktion `fragen`: Taste F, Gamepad X)
- `README.md` (Tabelle unter „Steuerung“)
- `assets/fahrzeuge/limousine.glb` (erzeugt mit `autos.py`, die hinteren Türen sind abgetrennt)
- `werkzeuge/autos.py`
- `werkzeuge/blech.py`
- `werkzeuge/geo.py`
- `werkzeuge/pruefung_taxi.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, in den anderen Prüfungen ist das Taxi abgeschaltet)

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

---

## Completion Notes
**Completed**: 2026-12-28
**Criteria**: 10/10 passing
**Deviations**: Advisory: halb offen zeigt die Tür eine kleine Spitze an der hinteren Fensterecke, ganz nah ist eine feine Naht zu sehen; nicht geprüft sind Beenden mit Fahrgast an Bord, Wechsel zwischen mehreren Taxis und ein Fahrgast, der die Tür nicht erreicht
**Test Evidence**: `production/qa/evidence/story-002-taxi-ohne-navi/`, dazu `werkzeuge/pruefung_taxi.gd`
**Reviewed by**: self, no independent review (Solo-Modus); die Engine-Prüfung der Fachagenten lief in `/dev-story`

## Calls beyond the design
- Der Fahrgast kommt nach 2 s Halten, auch an roten Ampeln, und gibt nach 15 s auf oder wenn das Taxi über 1 m rollt (`scripts/taxi.gd`, `HAIL`, `PATIENCE`, `ROLLS`) · kept 2026-12-27
- Sätze „Zum …, bitte.“ und „Danke!“, Aussteigen nach 1 s am Ziel; die Fahrt lässt sich nicht abbrechen, im verlassenen Taxi wartet der Fahrgast unbegrenzt (`scripts/taxi.gd`, `HOLD`) · kept 2026-12-27
- Fragen nur mit Auftrag, bis 3,5 m, mit F oder Gamepad X; Antwort „<Ziel>? Da lang.“ mit Zeigegeste von 4 s (`scripts/taxi.gd`, `scripts/figure.gd`) · kept 2026-12-27
- Auftrag oben in der Mitte, Geld oben rechts auch ohne Fahrt, Gesagtes bleibt 4 s (`scripts/hud.gd`) · kept 2026-12-27
- Einsteigen knapp 6 s, Aussteigen knapp 5 s; die Tür geht von selbst auf, ohne Hand am Griff und ohne Geräusch, innen schlicht dunkel (`scripts/taxi.gd`, `scripts/car.gd`, `shaders/tuer.gdshaderinc`) · kept 2026-12-28
- Das Ziel wird erst bei geschlossener Tür genannt, bezahlt wird erst, wenn die Tür nach dem Aussteigen wieder zu ist; wer anfährt, schließt sie sofort (`scripts/taxi.gd`) · kept 2026-12-28
- Leute an der Tür dürfen bis zu 3 s vorbei, danach gehen sie um die offene Tür herum (`scripts/taxi.gd`, `PASSING`, `GUARD`) · kept 2026-12-28
- Ausgestiegen wird möglichst rechts, dafür rutscht der Fahrgast hinüber; sind beide Türen versperrt, heißt es „Hier komme ich nicht raus.“ (`scripts/taxi.gd`, `_arrive`) · kept 2026-12-28
- Ziele: zehn Bauten ohne Augustus- und Merkurbrunnen, drei Fahrten nur dorthin, dann auch Straßen und Plätze ohne vier ausgenommene, mindestens 200 m weit, bei Straßen zählen 12 m (`scripts/taxi.gd`, `BUILDINGS`, `NOT_TARGETS`) · kept 2026-12-28
- Preis 4,50 € plus 2,60 € je km Luftlinie (`scripts/taxi.gd`, `BASE`, `PER_KM`) · kept 2026-12-28
- Nicht eigens gefragt: Mit den Zielen ist auch das Aussehen der Fahrgäste in jeder Partie anders (folgt aus „Jede Partie anders“)
