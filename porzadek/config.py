"""Konfiguracja aplikacji i katalogi danych (wyłącznie własne pliki aplikacji)."""
from __future__ import annotations

import json
import os
import secrets
import sys
import time

APP_NAME = "Porządek"
VERSION = "1.0.4"

PKG_DIR = os.path.dirname(os.path.abspath(__file__))
FROZEN = bool(getattr(sys, "frozen", False))  # wersja .exe / .app (PyInstaller)
APP_DIR = os.path.dirname(sys.executable) if FROZEN else os.path.dirname(PKG_DIR)


def _default_data_dir() -> str:
    if not FROZEN:
        return os.path.join(APP_DIR, "dane")
    if os.name == "nt":
        return os.path.join(os.environ.get("LOCALAPPDATA") or os.path.expanduser("~"), "Porzadek")
    if sys.platform == "darwin":
        return os.path.expanduser("~/Library/Application Support/Porzadek")
    return os.path.expanduser("~/.local/share/porzadek")

DEFAULT_STRUKTURA = [
    "00_INBOX", "10_STUDIA", "20_WARSZTATY", "30_APLIKACJE", "40_PROJEKTY", "50_TWORCZOSC",
    "60_ZABAWY", "70_BIBLIOTEKA", "80_FOTOGRAFIA", "90_WAZNE_DOKUMENTY",
    "98_STARE_DO_USUNIECIA", "99_ARCHIWUM", "_DO_PRZEJRZENIA",
]
# Struktura z wersji ≤1.0.3 — jeśli użytkownik jej nie zmieniał, przechodzi na nową automatycznie.
OLD_STRUKTURA = [
    "00_INBOX", "10_STUDIA", "20_WARSZTATY", "30_TWORCZOSC", "40_BIBLIOTEKA",
    "50_FOTOGRAFIA", "60_ADMIN_PRYWATNE", "99_ARCHIWUM", "_DO_PRZEJRZENIA",
]
# Folder KANDYDATÓW do usunięcia. Aplikacja niczego nie usuwa — tylko odkłada; decyzję
# o skasowaniu podejmuje człowiek ręcznie, po przejrzeniu.
DO_USUNIECIA = "98_STARE_DO_USUNIECIA"

OPISY_STRUKTURY = {
    "00_INBOX": "rzeczy jeszcze nieprzydzielone (domyślne miejsce dla luźnych plików)",
    "10_STUDIA": "studia: zajęcia, prace, notatki, administracja uczelni",
    "20_WARSZTATY": "warsztaty psychologiczne: scenariusze, materiały, ćwiczenia, nagrania z warsztatów",
    "30_APLIKACJE": "moje aplikacje i kod: repozytoria, projekty programistyczne, buildy (zawsze w całości)",
    "40_PROJEKTY": "projekty fizyczne i techniczne: druk 3D (STL/3MF/G-code), elektronika, majsterkowanie",
    "50_TWORCZOSC": "twórczość: muzyka, nagrania, teksty, grafika, wideo",
    "60_ZABAWY": "zabawy i rozrywka: m.in. paczki filmów dialogowych, gry, memy",
    "70_BIBLIOTEKA": "literatura: e-booki, artykuły, audiobooki, muzyka do słuchania",
    "80_FOTOGRAFIA": "fotografia: sesje (RAW/JPG) w całości, zdjęcia z telefonu",
    "90_WAZNE_DOKUMENTY": "ważne dokumenty: klucze, hasła, keystore, umowy, faktury, dokumenty tożsamości, zdrowie",
    DO_USUNIECIA: "PROPOZYCJE do usunięcia: stare, nieużywane rzeczy (stare instalatory, duplikaty, "
                  "nieudane pobrania). Aplikacja nic nie usuwa — tu tylko odkłada do ręcznej decyzji",
    "99_ARCHIWUM": "archiwum: stare, ale warte zachowania",
    "_DO_PRZEJRZENIA": "niejasne przypadki do ręcznego przejrzenia",
}


def struktura_dla(skan: dict | None = None) -> list[str]:
    """Dozwolone foldery główne: aktualna konfiguracja + to, co było w skanie."""
    out = list(load()["struktura"])
    for x in (skan or {}).get("struktura") or []:
        if x not in out:
            out.append(x)
    return out

DEFAULT_CONFIG = {
    "cel_bazowy": "",
    "struktura": DEFAULT_STRUKTURA,
    "prywatne": [],               # ścieżki folderów, dla których skan ukrywa nazwy plików
    "ostatnie_korzenie": [],      # [{sciezka, rola, prywatny}]
    "pozwol_pobieranie_z_chmury": False,
    "limity": {"max_glebokosc": 6, "max_folderow": 3000, "max_luznych": 2000},
}


def data_dir() -> str:
    d = os.environ.get("PORZADEK_DANE") or _default_data_dir()
    for sub in ("", "skany", "plany", "historia", "piaskownica"):
        os.makedirs(os.path.join(d, sub), exist_ok=True)
    return d


def sub(name: str) -> str:
    return os.path.join(data_dir(), name)


def write_json_atomic(path: str, obj) -> None:
    """Zapis WŁASNEGO pliku aplikacji: tymczasowy + fsync + os.replace."""
    tmp = f"{path}.tmp{os.getpid()}"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def read_json(path: str):
    with open(path, "r", encoding="utf-8-sig") as f:
        return json.load(f)


def load() -> dict:
    p = sub("konfiguracja.json")
    cfg = json.loads(json.dumps(DEFAULT_CONFIG))
    if os.path.exists(p):
        try:
            user = read_json(p)
            if isinstance(user, dict):
                for k, v in user.items():
                    if k in cfg:
                        cfg[k] = v
        except (OSError, ValueError):
            pass
    if cfg.get("struktura") == OLD_STRUKTURA:
        cfg["struktura"] = list(DEFAULT_STRUKTURA)
    lim = dict(DEFAULT_CONFIG["limity"])
    lim.update(cfg.get("limity") or {})
    cfg["limity"] = lim
    return cfg


def save(cfg: dict) -> dict:
    clean = load()
    for k in DEFAULT_CONFIG:
        if k in cfg:
            clean[k] = cfg[k]
    if not isinstance(clean["struktura"], list) or not all(isinstance(x, str) and x.strip()
                                                            for x in clean["struktura"]):
        raise ValueError("Struktura musi być listą nazw folderów.")
    if "_DO_PRZEJRZENIA" not in clean["struktura"]:
        clean["struktura"].append("_DO_PRZEJRZENIA")
    write_json_atomic(sub("konfiguracja.json"), clean)
    return clean


def new_id() -> str:
    return time.strftime("%Y-%m-%d_%H-%M-%S") + "_" + secrets.token_hex(2)


def now_iso() -> str:
    return time.strftime("%Y-%m-%dT%H:%M:%S%z")
