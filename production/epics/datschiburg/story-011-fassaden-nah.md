# Story 011: Fassaden aus der Nähe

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

- [ ] Nahe Häuser haben plastische Gesimse, Fensterbänke, Fenstergewände, Dachrinnen und Fallrohre (Vorschlag: bis 40 m).
- [ ] Die Bauteile sitzen genau an den Fenstern, die der Shader zeichnet.
- [ ] Beim Näherkommen springt nichts sichtbar um.
- [ ] Putz, Stein und Holz sind auch aus 2 m Abstand scharf (Vorschlag).
- [ ] Nach Fotos beschriebene Häuser folgen weiter ihrem Foto.
- [ ] Jedes größere Haus im heutigen Spielgebiet, dessen Fassade auf einem freien Foto gut zu erkennen ist, steht in `daten/fassaden.json`. Erste Etappe vom 30.12.2026: 180 weitere, damit sind es 772. Durchgesehen sind die 900 meistgesehenen Häuser, bei 362 davon gab es ein brauchbares Foto. Die übrigen gut 900 liegen an ruhigeren Straßen, dort sind noch höchstens 200 zu erwarten, zusammen also weniger als die zuerst geschätzten 550.
- [ ] Bei 20 zufälligen neuen Häusern stimmen Geschosse, Farben und Läden mit dem Foto überein (Vorschlag). In der ersten Etappe sind alle 180 im Spiel neben ihr Foto gelegt: Es steht überall das richtige Haus, soweit man es sieht (zehn sind vom Fotostandort aus ganz oder teilweise verdeckt), acht sind danach nachgebessert.
- [ ] Ein Bild kostet auf dem Messrechner höchstens 1 ms mehr als vorher (Vorschlag).

---

## Implementation Notes

- Fassaden sind glatte Wände, Fenster und Läden zeichnet `fassade.gdshader` aus UV, UV2, `COLOR.a` und `CUSTOM0` bis `CUSTOM3`.
- Geschosse werden an zwei Stellen gerechnet (`fassade.gdshader`, `Lod2Import._storeys`), die Bauteile brauchen dieselbe Rechnung.
- Die Bauteile erst beim Näherkommen erzeugen, nicht mit den Häusern speichern.
- Dachrinnen sind heute flache Streifen.
- Weitere Häuser nach Fotos: Dieser Teil braucht Story 007 nicht und lässt sich vorziehen. Von den 2137 größeren Häusern, die noch geschätzt sind, haben 1010 bei Mapillary ein Foto in ihre Richtung, 152 davon eines seit 2022 (gezählt am 2026-12-30). In einer Stichprobe von 20 war die Fassade auf 11 gut und auf 8 teilweise zu erkennen, die 550 sind daraus hochgerechnet.
- Mapillary: Die Fotos stehen unter CC BY-SA. Geladen werden sie nur über die offizielle Schnittstelle `graph.mapillary.com`, der Zugangsschlüssel liegt in `.bilder/mapillary.txt`. Weder er noch die Fotos kommen ins Repository.
- Im Feld `bild` steht `mapillary:` und die Nummer des Fotos, wie heute schon `panoramax:`.
- Die Blickrichtung der Fotos stimmt nur grob. Welches Haus zu sehen ist, entscheidet der Blick ins Bild. Neuere Fotos zuerst nehmen, denn Farben und Läden ändern sich.

---

## Out of Scope

- Story 012: bekannte Bauten
- Gebäude betreten (im Spielplan offen)

---

## Files

- `scripts/facade_parts.gd` (neu)
- `shaders/fassade.gdshader`, `shaders/material.gdshaderinc`
- `werkzeuge/material.py`
- `scripts/city.gd`
- `daten/fassaden.json`, `daten/lod2/LIESMICH.txt` (Feld `bild`)
- README (Quellen)
- `werkzeuge/pruefung_fassaden.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Nahbilder aus Maximilianstraße, Annastraße und Lechviertel, vorher und nachher in `production/qa/evidence/story-011-fassaden-nah/`, mit Abnahme in `production/qa/evidence/story-011-fassaden-nah-evidence.md`
- `werkzeuge/pruefung_fassaden.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-007-karte-nachladen.md`
- Unlocks: None
