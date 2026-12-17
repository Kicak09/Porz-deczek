"""Moduł 3 — Bezpieczny wykonawca. Nigdy nie usuwa i nigdy nie nadpisuje plików użytkownika."""
from __future__ import annotations

import os
import time

from . import config
from .fsutil import (CrossDevice, copy_any, describe_error, ensure_dir, fingerprint, free_bytes,
                     free_path, from_json, isdir_nolink, lexists, lp, rename_noreplace, same_fingerprint,
                     to_json, walk_stats, with_retry)
from .journal import Journal

QUAR_ORIG = ("_DO_PRZEJRZENIA", "_ORYGINALY_PO_KOPII")
QUAR_FAILED = ("_DO_PRZEJRZENIA", "_NIEUDANE_KOPIE")
QUAR_EMPTY = ("_DO_PRZEJRZENIA", "_PUSTE_FOLDERY")


class Cancelled(Exception):
    pass


class Executor:
    def __init__(self, kompilacja: dict, plan_hash: str, progress=None, cancel=None, opis=None):
        self.k = kompilacja
        self.rows = [r for r in kompilacja["wiersze"] if r["status"] == "OK" and r.get("n")]
        self.rows.sort(key=lambda r: r["n"])
        self.base = from_json(kompilacja["cel_bazowy"])
        self.progress = progress or (lambda **kw: None)
        self.cancel = cancel
        self.op_id = time.strftime("%Y-%m-%d_%H-%M-%S")
        while os.path.exists(os.path.join(config.sub("historia"), f"undo_{self.op_id}.json")):
            time.sleep(1)
            self.op_id = time.strftime("%Y-%m-%d_%H-%M-%S")
        self.j = Journal(self.op_id, {
            "skan_id": kompilacja.get("skan_id"), "plan_sha256": plan_hash,
            "lista_operacji_sha256": kompilacja.get("hash"), "start": config.now_iso(),
            "system": os.name, "cel_bazowy": kompilacja["cel_bazowy"], "opis": opis,
        })
        self.step = 0
        self.stats = {"OK": 0, "BLAD": 0, "POMINIETO": 0, "NIEAKTUALNE": 0, "kolizje": 0}

    # ------------------------------------------------------------------------------
    def _k(self):
        self.step += 1
        return self.step

    def _mkdirs(self, d: str):
        for c in ensure_dir(d):
            self.j.done({"k": self._k(), "typ": "MKDIR", "do": to_json(c), "status": "OK",
                         "czas": time.strftime("%H:%M:%S")})

    def run(self) -> dict:
        status = "ZAKONCZONA"
        try:
            total = len(self.rows)
            for i, r in enumerate(self.rows, 1):
                if self.cancel is not None and self.cancel.is_set():
                    status = "PRZERWANA"
                    break
                self.progress(i=i, n=total, tekst=r["z"])
                self._one(r)
            if status == "ZAKONCZONA":
                self._empty_dirs()
        except Exception:
            status = "PRZERWANA"
            raise
        finally:
            self.j.finish(status, config.now_iso())
        return {"operacja_id": self.op_id, "status": status, "statystyki": self.stats}

    # ------------------------------------------------------------------------------
    def _one(self, r: dict):
        src = from_json(r["z"])
        planned = from_json(r["do"])
        is_dir = r["typ"] != "plik"
        krok = {"k": None, "n": r["n"], "rid": r["rid"], "typ": "PRZENIESIENIE",
                "rodzaj": "folder" if is_dir else "plik", "z": r["z"], "do": None,
                "do_planowane": r["do"], "metoda": "RENAME", "kolizja": False,
                "korzen": r.get("korzen"), "status": None, "blad": None}

        def finish(status, blad=None):
            krok["status"] = status
            krok["blad"] = blad
            krok["czas"] = time.strftime("%H:%M:%S")
            if krok["k"] is None:
                krok["k"] = self._k()
            self.j.done(krok)
            self.stats[status] = self.stats.get(status, 0) + 1

        # 1) ponowna weryfikacja źródła (plan mógł się zestarzeć)
        if not lexists(src):
            return finish("NIEAKTUALNE", "źródło już nie istnieje")
        try:
            fp = fingerprint(src)
        except OSError as e:
            return finish("BLAD", describe_error(e))
        if not same_fingerprint(fp, r.get("odcisk")) and not r.get("odblokowany"):
            return finish("NIEAKTUALNE", "źródło zmieniło się od podglądu — odśwież podgląd")

        # 2) katalogi docelowe
        try:
            self._mkdirs(os.path.dirname(planned))
        except OSError as e:
            return finish("BLAD", describe_error(e))

        # 3) przeniesienie bez nadpisywania
        dst = planned if not lexists(planned) else free_path(planned, is_dir)
        krok["k"] = self._k()
        krok["do"] = to_json(dst)
        self.j.intent(dict(krok))
        try:
            for _ in range(20):
                try:
                    with_retry(lambda: rename_noreplace(src, dst))
                    break
                except FileExistsError:
                    dst = free_path(planned, is_dir)  # ktoś zajął nazwę w międzyczasie
                    krok["do"] = to_json(dst)
            else:
                raise RuntimeError("nie udało się znaleźć wolnej nazwy")
        except CrossDevice:
            return self._cross_device(r, src, planned, is_dir, krok, finish)
        except OSError as e:
            return finish("BLAD", describe_error(e))
        krok["kolizja"] = to_json(dst) != r["do"] or r.get("kolizja", False)
        if krok["kolizja"]:
            self.stats["kolizje"] += 1
        try:
            krok["odcisk"] = fingerprint(dst)
        except OSError:
            krok["odcisk"] = None
        finish("OK")

    def _cross_device(self, r, src, planned, is_dir, krok, finish):
        """Inny wolumen: kopia → weryfikacja → nazwa docelowa → oryginał do kwarantanny źródła."""
        krok["metoda"] = "KOPIA_MIEDZYDYSKOWA"
        need = (r.get("odcisk") or {}).get("bajty") or (r.get("odcisk") or {}).get("rozmiar") or 0
        free = free_bytes(planned)
        if free >= 0 and need * 1.05 + 50 * 1048576 > free:
            return finish("BLAD", f"za mało miejsca na dysku docelowym (potrzeba {need // 1048576} MB)")
        d = os.path.dirname(planned)
        tmp = os.path.join(d, f".~porzadek_tmp_{self.op_id}_{krok['k']}")
        try:
            copy_any(src, tmp)
            ok = self._verify_copy(src, tmp, is_dir)
            if not ok:
                raise OSError("weryfikacja kopii nie powiodła się (różny rozmiar lub liczba plików)")
            dst = planned if not lexists(planned) else free_path(planned, is_dir)
            for _ in range(20):
                try:
                    rename_noreplace(tmp, dst)
                    break
                except FileExistsError:
                    dst = free_path(planned, is_dir)
            krok["do"] = to_json(dst)
        except Exception as e:  # noqa: BLE001 — każdy błąd kopii: nic nie usuwamy
            leftover = None
            if lexists(tmp):
                leftover = self._park(tmp, self.base, QUAR_FAILED, os.path.basename(planned))
            msg = describe_error(e) + (f" — częściowa kopia odłożona do {leftover}" if leftover else "")
            return finish("BLAD", msg)
        krok["kolizja"] = krok["do"] != r["do"]
        try:
            krok["odcisk"] = fingerprint(dst)
        except OSError:
            krok["odcisk"] = None
        # oryginał: przenosimy (rename, ten sam wolumen) do kwarantanny przy korzeniu źródła
        root = from_json(r["korzen"]) if r.get("korzen") else os.path.dirname(src)
        rel = os.path.relpath(src, root)
        q = os.path.join(root, *QUAR_ORIG, self.op_id, rel)
        try:
            self._mkdirs(os.path.dirname(q))
            q = free_path(q, is_dir) if lexists(q) else q
            with_retry(lambda: rename_noreplace(src, q))
            krok["oryginal_odlozony"] = to_json(q)
        except (OSError, CrossDevice) as e:
            krok["oryginal_pozostawiony"] = True
            krok["uwaga"] = "kopia gotowa, ale oryginału nie udało się odłożyć: " + describe_error(e)
        finish("OK")

    @staticmethod
    def _verify_copy(src, tmp, is_dir) -> bool:
        if is_dir:
            a, b = walk_stats(src), walk_stats(tmp)
            return a["pliki"] == b["pliki"] and a["bajty"] == b["bajty"]
        return fingerprint(tmp)["rozmiar"] == fingerprint(src)["rozmiar"]

    def _park(self, path, root, sub, name):
        q = os.path.join(root, *sub, self.op_id, name)
        try:
            self._mkdirs(os.path.dirname(q))
            q = free_path(q, isdir_nolink(path))
            rename_noreplace(path, q)
            return to_json(q)
        except (OSError, CrossDevice):
            return None

    def _empty_dirs(self):
        """Puste foldery po ROZPAKUJ → _DO_PRZEJRZENIA/_PUSTE_FOLDERY (nic nie jest usuwane)."""
        for r in self.k["wiersze"]:
            if r.get("typ") != "folder" or r.get("status") != "ROZPAKUJ":
                continue
            p = from_json(r["z"])
            try:
                if not isdir_nolink(p):
                    continue
                with os.scandir(lp(p)) as it:
                    if any(True for _ in it):
                        continue
            except OSError:
                continue
            for root in (self.base, from_json(r["korzen"])):
                q = os.path.join(root, *QUAR_EMPTY, self.op_id, os.path.basename(p))
                k = self._k()
                krok = {"k": k, "n": None, "rid": r["rid"], "typ": "PUSTY_FOLDER", "rodzaj": "folder",
                        "z": r["z"], "metoda": "RENAME", "status": None}
                try:
                    self._mkdirs(os.path.dirname(q))
                    q = free_path(q, True) if lexists(q) else q
                    krok["do"] = to_json(q)
                    self.j.intent(dict(krok))
                    rename_noreplace(p, q)
                    krok["status"] = "OK"
                    self.j.done(krok)
                    break
                except (CrossDevice, OSError):
                    krok["status"] = "POMINIETO"
                    self.j.done(krok)
                    continue


def execute(kompilacja, plan_hash, progress=None, cancel=None, opis=None) -> dict:
    return Executor(kompilacja, plan_hash, progress, cancel, opis).run()
