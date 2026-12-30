# Verwendete Apple-Berechtigungen

| Berechtigung | Wofür | Wann gefragt | Ohne sie |
| --- | --- | --- | --- |
| Wecker (AlarmKit) | Wecker, Timer, laute Therapiesignale | Beim ersten Wecker oder Timer | Wecker sind gespeichert, klingeln aber nicht; Timer melden sich per Mitteilung |
| Mitteilungen | Erinnerungen, Termine, Routinen | Bei der ersten Erinnerung | Einträge bleiben sichtbar |
| Zeitkritische Mitteilungen | Je Kategorie wählbar | Über iOS | Normale Mitteilung |
| Standort beim Verwenden | Ort speichern, einfache Ortsregeln, auf Wunsch Position einer Messung | Beim Anlegen | Koordinaten von Hand |
| Standort immer | Ortsregeln mit Filtern | Beim Speichern einer solchen Regel | Regel wird als nicht überwacht angezeigt |
| Erinnerungen, Kalender | Kopieren nach Tageshain | Beim Import | Alles andere funktioniert |
| Face ID | App- und Therapieschutz | Beim Einschalten | Gerätecode |

Entitlements: App-Gruppe `group.de.rj.tageshain`, zeitkritische Mitteilungen. Hintergrundmodus: `fetch`.
