"""Heurystyki chroniące foldery już uporządkowane. Działają wyłącznie na nazwach i metadanych."""
from __future__ import annotations

import os
import time
import re
from collections import Counter

from .fsutil import LOCK_NAMES

RAW_EXT = {".cr2", ".cr3", ".crw", ".nef", ".nrw", ".arw", ".srf", ".sr2", ".raf", ".orf",
           ".rw2", ".dng", ".pef", ".srw", ".x3f", ".3fr", ".iiq", ".erf", ".mef", ".mos"}
JPG_EXT = {".jpg", ".jpeg", ".heic", ".heif", ".tif", ".tiff"}

PROJECT_EXT = {
    "PROJEKT_FOTO": {".lrcat", ".lrlibrary", ".cocatalog", ".cosessiondb", ".photoslibrary",
                     ".dop", ".pp3", ".acr"},
    "PROJEKT_WIDEO": {".prproj", ".drp", ".veg", ".vf", ".fcpbundle", ".imovielibrary", ".mlt",
                      ".kdenlive", ".aep", ".aepx", ".mogrt", ".wlmp", ".camproj", ".tscproj"},
    "PROJEKT_AUDIO": {".als", ".alp", ".flp", ".logicx", ".ptx", ".ptf", ".cpr", ".rpp", ".band",
                      ".aup3", ".aup", ".sesx", ".song", ".bwproject", ".reason", ".mmp", ".mmpz"},
    "PROJEKT_GRAFIKA": {".psd", ".psb", ".ai", ".indd", ".idml", ".afdesign", ".afphoto",
                        ".afpub", ".sketch", ".fig", ".xd", ".blend", ".kra", ".clip",
                        ".procreate", ".xcf", ".cdr", ".c4d", ".ma", ".mb", ".max", ".skp"},
    "NOTATNIKI": {".ipynb", ".rmd", ".qmd"},
}
CODE_MARKERS = {".git", "package.json", "pyproject.toml", "requirements.txt", "cargo.toml",
                "go.mod", "pom.xml", "build.gradle", "makefile", "cmakelists.txt", "composer.json",
                "gemfile", "setup.py", ".gitignore", "tsconfig.json"}
CODE_EXT = {".sln", ".csproj", ".xcodeproj", ".uproject", ".unity"}
# Repozytoria pobrane jako ZIP z GitHuba/GitLaba nie mają .git — rozpoznajemy je po innych śladach.
REPO_MARKERS = {".gitattributes", ".github", ".gitlab-ci.yml", ".editorconfig", ".gitmodules",
                ".travis.yml", "dockerfile", "docker-compose.yml", "setup.cfg", "manifest.in",
                "cargo.lock", "package-lock.json", "yarn.lock", "poetry.lock", "build.gradle.kts"}
SOURCE_EXT = {".py", ".js", ".ts", ".tsx", ".jsx", ".ps1", ".sh", ".bat", ".c", ".cpp", ".h", ".hpp",
              ".cs", ".java", ".kt", ".go", ".rs", ".rb", ".php", ".lua", ".swift", ".scad", ".ino",
              ".vue", ".svelte", ".gd", ".r", ".m", ".pl"}
REPO_NAME_RE = re.compile(r"(-|_)(main|master|develop|v?\d+(\.\d+){1,3})$", re.I)

SEQ_RE = re.compile(r"^(img|dsc|dscf|dscn|_mg|_dsc|mvi|gopr|gp|dji|pxl|vid|p\d|r\d|sam|cimg|"
                    r"photo|zdj)[_\- ]?\d{2,}", re.I)
GENERIC_SEQ_RE = re.compile(r"^\D{0,12}\d{3,}\D{0,6}$")

HIGH = {"KLODKA", "RAW_JPG", "PROJEKT_FOTO", "PROJEKT_WIDEO", "PROJEKT_AUDIO",
        "PROJEKT_GRAFIKA", "KOD"}


def atomic_signal(name: str) -> str | None:
    """Sygnał wnoszony przez strukturę atomową (np. .git, .logicx) do folderu nadrzędnego."""
    n = name.casefold()
    if n in (".git", ".svn", ".hg", "node_modules", ".venv", "venv", ".idea", ".vscode"):
        return "KOD"
    ext = os.path.splitext(n)[1]
    for sig, exts in PROJECT_EXT.items():
        if ext in exts:
            return sig
    if ext in (".app", ".framework", ".bundle"):
        return "KOD"
    return "PAKIET_MAC"


def pre_signals(direct_names: list[str], subdir_names: list[str], atomic: set[str]) -> set[str]:
    """Sygnały znane PRZED zejściem w głąb (decydują o zwinięciu folderu)."""
    sig = set(atomic)
    low = {n.casefold() for n in direct_names}
    sub = {n.casefold() for n in subdir_names}
    if low & LOCK_NAMES:
        sig.add("KLODKA")
    exts = Counter(os.path.splitext(n)[1] for n in low)
    for name, exts_set in PROJECT_EXT.items():
        if any(e in exts_set for e in exts):
            sig.add(name)
    if (low | sub) & CODE_MARKERS or any(e in CODE_EXT for e in exts):
        sig.add("KOD")
    has_doc = any(n.startswith(("readme", "license", "licence", "copying", "changelog")) for n in low)
    has_src = any(e in SOURCE_EXT for e in exts)
    if (low | sub) & REPO_MARKERS or (has_doc and (has_src or {"src", "lib", "docs", "scripts"} & sub)):
        sig.add("KOD")
    has_raw_dir = any(s in ("raw", "raws", "negatywy", "nef", "cr2", "cr3", "arw", "dng") for s in sub)
    has_jpg_dir = any(s in ("jpg", "jpeg", "jpgs", "export", "eksport", "wywolane", "heic", "tiff")
                      for s in sub)
    if has_raw_dir and has_jpg_dir:
        sig.add("RAW_JPG")
    else:
        raw_stems = {os.path.splitext(n)[0] for n in low if os.path.splitext(n)[1] in RAW_EXT}
        jpg_stems = {os.path.splitext(n)[0] for n in low if os.path.splitext(n)[1] in JPG_EXT}
        if len(raw_stems) >= 5 and len(raw_stems & jpg_stems) >= 0.5 * len(raw_stems):
            sig.add("RAW_JPG")
    tex = exts.get(".tex", 0)
    if tex and (exts.get(".bib", 0) or exts.get(".cls", 0) or exts.get(".sty", 0)):
        sig.add("LATEX")
    return sig


STARE_LAT = 3


def post_signals(sig: set[str], files_total: int, mt_min, mt_max, ext_total: Counter,
                 sample_names: list[str], folder_name: str = "") -> set[str]:
    sig = set(sig)
    if folder_name and REPO_NAME_RE.search(folder_name) and \
            any(e in SOURCE_EXT or e in CODE_EXT for e in ext_total):
        sig.add("KOD")  # np. „Onion-Desktop-Tools-0.0.9”, „projekt-main”
    if files_total >= 1 and mt_max is not None and \
            mt_max < (time.time() - STARE_LAT * 365.25 * 86400) * 10**9:
        sig.add("STARE")  # nic w środku nie było zmieniane od STARE_LAT lat (tylko informacja)
    if files_total >= 10 and mt_min is not None and mt_max is not None:
        if (mt_max - mt_min) <= 3 * 86400 * 10**9:
            sig.add("JEDNORODNE_DATY")
    if files_total >= 10 and ext_total:
        top = ext_total.most_common(1)[0][1]
        if top / max(1, sum(ext_total.values())) >= 0.8:
            sig.add("JEDNORODNE_ROZSZ")
    if len(sample_names) >= 5:
        seq = sum(1 for n in sample_names if SEQ_RE.match(n) or GENERIC_SEQ_RE.match(os.path.splitext(n)[0]))
        if seq / len(sample_names) >= 0.6:
            sig.add("NAZWY_SEKWENCYJNE")
    return sig


def protection(sig: set[str]) -> str:
    if "KLODKA" in sig:
        return "KLODKA"
    if sig & HIGH:
        return "WYSOKA"
    if {"JEDNORODNE_DATY", "NAZWY_SEKWENCYJNE"} <= sig:
        return "WYSOKA"
    if sig & {"JEDNORODNE_DATY", "JEDNORODNE_ROZSZ", "NOTATNIKI", "LATEX", "NAZWY_SEKWENCYJNE",
              "PAKIET_MAC"}:
        return "SREDNIA"
    return "BRAK"


def collapses(level: str) -> bool:
    return level in ("WYSOKA", "KLODKA")
