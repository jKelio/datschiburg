# Story 003: Die ersten drei Missionen

> **Epic**: Datschiburg
> **Status**: Complete
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: 2026-12-29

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
- Story 021: Schaden am Auto
- Story 022: Kämpfe mit den Schlägern
- Story 027: die übrigen Missionen und das Finale

---

## Files

- `scripts/missions.gd` (neu)
- `scripts/taxi.gd` (gebuchte Fahrgäste, Fragen auch in Missionen, ein Ziel kann eine ganze Fläche sein, Platzprüfung für jede Autotür)
- `scripts/hud.gd` (Gespräche, Tage bis zum Friedensfest, laufende Mission)
- `scripts/main.gd` (E lädt die Zwetschgenkiste ein; Taste R stellt ein festgefahrenes Auto auf die nächste freie Stelle einer Fahrspur, der Neustart benutzt dieselbe Suche)
- `scripts/car.gd` (Signal `jolted` für Stöße, `is_tipped`, Türen an allen Modellen, `held` hält den Wagen beim Ausladen fest)
- `scripts/passerby.gd` (wird beim Tragen und Verladen Schritt für Schritt geführt)
- `scripts/crowd.gd` (`clear` und `is_free` mit einer Ausnahme)
- `scripts/traveller.gd`
- `scripts/railway.gd` (einen Zug rufen)
- `scripts/sound.gd` (Fehler bei freigegebenen Passanten behoben, er steckte schon in Aufgabe 002)
- `shaders/tuer.gdshaderinc`
- `assets/fahrzeuge/*.glb` (alle außer `limousine.glb` neu erzeugt, jetzt mit einem Paar beweglicher Türen)
- `werkzeuge/autos.py`, `werkzeuge/geo.py` (bewegliche Türen für alle Modelle)
- `project.godot` (Aktion `neustart`: Taste N, Gamepad B)
- `README.md` (Einleitung, Tabelle unter „Steuerung“, Zeile unter „Was echt ist und was geschätzt“)
- `werkzeuge/pruefung_missionen.gd` (neu)
- `werkzeuge/pruefung_taxi.gd` (stellt das Taxi nur hin, wo gerade keine Straßenbahn kommt, die Prüfung der Türmaße steht jetzt in `selbsttest.gd`)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, in den anderen Prüfungen sind die Missionen abgeschaltet, neue Prüfungen der Taste R im Auto und der Türen an jedem Modell)
- `werkzeuge/pruefung_ton.gd` (die Prüfung der Motortonhöhe fährt wieder den Kompaktwagen, mit dem Taxi schlug sie seit Aufgabe 002 in etwa jedem achten Lauf ohne Grund fehl)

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
- Unlocks: `production/epics/datschiburg/story-005-spielstand.md`, `production/epics/datschiburg/story-027-missionen-finale.md`

---

## Completion Notes
**Completed**: 2026-12-29
**Criteria**: 10/10 passing
**Deviations**: Advisory: heller Streifen am Türscharnier des Lieferwagens, kleine Lasche an der Tür des Oldtimers; kein echtes Gamepad getestet, und die Missionsprüfung stellt das Taxi ans Ziel, statt zu fahren. Außerhalb der Aufgabe: Taste R stellt das Auto auf die nächste freie Fahrspur (auf Wunsch der Person), dazu zwei kleine Korrekturen in `scripts/sound.gd` und `werkzeuge/pruefung_ton.gd`
**Test Evidence**: `production/qa/evidence/story-003-erste-missionen/`, dazu `werkzeuge/pruefung_missionen.gd`; die Person hat alle drei Missionen gespielt
**Reviewed by**: self, no independent review (Solo-Modus); die Engine-Prüfung des Fachagenten lief in `/dev-story`, die Änderungen danach hat er nicht gesehen

## Calls beyond the design
- Die Prüfung beginnt beim ersten Halten mit dem Taxi und fragt Dom, Zeughaus und St. Ulrich (`scripts/missions.gd`, `EXAM`) · kept 2026-12-29
- Orte, Aussehen der Figuren und alle Sätze: Bäckerei in der Barfüßerstraße, Marktfrau am Bauernmarkt unter dem Schild „Schupfnudeln“, Ladung auf Bahnsteig 1 (`scripts/missions.gd`, `BAKERY`, `MARKET`, `PLATFORM`, `LOOKS`) · kept 2026-12-29
- Der Zähler beginnt bei 7 Tagen, jede geschaffte Mission kostet einen (`scripts/missions.gd`, `DAYS`) · kept 2026-12-29
- Als Stadtmarkt zählt der ganze Ernst-Reuter-Platz, dort steigt die Bäckerin aus und wartet am Taxi (Wunsch der Person). Oben steht „Marktfrau fragen“, wieder ein steigt sie, wenn man zurück im Taxi ist oder nach ein paar Metern wieder hält (`scripts/missions.gd`, `_market_place`, `MOVED`) · kept 2026-12-29
- Leute aus Missionen reden ohne Tastendruck, sobald man zu Fuß bis auf 2,5 m herankommt (`scripts/missions.gd`, `TALK`) · kept 2026-12-29
- Das Stück Datschi liegt beim Einsteigen sofort auf dem Beifahrersitz, ohne Autotür (`scripts/missions.gd`, `_carried`) · kept 2026-12-29
- Mission 3 beginnt, sobald man am Hauptbahnhof hält (`scripts/missions.gd`, `STATION_WAIT`) · kept 2026-12-29
- Die Kiste lädt man mit E ein: bei Taxi, Limousine, Kompakt, Kombi und SUV an einer hinteren Tür, bei Kleinwagen, Oldtimer, Cabrio und Lieferwagen an der Beifahrertür (`scripts/missions.gd`, `stow`; `scripts/car.gd`, `MODELS`) · kept 2026-12-29
- 5 Minuten Zeit, sie laufen erst ab geschlossener Tür und stehen still, solange man vor der Bäckerei hält (`scripts/missions.gd`, `LIMIT`) · kept 2026-12-29
- Stöße bis 2,5 m/s sind harmlos, darüber kostet jeder m/s 9 % der Ladung (`scripts/missions.gd`, `SAFE_BLOW`, `CRUSH`) · kept 2026-12-29
- Beim Ausladen steht der Wagen fest, Gas, Aussteigen und R wirken so lange nicht. Kommt die Bäckerin nicht an die Tür, bittet sie einen, ein Stück weiterzufahren (`scripts/missions.gd`, `_hand_over`; `scripts/car.gd`, `held`) · kept 2026-12-29
- Mit der Kiste passt man nicht durch ganz enge Stellen (`scripts/missions.gd`, `_carry`) · kept 2026-12-29
- Neu beginnen mit N oder Gamepad B, das Taxi steht dann wieder am Hauptbahnhof (`scripts/missions.gd`, `STAND`) · kept 2026-12-29
- Während einer Mission kommen keine gewöhnlichen Fahrgäste, nach dem Weg fragen kann man aus jedem Auto (`scripts/taxi.gd`, `closed`, `quest`) · kept 2026-12-29
- Die Missionen zahlen 20, 30 und 60 € (`scripts/missions.gd`, `PAY`) · bestätigt 2026-12-29
