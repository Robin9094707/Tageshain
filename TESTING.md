# Tests

| Stufe | Wo | Inhalt |
| --- | --- | --- |
| Kernlogik | `Packages/TageshainCore/Tests`, Linux | Zeit, Wiederholungen, Feiertage aller Länder, Wecker, Timer, Therapie, Einkauf, Sicherung |
| App | `Tests`, Simulator | Speicherung über Neustarts, unlesbare Daten, Verschlüsselung, Assistent, fehlende Dienste |
| Oberfläche | `UITests`, Simulator | Onboarding, Erinnerung, alle Hauptbereiche, Therapie; mit Screenshots |
| Release-Archiv | CI | Gerätebuild, Berechtigungen, Pflichtdateien |
| Echtes iPhone | Checkliste unten | Von Hand |

Startargumente (nur Debug): `-uitest` nutzt einen Speicher im Arbeitsspeicher und keine Systemabfragen, `-demo` füllt ihn mit synthetischen Daten.

## Geräte-Checkliste
Bisher **nicht** durchgeführt. Der Simulator kann diese Punkte nicht verlässlich prüfen.

- [ ] Wecker klingelt bei gesperrtem iPhone, stumm und im Fokus
- [ ] Schlummern, Beenden, Aufwachaufgabe, Folgewecker und deren Abbruch
- [ ] Wecker nach Neustart, nach Zeitzonenwechsel, mit Urlaub und Feiertag
- [ ] Temporärer Wecker verschwindet nach dem Beenden
- [ ] Timer: Dynamic Island, Sperrbildschirm, Pause und Fortsetzen, App beendet
- [ ] Mitteilungen: Erledigen, 5/15 Minuten, Morgen; keine Dubletten
- [ ] Ortsregeln: Ankunft, Verlassen, mit und ohne „Immer“
- [ ] Therapiestunde: Live-Aktivität, Abschnittswechsel, Signale, diskreter Modus
- [ ] Face ID: App und Therapie, Ausblenden im App-Umschalter
- [ ] Haptik
- [ ] Widgets: Größen, Sperrbildschirm, Abhaken
- [ ] Siri: Erinnerung, Timer, Einkauf
- [ ] Hain-Assistent mit und ohne Apple Intelligence
- [ ] Sicherung verschlüsselt erstellen und wiederherstellen
- [ ] Update über eine ältere Version: alle Daten vorhanden
- [ ] VoiceOver, größte Schrift, Transparenz und Bewegung reduziert
- [ ] Akkuverbrauch über einen Tag
