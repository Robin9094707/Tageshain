# Datenspeicherung und Migration

Alle Einträge liegen in einer SwiftData-Tabelle `StoredRecord` (ID, Art, JSON-Inhalt, Änderungsdatum) im Schema `SchemaV1`. Der Inhalt sind die Wertetypen aus `TageshainCore`.

## Neue Felder
- Neues Feld mit Standardwert in den Typ aufnehmen. `TolerantCodec` ergänzt fehlende Felder beim Lesen aus dem Prototyp `init()`. Dafür ist keine Migration nötig.
- Optionale Felder müssen im Prototyp `nil` sein (ein Test prüft das).
- Neue Felder **innerhalb von Listen-Elementen** (z. B. `Subtask`, `TherapySegment`) müssen optional sein.
- Felder nie umbenennen und ihre Bedeutung nie ändern. Stattdessen ein neues Feld anlegen und das alte weiter lesen.
- Fälle von Enums nie entfernen oder umbenennen.

## Änderungen an der Tabelle selbst
`SchemaV2` anlegen, `SchemaV1` unverändert lassen und eine Stufe in `TageshainMigrationPlan` ergänzen. Zusätzlich einen Test schreiben, der eine Datei mit altem Schema öffnet.

## Neue Arten von Einträgen
Eine neue Art (`RecordKind`) braucht keine Tabellenänderung. Bilder (`photo`) liegen als verkleinertes JPEG im Inhalt und sind damit Teil jeder Sicherung. Die kleineren Fassungen für Widgets in der App-Gruppe werden daraus jederzeit neu erzeugt.

Neue Karten der Heute-Ansicht werden über `dashboardRevision` genau einmal ergänzt. Danach zählt nur, was der Benutzer eingestellt hat.

Neue Standards für Anordnung und Design übernimmt `AppSettings.adoptNewStandards` ebenfalls genau einmal (`dashboardRevision` 4, `appearanceRevision` 1): die neue Anordnung nur bei unveränderter alter Anordnung, das Design „Tageszeit“ nur anstelle von „Tageshain Original“. Alles andere bleibt, wie es war.

## Wenn etwas schiefgeht
- Nicht lesbare Einträge bleiben gespeichert, werden unter „Datenschutz & Sicherung“ gemeldet und sind in jeder Sicherung enthalten.
- Lässt sich die Datenbank nicht öffnen, erscheint eine Wiederherstellungsansicht. Es wird nichts gelöscht.

## Sicherungsformat
Format 1: JSON mit `StoredItem`-Einträgen. `Packages/TageshainCore/Tests/…/Fixtures/backup-v1.json` ist ein eingefrorenes Beispiel und muss für immer lesbar bleiben. Für jede neue Formatversion kommt eine weitere Datei hinzu.

| Version | Schema | Sicherungsformat | Änderung |
| --- | --- | --- | --- |
| 1.0.0 | V1 | 1 | Erste Version |
| 1.1.0 | V1 | 1 | Neue Arten `departure`, `lastTime`, `storedThing`; neue Felder mit Standardwert bzw. optional (`simpleMode`, `photoZoom`, `photoFocusX` u. a.). Schnellaktionen entfallen einmalig von der Startseite, sofern nie angepasst |
| 1.2.0 | V1 | 1 | Neue Arten `levelReading`, `counter`; neue Felder mit Standardwert (`rulerScale`, `decisionOptions`). `dashboardRevision` 5: neue Karte `timeline`. Unveränderte Startseiten erhalten die neue Anordnung, eigene Anordnungen behalten alles und bekommen die Zeitleiste einmalig oben dazu; nur die Karte „Termine“ entfällt dort, weil die Zeitleiste sie enthält (weiter unter „Weitere Karten“) |
