import Foundation

/// Skaner: wyłącznie odczyt metadanych (nazwa, rozmiar, data). Nie otwiera plików.
public struct Scanner {
    public var fs: FS
    public var rootName: String
    public var struktura: [String] = Util.structureDefault
    public var maxDepth = 6
    public var maxCards = 3000
    public var maxLoose = 2000

    public init(root: URL, rootName: String, struktura: [String] = Util.structureDefault) {
        fs = FS(root: root); self.rootName = rootName; self.struktura = struktura
    }

    struct Acc {
        var files = 0
        var bytes: Int64 = 0
        var mtMin: Double?
        var mtMax: Double?
        var exts: [String: Int] = [:]
        var locks = 0
        var examples: [String] = []
    }

    public func scan() -> Scan {
        let t0 = Date()
        var cards: [FolderCard] = []
        var skipped: [Skipped] = []
        var folders = 0, files = 0, deepSkipped = 0
        let structKeys = Set(struktura.map { Util.nameKey($0) })

        func visit(_ rel: String, depth: Int, emit: Bool) -> Acc {
            folders += 1
            let entries = fs.list(rel)
            let fileEntries = entries.filter { !$0.isDir || $0.isPackage }.filter { !$0.isLink }
            let dirEntries = entries.filter { $0.isDir && !$0.isPackage && !$0.isLink }
            var sig = Heur.preSignals(names: fileEntries.map(\.name), dirNames: dirEntries.map(\.name))
            if depth == 1 && Heur.isAppFolder(Util.base(rel)) { sig.insert("APLIKACJA") }
            var acc = Acc()
            for f in fileEntries {
                acc.files += 1; acc.bytes += f.size
                acc.mtMin = min(acc.mtMin ?? f.mtime, f.mtime); acc.mtMax = max(acc.mtMax ?? f.mtime, f.mtime)
                acc.exts[Util.ext(f.name).isEmpty ? "(brak)" : Util.ext(f.name), default: 0] += 1
                if Heur.lockNames.contains(Util.nameKey(f.name)) { acc.locks += 1 }
            }
            files += fileEntries.count
            let mark = cards.count
            let myIndex = cards.count
            if emit { cards.append(placeholderCard(rel, depth)) }
            var childExamples: [String] = []
            let canGoDeeper = depth < maxDepth
            for d in dirEntries {
                let r = Util.join(rel, d.name)
                let sub = visit(r, depth: depth + 1, emit: emit && canGoDeeper)
                if !canGoDeeper && emit { deepSkipped += 1 }
                acc.files += sub.files; acc.bytes += sub.bytes; acc.locks += sub.locks
                if let a = sub.mtMin { acc.mtMin = min(acc.mtMin ?? a, a) }
                if let b = sub.mtMax { acc.mtMax = max(acc.mtMax ?? b, b) }
                for (k, v) in sub.exts { acc.exts[k, default: 0] += v }
                for ex in sub.examples.prefix(2) { childExamples.append(d.name + "/" + ex) }
            }
            let direct = fileEntries.map(\.name)
            acc.examples = Array((direct.prefix(8) + childExamples).prefix(8))
            sig = Heur.postSignals(sig, folderName: Util.base(rel), total: acc.files, mtMin: acc.mtMin, mtMax: acc.mtMax,
                                   exts: acc.exts, sample: Array(direct.prefix(40)))
            let level = Heur.protection(sig)
            if emit {
                if Heur.collapses(level) && cards.count > mark + 1 {
                    cards.removeSubrange((mark + 1)...)   // ochrona: zwijamy wnętrze
                }
                let top = acc.exts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(8)
                cards[myIndex] = FolderCard(
                    id: "", k: "K1", sciezka: rel, gl: depth, pliki_bezp: direct.count, pliki_lacznie: acc.files,
                    mb_lacznie: (Double(acc.bytes) / 1048576 * 10).rounded() / 10,
                    podfoldery: Array(dirEntries.map(\.name).prefix(30)),
                    rozszerzenia: Dictionary(uniqueKeysWithValues: top.map { ($0.key, $0.value) }),
                    daty: acc.mtMin.map { DateRange(od: Util.day(Date(timeIntervalSince1970: $0)),
                                                    do: Util.day(Date(timeIntervalSince1970: acc.mtMax ?? $0))) },
                    przyklady: acc.examples, sygnaly: sig.sorted(), ochrona: level,
                    zwiniety: Heur.collapses(level) && !dirEntries.isEmpty,
                    klodki_w_srodku: max(0, acc.locks - (sig.contains("KLODKA") ? 1 : 0)))
            }
            return acc
        }

        // Poziom korzenia: luźne pliki + foldery pierwszego poziomu (bez folderów struktury).
        let top = fs.list("")
        var loose: [LooseFile] = []
        for e in top where (!e.isDir || e.isPackage) && !e.isLink {
            files += 1
            if loose.count < maxLoose {
                loose.append(LooseFile(id: String(format: "P%04d", loose.count + 1), k: "K1", nazwa: e.name,
                                       roz: Util.ext(e.name), b: e.size, mod: Util.day(Date(timeIntervalSince1970: e.mtime))))
            }
        }
        for e in top where e.isDir && !e.isPackage && !e.isLink {
            if structKeys.contains(Util.nameKey(e.name)) {
                skipped.append(Skipped(sciezka: e.name, powod: "STRUKTURA_DOCELOWA"))
                continue
            }
            _ = visit(e.name, depth: 1, emit: true)
        }
        // Sprawiedliwy limit: najpierw płytsze wizytówki.
        if cards.count > maxCards {
            let keep = Set(cards.enumerated().sorted { ($0.element.gl, $0.offset) < ($1.element.gl, $1.offset) }
                .prefix(maxCards).map(\.offset))
            deepSkipped += cards.count - maxCards
            cards = cards.enumerated().filter { keep.contains($0.offset) }.map(\.element)
        }
        for i in cards.indices { cards[i].id = String(format: "F%04d", i + 1) }

        return Scan(skan_id: Util.newId(), utworzono: Util.nowISO(), system: "ios", cel_bazowy: rootName,
                    struktura: struktura, korzenie: [Root(id: "K1", sciezka: rootName)], foldery: cards,
                    luzne_pliki: loose, pominiete: skipped,
                    statystyki: ScanStats(folderow: folders, plikow: files, kart_folderow: cards.count, luznych: loose.count,
                                          pominiete_wizytowki_glebokie: deepSkipped,
                                          czas_s: (Date().timeIntervalSince(t0) * 100).rounded() / 100))
    }

    func placeholderCard(_ rel: String, _ depth: Int) -> FolderCard {
        FolderCard(id: "", k: "K1", sciezka: rel, gl: depth, pliki_bezp: 0, pliki_lacznie: 0, mb_lacznie: 0, podfoldery: [],
                   rozszerzenia: [:], daty: nil, przyklady: [], sygnaly: [], ochrona: "BRAK", zwiniety: false, klodki_w_srodku: 0)
    }

    /// Wersja dla AI: bez nazw plików w folderach prywatnych (na razie brak prywatnych na iOS — zwraca kopię).
    public static func exportJSON(_ s: Scan) throws -> Data {
        try Util.jsonEncoder().encode(s)
    }
}
