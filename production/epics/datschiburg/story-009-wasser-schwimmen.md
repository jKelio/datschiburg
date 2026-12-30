# Story 009: Fließendes Wasser und Schwimmen

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 13`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [x] Bäche und Kanäle fließen sichtbar in ihre echte Richtung, an Engstellen und Wehren schneller. — `pruefung_wasser.gd`, höchstens 1,8 m/s
- [ ] Wellen und Schaum treiben mit der Strömung, ohne dass sich ein Muster sichtbar wiederholt oder springt. — Gebaut, in Bewegung noch beim Spielen beurteilen
- [x] Im tiefen Wasser schwimmt die Spielfigur, im flachen watet sie (Vorschlag: Grenze bei 1,2 m Tiefe). Die Strömung treibt sie ab. — `pruefung_wasser.gd`
- [x] Aus jedem Kanal kommt man wieder heraus, an der Mauer zieht man sich hoch (Vorschlag). — `pruefung_wasser.gd`, die nächste Stelle ist höchstens 16 m entfernt
- [x] Vor überdeckten Strecken ist Schluss, man treibt nicht unter Straßen und Häuser (Vorschlag). — An 169 von 170 Öffnungen mit voller Kraft hineingeschwommen, jeder Rechen hält, die letzte liegt am Rand oder trocken
- [x] Ein Auto im Kanal lässt sich wie heute mit R retten. — `pruefung_wasser.gd`, dazu an 16 weiteren Stellen versucht
- [ ] Man hört Strömung, Eintauchen und Schwimmzüge. — Gebaut, es fehlen eine Prüfung in `pruefung_ton.gd` und das Urteil beim Spielen
- [x] Grafik und Physik benutzen dieselbe Wasserhöhe und Strömung, damit später Boote darauf fahren können. — `pruefung_wasser.gd`
- [x] Das Wasser kostet auf dem Messrechner höchstens 0,5 ms je Bild mehr als heute (Vorschlag). — Höchstens 0,26 ms der Grafikkarte in voller Bildschirmgröße (3840 × 1581), verglichen mit gar keinem Wasser

*Offen geblieben bei der Probe vom 2026-12-30:*

- [ ] Die Wellen flimmern in Bewegung nicht störend. Gemessen ändert sich das Bild am Kanal stärker als bei der glatten Fläche früher (2,11 statt 1,37 im Mittel von Bild zu Bild). Erst beim Spielen beurteilen, dann entscheiden.
- [ ] Tiefe und Tempo der Kanäle sind mit echten Angaben verglichen oder bewusst so belassen. Heute sind beide geschätzt.

---

## Implementation Notes

**Stand 2026-12-30:** Gebaut, außer der Reihe als Probe und damit vor dem Nachladen. Offen sind nur die nicht abgehakten Kriterien und die Belegbilder.

- `Quays.bake` rechnet beim Kartenbau Wasserstand, Strömung, Tiefe und Schaum vor. `Water.at` (Physik) und `wasser.gdshader` (Bild) lesen dieselben Zahlen.
- Geschätzt sind Tiefe (`SHALLOW` 0,7 m bis `DEEPEST` 1,9 m) und Tempo (`SPEED`, 1,0 m/s in der Mitte eines 3 m breiten Kanals). In OpenStreetMap fehlen Tiefen ganz, eine Breite haben nur 3 von 200 Abschnitten. Wer bessere Zahlen hat, ändert sie oben in `scripts/quays.gd` und ruft `gebiet_bauen.gd -- --nur-ufer` auf (3 s).
- Das Flimmern kommt von den Wellen selbst, nicht vom Raytracing: Ohne Strahlen sind es 2,04 statt 2,11. Stört es, zuerst die kleinen Wellen in der Ferne früher ausblenden (Vorschlag).
- Im Spielgebiet liegen 4,7 km offen, im Mittel 3 m breit, zu 96 % mindestens 2 m. In OpenStreetMap ist die Zeichenrichtung die Fließrichtung.
- In schmalen Kanälen zählen Strömung, kleine Wellen und Schaum. Große Gerstner-Wellen gehören an den Lech (Story 015).

---

## Out of Scope

- Story 015: Lech und Jetski
- Tauchen und Ertrinken: stehen nicht im Spielplan

---

## Files

- `scripts/water.gd`
- `scripts/quays.gd`, `scripts/terrain.gd`
- `scripts/player.gd`, `scripts/figure.gd`, `scripts/sound.gd`
- `shaders/wasser.gdshader`
- `werkzeuge/gebiet_bauen.gd`, `werkzeuge/toene.py`
- `werkzeuge/pruefung_wasser.gd`, `werkzeuge/pruefung_ton.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_wasser.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)
- Bilder vom Schwimmen und von mindestens drei Kanälen in `production/qa/evidence/story-009-wasser-schwimmen/`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: `production/epics/datschiburg/story-010-raytracing.md`, `production/epics/datschiburg/story-013-partikel-bewegung.md`, `production/epics/datschiburg/story-015-lech-jetski.md`
