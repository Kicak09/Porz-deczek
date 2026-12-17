import Foundation

public struct Report {
    public var bledy: [String] = []
    public var ostrzezenia: [String] = []
    mutating func err(_ g: String, _ m: String) { bledy.append("\(g): \(m)") }
    mutating func warn(_ g: String, _ m: String) { ostrzezenia.append("\(g): \(m)") }
}

public enum Validator {
    public static let topKeys: Set<String> = ["format", "wersja", "skan_id", "opis", "foldery", "reguly",
                                              "domyslnie_dla_luznych", "wyjatki_plikow"]
    public static let folderDecisions = ["ZOSTAW", "PRZENIES_W_CALOSCI", "ROZPAKUJ"]
    static let fileIdRE = try! NSRegularExpression(pattern: "^(P\\d{4,}|R:F\\d{4,}:.+|N:K\\d+:.+)$")
    static let dateRE = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}$")

    /// Tekst z czatu AI → plan (zdejmuje ```json … ``` i tekst wokół).
    public static func parse(_ text: String) throws -> (Plan, [String: Any]) {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let a = t.range(of: "```") {
            var rest = t[a.upperBound...]
            if let nl = rest.firstIndex(of: "\n") { rest = rest[rest.index(after: nl)...] }
            if let b = rest.range(of: "```") { t = String(rest[..<b.lowerBound]) } else { t = String(rest) }
        }
        if let s = t.firstIndex(of: "{"), let e = t.lastIndex(of: "}"), s < e { t = String(t[s...e]) }
        guard let data = t.data(using: .utf8) else { throw PError("pusty tekst") }
        let raw: Any
        do { raw = try JSONSerialization.jsonObject(with: data) } catch {
            throw PError("to nie jest poprawny JSON (sprawdź, czy skopiowano całość)")
        }
        guard let dict = raw as? [String: Any] else { throw PError("plan musi być obiektem JSON { … }") }
        do {
            return (try JSONDecoder().decode(Plan.self, from: data), dict)
        } catch let DecodingError.keyNotFound(k, _) {
            throw PError("brak pola „\(k.stringValue)”")
        } catch let DecodingError.typeMismatch(_, ctx) {
            throw PError("zły typ pola „\(ctx.codingPath.map(\.stringValue).joined(separator: "."))”")
        } catch {
            throw PError("nie rozumiem planu: \(error.localizedDescription)")
        }
    }

    static func hint(_ s: String, _ options: [String]) -> String {
        let f = Util.fold(s)
        if let best = options.min(by: { lev(Util.fold($0), f) < lev(Util.fold($1), f) }), lev(Util.fold(best), f) <= 3 {
            return " Czy chodziło o „\(best)”?"
        }
        return ""
    }

    static func lev(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var prev = Array(0...y.count)
        for i in 1...x.count {
            var cur = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[y.count]
    }

    static func checkCel(_ rep: inout Report, _ g: String, _ cel: String, _ struktura: [String], folder: Bool) {
        if let p = Util.relProblem(cel.replacingOccurrences(of: "{rok}", with: "2000")
            .replacingOccurrences(of: "{miesiac}", with: "01").replacingOccurrences(of: "{roz}", with: "x")
            .replacingOccurrences(of: "{zrodlo}", with: "x")) {
            rep.err(g, p); return
        }
        if let p = RuleText.templateProblem(cel) { rep.err(g, p); return }
        let parts = cel.split(separator: "/").map(String.init)
        if let first = parts.first, !struktura.contains(first) {
            rep.err(g, "cel musi zaczynać się od folderu głównego albo istniejącego folderu użytkownika (\(struktura.joined(separator: ", "))), a zaczyna się od „\(first)”." + hint(first, struktura))
        }
        if folder && parts.count < 2 {
            rep.err(g, "dla folderu cel to pełna nowa ścieżka razem z nazwą, np. 80_FOTOGRAFIA/2024/Nazwa_sesji (min. 2 poziomy)")
        }
    }

    public static func validate(_ plan: Plan, raw: [String: Any], scan: Scan) -> Report {
        var rep = Report()
        for k in raw.keys where !topKeys.contains(k) {
            rep.err(k, "nieznane pole „\(k)”." + hint(k, Array(topKeys)))
        }
        if plan.format != "porzadek.plan" { rep.err("format", "musi mieć wartość „porzadek.plan”") }
        if plan.wersja != 1 { rep.err("wersja", "obsługiwana jest tylko wersja 1") }
        if plan.skan_id != scan.skan_id {
            rep.err("skan_id", "plan dotyczy skanu „\(plan.skan_id)”, a wczytany jest „\(scan.skan_id)”")
        }
        let struktura = Util.allowedRoots(scan)
        let cards = Dictionary(uniqueKeysWithValues: scan.foldery.map { ($0.id, $0) })
        let loose = Set(scan.luzne_pliki.map(\.id))
        var seen = Set<String>()
        for (i, f) in plan.foldery.enumerated() {
            let g = "foldery[\(i)]"
            guard let c = cards[f.id] else { rep.err("\(g).id", "nieznany folder „\(f.id)” (użyj ID ze skanu)"); continue }
            if !seen.insert(f.id).inserted { rep.err("\(g).id", "folder \(f.id) ma więcej niż jedną decyzję") }
            if let sc = f.sciezka, sc.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/")) != c.sciezka {
                rep.err("\(g).sciezka", "ścieżka „\(sc)” nie zgadza się z \(f.id) w skanie („\(c.sciezka)”)")
            }
            if !folderDecisions.contains(f.decyzja) {
                rep.err("\(g).decyzja", "nieznana decyzja „\(f.decyzja)” (dozwolone: \(folderDecisions.joined(separator: ", "))).\(hint(f.decyzja, folderDecisions))")
                continue
            }
            if f.decyzja == "PRZENIES_W_CALOSCI" {
                if let cel = f.cel { checkCel(&rep, "\(g).cel", cel, struktura, folder: true)
                    if cel.split(separator: "/").first.map(String.init) == Util.doUsuniecia,
                       c.ochrona == "WYSOKA" || c.ochrona == "KLODKA" {
                        rep.warn("\(g).cel", "\(f.id) ma wysoką ochronę, a trafia do \(Util.doUsuniecia) — upewnij się, że to naprawdę śmieci")
                    }
                } else { rep.err("\(g).cel", "PRZENIES_W_CALOSCI wymaga pola cel") }
            } else if f.cel != nil { rep.warn("\(g).cel", "decyzja \(f.decyzja) ignoruje pole cel") }
        }
        var rids = Set<String>()
        let validSources = Set(scan.korzenie.map(\.id)).union(cards.keys)
        for (i, r) in plan.reguly.enumerated() {
            let g = "reguly[\(i)]"
            if !rids.insert(r.id).inserted { rep.err("\(g).id", "powtórzone id reguły „\(r.id)”") }
            let c = r.gdy
            if (c.zrodla ?? []).isEmpty && (c.rozszerzenia ?? []).isEmpty && (c.slowa ?? []).isEmpty
                && (c.regex ?? "").isEmpty && c.mod_od == nil && c.mod_do == nil {
                rep.warn("\(g).gdy", "reguła bez warunków pasuje do KAŻDEGO pliku")
            }
            for z in c.zrodla ?? [] where !validSources.contains(z) { rep.err("\(g).gdy.zrodla", "nieznane źródło „\(z)”") }
            if let x = c.regex, !x.isEmpty, let p = RuleText.regexProblem(x) { rep.err("\(g).gdy.regex", p) }
            for (k, v) in [("mod_od", c.mod_od), ("mod_do", c.mod_do)] {
                if let v = v, dateRE.firstMatch(in: v, range: NSRange(v.startIndex..., in: v)) == nil {
                    rep.err("\(g).gdy.\(k)", "data musi mieć postać RRRR-MM-DD")
                }
            }
            checkCel(&rep, "\(g).cel", r.cel, struktura, folder: false)
        }
        if let d = plan.domyslnie_dla_luznych, d != "ZOSTAW" { checkCel(&rep, "domyslnie_dla_luznych", d, struktura, folder: false) }
        var wseen = Set<String>()
        for (i, w) in plan.wyjatki_plikow.enumerated() {
            let g = "wyjatki_plikow[\(i)]"
            if fileIdRE.firstMatch(in: w.id, range: NSRange(w.id.startIndex..., in: w.id)) == nil {
                rep.err("\(g).id", "niepoprawne id pliku „\(w.id)”"); continue
            }
            if w.id.hasPrefix("P") && !loose.contains(w.id) { rep.err("\(g).id", "nieznany plik „\(w.id)”") }
            if w.id.hasPrefix("R:") {
                let fid = String(w.id.split(separator: ":")[1])
                if cards[fid] == nil { rep.err("\(g).id", "nieznany folder „\(fid)” w „\(w.id)”") }
            }
            if !wseen.insert(w.id).inserted { rep.err("\(g).id", "plik \(w.id) ma więcej niż jeden wyjątek") }
            switch w.decyzja {
            case "ZOSTAW": break
            case "PRZENIES":
                if let cel = w.cel { checkCel(&rep, "\(g).cel", cel, struktura, folder: false) }
                else { rep.err("\(g).cel", "PRZENIES wymaga pola cel (folder docelowy)") }
            default: rep.err("\(g).decyzja", "dozwolone: PRZENIES, ZOSTAW")
            }
        }
        return rep
    }
}
