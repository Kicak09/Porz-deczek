import Foundation

/// Dziennik: plik JSONL zapisywany PRZED każdą zmianą (zamiar) i PO niej (wykonano).
public struct JournalEntry: Codable, Equatable {
    public var t: String              // start / mkdir / zamiar / wykonano / blad / koniec
    public var src: String? = nil
    public var dst: String? = nil
    public var path: String? = nil
    public var msg: String? = nil
    public var opId: String? = nil
    public var rootKey: String? = nil
    public var rootName: String? = nil
    public var opis: String? = nil
    public var czas: String? = nil
}

public struct OpSummary: Codable, Equatable, Identifiable {
    public var id: String
    public var utworzono: String
    public var rootKey: String
    public var rootName: String
    public var opis: String
    public var przeniesiono: Int
    public var pominieto: Int
    public var bledy: [String]
    public var cofnieto: Bool
    public var cofnietoCzas: String?
}

public final class History {
    public let dir: URL
    public init(dataDir: URL) { dir = dataDir.appendingPathComponent("historia", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }

    func journalURL(_ id: String) -> URL { dir.appendingPathComponent("\(id).jsonl") }
    func summaryURL(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }
    func undoURL(_ id: String) -> URL { dir.appendingPathComponent("\(id).cofanie.jsonl") }

    public func list() -> [OpSummary] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".json") }.compactMap { n in
            (try? Data(contentsOf: dir.appendingPathComponent(n))).flatMap { try? JSONDecoder().decode(OpSummary.self, from: $0) }
        }.sorted { $0.id > $1.id }
    }

    public func save(_ s: OpSummary) throws {
        try FS.writeAtomic(try Util.jsonEncoder().encode(s), to: summaryURL(s.id))
    }

    public func entries(_ id: String) -> [JournalEntry] {
        guard let txt = try? String(contentsOf: journalURL(id), encoding: .utf8) else { return [] }
        return txt.split(separator: "\n").compactMap { try? JSONDecoder().decode(JournalEntry.self, from: Data($0.utf8)) }
    }

    /// Operacje przerwane (np. zamknięcie aplikacji w trakcie) — mają dziennik bez podsumowania.
    public func unfinished() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasSuffix(".jsonl") && !$0.contains(".cofanie") }
            .map { String($0.dropLast(6)) }
            .filter { !FileManager.default.fileExists(atPath: summaryURL($0).path) }
    }
}

final class JournalWriter {
    let h: FileHandle
    init(_ u: URL) throws {
        // Dopisywanie, nigdy obcinanie: dziennik raz zapisany zostaje.
        if !FileManager.default.fileExists(atPath: u.path) { FileManager.default.createFile(atPath: u.path, contents: nil) }
        h = try FileHandle(forWritingTo: u)
        h.seekToEndOfFile()
    }
    func write(_ e: JournalEntry) {
        var en = e; en.czas = en.czas ?? Util.nowISO()
        if let d = try? JSONEncoder().encode(en) {
            h.write(d); h.write(Data("\n".utf8))
            h.synchronizeFile()
        }
    }
    deinit { h.closeFile() }
}

public struct ExecResult {
    public var summary: OpSummary
}

public enum Executor {
    /// Wykonuje DOKŁADNIE operacje z podglądu. `expectedHash` chroni przed zmianą planu w międzyczasie.
    public static func execute(_ c: Compiled, expectedHash: String, fs: FS, history: History,
                               rootKey: String, rootName: String, opis: String,
                               progress: ((Int, Int) -> Void)? = nil) throws -> OpSummary {
        guard c.hash == expectedHash else { throw PError("plan zmienił się od podglądu — odśwież podgląd") }
        guard c.bledy.isEmpty else { throw PError("plan zawiera błędy") }
        let id = Util.newId()
        let j = try JournalWriter(history.journalURL(id))
        j.write(JournalEntry(t: "start", opId: id, rootKey: rootKey, rootName: rootName, opis: opis))
        var moved = 0, skipped = 0
        var errors: [String] = []
        let todo = c.wykonywalne
        let rozpakuj = c.ops.filter { $0.status == .rozpakuj }
        for (i, op) in todo.enumerated() {
            progress?(i, todo.count)
            guard let want = op.dst else { continue }
            // Aktualność: plik/folder nadal tam jest i (dla plików) nie zmienił się.
            guard let e = fs.entry(op.src) else {
                skipped += 1; errors.append("\(op.src): nie istnieje już — pominięto"); continue
            }
            if op.kind == .file && (e.size != op.bajty || abs(e.mtime - op.mod) > 2) {
                skipped += 1; errors.append("\(op.src): zmienił się od podglądu — pominięto"); continue
            }
            do {
                let dst = fs.freePath(want)
                try fs.mkdirs(Util.parent(dst)) { j.write(JournalEntry(t: "mkdir", path: $0)) }
                j.write(JournalEntry(t: "zamiar", src: op.src, dst: dst))
                try fs.move(op.src, dst)
                j.write(JournalEntry(t: "wykonano", src: op.src, dst: dst))
                moved += 1
            } catch {
                j.write(JournalEntry(t: "blad", src: op.src, msg: describe(error)))
                errors.append("\(op.src): \(describe(error))"); skipped += 1
            }
        }
        // Puste foldery po ROZPAKUJ → _DO_PRZEJRZENIA/_PUSTE_FOLDERY (nie usuwamy).
        for r in rozpakuj.sorted(by: { $0.src.count > $1.src.count }) where fs.isEmptyDir(r.src) {
            do {
                let dst = fs.freePath(Util.join("_DO_PRZEJRZENIA/_PUSTE_FOLDERY", Util.base(r.src)))
                try fs.mkdirs(Util.parent(dst)) { j.write(JournalEntry(t: "mkdir", path: $0)) }
                j.write(JournalEntry(t: "zamiar", src: r.src, dst: dst))
                try fs.move(r.src, dst)
                j.write(JournalEntry(t: "wykonano", src: r.src, dst: dst))
            } catch { errors.append("\(r.src): \(describe(error))") }
        }
        progress?(todo.count, todo.count)
        j.write(JournalEntry(t: "koniec"))
        let s = OpSummary(id: id, utworzono: Util.nowISO(), rootKey: rootKey, rootName: rootName, opis: opis,
                          przeniesiono: moved, pominieto: skipped, bledy: errors, cofnieto: false, cofnietoCzas: nil)
        try history.save(s)
        return s
    }
}

public struct UndoStep: Equatable {
    public var from: String
    public var to: String
}

public enum Undo {
    /// Przenosiny do odwrócenia (od ostatniej): wykonane oraz ewentualnie ostatnia przerwana w połowie.
    /// „zamiar” zakończony „blad” NIE jest cofany — w miejscu docelowym może leżeć zupełnie inny plik.
    static func moves(_ entries: [JournalEntry]) -> [UndoStep] {
        var out: [UndoStep] = []
        for (i, e) in entries.enumerated() where e.t == "zamiar" {
            guard let s = e.src, let d = e.dst else { continue }
            let next = entries[(i + 1)...].first { $0.t != "mkdir" }
            // wykonano → cofamy; brak dalszych wpisów → przerwane w trakcie (cofnięcie sprawdzi, gdzie plik jest);
            // blad lub cokolwiek innego → przeniesienie się nie odbyło, nie ruszamy.
            if next == nil || (next!.t == "wykonano" && next!.src == s && next!.dst == d) {
                out.append(UndoStep(from: d, to: s))
            }
        }
        return out.reversed()
    }

    public static func preview(_ id: String, history: History) -> [UndoStep] {
        moves(history.entries(id))
    }

    /// Cofa jedną operację. Nic nie nadpisuje: zajęte miejsce → „nazwa (przywrócony)”.
    /// Usuwa wyłącznie PUSTE foldery, które utworzyła ta operacja.
    public static func undo(_ id: String, fs: FS, history: History) throws -> (przywrocono: Int, uwagi: [String]) {
        let entries = history.entries(id)
        guard !entries.isEmpty else { throw PError("brak dziennika operacji") }
        if history.list().first(where: { $0.id == id })?.cofnieto == true { throw PError("ta operacja jest już cofnięta") }
        let j = try JournalWriter(history.undoURL(id))
        var restored = 0
        var notes: [String] = []
        for st in moves(entries) {
            guard fs.exists(st.from) else {
                if fs.exists(st.to) { continue }   // nie zdążyło się przenieść
                notes.append("\(st.from): nie ma go już w miejscu docelowym — pominięto"); continue
            }
            do {
                var target = st.to
                if fs.exists(target) { target = fs.freePath(target, label: "przywrócony")
                    notes.append("\(st.to): miejsce zajęte — przywrócono jako „\(Util.base(target))”") }
                try fs.mkdirs(Util.parent(target)) { j.write(JournalEntry(t: "mkdir", path: $0)) }
                j.write(JournalEntry(t: "zamiar", src: st.from, dst: target))
                try fs.move(st.from, target)
                j.write(JournalEntry(t: "wykonano", src: st.from, dst: target))
                restored += 1
            } catch { notes.append("\(st.from): \(describe(error))") }
        }
        // Foldery utworzone przez operację: od najgłębszego, tylko jeśli puste.
        let dirs = entries.filter { $0.t == "mkdir" }.compactMap(\.path).sorted { $0.count > $1.count }
        for d in dirs where fs.exists(d) {
            if !fs.removeEmptyDir(d) { notes.append("\(d): folder nie jest pusty — zostaje") }
        }
        j.write(JournalEntry(t: "koniec"))
        if var s = history.list().first(where: { $0.id == id }) {
            s.cofnieto = true; s.cofnietoCzas = Util.nowISO(); try history.save(s)
        } else {
            try history.save(OpSummary(id: id, utworzono: Util.nowISO(), rootKey: entries.first?.rootKey ?? "",
                                       rootName: entries.first?.rootName ?? "", opis: "przerwana operacja",
                                       przeniesiono: 0, pominieto: 0, bledy: [], cofnieto: true, cofnietoCzas: Util.nowISO()))
        }
        return (restored, notes)
    }

    /// „Przywróć stan sprzed tej operacji”: cofa ją i wszystkie późniejsze (od najnowszej).
    public static func restoreBefore(_ id: String, fs: FS, history: History, rootKey: String) throws -> (przywrocono: Int, uwagi: [String]) {
        let all = history.list().filter { !$0.cofnieto && $0.id >= id && $0.rootKey == rootKey }.sorted { $0.id > $1.id }
        var total = 0, notes: [String] = []
        for s in all {
            let r = try undo(s.id, fs: fs, history: history)
            total += r.przywrocono; notes += r.uwagi
        }
        return (total, notes)
    }
}
