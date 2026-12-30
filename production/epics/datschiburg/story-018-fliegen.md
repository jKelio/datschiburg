# Story 018: Fliegen über Augsburg

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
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

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Kleinflugzeuge rollen von selbst vom Standplatz zur Bahn, starten, fliegen eine Platzrunde oder über die Stadt, landen und rollen zurück.
- [ ] Auf der Bahn ist immer nur ein Flugzeug. Steht etwas darauf, zum Beispiel dein Auto, startet keines, und wer landen will, startet durch.
- [ ] Propeller, Räder und Ruder bewegen sich sichtbar, der Motor ist aus der Nähe und in der Luft zu hören.
- [ ] In ein geparktes Flugzeug steigt man mit E ein und aus, sichtbar und mit Bewegung wie beim Auto, nicht mit einem Sprung auf den Sitz.
- [ ] Rollen, Starten, Fliegen und Landen gehen mit Tastatur und Gamepad. Vorschlag: W und S neigen, A und D rollen, Umschalt und Strg geben und nehmen Gas, die Leertaste bremst am Boden, die Maus bewegt wie immer die Kamera.
- [ ] Hinweise im Bild erklären die Tasten. Wer zum ersten Mal fliegt, kommt damit in die Luft und wieder heil herunter (prüft die Person beim Spielen).
- [ ] Zu langsam sackt das Flugzeug durch, in der Kurve legt es sich hinein, nach dem Aufsetzen rollt es aus.
- [ ] Man kann vom Flughafen zum Rathausplatz und zurück fliegen. Aus 500 m Höhe erkennt man Rathaus, Perlachturm, Dom, St. Ulrich und den Lech sofort wieder.
- [ ] Aus der Luft hat die Stadt weder Löcher noch einen sichtbaren Rand. Stadtteile, die noch nicht gebaut sind, stehen als einfache Fassung da: Gelände mit Luftbild und amtliche Häuser mit gemessener Dachfarbe (Vorschlag).
- [ ] Bei 200 km/h (Vorschlag) lädt die Karte rechtzeitig nach, ohne Hänger über 50 ms. Aus 500 m Höhe braucht ein Bild auf dem Messrechner höchstens 8 ms (Vorschlag).
- [ ] Am Rand der Karte warnt ein Hinweis, danach dreht das Flugzeug von selbst um (Vorschlag).
- [ ] Nach einem Absturz wacht man vor der Bäckerei auf und ist Geld los, wie nach einem verlorenen Kampf (Vorschlag). Häuser und Passanten kommen nicht zu Schaden.
- [ ] `--test` meldet „alles in Ordnung“.

---

## Implementation Notes

- Heute sieht die Kamera 2500 m weit (`scripts/camera_rig.gd`), und die Karte ist 1,6 km breit. Vom Flugzeug aus sieht man die ganze Stadt auf einmal. Die groben Kacheln für die Ferne gehören deshalb schon in die Planung von Story 007.
- Von oben zählen die Dächer. In der Innenstadt sind sie im Luftbild vermessen (`dachdaten.py`), dasselbe Verfahren liefert die Dachfarben für die einfache Fassung.
- Eigenes Flugzeug: `RigidBody3D` mit Auftrieb und Widerstand aus Tempo und Anstellwinkel, bewusst gutmütig. Werte als Konstanten im Skript, sie beschreiben keinen echten Flugzeugtyp.
- Flugzeuge, die von selbst fliegen: wie `Driver` auf einer festen Bahn führen, erst kurz vor einer Berührung übernimmt die Physik.
- Platzrunde selbst festlegen, keine Anflugkarten abzeichnen.
- Im Flug ruhen Passanten und Straßenverkehr, wo man sie ohnehin nicht mehr sieht.
- Einsteigen: Vorbild sind Türen und Bewegungen aus `scripts/taxi.gd` und Mission 3.
- Neue Schleifen für Motor und Wind in `ENDLESS` von `pruefung_ton.gd` eintragen.

---

## Out of Scope

- Große Flugzeuge, Linienflüge, Hubschrauber und Fallschirme: stehen nicht im Spielplan
- Rundflüge als Beruf, Flugmissionen, Flugschein und Strafen für tiefes Fliegen: stehen nicht im Spielplan
- Schaden, der nach und nach entsteht: das Flugzeug ist ganz oder kaputt

---

## Files

- `scripts/plane.gd` (neu: Flugphysik und Steuerung), `scripts/air_traffic.gd` (neu: Starts, Platzrunde, Landungen)
- `scripts/airport.gd`, `scripts/player.gd`, `scripts/main.gd`, `scripts/camera_rig.gd`, `scripts/hud.gd`, `scripts/sound.gd`
- `scripts/city.gd`, `scripts/terrain.gd`, `scripts/daylight.gd` (Sicht und Dunst aus der Höhe)
- `werkzeuge/flugzeuge.py`, `werkzeuge/toene.py`, `project.godot` (Tasten)
- `werkzeuge/pruefung_fliegen.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, `VIEWS`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_fliegen.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus): Start, Platzrunde und Landung ohne Berührung, Durchstarten bei besetzter Bahn, gesteuerter Flug zum Rathausplatz und zurück, Strömungsabriss, Kartenrand
- Bilder vom Einsteigen, vom Start, aus 500 m Höhe über der Innenstadt und von der Landung in `production/qa/evidence/story-018-fliegen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-007-karte-nachladen.md`, `production/epics/datschiburg/story-017-flughafen.md`
- Unlocks: None
