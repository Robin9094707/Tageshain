# Funktionsstand 1.1.0

„Umgesetzt“ bedeutet: im Code vorhanden. Welche Prüfungen bestanden sind, steht unten. Auf einem echten iPhone wurde eine frühere Fassung installiert und gestartet; die Funktionen sind dort **noch nicht** geprüft.

| Bereich | Stand | Hinweise |
| --- | --- | --- |
| Heute-Ansicht | Umgesetzt | Karten anordnen, halbieren, färben und ausblenden; Kopfbereich als Landschaft, Bild oder schlicht |
| Vorfreude, Atempause, Mein Hain | Umgesetzt | Atempause speichert nichts, Hain wertet nur vorhandene Erledigungen aus |
| Dranbleiben | Umgesetzt | Nachfragen bis zur Antwort, höchstens sechsmal, ohne Serien |
| Zeitleiste | Umgesetzt | 60 Tage zurück, ein Jahr voraus |
| Countdowns mit Bild | Umgesetzt | Bilder verkleinert, ohne Aufnahmedaten, Teil der Sicherung |
| Widget-Werkstatt | Umgesetzt | Entwürfe und Vorlagen im Widget „Mein Widget“ wählbar, auch auf dem Sperrbildschirm |
| Einfacher Modus | Umgesetzt | Blendet nur aus, ändert keine Daten |
| Zentrales Plus | Umgesetzt | Übernimmt in der Planung den gezeigten Tag |
| Bilder zuschneiden | Umgesetzt | Ein Ausschnitt gilt für alle Widget-Größen |
| Losgehen | Umgesetzt | Wegzeit wird selbst eingetragen, keine Verkehrsdaten |
| Zuletzt gemacht, Wo liegt’s?, Abendblick | Umgesetzt | Nie in Widgets, Spotlight oder Siri |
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
| Freiwillige Unterstützung | Umgesetzt, unsichtbar | Erste Veröffentlichung auf Wunsch des Eigentümers ohne sie; später Vertrag und Produkte in App Store Connect nötig |
| App Store | In Vorbereitung | Nur iPhone; Stand in `Documentation/AppStore/Fahrplan.md` |
| Kritische Mitteilungen | Nicht verfügbar | Sondergenehmigung von Apple nötig |
| Zusammenarbeit mit Apple Erinnerungen in beide Richtungen | Nicht umgesetzt | |
| Apple Watch, weitere Sprachen | Nicht umgesetzt | |

## Prüfstand
Stand 29.12.2026, Version 1.1.0, geprüft auf dem Mac des Eigentümers mit Xcode 27.3 und iPhone-17-Simulatoren (iOS 27.3).

| Prüfung | Ergebnis |
| --- | --- |
| Kernlogik-Tests | 89 von 89 bestanden |
| Simulator-Build | erfolgreich |
| App-Tests | 20 von 20 bestanden |
| Oberflächentests | alle 21 mit dem endgültigen Stand bestanden, gleichzeitig auf drei Simulatoren verteilt. `testNotificationTap` schlug in zwei Läufen fehl, als mehrere frisch angelegte Simulatoren gleichzeitig liefen (Mitteilung erschien nicht), und bestand jeweils allein wiederholt. Dazu `testStoreScreenshots`, das nur auf Wunsch läuft |
| Zugeschnittenes Bild im echten Widget | Bilder erscheinen in der Widget-Galerie des Simulators in allen Größen. Ein selbst verschobener Ausschnitt ist nur in der App geprüft, noch nicht im echten Widget |
| Release-Archiv | für 1.1.0 am 29.12.2026 erfolgreich gebaut (Xcode 27.3, ohne echte Signatur), Inhalt und Berechtigungen geprüft |
| Signierung für TestFlight | auf dem Mac des Eigentümers erfolgreich, App-Gruppe in App und Widgets enthalten |
| Upload zu TestFlight | 1.0.0 (1), 1.1.0 (2) und 1.1.0 (3, nur iPhone) am 29.12.2026 vom Mac des Eigentümers hochgeladen und von Apple verarbeitet. Export-Compliance ist beantwortet, Build 3 ist der Store-Version zugeordnet. 1.0.0 wartet für die öffentliche Gruppe auf Apples Beta-Prüfung |
| Echtes iPhone | 1.1.0 (3) über TestFlight vom Eigentümer ausprobiert, laut Rückmeldung vom 29.12.2026 funktioniert alles; keine Einzelprotokolle |

## Nächste Schritte
1. Der Eigentümer probiert die App im Simulator aus. Eine direkte Installation auf dem iPhone ist nicht mehr gewünscht.
2. TestFlight, sobald der Eigentümer es im Chat wünscht. Ein Satz genügt (siehe `CLAUDE.md`, „TestFlight-Freigabe“).
3. Danach die Checkliste in `TESTING.md` auf dem iPhone durchgehen.

Erledigt am 29.12.2026: Der gemeldete Fehler beim Antippen einer Mitteilung lag im Test, nicht in der App. Er tippte auf das Widget des Startbildschirms, das denselben Titel zeigt, statt auf die Mitteilung.

Hinweis: GitHub hatte zuletzt oft keinen freien Mac. App-Tests deshalb zuerst auf dem eigenen Mac ausführen.
