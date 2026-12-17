"""Silnik reguł dla luźnych plików (rozszerzenia, słowa, regex, data modyfikacji → cel)."""
from __future__ import annotations

import re
import unicodedata

PLACEHOLDERS = {"rok", "miesiac", "roz", "zrodlo"}
_PH_RE = re.compile(r"\{([^{}]*)\}")
_NESTED_Q = re.compile(r"\([^()]*[+*][^()]*\)\s*[+*{]")

_PL = str.maketrans({"ł": "l", "Ł": "l", "ø": "o", "đ": "d"})


def fold(s: str) -> str:
    """Bez wielkości liter i bez polskich znaków: „Faktura_Łódź” → „faktura_lodz”."""
    s = unicodedata.normalize("NFKD", s.translate(_PL))
    return "".join(ch for ch in s if not unicodedata.combining(ch)).casefold()


def regex_problem(rx: str) -> str | None:
    if len(rx) > 200:
        return "regex dłuższy niż 200 znaków"
    if _NESTED_Q.search(rx):
        return "regex z zagnieżdżonymi kwantyfikatorami (np. (a+)+) — ryzyko zawieszenia"
    try:
        re.compile(rx)
    except re.error as e:
        return f"niepoprawny regex: {e}"
    return None


def template_problem(tpl: str) -> str | None:
    for m in _PH_RE.findall(tpl):
        if m not in PLACEHOLDERS:
            return f"nieznana zmienna {{{m}}} — dozwolone: " + ", ".join("{" + p + "}" for p in sorted(PLACEHOLDERS))
    return None


def render(tpl: str, ctx: dict) -> str:
    return _PH_RE.sub(lambda m: str(ctx.get(m.group(1), m.group(0))), tpl)


class CompiledRule:
    def __init__(self, r: dict):
        self.id = r["id"]
        self.nazwa = r.get("nazwa", r["id"])
        g = r.get("gdy") or {}
        self.zrodla = set(g.get("zrodla") or [])
        self.roz = {e.casefold() if e.startswith(".") else "." + e.casefold()
                    for e in (g.get("rozszerzenia") or [])}
        self.slowa = [fold(w) for w in (g.get("slowa") or []) if w]
        self.rx = re.compile(g["regex"]) if g.get("regex") else None
        self.od = g.get("mod_od")
        self.do = g.get("mod_do")
        self.cel = r["cel"]

    def matches(self, f: dict) -> bool:
        if self.zrodla and not (self.zrodla & f["zrodla_ids"]):
            return False
        if self.roz and f["roz"] not in self.roz:
            return False
        if self.slowa:
            n = fold(f["nazwa"])
            if not any(w in n for w in self.slowa):
                return False
        if self.rx and not self.rx.search(f["nazwa"][:300]):
            return False
        if self.od and f["mod"] < self.od:
            return False
        if self.do and f["mod"] > self.do:
            return False
        return True


def context(f: dict) -> dict:
    return {"rok": f["mod"][:4], "miesiac": f["mod"][5:7],
            "roz": (f["roz"].lstrip(".") or "bez_rozszerzenia"), "zrodlo": f["zrodlo_nazwa"]}


def compile_rules(plan: dict) -> list[CompiledRule]:
    return [CompiledRule(r) for r in plan.get("reguly") or []]


def decide(f: dict, rules: list[CompiledRule], default: str | None):
    """Zwraca (cel_wzgledny | None, źródło_decyzji)."""
    for r in rules:
        if r.matches(f):
            return render(r.cel, context(f)), f"reguła {r.id}"
    if default and default.upper() != "ZOSTAW":
        return render(default, context(f)), "domyślnie"
    return None, "brak pasującej reguły"
