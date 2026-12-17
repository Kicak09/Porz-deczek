"""Konfiguracja aplikacji i katalogi danych (wyłącznie własne pliki aplikacji)."""
from __future__ import annotations

import json
import os
import secrets
import sys
import time

APP_NAME = "Porządek"
VERSION = "1.0.2"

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
    "00_INBOX", "10_STUDIA", "20_WARSZTATY", "30_TWORCZOSC", "40_BIBLIOTEKA",
    "50_FOTOGRAFIA", "60_ADMIN_PRYWATNE", "99_ARCHIWUM", "_DO_PRZEJRZENIA",
]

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
