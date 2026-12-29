# Release zu TestFlight

Der Workflow **TestFlight** startet nur von Hand und veröffentlicht nichts im App Store.

1. CI ist grün, `CHANGELOG.md` hat einen Eintrag für die Version in `Config/Shared.xcconfig`, Testhinweise sind aktuell.
2. GitHub → *Actions* → *TestFlight* → *Run workflow*:
   - **nur-zugang-pruefen**: prüft Schlüssel, App-Eintrag und nächste Build-Nummer. Es wird nichts verändert.
   - **hochladen**: baut, signiert, prüft, lädt hoch, wartet auf die Verarbeitung und richtet die interne Gruppe „Tageshain – Interne Beta“ ein.
3. Danach in App Store Connect kontrollieren: Verarbeitung, Export-Compliance, Testgruppe.

## Auf Zuruf
Der Eigentümer schreibt im Chat „Lade die App auf TestFlight hoch“. Das genügt als Freigabe für diesen Upload. Danach erledigt Claude:

1. Alle Tests und `Scripts/archive.sh` ausführen, Version, `CHANGELOG.md` und Testhinweise prüfen, alles auf GitHub sichern.
2. Zugang prüfen und das Ergebnis abwarten:
   `gh api -X POST repos/Robin9094707/Tageshain/actions/workflows/testflight.yml/dispatches -f ref=claude/magical-sagan-34e7tr -f 'inputs[modus]=nur-zugang-pruefen'`
3. Denselben Befehl mit `hochladen` starten und den Lauf bis zum Ende verfolgen. `ref` muss immer der Standard-Branch sein.
4. Ehrlich berichten: hochgeladen, verarbeitet und installierbar getrennt nennen, dazu offene Schritte für den Eigentümer.

Nach einem Fehlschlag zuerst die Ursache klären. Vor einem neuen Versuch prüfen, ob der Build bereits bei Apple angekommen ist.

**Wenn GitHub keinen freien Mac hat:** Mit derselben Freigabe darf der Upload vom Mac des Eigentümers erfolgen, über das in Xcode angemeldete Apple-Konto und ohne die GitHub-Secrets: Archiv mit `Scripts/archive.sh` bauen, dann `xcodebuild -exportArchive -allowProvisioningUpdates` mit einer Kopie von `Config/ExportOptions.plist`, darin `destination` = `upload`, `manageAppVersionAndBuildNumber` = `true` und die eigene `teamID`. Die Kopie nicht einchecken. Testhinweise und Testgruppe danach in App Store Connect kontrollieren.

Beide Wege sind noch nicht erprobt.

## Einzelheiten
- **Build-Nummer:** höchste vorhandene Nummer in App Store Connect plus eins, mindestens die Laufnummer des Workflows. Es läuft immer nur ein Release gleichzeitig.
- **Signatur:** Das Archiv entsteht ohne Zertifikat. Erst der Export signiert mit einem von Apple verwalteten Cloud-Zertifikat. Es werden keine Zertifikate widerrufen.
- **Testpersonen:** Der Workflow lädt niemanden ein. Personen fügst du in App Store Connect selbst zur Gruppe hinzu.
- **Export-Compliance:** `ITSAppUsesNonExemptEncryption` ist absichtlich nicht gesetzt. Tageshain verschlüsselt Sicherungen mit Apples CryptoKit. Die Frage dazu beantwortest du in App Store Connect selbst; bis dahin steht der Build auf „Compliance fehlt“.
- **Automatik:** Ein Upload bei jeder Änderung ist nicht aktiv. Er kommt erst nach dem ersten erfolgreichen Release und deiner Zustimmung.

Drei Dinge sind verschieden: *hochgeladen*, *von Apple verarbeitet* und *in TestFlight installierbar*.
