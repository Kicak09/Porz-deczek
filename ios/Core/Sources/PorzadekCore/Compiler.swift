import Foundation

/// Kompilacja planu do listy operacji. Ta sama lista jest pokazywana w podglądzie i wykonywana.
public enum Compiler {
    public static func compile(scan: Scan, plan: Plan, raw: [String: Any]? = nil, fs: FS,
                               overrides: [String: Override] = [:]) -> Compiled {
        let rawDict = raw ?? ((try? JSONSerialization.jsonObject(with: JSONEncoder().encode(plan))) as? [String: Any] ?? [:])
        let rep = Validator.validate(plan, raw: rawDict, scan: scan)
        if !rep.bledy.isEmpty { return Compiled(bledy: rep.bledy, ostrzezenia: rep.ostrzezenia, ops: [], hash: "") }
        var warnings = rep.ostrzezenia
        let rules: [CompiledRule]
        do { rules = try plan.reguly.map { try CompiledRule($0) } } catch {
            return Compiled(bledy: ["reguly: \(describe(error))"], ostrzezenia: warnings, ops: [], hash: "")
        }
        let cards = Dictionary(uniqueKeysWithValues: scan.foldery.map { ($0.id, $0) })
        let struktura = Util.allowedRoots(scan)
        var reserved = Set<String>()

        func celProblem(_ cel: String, folder: Bool) -> String? {
            if let p = Util.relProblem(cel) { return p }
            let parts = cel.split(separator: "/").map(String.init)
            if let f = parts.first, !struktura.contains(f) { return "cel musi zaczynać się od folderu głównego lub istniejącego folderu użytkownika" }
            if folder && parts.count < 2 { return "dla folderu podaj pełną ścieżkę z nazwą (min. 2 poziomy)" }
            return nil
        }

        // ---------- Foldery ----------
        var folderOps: [Op] = []
        for d in plan.foldery {
            guard let c = cards[d.id] else { continue }
            let ov = overrides[d.id] ?? Override()
            var dec = d.decyzja, dst = d.cel, src = "plan"
            if ov.zostaw { dec = "ZOSTAW"; dst = nil; src = "ręcznie" }
            else if let oc = ov.cel, !oc.isEmpty { dec = "PRZENIES_W_CALOSCI"; dst = oc; src = "ręcznie" }
            // Zmiana nazwy folderu: przy przenoszeniu — nowa nazwa w celu; gdy zostaje („zostaw” też) — w miejscu.
            var renameProblem: String?, inPlace = false, newName: String?
            if let n = ov.nazwa, !n.isEmpty, dec != "ROZPAKUJ" {
                renameProblem = Util.nameProblem(n); newName = n; src = "ręcznie"
                if dec == "PRZENIES_W_CALOSCI", let t = dst { dst = Util.join(Util.parent(t), n) }
                else { dec = "PRZENIES_W_CALOSCI"; dst = Util.join(Util.parent(c.sciezka), n); inPlace = true }
            }
            let e = fs.entry(c.sciezka)
            var op = Op(id: c.id, kind: .folder, src: c.sciezka, dst: dec == "PRZENIES_W_CALOSCI" ? dst : nil,
                        decyzja: dec, status: .ok, powod: d.uzasadnienie ?? "", zrodlo: src,
                        bajty: Int64(c.mb_lacznie * 1048576), mod: e?.mtime ?? 0)
            op.nowaNazwa = newName
            switch dec {
            case "ZOSTAW": op.status = .zostaw
            case "ROZPAKUJ": op.status = .rozpakuj
            default: op.status = .ok
            }
            if dec != "ZOSTAW" {
                let locked = c.ochrona == "KLODKA" || c.sygnaly.contains("APLIKACJA")
                if e == nil || !(e!.isDir) {
                    op.status = .nieaktualne; op.powod = "folder już nie istnieje albo zmienił nazwę"
                } else if locked && !ov.odblokuj {
                    op.status = .zablokowane; op.odblokowywalne = true
                    op.powod = c.sygnaly.contains("APLIKACJA")
                        ? "folder innej aplikacji — przeniesienie może ją zepsuć"
                        : "folder ma kłódkę (_NIE_RUSZAJ)"
                } else if c.klodki_w_srodku > 0 && !ov.odblokuj {
                    op.status = .zablokowane; op.odblokowywalne = true
                    op.powod = "w środku jest folder z kłódką (_NIE_RUSZAJ)"
                } else if dec == "ROZPAKUJ" && c.ochrona == "WYSOKA" && !ov.odblokuj {
                    op.status = .zablokowane; op.odblokowywalne = true
                    op.powod = "wysoka ochrona (\(c.sygnaly.joined(separator: ", "))) — rozpakowanie rozbiłoby całość; najwyżej przenieś w całości"
                } else if let rp = renameProblem {
                    op.status = .blad; op.powod = "nowa nazwa: \(rp)"
                } else if dec == "PRZENIES_W_CALOSCI", let t = dst {
                    if !inPlace, let p = celProblem(t, folder: true) { op.status = .blad; op.powod = p }
                    else if Util.within(t, c.sciezka) { op.status = .blad; op.powod = "cel leży wewnątrz przenoszonego folderu" }
                }
            }
            folderOps.append(op)
        }
        // Konflikty przodek–potomek.
        let byPath = folderOps.sorted { $0.src.count < $1.src.count }
        var final: [String: Op] = Dictionary(uniqueKeysWithValues: folderOps.map { ($0.id, $0) })
        for o in byPath {
            if let anc = byPath.first(where: { a in a.id != o.id && Util.within(o.src, a.src)
                && (a.decyzja == "PRZENIES_W_CALOSCI" || a.decyzja == "ZOSTAW") }) {
                var x = final[o.id]!
                if x.status != .zostaw || anc.decyzja == "PRZENIES_W_CALOSCI" {
                    x.status = .blad
                    x.powod = "folder nadrzędny „\(anc.src)” ma już decyzję \(anc.decyzja) — usuń decyzję dla podfolderu"
                    final[o.id] = x
                }
            }
        }
        folderOps = folderOps.map { final[$0.id]! }
        let movingFolders = folderOps.filter { $0.status == .ok && $0.dst != nil }
        // Cele folderów: nie w środku innego przenoszonego folderu, bez kolizji.
        for i in folderOps.indices where folderOps[i].status == .ok {
            guard let t = folderOps[i].dst else { continue }
            if t == folderOps[i].src {
                folderOps[i].status = .zostaw; folderOps[i].dst = nil; folderOps[i].powod = "już ma tę nazwę"; continue
            }
            if let m = movingFolders.first(where: { $0.id != folderOps[i].id && Util.within(t, $0.src) }) {
                folderOps[i].status = .blad; folderOps[i].powod = "cel leży w folderze „\(m.src)”, który też jest przenoszony"
                continue
            }
            let free = fs.freePath(t, reserved: reserved)
            if free != t { folderOps[i].powod = "cel zajęty — nowa nazwa „\(Util.base(free))”. " + folderOps[i].powod }
            folderOps[i].dst = free
            reserved.insert(Util.nameKey(free))
        }

        // ---------- Pliki ----------
        struct Pending { var id: String; var dir: String; var name: String; var info: FileInfo; var e: FS.Entry
            var cel: String?; var zrodlo: String; var powod: String; var manual: Bool
            var nazwa: String? = nil; var inPlace = false }
        var pending: [Pending] = []
        let exceptions = Dictionary(plan.wyjatki_plikow.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let rootName = scan.korzenie.first?.sciezka ?? "Pliki"

        func addFile(id: String, dir: String, e: FS.Entry, zrodla: Set<String>, zrodloNazwa: String) {
            let info = FileInfo(nazwa: e.name, roz: Util.ext(e.name), mod: Util.day(Date(timeIntervalSince1970: e.mtime)),
                                zrodlaIds: zrodla, zrodloNazwa: zrodloNazwa)
            var cel: String?, zr: String, powod = "", manual = false
            if let ov = overrides[id], ov.zostaw || ov.cel != nil {
                cel = ov.zostaw ? nil : ov.cel; zr = "ręcznie"; manual = true
            } else if let w = exceptions[id] {
                cel = w.decyzja == "PRZENIES" ? w.cel.map { RuleText.render($0, info) } : nil
                zr = "wyjątek"; powod = w.uzasadnienie ?? ""; manual = true
            } else {
                let d = Decide.decide(info, rules, plan.domyslnie_dla_luznych)
                cel = d.cel; zr = d.zrodlo
            }
            // Zmiana nazwy: plik jedzie zgodnie z decyzją, a jeśli zostaje — zmienia nazwę w miejscu.
            var nazwa: String?, inPlace = false
            if let ov = overrides[id], let n = ov.nazwa, !n.isEmpty {
                nazwa = n; zr = "ręcznie"
                if cel == nil { cel = dir; inPlace = true }
            }
            pending.append(Pending(id: id, dir: dir, name: e.name, info: info, e: e, cel: cel, zrodlo: zr, powod: powod,
                                   manual: manual, nazwa: nazwa, inPlace: inPlace))
        }

        let looseNames = Dictionary(scan.luzne_pliki.map { ($0.nazwa, $0.id) }, uniquingKeysWith: { a, _ in a })
        for e in fs.list("") where (!e.isDir || e.isPackage) && !e.isLink {
            if let id = looseNames[e.name] { addFile(id: id, dir: "", e: e, zrodla: ["K1"], zrodloNazwa: rootName) }
        }
        for o in folderOps where o.status == .rozpakuj {
            for e in fs.list(o.src) where (!e.isDir || e.isPackage) && !e.isLink {
                addFile(id: "R:\(o.id):\(e.name)", dir: o.src, e: e, zrodla: ["K1", o.id], zrodloNazwa: Util.base(o.src))
            }
        }
        // Pliki towarzyszące jadą za plikiem głównym (chyba że mają własną decyzję).
        let byDir = Dictionary(grouping: pending.indices, by: { pending[$0].dir })
        for (_, idxs) in byDir {
            let names = idxs.map { pending[$0].name }
            let byName = Dictionary(idxs.map { (pending[$0].name, $0) }, uniquingKeysWith: { a, _ in a })
            for i in idxs where !pending[i].manual && pending[i].nazwa == nil {
                if let m = Heur.mainFor(pending[i].name, among: names), let mi = byName[m] {
                    pending[i].cel = pending[mi].cel
                    pending[i].inPlace = pending[mi].inPlace
                    pending[i].zrodlo = "razem z „\(m)”"
                    // „IMG_1234.HEIC” → „Plaża.HEIC”: „IMG_1234.AAE” dostaje „Plaża.AAE”, żeby para się nie rozpadła.
                    if let nn = pending[mi].nazwa {
                        let ms = Util.stem(m)
                        if !ms.isEmpty, pending[i].name.hasPrefix(ms) {
                            pending[i].nazwa = Util.stem(nn) + pending[i].name.dropFirst(ms.count)
                        }
                    }
                }
            }
        }
        var fileOps: [Op] = []
        for p in pending {
            let src = Util.join(p.dir, p.name)
            var op = Op(id: p.id, kind: .file, src: src, dst: nil, decyzja: p.cel == nil ? "ZOSTAW" : "PRZENIES",
                        status: p.cel == nil ? .zostaw : .ok, powod: p.powod, zrodlo: p.zrodlo, bajty: p.e.size, mod: p.e.mtime)
            if p.zrodlo.hasPrefix("razem z") { op.towarzyszy = String(p.zrodlo.dropFirst(9).dropLast()) }
            op.nowaNazwa = p.nazwa
            if let n = p.nazwa, let np = Util.nameProblem(n) {
                op.status = .blad; op.powod = "nowa nazwa: \(np)"
            } else if let cel = p.cel {
                if !p.inPlace, let prob = celProblem(cel, folder: false) { op.status = .blad; op.powod = prob }
                else {
                    let target = Util.join(cel, p.nazwa ?? p.name)
                    let same = p.nazwa != nil ? target == src : Util.nameKey(target) == Util.nameKey(src)
                    if same { op.status = .zostaw; op.dst = nil; op.powod = "już jest na miejscu" }
                    else if let m = movingFolders.first(where: { Util.within(target, $0.src) }) {
                        op.status = .blad; op.powod = "cel leży w folderze „\(m.src)”, który jest przenoszony"
                    } else {
                        let free = fs.freePath(target, reserved: reserved)
                        if free != target { op.powod = "nazwa zajęta — zapiszę jako „\(Util.base(free))”" }
                        op.dst = free
                        reserved.insert(Util.nameKey(free))
                    }
                }
            }
            fileOps.append(op)
        }
        if fileOps.contains(where: { $0.status == .ok }) == false && folderOps.contains(where: { $0.status == .ok }) == false {
            warnings.append("plan nie przenosi niczego")
        }
        let ops = folderOps + fileOps
        let hashSrc = ops.map { "\($0.id)|\($0.src)|\($0.dst ?? "")|\($0.status.rawValue)" }.joined(separator: "\n")
        return Compiled(bledy: [], ostrzezenia: warnings, ops: ops, hash: Util.hash(hashSrc))
    }
}
