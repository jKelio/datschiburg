# Epic: Datschiburg

**Quelle**: `design/game-brief.md`

## Goal

Sieben Tage vor dem Friedensfest verschwindet das Urrezept des Zwetschgendatschis, und du jagst ihm im Taxi, ohne Navi, quer durch die echte Augsburger Innenstadt nach.

## Scope

Die offenen Features des Spielplans (5 bis 34):

1. **Klein, aber ganz:** Pausenmenü, Taxi ohne Navi, drei Missionen, Führerschein-Punkte, Spielstand
2. **Ganz Augsburg, schöner:** Himmel mit Tag und Nacht, Karte mit Nachladen, restliche Jakobervorstadt, fließendes Wasser und Schwimmen, Raytracing-Spiegelungen, Fassaden aus der Nähe, weitere bekannte Bauten, Partikel und Bewegung, Pfersee und Antonsviertel, der Lech mit Jetski, Lechhausen, der Flughafen und Fliegen über Augsburg
3. **Verfolgung und Kampf:** Verfolger und Polizei, Schaden am Auto, Waffen aus der Backstube, Schusswaffen, dazwischen Textilviertel und Göggingen
4. **Mehr zu tun:** weitere Berufe, übrige Missionen und Finale, dazwischen Oberhausen
5. **Die letzten Stadtteile:** Hochzoll, Haunstetten, Stadtrand

## Order

Wie „Build order“ im Spielplan, also nach Story-Nummer. Am 2026-12-29 neu geordnet: „Ganz Augsburg“ kam von der vierten an die zweite Stelle, seitdem haben die offenen Aufgaben ab 006 neue Nummern. Was jeder Stadtteil erbt (Himmel, Nachladen, Wasser), kommt vor den Stadtteilen. Nach Etappe 2 wechseln sich Stadtteile und Spielmechanik ab. Am 2026-12-30 kamen der Flughafen (017) und das Fliegen (018) dazu. Weil der Flughafen hinter Lechhausen liegt, rückte Lechhausen aus Etappe 4 vor (016), die Aufgaben dahinter haben neue Nummern.

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | Pausenmenü | UI | Complete | N/A |
| 002 | Taxi ohne Navi | Integration | Complete | N/A |
| 003 | Die ersten drei Missionen | Integration | Complete | N/A |
| 004 | Führerschein-Punkte und Fahrgäste | Logic | Complete | N/A |
| 005 | Spielstand | Integration | Complete | N/A |
| 006 | Himmel, Tag und Nacht | Visual/Feel | Ready | N/A |
| 007 | Karte mit Nachladen | Integration | Ready | N/A |
| 008 | Restliche Jakobervorstadt | Visual/Feel | Ready | N/A |
| 009 | Fließendes Wasser und Schwimmen | Integration | Ready | N/A |
| 010 | Raytracing-Spiegelungen | Visual/Feel | Ready | N/A |
| 011 | Fassaden aus der Nähe | Visual/Feel | Ready | N/A |
| 012 | Weitere bekannte Bauten | Visual/Feel | Ready | N/A |
| 013 | Partikel und Bewegung | Visual/Feel | Ready | N/A |
| 014 | Pfersee und Antonsviertel | Visual/Feel | Ready | N/A |
| 015 | Der Lech mit Jetski | Integration | Ready | N/A |
| 016 | Lechhausen | Visual/Feel | Ready | N/A |
| 017 | Flughafen Augsburg | Integration | Ready | N/A |
| 018 | Fliegen über Augsburg | Integration | Ready | N/A |
| 019 | Verfolger und Polizeistreife | Integration | Ready | N/A |
| 020 | Textilviertel | Visual/Feel | Ready | N/A |
| 021 | Schaden am Auto | Integration | Ready | N/A |
| 022 | Prügeleien und Waffen aus der Backstube | Integration | Ready | N/A |
| 023 | Göggingen | Visual/Feel | Ready | N/A |
| 024 | Schusswaffen | Integration | Ready | N/A |
| 025 | Weitere Berufe | Integration | Ready | N/A |
| 026 | Oberhausen | Visual/Feel | Ready | N/A |
| 027 | Übrige Missionen und Finale | Integration | Blocked | N/A |
| 028 | Hochzoll | Visual/Feel | Ready | N/A |
| 029 | Haunstetten | Visual/Feel | Ready | N/A |
| 030 | Stadtrand | Visual/Feel | Ready | N/A |

Stand 2026-12-30: 006, 009 und 010 sind als Probe vorgezogen und im Kern gebaut. Sie bleiben „Ready“, bis die nicht abgehakten Kriterien erledigt sind, die Reihenfolge ändert sich dadurch nicht. In 011 sind rund 550 weitere Häuser nach Fotos dazugekommen, dieser Teil braucht 007 nicht und lässt sich vorziehen.
