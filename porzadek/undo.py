"""Cofanie operacji (odwrotna kolejność, weryfikacja przeszkód, bez nadpisywania)."""
from __future__ import annotations

import os
import time

from . import config, journal
from .fsutil import (CrossDevice, describe_error, ensure_dir, fingerprint, free_path, from_json,
                     isdir_nolink, lexists, lp, rename_noreplace, same_fingerprint, to_json,
                     with_retry)

QUAR_UNDO = ("_DO_PRZEJRZENIA", "_KOPIE_PO_COFNIECIU")
ACTIVE = ("OK", "NIEPEWNE")


def _is_empty_dir(p) -> bool:
    try:
        with os.scandir(lp(p)) as it:
            return not any(True for _ in it)
    except OSError:
        return False


def _plan_step(k: dict) -> dict:
    """Co zrobi cofnięcie tego kroku (bez wykonywania)."""
    a = {"k": k["k"], "typ": k["typ"], "z": k.get("do"), "do": k.get("z"), "akcja": None, "uwaga": None}
    if k["typ"] == "MKDIR":
        p = from_json(k["do"])
        a["z"], a["do"] = k["do"], None
        # Po odwróceniu przeniesień folder zwykle się opróżni — decyzja zapada w trakcie cofania.
        a["akcja"] = ("nic (folder już nie istnieje)" if not lexists(p)
                      else "usuń, jeśli po cofnięciu będzie pusty (inaczej zostaje)")
        return a
    is_dir = k.get("rodzaj") == "folder"
    target = from_json(k["z"])
    if k.get("metoda") == "KOPIA_MIEDZYDYSKOWA":
        cur = k.get("oryginal_odlozony")
        if k.get("oryginal_pozostawiony"):
            a["akcja"] = "odłóż kopię do _DO_PRZEJRZENIA (oryginał był na miejscu)"
            return a
        if not cur or not lexists(from_json(cur)):
            a["akcja"] = "pomiń"
            a["uwaga"] = f"oryginał zniknął z kwarantanny — kopia zostaje w {k.get('do')}"
            return a
        a["z"] = cur
    else:
        cur = k.get("do")
        if not cur or not lexists(from_json(cur)):
            a["akcja"] = "pomiń"
            a["uwaga"] = "nie ma go już w miejscu docelowym (przeniesiony lub zmieniony ręcznie?)"
            return a
        try:
            if k.get("odcisk") and not same_fingerprint(fingerprint(from_json(cur)), k["odcisk"]):
                a["uwaga"] = "zmieniony od czasu operacji — przywracam mimo to (nic nie ginie)"
        except OSError:
            pass
    if lexists(target):
        alt = free_path(target, is_dir, label="przywrócony")
        a["akcja"] = "przywróć pod zmienioną nazwą"
        a["do"] = to_json(alt)
        a["uwaga"] = ((a["uwaga"] + "; ") if a["uwaga"] else "") + \
            "oryginalne miejsce jest zajęte — nic nie zostanie nadpisane"
    else:
        a["akcja"] = "przywróć"
    return a


def preview(op_id: str) -> dict:
    doc = journal.load(op_id)
    steps = [k for k in sorted(doc["kroki"], key=lambda x: -x["k"]) if k["status"] in ACTIVE]
    acts = [_plan_step(k) for k in steps]
    return {"operacja_id": op_id, "status": doc.get("status"), "kroki": acts,
            "problemy": sum(1 for a in acts if a["akcja"] == "pomiń")}


def ops_since(op_id: str) -> list[str]:
    """Operacje od wskazanej (włącznie) do najnowszej — do „przywróć stan sprzed”."""
    ops = journal.list_ops()  # od najnowszej
    target = next((o for o in ops if o["operacja_id"] == op_id), None)
    if not target:
        raise ValueError("nie znaleziono operacji")
    out = []
    for o in ops:
        if (o["start"] or "") >= (target["start"] or "") and o["aktywnych"] > 0:
            out.append(o["operacja_id"])
    if op_id not in out and target["aktywnych"] > 0:
        out.append(op_id)
    return out


def undo(op_id: str, progress=None, cancel=None) -> dict:
    progress = progress or (lambda **kw: None)
    doc = journal.load(op_id)
    base = from_json(doc["cel_bazowy"]) if doc.get("cel_bazowy") else None
    steps = [k for k in sorted(doc["kroki"], key=lambda x: -x["k"]) if k["status"] in ACTIVE]
    czas = config.now_iso()
    w = journal.JsonlWriter(journal.undo_part_path(op_id))
    w.write({"t": "start", "czas": czas})
    results = []
    try:
        for i, k in enumerate(steps, 1):
            if cancel is not None and cancel.is_set():
                break
            progress(i=i, n=len(steps), tekst=k.get("do") or "")
            res = _undo_step(k, base, op_id)
            results.append(res)
            w.write({"t": "wynik", "wynik": res})
    finally:
        w.close()
        journal.apply_undo_results(doc, results, czas)
        journal.save(doc)
        journal.discard_undo_part(op_id)
    st = {}
    for r in results:
        st[r["status"]] = st.get(r["status"], 0) + 1
    return {"operacja_id": op_id, "status": doc["status"], "statystyki": st, "wyniki": results}


def _undo_step(k: dict, base, op_id) -> dict:
    res = {"k": k["k"], "status": None, "uwaga": None, "czas": time.strftime("%H:%M:%S")}
    try:
        if k["typ"] == "MKDIR":
            p = from_json(k["do"])
            if not lexists(p):
                res["status"] = "COFNIETO"
            elif isdir_nolink(p) and _is_empty_dir(p):
                os.rmdir(lp(p))  # wyłącznie PUSTY folder, który aplikacja sama utworzyła
                res["status"] = "USUNIETO_PUSTY_FOLDER_APLIKACJI"
            else:
                res["status"] = "POMINIETO"
                res["uwaga"] = "folder nie jest pusty — zostaje"
            return res

        is_dir = k.get("rodzaj") == "folder"
        target = from_json(k["z"])
        copy_mode = k.get("metoda") == "KOPIA_MIEDZYDYSKOWA"
        if copy_mode and k.get("oryginal_pozostawiony"):
            cur = None
        elif copy_mode:
            cur = from_json(k["oryginal_odlozony"]) if k.get("oryginal_odlozony") else None
            if not cur or not lexists(cur):
                res["status"] = "POMINIETO"
                res["uwaga"] = f"oryginał zniknął z kwarantanny — kopia zostaje w {k.get('do')}"
                return res
        else:
            cur = from_json(k["do"]) if k.get("do") else None
            if not cur or not lexists(cur):
                res["status"] = "POMINIETO"
                res["uwaga"] = "nie ma go już w miejscu docelowym"
                return res

        if cur is not None:
            ensure_dir(os.path.dirname(target))
            dst = target if not lexists(target) else free_path(target, is_dir, label="przywrócony")
            for _ in range(20):
                try:
                    with_retry(lambda: rename_noreplace(cur, dst))
                    break
                except FileExistsError:
                    dst = free_path(target, is_dir, label="przywrócony")
            if dst != target:
                res["przywrocono_do"] = to_json(dst)
                res["uwaga"] = "oryginalne miejsce było zajęte — przywrócono pod zmienioną nazwą"
        if copy_mode and k.get("do") and lexists(from_json(k["do"])) and base:
            copy_path = from_json(k["do"])
            q = os.path.join(base, *QUAR_UNDO, op_id, os.path.basename(copy_path))
            ensure_dir(os.path.dirname(q))
            q = free_path(q, is_dir) if lexists(q) else q
            rename_noreplace(copy_path, q)
            res["kopia_odlozona"] = to_json(q)
        res["status"] = "COFNIETO"
    except CrossDevice:
        res["status"] = "POMINIETO"
        res["uwaga"] = "plik jest teraz na innym dysku niż oryginalne miejsce"
    except OSError as e:
        res["status"] = "BLAD"
        res["uwaga"] = describe_error(e)
    return res


def restore_before(op_id: str, progress=None, cancel=None) -> dict:
    """Przywraca stan sprzed wskazanej operacji: cofa ją i wszystkie późniejsze (od najnowszej)."""
    done = []
    for oid in ops_since(op_id):
        if cancel is not None and cancel.is_set():
            break
        done.append(undo(oid, progress, cancel))
    return {"cofniete_operacje": done}
