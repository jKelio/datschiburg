# Story 013: Partikel und Bewegung

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 17`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] An Wehren und Brunnen spritzt Gischt, unter Bäumen fällt einzelnes Laub, hinter Autos wirbelt Staub, im Stand sieht man den Auspuff (Vorschlag).
- [ ] Bei schneller Fahrt verwischt die Umgebung, das eigene Auto bleibt scharf. Im Pausenmenü lässt sich das abschalten.
- [ ] Passanten telefonieren, grüßen und tragen etwas, die Übergänge zwischen Bewegungen ruckeln nicht.
- [ ] Alles zusammen kostet auf dem Messrechner höchstens 1 ms je Bild (Vorschlag).

---

## Implementation Notes

- Partikel gibt es im Spiel noch keine. `GPUParticles3D` weit weg vom Spieler abschalten.
- Bewegungsunschärfe hat Godot nicht eingebaut, sie braucht einen eigenen Effekt im `Compositor`.
- 250 Bewegungen von Mesh2Motion (CC0) passen fast genau auf das Skelett von `figur.glb`, erprobt ist das noch nicht. 35 weitere liegen ungenutzt in `figur.glb`.
- „Motion“ in der Wunschliste kann Bewegungsunschärfe oder natürlichere Bewegungen meinen, hier steckt beides.

---

## Out of Scope

- Mimik
- Wetter: steht nicht im Spielplan

---

## Files

- `scripts/particles.gd` (neu)
- `scripts/motion_blur.gd`, `shaders/unschaerfe.glsl` (neu)
- `scripts/figure.gd`, `scripts/passerby.gd`
- `assets/figur/` über `werkzeuge/figuren.py`
- `werkzeuge/pruefung_partikel.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder von Wehr, Herkulesbrunnen, schneller Fahrt und Passanten in `production/qa/evidence/story-013-partikel-bewegung/`, mit Abnahme in `production/qa/evidence/story-013-partikel-bewegung-evidence.md`
- `werkzeuge/pruefung_partikel.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-006-himmel-tag-und-nacht.md`, `production/epics/datschiburg/story-009-wasser-schwimmen.md`
- Unlocks: None
