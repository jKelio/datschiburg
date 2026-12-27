# Story 011: Tag und Nacht

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 15`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Die Tageszeit läuft im Spiel weiter (Vorschlag: ein Tag in 48 Minuten), Sonne, Schatten und Himmel ändern sich mit.
- [ ] Nachts leuchten Fenster, Straßenlaternen und Scheinwerfer.
- [ ] Rathaus und Perlachturm erkennt man vom Rathausplatz auch nachts.
- [ ] Nachts sind weniger Leute und Autos unterwegs als am Tag.
- [ ] Ab 22 Uhr sind die Tore der Fuggerei zu, der Nachtwächter lässt einen für 50 Cent hinein, nach Mitternacht für 1 Euro (Vorschlag, wie in Wirklichkeit).
- [ ] Perlachturm, Dom und St. Ulrich schlagen und läuten nach der Spielzeit (Vorschlag).
- [ ] Ein Bild braucht nachts auf dem Messrechner höchstens 8 ms (Vorschlag).

---

## Implementation Notes

- `scripts/daylight.gd` hat einen festen Sommernachmittag. Die Sonnenrichtung geht als globaler Shader-Parameter `sonne` an die Shader und passt zum Himmelsfoto (`SUN_IN_SKY`). Für andere Zeiten braucht es weitere Himmelsfotos oder einen berechneten Himmel.
- Die Helligkeitsgrenzen in `werkzeuge/pruefung_look.gd` mit nachstellen.
- Der Perlachturm schlägt heute nach der Uhr des Rechners, in Prüfungen `sound.clock` stellen.
- Prüfen, ob die Häuser der Fuggerei die Durchgänge für Tore offen lassen.

---

## Out of Scope

- Wetter und Jahreszeiten: stehen nicht im Spielplan

---

## Files

- `scripts/daylight.gd`
- `shaders/himmel.gdshader`, `shaders/fassade.gdshader`
- `scripts/sound.gd`
- `scripts/traffic.gd`, `scripts/crowd.gd`
- `scripts/city.gd`
- `werkzeuge/pruefung_tageszeit.gd` (neu)
- `werkzeuge/pruefung_look.gd`
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder von Rathausplatz und Herkulesbrunnen zu vier Tageszeiten in `production/qa/evidence/story-011-tag-und-nacht/`, mit Abnahme in `production/qa/evidence/story-011-tag-und-nacht-evidence.md`
- `werkzeuge/pruefung_tageszeit.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: None
