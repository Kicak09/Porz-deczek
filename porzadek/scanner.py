"""Moduł 1 — Skaner. Wyłącznie odczyt metadanych (os.scandir + DirEntry.stat).

Nigdy nie otwiera plików, nie liczy hashy, nie podąża za dowiązaniami. Dzięki temu
skanowanie OneDrive / iCloud / Google Drive nie wymusza pobierania plików „tylko online”.
"""
from __future__ import annotations

import os
import platform
import stat
import time
from collections import Counter

from . import config, heuristics as H
from .fsutil import (SKIP_DIR_NAMES, system_reason, LOCK_NAMES, cloud_root_of, cloud_roots, day, is_atomic_dir,
                     is_junk, is_link_stat, is_online_only, is_within, lp, to_json, walk_stats)


class Cancelled(Exception):
    pass


class Scanner:
    def __init__(self, roots, cel_bazowy, cfg, progress=None, cancel=None):
        self.roots = roots
        self.cel_bazowy = cel_bazowy
        self.cfg = cfg
        lim = cfg["limity"]
        self.max_depth = int(lim.get("max_glebokosc", 6))
        self.max_cards = int(lim.get("max_folderow", 3000))
        self.max_loose = int(lim.get("max_luznych", 2000))
        self.progress = progress or (lambda **k: None)
        self.cancel = cancel
        self.cards: list[dict] = []
        self.loose: list[dict] = []
        self.loose_agg: dict = {}
        self.skipped: list[dict] = []
        self.dirs_done = 0
        self.files_seen = 0
        self.private = [p for p in cfg.get("prywatne", []) if p]
        self._excluded_all = [p for p in (cel_bazowy, config.APP_DIR, config.data_dir()) if p]
        self.excluded = list(self._excluded_all)
        self._croots = cloud_roots()

    # ----------------------------------------------------------------------------------
    def run(self) -> dict:
        t0 = time.time()
        check_roots([r["sciezka"] for r in self.roots])
        korzenie = []
        for i, r in enumerate(self.roots, 1):
            kid = f"K{i}"
            path = os.path.abspath(r["sciezka"])
            priv = bool(r.get("prywatny")) or any(is_within(path, p) for p in self.private)
            korzenie.append({"id": kid, "sciezka": to_json(path), "rola": r.get("rola", "zwykly"),
                             "chmura": self._cloud_name(path), "prywatny": priv})
            if not os.path.isdir(lp(path)):
                self.skipped.append({"sciezka": to_json(path), "powod": "NIE_ISTNIEJE"})
                continue
            # wykluczenia obejmujące sam korzeń (np. piaskownica w katalogu danych) nie mają sensu
            self.excluded = [x for x in self._excluded_all if not is_within(path, x)]
            self._dir(path, "", 0, kid, r.get("rola") == "balagan", priv, emit=True)
        # limit wizytówek: najpierw płytsze poziomy WSZYSTKICH korzeni (zbiór domknięty w górę)
        trimmed = 0
        if len(self.cards) > self.max_cards:
            order = sorted(range(len(self.cards)), key=lambda i: (self.cards[i]["gl"], i))
            keep = set(order[:self.max_cards])
            trimmed = len(self.cards) - self.max_cards
            self.cards = [c for i, c in enumerate(self.cards) if i in keep]
        # identyfikatory nadawane na końcu: stabilnie, bez dziur
        for i, c in enumerate(self.cards, 1):
            c["id"] = f"F{i:04d}"
        for i, f in enumerate(self.loose, 1):
            f["id"] = f"P{i:04d}"
        return {
            "format": "porzadek.skan", "wersja": 1,
            "skan_id": config.new_id(),
            "utworzono": config.now_iso(),
            "system": {"Windows": "windows", "Darwin": "macos"}.get(platform.system(), "linux"),
            "cel_bazowy": to_json(self.cel_bazowy),
            "struktura": list(self.cfg["struktura"]),
            "korzenie": korzenie,
            "foldery": self.cards,
            "luzne_pliki": self.loose,
            "luzne_agregaty": [
                {"k": k, "roz": e, "liczba": v["n"], "od": day(v["min"]), "do": day(v["max"])}
                for (k, e), v in sorted(self.loose_agg.items())
            ],
            "pominiete": self.skipped[:500],
            "statystyki": {"folderow": self.dirs_done, "plikow": self.files_seen,
                           "kart_folderow": len(self.cards), "luznych": len(self.loose),
                           "pominiete_wizytowki_glebokie": trimmed,
                           "pominiete_systemowe": sum(1 for x in self.skipped if x["powod"] == "SYSTEMOWY"),
                           "czas_s": round(time.time() - t0, 2)},
        }

    def _cloud_name(self, path):
        r = cloud_root_of(path, self._croots)
        if not r:
            return None
        for n in ("onedrive", "icloud", "mobile documents", "google", "my drive", "dropbox"):
            if n in r:
                return {"mobile documents": "icloud", "my drive": "google"}.get(n, n)
        return "chmura"

    # ----------------------------------------------------------------------------------
    def _dir(self, abs_path, rel, depth, kid, balagan_root, private, emit):
        if self.cancel is not None and self.cancel.is_set():
            raise Cancelled()
        self.dirs_done += 1
        if self.dirs_done % 50 == 0:
            self.progress(tekst=abs_path, folderow=self.dirs_done, plikow=self.files_seen)
        try:
            with os.scandir(lp(abs_path)) as it:
                entries = list(it)
        except OSError as e:
            self.skipped.append({"sciezka": to_json(abs_path), "powod": "BRAK_DOSTEPU",
                                 "blad": str(e)[:200]})
            return None

        direct_files = []          # (name, st)
        subdirs = []               # names
        atomic = []                # (name, stats)
        for e in entries:
            try:
                st = e.stat(follow_symlinks=False)
            except OSError:
                self.skipped.append({"sciezka": to_json(os.path.join(abs_path, e.name)),
                                     "powod": "BRAK_DOSTEPU"})
                continue
            if stat.S_ISDIR(st.st_mode) and not is_link_stat(st):
                child = os.path.join(abs_path, e.name)
                if e.name.casefold() in SKIP_DIR_NAMES:
                    continue
                sysr = system_reason(child)
                if sysr:
                    self.skipped.append({"sciezka": to_json(child), "powod": "SYSTEMOWY"})
                    continue
                if any(is_within(child, x) for x in self.excluded):
                    self.skipped.append({"sciezka": to_json(child), "powod": "KATALOG_APLIKACJI_LUB_DOCELOWY"})
                    continue
                if is_atomic_dir(e.name):
                    atomic.append((e.name, walk_stats(child)))
                else:
                    subdirs.append(e.name)
            else:
                if is_junk(e.name) and e.name.casefold() not in LOCK_NAMES:
                    continue
                direct_files.append((e.name, st))
        direct_files.sort(key=lambda x: x[0].casefold())
        subdirs.sort(key=str.casefold)

        # --- statystyki bezpośrednie
        files_total = len(direct_files)
        bytes_total = 0
        online = 0
        locks = 0
        mt_min = mt_max = None
        ext = Counter()
        for name, st in direct_files:
            self.files_seen += 1
            bytes_total += st.st_size
            if name.casefold() in LOCK_NAMES:
                locks += 1
            if is_online_only(st, name):
                online += 1
            m = st.st_mtime_ns
            mt_min = m if mt_min is None or m < mt_min else mt_min
            mt_max = m if mt_max is None or m > mt_max else mt_max
            ext[os.path.splitext(name)[1].casefold() or "(brak)"] += 1
        atomic_sig = set()
        for name, w in atomic:
            atomic_sig.add(H.atomic_signal(name))
            files_total += w["pliki"]
            bytes_total += w["bajty"]
            online += w["online"]
            locks += w["klodki"]
            if w["mt_min"] is not None:
                mt_min = w["mt_min"] if mt_min is None else min(mt_min, w["mt_min"])
                mt_max = w["mt_max"] if mt_max is None else max(mt_max, w["mt_max"])
            ext[os.path.splitext(name)[1].casefold() or name.casefold()] += 1

        # --- luźne pliki w strefie bałaganu (tylko bezpośrednio w korzeniu)
        if depth == 0 and balagan_root:
            for name, st in direct_files:
                if name.casefold() in LOCK_NAMES:
                    continue
                self._add_loose(kid, name, st, private)
            for name, w in atomic:
                pass  # pakiety w korzeniu bałaganu zostają; widoczne w statystykach

        sig = H.pre_signals([n for n, _ in direct_files], subdirs + [n for n, _ in atomic], atomic_sig)
        collapsed = H.collapses(H.protection(sig))
        my_emit = emit and depth >= 1
        child_emit = emit and not (depth >= 1 and collapsed) and depth + 1 <= self.max_depth

        mark = len(self.cards)
        ext_total = Counter(ext)
        child_examples = []
        for sname in subdirs:
            child = os.path.join(abs_path, sname)
            crel = f"{rel}/{sname}" if rel else sname
            can_emit = child_emit
            r = self._dir(child, crel, depth + 1, kid, False,
                          private or any(is_within(child, p) for p in self.private), can_emit)
            if r is None:
                continue
            files_total += r["pliki"]
            bytes_total += r["bajty"]
            online += r["online"]
            locks += r["klodki"]
            if r["mt_min"] is not None:
                mt_min = r["mt_min"] if mt_min is None else min(mt_min, r["mt_min"])
                mt_max = r["mt_max"] if mt_max is None else max(mt_max, r["mt_max"])
            ext_total.update(r["ext"])
            for ex in r["przyklady"][:2]:
                child_examples.append(f"{sname}/{ex}")

        direct_names = [n for n, _ in direct_files]
        examples = (direct_names[:5] + child_examples)[:5]
        sig = H.post_signals(sig, files_total, mt_min, mt_max, ext_total, direct_names[:40] or
                             [e.split("/")[-1] for e in child_examples], os.path.basename(abs_path))
        level = H.protection(sig)
        if depth >= 1 and H.collapses(level) and len(self.cards) > mark:
            del self.cards[mark:]   # ochrona ujawniona po zejściu w głąb: zwijamy dzieci
        if my_emit:
            card = {
                "id": None, "k": kid, "sciezka": rel, "gl": depth,
                "pliki_bezp": len(direct_files), "pliki_lacznie": files_total,
                "mb_lacznie": round(bytes_total / 1048576, 1),
                "podfoldery": (subdirs + [n for n, _ in atomic])[:30],
                "rozszerzenia": dict(ext_total.most_common(8)),
                "daty": {"od": day(mt_min), "do": day(mt_max)} if mt_min is not None else None,
                "przyklady": [] if private else examples,
                "tylko_online": online,
                "sygnaly": sorted(sig),
                "ochrona": level,
                "zwiniety": H.collapses(level) and bool(subdirs),
                "klodki_w_srodku": max(0, locks - (1 if "KLODKA" in sig else 0)),
                "prywatny": private,
            }
            if len(subdirs) > 30:
                card["podfoldery_wiecej"] = len(subdirs) - 30
            self.cards.insert(mark, card)
        return {"pliki": files_total, "bajty": bytes_total, "online": online, "klodki": locks,
                "mt_min": mt_min, "mt_max": mt_max, "ext": ext_total, "przyklady": examples}

    def _add_loose(self, kid, name, st, private):
        e = os.path.splitext(name)[1].casefold()
        if len(self.loose) < self.max_loose:
            self.loose.append({"id": None, "k": kid, "nazwa": name, "roz": e,
                               "b": st.st_size, "mod": day(st.st_mtime_ns),
                               "online": is_online_only(st, name), "prywatny": private})
        else:
            a = self.loose_agg.setdefault((kid, e or "(brak)"), {"n": 0, "min": st.st_mtime_ns,
                                                                 "max": st.st_mtime_ns})
            a["n"] += 1
            a["min"] = min(a["min"], st.st_mtime_ns)
            a["max"] = max(a["max"], st.st_mtime_ns)


def check_roots(paths) -> None:
    """Korzenie nie mogą się zawierać (te same foldery dostałyby dwa ID) ani być systemowe."""
    ab = [os.path.abspath(p) for p in paths]
    for i, a in enumerate(ab):
        r = system_reason(a)
        if r:
            raise ValueError(f"Nie można skanować: {to_json(a)} — {r}.")
        for j, b in enumerate(ab):
            if i != j and is_within(a, b):
                raise ValueError(f"Folder {to_json(a)} leży wewnątrz {to_json(b)} — usuń jeden z nich z listy "
                                 f"(inaczej te same pliki byłyby skanowane dwa razy).")


def scan(roots, cel_bazowy, cfg, progress=None, cancel=None) -> dict:
    return Scanner(roots, cel_bazowy, cfg, progress, cancel).run()


def export_for_ai(skan: dict) -> dict:
    """Wersja skanu do wysłania do zewnętrznego AI: bez nazw plików z folderów prywatnych."""
    out = dict(skan)
    out["foldery"] = []
    for c in skan["foldery"]:
        c = dict(c)
        if c.get("prywatny"):
            c["przyklady"] = []
        out["foldery"].append(c)
    out["luzne_pliki"] = []
    for f in skan["luzne_pliki"]:
        f = dict(f)
        if f.get("prywatny"):
            f["nazwa"] = f"[prywatny{f['roz']}]"
        out["luzne_pliki"].append(f)
    out["korzenie"] = [dict(k) for k in skan["korzenie"]]
    return out


def save(skan: dict) -> str:
    p = os.path.join(config.sub("skany"), f"skan_{skan['skan_id']}.json")
    config.write_json_atomic(p, skan)
    return p


def load(skan_id: str) -> dict | None:
    safe = "".join(ch for ch in skan_id if ch.isalnum() or ch in "-_")
    p = os.path.join(config.sub("skany"), f"skan_{safe}.json")
    if not os.path.exists(p):
        return None
    return config.read_json(p)


def list_scans() -> list[dict]:
    out = []
    d = config.sub("skany")
    for n in sorted(os.listdir(d), reverse=True):
        if n.startswith("skan_") and n.endswith(".json"):
            try:
                s = config.read_json(os.path.join(d, n))
                out.append({"skan_id": s["skan_id"], "utworzono": s.get("utworzono"),
                            "korzenie": [k["sciezka"] for k in s.get("korzenie", [])],
                            "statystyki": s.get("statystyki")})
            except (OSError, ValueError, KeyError):
                continue
    return out[:50]
