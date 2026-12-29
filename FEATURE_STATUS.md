# Funktionsstand 1.0.0

„Umgesetzt“ bedeutet: im Code vorhanden. Welche Prüfungen bestanden sind, steht unten. Auf einem echten iPhone wurde eine frühere Fassung installiert und gestartet; die Funktionen sind dort **noch nicht** geprüft.

| Bereich | Stand | Hinweise |
| --- | --- | --- |
| Heute-Ansicht | Umgesetzt | Karten anordnen, halbieren, färben und ausblenden; Kopfbereich als Landschaft, Bild oder schlicht |
| Vorfreude, Atempause, Mein Hain | Umgesetzt | Atempause speichert nichts, Hain wertet nur vorhandene Erledigungen aus |
| Dranbleiben | Umgesetzt | Nachfragen bis zur Antwort, höchstens sechsmal, ohne Serien |
| Zeitleiste | Umgesetzt | 60 Tage zurück, ein Jahr voraus |
| Countdowns mit Bild | Umgesetzt | Bilder verkleinert, ohne Aufnahmedaten, Teil der Sicherung |
| Widget-Werkstatt | Umgesetzt | Entwürfe und Vorlagen im Widget „Mein Widget“ wählbar, auch auf dem Sperrbildschirm |
| Haptik | Umgesetzt | Stärke und Gruppen einstellbar; nur auf einem echten iPhone spürbar |
| Erinnerungen | Umgesetzt | Import aus Apple Erinnerungen als Kopie |
| Wecker | Umgesetzt | Serien mit Ausnahmen bis 60 Tage voraus |
| Feiertage, Arbeitstage, Schichten, Urlaub | Umgesetzt | 16 Bundesländer |
| Timer, Stoppuhr | Umgesetzt | Restzeit übersteht Neustarts |
| Planung | Umgesetzt | Müllabfuhr ohne kommunale Daten, ICS-Import |
| Routinen | Umgesetzt | |
| Therapieplanung | Umgesetzt | Abschaltbar, Zeiteinteilung gilt auf Wunsch für alle Termine, Live-Aktivität mit Einschränkung |
| Einkaufslisten | Umgesetzt | |
| Orte | Umgesetzt | Koordinaten oder aktueller Standort, bewusst ohne Karte; „Immer“ nur für Regeln mit Filtern |
| Mitteilungen | Umgesetzt | Höchstens 64 vorgeplant, Antippen zeigt Vorschau oder Eintrag |
| Hain-Assistent | Umgesetzt | Freier Dialog nur mit Apple Intelligence |
| Siri, Spotlight | Umgesetzt | Abschaltbar, ohne Therapiedaten |
| Widgets, Live-Aktivitäten | Umgesetzt | Home- und Sperrbildschirm |
| Kontrollzentrum | Umgesetzt | Vier Elemente, ohne Therapie |
| Erscheinungsbild | Umgesetzt | Acht Designs, „Tageszeit“ als Standard, hell und dunkel |
| Sicherung, Datenschutz | Umgesetzt | |
| Freiwillige Unterstützung | Umgesetzt, unsichtbar | Produkte müssen in App Store Connect angelegt werden |
| Kritische Mitteilungen | Nicht verfügbar | Sondergenehmigung von Apple nötig |
| Zusammenarbeit mit Apple Erinnerungen in beide Richtungen | Nicht umgesetzt | |
| Apple Watch, weitere Sprachen | Nicht umgesetzt | |

## Prüfstand
Stand 29.12.2026 für Commit `6684470`, geprüft auf dem Mac des Eigentümers mit Xcode 27.3 und iPhone-17-Simulator (iOS 27.3).

| Prüfung | Ergebnis |
| --- | --- |
| Kernlogik-Tests | 74 von 74 bestanden |
| Simulator-Build | erfolgreich |
| App-Tests | 17 von 17 bestanden |
| Oberflächentests | 12 von 13 bestanden; `testNotificationTap` schlägt wiederholt fehl (4 von 4 Läufen) |
| Release-Archiv | erfolgreich (Xcode 27.3, ohne echte Signatur) |
| Signierung für TestFlight, Upload | noch nicht ausgeführt |
| Echtes iPhone | frühere Fassung installiert und gestartet, Funktionen noch nicht geprüft |

## Nächste Schritte
1. Fehler beheben: In `testNotificationTap` erscheint die Mitteilung, aber nach dem Antippen kommt innerhalb von 15 Sekunden keine Vorschau mit „Erledigen“ (`UITests/TageshainUITests.swift:301`). Ursache noch unklar: App oder Test. Danach alle Tests wiederholen.
2. Aktuelle Fassung auf dem iPhone installieren und die Checkliste in `TESTING.md` durchgehen.
3. TestFlight, sobald der Eigentümer es im Chat wünscht. Ein Satz genügt (siehe `CLAUDE.md`, „TestFlight-Freigabe“).

Hinweis: GitHub hatte zuletzt oft keinen freien Mac. App-Tests deshalb zuerst auf dem eigenen Mac ausführen.
