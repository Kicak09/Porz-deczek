import XCTest
@testable import PorzadekCore

final class CoreTests: XCTestCase {
    var tmp: URL!
    var root: URL!
    var data: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("porz-" + UUID().uuidString)
        root = tmp.appendingPathComponent("Na moim iPhonie")
        data = tmp.appendingPathComponent("dane")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Sandbox.create(at: root)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: tmp) }

    func tree() -> [String] {
        let fm = FileManager.default
        var out: [String] = []
        let base = root.standardizedFileURL.path
        if let en = fm.enumerator(atPath: base) {
            for case let p as String in en {
                var d: ObjCBool = false
                fm.fileExists(atPath: base + "/" + p, isDirectory: &d)
                if !d.boolValue { out.append(p) }
            }
        }
        return out.sorted()
    }

    func scanAndCompile(_ plan: Plan? = nil, overrides: [String: Override] = [:]) -> (Scan, Plan, Compiled, FS) {
        let s = Scanner(root: root, rootName: "Na moim iPhonie").scan()
        let p = plan ?? AutoPlanner.plan(for: s)
        let fs = FS(root: root)
        return (s, p, Compiler.compile(scan: s, plan: p, fs: fs, overrides: overrides), fs)
    }

    func dst(_ c: Compiled, _ name: String) -> String? {
        c.ops.first { Util.base($0.src) == name }?.dst
    }

    func testScanBasics() {
        let s = Scanner(root: root, rootName: "Na moim iPhonie").scan()
        XCTAssertEqual(s.system, "ios")
        XCTAssertTrue(s.luzne_pliki.contains { $0.nazwa == "IMG_1234.HEIC" })
        let byPath = Dictionary(uniqueKeysWithValues: s.foldery.map { ($0.sciezka, $0) })
        XCTAssertTrue(byPath["projekt-main"]!.sygnaly.contains("KOD"))
        XCTAssertEqual(byPath["projekt-main"]!.ochrona, "WYSOKA")
        XCTAssertNil(byPath["projekt-main/src"], "wnętrze chronionego folderu zwinięte")
        XCTAssertTrue(byPath["GarageBand"]!.sygnaly.contains("APLIKACJA"))
        XCTAssertEqual(byPath["Nie ruszać"]!.ochrona, "KLODKA")
        XCTAssertTrue(byPath["Pobrane/Wakacje_Chorwacja"]!.sygnaly.contains("SESJA_ZDJEC"))
        // paczka .band liczona jako plik, nie folder
        XCTAssertNil(byPath["GarageBand/Moja piosenka.band"])
    }

    func testAutoPlanFullLoopAndUndo() throws {
        let before = tree()
        let (_, _, c, fs) = scanAndCompile()
        XCTAssertEqual(c.bledy, [])
        XCTAssertEqual(dst(c, "faktura_2024_03.pdf"), "90_WAZNE_DOKUMENTY/Dokumenty/faktura_2024_03.pdf")
        XCTAssertEqual(dst(c, "HASLA-KLUCZA.txt"), "90_WAZNE_DOKUMENTY/Klucze_i_hasla/HASLA-KLUCZA.txt")
        XCTAssertEqual(dst(c, "Wykład 3 - statystyka.pdf"), "10_STUDIA/Wykład 3 - statystyka.pdf")
        XCTAssertEqual(dst(c, "scenariusz_warsztatu_asertywnosc.docx"), "20_WARSZTATY/scenariusz_warsztatu_asertywnosc.docx")
        XCTAssertEqual(dst(c, "uchwyt_na_sluchawki.stl"), "40_PROJEKTY/Druk_3D/uchwyt_na_sluchawki.stl")
        XCTAssertEqual(dst(c, "IMG_1234.HEIC"), "80_FOTOGRAFIA/2025/IMG_1234.HEIC")
        XCTAssertEqual(dst(c, "IMG_1234.MOV"), "80_FOTOGRAFIA/2025/IMG_1234.MOV", "zdjęcie na żywo razem")
        XCTAssertEqual(dst(c, "IMG_1234.AAE"), "80_FOTOGRAFIA/2025/IMG_1234.AAE", "edycja razem ze zdjęciem")
        XCTAssertEqual(dst(c, "proba_wokalu.wav.asd"), "50_TWORCZOSC/Muzyka/proba_wokalu.wav.asd")
        XCTAssertEqual(dst(c, "Zrzut ekranu 2025-01-10.png"), "80_FOTOGRAFIA/Zrzuty_ekranu/2025/Zrzut ekranu 2025-01-10.png")
        XCTAssertEqual(dst(c, "stary_instalator.exe"), "98_STARE_DO_USUNIECIA/Instalatory/stary_instalator.exe")
        XCTAssertEqual(dst(c, "notatka bez kategorii.txt"), "00_INBOX/notatka bez kategorii.txt")
        XCTAssertEqual(dst(c, "projekt-main"), "30_APLIKACJE/projekt-main")
        XCTAssertEqual(dst(c, "Wakacje_Chorwacja"), "80_FOTOGRAFIA/2024/Wakacje_Chorwacja")
        XCTAssertEqual(dst(c, "umowa_najmu.pdf"), "90_WAZNE_DOKUMENTY/Dokumenty/umowa_najmu.pdf")
        XCTAssertNil(dst(c, "GarageBand"), "folder aplikacji zostaje")
        XCTAssertNil(dst(c, "Nie ruszać"), "kłódka zostaje")

        let h = History(dataDir: data)
        let s = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r1", rootName: "test", opis: "auto")
        XCTAssertEqual(s.bledy, [])
        XCTAssertTrue(s.przeniesiono >= 15)
        let after = tree()
        XCTAssertTrue(after.contains("30_APLIKACJE/projekt-main/src/app.py"))
        XCTAssertTrue(after.contains("GarageBand/Moja piosenka.band/projectData"))
        XCTAssertTrue(after.contains("_DO_PRZEJRZENIA/_PUSTE_FOLDERY/Pobrane/") == false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Pobrane").path), "pusty folder odłożony")
        XCTAssertEqual(before.count, after.count, "nic nie zginęło")

        let r = try Undo.undo(s.id, fs: fs, history: h)
        XCTAssertEqual(tree(), before, "cofnięcie przywraca dokładnie stan sprzed")
        XCTAssertTrue(r.uwagi.isEmpty, "\(r.uwagi)")
        XCTAssertFalse(fs.exists("80_FOTOGRAFIA"), "puste foldery aplikacji usunięte przy cofaniu")
        XCTAssertTrue(h.list().first!.cofnieto)
    }

    func testNoOverwriteCollision() throws {
        try FileManager.default.createDirectory(at: root.appendingPathComponent("90_WAZNE_DOKUMENTY/Dokumenty"), withIntermediateDirectories: true)
        try Data("inny".utf8).write(to: root.appendingPathComponent("90_WAZNE_DOKUMENTY/Dokumenty/faktura_2024_03.pdf"))
        let (_, _, c, fs) = scanAndCompile()
        XCTAssertEqual(dst(c, "faktura_2024_03.pdf"), "90_WAZNE_DOKUMENTY/Dokumenty/faktura_2024_03 (1).pdf")
        let h = History(dataDir: data)
        let s = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r1", rootName: "t", opis: "x")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("90_WAZNE_DOKUMENTY/Dokumenty/faktura_2024_03.pdf"), encoding: .utf8), "inny")
        _ = try Undo.undo(s.id, fs: fs, history: h)
        XCTAssertTrue(fs.exists("faktura_2024_03.pdf"))
        XCTAssertTrue(fs.exists("90_WAZNE_DOKUMENTY/Dokumenty/faktura_2024_03.pdf"), "cudzy plik nietknięty")
    }

    func testUndoWhenOriginalPlaceTaken() throws {
        let (_, _, c, fs) = scanAndCompile()
        let h = History(dataDir: data)
        let s = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r1", rootName: "t", opis: "x")
        try Data("nowy".utf8).write(to: root.appendingPathComponent("faktura_2024_03.pdf"))
        let r = try Undo.undo(s.id, fs: fs, history: h)
        XCTAssertTrue(fs.exists("faktura_2024_03 (przywrócony).pdf"))
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("faktura_2024_03.pdf"), encoding: .utf8), "nowy")
        XCTAssertFalse(r.uwagi.isEmpty)
    }

    func testBlocksAndUnlock() throws {
        let s = Scanner(root: root, rootName: "x").scan()
        let byPath = Dictionary(uniqueKeysWithValues: s.foldery.map { ($0.sciezka, $0) })
        var p = Plan(skan_id: s.skan_id)
        p.foldery = [
            FolderDecision(id: byPath["GarageBand"]!.id, decyzja: "PRZENIES_W_CALOSCI", cel: "50_TWORCZOSC/GB"),
            FolderDecision(id: byPath["Nie ruszać"]!.id, decyzja: "PRZENIES_W_CALOSCI", cel: "99_ARCHIWUM/NR"),
            FolderDecision(id: byPath["projekt-main"]!.id, decyzja: "ROZPAKUJ"),
        ]
        let fs = FS(root: root)
        let c = Compiler.compile(scan: s, plan: p, fs: fs)
        XCTAssertEqual(c.ops.filter { $0.status == .zablokowane }.count, 3)
        XCTAssertTrue(c.wykonywalne.isEmpty)
        let c2 = Compiler.compile(scan: s, plan: p, fs: fs, overrides: [byPath["Nie ruszać"]!.id: Override(odblokuj: true)])
        XCTAssertEqual(c2.wykonywalne.map(\.src), ["Nie ruszać"])
    }

    func testValidatorAndParse() throws {
        let s = Scanner(root: root, rootName: "x").scan()
        let txt = """
        Oto plan:
        ```json
        {"format":"porzadek.plan","wersja":1,"skan_id":"\(s.skan_id)","foldery":[{"id":"F9999","decyzja":"ZOSTAW"}],
         "reguly":[{"id":"R1","gdy":{"rozszerzenia":["pdf"]},"cel":"../etc"},{"id":"R2","gdy":{"slowa":["x"]},"cel":"10_STDIA/x"}],
         "domyslnie_dla_luznych":"ZOSTAW","wyjatki_plikow":[],"folder":1}
        ```
        """
        let (p, raw) = try Validator.parse(txt)
        let rep = Validator.validate(p, raw: raw, scan: s)
        let all = rep.bledy.joined(separator: "\n")
        XCTAssertTrue(all.contains("F9999"))
        XCTAssertTrue(all.contains(".."))
        XCTAssertTrue(all.contains("10_STUDIA"), "podpowiedź literówki")
        XCTAssertTrue(all.contains("„folder”"))
        XCTAssertThrowsError(try Validator.parse("to nie json"))
    }

    func testHashAndStaleness() throws {
        let (_, _, c, fs) = scanAndCompile()
        let h = History(dataDir: data)
        XCTAssertThrowsError(try Executor.execute(c, expectedHash: "inny", fs: fs, history: h, rootKey: "r", rootName: "t", opis: "x"))
        try Data("zmieniony plik o innej długości".utf8).write(to: root.appendingPathComponent("faktura_2024_03.pdf"))
        let s = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r", rootName: "t", opis: "x")
        XCTAssertTrue(fs.exists("faktura_2024_03.pdf"), "zmieniony plik pominięty")
        XCTAssertTrue(s.bledy.contains { $0.contains("faktura") })
    }

    func testRestoreBeforeUndoesLaterOps() throws {
        let before = tree()
        let (_, _, c, fs) = scanAndCompile()
        let h = History(dataDir: data)
        let s1 = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r", rootName: "t", opis: "1")
        Thread.sleep(forTimeInterval: 1.1)
        // druga operacja: przenieś INBOX dalej
        let (_, _, c2, _) = scanAndCompile({ () -> Plan in
            let s = Scanner(root: root, rootName: "x").scan()
            var p = Plan(skan_id: s.skan_id); p.domyslnie_dla_luznych = "99_ARCHIWUM"; return p }())
        _ = c2
        let s2scan = Scanner(root: root, rootName: "x").scan()
        try Data("nowy".utf8).write(to: root.appendingPathComponent("nowy.txt"))
        var p2 = Plan(skan_id: s2scan.skan_id); p2.domyslnie_dla_luznych = "99_ARCHIWUM"
        let s2scanB = Scanner(root: root, rootName: "x").scan()
        p2.skan_id = s2scanB.skan_id
        let cc = Compiler.compile(scan: s2scanB, plan: p2, fs: fs)
        let s2 = try Executor.execute(cc, expectedHash: cc.hash, fs: fs, history: h, rootKey: "r", rootName: "t", opis: "2")
        XCTAssertTrue(fs.exists("99_ARCHIWUM/nowy.txt"))
        XCTAssertTrue(s2.id > s1.id)
        _ = try Undo.restoreBefore(s1.id, fs: fs, history: h, rootKey: "r")
        XCTAssertEqual(tree(), (before + ["nowy.txt"]).sorted())
    }

    func testSourceGuard() throws {
        // Jedyne miejsca zmieniające pliki: FS.swift. Usuwanie tylko pustych folderów.
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/PorzadekCore")
        let names = try FileManager.default.contentsOfDirectory(atPath: src.path).filter { $0.hasSuffix(".swift") }
        for n in names {
            let t = try String(contentsOf: src.appendingPathComponent(n), encoding: .utf8)
            for bad in ["removeItem", "moveItem", "replaceItem", "trashItem", "copyItem", "unlink(", "rename("] where t.contains(bad) {
                if n == "FS.swift" && (bad == "removeItem" || bad == "moveItem" || bad == "copyItem") { continue }
                XCTFail("\(n) używa \(bad)")
            }
            if n == "FS.swift" {
                XCTAssertEqual(t.components(separatedBy: "removeItem").count - 1, 1)
                XCTAssertTrue(t.contains("guard isEmptyDir(rel) else { return false }"))
            }
        }
    }

    func testPromptAndExport() throws {
        let t = Prompt.build(Util.structureDefault)
        XCTAssertTrue(t.contains("30_APLIKACJE — "))
        let s = Scanner(root: root, rootName: "x").scan()
        let d = try Scanner.exportJSON(s)
        let back = try JSONDecoder().decode(Scan.self, from: d)
        XCTAssertEqual(back, s)
        XCTAssertTrue(String(decoding: d, as: UTF8.self).contains("\"skan_id\""))
    }
}
