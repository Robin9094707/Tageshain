# Release zu TestFlight

Der Workflow **TestFlight** startet nur von Hand und veröffentlicht nichts im App Store.

1. CI ist grün, `CHANGELOG.md` hat einen Eintrag für die Version in `Config/Shared.xcconfig`, Testhinweise sind aktuell.
2. GitHub → *Actions* → *TestFlight* → *Run workflow*:
   - **nur-zugang-pruefen**: prüft Schlüssel, App-Eintrag und nächste Build-Nummer. Es wird nichts verändert.
   - **hochladen**: baut, signiert, prüft, lädt hoch, wartet auf die Verarbeitung und richtet die interne Gruppe „Tageshain – Interne Beta“ ein.
3. Danach in App Store Connect kontrollieren: Verarbeitung, Export-Compliance, Testgruppe.

## Einzelheiten
- **Build-Nummer:** höchste vorhandene Nummer in App Store Connect plus eins, mindestens die Laufnummer des Workflows. Es läuft immer nur ein Release gleichzeitig.
- **Signatur:** Das Archiv entsteht ohne Zertifikat. Erst der Export signiert mit einem von Apple verwalteten Cloud-Zertifikat. Es werden keine Zertifikate widerrufen.
- **Testpersonen:** Der Workflow lädt niemanden ein. Personen fügst du in App Store Connect selbst zur Gruppe hinzu.
- **Export-Compliance:** `ITSAppUsesNonExemptEncryption` ist absichtlich nicht gesetzt. Tageshain verschlüsselt Sicherungen mit Apples CryptoKit. Die Frage dazu beantwortest du in App Store Connect selbst; bis dahin steht der Build auf „Compliance fehlt“.
- **Automatik:** Ein Upload bei jeder Änderung ist nicht aktiv. Er kommt erst nach dem ersten erfolgreichen Release und deiner Zustimmung.

Drei Dinge sind verschieden: *hochgeladen*, *von Apple verarbeitet* und *in TestFlight installierbar*.
