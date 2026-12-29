# Architektur

```
Packages/TageshainCore   Fachlogik ohne UI: Zeit, Wiederholungen, Feiertage, Wecker- und
                         Mitteilungsplanung, Therapie, Einkauf, Sicherung. Läuft und testet auch auf Linux.
App/App                  Start, AppModel (Zustand und Aktionen), Router, Siri-Intents
App/Persistence          RecordStore (SwiftData), Schema und Migrationsplan
App/Services             AlarmKit, Mitteilungen, Standort, EventKit, Live-Aktivitäten, StoreKit, Kryptografie, Assistent
App/DesignSystem         Themen, Karten, Eingabefelder
App/Features             Oberflächen je Bereich
Shared                   Von App und Widgets genutzt: Snapshot, Aktivitäten, Aktions-Intents
Widgets                  Widgets und Live-Aktivitäten
Tests, UITests           App- und Oberflächentests
Scripts, Config          Build, Release, Einstellungen
```

Das Xcode-Projekt entsteht mit XcodeGen aus `project.yml` und liegt nicht im Repository.

## Leitgedanken
- **Ein Soll-Zustand, ein Abgleich.** `AlarmPlanner` und `NotificationPlanner` berechnen aus allen Daten den vollständigen Plan. Die Dienste gleichen ihn mit iOS ab. Urlaub, Feiertage und Schichten wirken dadurch überall sofort. Stabile, berechnete IDs verhindern Dubletten.
- **Ortszeit statt Zeitpunkte.** `Day` und `TimeOfDay` sind zeitzonenfrei. 7 Uhr bleibt 7 Uhr, auch nach Zeitumstellung oder Reise.
- **Laufendes als absolute Zeit.** Timer, Therapiestunde und Routine speichern Start und Ende. Nach einem Neustart stimmt die Restzeit.
- **Wecker.** Einfache Wochenserien nutzen den nativen AlarmKit-Wochenplan ohne Enddatum. Komplexe Serien werden als feste Termine bis zu 60 Tage voraus geplant, höchstens 60 gleichzeitig und fair verteilt. Der Diagnosebereich zeigt, bis wann.
- **Mitteilungen.** iOS erlaubt 64. Ortsregeln belegen Plätze, der Rest geht an die nächsten Termine.
- **Widgets** lesen nur `widget-snapshot.json` in der App-Gruppe. Therapie, Stimmung und Standorte stehen dort nie.
- **Widget-Werkstatt.** `DesignForeground` und `DesignBackground` in `Shared` zeichnen Entwürfe in App und Widget gleich. Bilder stehen als kleine Fassungen in `widget-photos` und nur, wenn Titel in Widgets erlaubt sind.
- **Sperrbildschirm und Kontrollzentrum.** `LockFace` in `Shared` zeichnet alle Inhalte für den Sperrbildschirm. Die Absichten der Kontrollzentrum-Elemente liegen in `Shared/ControlIntents.swift`, damit iOS sie in der App ausführt; sie laufen über `IntentBridge` und warten bei geschützter App auf das Entsperren.
- **Tageszeit-Design.** `DaytimePalette` im Kern mischt die Farben je Stunde, `RootView` gibt die Stunde in Viertelstunden an `Theme` weiter. Widgets behalten die Tagesfarbe.
- **Mitteilungsziele.** Alle angetippten Mitteilungen und Widget-Links laufen über `AppModel.open(_:id:day:)`. Das Ziel wartet bei geschützter App bis zum Entsperren und ersetzt nie einen offenen Editor.
- **Assistent.** Bekannte Sätze versteht ein deterministischer Parser. Nur für den Rest wird das On-Device-Modell gefragt. Ergebnis ist immer eine typisierte Aktion, die bestätigt werden muss. Löschen gibt es nicht.
