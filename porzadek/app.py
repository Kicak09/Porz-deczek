"""Punkt startowy: lokalny serwer na 127.0.0.1 + automatyczne otwarcie przeglądarki."""
from __future__ import annotations

import argparse
import os
import sys
import threading
import webbrowser


def main(argv=None):
    if sys.version_info < (3, 10):
        print("Porządek wymaga Pythona 3.10 lub nowszego.")
        sys.exit(1)
    for s in (sys.stdout, sys.stderr):
        try:
            s.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
    ap = argparse.ArgumentParser(prog="porzadek", description="Bezpieczne porządkowanie plików")
    ap.add_argument("--port", type=int, default=0, help="port (domyślnie losowy wolny)")
    ap.add_argument("--bez-przegladarki", action="store_true", help="nie otwieraj przeglądarki")
    ap.add_argument("--dane", help="katalog danych aplikacji (skany, plany, historia)")
    a = ap.parse_args(argv)
    if a.dane:
        os.environ["PORZADEK_DANE"] = os.path.abspath(a.dane)
    from . import config, server
    httpd, state = server.serve(a.port)
    url = f"http://127.0.0.1:{state.port}/?t={state.token}"
    print(f"Porządek {config.VERSION}")
    print(f"Dane aplikacji: {config.data_dir()}")
    print(f"Interfejs: {url}")
    print("Zamknij to okno (lub Ctrl+C), aby zakończyć.")
    for m in state.notices:
        print("UWAGA:", m)
    if not a.bez_przegladarki:
        threading.Timer(0.6, lambda: webbrowser.open(url)).start()
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nZamykanie…")
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
