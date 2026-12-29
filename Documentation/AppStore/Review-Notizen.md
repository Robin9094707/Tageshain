# Notizen für die App-Prüfung (Entwurf)

- Kein Konto nötig, alle Funktionen sind frei zugänglich.
- Die Therapieplanung ist ein optionaler Zeit- und Notizplaner. Sie stellt keine Diagnosen, bewertet nichts und zeigt beim ersten Öffnen einen Hinweis. Einschalten: Mehr → Allgemein & Bereiche.
- AlarmKit wird für vom Benutzer gestellte Wecker und Timer verwendet. Optionale Aufwachaufgaben verhindern das Beenden des Systemweckers nicht; Folgewecker sind auf höchstens fünf begrenzt und abschaltbar.
- „Standort immer“ wird nur für Ortsregeln mit Zeitfenster, Wochentagen oder Mindestabstand benötigt. Test: Mehr → Orte.
- Diese Version enthält keine In-App-Käufe. Der Bereich „Tageshain unterstützen“ ist im Code vorbereitet, aber unsichtbar, solange keine Produkte angelegt sind.
- Der einfache Modus (Einrichtung oder Mehr → Allgemein & Bereiche) blendet Bereiche nur aus.
- Hintergrundmodus „fetch“ hält die Vorausplanung der Wecker aktuell.
