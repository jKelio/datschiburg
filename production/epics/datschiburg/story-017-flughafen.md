# Story 017: Flughafen Augsburg

> **Epic**: Datschiburg
> **Status**: Ready
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: N/A (minimal — no control manifest)
> **Last Updated**: [set by /dev-story when implementation begins]

## Context

**GDD**: `design/game-brief.md`
**Requirement**: `Brief MVP feature 21`

**ADR Governing Implementation**: N/A (minimal — no ADRs)
**ADR Decision Summary**: N/A (minimal — no ADRs)
**ADR Version**: N/A (minimal — no ADRs)

**Engine**: Godot 4.8 | **Risk**: NOT ASSESSED (no VERSION.md risk rating)
**Engine Notes**: none (no ADR engine-compatibility analysis at minimal)

**Control Manifest Rules (this layer)**: N/A (minimal — no control manifest)

---

## Acceptance Criteria

*From `design/game-brief.md`. „(Vorschlag)“ steht für Werte und Einzelheiten, die der Spielplan nicht festlegt.*

- [ ] Von Lechhausen führt die Mühlhauser Straße (B 2) über die A 8 zur Flughafenstraße, ohne Stufe und ohne Lücke. Verkehr, Straßennamen und Minikarte arbeiten dort wie in den Stadtteilen.
- [ ] Entlang der Zufahrt stehen Gelände und Häuser so weit, wie man sie von der Straße aus sieht (Vorschlag).
- [ ] Gelände, Start- und Landebahn 07/25 (1594 × 30 m), Rollwege und Vorfeld liegen, wo amtliches Luftbild und OpenStreetMap sie zeigen, mit den echten Markierungen. Von oben decken sich Spielbild und Luftbild auf 1 m (Vorschlag).
- [ ] Tower und Terminal sind einzeln modelliert und von der Flughafenstraße aus zu erkennen. Alle elf Hallen stehen nach amtlichen Daten, mit großen Toren.
- [ ] Der Flughafen ist Taxiziel. Fahrgäste nennen ihn beim Namen, Passanten zeigen auf Nachfrage die Richtung. Angekommen ist man überall vor dem Terminal und auf dem Parkplatz, und der Fahrgast steigt dort aus.
- [ ] Auf dem Parkplatz stehen Autos, in die man einsteigen kann.
- [ ] Auf Vorfeld und Abstellflächen stehen mindestens vier verschiedene Kleinflugzeuge (Vorschlag), frei gestaltet, ohne echte Marken, Logos und Kennzeichen. Zu Fuß und im Auto stößt man daran an.
- [ ] Mit dem Auto kommt man durch ein offenes Tor (Vorschlag) auf das Vorfeld und kann die Startbahn in voller Länge entlangfahren.
- [ ] Nachts leuchten Bahn, Rollwege, Vorfeld und Tower (Vorschlag).
- [ ] Startzeit und Grafikspeicher bleiben in den Grenzen von Story 007.
- [ ] Die Hinweise auf OpenStreetMap und die Vermessungsverwaltung bleiben sichtbar.
- [ ] Neue Ansichten stehen in `VIEWS`, ihre Bilder sind angesehen, `--test` meldet „alles in Ordnung“.

---

## Implementation Notes

- Lage: Terminal bei (2514, 6153), rund 5,5 km nördlich des heutigen Kartenrands. Vom Rathausplatz sind es 8,2 km Fahrt über Jakoberstraße, Lechhauser, Neuburger und Mühlhauser Straße.
- **Amtliche Daten: vollständig vorhanden** (alle Kacheln einzeln abgefragt am 2026-12-30). Gelände (DGM1), Luftbild (DOP20) und Oberflächenmodell (DOM20) für 641 bis 645 mal 5363 bis 5367, Gebäude (LoD2) in 642_5364. Das Gebäudemodell kennt den Tower (24,6 m hoch), das Terminal (878 m²) und alle elf Hallen aus OpenStreetMap. Im Luftbild sind die Markierungen auf Bahn, Rollwegen und Vorfeld klar zu lesen.
- OpenStreetMap: Bahn mit versetzten Schwellen, 5,1 km Rollwege, sieben Vorfeldflächen, neun Standplätze, 86 Punkte der Bahn- und Anflugbefeuerung, Zäune mit Toren, Parkplätze.
- **Freie Fotos: reichen für Überblick und Flugzeuge, nicht für die Straßenseite.** Wikimedia Commons hat eine sehr gute Luftaufnahme von 2012, auf der man Tower, Terminal und die blaue Halle erkennt, eine Übersicht von 2021, eine Halle von außen (2016) und gut 30 Fotos von Flugzeugen am Platz. Mapillary hat rund um den Platz 608 Fotos, alle von öffentlichen Straßen außen herum, Panoramax keins. Vom Terminal und vom Tower gibt es kein freies Foto auf Augenhöhe. Am meisten helfen eigene Fotos in `.bilder/fotos`, sonst sind diese Wände geschätzt. Rund um die Zufahrt hat Mapillary 20.457 Fotos, davon 15.687 seit 2022.
- Vorher die Umrechnung von OpenStreetMap berichtigen: Die einfache Formel in `gebiet_bauen.gd` liegt am Flughafen 5 bis 10 m neben den amtlichen Daten, am Hauptbahnhof 1,7 m. Richtig rechnet `luftbild.gps` über UTM32. Das betrifft jeden weit entfernten Stadtteil und gehört in Story 007.
- Die Bahn liegt 460,2 bis 461,8 m hoch, also rund 25 m unter dem Rathausplatz, und ist fast eben.
- Die Mühlhauser Straße quert die A 8 bei (1640, 4550) auf einer Brücke. Das Gelände kennt je Stelle nur eine Höhe, Vorbild ist die Gögginger Brücke (`Terrain.bridge_ramp`). Verkehr auf der A 8 ist nicht nötig.
- Firnhaberau und Hammerschmiede liegen westlich der Zufahrt. Hier genügt, was man von der Straße aus sieht, der Rest kommt mit Story 030.
- Taxiziel: Eintrag in `Taxi.BUILDINGS`, der Umriss umfasst Vorfahrt und Parkplatz.
- Flugzeuge in einem neuen Werkzeug mit dem Baukasten `blech.py`. Propeller, Räder, Ruder und Kabinentür gleich als eigene Teile bauen, Story 018 bewegt sie.

---

## Out of Scope

- Startende und landende Flugzeuge und selbst fliegen: spätere Ausbaustufe, Story 018
- Terminal, Tower und Hallen betreten (Gebäude betreten ist im Spielplan offen)
- Folgen für Fahrten auf der Startbahn, zum Beispiel Punkte oder Polizei: stehen nicht im Spielplan

---

## Files

- `daten/osm/*.txt`, `README.md` (Quellen)
- `werkzeuge/gebiet_bauen.gd`, `werkzeuge/strassennetz.gd`, `werkzeuge/strassenraum.gd`
- `werkzeuge/flughafen.py` (neu: Tower und Terminal), `werkzeuge/wahrzeichen.py`
- `werkzeuge/flugzeuge.py` (neu)
- `scripts/airport.gd` (neu: Bahn, Markierungen, Befeuerung, Standplätze)
- `scripts/city.gd`, `scripts/taxi.gd`, `scripts/main.gd`, `scripts/lamps.gd`
- `werkzeuge/pruefung_flughafen.gd` (neu)
- `werkzeuge/selbsttest.gd` (Eintrag in `THEMES`, `VIEWS`)

---

## QA Test Cases

*N/A — no qa-lead specs at this tier; implement against the Acceptance Criteria above*

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- `werkzeuge/pruefung_flughafen.gd` — muss bestehen (CLAUDE.md verlangt die Prüfung auch im leichten Modus): Fahrweg ab Lechhausen, Ankunft als Taxiziel, Fahrt über die ganze Startbahn, Zusammenstoß mit einem Flugzeug
- Bilder von Terminal, Tower, Vorfeld, Bahn und Zufahrt in `production/qa/evidence/story-017-flughafen/`, dazu Spielbild und Luftbild von oben nebeneinander

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `production/epics/datschiburg/story-007-karte-nachladen.md`, `production/epics/datschiburg/story-016-lechhausen.md`
- Unlocks: `production/epics/datschiburg/story-018-fliegen.md`
