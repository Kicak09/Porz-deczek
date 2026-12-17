"""Dziennik operacji (undo) z zapisem z wyprzedzeniem — odporny na przerwanie pracy.

W trakcie wykonywania: historia/undo_<id>.json.part (JSON Lines, fsync po każdym wpisie).
Po zakończeniu: historia/undo_<id>.json (atomowo), plik .part zostaje usunięty.
To jedyny moduł, który usuwa pliki — i wyłącznie WŁASNE pliki dziennika aplikacji.
"""
from __future__ import annotations

import json
import os

from . import config
from .fsutil import fingerprint, from_json, lexists


def hist_dir() -> str:
    return config.sub("historia")


def path_for(op_id: str, part=False) -> str:
    safe = "".join(ch for ch in op_id if ch.isalnum() or ch in "-_")
    return os.path.join(hist_dir(), f"undo_{safe}.json" + (".part" if part else ""))


class JsonlWriter:
    def __init__(self, path):
        self.path = path
        self.f = open(path, "a", encoding="utf-8", newline="\n")

    def write(self, obj):
        self.f.write(json.dumps(obj, ensure_ascii=False) + "\n")
        self.f.flush()
        os.fsync(self.f.fileno())

    def close(self):
        if not self.f.closed:
            self.f.close()


class Journal:
    def __init__(self, op_id: str, meta: dict):
        self.op_id = op_id
        self.doc = dict(meta)
        self.doc.update(format="porzadek.undo", wersja=1, operacja_id=op_id, status="W_TOKU",
                        kroki=[], cofniecia=[])
        self.part = path_for(op_id, part=True)
        self.w = JsonlWriter(self.part)
        self.w.write({"t": "naglowek", "doc": {k: v for k, v in self.doc.items() if k != "kroki"}})

    def intent(self, krok: dict):
        self.w.write({"t": "intencja", "krok": krok})

    def done(self, krok: dict):
        self.doc["kroki"].append(krok)
        self.w.write({"t": "wynik", "krok": krok})

    def finish(self, status: str, koniec: str):
        self.doc["status"] = status
        self.doc["koniec"] = koniec
        self.w.write({"t": "koniec", "status": status, "koniec": koniec})
        self.w.close()
        config.write_json_atomic(path_for(self.op_id), self.doc)
        os.remove(self.part)  # własny plik roboczy dziennika (już zapisany w .json)


def load(op_id: str) -> dict:
    return config.read_json(path_for(op_id))


def save(doc: dict):
    config.write_json_atomic(path_for(doc["operacja_id"]), doc)


def recover_all() -> list[str]:
    """Po awarii: odtwarza dzienniki z plików .part. Zwraca komunikaty dla UI."""
    msgs = []
    d = hist_dir()
    for n in sorted(os.listdir(d)):
        p = os.path.join(d, n)
        if n.endswith(".json.part"):
            msgs.append(_recover_exec(p))
        elif n.endswith(".cofanie.part"):
            msgs.append(_recover_undo(p))
    return [m for m in msgs if m]


def _read_lines(p):
    out = []
    with open(p, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                out.append(json.loads(line))
            except ValueError:
                break  # urwany ostatni wiersz po awarii
    return out


def _recover_exec(p) -> str:
    lines = _read_lines(p)
    if not lines or lines[0].get("t") != "naglowek":
        return f"Pominięto uszkodzony dziennik {os.path.basename(p)}"
    doc = dict(lines[0]["doc"])
    doc["kroki"] = []
    results = {}
    intents = {}
    for ln in lines[1:]:
        if ln.get("t") == "wynik":
            results[ln["krok"]["k"]] = ln["krok"]
        elif ln.get("t") == "intencja":
            intents[ln["krok"]["k"]] = ln["krok"]
    uncertain = 0
    for k in sorted(set(results) | set(intents)):
        if k in results:
            doc["kroki"].append(results[k])
            continue
        krok = dict(intents[k])
        # przerwane w trakcie: sprawdź, gdzie faktycznie jest plik
        src, dst = krok.get("z"), krok.get("do")
        if krok["typ"] == "MKDIR":
            krok["status"] = "OK" if dst and lexists(from_json(dst)) else "POMINIETO"
        elif krok.get("metoda") == "RENAME" and dst and lexists(from_json(dst)) and not lexists(from_json(src)):
            krok["status"] = "OK"
            krok["uwaga"] = "odtworzono po przerwaniu"
            try:
                krok["odcisk"] = fingerprint(from_json(dst))
            except OSError:
                pass
        elif src and lexists(from_json(src)):
            krok["status"] = "POMINIETO"
            krok["uwaga"] = "przerwane przed przeniesieniem — plik został na miejscu"
        else:
            krok["status"] = "NIEPEWNE"
            krok["uwaga"] = "przerwane w trakcie — sprawdź ręcznie ścieżki z i do"
            uncertain += 1
        doc["kroki"].append(krok)
    doc["status"] = "PRZERWANA"
    doc.setdefault("cofniecia", [])
    config.write_json_atomic(path_for(doc["operacja_id"]), doc)
    os.remove(p)
    extra = f" ({uncertain} kroków niepewnych)" if uncertain else ""
    return f"Odtworzono przerwaną operację {doc['operacja_id']}{extra}. Możesz ją cofnąć w Historii."


def undo_part_path(op_id: str) -> str:
    return path_for(op_id)[:-5] + ".cofanie.part"


def _recover_undo(p) -> str:
    op_id = os.path.basename(p)[len("undo_"):-len(".cofanie.part")]
    try:
        doc = load(op_id)
    except (OSError, ValueError):
        return f"Nie znaleziono dziennika dla przerwanego cofania {op_id}"
    lines = _read_lines(p)
    apply_undo_results(doc, [ln["wynik"] for ln in lines if ln.get("t") == "wynik"],
                       lines[0].get("czas") if lines else None)
    save(doc)
    os.remove(p)
    return f"Odtworzono przerwane cofanie operacji {op_id}. Możesz je dokończyć w Historii."


def apply_undo_results(doc: dict, results: list[dict], czas):
    by_k = {r["k"]: r for r in results}
    for krok in doc["kroki"]:
        r = by_k.get(krok["k"])
        if r and r["status"] in ("COFNIETO", "USUNIETO_PUSTY_FOLDER_APLIKACJI"):
            krok["status"] = "COFNIETO"
            if r.get("przywrocono_do"):
                krok["przywrocono_do"] = r["przywrocono_do"]
    doc.setdefault("cofniecia", []).append({"czas": czas, "wyniki": results})
    left = [k for k in doc["kroki"] if k["status"] in ("OK", "NIEPEWNE")]
    doc["status"] = "COFNIETA" if not left else "CZESCIOWO_COFNIETA"


def list_ops() -> list[dict]:
    out = []
    for n in os.listdir(hist_dir()):
        if n.startswith("undo_") and n.endswith(".json"):
            try:
                d = config.read_json(os.path.join(hist_dir(), n))
            except (OSError, ValueError):
                continue
            ks = d.get("kroki", [])
            out.append({
                "operacja_id": d.get("operacja_id"), "status": d.get("status"),
                "start": d.get("start"), "koniec": d.get("koniec"), "skan_id": d.get("skan_id"),
                "opis": d.get("opis"),
                "przeniesien": sum(1 for k in ks if k["typ"] != "MKDIR" and k["status"] in ("OK", "COFNIETO")),
                "aktywnych": sum(1 for k in ks if k["status"] in ("OK", "NIEPEWNE")),
                "bledow": sum(1 for k in ks if k["status"] == "BLAD"),
                "cofniec": len(d.get("cofniecia", [])),
            })
    out.sort(key=lambda x: (x["start"] or "", x["operacja_id"] or ""), reverse=True)
    return out


def discard_undo_part(op_id: str):
    p = undo_part_path(op_id)
    if os.path.exists(p):
        os.remove(p)  # własny plik roboczy (wyniki już zapisane w undo_<id>.json)
