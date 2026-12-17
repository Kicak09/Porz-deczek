import XCTest
@testable import PorzadekCore

final class RenameTests: XCTestCase {
    var root: URL!, data: URL!
    override func setUpWithError() throws {
        let t = FileManager.default.temporaryDirectory.appendingPathComponent("ren-" + UUID().uuidString)
        root = t.appendingPathComponent("pliki"); data = t.appendingPathComponent("dane")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }

    func touch(_ rel: String) throws {
        let u = root.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: u)
    }
    func tree() -> [String] {
        let e = FileManager.default.enumerator(atPath: root.path)!
        return (e.allObjects as! [String]).filter { !FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path + "/.") }
            .filter { var d: ObjCBool = false; FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path, isDirectory: &d); return !d.boolValue }
            .map { $0.precomposedStringWithCanonicalMapping }.sorted()
    }
    func compile(_ p: Profile, _ ovs: [String: Override] = [:]) -> (Scan, Plan, Compiled) {
        let s = Scanner(root: root, rootName: "t", struktura: p.struktura).scan()
        let plan = AutoPlanner.plan(for: s, profile: p)
        return (s, plan, Compiler.compile(scan: s, plan: plan, fs: FS(root: root), overrides: ovs))
    }
    func id(_ s: Scan, _ name: String) -> String { s.luzne_pliki.first { $0.nazwa == name }!.id }

    /// Zgłoszenie z iPhone'a: foldery użytkownika z końcową spacją („Śpiewy ”, „Rozwój ”) blokowały cały plan.
    func testFoldersWithTrailingSpaceAreValidTargets() throws {
        try touch("Śpiewy /Kolędy/kolęda 1.pdf")
        try touch("Śpiewy /Kolędy/kolęda 2.pdf")
        try touch("Rozwój /notatki rozwój osobisty.txt")
        try touch("Wakacje./a.jpg")
        try touch("kolęda 3.pdf")
        let (_, _, c) = compile(.studentBezNumerow)
        XCTAssertEqual(c.bledy, [])
        XCTAssertEqual(c.ops.filter { $0.status == .blad }.map(\.powod), [])
        XCTAssertEqual(c.ops.first { $0.src == "kolęda 3.pdf" }?.dst, "Śpiewy /Kolędy/kolęda 3.pdf")
        XCTAssertNil(Util.relProblem("Śpiewy /Kolędy"))
        XCTAssertNotNil(Util.relProblem("../x"))
        XCTAssertNotNil(Util.relProblem("a//b"))
    }

    func testRenameInPlaceWithCompanionAndUndo() throws {
        try touch("IMG_1234.HEIC"); try touch("IMG_1234.AAE"); try touch("dokument bez nazwy.pdf")
        let before = tree()
        var (s, _, _) = compile(.studentBezNumerow)
        // Najpierw: wszystko zostaje (pusty profil-plan nie ma tu nic do roboty poza zdjęciem) — zmieniamy nazwy.
        let ovs = [id(s, "IMG_1234.HEIC"): Override(zostaw: false, nazwa: "Plaża w Splicie.HEIC"),
                   id(s, "dokument bez nazwy.pdf"): Override(cel: "Do posortowania", nazwa: "Umowa najmu.pdf")]
        let c: Compiled; (s, _, c) = compile(.studentBezNumerow, ovs)
        XCTAssertEqual(c.bledy, [])
        let heic = c.ops.first { $0.src == "IMG_1234.HEIC" }!, aae = c.ops.first { $0.src == "IMG_1234.AAE" }!
        XCTAssertEqual(Util.base(heic.dst ?? ""), "Plaża w Splicie.HEIC")
        XCTAssertEqual(Util.base(aae.dst ?? ""), "Plaża w Splicie.AAE", "plik edycji jedzie za zdjęciem i dostaje tę samą nazwę")
        XCTAssertEqual(Util.parent(heic.dst ?? ""), Util.parent(aae.dst ?? ""))
        XCTAssertEqual(c.ops.first { $0.src == "dokument bez nazwy.pdf" }?.dst, "Do posortowania/Umowa najmu.pdf")
        let fs = FS(root: root), h = History(dataDir: data)
        let r = try Executor.execute(c, expectedHash: c.hash, fs: fs, history: h, rootKey: "r", rootName: "t", opis: "x")
        XCTAssertEqual(r.bledy, [])
        XCTAssertTrue(tree().contains(Util.join(Util.parent(heic.dst!), "Plaża w Splicie.HEIC").precomposedStringWithCanonicalMapping))
        _ = try Undo.undo(r.id, fs: fs, history: h)
        XCTAssertEqual(tree(), before, "cofnięcie przywraca stare nazwy")
    }

    func testRenameStayingFileAndCollisionAndBadName() throws {
        try touch("a.txt"); try touch("b.txt")
        let (s, _, _) = compile(Profile(nazwy: [Rola.inbox.rawValue: "Inbox"]))
        let p = Profile(nazwy: [Rola.inbox.rawValue: "Inbox"])
        // Obie trafiają do „Inbox”; a.txt dostaje nazwę „b.txt”, więc jedna z nich musi dostać „(1)” — nic nie nadpisane.
        var ovs = [id(s, "a.txt"): Override(nazwa: "b.txt")]
        var (_, plan, c) = compile(p, ovs)
        _ = plan
        XCTAssertEqual(Set(c.ops.compactMap(\.dst)), ["Inbox/b.txt", "Inbox/b (1).txt"])
        ovs = [id(s, "a.txt"): Override(nazwa: "x/y.txt")]
        (_, plan, c) = compile(p, ovs)
        XCTAssertEqual(c.ops.first { $0.src == "a.txt" }?.status, .blad)
        ovs = [id(s, "a.txt"): Override(zostaw: true, nazwa: "z.txt")]
        (_, plan, c) = compile(p, ovs)
        XCTAssertEqual(c.ops.first { $0.src == "a.txt" }?.dst, "z.txt", "„zostaw” + nowa nazwa = zmiana nazwy w miejscu")
    }

    func testRenameFolderInPlace() throws {
        try touch("Projekt stary/plik.txt")
        let s = Scanner(root: root, rootName: "t", struktura: ["Inbox"]).scan()
        let fid = s.foldery.first { $0.sciezka == "Projekt stary" }!.id
        var plan = Plan(skan_id: s.skan_id, opis: "t")
        plan.foldery = [FolderDecision(id: fid, sciezka: "Projekt stary", decyzja: "ZOSTAW")]
        let c = Compiler.compile(scan: s, plan: plan, fs: FS(root: root), overrides: [fid: Override(nazwa: "Projekt 2024")])
        XCTAssertEqual(c.bledy, [])
        let op = c.ops.first { $0.id == fid }!
        XCTAssertEqual(op.status, .ok); XCTAssertEqual(op.dst, "Projekt 2024")
    }

    // ---- Regresje z przeglądu kodu ----

    func testUndoSkipsFailedMoveAndRefusesTwice() throws {
        try touch("Pobrane/faktura.pdf"); try touch("faktura.pdf")
        let h = History(dataDir: data), fs = FS(root: root)
        // Dziennik: przeniesienie się nie udało (blad) — w miejscu docelowym leży INNY plik.
        let lines = [JournalEntry(t: "start", opId: "x", rootKey: "r", rootName: "t", opis: "t"),
                     JournalEntry(t: "zamiar", src: "Pobrane/faktura.pdf", dst: "faktura.pdf"),
                     JournalEntry(t: "blad", src: "Pobrane/faktura.pdf", msg: "błąd"),
                     JournalEntry(t: "koniec")]
        let txt = try lines.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }.joined(separator: "\n") + "\n"
        try FS.writeAtomic(Data(txt.utf8), to: h.dir.appendingPathComponent("op1.jsonl"))
        try h.save(OpSummary(id: "op1", utworzono: "", rootKey: "r", rootName: "t", opis: "", przeniesiono: 0, pominieto: 1,
                             bledy: [], cofnieto: false, cofnietoCzas: nil))
        let before = tree()
        let r = try Undo.undo("op1", fs: fs, history: h)
        XCTAssertEqual(r.przywrocono, 0); XCTAssertEqual(tree(), before, "nie rusza obcego pliku")
        XCTAssertThrowsError(try Undo.undo("op1", fs: fs, history: h), "drugie cofnięcie jest odrzucane")
    }

    func testLongNameCollisionStaysUnder255Bytes() {
        let long = String(repeating: "ż", count: 125) + ".pdf"   // 254 bajty
        XCTAssertLessThanOrEqual(Util.variant(long, 1).utf8.count, 255)
        XCTAssertTrue(Util.variant(long, 1).hasSuffix(" (1).pdf"))
    }

    func testBraceFolderAndCaseDifferentLearnedTarget() throws {
        try touch("Muzyka {stare}/Koncert/koncert nagranie 1.mp3")
        try touch("mieszkanie/czynsz.pdf")
        try touch("koncert nagranie 2.mp3"); try touch("Rachunek wifi listopad.pdf")
        var p = Profile.studentBezNumerow
        p.nauczone = [LearnedRule(id: "n1", slowa: ["wifi"], roz: [], cel: "Mieszkanie", przyklad: "x")]
        let (_, _, c) = compile(p)
        XCTAssertEqual(c.bledy, [], "folder z klamrami ani inna wielkość liter nie blokują planu")
        XCTAssertEqual(c.ops.first { $0.src == "Rachunek wifi listopad.pdf" }?.dst, "mieszkanie/Rachunek wifi listopad.pdf")
    }
}
