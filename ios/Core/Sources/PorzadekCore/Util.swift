import Foundation

public enum Util {
    public static let structureDefault = [
        "00_INBOX", "10_STUDIA", "20_WARSZTATY", "30_APLIKACJE", "40_PROJEKTY", "50_TWORCZOSC",
        "60_ZABAWY", "70_BIBLIOTEKA", "80_FOTOGRAFIA", "90_WAZNE_DOKUMENTY",
        "98_STARE_DO_USUNIECIA", "99_ARCHIWUM", "_DO_PRZEJRZENIA",
    ]
    public static let doUsuniecia = "98_STARE_DO_USUNIECIA"

    public static let opisy: [String: String] = [
        "00_INBOX": "rzeczy jeszcze nieprzydzielone",
        "10_STUDIA": "studia: zajęcia, prace, notatki, administracja uczelni",
        "20_WARSZTATY": "warsztaty psychologiczne: scenariusze, materiały, ćwiczenia",
        "30_APLIKACJE": "moje aplikacje i kod: repozytoria, wydania, buildy (zawsze w całości)",
        "40_PROJEKTY": "projekty techniczne: druk 3D (STL/3MF/G-code), elektronika, majsterkowanie",
        "50_TWORCZOSC": "twórczość: muzyka, nagrania, teksty, grafika, wideo",
        "60_ZABAWY": "zabawy i rozrywka: filmy dialogowe, gry, memy",
        "70_BIBLIOTEKA": "literatura: e-booki, artykuły, audiobooki, muzyka do słuchania",
        "80_FOTOGRAFIA": "zdjęcia i filmy, zrzuty ekranu",
        "90_WAZNE_DOKUMENTY": "klucze, hasła, umowy, faktury, dokumenty tożsamości, zdrowie",
        "98_STARE_DO_USUNIECIA": "PROPOZYCJE do usunięcia — aplikacja nic nie usuwa, tylko odkłada",
        "99_ARCHIWUM": "stare, ale warte zachowania",
        "_DO_PRZEJRZENIA": "niejasne przypadki do ręcznego przejrzenia",
    ]

    /// Bez wielkości liter i polskich znaków: „Faktura_Łódź” → „faktura_lodz”.
    public static func fold(_ s: String) -> String {
        var t = ""
        for ch in s {
            switch ch {
            case "ł", "Ł": t.append("l")
            case "ø", "Ø": t.append("o")
            case "đ", "Đ": t.append("d")
            default: t.append(ch)
            }
        }
        let d = t.decomposedStringWithCompatibilityMapping
        let stripped = String(String.UnicodeScalarView(d.unicodeScalars.filter {
            !($0.properties.generalCategory == .nonspacingMark)
        }))
        return stripped.lowercased()
    }

    /// Klucz porównania nazw (system plików iOS nie rozróżnia wielkości liter i normalizuje Unicode).
    public static func nameKey(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.lowercased()
    }

    public static func ext(_ name: String) -> String {
        let n = name as NSString
        let e = n.pathExtension
        return e.isEmpty ? "" : "." + e.lowercased()
    }

    public static func stem(_ name: String) -> String {
        (name as NSString).deletingPathExtension
    }

    public static func join(_ a: String, _ b: String) -> String {
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + "/" + b
    }

    public static func parent(_ rel: String) -> String {
        guard let i = rel.lastIndex(of: "/") else { return "" }
        return String(rel[..<i])
    }

    public static func base(_ rel: String) -> String {
        guard let i = rel.lastIndex(of: "/") else { return rel }
        return String(rel[rel.index(after: i)...])
    }

    /// Czy `p` leży w `ancestor` (lub jest nim).
    public static func within(_ p: String, _ ancestor: String) -> Bool {
        if ancestor.isEmpty { return true }
        let a = nameKey(ancestor), q = nameKey(p)
        return q == a || q.hasPrefix(a + "/")
    }

    /// Sprawdza ścieżkę względną z planu. Zwraca opis problemu albo nil.
    /// Tylko reguły, które naprawdę obowiązują na iPhonie/iPadzie (APFS): nazwy z końcową spacją,
    /// kropką czy znakami „?:*” są tu dozwolone — użytkownicy takie foldery mają („Śpiewy ”).
    public static func relProblem(_ rel: String) -> String? {
        if rel.isEmpty { return "pusta ścieżka" }
        if rel.hasPrefix("/") || rel.hasPrefix("\\") { return "ścieżka musi być względna (bez „/” na początku)" }
        if rel.contains("\\") { return "używaj ukośnika „/”, nie „\\”" }
        for part in rel.split(separator: "/", omittingEmptySubsequences: false) {
            let p = String(part)
            if p.isEmpty { return "pusty człon ścieżki („//”)" }
            if let x = nameProblem(p) { return x }
        }
        return nil
    }

    /// Problem z pojedynczą nazwą pliku lub folderu (np. przy zmianie nazwy) albo nil.
    public static func nameProblem(_ p: String) -> String? {
        if p.trimmingCharacters(in: .whitespaces).isEmpty { return "pusta nazwa" }
        if p.contains("/") { return "nazwa „\(p)” nie może zawierać „/”" }
        if p == "." || p == ".." { return "człony „.” i „..” są niedozwolone" }
        if p.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) { return "znak sterujący w nazwie" }
        if p.utf8.count > 255 { return "nazwa „\(p.prefix(40))…” jest dłuższa niż 255 bajtów" }
        return nil
    }

    /// Nazwa podana przez użytkownika: bez spacji na brzegach, bez kropki na początku (plik byłby ukryty).
    public static func cleanName(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix(".") { t.removeFirst() }
        return t.trimmingCharacters(in: .whitespaces)
    }

    static let dayFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    public static func day(_ d: Date) -> String { dayFmt.string(from: d) }

    public static func nowISO() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        return f.string(from: Date())
    }

    public static func newId() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let r = String(format: "%04x", Int.random(in: 0..<0x10000))
        return f.string(from: Date()) + "_" + r
    }

    /// Wolna nazwa: „plik.pdf” → „plik (1).pdf” (lub z etykietą: „plik (przywrócony).pdf”).
    public static func variant(_ name: String, _ n: Int, label: String? = nil) -> String {
        let e = (name as NSString).pathExtension
        let s = e.isEmpty ? name : (name as NSString).deletingPathExtension
        let tag = label.map { n <= 1 ? "(\($0))" : "(\($0) \(n))" } ?? "(\(n))"
        func make(_ st: String) -> String { e.isEmpty ? "\(st) \(tag)" : "\(st) \(tag).\(e)" }
        // Nazwa w systemie plików ma najwyżej 255 bajtów — za długi rdzeń skracamy (po całych znakach).
        var st = s
        while make(st).utf8.count > 255 && !st.isEmpty { st.removeLast() }
        return make(st)
    }

    /// Prosty, stabilny skrót (FNV-1a 64) — do wykrycia zmiany planu między podglądem a wykonaniem.
    public static func hash(_ s: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return String(format: "%016llx", h)
    }

    public static func jsonEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }
}
