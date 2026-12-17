import Foundation

/// Plan bez AI: reguły dopasowane do kategorii użytkownika. Ostrożny z założenia —
/// foldery pierwszego poziomu przenosi tylko w całości i tylko gdy kategoria jest jasna.
public enum AutoPlanner {
    public struct Category {
        public var cel: String
        public var slowa: [String] = []
        public var roz: [String] = []
        public var nazwa: String
    }

    static let img = [".jpg", ".jpeg", ".heic", ".heif", ".png", ".webp", ".gif", ".tif", ".tiff", ".dng", ".raf", ".cr2", ".cr3", ".nef", ".arw"]
    static let vid = [".mov", ".mp4", ".m4v", ".avi"]

    /// Kolejność ma znaczenie: pierwsza pasująca wygrywa.
    public static let keywordCats: [Category] = [
        Category(cel: "90_WAZNE_DOKUMENTY/Klucze_i_hasla", slowa: ["hasla", "haslo", "password", "keystore", "klucz", "recovery key", "kody zapasowe", "backup codes"], nazwa: "Klucze i hasła"),
        Category(cel: "90_WAZNE_DOKUMENTY/Dokumenty", slowa: ["umowa", "faktura", "rachunek", "paragon", "polisa", "dowod osobisty", "paszport", "legitymacja", "zaswiadczenie", "recepta", "skierowanie", "wyniki badan", "cv ", "cv_", "pit", "zus", "bilet", "rezerwacja", "potwierdzenie", "certyfikat", "dyplom"], nazwa: "Ważne dokumenty"),
        Category(cel: "10_STUDIA", slowa: ["studia", "wyklad", "cwiczenia", "kolokw", "egzamin", "sylabus", "semestr", "zaliczen", "referat", "seminar", "psycholog", "statyst", "notatki", "uczelni", "spss", "anova", "regresj", "esej", "prezentacja", "praca zaliczeniowa", "licencjat", "magister"], nazwa: "Studia"),
        Category(cel: "20_WARSZTATY", slowa: ["warsztat", "scenariusz", "konspekt", "asertywn", "komunikacj", "mediacj", "trening", "integracj", "ice breaker", "rozgrzewk", "prowadzenie grupy"], nazwa: "Warsztaty"),
        Category(cel: "30_APLIKACJE", slowa: ["kronika", "flashquest", "improvizator", "roznicowka", "sylwusko", "porzadek", "aplikacj"], nazwa: "Aplikacje"),
        Category(cel: "40_PROJEKTY/Druk_3D", slowa: ["druk 3d", "druk_3d", "3d print", "stl", "filament"], nazwa: "Druk 3D"),
        Category(cel: "60_ZABAWY", slowa: ["mem", "meme", "karaoke", "zabaw", "movie clip", "scene", "dialog"], nazwa: "Zabawy"),
        Category(cel: "80_FOTOGRAFIA/Zrzuty_ekranu", slowa: ["zrzut ekranu", "screenshot", "screen shot", "nagranie ekranu", "screen recording"], nazwa: "Zrzuty ekranu"),
    ]

    public static let extCats: [Category] = [
        Category(cel: "90_WAZNE_DOKUMENTY/Klucze_i_hasla", roz: [".keystore", ".jks", ".pem", ".p12", ".mobileprovision", ".kdbx", ".asc", ".gpg"], nazwa: "Klucze"),
        Category(cel: "30_APLIKACJE/Wydania", roz: [".apk", ".ipa", ".aab", ".xapk"], nazwa: "Wydania aplikacji"),
        Category(cel: "40_PROJEKTY/Druk_3D", roz: [".stl", ".3mf", ".gcode", ".obj", ".scad", ".step", ".stp", ".f3d", ".bgcode"], nazwa: "Druk 3D"),
        Category(cel: "50_TWORCZOSC/Muzyka", roz: [".wav", ".als", ".band", ".aif", ".aiff", ".flac", ".logicx", ".mid", ".midi"], nazwa: "Muzyka (twórczość)"),
        Category(cel: "70_BIBLIOTEKA/E-booki", roz: [".epub", ".mobi", ".azw3", ".djvu", ".fb2"], nazwa: "E-booki"),
        Category(cel: "70_BIBLIOTEKA/Audiobooki", roz: [".m4b"], nazwa: "Audiobooki"),
        Category(cel: "70_BIBLIOTEKA/Muzyka", roz: [".mp3"], nazwa: "Muzyka"),
        Category(cel: "60_ZABAWY/Filmy", roz: [".mkv"], nazwa: "Filmy"),
        Category(cel: "80_FOTOGRAFIA/{rok}", roz: img + vid, nazwa: "Zdjęcia i filmy"),
        Category(cel: "98_STARE_DO_USUNIECIA/Pliki_tymczasowe", roz: [".tmp", ".part", ".crdownload", ".download", ".partial"], nazwa: "Pliki tymczasowe"),
        Category(cel: "98_STARE_DO_USUNIECIA/Instalatory", roz: [".exe", ".msi", ".dmg", ".pkg"], nazwa: "Instalatory"),
        Category(cel: "_DO_PRZEJRZENIA/Archiwa", roz: [".zip", ".rar", ".7z", ".tar", ".gz"], nazwa: "Archiwa"),
    ]

    static let messyNames: Set<String> = ["pobrane", "downloads", "nowy folder", "new folder", "bez nazwy", "bez tytulu",
                                          "untitled folder", "rozne", "inne", "misc", "inbox", "do posortowania",
                                          "temp", "tmp", "smietnik", "wszystko", "rzeczy", "dokumenty", "documents"]

    public static func rules() -> [Rule] {
        var out: [Rule] = []
        var n = 1
        for c in keywordCats {
            let cel = c.cel == "80_FOTOGRAFIA/Zrzuty_ekranu" ? "80_FOTOGRAFIA/Zrzuty_ekranu/{rok}" : c.cel
            out.append(Rule(id: String(format: "A%02d", n), nazwa: c.nazwa, gdy: Condition(slowa: c.slowa), cel: cel)); n += 1
        }
        for c in extCats {
            out.append(Rule(id: String(format: "A%02d", n), nazwa: c.nazwa, gdy: Condition(rozszerzenia: c.roz), cel: c.cel)); n += 1
        }
        return out
    }

    static func category(forFolder c: FolderCard) -> String? {
        let name = Util.fold(Util.base(c.sciezka))
        let year = String((c.daty?.do ?? Util.day(Date())).prefix(4))
        if c.sygnaly.contains("KOD") { return "30_APLIKACJE" }
        if c.sygnaly.contains("SESJA_ZDJEC") || c.sygnaly.contains("RAW_JPG") { return "80_FOTOGRAFIA/\(year)" }
        if c.sygnaly.contains("PROJEKT"), c.rozszerzenia.keys.contains(where: { [".als", ".band", ".logicx", ".flp"].contains($0) }) {
            return "50_TWORCZOSC/Muzyka"
        }
        for k in keywordCats where k.slowa.contains(where: { name.contains(Util.fold($0)) }) {
            return k.cel == "80_FOTOGRAFIA/Zrzuty_ekranu" ? k.cel : k.cel
        }
        // Dominujące rozszerzenie (≥ 80% i co najmniej 3 pliki).
        let total = c.rozszerzenia.values.reduce(0, +)
        guard c.pliki_lacznie >= 3, total > 0 else { return nil }
        for k in extCats {
            let cnt = c.rozszerzenia.filter { k.roz.contains($0.key) }.values.reduce(0, +)
            if Double(cnt) / Double(total) >= 0.8 {
                if k.cel.hasPrefix("80_FOTOGRAFIA") { return "80_FOTOGRAFIA/\(year)" }
                if k.cel.hasPrefix("98_") || k.cel.hasPrefix("_DO") { return nil }
                return k.cel
            }
        }
        return nil
    }

    public static func plan(for scan: Scan) -> Plan {
        var p = Plan(skan_id: scan.skan_id, opis: "Automatyczna propozycja Porządku (bez AI)")
        p.reguly = rules()
        p.domyslnie_dla_luznych = "00_INBOX"
        let byPath = Dictionary(scan.foldery.map { ($0.sciezka, $0) }, uniquingKeysWith: { a, _ in a })
        for c in scan.foldery where c.gl == 1 {
            if c.ochrona == "KLODKA" || c.sygnaly.contains("APLIKACJA") || c.klodki_w_srodku > 0 { continue }
            let name = Util.base(c.sciezka)
            if messyNames.contains(Util.fold(name)) && c.ochrona != "WYSOKA" {
                p.foldery.append(FolderDecision(id: c.id, sciezka: c.sciezka, decyzja: "ROZPAKUJ",
                                                uzasadnienie: "Folder-zbieracz — rozdzielam zawartość"))
                for sub in c.podfoldery {
                    guard let s = byPath[Util.join(c.sciezka, sub)], s.ochrona != "KLODKA", s.klodki_w_srodku == 0,
                          let cat = category(forFolder: s) else { continue }
                    p.foldery.append(FolderDecision(id: s.id, sciezka: s.sciezka, decyzja: "PRZENIES_W_CALOSCI",
                                                    cel: Util.join(cat, sub), uzasadnienie: "Całość pasuje do kategorii"))
                }
                continue
            }
            if let cat = category(forFolder: c) {
                p.foldery.append(FolderDecision(id: c.id, sciezka: c.sciezka, decyzja: "PRZENIES_W_CALOSCI",
                                                cel: Util.join(cat, name), uzasadnienie: "Całość pasuje do kategorii"))
            }
        }
        return p
    }
}
