"""Jedyne miejsce w aplikacji, które dotyka systemu plików użytkownika.

Zasady (pilnowane przez tests/test_straznik.py):
  * żadnego os.remove / os.unlink / shutil.rmtree / shutil.move / os.replace na plikach użytkownika,
  * każda zmiana nazwy idzie przez rename_noreplace() — nigdy nie nadpisuje,
  * odczyt wyłącznie metadanych (lstat / DirEntry.stat) — nigdy zawartości plików.
"""
from __future__ import annotations

import ctypes
import ctypes.util
import errno
import os
import re
import shutil
import stat
import sys
import time
import unicodedata
from datetime import date

IS_WIN = os.name == "nt"
IS_MAC = sys.platform == "darwin"

# --- atrybuty plików "tylko w chmurze" -------------------------------------------------
_WIN_OFFLINE = 0x1000
_WIN_RECALL_ON_OPEN = 0x40000
_WIN_RECALL_ON_DATA_ACCESS = 0x400000
_WIN_REPARSE_POINT = 0x400
_TAG_SYMLINK = 0xA000000C
_TAG_MOUNT_POINT = 0xA0000003  # junction
_MAC_SF_DATALESS = 0x40000000

# --- nazwy specjalne -------------------------------------------------------------------
LOCK_NAMES = {"_nie_ruszaj.txt", "_nie_ruszaj", ".nie_ruszaj", "_nie_ruszaj.md"}
JUNK_FILES = {"desktop.ini", "thumbs.db", ".ds_store", ".localized", "icon\r"}
SKIP_DIR_NAMES = {
    "$recycle.bin", "system volume information", ".trash", ".trashes", ".spotlight-v100",
    ".fseventsd", ".temporaryitems", "_do_przejrzenia", "__pycache__", ".documentrevisions-v100",
}
# Struktury, w które nie wchodzimy i których nigdy nie rozbijamy (traktowane jak jeden plik).
ATOMIC_DIR_EXT = {
    ".app", ".photoslibrary", ".photolibrary", ".aplibrary", ".logicx", ".fcpbundle",
    ".imovielibrary", ".lrdata", ".lrlibrary", ".band", ".bundle", ".framework", ".pages",
    ".numbers", ".key", ".rtfd", ".sparsebundle", ".musiclibrary", ".tvlibrary", ".cocatalog",
    ".dtbase2", ".scriv", ".lrcat-data",
}
ATOMIC_DIR_NAMES = {".git", ".svn", ".hg", "node_modules", ".venv", "venv", ".idea", ".vscode"}

# Foldery systemowe/programów: skaner je pomija, planner nigdy ich nie przenosi.
_SYS_WIN = {
    "windows", "windows.old", "program files", "program files (x86)", "programdata", "recovery",
    "perflogs", "msocache", "intel", "amd", "nvidia", "drivers", "driver", "inetpub", "xboxgames",
    "config.msi", "esd", "onedrivetemp", "games", "steamlibrary", "epic games", "riot games",
    "gog games", "cygwin64", "msys64",
}
_SYS_MAC = {"system", "applications", "library", "private", "usr", "bin", "sbin", "etc", "var",
            "opt", "dev", "cores"}
_SYS_LINUX = {"usr", "bin", "sbin", "etc", "var", "opt", "dev", "proc", "sys", "boot", "lib",
              "lib64", "snap", "run", "srv"}
SYSTEM_AT_DRIVE_ROOT = _SYS_WIN | (_SYS_MAC if IS_MAC else set()) | \
    (_SYS_LINUX if not IS_WIN and not IS_MAC else set())
SYSTEM_IN_USERS = {"default", "default user", "public", "all users", "defaultapppool"}
SYSTEM_IN_HOME = {"appdata", ".cache", ".config", ".local", "ntuser.dat"} | ({"library"} if IS_MAC else set())
SYSTEM_ANYWHERE = {"appdata", "program files", "program files (x86)", "windowsapps"}
# Foldery specjalne profilu: nie wolno ich przenosić w całości (Windows/macOS by się „zgubił”).
KNOWN_FOLDERS = {"desktop", "documents", "downloads", "pictures", "music", "videos", "movies",
                 "onedrive", "favorites", "contacts", "links", "saved games", "searches",
                 "3d objects", "pulpit", "dokumenty", "pobrane", "obrazy", "muzyka", "wideo"}


def system_reason(p: str) -> str | None:
    """Zwraca powód, jeśli ścieżka jest folderem systemowym/programów (lub leży w nim)."""
    cur = os.path.abspath(p)
    import tempfile
    from . import config
    if is_within(cur, config.data_dir()) or is_within(cur, tempfile.gettempdir()):
        return None  # własne dane aplikacji (piaskownica) i katalog tymczasowy
    home = path_key(os.path.expanduser("~"))
    while True:
        parent = os.path.dirname(cur)
        if parent == cur:
            return None
        name = os.path.basename(cur).casefold()
        if name.startswith("$") or name in SYSTEM_ANYWHERE:
            return f"folder systemowy „{os.path.basename(cur)}”"
        if os.path.dirname(parent) == parent and name in SYSTEM_AT_DRIVE_ROOT:
            return f"folder systemowy/programów „{os.path.basename(cur)}”"
        if os.path.basename(parent).casefold() in ("users", "użytkownicy") and name in SYSTEM_IN_USERS:
            return f"profil systemowy „{os.path.basename(cur)}”"
        if path_key(parent) == home and name in SYSTEM_IN_HOME:
            return f"folder systemowy profilu „{os.path.basename(cur)}”"
        cur = parent


def known_folder_reason(p: str) -> str | None:
    cur = os.path.abspath(p)
    name = os.path.basename(cur).casefold()
    parent = os.path.dirname(cur)
    home = path_key(os.path.expanduser("~"))
    is_profile = path_key(parent) == home or os.path.basename(os.path.dirname(parent)).casefold() in ("users", "użytkownicy")
    if name in KNOWN_FOLDERS and (is_profile or name == "onedrive" or name.startswith("onedrive")):
        return f"„{os.path.basename(cur)}” to folder specjalny profilu — można go rozpakować, ale nie przenieść w całości"
    if os.path.dirname(parent) == parent and name in ("users", "użytkownicy"):
        return "folder Users zawiera profile użytkowników"
    if os.path.basename(parent).casefold() in ("users", "użytkownicy"):
        return "to cały profil użytkownika"
    return None


_WIN_RESERVED = {"CON", "PRN", "AUX", "NUL", *(f"COM{i}" for i in range(1, 10)),
                 *(f"LPT{i}" for i in range(1, 10))}
_BAD_CHARS = re.compile(r'[<>:"|?*\x00-\x1f]')


class CrossDevice(Exception):
    """Źródło i cel leżą na różnych wolumenach — zmiana nazwy niemożliwa."""


# ======================================================================================
# Ścieżki
# ======================================================================================
def lp(p) -> str:
    """Ścieżka do operacji systemowych. Na Windows dodaje prefiks \\\\?\\ (długie ścieżki)."""
    p = os.fspath(p)
    if not IS_WIN:
        return p
    if p.startswith("\\\\?\\"):
        return p
    p = os.path.abspath(p)
    if p.startswith("\\\\"):
        return "\\\\?\\UNC\\" + p[2:]
    return "\\\\?\\" + p


def unlp(p: str) -> str:
    if IS_WIN:
        if p.startswith("\\\\?\\UNC\\"):
            return "\\\\" + p[8:]
        if p.startswith("\\\\?\\"):
            return p[4:]
    return p


def to_json(p) -> str:
    """Ścieżka zapisywana w JSON: bezwzględna, z ukośnikami '/'."""
    s = unlp(os.path.abspath(os.fspath(p)))
    return s.replace("\\", "/") if IS_WIN else s


def from_json(s: str) -> str:
    return os.path.normpath(s)


def name_key(name: str) -> str:
    """Klucz porównania nazw: odporny na wielkość liter i formę Unicode (NFC/NFD)."""
    return unicodedata.normalize("NFC", name).casefold()


def path_key(p: str) -> str:
    return name_key(to_json(p)).rstrip("/")


def is_within(child: str, parent: str) -> bool:
    """Czy child leży wewnątrz parent (lub jest nim). Porównanie odporne na wielkość liter."""
    c, p = path_key(child), path_key(parent)
    return c == p or c.startswith(p + "/")


def validate_rel(rel) -> tuple[list[str], list[str]]:
    """Waliduje ścieżkę względną z planu. Zwraca (składowe, błędy)."""
    errs: list[str] = []
    if not isinstance(rel, str) or not rel.strip():
        return [], ["ścieżka musi być niepustym tekstem"]
    if len(rel) > 400:
        errs.append("ścieżka jest za długa (maks. 400 znaków)")
    s = rel.replace("\\", "/")
    if s.startswith("/") or s.startswith("~") or re.match(r"^[A-Za-z]:", s):
        return [], [f"„{rel}” wygląda na ścieżkę bezwzględną — dozwolone są tylko ścieżki "
                    f"względne wobec katalogu bazowego (np. 10_STUDIA/Semestr_1)"]
    parts = [x for x in s.split("/") if x != ""]
    if not parts:
        errs.append("pusta ścieżka")
    for part in parts:
        if part in (".", ".."):
            errs.append(f"niedozwolony element „{part}” (wyjście poza katalog bazowy)")
            continue
        if _BAD_CHARS.search(part):
            errs.append(f"„{part}” zawiera znak niedozwolony w Windows (<>:\"|?* lub sterujący)")
        if part != part.rstrip(" .") or part != part.lstrip(" "):
            errs.append(f"„{part}” zaczyna się spacją albo kończy spacją/kropką")
        if part.split(".")[0].upper() in _WIN_RESERVED:
            errs.append(f"„{part}” to nazwa zastrzeżona w Windows")
        if len(part) > 200:
            errs.append(f"element „{part[:30]}…” jest dłuższy niż 200 znaków")
    return parts, errs


# ======================================================================================
# Metadane
# ======================================================================================
def is_junk(name: str) -> bool:
    n = name.casefold()
    return n in JUNK_FILES or n.startswith("~$") or n.startswith(".~lock") or n.startswith("._")


def is_link_stat(st) -> bool:
    """Dowiązanie symboliczne lub junction (ale NIE plik-zaślepka OneDrive)."""
    if stat.S_ISLNK(st.st_mode):
        return True
    if getattr(st, "st_file_attributes", 0) & _WIN_REPARSE_POINT:
        return getattr(st, "st_reparse_tag", 0) in (_TAG_SYMLINK, _TAG_MOUNT_POINT)
    return False


def is_online_only(st, name: str = "") -> bool:
    if name.startswith(".") and name.endswith(".icloud"):
        return True
    a = getattr(st, "st_file_attributes", 0)
    if a & (_WIN_OFFLINE | _WIN_RECALL_ON_OPEN | _WIN_RECALL_ON_DATA_ACCESS):
        return True
    return bool(getattr(st, "st_flags", 0) & _MAC_SF_DATALESS)


def is_atomic_dir(name: str) -> bool:
    n = name.casefold()
    return n in ATOMIC_DIR_NAMES or os.path.splitext(n)[1] in ATOMIC_DIR_EXT


def lstat(p):
    return os.lstat(lp(p))


def lexists(p) -> bool:
    try:
        os.lstat(lp(p))
        return True
    except FileNotFoundError:
        return False
    except OSError:
        return True  # istnieje, ale np. brak dostępu — traktuj jako zajęte


def isdir_nolink(p) -> bool:
    try:
        st = os.lstat(lp(p))
    except OSError:
        return False
    return stat.S_ISDIR(st.st_mode) and not is_link_stat(st)


def day(ns: int) -> str:
    try:
        return date.fromtimestamp(ns / 1e9).isoformat()
    except (OverflowError, OSError, ValueError):
        return "1970-01-01"


def walk_stats(path: str) -> dict:
    """Liczy pliki/bajty w poddrzewie wyłącznie z metadanych. Nie podąża za dowiązaniami."""
    files = size = online = locks = 0
    mt_min = mt_max = None
    stack = [path]
    while stack:
        d = stack.pop()
        try:
            with os.scandir(lp(d)) as it:
                entries = list(it)
        except OSError:
            continue
        for e in entries:
            try:
                st = e.stat(follow_symlinks=False)
            except OSError:
                continue
            if stat.S_ISDIR(st.st_mode) and not is_link_stat(st):
                if e.name.casefold() in SKIP_DIR_NAMES:
                    continue
                stack.append(os.path.join(d, e.name))
                continue
            if is_junk(e.name):
                if e.name.casefold() in LOCK_NAMES:
                    locks += 1
                continue
            if e.name.casefold() in LOCK_NAMES:
                locks += 1
            files += 1
            size += st.st_size
            if is_online_only(st, e.name):
                online += 1
            m = st.st_mtime_ns
            mt_min = m if mt_min is None or m < mt_min else mt_min
            mt_max = m if mt_max is None or m > mt_max else mt_max
    return {"pliki": files, "bajty": size, "online": online, "klodki": locks,
            "mt_min": mt_min, "mt_max": mt_max}


def fingerprint(p: str) -> dict:
    st = lstat(p)
    if stat.S_ISDIR(st.st_mode) and not is_link_stat(st):
        w = walk_stats(p)
        return {"folder": True, "pliki": w["pliki"], "bajty": w["bajty"]}
    return {"folder": False, "rozmiar": st.st_size, "mtime_ns": st.st_mtime_ns}


def same_fingerprint(a: dict | None, b: dict | None) -> bool:
    if not a or not b:
        return False
    if a.get("folder") != b.get("folder"):
        return False
    if a.get("folder"):
        return a.get("pliki") == b.get("pliki") and a.get("bajty") == b.get("bajty")
    return a.get("rozmiar") == b.get("rozmiar") and a.get("mtime_ns") == b.get("mtime_ns")


def nearest_existing(p: str) -> str:
    cur = os.path.abspath(p)
    while not lexists(cur):
        nxt = os.path.dirname(cur)
        if nxt == cur:
            break
        cur = nxt
    return cur


def device_of(p: str):
    try:
        return lstat(nearest_existing(p)).st_dev
    except OSError:
        return None


def free_bytes(p: str) -> int:
    try:
        return shutil.disk_usage(lp(nearest_existing(p))).free
    except OSError:
        return -1


# --- katalogi chmurowe -----------------------------------------------------------------
def cloud_roots() -> list[str]:
    roots = []
    for var in ("OneDrive", "OneDriveConsumer", "OneDriveCommercial"):
        v = os.environ.get(var)
        if v:
            roots.append(v)
    home = os.path.expanduser("~")
    for sub in ("Library/Mobile Documents", "Library/CloudStorage", "iCloud Drive",
                "Google Drive", "My Drive", "Dropbox"):
        roots.append(os.path.join(home, sub))
    return [r for r in roots if r]


def cloud_root_of(p: str, roots: list[str] | None = None) -> str | None:
    roots = cloud_roots() if roots is None else roots
    best = None
    for r in roots:
        if is_within(p, r) and (best is None or len(r) > len(best)):
            best = r
    if best and is_within(best, os.path.join(os.path.expanduser("~"), "Library/CloudStorage")):
        # każdy dostawca w CloudStorage to osobny korzeń
        rel = os.path.relpath(os.path.abspath(p), best).split(os.sep)
        if rel and rel[0] not in (".", ""):
            best = os.path.join(best, rel[0])
    return path_key(best) if best else None


# ======================================================================================
# Operacje modyfikujące (bez nadpisywania, bez usuwania)
# ======================================================================================
_rename_fn = None
_rename_kind = None


def _load_rename():
    global _rename_fn, _rename_kind
    if _rename_kind is not None:
        return
    _rename_kind = "fallback"
    if IS_WIN:
        _rename_kind = "win"
        return
    try:
        libc = ctypes.CDLL(ctypes.util.find_library("c") or None, use_errno=True)
        if IS_MAC and hasattr(libc, "renamex_np"):
            f = libc.renamex_np
            f.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
            f.restype = ctypes.c_int
            _rename_fn, _rename_kind = (lambda a, b: f(a, b, 0x00000004)), "renamex_np"  # RENAME_EXCL
        elif hasattr(libc, "renameat2"):
            f = libc.renameat2
            f.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
            f.restype = ctypes.c_int
            _rename_fn, _rename_kind = (lambda a, b: f(-100, a, -100, b, 1)), "renameat2"  # NOREPLACE
    except OSError:
        pass


def is_cross_device(e: OSError) -> bool:
    return e.errno == errno.EXDEV or getattr(e, "winerror", None) == 17


def is_locked(e: OSError) -> bool:
    return getattr(e, "winerror", None) in (5, 32, 33) or e.errno in (errno.EBUSY, errno.EACCES, errno.ETXTBSY)


def rename_noreplace(src: str, dst: str) -> None:
    """Atomowa zmiana nazwy, która NIGDY nie nadpisuje celu.

    Rzuca FileExistsError gdy cel istnieje, CrossDevice gdy inny wolumen.
    """
    _load_rename()
    try:
        if _rename_kind == "win":
            # MoveFileExW bez MOVEFILE_REPLACE_EXISTING / COPY_ALLOWED: błąd gdy cel istnieje
            os.rename(lp(src), lp(dst))
            return
        if _rename_fn is not None:
            r = _rename_fn(os.fsencode(src), os.fsencode(dst))
            if r == 0:
                return
            en = ctypes.get_errno()
            if en not in (errno.EINVAL, errno.ENOSYS, getattr(errno, "ENOTSUP", -1),
                          getattr(errno, "EOPNOTSUPP", -1)):
                raise OSError(en, os.strerror(en), src, None, dst)
        # Awaryjnie: sprawdzenie + rename (minimalne okno wyścigu — udokumentowane)
        if lexists(dst):
            raise FileExistsError(errno.EEXIST, "Cel już istnieje", dst)
        os.rename(src, dst)
    except FileExistsError:
        raise
    except OSError as e:
        if e.errno == errno.EEXIST or getattr(e, "winerror", None) in (80, 183):
            raise FileExistsError(errno.EEXIST, "Cel już istnieje", dst) from e
        if is_cross_device(e):
            raise CrossDevice(str(e)) from e
        if e.errno == errno.ENOTEMPTY:  # POSIX: cel to niepusty katalog
            raise FileExistsError(errno.EEXIST, "Cel już istnieje", dst) from e
        raise


def split_name(name: str, is_dir: bool) -> tuple[str, str]:
    if is_dir:
        return name, ""
    stem, ext = os.path.splitext(name)
    if not stem:  # np. ".bashrc"
        return name, ""
    return stem, ext


def unique_name(name: str, taken_keys: set, is_dir: bool, label: str = "") -> str:
    """Zwraca nazwę wolną wobec taken_keys: „nazwa (1).ext”, „nazwa (2).ext”…"""
    if name_key(name) not in taken_keys and not label:
        return name
    stem, ext = split_name(name, is_dir)
    i = 1
    while True:
        tag = f" ({label})" if label and i == 1 else (f" ({label} {i})" if label else f" ({i})")
        cand = f"{stem}{tag}{ext}"
        if name_key(cand) not in taken_keys:
            return cand
        i += 1


def dir_keys(d: str) -> set:
    try:
        with os.scandir(lp(d)) as it:
            return {name_key(e.name) for e in it}
    except OSError:
        return set()


def free_path(dst: str, is_dir: bool, label: str = "") -> str:
    """Pierwsza wolna ścieżka w katalogu docelowym (sprawdzana na dysku w tej chwili)."""
    d, n = os.path.split(dst)
    if not label and not lexists(dst):
        return dst
    return os.path.join(d, unique_name(n, dir_keys(d), is_dir, label))


def ensure_dir(d: str) -> list[str]:
    """Tworzy brakujące katalogi. Zwraca listę UTWORZONYCH (od najwyższego)."""
    missing = []
    cur = os.path.abspath(d)
    while not lexists(cur):
        missing.append(cur)
        nxt = os.path.dirname(cur)
        if nxt == cur:
            break
        cur = nxt
    if lexists(cur) and not isdir_nolink(cur):
        raise NotADirectoryError(f"Na ścieżce docelowej istnieje plik: {cur}")
    created = []
    for m in reversed(missing):
        os.mkdir(lp(m))
        created.append(m)
    return created


def with_retry(fn, tries: int = 4, delays=(0.5, 1.0, 2.0)):
    """Ponawia operację, gdy plik jest zablokowany przez inny program."""
    for i in range(tries):
        try:
            return fn()
        except (FileExistsError, CrossDevice):
            raise
        except OSError as e:
            if is_locked(e) and i < tries - 1:
                time.sleep(delays[min(i, len(delays) - 1)])
                continue
            raise


def copy_any(src: str, dst: str) -> None:
    """Kopiuje plik lub folder (z metadanymi). dst NIE może istnieć."""
    if isdir_nolink(src):
        shutil.copytree(lp(src), lp(dst), symlinks=True, copy_function=shutil.copy2)
    else:
        if lexists(dst):
            raise FileExistsError(errno.EEXIST, "Cel już istnieje", dst)
        shutil.copy2(lp(src), lp(dst), follow_symlinks=False)


def describe_error(e: BaseException) -> str:
    w = getattr(e, "winerror", None)
    base = f"{type(e).__name__}: {e}"
    if w in (32, 33):
        return "Plik jest otwarty/zablokowany przez inny program (" + base + ")"
    if w == 5 or getattr(e, "errno", None) == errno.EACCES:
        return "Brak uprawnień lub plik zablokowany (" + base + ")"
    return base
