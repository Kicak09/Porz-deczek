"""Tryb Piaskownicy: sztuczny zestaw testowy (puste atrapy) + skan + przykładowy plan.json."""
from __future__ import annotations

import os
import time
from datetime import datetime

from . import config, scanner

DAY = 86400


def _ts(s: str) -> float:
    return datetime.strptime(s, "%Y-%m-%d %H:%M").timestamp()


def _touch(path: str, when: str):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "x", encoding="utf-8"):
        pass  # pusta atrapa (aplikacja tworzy ją we WŁASNYM katalogu piaskownicy)
    t = _ts(when)
    os.utime(path, (t, t))


POBRANE = [
    ("faktura_2024_03.pdf", "2024-03-12 10:00"), ("Faktura-VAT-2025-01.pdf", "2025-01-08 09:30"),
    ("rachunek_prad_luty.pdf", "2025-02-20 18:00"), ("skan.pdf", "2025-05-02 12:00"),
    ("Kahneman_Pulapki_myslenia.epub", "2023-11-02 21:00"), ("Sontag_O_fotografii.pdf", "2022-04-01 20:00"),
    ("wyklad_07_socjologia.pdf", "2024-11-20 08:00"), ("notatki_kolokwium.docx", "2024-12-01 22:00"),
    ("warsztat_kreatywne_pisanie_program.docx", "2025-03-03 11:00"),
    ("IMG_20240612_101533.jpg", "2024-06-12 10:15"), ("IMG_20240612_101601.jpg", "2024-06-12 10:16"),
    ("Screenshot 2025-02-11.png", "2025-02-11 14:00"), ("setup_DaVinci.exe", "2024-09-01 12:00"),
    ("Zoom_installer.dmg", "2023-05-01 12:00"), ("materialy_warsztat_foto.zip", "2024-08-15 13:00"),
    ("umowa_najmu_2024.pdf", "2024-01-03 15:00"), ("cos_dziwnego.xyz", "2021-07-07 07:07"),
    ("Łódź_mapa_spaceru.pdf", "2025-04-10 10:10"), ("desktop.ini", "2024-01-01 00:00"),
    ("proba_wokalu.wav", "2024-03-01 18:00"), ("proba_wokalu.wav.asd", "2024-03-01 18:01"),
    ("uchwyt_na_sluchawki.stl", "2025-01-20 20:00"),
]
PULPIT = [
    ("skan.pdf", "2025-06-01 09:00"), ("Nowy dokument tekstowy.txt", "2025-01-01 10:00"),
    ("pomysly_na_zin.md", "2025-02-02 22:22"), ("prezentacja_warsztat_foto.pptx", "2024-10-10 10:10"),
    ("DSC_0412.jpg", "2023-09-09 18:00"), ("bilet_pociag.pdf", "2025-03-30 06:00"),
]


def create() -> dict:
    sid = time.strftime("%Y-%m-%d_%H-%M-%S")
    root = os.path.join(config.sub("piaskownica"), sid)
    src = os.path.join(root, "zrodla")
    cel = os.path.join(root, "PORZADEK")
    for n, w in POBRANE:
        _touch(os.path.join(src, "Pobrane", n), w)
    for n, w in PULPIT:
        _touch(os.path.join(src, "Pulpit", n), w)
    dok = os.path.join(src, "Dokumenty")
    # 1) uporządkowana sesja foto RAW/JPG z jednego dnia
    for i in range(1, 9):
        _touch(os.path.join(dok, "Sesja_2024-06_Plener", "RAW", f"IMG_{4500 + i}.CR3"), f"2024-06-15 1{i % 10}:00")
        _touch(os.path.join(dok, "Sesja_2024-06_Plener", "JPG", f"IMG_{4500 + i}.jpg"), f"2024-06-15 1{i % 10}:05")
    # 2) folder z kłódką
    _touch(os.path.join(dok, "Zin_Projekt", "_NIE_RUSZAJ.txt"), "2025-01-01 10:00")
    _touch(os.path.join(dok, "Zin_Projekt", "okladka.psd"), "2025-01-05 10:00")
    _touch(os.path.join(dok, "Zin_Projekt", "teksty", "wstep.docx"), "2025-01-06 10:00")
    # 3) projekt kodu (wykrywany po package.json)
    _touch(os.path.join(dok, "Strona_www", "package.json"), "2024-02-01 10:00")
    _touch(os.path.join(dok, "Strona_www", "src", "index.html"), "2024-02-02 10:00")
    # 3b) repozytorium pobrane jako ZIP z GitHuba (bez .git!)
    for n in ("README.md", "LICENSE", "src/app.py", "src/util.py"):
        _touch(os.path.join(dok, "narzedzie-main", *n.split("/")), "2024-05-05 10:00")
    # 4) zwykły, ładny folder przedmiotu
    for n in ("wyklad_01.pdf", "wyklad_02.pdf", "projekt_zaliczeniowy.docx"):
        _touch(os.path.join(dok, "Semestr_3_Antropologia", n), "2024-10-15 10:00")
    # 5) prawdziwy bałagan do ROZPAKUJ
    for n, w in [("lista_lektur.docx", "2023-02-01 10:00"), ("faktura_internet_2023.pdf", "2023-03-01 10:00"),
                 ("Barthes_Swiatlo_obrazu.pdf", "2022-02-02 10:00"), ("plan_warsztatu_ruch.docx", "2023-05-05 10:00"),
                 ("stare_cv.docx", "2021-01-01 10:00")]:
        _touch(os.path.join(dok, "stare_rzeczy", n), w)
    for i in range(1, 5):
        _touch(os.path.join(dok, "stare_rzeczy", "zdjecia_z_telefonu", f"PXL_2022070{i}_1200.jpg"), f"2022-07-0{i} 12:00")
    _touch(os.path.join(dok, "stare_rzeczy", "inne", "cos.txt"), "2022-01-01 10:00")
    # 6) istniejący plik w celu → kolizja nazw
    _touch(os.path.join(cel, "90_WAZNE_DOKUMENTY", "Faktury", "2024", "faktura_2024_03.pdf"), "2024-03-12 10:00")

    cfg = config.load()
    roots = [{"sciezka": os.path.join(src, "Pobrane"), "rola": "balagan"},
             {"sciezka": os.path.join(src, "Pulpit"), "rola": "balagan"},
             {"sciezka": dok, "rola": "zwykly"}]
    skan = scanner.scan(roots, cel, cfg)
    scanner.save(skan)
    plan = example_plan(skan)
    pp = os.path.join(config.sub("plany"), f"plan_piaskownica_{skan['skan_id']}.json")
    config.write_json_atomic(pp, plan)
    return {"katalog": root, "skan": skan, "plan": plan, "plan_plik": pp}


def example_plan(skan: dict) -> dict:
    ids = {c["sciezka"]: c["id"] for c in skan["foldery"]}

    def f(path, dec, cel=None, why=None):
        d = {"id": ids[path], "sciezka": path, "decyzja": dec}
        if cel:
            d["cel"] = cel
        if why:
            d["uzasadnienie"] = why
        return d

    k = {r["sciezka"].rstrip("/").split("/")[-1]: r["id"] for r in skan["korzenie"]}
    umowa = next((p["id"] for p in skan["luzne_pliki"] if p["nazwa"].startswith("umowa_najmu")), None)
    plan = {
        "format": "porzadek.plan", "wersja": 1, "skan_id": skan["skan_id"],
        "opis": "Przykładowy plan piaskownicy",
        "foldery": [
            f("Sesja_2024-06_Plener", "PRZENIES_W_CALOSCI", "80_FOTOGRAFIA/2024/2024-06_Plener",
              "Sesja RAW/JPG z jednego dnia"),
            f("Zin_Projekt", "ZOSTAW", why="Plik-kłódka"),
            f("Strona_www", "PRZENIES_W_CALOSCI", "30_APLIKACJE/Strona_www", "Projekt kodu"),
            f("narzedzie-main", "PRZENIES_W_CALOSCI", "30_APLIKACJE/narzedzie-main",
              "Repozytorium z GitHuba (ZIP) — tylko w całości"),
            f("Semestr_3_Antropologia", "PRZENIES_W_CALOSCI", "10_STUDIA/Semestr_3/Antropologia"),
            f("stare_rzeczy", "ROZPAKUJ", why="Mieszanina luźnych plików"),
            f("stare_rzeczy/zdjecia_z_telefonu", "PRZENIES_W_CALOSCI", "80_FOTOGRAFIA/Telefon/2022-07"),
        ],
        "reguly": [
            {"id": "R1", "nazwa": "Faktury i rachunki",
             "gdy": {"rozszerzenia": [".pdf"], "slowa": ["faktura", "rachunek"]},
             "cel": "90_WAZNE_DOKUMENTY/Faktury/{rok}"},
            {"id": "R2", "nazwa": "Skany", "gdy": {"slowa": ["skan"]}, "cel": "90_WAZNE_DOKUMENTY/Skany"},
            {"id": "R3", "nazwa": "E-booki", "gdy": {"rozszerzenia": [".epub", ".mobi"]},
             "cel": "70_BIBLIOTEKA/_Nowe"},
            {"id": "R4", "nazwa": "Literatura PDF (autor_tytuł)",
             "gdy": {"rozszerzenia": [".pdf"], "regex": "^[A-ZŁŚŻ][a-ząćęłńóśźż]+_[A-ZŁŚŻ]"},
             "cel": "70_BIBLIOTEKA/_Nowe"},
            {"id": "R5", "nazwa": "Studia", "gdy": {"slowa": ["wyklad", "kolokwium", "lektur"]},
             "cel": "10_STUDIA/_Luzne"},
            {"id": "R6", "nazwa": "Warsztaty", "gdy": {"slowa": ["warsztat"]}, "cel": "20_WARSZTATY/_Luzne/{rok}"},
            {"id": "R7", "nazwa": "Zdjęcia luzem", "gdy": {"rozszerzenia": [".jpg", ".jpeg", ".heic", ".png"]},
             "cel": "80_FOTOGRAFIA/_Luzne/{rok}"},
            {"id": "R9", "nazwa": "Nagrania", "gdy": {"rozszerzenia": [".wav"]}, "cel": "50_TWORCZOSC/Nagrania"},
            {"id": "R10", "nazwa": "Druk 3D", "gdy": {"rozszerzenia": [".stl", ".3mf", ".gcode"]},
             "cel": "40_PROJEKTY/Druk_3D"},
            {"id": "R8", "nazwa": "Stare instalatory", "gdy": {"rozszerzenia": [".exe", ".msi", ".dmg", ".pkg"]},
             "cel": "98_STARE_DO_USUNIECIA/Instalatory"},
        ],
        "domyslnie_dla_luznych": "00_INBOX/{zrodlo}",
        "wyjatki_plikow": [],
    }
    if umowa:
        plan["wyjatki_plikow"].append({"id": umowa, "decyzja": "PRZENIES", "cel": "90_WAZNE_DOKUMENTY/Umowy",
                                       "uzasadnienie": "Umowa — dokument prywatny"})
    return plan
