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

**Vom Mac des Eigentümers (bevorzugt, erprobt mit 1.0.0 und 1.1.0):** Mit derselben Freigabe, ohne GitHub-Secrets. Es wird die P8-Datei des Eigentümers an ihrem Ort benutzt, nie kopiert, ausgegeben oder eingecheckt.
1. `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_PATH` und `SSL_CERT_FILE=/etc/ssl/cert.pem` setzen, dann `Scripts/asc.py check` und `next-build <Version>`.
2. `Scripts/archive.sh <Archiv> <Build>`.
3. Signieren mit `xcodebuild -exportArchive -allowProvisioningUpdates` und einer Kopie von `Config/ExportOptions.plist` samt `teamID`. Hier genügt die Xcode-Anmeldung, **ohne** `-authenticationKey…`.
4. Hochladen mit `xcrun altool --validate-app` und `--upload-app` und dem Schlüssel (`API_PRIVATE_KEYS_DIR`). Es zählt „UPLOAD SUCCEEDED“; die Zeile „Failed to create URL for CDUploaderStateInfoResumeFilePath“ ist harmlos.
5. `Scripts/asc.py wait` und `beta`.

`destination` = `upload` über die Xcode-Anmeldung scheitert mit „providerId“; nicht erneut versuchen. Nie gleichzeitig einen Upload über GitHub laufen lassen. Der Upload über GitHub ist noch nicht erprobt, dort bestand nur die Zugangsprüfung.

## Einzelheiten
- **Build-Nummer:** höchste vorhandene Nummer in App Store Connect plus eins, mindestens die Laufnummer des Workflows. Es läuft immer nur ein Release gleichzeitig.
- **Signatur:** Das Archiv entsteht ohne Zertifikat. Erst der Export signiert mit einem von Apple verwalteten Cloud-Zertifikat. Es werden keine Zertifikate widerrufen.
- **Testpersonen:** Der Workflow lädt niemanden ein. Personen fügst du in App Store Connect selbst zur Gruppe hinzu.
- **Export-Compliance:** `ITSAppUsesNonExemptEncryption` ist absichtlich nicht gesetzt. Tageshain verschlüsselt Sicherungen mit Apples CryptoKit. Die Frage dazu beantwortest du in App Store Connect selbst; bis dahin steht der Build auf „Compliance fehlt“.
- **Automatik:** Ein Upload bei jeder Änderung ist nicht aktiv. Er kommt erst nach dem ersten erfolgreichen Release und deiner Zustimmung.

Drei Dinge sind verschieden: *hochgeladen*, *von Apple verarbeitet* und *in TestFlight installierbar*.
