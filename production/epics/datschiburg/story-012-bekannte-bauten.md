# Story 012: Weitere bekannte Bauten

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Visual/Feel
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 16`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Weberhaus, Stadtmetzg, Fuggerhäuser und Staatstheater stehen als eigene Modelle in der Stadt.
- [ ] Grundriss, Dächer und Höhen folgen den amtlichen Daten, Einzelheiten freien Fotos.
- [ ] Jeder Bau ist von seinem Platz aus sofort zu erkennen, dafür gibt es je eine Ansicht in `VIEWS`.
- [ ] Portale und Durchgänge sind so begehbar wie bei den vorhandenen Wahrzeichen.

---

## Implementation Notes

- Freie Fotos auf Wikimedia Commons (gezählt am 2026-12-29): Weberhaus 31, Stadtmetzg 22, Fuggerhäuser 42, Theater 7 und vier Unterkategorien. Dazu bei Mapillary (gezählt am 2026-12-30): Staatstheater 29 Fotos von 2015 bis 2020, von vier angesehenen zeigen zwei die Fassade gut. Fuggerhäuser 6 von 2015, das angesehene ist gut. Stadtmetzg 54, auf den vier angesehenen steht sie nur am Bildrand oder schräg. Weberhaus 11 von 2017, auf den zwei angesehenen fehlt die bemalte Fassade. Zugang und Regeln: siehe Story 011.
- Vor dem Bauen klären: Die Bemalung des Weberhauses ist aus dem 20. Jahrhundert, sie könnte geschützt sein. Und das Große Haus des Staatstheaters ist seit Jahren Baustelle (Vorschlag: ohne Gerüst zeigen).
- Neues Wahrzeichen: Skript mit `FUSS`, Zeile in `WAHRZEICHEN`, Name in `City.LANDMARKS`, Umriss in `LANDMARKS` (`gebiet_bauen.gd`), Stufen in `City.STEPS`, Ansicht in `VIEWS`.

---

## Out of Scope

- Innenräume

---

## Files

- `werkzeuge/weberhaus.py`, `werkzeuge/stadtmetzg.py`, `werkzeuge/fuggerhaeuser.py`, `werkzeuge/staatstheater.py` (neu)
- `werkzeuge/wahrzeichen.py`, `werkzeuge/gebiet_bauen.gd`
- `scripts/city.gd`
- `werkzeuge/selbsttest.gd` (`VIEWS`)
- README (Quellen)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- Bilder der vier Bauten neben ihren Vorlagen in `production/qa/evidence/story-012-bekannte-bauten/`, mit Abnahme in `production/qa/evidence/story-012-bekannte-bauten-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: None
- Unlocks: None
