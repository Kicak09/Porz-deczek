import XCTest
@testable import PorzadekCore

final class PlannerTests: XCTestCase {
    var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("plan-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func touch(_ rel: String) throws {
        let u = root.appendingPathComponent(rel)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: u)
    }

    func run(_ p: Profile) -> [String: String] {
        let s = Scanner(root: root, rootName: "t", struktura: p.struktura).scan()
        let c = Compiler.compile(scan: s, plan: AutoPlanner.plan(for: s, profile: p), fs: FS(root: root))
        XCTAssertEqual(c.bledy, [])
        var out: [String: String] = [:]
        for o in c.ops where o.wykonywalna { out[o.src] = o.dst }
        return out
    }

    func testWholeWordMatching() {
        XCTAssertTrue(Util.matchesKeyword("PIT-37_2024.pdf", "pit"))
        XCTAssertFalse(Util.matchesKeyword("Spitzer - analiza.pdf", "pit"))
        XCTAssertFalse(Util.matchesKeyword("Patofizjologia - Kastl.pdf", "stl"))
        XCTAssertFalse(Util.matchesKeyword("Memorandum.pdf", "mem"))
        XCTAssertTrue(Util.matchesKeyword("mem_debugging.jpg", "mem"))
        XCTAssertTrue(Util.matchesKeyword("Wykład5.pdf", "wyklad*"))
        XCTAssertTrue(Util.matchesKeyword("Zrzut ekranu 2025.png", "zrzut ekranu"))
        XCTAssertFalse(Util.matchesKeyword("Receptura cappuccino.pdf", "recepta"))
        XCTAssertEqual(Util.tokens("Algorytmy_W04"), ["algorytmy", "w", "04"])
    }

    func testStudentProfileAndOwnFolders() throws {
        try touch("Psychologia/Semestr 1/Wprowadzenie W1.pdf")
        try touch("Psychologia/Semestr 1/Wprowadzenie W2.pdf")
        try touch("Mieszkanie/umowa najmu.pdf")
        try touch("Uczelnia/Matematyka dyskretna/zadania 1.pdf")
        try touch("Wprowadzenie W6.pdf")
        try touch("Rachunek za prąd październik.pdf")
        try touch("Umowa B2B.pdf")
        try touch("Matematyka dyskretna zadania 5.pdf")
        try touch("Algorytmy_W04.pdf")
        try touch("Rachunek prawdopodobieństwa zadania.pdf")
        try touch("Faktura FV 11.pdf")
        try touch("Szkic.procreate")
        try touch("Nagranie 12.m4a")
        let d = run(.studentBezNumerow)
        XCTAssertEqual(d["Wprowadzenie W6.pdf"], "Psychologia/Semestr 1/Wprowadzenie W6.pdf")
        XCTAssertEqual(d["Rachunek za prąd październik.pdf"], "Mieszkanie/Rachunek za prąd październik.pdf")
        XCTAssertEqual(d["Umowa B2B.pdf"], "Ważne dokumenty/Umowy/Umowa B2B.pdf", "„umowa” z przykładu nie ściąga do Mieszkania")
        XCTAssertEqual(d["Matematyka dyskretna zadania 5.pdf"], "Uczelnia/Matematyka dyskretna/Matematyka dyskretna zadania 5.pdf")
        XCTAssertEqual(d["Algorytmy_W04.pdf"], "Uczelnia/Algorytmy_W04.pdf", "„Uczelnia” przejmuje rolę Studiów")
        XCTAssertEqual(d["Rachunek prawdopodobieństwa zadania.pdf"], "Uczelnia/Rachunek prawdopodobieństwa zadania.pdf")
        XCTAssertEqual(d["Faktura FV 11.pdf"], "Ważne dokumenty/Finanse/Faktura FV 11.pdf")
        XCTAssertEqual(d["Szkic.procreate"], "Twórczość/Grafika/Szkic.procreate")
        XCTAssertEqual(d["Nagranie 12.m4a"], "Do posortowania/Nagrania głosowe/Nagranie 12.m4a")
        XCTAssertNil(d["Psychologia"]); XCTAssertNil(d["Uczelnia"]); XCTAssertNil(d["Mieszkanie"])
    }

    func testLearnedRuleWins() throws {
        try touch("Nagranie 14.m4a")
        try touch("Studia/.keep")
        var p = Profile.studentBezNumerow
        p.nauczone = [Learn.rule(fileName: "Nagranie 12.m4a", cel: "Studia/Nagrania wykładów")!]
        XCTAssertEqual(p.nauczone[0].slowa, ["nagran*"])
        XCTAssertEqual(run(p)["Nagranie 14.m4a"], "Studia/Nagrania wykładów/Nagranie 14.m4a")
        // reguła do nieistniejącego folderu użytkownika jest pomijana, a nie psuje planu
        p.nauczone = [LearnedRule(id: "x", slowa: ["nagrani*"], roz: [], cel: "Nie ma takiego/X", przyklad: "a")]
        XCTAssertEqual(run(p)["Nagranie 14.m4a"], "Do posortowania/Nagrania głosowe/Nagranie 14.m4a")
    }

    func testNumberedPresetAndPrompt() {
        let p = Profile.z(role: [.studia, .praca], numery: true)
        XCTAssertTrue(p.struktura.contains("10 Studia"))
        XCTAssertTrue(p.struktura.contains("20 Praca"))
        XCTAssertFalse(p.wlaczona(.warsztaty))
        let t = Prompt.build(p)
        XCTAssertTrue(t.contains("10 Studia"))
        XCTAssertFalse(t.contains("warsztaty psychologiczne"))
    }
}
