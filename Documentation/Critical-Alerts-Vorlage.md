# Vorlage: Antrag auf kritische Mitteilungen

Nicht eingereicht. Ein Antrag wird nur mit Zustimmung des Eigentümers gestellt. Apple genehmigt ihn vor allem für Gesundheit, Sicherheit und Notfälle; für eine allgemeine Planungs-App ist eine Ablehnung wahrscheinlich.

- **App:** Tageshain, `de.rj.tageshain`
- **Zweck:** *[konkreten Fall beschreiben, in dem eine verpasste Mitteilung ernste Folgen hat]*
- **Warum AlarmKit und zeitkritische Mitteilungen nicht genügen:** *[begründen]*
- **Kontrolle:** Standardmäßig aus, je Kategorie einschaltbar, eigene Zustimmung über iOS.

Nach einer Genehmigung: Entitlement `com.apple.developer.usernotifications.critical-alerts` ergänzen, `TGCriticalAlertsApproved` in `project.yml` auf `true` setzen und die Zustimmungsabfrage in `NotificationService` ergänzen. Bis dahin zeigt die App „Nicht verfügbar“, und der Build ist nicht betroffen.
