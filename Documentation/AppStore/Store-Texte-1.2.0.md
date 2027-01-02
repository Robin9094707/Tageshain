# App-Store-Texte für 1.2.0 (als Entwurf in App Store Connect, nicht eingereicht)

Im App Store steht derzeit 1.1.0 mit den Texten aus `Store-Texte.md`. Name, Untertitel, Kategorien, Preis und Suchbegriffe bleiben unverändert.

## Neue Funktionen in dieser Version
```text
DEIN TAG AUF EINEN BLICK
Auf „Heute“ zeigt eine Zeitleiste, was gerade läuft, was folgt und wo noch Luft ist. Ein Tipp führt dich direkt an die passende Stelle deiner Planung.

NEU: DER WERKZEUGKASTEN
Wasserwaage, Lineal, Zähler, Teilen & Sparen und ein Entscheider für alle Fälle, in denen du dich nicht festlegen kannst. Messungen der Wasserwaage kannst du sichern und später vergleichen. Du findest alles unter „Mehr“.

EIN SCHÖNERER START
24 bewegte Szenen begrüßen dich passend zur Tageszeit: Nebel am Morgen, Heißluftballons am Nachmittag, Himmelslaternen am Abend, Polarlicht in der Nacht. Der Himmel läuft im Zeitraffer bis zu deiner Stunde. Du kannst die Begrüßung abschalten oder mit einem Tipp überspringen.

SCHNELLER UND RUHIGER
• Das Plus im Wecker-Bereich legt sofort einen Wecker oder Timer an.
• Die Bereiche blenden sanft ineinander über.
• Eine leichte Haptik begrüßt dich beim Start. Du kannst sie abschalten.

Deine Einträge, Wecker und Einstellungen bleiben erhalten. Hast du deine Startseite selbst angeordnet, kommt die Zeitleiste oben dazu.
```

## Werbetext (max. 170 Zeichen)
```text
Neu: dein ganzer Tag als Zeitleiste und ein Werkzeugkasten mit Wasserwaage, Lineal und mehr. Ohne Konto, ohne Werbung, ohne Tracking.
```

## Beschreibung
Gegenüber 1.1.0 ändern sich nur zwei Stellen, der Rest bleibt wie in `Store-Texte.md`.

**DEIN TAG AUF EINEN BLICK** ersetzen durch:
```text
DEIN TAG AUF EINEN BLICK
Die Zeitleiste auf „Heute“ zeigt, was läuft, was folgt und wo noch Luft ist. Dazu Tag, Woche und Monat in der Planung. Routinen ohne Serien und ohne Vorwürfe. Widgets, die du mit eigenen Bildern gestaltest.
```

**Nach ABENDBLICK** einfügen:
```text
WERKZEUGKASTEN
Wasserwaage, Lineal, Zähler, Teilen & Sparen und Entscheider. Praktisch für den Alltag, kein Ersatz für geeichte Messgeräte.
```

## Prüfnotizen für Apple
Im Text aus `Review-Notizen.md` den Punkt zum Standort ersetzen:
```text
- Location "When In Use": to save a place, and optionally to note the current position with a saved spirit level reading. Test: "Mehr" > "Werkzeugkasten" > "Wasserwaage".
- Location "Always": only for place rules with a time window, weekdays or a minimum interval. Test: "Mehr" > "Orte". No movement history is recorded.
```
Am Ende ergänzen:
```text
New in 1.2.0: a timeline on the "Heute" tab and a toolbox under "Mehr" > "Werkzeugkasten" (spirit level, ruler, counter, bill splitting and price comparison, random decision helper). The spirit level reads device motion only while it is open. It is meant for everyday use, not as a certified measuring instrument.
```

## Datenschutzangaben
Vorschlag unverändert „Es werden keine Daten erfasst“, weil auch Messungen und vermerkte Positionen auf dem Gerät bleiben. Die Bestätigung liegt beim Eigentümer.

## Bilder
Alle zehn am 02.01.2027 neu aufgenommen, `Bilder-1.2.0`, 1320 × 2868, synthetische Beispieldaten. Mehr als zehn erlaubt Apple nicht. Reihenfolge wie nummeriert:
1 Heute mit Zeitleiste, 2 Begrüßung am Morgen, 3 Zeitleiste, 4 Wecker, 5 Plus, 6 Losgehen, 7 Einfacher Modus, 8 Mehr mit Werkzeugkasten, 9 Einkauf, 10 Begrüßung in der Nacht.

- Apple möchte Bilder der App in Benutzung, nicht nur Startbilder. Deshalb steht „Heute“ vorn und es sind nur zwei Begrüßungen dabei.
- Aufgenommen an einem Samstag; die Beispieldaten zeigen trotzdem „Arbeit“.
- Neu erzeugen: `testStoreScreenshots` mit `TEST_RUNNER_STORE_TZ`, Begrüßungen mit `testStoreScene` und `TEST_RUNNER_STORE_SCENE` (z. B. `night-aurora`).

## Vor der Einreichung
- [ ] Eigentümer: neuer Build von 1.2.0 (mit den Begrüßungen, noch nicht hochgeladen) auf dem iPhone geprüft, vor allem Update mit vorhandenen Daten, Wecker, Wasserwaage, Lineal und Haptik
- [x] Eigentümer: Bilder freigegeben am 02.01.2027
- [ ] Eigentümer: Texte freigegeben
- [ ] Datenschutzseite veröffentlicht (`docs/datenschutz.html`, geht mit dem Hochladen zu GitHub online)
- [x] Bild „Heute“ und alle übrigen Bilder neu aufgenommen
- [x] Texte, Prüfnotizen und Bilder als Entwurf bei Apple eingetragen
- [ ] Neuer Build hochgeladen und der Version zugeordnet
- [ ] Eigentümer: ausdrückliches Ja zur Einreichung
