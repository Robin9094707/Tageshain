#!/usr/bin/env python3
"""App-Store-Connect-Hilfen für den Release-Workflow.

Liest Zugangsdaten nur aus Umgebungsvariablen und gibt sie nie aus.
Befehle: check | team | next-build <version> | wait <version> <build> | beta <version> <build>
"""
import base64, json, os, subprocess, sys, tempfile, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

BUNDLE = "de.rj.tageshain"
GROUP = "Tageshain – Interne Beta"
API = "https://api.appstoreconnect.apple.com/v1/"
ROOT = Path(__file__).resolve().parent.parent


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def raw_signature(der):
    """Wandelt die DER-Signatur von openssl in das JWT-Format (r || s) um."""
    def integer(i):
        assert der[i] == 2
        n = der[i + 1]
        return int.from_bytes(der[i + 2:i + 2 + n], "big").to_bytes(32, "big"), i + 2 + n
    assert der[0] == 0x30 and der[1] < 0x80
    r, i = integer(2)
    s, _ = integer(i)
    return r + s


_token = (None, 0)


def token():
    global _token
    if time.time() < _token[1] - 120:
        return _token[0]
    now = int(time.time())
    header = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"}
    message = b64(json.dumps(header).encode()) + b"." + b64(json.dumps(claims).encode())
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]],
                         input=message, capture_output=True, check=True).stdout
    _token = ((message + b"." + b64(raw_signature(der))).decode(), now + 900)
    return _token[0]


class ApiError(Exception):
    def __init__(self, status, body):
        self.status = status
        try:
            self.details = "; ".join(f"{e.get('code')}: {e.get('detail') or e.get('title')}" for e in json.loads(body)["errors"])
        except Exception:
            self.details = "keine lesbare Fehlermeldung"
        super().__init__(f"HTTP {status} – {self.details}")


def call(method, path, body=None, **query):
    url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = json.dumps(body).encode() if body else None
    for attempt in range(4):
        request = urllib.request.Request(url, data, {"Authorization": "Bearer " + token(), "Content-Type": "application/json"}, method=method)
        try:
            with urllib.request.urlopen(request, timeout=60) as r:
                text = r.read()
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as e:
            # Schreibzugriffe nicht blind wiederholen, sonst entstehen Dubletten.
            if (e.code == 429 or (e.code >= 500 and method == "GET")) and attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise ApiError(e.code, e.read()) from None


def app_id():
    apps = [a for a in call("GET", "apps", **{"filter[bundleId]": BUNDLE})["data"] if a["attributes"]["bundleId"] == BUNDLE]
    if not apps:
        sys.exit(f"Für {BUNDLE} gibt es in diesem App-Store-Connect-Konto keine App, oder der Schlüssel hat keinen Zugriff darauf.")
    return apps[0]["id"], apps[0]["attributes"]["name"]


def find_build(app, version, build):
    data = call("GET", "builds", **{"filter[app]": app, "filter[version]": build, "filter[preReleaseVersion.version]": version, "limit": 1})["data"]
    return data[0] if data else None


def check():
    _, name = app_id()
    print(f"Zugang in Ordnung. App gefunden: {name} ({BUNDLE})")


def next_build(version):
    app, _ = app_id()
    # Über alle Versionen hinweg fortlaufend, damit nie eine Nummer doppelt vergeben wird.
    data = call("GET", "builds", **{"filter[app]": app, "sort": "-uploadedDate", "limit": 200, "fields[builds]": "version"})["data"]
    used = [int(b["attributes"]["version"]) for b in data if b["attributes"]["version"].isdigit()]
    print(max(max(used, default=0) + 1, int(os.environ.get("GITHUB_RUN_NUMBER", "1"))))


def team():
    """Die Team-ID steht im Präfix der registrierten Bundle-ID."""
    found = [b for b in call("GET", "bundleIds", **{"filter[identifier]": BUNDLE})["data"] if b["attributes"]["identifier"] == BUNDLE]
    if not found:
        sys.exit(f"Die Bundle-ID {BUNDLE} ist im Entwicklerkonto nicht sichtbar.")
    print(found[0]["attributes"]["seedId"])


def wait(version, build):
    app, _ = app_id()
    end = time.time() + 40 * 60
    while time.time() < end:
        b = find_build(app, version, build)
        state = b["attributes"]["processingState"] if b else "NOCH_NICHT_SICHTBAR"
        print(time.strftime("%H:%M:%S"), state, flush=True)
        if state == "VALID":
            return
        if state in ("FAILED", "INVALID"):
            sys.exit("Apple hat den Build abgelehnt. Details stehen in App Store Connect und in der E-Mail von Apple.")
        time.sleep(30)
    sys.exit("Apple verarbeitet den Build nach 40 Minuten noch. Der Upload war erfolgreich; der Status steht in App Store Connect.")


def beta(version, build):
    app, _ = app_id()
    b = find_build(app, version, build)["id"]
    description = (ROOT / "Documentation/TestFlight/Beschreibung.txt").read_text().strip()
    notes = (ROOT / "Documentation/TestFlight/Testhinweise.txt").read_text().strip()

    def localize(kind, parent, parent_id, attributes):
        existing = [x for x in call("GET", f"{parent}s/{parent_id}/{kind}")["data"] if x["attributes"]["locale"].startswith("de")]
        if existing:
            call("PATCH", f"{kind}/{existing[0]['id']}", {"data": {"type": kind, "id": existing[0]["id"], "attributes": attributes}})
        else:
            call("POST", kind, {"data": {"type": kind, "attributes": {"locale": "de-DE"} | attributes,
                                         "relationships": {parent: {"data": {"type": parent + "s", "id": parent_id}}}}})

    problems = []

    def step(title, action):
        try:
            action()
            print("OK:", title)
        except ApiError as e:
            problems.append(title)
            print(f"::warning::{title}: {e}")

    step("Beta-Beschreibung", lambda: localize("betaAppLocalizations", "app", app, {"description": description}))
    step("Testhinweise", lambda: localize("betaBuildLocalizations", "build", b, {"whatsNew": notes}))

    def group():
        groups = call("GET", "betaGroups", **{"filter[app]": app, "limit": 200})["data"]
        match = [g for g in groups if g["attributes"]["name"] == GROUP and g["attributes"]["isInternalGroup"]]
        if match:
            g = match[0]
        else:
            # Interne Gruppe ohne öffentlichen Link; Personen werden nicht automatisch eingeladen.
            g = call("POST", "betaGroups", {"data": {"type": "betaGroups",
                     "attributes": {"name": GROUP, "isInternalGroup": True, "hasAccessToAllBuilds": True},
                     "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
        if not g["attributes"].get("hasAccessToAllBuilds"):
            call("POST", f"betaGroups/{g['id']}/relationships/builds", {"data": [{"type": "builds", "id": b}]})
        testers = call("GET", f"betaGroups/{g['id']}/betaTesters", limit=200)["data"]
        print(f"Gruppe „{GROUP}“ hat {len(testers)} Testpersonen.")
    step("Interne Testgruppe", group)
    detail = call("GET", f"builds/{b}/buildBetaDetail")["data"]["attributes"]
    print("Interner Teststatus:", detail.get("internalBuildState"))
    if problems:
        sys.exit("Der Build ist hochgeladen, aber nicht alles wurde eingerichtet: " + ", ".join(problems))


def selftest():
    """Prüft die Token-Erzeugung mit einem Wegwerfschlüssel, ohne Netzwerk und ohne Secrets."""
    with tempfile.TemporaryDirectory() as d:
        key, pub, sig = (Path(d) / n for n in ("k.pem", "p.pem", "s.der"))
        subprocess.run(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key], check=True)
        os.environ |= {"ASC_KEY_PATH": str(key), "ASC_KEY_ID": "TEST", "ASC_ISSUER_ID": "TEST"}
        for _ in range(20):
            global _token
            _token = (None, 0)
            head, claims, signature = token().split(".")
            raw = base64.urlsafe_b64decode(signature + "==")
            assert len(raw) == 64
            def der_int(v):
                v = v.lstrip(b"\0") or b"\0"
                v = (b"\0" if v[0] & 0x80 else b"") + v
                return bytes([2, len(v)]) + v
            body = der_int(raw[:32]) + der_int(raw[32:])
            sig.write_bytes(bytes([0x30, len(body)]) + body)
            subprocess.run(["openssl", "ec", "-in", key, "-pubout", "-out", pub], check=True, capture_output=True)
            subprocess.run(["openssl", "dgst", "-sha256", "-verify", pub, "-signature", sig], input=f"{head}.{claims}".encode(), check=True, capture_output=True)
    print("Selbsttest bestanden")


if __name__ == "__main__":
    commands = {"check": check, "next-build": next_build, "team": team, "wait": wait, "beta": beta, "selftest": selftest}
    if len(sys.argv) < 2 or sys.argv[1] not in commands:
        sys.exit(__doc__)
    try:
        commands[sys.argv[1]](*sys.argv[2:])
    except ApiError as e:
        hint = {401: " Der Schlüssel, die Key-ID oder die Issuer-ID passt nicht.", 403: " Die Rolle des Schlüssels reicht nicht aus oder in App Store Connect ist eine Vereinbarung offen."}.get(e.status, "")
        sys.exit(f"App Store Connect meldet {e}.{hint}")
