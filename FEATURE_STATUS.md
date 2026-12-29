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
Stand 29.12.2026, App-Code unverändert seit Commit `6684470`, geprüft auf dem Mac des Eigentümers mit Xcode 27.3 und iPhone-17-Simulator (iOS 27.3).

| Prüfung | Ergebnis |
| --- | --- |
| Kernlogik-Tests | 74 von 74 bestanden |
| Simulator-Build | erfolgreich |
| App-Tests | 17 von 17 bestanden |
| Oberflächentests | alle 13 bestanden, aber nicht in einem gemeinsamen Lauf: im letzten Lauf 9 von 9, darunter der reparierte `testNotificationTap` (2 von 2 Läufen). Den Rest hat der Eigentümer übersprungen: `testOnboardingPages`, `testStudio`, `testTherapyPlanner`, `testTimelineAndAlarm`; sie bestanden im Lauf davor mit demselben App-Code |
| Release-Archiv | erfolgreich (Xcode 27.3, ohne echte Signatur) |
| Signierung für TestFlight, Upload | noch nicht ausgeführt |
| Echtes iPhone | frühere Fassung installiert und gestartet, Funktionen noch nicht geprüft |

## Nächste Schritte
1. Der Eigentümer probiert die App im Simulator aus. Eine direkte Installation auf dem iPhone ist nicht mehr gewünscht.
2. TestFlight, sobald der Eigentümer es im Chat wünscht. Ein Satz genügt (siehe `CLAUDE.md`, „TestFlight-Freigabe“).
3. Danach die Checkliste in `TESTING.md` auf dem iPhone durchgehen.

Erledigt am 29.12.2026: Der gemeldete Fehler beim Antippen einer Mitteilung lag im Test, nicht in der App. Er tippte auf das Widget des Startbildschirms, das denselben Titel zeigt, statt auf die Mitteilung.

Hinweis: GitHub hatte zuletzt oft keinen freien Mac. App-Tests deshalb zuerst auf dem eigenen Mac ausführen.
