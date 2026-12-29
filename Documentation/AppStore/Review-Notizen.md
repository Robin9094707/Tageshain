# Notizen für die App-Prüfung

Dieser Text steht bei Apple in den Prüfnotizen (Englisch, weil die Prüfer international arbeiten).

```text
Tageshain is a German-language day planner for iPhone: reminders, alarms, timers, calendar planning, routines and shopping lists. No account or login is needed. All features are free and there are no in-app purchases in this version. All data stays on the device; the app has no server.

Permissions are only requested when the matching feature is used:
- Alarms (AlarmKit): alarms and timers created by the user. Test: tab "Wecker", then the plus button. Optional wake-up tasks never prevent the user from stopping the system alarm; follow-up alarms are limited to five and can be turned off.
- Notifications: reminders, events and routines created by the user.
- Location "Always": only for place rules with a time window, weekdays or a minimum interval. Test: "Mehr" > "Orte". No movement history is recorded.
- Calendars and Reminders: read only, to copy entries the user selects.

The optional therapy planner ("Mehr" > "Therapie", enable it under "Mehr" > "Allgemein & Bereiche") is a scheduling and note-taking tool. It gives no diagnosis, medical advice or treatment, and shows a notice on first use.

The simple mode ("Einfacher Modus") only hides sections and uses larger text.
Background mode "fetch" keeps upcoming alarms scheduled.
```
