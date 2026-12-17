"""Lokalny serwer HTTP (tylko 127.0.0.1) + API JSON dla interfejsu."""
from __future__ import annotations

import json
import os
import secrets
import string
import threading
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

from . import config, executor, journal, planner, prompt_ai, sandbox, scanner, undo
from .fsutil import is_link_stat, lp, to_json
from .schemas import parse_text

WEB = os.path.join(config.PKG_DIR, "web")
STATIC = {"app.js": "application/javascript; charset=utf-8", "style.css": "text/css; charset=utf-8"}
MAX_BODY = 64 * 1024 * 1024


class Job:
    def __init__(self, typ, fn):
        self.id = secrets.token_hex(4)
        self.typ = typ
        self.cancel = threading.Event()
        self.postep = {}
        self.wynik = None
        self.blad = None
        self.done = False
        self.t = threading.Thread(target=self._run, args=(fn,), daemon=True)

    def _run(self, fn):
        try:
            self.wynik = fn(self)
        except Exception as e:  # noqa: BLE001
            self.blad = f"{type(e).__name__}: {e}"
            traceback.print_exc()
        finally:
            self.done = True

    def progress(self, **kw):
        self.postep = kw

    def view(self):
        return {"id": self.id, "typ": self.typ, "postep": self.postep, "gotowe": self.done,
                "blad": self.blad, "wynik": self.wynik if self.done else None}


class State:
    def __init__(self, port):
        self.port = port
        self.token = secrets.token_urlsafe(24)
        self.lock = threading.Lock()
        self.job: Job | None = None
        self.skan = None
        self.plan = None
        self.unlocked: set = set()
        self.kompilacja = None
        self.notices = journal.recover_all()

    def start_job(self, typ, fn):
        with self.lock:
            if self.job and not self.job.done:
                raise RuntimeError("Trwa inne zadanie — poczekaj na jego zakończenie.")
            self.job = Job(typ, fn)
            self.job.t.start()
            return self.job


def quick_places():
    home = os.path.expanduser("~")
    out = []
    cand = [("Katalog domowy", home), ("Pobrane", os.path.join(home, "Downloads")),
            ("Pulpit", os.path.join(home, "Desktop")), ("Dokumenty", os.path.join(home, "Documents")),
            ("Obrazy", os.path.join(home, "Pictures"))]
    for var in ("OneDrive", "OneDriveConsumer", "OneDriveCommercial"):
        v = os.environ.get(var)
        if v:
            cand += [(f"OneDrive", v), ("OneDrive / Pulpit", os.path.join(v, "Desktop")),
                     ("OneDrive / Dokumenty", os.path.join(v, "Documents"))]
    icloud = os.path.join(home, "Library", "Mobile Documents", "com~apple~CloudDocs")
    cand.append(("iCloud Drive", icloud))
    if os.name == "nt":
        for L in string.ascii_uppercase:
            cand.append((f"Dysk {L}:", f"{L}:\\"))
    elif os.path.isdir("/Volumes"):
        for v in sorted(os.listdir("/Volumes")):
            cand.append((f"Wolumen {v}", os.path.join("/Volumes", v)))
    seen = set()
    for label, p in cand:
        if p not in seen and os.path.isdir(p):
            seen.add(p)
            out.append({"etykieta": label, "sciezka": to_json(p)})
    return out


def list_dirs(path):
    path = os.path.abspath(os.path.expanduser(path or "~"))
    dirs = []
    with os.scandir(lp(path)) as it:
        for e in it:
            try:
                st = e.stat(follow_symlinks=False)
            except OSError:
                continue
            import stat as _s
            if _s.S_ISDIR(st.st_mode) and not is_link_stat(st):
                dirs.append(e.name)
    dirs.sort(key=str.casefold)
    parent = os.path.dirname(path)
    return {"sciezka": to_json(path), "nadrzedny": to_json(parent) if parent != path else None,
            "foldery": dirs[:2000]}


def make_handler(S: State):
    allowed_hosts = {f"127.0.0.1:{S.port}", f"localhost:{S.port}"}

    class H(BaseHTTPRequestHandler):
        server_version = "Porzadek"
        sys_version = ""

        def log_message(self, fmt, *args):
            pass

        # ------------------------------------------------------------ narzędzia
        def _send(self, code, body: bytes, ctype, extra=None):
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Security-Policy",
                             "default-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:")
            for k, v in (extra or {}).items():
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)

        def _json(self, obj, code=200, extra=None):
            self._send(code, json.dumps(obj, ensure_ascii=False).encode("utf-8"),
                       "application/json; charset=utf-8", extra)

        def _err(self, msg, code=400, **kw):
            self._json({"blad": msg, **kw}, code)

        def _host_ok(self):
            return self.headers.get("Host", "") in allowed_hosts

        def _token_ok(self, q=None):
            t = self.headers.get("X-Token") or (q or {}).get("t", [None])[0]
            return t is not None and secrets.compare_digest(t, S.token)

        # ------------------------------------------------------------ GET
        def do_GET(self):
            if not self._host_ok():
                return self._err("Niedozwolony host", 403)
            u = urlparse(self.path)
            q = parse_qs(u.query)
            if u.path == "/":
                if not self._token_ok(q):
                    return self._send(403, "Otwórz adres wypisany w oknie konsoli (z tokenem).".encode(),
                                      "text/plain; charset=utf-8")
                with open(os.path.join(WEB, "index.html"), encoding="utf-8") as f:
                    html = f.read().replace("__TOKEN__", S.token).replace("__VERSION__", config.VERSION)
                return self._send(200, html.encode("utf-8"), "text/html; charset=utf-8")
            if u.path.startswith("/static/"):
                name = u.path[len("/static/"):]
                if name not in STATIC:
                    return self._err("Nie ma takiego pliku", 404)
                with open(os.path.join(WEB, name), "rb") as f:
                    return self._send(200, f.read(), STATIC[name])
            if not self._token_ok(q):
                return self._err("Brak tokenu", 403)
            try:
                return self._get_api(u.path, q)
            except Exception as e:  # noqa: BLE001
                traceback.print_exc()
                return self._err(f"{type(e).__name__}: {e}", 500)

        def _get_api(self, path, q):
            if path == "/api/stan":
                return self._json({
                    "wersja": config.VERSION, "konfiguracja": config.load(), "komunikaty": S.notices,
                    "skany": scanner.list_scans(), "dane": to_json(config.data_dir()),
                    "skan_id": S.skan["skan_id"] if S.skan else None, "ma_plan": S.plan is not None,
                    "zadanie": S.job.view() if S.job else None,
                })
            if path == "/api/zadanie":
                return self._json(S.job.view() if S.job else None)
            if path == "/api/prompt":
                return self._json({"tekst": prompt_ai.build(config.load()["struktura"])})
            if path == "/api/historia":
                return self._json(journal.list_ops())
            if path == "/api/dziennik":
                return self._json(journal.load(q.get("id", [""])[0]))
            if path == "/api/skan/pobierz":
                s = scanner.load(q.get("id", [""])[0])
                if not s:
                    return self._err("Nie znaleziono skanu", 404)
                body = json.dumps(scanner.export_for_ai(s), ensure_ascii=False, indent=1).encode("utf-8")
                return self._send(200, body, "application/json; charset=utf-8",
                                  {"Content-Disposition": f'attachment; filename="skan_{s["skan_id"]}.json"'})
            if path == "/api/plan/pobierz":
                if not S.plan:
                    return self._err("Brak planu", 404)
                body = json.dumps(S.plan, ensure_ascii=False, indent=2).encode("utf-8")
                return self._send(200, body, "application/json; charset=utf-8",
                                  {"Content-Disposition": 'attachment; filename="plan_poprawiony.json"'})
            return self._err("Nieznany adres", 404)

        # ------------------------------------------------------------ POST
        def do_POST(self):
            if not self._host_ok():
                return self._err("Niedozwolony host", 403)
            origin = self.headers.get("Origin")
            if origin and origin.split("//", 1)[-1] not in allowed_hosts:
                return self._err("Niedozwolone źródło żądania", 403)
            if not self._token_ok():
                return self._err("Brak tokenu", 403)
            if "application/json" not in (self.headers.get("Content-Type") or ""):
                return self._err("Wymagany JSON", 415)
            n = int(self.headers.get("Content-Length") or 0)
            if n > MAX_BODY:
                return self._err("Za duże żądanie", 413)
            try:
                body = json.loads(self.rfile.read(n).decode("utf-8") or "{}")
            except ValueError:
                return self._err("Niepoprawny JSON w żądaniu")
            try:
                return self._post_api(urlparse(self.path).path, body)
            except (ValueError, RuntimeError, FileNotFoundError, NotADirectoryError, PermissionError) as e:
                return self._err(str(e))
            except Exception as e:  # noqa: BLE001
                traceback.print_exc()
                return self._err(f"{type(e).__name__}: {e}", 500)

        def _compile(self):
            S.kompilacja = planner.compile_plan(S.skan, S.plan, S.unlocked, config.load())
            return S.kompilacja

        def _post_api(self, path, b):
            if path == "/api/konfiguracja":
                return self._json(config.save(b))
            if path == "/api/katalogi":
                return self._json({**list_dirs(b.get("sciezka")), "skroty": quick_places()})
            if path == "/api/zadanie/anuluj":
                if S.job:
                    S.job.cancel.set()
                return self._json({"ok": True})
            if path == "/api/skanuj":
                roots = b.get("korzenie") or []
                cel = (b.get("cel_bazowy") or "").strip()
                if not roots:
                    raise ValueError("Wybierz co najmniej jeden folder do skanowania.")
                if not cel or not os.path.isabs(os.path.expanduser(cel)):
                    raise ValueError("Podaj bezwzględną ścieżkę katalogu bazowego (np. D:/PORZADEK).")
                cel = os.path.abspath(os.path.expanduser(cel))
                for r in roots:
                    p = os.path.abspath(os.path.expanduser(r.get("sciezka", "")))
                    if not os.path.isdir(p):
                        raise ValueError(f"Folder nie istnieje: {r.get('sciezka')}")
                    r["sciezka"] = p
                scanner.check_roots([r["sciezka"] for r in roots])
                cfg = config.load()
                cfg["cel_bazowy"] = to_json(cel)
                cfg["ostatnie_korzenie"] = [{"sciezka": to_json(r["sciezka"]), "rola": r.get("rola", "zwykly"),
                                             "prywatny": bool(r.get("prywatny"))} for r in roots]
                config.save(cfg)

                def run(job):
                    s = scanner.scan(roots, cel, cfg, job.progress, job.cancel)
                    scanner.save(s)
                    S.skan, S.plan, S.kompilacja, S.unlocked = s, None, None, set()
                    return {"skan_id": s["skan_id"], "statystyki": s["statystyki"],
                            "pominiete": len(s["pominiete"])}
                return self._json(S.start_job("skan", run).view())
            if path == "/api/plan/wczytaj":
                plan, err = parse_text(b.get("tekst", ""))
                if err:
                    return self._json({"ok": False, "bledy": [{"gdzie": "plik", "komunikat": err}]})
                if not isinstance(plan, dict):
                    return self._json({"ok": False, "bledy": [{"gdzie": "plik", "komunikat": "Plan musi być obiektem JSON"}]})
                s = scanner.load(str(plan.get("skan_id", "")))
                if not s:
                    return self._json({"ok": False, "bledy": [{"gdzie": "skan_id", "komunikat":
                        f"Nie znaleziono skanu „{plan.get('skan_id')}” w katalogu danych — "
                        f"plan musi pochodzić ze skanu wykonanego w tej aplikacji."}]})
                S.skan, S.plan, S.unlocked = s, plan, set()
                return self._json({**self._compile(), "plan": S.plan})
            if path == "/api/plan/kompiluj":
                if not S.skan:
                    raise ValueError("Najpierw wczytaj plan.")
                S.plan = b.get("plan") or S.plan
                S.unlocked = set(b.get("odblokowania") or [])
                return self._json({**self._compile(), "plan": S.plan})
            if path == "/api/plan/zapisz":
                if not S.plan:
                    raise ValueError("Brak planu.")
                p = os.path.join(config.sub("plany"), f"plan_poprawiony_{config.new_id()}.json")
                config.write_json_atomic(p, S.plan)
                return self._json({"plik": to_json(p)})
            if path == "/api/wykonaj":
                if not S.plan or not S.skan:
                    raise ValueError("Brak planu.")
                k = self._compile()
                if not k["ok"]:
                    raise ValueError("Plan ma błędy — popraw je przed wykonaniem.")
                if k["hash"] != b.get("hash"):
                    return self._json({"blad": "Stan plików lub planu zmienił się od ostatniego podglądu. "
                                               "Sprawdź odświeżony podgląd i zatwierdź ponownie.",
                                       "kompilacja": k}, 409)
                import hashlib
                ph = hashlib.sha256(json.dumps(S.plan, sort_keys=True, ensure_ascii=False).encode()).hexdigest()

                def run(job):
                    return executor.execute(k, ph, job.progress, job.cancel, (S.plan or {}).get("opis"))
                return self._json(S.start_job("wykonanie", run).view())
            if path == "/api/cofnij/podglad":
                oid = b.get("operacja_id", "")
                ids = undo.ops_since(oid) if b.get("tryb") == "do_stanu" else [oid]
                return self._json({"operacje": [undo.preview(i) for i in ids]})
            if path == "/api/cofnij":
                oid = b.get("operacja_id", "")
                if b.get("tryb") == "do_stanu":
                    return self._json(S.start_job("cofanie", lambda job: undo.restore_before(
                        oid, job.progress, job.cancel)).view())
                return self._json(S.start_job("cofanie", lambda job: undo.undo(
                    oid, job.progress, job.cancel)).view())
            if path == "/api/piaskownica":
                def run(job):
                    job.progress(tekst="Tworzenie atrap i skanowanie…")
                    r = sandbox.create()
                    S.skan, S.plan, S.unlocked = r["skan"], r["plan"], set()
                    return {"katalog": to_json(r["katalog"]), "skan_id": r["skan"]["skan_id"],
                            "plan_plik": to_json(r["plan_plik"])}
                return self._json(S.start_job("piaskownica", run).view())
            if path == "/api/sesja/kompilacja":
                if not S.plan:
                    return self._json(None)
                return self._json({**self._compile(), "plan": S.plan, "odblokowania": sorted(S.unlocked)})
            return self._err("Nieznany adres", 404)

    return H


def serve(port: int = 0):
    httpd = ThreadingHTTPServer(("127.0.0.1", port), None)
    real_port = httpd.server_address[1]
    S = State(real_port)
    httpd.RequestHandlerClass = make_handler(S)
    httpd.daemon_threads = True
    return httpd, S
