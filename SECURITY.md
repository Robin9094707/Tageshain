# Sicherheit

- Apple-Zugangsdaten liegen nur in GitHub-Secrets. Einzig `.github/workflows/testflight.yml` verwendet sie, nur nach Start von Hand und nur auf dem Hauptzweig. Pull Requests erhalten sie nie.
- Der private Schlüssel liegt während des Laufs als geschützte Datei auf einem Wegwerf-Rechner und wird am Ende gelöscht. Er wird weder ausgegeben noch als Ergebnisdatei abgelegt.
- Fremde GitHub-Actions sind auf geprüfte Commits festgelegt, XcodeGen per Prüfsumme.
- Der normale CI-Lauf hat nur Leserechte.
- Verschlüsselte Sicherungen: AES-256-GCM, PBKDF2-HMAC-SHA256 mit 600.000 Durchläufen und zufälligem Salt.
- App- und Therapieschutz nutzen Face ID, Touch ID oder den Gerätecode von iOS. Das ist ein Zugriffsschutz in der App, keine zusätzliche Verschlüsselung.

Sicherheitslücken bitte nicht öffentlich mit Details melden, sondern über „Report a vulnerability“ im Bereich *Security* des Repositorys, sofern dort aktiviert.

Falls ein Schlüssel versehentlich sichtbar wird: sofort in App Store Connect widerrufen und das Secret ersetzen.
