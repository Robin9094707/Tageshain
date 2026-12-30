# Datenschutz

Tageshain hat keinen Server. Einträge werden auf dem Gerät gespeichert und verarbeitet. Es gibt keine Registrierung, keine Werbung, kein Tracking, keine Analyse- oder Absturzdienste und keine externen KI-Dienste.

## Was wo liegt
| Daten | Ort | Schutz |
| --- | --- | --- |
| Alle Einträge | App-Bereich, SwiftData | iOS-Verschlüsselung bis zur ersten Entsperrung nach dem Start (nötig, damit Wecker bei gesperrtem iPhone funktionieren); standardmäßig nicht in Gerätebackups |
| Widget-Auszug | App-Gruppe | Nur Titel, Zeiten und Fortschritt; keine Therapie-, Stimmungs- oder Standortdaten |
| Sicherungen | Nur wo du sie ablegst | Optional AES-256-GCM, Schlüssel per PBKDF2 aus dem Kennwort |

Ohne eigene Sicherung gehen die Daten bei Geräteverlust verloren.

## Apple-Dienste, die Verbindungen nutzen können
- **App Store (StoreKit):** Beim Öffnen von „Mehr“ wird gefragt, ob Unterstützungsprodukte verfügbar sind. Käufe wickelt Apple ab.
- **Siri und Kurzbefehle:** Apple kann Spracheingaben über eigene Server verarbeiten. Abschaltbar; Therapieinhalte sind dort nie verfügbar.
- **Standort:** iOS bestimmt ihn mit eigenen Verfahren. Tageshain überträgt ihn nicht und speichert keine Bewegungen. Karten- oder Adresssuche gibt es nicht. Eine Messung der Wasserwaage enthält nur dann eine ungefähre Position, wenn du „Aktuellen Standort vermerken“ antippst; sie bleibt auf dem Gerät und in deinen eigenen Sicherungen.
- **Lagesensor:** Die Wasserwaage liest die Neigung nur, solange sie geöffnet ist. Gespeichert wird nur, was du sicherst.
- **Apple Erinnerungen und Kalender:** Es wird nur gelesen und kopiert.
- **Apple Intelligence:** Nur das Modell auf dem Gerät, kein Private Cloud Compute.

## Berechtigungen
Jede wird erst gefragt, wenn die passende Funktion genutzt wird. Übersicht: `Documentation/AppStore/Berechtigungen.md`.
