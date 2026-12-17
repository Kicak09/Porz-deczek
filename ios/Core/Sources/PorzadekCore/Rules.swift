import Foundation

public struct FileInfo {
    public var nazwa: String
    public var roz: String
    public var mod: String          // RRRR-MM-DD
    public var zrodlaIds: Set<String>
    public var zrodloNazwa: String
    public init(nazwa: String, roz: String, mod: String, zrodlaIds: Set<String>, zrodloNazwa: String) {
        self.nazwa = nazwa; self.roz = roz; self.mod = mod; self.zrodlaIds = zrodlaIds; self.zrodloNazwa = zrodloNazwa
    }
}

public struct CompiledRule {
    public let id: String
    public let nazwa: String
    let zrodla: Set<String>
    let roz: Set<String>
    let slowa: [(words: [String], prefix: Bool)]
    let rx: NSRegularExpression?
    let od: String?
    let do_: String?
    public let cel: String

    public init(_ r: Rule) throws {
        id = r.id; nazwa = r.nazwa ?? r.id; cel = r.cel
        zrodla = Set(r.gdy.zrodla ?? [])
        roz = Set((r.gdy.rozszerzenia ?? []).map { e in
            let l = e.lowercased(); return l.hasPrefix(".") ? l : "." + l })
        slowa = (r.gdy.slowa ?? []).map(Util.keywordPattern).filter { !$0.words.isEmpty }
        if let x = r.gdy.regex, !x.isEmpty {
            rx = try RuleText.compileRegex(x)
        } else { rx = nil }
        od = r.gdy.mod_od; do_ = r.gdy.mod_do
    }

    public func matches(_ f: FileInfo) -> Bool {
        if !zrodla.isEmpty && zrodla.isDisjoint(with: f.zrodlaIds) { return false }
        if !roz.isEmpty && !roz.contains(f.roz) { return false }
        if !slowa.isEmpty {
            let n = Util.tokens(Util.stem(f.nazwa))
            if !slowa.contains(where: { Util.wordMatch(n, $0) }) { return false }
        }
        if let rx = rx {
            let s = String(f.nazwa.prefix(300))
            if rx.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) == nil { return false }
        }
        if let od = od, f.mod < od { return false }
        if let d = do_, f.mod > d { return false }
        return true
    }
}

public enum RuleText {
    public static let placeholders: Set<String> = ["rok", "miesiac", "roz", "zrodlo"]
    static let phRE = try! NSRegularExpression(pattern: "\\{([^{}]*)\\}")
    static let nestedQ = try! NSRegularExpression(pattern: "\\([^()]*[+*][^()]*\\)\\s*[+*{]")

    /// Regex z planu; „(?i)” na początku = bez wielkości liter (jak w wersji na komputer).
    public static func compileRegex(_ x: String) throws -> NSRegularExpression {
        if let p = regexProblem(x) { throw PError(p) }
        var pat = x, opts: NSRegularExpression.Options = []
        if pat.hasPrefix("(?i)") { pat.removeFirst(4); opts.insert(.caseInsensitive) }
        return try NSRegularExpression(pattern: pat, options: opts)
    }

    public static func regexProblem(_ x: String) -> String? {
        if x.count > 200 { return "regex dłuższy niż 200 znaków" }
        if nestedQ.firstMatch(in: x, range: NSRange(x.startIndex..., in: x)) != nil {
            return "regex z zagnieżdżonymi kwantyfikatorami (np. (a+)+) — ryzyko zawieszenia"
        }
        var pat = x
        if pat.hasPrefix("(?i)") { pat.removeFirst(4) }
        if (try? NSRegularExpression(pattern: pat)) == nil { return "niepoprawny regex" }
        return nil
    }

    public static func templateProblem(_ t: String) -> String? {
        for m in phRE.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            let name = String(t[Range(m.range(at: 1), in: t)!])
            if !placeholders.contains(name) {
                return "nieznana zmienna {\(name)} — dozwolone: {rok}, {miesiac}, {roz}, {zrodlo}"
            }
        }
        return nil
    }

    public static func render(_ t: String, _ f: FileInfo) -> String {
        let ctx = ["rok": String(f.mod.prefix(4)), "miesiac": String(f.mod.dropFirst(5).prefix(2)),
                   "roz": f.roz.isEmpty ? "bez_rozszerzenia" : String(f.roz.dropFirst()), "zrodlo": f.zrodloNazwa]
        var out = t
        for (k, v) in ctx { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
        return out
    }
}

public enum Decide {
    /// Pierwsza pasująca reguła wygrywa; inaczej domyślne ("ZOSTAW" → nil).
    public static func decide(_ f: FileInfo, _ rules: [CompiledRule], _ dflt: String?) -> (cel: String?, zrodlo: String) {
        for r in rules where r.matches(f) {
            return (RuleText.render(r.cel, f), "reguła \(r.id) (\(r.nazwa))")
        }
        guard let d = dflt, d != "ZOSTAW", !d.isEmpty else { return (nil, "brak pasującej reguły") }
        return (RuleText.render(d, f), "domyślnie")
    }
}
