"""Kompilacja planu do JEDNEJ listy operacji (Dry Run).

Podgląd pokazuje dokładnie tę listę, a wykonawca wykonuje dokładnie ją (zgodność
pilnowana hashem). Wszystko tutaj jest tylko odczytem metadanych.
"""
from __future__ import annotations

import hashlib
import json
import os
import stat

from . import config
from . import rules as R
from .fsutil import (ATOMIC_DIR_EXT, LOCK_NAMES, cloud_root_of, cloud_roots, day, device_of,
                     dir_keys, from_json, is_junk, is_link_stat, is_online_only, is_within,
                     lexists, isdir_nolink, lp, name_key, path_key, to_json, unique_name,
                     system_reason, known_folder_reason,
                     validate_rel, walk_stats)
from .schemas import validate_plan

# Pliki towarzyszące — bez pliku głównego tracą sens (analizy Abletona, edycje Lightrooma, napisy…)
SIDECAR_EXT = {".asd", ".xmp", ".srt", ".vtt", ".ass", ".ssa", ".sub", ".idx", ".aae", ".thm",
               ".lrv", ".cue", ".sfk", ".pkf", ".reapeaks", ".pek", ".dop", ".pp3", ".on1",
               ".exo", ".lrf", ".nfo"}


def is_sidecar(name: str) -> bool:
    return os.path.splitext(name.casefold())[1] in SIDECAR_EXT


UNLOCKABLE = {"ZABLOKOWANE", "WYMAGA_POBRANIA", "NIEAKTUALNE"}


class Row(dict):
    def problem(self, status, msg, unlockable=True):
        self.setdefault("_p", []).append((status, msg, unlockable))


def _row(**kw) -> Row:
    r = Row(rid=None, typ="plik", decyzja="ZOSTAW", zrodlo_decyzji="", z=None, do=None,
            do_planowane=None, cel=None, kolizja=False, miedzy_dyskami=False, status="ZOSTAW",
            powody=[], odblokowany=False, odblokowalny=False, ochrona=None, sygnaly=[],
            korzen=None, korzen_id=None, n=None, glebokosc=0, odcisk=None, bajty=0,
            uzasadnienie=None, info=None)
    r.update(kw)
    return r


def _finalize(r: Row, unlocked: set):
    probs = r.pop("_p", [])
    r["powody"] = [m for _, m, _ in probs]
    if r["decyzja"] in ("ZOSTAW", "ROZPAKUJ") and not probs:
        r["status"] = r["decyzja"]
        return
    hard = [p for p in probs if not p[2]]
    soft = [p for p in probs if p[2]]
    if hard:
        r["status"] = hard[0][0]
        return
    if soft:
        r["odblokowalny"] = True
        if r["rid"] in unlocked:
            r["odblokowany"] = True
        else:
            r["status"] = soft[0][0]
            return
    r["status"] = r["decyzja"] if r["decyzja"] in ("ZOSTAW", "ROZPAKUJ") else "OK"


def compile_plan(skan: dict, plan: dict, unlocked=None, cfg=None) -> dict:
    unlocked = set(unlocked or [])
    cfg = cfg or config.load()
    rep = validate_plan(plan, skan)
    out = {"ok": False, "bledy": rep.bledy, "ostrzezenia": rep.ostrzezenia, "wiersze": [],
           "hash": None, "statystyki": {}, "skan_id": skan.get("skan_id"),
           "cel_bazowy": skan.get("cel_bazowy")}
    if not skan.get("cel_bazowy"):
        rep.err("cel_bazowy", "skan nie ma ustawionego katalogu bazowego")
    if rep.bledy:
        return out

    base = from_json(skan["cel_bazowy"])
    struktura = skan.get("struktura") or cfg["struktura"]
    allow_cloud = bool(cfg.get("pozwol_pobieranie_z_chmury"))
    croots = cloud_roots()
    forbidden = [base, config.APP_DIR, config.data_dir()]
    roots = {k["id"]: k for k in skan["korzenie"]}
    cards = {c["id"]: c for c in skan["foldery"]}
    by_path = {(c["k"], c["sciezka"]): c["id"] for c in skan["foldery"]}
    decisions = {f["id"]: f for f in plan.get("foldery") or []}
    exceptions = {w["id"]: w for w in plan.get("wyjatki_plikow") or []}
    rules = R.compile_rules(plan)
    default = plan.get("domyslnie_dla_luznych", "ZOSTAW")

    def card_abs(c):
        return os.path.join(from_json(roots[c["k"]]["sciezka"]), *c["sciezka"].split("/"))

    def ancestors(c):
        parts = c["sciezka"].split("/")
        for i in range(len(parts) - 1, 0, -1):
            aid = by_path.get((c["k"], "/".join(parts[:i])))
            if aid:
                yield aid

    def check_target(r: Row, cel_rel: str, name: str, folder: bool):
        parts, errs = validate_rel(cel_rel)
        for m in errs:
            r.problem("BLAD", f"cel: {m}", False)
        if parts and parts[0] not in struktura:
            r.problem("BLAD", f"cel spoza struktury: „{parts[0]}”", False)
        if errs or not parts:
            return None
        return os.path.join(base, *parts) if folder else os.path.join(base, *parts, name)

    def cloud_and_volume(r: Row, src: str, dst: str, online: int):
        if online and cloud_root_of(src, croots) != cloud_root_of(dst, croots) and not allow_cloud:
            r.problem("WYMAGA_POBRANIA", f"{online} plik(ów) jest tylko w chmurze — przeniesienie "
                                         f"poza ten dysk chmurowy wymusi ich pobranie")
        ds, dd = device_of(src), device_of(dst)
        if ds is not None and dd is not None and ds != dd:
            r["miedzy_dyskami"] = True

    rows: list[Row] = []
    conflicts: set[str] = set()

    # ---------------------------------------------------------------- foldery
    for c in skan["foldery"]:
        cid = c["id"]
        d = decisions.get(cid)
        src = card_abs(c)
        r = _row(rid=cid, typ="folder", decyzja=d["decyzja"] if d else "ZOSTAW",
                 zrodlo_decyzji=("UI" if d and d.get("zrodlo") == "UI" else "plan") if d else "brak decyzji",
                 z=to_json(src), ochrona=c["ochrona"], sygnaly=c["sygnaly"], korzen_id=c["k"],
                 korzen=roots[c["k"]]["sciezka"], glebokosc=c["gl"],
                 uzasadnienie=d.get("uzasadnienie") if d else None,
                 info=f"{c['pliki_lacznie']} plików, {c['mb_lacznie']} MB")
        anc = next((a for a in ancestors(c) if a in decisions), None)
        if anc:
            ad = decisions[anc]["decyzja"]
            if ad == "PRZENIES_W_CALOSCI" and d:
                r.problem("BLAD", f"sprzeczność: folder nadrzędny {anc} jest przenoszony w całości "
                                  f"— usuń decyzję jednego z nich", False)
                conflicts.add(anc)
            elif ad == "PRZENIES_W_CALOSCI":
                r["info"] = f"przenoszony razem z {anc}"
            elif ad == "ZOSTAW" and r["decyzja"] != "ZOSTAW":
                r.problem("BLAD", f"sprzeczność: folder nadrzędny {anc} ma decyzję ZOSTAW", False)
        sysr = system_reason(src)
        if sysr and r["decyzja"] != "ZOSTAW":
            r.problem("BLAD", f"{sysr} — aplikacja nigdy go nie rusza", False)
        if r["decyzja"] == "PRZENIES_W_CALOSCI":
            kf = known_folder_reason(src)
            if kf:
                r.problem("BLAD", kf, False)
            r["cel"] = d["cel"]
            dst = check_target(r, d["cel"], "", folder=True)
            if any(is_within(x, src) for x in forbidden):
                r.problem("BLAD", "folder zawiera katalog docelowy lub katalog aplikacji", False)
            if c["ochrona"] == "KLODKA":
                r.problem("ZABLOKOWANE", "folder ma plik-kłódkę _NIE_RUSZAJ.txt")
            if c.get("klodki_w_srodku"):
                r.problem("ZABLOKOWANE", "wewnątrz jest folder z _NIE_RUSZAJ.txt")
            if not isdir_nolink(src):
                r.problem("BLAD", "folder już nie istnieje (zmiana od czasu skanu)", False)
            elif dst:
                if is_within(dst, src):
                    r.problem("BLAD", "cel leży wewnątrz przenoszonego folderu", False)
                w = walk_stats(src)
                r["odcisk"] = {"folder": True, "pliki": w["pliki"], "bajty": w["bajty"]}
                r["bajty"] = w["bajty"]
                if w["pliki"] != c["pliki_lacznie"]:
                    r.problem("NIEAKTUALNE", f"liczba plików zmieniła się od skanu "
                                             f"({c['pliki_lacznie']} → {w['pliki']})")
                cloud_and_volume(r, src, dst, w["online"])
                r["do_planowane"] = to_json(dst)
        elif r["decyzja"] == "ROZPAKUJ":
            if c["ochrona"] == "KLODKA":
                r.problem("ZABLOKOWANE", "folder ma plik-kłódkę _NIE_RUSZAJ.txt")
            elif c["ochrona"] == "WYSOKA":
                r.problem("ZABLOKOWANE", "folder wygląda na uporządkowany (" +
                          ", ".join(c["sygnaly"]) + ") — rozpakowanie zablokowane")
            if not isdir_nolink(src):
                r.problem("BLAD", "folder już nie istnieje (zmiana od czasu skanu)", False)
        rows.append(r)

    for r in rows:
        if r["rid"] in conflicts:
            r.problem("BLAD", "sprzeczność: folder podrzędny ma własną decyzję", False)
    for r in rows:
        _finalize(r, unlocked)

    # ---------------------------------------------------------------- pliki
    def file_row(rid, path, st, src_ids, src_name, kid, scan_entry=None, extra_info=None, force=None) -> Row:
        name = os.path.basename(path)
        f = {"nazwa": name, "roz": os.path.splitext(name)[1].casefold() if not stat.S_ISDIR(st.st_mode) else
             os.path.splitext(name)[1].casefold(), "mod": day(st.st_mtime_ns),
             "zrodla_ids": src_ids, "zrodlo_nazwa": src_name}
        r = _row(rid=rid, typ="plik", z=to_json(path), korzen_id=kid, korzen=roots[kid]["sciezka"],
                 info=extra_info, bajty=st.st_size)
        if stat.S_ISDIR(st.st_mode):
            r["typ"] = "pakiet"
            w = walk_stats(path)
            r["odcisk"] = {"folder": True, "pliki": w["pliki"], "bajty": w["bajty"]}
            r["bajty"] = w["bajty"]
            online = w["online"]
        else:
            r["odcisk"] = {"folder": False, "rozmiar": st.st_size, "mtime_ns": st.st_mtime_ns}
            online = 1 if is_online_only(st, name) else 0
        ex = exceptions.get(rid)
        if force is not None and not (ex and ex.get("zrodlo") == "UI"):
            cel, r["zrodlo_decyzji"] = force
        elif ex:
            cel = ex.get("cel") if ex["decyzja"] == "PRZENIES" else None
            r["zrodlo_decyzji"] = "UI" if ex.get("zrodlo") == "UI" else "wyjątek w planie"
            r["uzasadnienie"] = ex.get("uzasadnienie")
        else:
            cel, r["zrodlo_decyzji"] = R.decide(f, rules, default)
        if cel is None:
            r["decyzja"] = "ZOSTAW"
        else:
            r["decyzja"] = "PRZENIES"
            r["cel"] = cel
            dst = check_target(r, cel, name, folder=False)
            if dst:
                r["do_planowane"] = to_json(dst)
                cloud_and_volume(r, path, dst, online)
            if scan_entry is not None and r["typ"] == "plik":
                if scan_entry.get("b") != st.st_size or scan_entry.get("mod") != f["mod"]:
                    r.problem("NIEAKTUALNE", "plik zmienił się od czasu skanu")
        return r

    def list_items(d):
        try:
            with os.scandir(lp(d)) as it:
                ents = list(it)
        except OSError:
            return []
        items = []
        for e in ents:
            try:
                st = e.stat(follow_symlinks=False)
            except OSError:
                continue
            if stat.S_ISDIR(st.st_mode) and not is_link_stat(st):
                if os.path.splitext(e.name)[1].casefold() in ATOMIC_DIR_EXT:
                    items.append((os.path.join(d, e.name), st))
                continue
            if is_junk(e.name) or e.name.casefold() in LOCK_NAMES:
                continue
            items.append((os.path.join(d, e.name), st))
        items.sort(key=lambda x: name_key(x[0]))
        return items

    file_rows: list[Row] = []
    pending = []   # (rid, path, st, src_ids, src_name, kid, entry, info)
    loose_by_key = {(f["k"], name_key(f["nazwa"])): f for f in skan["luzne_pliki"]}
    truncated = {a["k"] for a in skan.get("luzne_agregaty", [])}
    for kid, k in roots.items():
        if k.get("rola") != "balagan":
            continue
        rpath = from_json(k["sciezka"])
        present = set()
        for path, st in list_items(rpath):
            nk = name_key(os.path.basename(path))
            entry = loose_by_key.get((kid, nk))
            present.add(nk)
            if entry:
                pending.append((entry["id"], path, st, {kid}, os.path.basename(rpath) or kid, kid, entry, None))
            else:
                rid = f"N:{kid}:{os.path.basename(path)}"
                if kid in truncated or rid in exceptions:
                    pending.append((rid, path, st, {kid}, os.path.basename(rpath) or kid, kid, None, None))
                else:
                    file_rows.append(_row(rid=rid, z=to_json(path), korzen_id=kid, korzen=k["sciezka"],
                                          zrodlo_decyzji="nowy plik (nie było go w skanie)", bajty=st.st_size))
        for (fk, nk), entry in loose_by_key.items():
            if fk == kid and nk not in present:
                r = _row(rid=entry["id"], z=to_json(os.path.join(rpath, entry["nazwa"])), korzen_id=kid,
                         korzen=k["sciezka"])
                r.problem("BLAD", "plik zniknął od czasu skanu", False)
                file_rows.append(r)

    for fr in [r for r in rows if r["decyzja"] == "ROZPAKUJ" and r["status"] == "ROZPAKUJ"]:
        c = cards[fr["rid"]]
        src = card_abs(c)
        for path, st in list_items(src):
            pending.append((f"R:{c['id']}:{os.path.basename(path)}", path, st, {c["id"], c["k"]},
                            os.path.basename(src), c["k"], None, f"z rozpakowania {c['id']}"))

    # Pliki towarzyszące (np. utwor.wav.asd, film.srt, IMG_1.xmp) zawsze idą za plikiem głównym.
    by_dir: dict[str, dict[str, tuple]] = {}
    for it in pending:
        by_dir.setdefault(path_key(os.path.dirname(it[1])), {})[name_key(os.path.basename(it[1]))] = it
    main_of = {}
    for d, items in by_dir.items():
        stems = {}
        for nk, it in items.items():
            if not is_sidecar(nk):
                stems.setdefault(os.path.splitext(nk)[0], nk)
        for nk, it in items.items():
            if not is_sidecar(nk):
                continue
            stem, _ = os.path.splitext(nk)
            if stem in items and not is_sidecar(stem):      # „utwor.wav.asd” → „utwor.wav”
                main_of[it[0]] = items[stem]
            elif stem in stems:                              # „film.srt” → „film.mp4”
                main_of[it[0]] = items[stems[stem]]
    built = {}
    for it in pending:
        if it[0] not in main_of:
            r = file_row(*it[:7], extra_info=it[7])
            built[it[0]] = r
            file_rows.append(r)
    for it in pending:
        if it[0] in main_of:
            m = main_of[it[0]]
            mr = built.get(m[0])
            label = f"razem z „{os.path.basename(m[1])}”"
            force = (mr["cel"] if mr and mr["decyzja"] == "PRZENIES" else None, label)
            r = file_row(*it[:7], extra_info=it[7], force=force)
            r["towarzyszy"] = m[0]
            file_rows.append(r)
    for r in file_rows:
        _finalize(r, unlocked)

    # ---------------------------------------------------------------- kolejność + kolizje
    exec_files = sorted([r for r in file_rows if r["status"] == "OK"], key=lambda r: path_key(r["z"]))
    exec_dirs = sorted([r for r in rows if r["status"] == "OK"],
                       key=lambda r: (-r["glebokosc"], path_key(r["z"])))
    taken: dict[str, set] = {}
    reserved: set[str] = set()
    base_key = path_key(base)

    def taken_for(d):
        k = path_key(d)
        if k not in taken:
            taken[k] = dir_keys(d) if isdir_nolink(d) else set()
        return taken[k]

    def reserve_parents(d, r):
        cur = os.path.abspath(d)
        chain = []
        while path_key(cur) != base_key and is_within(cur, base):
            chain.append(cur)
            cur = os.path.dirname(cur)
        for p in reversed(chain):
            pk = path_key(p)
            if pk in reserved:
                continue
            if lexists(p):
                if not isdir_nolink(p):
                    r.problem("BLAD", f"na ścieżce docelowej istnieje plik: {to_json(p)}", False)
                    return False
                continue
            taken_for(os.path.dirname(p)).add(name_key(os.path.basename(p)))
            reserved.add(pk)
        return True

    n = 0
    executable = []
    for r in exec_files + exec_dirs:
        dst = from_json(r["do_planowane"])
        d, name = os.path.split(dst)
        if not reserve_parents(d, r):
            _finalize(r, unlocked)
            continue
        t = taken_for(d)
        final = unique_name(name, t, r["typ"] != "plik")
        t.add(name_key(final))
        r["kolizja"] = final != name
        r["do"] = to_json(os.path.join(d, final))
        n += 1
        r["n"] = n
        executable.append(r)

    all_rows = rows + file_rows
    h = hashlib.sha256(json.dumps([[r["n"], r["rid"], r["typ"], r["z"], r["do"]] for r in executable],
                                  ensure_ascii=False).encode("utf-8")).hexdigest()
    st = {}
    for r in all_rows:
        st[r["status"]] = st.get(r["status"], 0) + 1
    out.update(ok=True, wiersze=all_rows, hash=h, statystyki={
        "statusy": st, "do_wykonania": len(executable),
        "kolizje": sum(1 for r in executable if r["kolizja"]),
        "miedzy_dyskami": sum(1 for r in executable if r["miedzy_dyskami"]),
        "bajty_kopiowane": sum(r["bajty"] for r in executable if r["miedzy_dyskami"]),
    })
    return out


def executable_rows(kompilacja: dict) -> list[dict]:
    return sorted([r for r in kompilacja["wiersze"] if r["status"] == "OK" and r["n"]], key=lambda r: r["n"])
