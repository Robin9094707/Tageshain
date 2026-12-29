# Einmalige Einrichtung

## 1. API-Schlüssel
App Store Connect → *Benutzer und Zugriff* → *Integrationen* → *App Store Connect API* → Team-Schlüssel mit Rolle **Admin**. Diese Rolle wird benötigt, weil die Signatur in der Cloud von Apple entsteht.

GitHub → Repository → *Settings* → *Secrets and variables* → *Actions*:

| Name | Inhalt |
| --- | --- |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer-ID über der Schlüsselliste |
| `APP_STORE_CONNECT_KEY_ID` | ID des Schlüssels |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Vollständiger Inhalt der `.p8`-Datei |

## 2. Zusätzlicher Schutz (freiwillig)
Normalerweise genügt dein Satz im Chat. Wer zusätzlich jeden Upload auf GitHub anklicken möchte:

GitHub → *Settings* → *Environments* → `testflight` → *Required reviewers* → dich selbst eintragen. Dann wartet jeder Release-Lauf auf deinen Klick. Noch sicherer: die drei Secrets dort statt auf Repository-Ebene ablegen.

## 3. Vereinbarungen
App Store Connect → *Business*: offene Vereinbarungen bestätigen. Für die freiwillige Unterstützung ist später zusätzlich die Vereinbarung für kostenpflichtige Apps mit Bank- und Steuerdaten nötig.

## 4. Freiwillige Unterstützung (später)
Vier Verbrauchsartikel mit den IDs `de.rj.tageshain.tip.small`, `.medium`, `.large` und `.extra` anlegen. Bis dahin bleibt der Bereich in der App unsichtbar.
