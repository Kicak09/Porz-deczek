"""Ścisła walidacja plan.json (ręczna, bez zewnętrznych bibliotek)."""
from __future__ import annotations

import difflib
import json
import re

from . import config
from . import rules as R
from .fsutil import validate_rel

DECYZJE_FOLDER = ("ZOSTAW", "PRZENIES_W_CALOSCI", "ROZPAKUJ")
DECYZJE_PLIK = ("PRZENIES", "ZOSTAW")
TOP_KEYS = {"format", "wersja", "skan_id", "foldery", "reguly", "domyslnie_dla_luznych",
            "wyjatki_plikow", "opis"}
FOLDER_KEYS = {"id", "sciezka", "decyzja", "cel", "uzasadnienie", "zrodlo"}
RULE_KEYS = {"id", "nazwa", "gdy", "cel", "uzasadnienie"}
GDY_KEYS = {"zrodla", "rozszerzenia", "slowa", "regex", "mod_od", "mod_do"}
EXC_KEYS = {"id", "decyzja", "cel", "uzasadnienie", "zrodlo"}
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
FILE_ID_RE = re.compile(r"^(P\d{4,}|R:F\d{4,}:.+|N:K\d+:.+)$")


class Report:
    def __init__(self):
        self.bledy: list[dict] = []
        self.ostrzezenia: list[dict] = []

    def err(self, gdzie, msg):
        self.bledy.append({"gdzie": gdzie, "komunikat": msg})

    def warn(self, gdzie, msg):
        self.ostrzezenia.append({"gdzie": gdzie, "komunikat": msg})


def _hint(word, options) -> str:
    m = difflib.get_close_matches(str(word), list(options), n=1, cutoff=0.6)
    return f" Czy chodziło o „{m[0]}”?" if m else ""


def parse_text(text: str):
    """Akceptuje JSON wklejony z czatu (także w bloku ```json ... ```)."""
    t = text.strip().lstrip("\ufeff")
    if t.startswith("```"):
        t = re.sub(r"^```[a-zA-Z]*\s*", "", t)
        t = re.sub(r"\s*```\s*$", "", t)
    if not t.startswith("{"):
        a, b = t.find("{"), t.rfind("}")
        if a >= 0 and b > a:
            t = t[a:b + 1]
    try:
        return json.loads(t), None
    except json.JSONDecodeError as e:
        lines = t.splitlines()
        ctx = lines[e.lineno - 1][:120] if 0 < e.lineno <= len(lines) else ""
        return None, f"To nie jest poprawny JSON: {e.msg} (linia {e.lineno}, kolumna {e.colno}): {ctx}"


def check_cel(rep, gdzie, cel, struktura, folder: bool):
    parts, errs = validate_rel(cel)
    for m in errs:
        rep.err(gdzie, m)
    if parts and parts[0] not in struktura:
        rep.err(gdzie, f"cel musi zaczynać się od folderu głównego ({', '.join(struktura)}), "
                       f"a zaczyna się od „{parts[0]}”." + _hint(parts[0], struktura))
    if folder and len(parts) < 2:
        rep.err(gdzie, "dla PRZENIES_W_CALOSCI cel to PEŁNA nowa ścieżka folderu, "
                       "np. 50_FOTOGRAFIA/2023/Nazwa_sesji (min. 2 poziomy)")
    return parts


def _do_usuniecia(cel) -> bool:
    return isinstance(cel, str) and cel.replace("\\", "/").strip("/").split("/")[0] == config.DO_USUNIECIA


def validate_plan(plan, skan: dict) -> Report:
    rep = Report()
    if not isinstance(plan, dict):
        rep.err("plan", "plan musi być obiektem JSON { ... }")
        return rep
    for k in plan:
        if k not in TOP_KEYS:
            rep.err(k, f"nieznane pole „{k}”." + _hint(k, TOP_KEYS))
    if plan.get("format") != "porzadek.plan":
        rep.err("format", "pole format musi mieć wartość „porzadek.plan”")
    if plan.get("wersja") != 1:
        rep.err("wersja", "obsługiwana jest tylko wersja 1")
    if plan.get("skan_id") != skan.get("skan_id"):
        rep.err("skan_id", f"plan dotyczy skanu „{plan.get('skan_id')}”, a wczytany jest "
                           f"„{skan.get('skan_id')}”")
    struktura = config.struktura_dla(skan)
    cards = {c["id"]: c for c in skan["foldery"]}
    korzenie = {k["id"] for k in skan["korzenie"]}
    loose = {f["id"] for f in skan["luzne_pliki"]}

    fol = plan.get("foldery", [])
    if not isinstance(fol, list):
        rep.err("foldery", "musi być listą")
        fol = []
    seen = set()
    for i, f in enumerate(fol):
        g = f"foldery[{i}]"
        if not isinstance(f, dict):
            rep.err(g, "element musi być obiektem")
            continue
        for k in f:
            if k not in FOLDER_KEYS:
                rep.err(f"{g}.{k}", f"nieznane pole „{k}”." + _hint(k, FOLDER_KEYS))
        fid = f.get("id")
        if fid not in cards:
            rep.err(f"{g}.id", f"folder „{fid}” nie istnieje w skanie." + _hint(fid, cards))
            continue
        if fid in seen:
            rep.err(f"{g}.id", f"folder {fid} ma więcej niż jedną decyzję")
        seen.add(fid)
        sc = f.get("sciezka")
        if sc is not None and str(sc).replace("\\", "/").strip("/") != cards[fid]["sciezka"]:
            rep.err(f"{g}.sciezka", f"ścieżka „{sc}” nie zgadza się z {fid} w skanie "
                                    f"(„{cards[fid]['sciezka']}”) — możliwa literówka lub pomylone ID")
        d = f.get("decyzja")
        if d not in DECYZJE_FOLDER:
            rep.err(f"{g}.decyzja", f"nieznana decyzja „{d}” (dozwolone: {', '.join(DECYZJE_FOLDER)})."
                    + _hint(d, DECYZJE_FOLDER))
            continue
        if d == "PRZENIES_W_CALOSCI":
            if "cel" not in f:
                rep.err(f"{g}.cel", "PRZENIES_W_CALOSCI wymaga pola cel")
            else:
                check_cel(rep, f"{g}.cel", f["cel"], struktura, folder=True)
                if _do_usuniecia(f["cel"]) and (cards[fid].get("ochrona") in ("WYSOKA", "KLODKA")
                                                or "KOD" in cards[fid].get("sygnaly", [])):
                    rep.warn(f"{g}.cel", f"{fid} ma wysoką ochronę/kod, a trafia do "
                                         f"{config.DO_USUNIECIA} — upewnij się, że to naprawdę śmieci")
        elif f.get("cel"):
            rep.warn(f"{g}.cel", f"decyzja {d} ignoruje pole cel")

    rl = plan.get("reguly", [])
    if not isinstance(rl, list):
        rep.err("reguly", "musi być listą")
        rl = []
    rids = set()
    valid_sources = korzenie | set(cards)
    for i, r in enumerate(rl):
        g = f"reguly[{i}]"
        if not isinstance(r, dict):
            rep.err(g, "element musi być obiektem")
            continue
        for k in r:
            if k not in RULE_KEYS:
                rep.err(f"{g}.{k}", f"nieznane pole „{k}”." + _hint(k, RULE_KEYS))
        rid = r.get("id")
        if not isinstance(rid, str) or not rid:
            rep.err(f"{g}.id", "reguła wymaga tekstowego id")
        elif rid in rids:
            rep.err(f"{g}.id", f"powtórzone id reguły „{rid}”")
        rids.add(rid)
        gdy = r.get("gdy", {})
        if not isinstance(gdy, dict):
            rep.err(f"{g}.gdy", "musi być obiektem")
            gdy = {}
        for k in gdy:
            if k not in GDY_KEYS:
                rep.err(f"{g}.gdy.{k}", f"nieznany warunek „{k}”." + _hint(k, GDY_KEYS))
        if not any(gdy.get(k) for k in GDY_KEYS):
            rep.warn(f"{g}.gdy", "reguła bez warunków pasuje do KAŻDEGO pliku")
        for k in ("zrodla", "rozszerzenia", "slowa"):
            v = gdy.get(k)
            if v is not None and (not isinstance(v, list) or not all(isinstance(x, str) for x in v)):
                rep.err(f"{g}.gdy.{k}", "musi być listą tekstów")
        for z in gdy.get("zrodla") or []:
            if isinstance(z, str) and z not in valid_sources:
                rep.err(f"{g}.gdy.zrodla", f"nieznane źródło „{z}” (dozwolone: id korzeni K… lub folderów F…)")
        for e in gdy.get("rozszerzenia") or []:
            if isinstance(e, str) and not e.startswith("."):
                rep.warn(f"{g}.gdy.rozszerzenia", f"„{e}” bez kropki — przyjmuję „.{e}”")
        for k in ("mod_od", "mod_do"):
            v = gdy.get(k)
            if v is not None and (not isinstance(v, str) or not DATE_RE.match(v)):
                rep.err(f"{g}.gdy.{k}", "data musi mieć format RRRR-MM-DD")
        rx = gdy.get("regex")
        if rx:
            p = R.regex_problem(rx) if isinstance(rx, str) else "regex musi być tekstem"
            if p:
                rep.err(f"{g}.gdy.regex", p)
        cel = r.get("cel")
        if not isinstance(cel, str):
            rep.err(f"{g}.cel", "reguła wymaga celu (folder docelowy, np. 40_BIBLIOTEKA/E-booki)")
        else:
            p = R.template_problem(cel)
            if p:
                rep.err(f"{g}.cel", p)
            else:
                check_cel(rep, f"{g}.cel", R.render(cel, {"rok": "2000", "miesiac": "01", "roz": "x",
                                                         "zrodlo": "x"}), struktura, folder=False)

    dl = plan.get("domyslnie_dla_luznych", "ZOSTAW")
    if not isinstance(dl, str):
        rep.err("domyslnie_dla_luznych", "musi być tekstem: ścieżką lub „ZOSTAW”")
    elif dl.upper() != "ZOSTAW":
        p = R.template_problem(dl)
        if p:
            rep.err("domyslnie_dla_luznych", p)
        else:
            check_cel(rep, "domyslnie_dla_luznych",
                      R.render(dl, {"rok": "2000", "miesiac": "01", "roz": "x", "zrodlo": "x"}),
                      struktura, folder=False)

    ex = plan.get("wyjatki_plikow", [])
    if not isinstance(ex, list):
        rep.err("wyjatki_plikow", "musi być listą")
        ex = []
    seen = set()
    for i, w in enumerate(ex):
        g = f"wyjatki_plikow[{i}]"
        if not isinstance(w, dict):
            rep.err(g, "element musi być obiektem")
            continue
        for k in w:
            if k not in EXC_KEYS:
                rep.err(f"{g}.{k}", f"nieznane pole „{k}”." + _hint(k, EXC_KEYS))
        wid = w.get("id")
        if not isinstance(wid, str) or not FILE_ID_RE.match(wid):
            rep.err(f"{g}.id", f"niepoprawne id pliku „{wid}”")
            continue
        if wid.startswith("P") and wid not in loose:
            rep.err(f"{g}.id", f"plik „{wid}” nie istnieje w skanie." + _hint(wid, loose))
        if wid in seen:
            rep.err(f"{g}.id", f"plik {wid} ma więcej niż jeden wyjątek")
        seen.add(wid)
        d = w.get("decyzja")
        if d not in DECYZJE_PLIK:
            rep.err(f"{g}.decyzja", f"nieznana decyzja „{d}” (dozwolone: PRZENIES, ZOSTAW)." + _hint(d, DECYZJE_PLIK))
        elif d == "PRZENIES":
            if not isinstance(w.get("cel"), str):
                rep.err(f"{g}.cel", "PRZENIES wymaga celu (folder docelowy)")
            else:
                check_cel(rep, f"{g}.cel", w["cel"], struktura, folder=False)
    return rep
