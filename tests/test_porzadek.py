"""Testy bezpieczeństwa i pełnej pętli. Uruchom: python -m unittest discover -s tests -v"""
import json
import os
import re
import sys
import tempfile
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)

from porzadek import config, executor, fsutil, journal, planner, prompt_ai, sandbox, scanner, schemas, undo  # noqa: E402
from porzadek.schemas import parse_text, validate_plan  # noqa: E402


def snapshot(root):
    out = {}
    for d, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(d, f)
            out[os.path.relpath(p, root)] = os.path.getsize(p)
    return out


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        os.environ["PORZADEK_DANE"] = os.path.join(self.tmp.name, "dane")
        self.sb = sandbox.create()
        self.root = self.sb["katalog"]

    def tearDown(self):
        os.environ.pop("PORZADEK_DANE", None)
        self.tmp.cleanup()

    def compile(self, plan=None, unlocked=()):
        return planner.compile_plan(self.sb["skan"], plan or self.sb["plan"], set(unlocked))

    def row(self, k, rid):
        return next(r for r in k["wiersze"] if r["rid"] == rid)

    def card_id(self, path):
        return next(c["id"] for c in self.sb["skan"]["foldery"] if c["sciezka"] == path)


class TestPelnaPetla(Base):
    def test_wykonaj_i_cofnij_przywraca_identyczny_stan(self):
        before = snapshot(self.root)
        k = self.compile()
        self.assertTrue(k["ok"], k["bledy"])
        res = executor.execute(k, "h")
        self.assertEqual(res["status"], "ZAKONCZONA")
        self.assertEqual(res["statystyki"]["BLAD"], 0)
        self.assertNotEqual(snapshot(self.root), before)
        u = undo.undo(res["operacja_id"])
        self.assertEqual(u["status"], "COFNIETA")
        self.assertEqual(snapshot(self.root), before)

    def test_kolizje_nazw_dostaja_sufiks_i_nic_nie_jest_nadpisane(self):
        k = self.compile()
        kol = [r for r in k["wiersze"] if r["kolizja"]]
        self.assertGreaterEqual(len(kol), 2)
        self.assertTrue(all(" (1)" in r["do"] for r in kol))
        istniejacy = os.path.join(self.root, "PORZADEK", "90_WAZNE_DOKUMENTY", "Faktury", "2024", "faktura_2024_03.pdf")
        mt = os.path.getmtime(istniejacy)
        executor.execute(k, "h")
        self.assertEqual(os.path.getmtime(istniejacy), mt)

    def test_przywroc_stan_sprzed_cofa_kilka_operacji(self):
        before = snapshot(self.root)
        plan1 = json.loads(json.dumps(self.sb["plan"]))
        plan1["reguly"], plan1["domyslnie_dla_luznych"], plan1["wyjatki_plikow"] = [], "ZOSTAW", []
        r1 = executor.execute(self.compile(plan1), "h")
        time.sleep(1.1)
        r2 = executor.execute(self.compile(), "h")
        self.assertNotEqual(r1["operacja_id"], r2["operacja_id"])
        undo.restore_before(r1["operacja_id"])
        self.assertEqual(snapshot(self.root), before)


class TestBezpieczenstwo(Base):
    def test_rename_noreplace_nie_nadpisuje(self):
        a = os.path.join(self.tmp.name, "a.txt")
        b = os.path.join(self.tmp.name, "b.txt")
        with open(a, "w") as f:
            f.write("A")
        with open(b, "w") as f:
            f.write("B")
        with self.assertRaises(FileExistsError):
            fsutil.rename_noreplace(a, b)
        with open(b) as f:
            self.assertEqual(f.read(), "B")
        d1, d2 = os.path.join(self.tmp.name, "d1"), os.path.join(self.tmp.name, "d2")
        os.mkdir(d1)
        os.mkdir(d2)
        with self.assertRaises(FileExistsError):
            fsutil.rename_noreplace(d1, d2)  # POSIX rename zastąpiłby pusty katalog

    def test_klodka_blokuje_i_wymaga_odblokowania(self):
        plan = json.loads(json.dumps(self.sb["plan"]))
        zin = self.card_id("Zin_Projekt")
        for f in plan["foldery"]:
            if f["id"] == zin:
                f["decyzja"] = "ROZPAKUJ"
        k = self.compile(plan)
        self.assertEqual(self.row(k, zin)["status"], "ZABLOKOWANE")
        self.assertFalse(any(r["rid"].startswith(f"R:{zin}:") for r in k["wiersze"]))
        k2 = self.compile(plan, {zin})
        self.assertEqual(self.row(k2, zin)["status"], "ROZPAKUJ")

    def test_rozpakuj_wysokiej_ochrony_zablokowane(self):
        plan = json.loads(json.dumps(self.sb["plan"]))
        sesja = self.card_id("Sesja_2024-06_Plener")
        for f in plan["foldery"]:
            if f["id"] == sesja:
                f.pop("cel")
                f["decyzja"] = "ROZPAKUJ"
        self.assertEqual(self.row(self.compile(plan), sesja)["status"], "ZABLOKOWANE")

    def test_sprzeczne_decyzje_zagniezdzone(self):
        plan = json.loads(json.dumps(self.sb["plan"]))
        stare = self.card_id("stare_rzeczy")
        tel = self.card_id("stare_rzeczy/zdjecia_z_telefonu")
        for f in plan["foldery"]:
            if f["id"] == stare:
                f["decyzja"] = "PRZENIES_W_CALOSCI"
                f["cel"] = "99_ARCHIWUM/stare_rzeczy"
        k = self.compile(plan)
        self.assertEqual(self.row(k, stare)["status"], "BLAD")
        self.assertEqual(self.row(k, tel)["status"], "BLAD")

    def test_nieaktualny_plik_jest_pomijany(self):
        k = self.compile()
        r = next(x for x in k["wiersze"] if x["status"] == "OK" and x["typ"] == "plik")
        with open(fsutil.from_json(r["z"]), "a") as f:
            f.write("zmiana")
        res = executor.execute(k, "h")
        self.assertEqual(res["statystyki"]["NIEAKTUALNE"], 1)
        self.assertTrue(os.path.exists(fsutil.from_json(r["z"])))

    def test_cofanie_gdy_miejsce_zajete(self):
        k = self.compile()
        res = executor.execute(k, "h")
        r = next(x for x in k["wiersze"] if x["status"] == "OK" and x["typ"] == "plik")
        orig = fsutil.from_json(r["z"])
        with open(orig, "w") as f:
            f.write("nowy plik użytkownika")
        undo.undo(res["operacja_id"])
        with open(orig) as f:
            self.assertEqual(f.read(), "nowy plik użytkownika")
        stem, ext = os.path.splitext(orig)
        self.assertTrue(os.path.exists(f"{stem} (przywrócony){ext}"))

    def test_przenoszenie_miedzy_dyskami_bez_usuwania(self):
        k = self.compile()
        real = executor.rename_noreplace

        def fake(src, dst):
            if ".~porzadek_tmp_" not in src and "_ORYGINALY_PO_KOPII" not in dst and "PORZADEK" in dst \
                    and "_PUSTE_FOLDERY" not in dst:
                raise fsutil.CrossDevice("symulacja innego dysku")
            return real(src, dst)

        executor.rename_noreplace = fake
        try:
            before = snapshot(self.root)
            res = executor.execute(k, "h")
        finally:
            executor.rename_noreplace = real
        self.assertEqual(res["statystyki"]["BLAD"], 0)
        doc = journal.load(res["operacja_id"])
        kopie = [x for x in doc["kroki"] if x.get("metoda") == "KOPIA_MIEDZYDYSKOWA"]
        self.assertTrue(kopie)
        for x in kopie:
            self.assertTrue(os.path.exists(fsutil.from_json(x["oryginal_odlozony"])))
            self.assertTrue(os.path.exists(fsutil.from_json(x["do"])))
        undo.undo(res["operacja_id"])
        after = snapshot(self.root)
        for p, size in before.items():
            self.assertEqual(after.get(p), size, p)

    def test_odtwarzanie_po_przerwaniu(self):
        k = self.compile()
        ex = executor.Executor(k, "h")
        rows = ex.rows
        ex._one(rows[0])
        ex._one(rows[1])
        ex.j.w.close()  # „awaria”: brak finish()
        msgs = journal.recover_all()
        self.assertTrue(any("Odtworzono" in m for m in msgs))
        doc = journal.load(ex.op_id)
        self.assertEqual(doc["status"], "PRZERWANA")
        undo.undo(ex.op_id)
        for r in rows[:2]:
            self.assertTrue(os.path.exists(fsutil.from_json(r["z"])))


class TestWalidacja(Base):
    def errs(self, plan):
        return [e["komunikat"] for e in validate_plan(plan, self.sb["skan"]).bledy]

    def test_poprawny_plan(self):
        self.assertEqual(self.errs(self.sb["plan"]), [])

    def test_bledne_sciezki_i_literowki(self):
        plan = json.loads(json.dumps(self.sb["plan"]))
        plan["foldery"][0]["cel"] = "../poza/katalogiem"
        plan["foldery"][1]["decyzja"] = "ZOSTAWW"
        plan["foldery"][2]["cel"] = "C:/Windows/System32"
        plan["reguly"][0]["cel"] = "NIEZNANY/x"
        plan["reguly"][1]["gdy"]["regex"] = "(a+)+$"
        plan["wyjatki_plikow"].append({"id": "P9999", "decyzja": "PRZENIES", "cel": "00_INBOX"})
        plan["regluy"] = []
        e = " | ".join(self.errs(plan))
        for frag in ("wyjście poza", "Czy chodziło o „ZOSTAW”", "bezwzględną", "folderu głównego",
                     "zagnieżdżonymi", "P9999", "regluy"):
            self.assertIn(frag, e)

    def test_niezgodna_sciezka_z_id(self):
        plan = json.loads(json.dumps(self.sb["plan"]))
        plan["foldery"][0]["sciezka"] = "Inna_sciezka"
        self.assertTrue(any("nie zgadza się" in e for e in self.errs(plan)))

    def test_json_z_czatu(self):
        txt = "Oto plan:\n```json\n" + json.dumps(self.sb["plan"]) + "\n```\nPowodzenia!"
        plan, err = parse_text(txt)
        self.assertIsNone(err)
        self.assertEqual(plan["skan_id"], self.sb["skan"]["skan_id"])

    def test_nazwy_windows(self):
        for bad in ("CON/x", "a/b?.txt", "folder./x", " x"):
            _, errs = fsutil.validate_rel(bad)
            self.assertTrue(errs, bad)


class TestSkaner(Base):
    def test_heurystyki_i_zwijanie(self):
        c = {x["sciezka"]: x for x in self.sb["skan"]["foldery"]}
        self.assertEqual(c["Zin_Projekt"]["ochrona"], "KLODKA")
        self.assertIn("RAW_JPG", c["Sesja_2024-06_Plener"]["sygnaly"])
        self.assertIn("KOD", c["Strona_www"]["sygnaly"])
        self.assertNotIn("Sesja_2024-06_Plener/RAW", c)  # zwinięty
        self.assertIn("stare_rzeczy/zdjecia_z_telefonu", c)

    def test_skan_nie_wymienia_smieci_i_prywatnosc(self):
        names = [p["nazwa"] for p in self.sb["skan"]["luzne_pliki"]]
        self.assertNotIn("desktop.ini", names)
        s = json.loads(json.dumps(self.sb["skan"]))
        s["luzne_pliki"][0]["prywatny"] = True
        s["foldery"][0]["prywatny"] = True
        ai = scanner.export_for_ai(s)
        self.assertTrue(ai["luzne_pliki"][0]["nazwa"].startswith("[prywatny"))
        self.assertEqual(ai["foldery"][0]["przyklady"], [])


class TestStraznik(unittest.TestCase):
    """Pilnuje, by w kodzie nie pojawiły się wywołania mogące usunąć/nadpisać pliki użytkownika."""
    ALLOWED = {
        r"\bos\.remove\(": {"journal.py"},
        r"\bos\.unlink\(": set(),
        r"\.unlink\(": set(),
        r"\bshutil\.rmtree\(": set(),
        r"\bshutil\.move\(": set(),
        r"\bos\.replace\(": {"config.py"},
        r"\bos\.rmdir\(": {"undo.py"},
        r"\bos\.removedirs\(": set(),
    }

    def test_brak_niebezpiecznych_wywolan(self):
        pkg = os.path.join(ROOT, "porzadek")
        for n in os.listdir(pkg):
            if not n.endswith(".py"):
                continue
            with open(os.path.join(pkg, n), encoding="utf-8") as f:
                src = f.read()
            for pat, ok in self.ALLOWED.items():
                if re.search(pat, src):
                    self.assertIn(n, ok, f"{n}: niedozwolone wywołanie {pat}")


if __name__ == "__main__":
    unittest.main()


class TestSystemowe(unittest.TestCase):
    def test_rozpoznawanie_folderow_systemowych(self):
        root = os.path.abspath(os.sep)
        home = os.path.expanduser("~")
        self.assertTrue(fsutil.system_reason(os.path.join(root, "Program Files (x86)", "Steam")))
        self.assertTrue(fsutil.system_reason(os.path.join(root, "Windows")))
        self.assertTrue(fsutil.system_reason(os.path.join(root, "$SysReset")))
        self.assertTrue(fsutil.system_reason(os.path.join(home, "AppData", "Local")))
        self.assertIsNone(fsutil.system_reason(os.path.join(home, "Documents", "Studia")))
        self.assertIsNone(fsutil.system_reason(os.path.join(root, "Dane", "Zdjecia")))
        if fsutil.IS_MAC:
            self.assertIsNone(fsutil.system_reason("/Volumes/Dysk/Zdjecia"))
        self.assertTrue(fsutil.known_folder_reason(os.path.join(home, "Documents")))
        self.assertIsNone(fsutil.known_folder_reason(os.path.join(home, "Documents", "Studia")))

    def test_nakladajace_sie_korzenie_odrzucone(self):
        with tempfile.TemporaryDirectory() as t:
            sub = os.path.join(t, "a")
            os.mkdir(sub)
            with self.assertRaises(ValueError):
                scanner.check_roots([t, sub])

    def test_limit_wizytowek_najpierw_plytkie(self):
        with tempfile.TemporaryDirectory() as t:
            os.environ["PORZADEK_DANE"] = os.path.join(t, "dane")
            try:
                for i in range(3):
                    d = os.path.join(t, "src", f"k{i}")
                    for j in range(5):
                        os.makedirs(os.path.join(d, f"g{j}", "a", "b"))
                        open(os.path.join(d, f"g{j}", "a", "b", "x.txt"), "w").close()
                cfg = config.load()
                cfg["limity"]["max_folderow"] = 20
                s = scanner.scan([{"sciezka": os.path.join(t, "src")}], os.path.join(t, "cel"), cfg)
                self.assertEqual(len(s["foldery"]), 20)
                gl = [c["gl"] for c in s["foldery"]]
                self.assertEqual(gl.count(1), 3)   # wszystkie korzenie poziomu 1
                self.assertEqual(gl.count(2), 15)  # i cały poziom 2, zanim zacznie się 3
            finally:
                os.environ.pop("PORZADEK_DANE", None)


class TestRazem(Base):
    def test_repo_z_githuba_bez_git_jest_chronione(self):
        c = {x["sciezka"]: x for x in self.sb["skan"]["foldery"]}
        self.assertIn("KOD", c["narzedzie-main"]["sygnaly"])
        self.assertEqual(c["narzedzie-main"]["ochrona"], "WYSOKA")
        plan = json.loads(json.dumps(self.sb["plan"]))
        for f in plan["foldery"]:
            if f["sciezka"] == "narzedzie-main":
                f.pop("cel")
                f["decyzja"] = "ROZPAKUJ"
        k = self.compile(plan)
        self.assertEqual(self.row(k, c["narzedzie-main"]["id"])["status"], "ZABLOKOWANE")

    def test_plik_towarzyszacy_idzie_za_glownym(self):
        k = self.compile()
        wav = next(r for r in k["wiersze"] if r["z"].endswith("proba_wokalu.wav"))
        asd = next(r for r in k["wiersze"] if r["z"].endswith("proba_wokalu.wav.asd"))
        self.assertIn("50_TWORCZOSC/Nagrania", wav["do"])
        self.assertEqual(os.path.dirname(asd["do"]), os.path.dirname(wav["do"]))
        self.assertIn("razem z", asd["zrodlo_decyzji"])


class TestStruktura(Base):
    def test_migracja_starej_struktury(self):
        config.write_json_atomic(config.sub("konfiguracja.json"), {"struktura": config.OLD_STRUKTURA})
        self.assertEqual(config.load()["struktura"], config.DEFAULT_STRUKTURA)
        wlasna = ["00_INBOX", "MOJE", "_DO_PRZEJRZENIA"]
        config.write_json_atomic(config.sub("konfiguracja.json"), {"struktura": wlasna})
        self.assertEqual(config.load()["struktura"], wlasna)

    def test_stary_skan_przyjmuje_nowe_foldery(self):
        skan = json.loads(json.dumps(self.sb["skan"]))
        skan["struktura"] = list(config.OLD_STRUKTURA)
        plan = json.loads(json.dumps(self.sb["plan"]))
        plan["foldery"][0]["cel"] = "60_ADMIN_PRYWATNE/stara_nazwa"   # stara nazwa ze skanu — dalej OK
        rep = schemas.validate_plan(plan, skan)
        self.assertEqual(rep.bledy, [])

    def test_kod_do_usuniecia_ostrzega_i_stare_wykryte(self):
        c = {x["sciezka"]: x for x in self.sb["skan"]["foldery"]}
        self.assertIn("STARE", c["stare_rzeczy/zdjecia_z_telefonu"]["sygnaly"])
        plan = json.loads(json.dumps(self.sb["plan"]))
        for f in plan["foldery"]:
            if f["sciezka"] == "narzedzie-main":
                f["cel"] = "98_STARE_DO_USUNIECIA/narzedzie-main"
        rep = schemas.validate_plan(plan, self.sb["skan"])
        self.assertEqual(rep.bledy, [])
        self.assertTrue(any("98_STARE_DO_USUNIECIA" in str(w) for w in rep.ostrzezenia))

    def test_prompt_opisuje_foldery(self):
        t = prompt_ai.build(config.DEFAULT_STRUKTURA)
        self.assertIn("30_APLIKACJE — ", t)
        self.assertIn("NIC nie usuwa", t)
