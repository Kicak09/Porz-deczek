import Foundation

/// Dopasowanie słów: całe wyrazy (bez wielkości liter i polskich znaków), „*” na końcu = początek wyrazu.
/// „pit” trafia w „PIT-37_2024”, ale nie w „Spitzer”; „wyklad*” trafia w „Wykład5” i „wykladu”.
public extension Util {
    /// Wyrazy nazwy: litery i cyfry osobno („W04” → „w”, „04”; „lab3” → „lab”, „3”).
    static func tokens(_ s: String) -> [String] {
        var out: [String] = [], cur = ""
        var curIsDigit: Bool? = nil
        for ch in fold(s) {
            let isL = ch.isLetter, isD = ch.isNumber
            if !(isL || isD) { if !cur.isEmpty { out.append(cur) }; cur = ""; curIsDigit = nil; continue }
            if let c = curIsDigit, c != isD, !cur.isEmpty { out.append(cur); cur = "" }
            cur.append(ch); curIsDigit = isD
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }

    /// Wzorzec słowa kluczowego: wyrazy + czy ostatni dopasować jako początek.
    static func keywordPattern(_ k: String) -> (words: [String], prefix: Bool) {
        let t = k.trimmingCharacters(in: .whitespaces)
        let prefix = t.hasSuffix("*")
        return (tokens(prefix ? String(t.dropLast()) : t), prefix)
    }

    static func wordMatch(_ name: [String], _ kw: (words: [String], prefix: Bool)) -> Bool {
        let w = kw.words
        guard !w.isEmpty, name.count >= w.count else { return false }
        for i in 0...(name.count - w.count) {
            var ok = true
            for j in 0..<w.count {
                let a = name[i + j], b = w[j]
                let last = j == w.count - 1
                if !(a == b || (last && kw.prefix && a.hasPrefix(b))) { ok = false; break }
            }
            if ok { return true }
        }
        return false
    }

    static func matchesKeyword(_ fileName: String, _ k: String) -> Bool {
        wordMatch(tokens(stem(fileName)), keywordPattern(k))
    }

    /// Wyrazy zbyt ogólne, by po nich rozpoznawać folder.
    static let genericWords: Set<String> = [
        "wyklad", "wyklady", "notatki", "notatka", "zadania", "zadanie", "final", "finalna", "finalny", "kopia", "copy",
        "skan", "scan", "img", "dsc", "pxl", "zrzut", "ekranu", "screenshot", "screen", "nowy", "nowa", "nowe", "new",
        "nagranie", "recording", "dokument", "dokumenty", "document", "plik", "file", "wersja", "version", "poprawki",
        "wzor", "szkic", "draft", "temp", "test", "semestr", "lab", "cwiczenia", "projekt", "projekty", "project",
        "praca", "pracy", "work", "inne", "rozne", "misc", "folder", "pobrane", "downloads", "zdjecie", "photo",
        "image", "obraz", "video", "film", "untitled", "bez", "nazwy", "tytulu", "the", "and", "for", "with", "oraz",
        "dla", "jest", "sesja", "session", "moje", "moja", "moj", "mine", "data", "dane", "plan", "lista", "list", "info", "readme",
    ]

    static func significantTokens(_ s: String) -> [String] {
        tokens(s).filter { $0.count >= 4 && !$0.allSatisfy(\.isNumber) && !genericWords.contains($0) }
    }

    /// Rdzeń do dopasowania odmian: „statystyka” → „statysty*”, „raport” → „rapor*”, „prawo” → „prawo”.
    static func stemPattern(_ t: String) -> String {
        if t.count >= 7 { return String(t.prefix(t.count - 2)) + "*" }
        if t.count == 6 { return String(t.prefix(5)) + "*" }
        return t
    }

    /// „Klucze i hasła” → „Klucze_i_hasla”.
    static func asciiUnderscore(_ s: String) -> String {
        var t = ""
        for ch in s { switch ch { case "ł": t.append("l"); case "Ł": t.append("L"); default: t.append(ch) } }
        let d = t.decomposedStringWithCanonicalMapping
        let stripped = String(String.UnicodeScalarView(d.unicodeScalars.filter { $0.properties.generalCategory != .nonspacingMark }))
        return stripped.replacingOccurrences(of: " ", with: "_")
    }

    /// Foldery główne, do których wolno kierować pliki: struktura + istniejące foldery użytkownika
    /// (bez folderów innych aplikacji i folderów z kłódką).
    static func allowedRoots(_ scan: Scan) -> [String] {
        var out = scan.struktura
        for c in scan.foldery where c.gl == 1 && c.ochrona != "KLODKA" && !c.sygnaly.contains("APLIKACJA") {
            if !out.contains(c.sciezka) { out.append(c.sciezka) }
        }
        return out
    }
}
