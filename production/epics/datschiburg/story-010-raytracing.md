# Story 010: Raytracing-Spiegelungen

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Presentation
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 14`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [x] Wasser, Glas und Autolack spiegeln auch Häuser, Autos und Leute, die gerade nicht im Bild sind. — `pruefung_strahlen.gd`, von den Leuten die nächsten 25
- [x] Gespiegelte Häuser haben ihre Farbe, ihre Dächer und erkennbare Fenster. — `pruefung_strahlen.gd` vergleicht bei Tag und Nacht Punkt für Punkt, die Helligkeit stimmt auf 3 %
- [ ] Der Effekt gehört zu den Grafikstufen und lässt sich im Pausenmenü abschalten. — Offen: Heute geht das nur mit Taste V, die Stufen kommen mit Story 006
- [ ] Auf Grafikkarten ohne Raytracing bleibt er aus, das Spiel sieht dort aus wie bisher. — Offen: Bisher nur durch Abschalten auf der RTX 4090 geprüft
- [x] In Bewegung rauscht und flimmert nichts sichtbar stärker als ohne den Effekt. — An acht Stellen gemessen, im Mittel höchstens 6 % mehr
- [x] Er kostet auf dem Messrechner höchstens 3 ms je Bild (Vorschlag). — 0,2 bis 0,6 ms bei 1600 × 900, 0,7 bis 0,9 ms bei 3840 × 1600

*Offen geblieben bei der Probe vom 2026-12-30:*

- [ ] Im Spiegelbild sieht man auch Fahrbahnmarkierungen, Drähte, Gras und Tauben, soweit sie dort auffallen. Heute fehlen sie.
- [ ] Durchsichtige Autoscheiben spiegeln mehr als den Himmel.
- [ ] Der Effekt läuft auch auf schwächeren Karten und auf solchen von AMD und Intel. Dafür braucht es andere Rechner.

---

## Implementation Notes

**Stand 2026-12-30:** Gebaut, außer der Reihe als Probe. Offen sind nur die nicht abgehakten Kriterien und die Belegbilder.

- `scripts/reflections.gd` sammelt beim Start alle Netze ein, `strahlen_packen.glsl` packt sie auf der Grafikkarte um, `strahlen_figur.glsl` verformt die nächsten 25 Menschen. Vor dem Zeichnen verfolgt `strahlen.glsl` je Bildpunkt die Spiegelstrahlen (Ray Query im Rechenshader), die Materialien holen das Ergebnis mit `spiegelbild()`.
- Die Shader des Spiels laufen im Strahl nicht, dort gelten vereinfachte Oberflächen. Wer Farben in `fassade`, `stein`, `dach`, `moebel`, `fahrzeug`, `zug`, `boden` oder `laub` ändert, zieht `strahlen.glsl` nach.
- Für das Menü: `Reflections.turn` schaltet um, `Reflections.active` sagt, ob die Karte es kann. Den Grafikspeicher (0,8 GB) spart nur, wer ohne Strahlen startet (`--strahlen=aus`).
- Geprüft und verworfen: Das Zusatzpaket „Ray Tracing“ (MIT) kann neben eigenen Shadern nur Schatten und Umgebungslicht, die Fassung von NVIDIA ist eine eigene Engine-Version.

---

## Out of Scope

- Schatten und Umgebungslicht mit Raytracing
- Story 006: die Grafikstufen selbst

---

## Files

- `scripts/reflections.gd`
- `shaders/strahlen.glsl`, `shaders/strahlen_packen.glsl`, `shaders/strahlen_figur.glsl`, `shaders/spiegel.gdshaderinc`
- `scripts/daylight.gd`, `scripts/pause_menu.gd`
- `werkzeuge/pruefung_strahlen.gd`

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder mit und ohne den Effekt von Wasser, Schaufenster und Auto in `production/qa/evidence/story-010-raytracing/`, mit Abnahme in `production/qa/evidence/story-010-raytracing-evidence.md`
- `werkzeuge/pruefung_strahlen.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus)

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-006-himmel-tag-und-nacht.md`, `production/epics/datschiburg/story-009-wasser-schwimmen.md`
- Unlocks: None
