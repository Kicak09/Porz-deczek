import Foundation

/// Rola folderu głównego. Nazwę folderu wybiera użytkownik (profil), rola mówi, co do niego trafia.
public enum Rola: String, Codable, CaseIterable, Identifiable {
    case inbox, studia, praca, warsztaty, aplikacje, projekty, tworczosc, zabawy, biblioteka, fotografia, dokumenty, stare, archiwum, przejrzenia
    public var id: String { rawValue }

    public var opis: String {
        switch self {
        case .inbox: return "rzeczy do decyzji — trafia tu wszystko, czego aplikacja nie umie przypisać"
        case .studia: return "wykłady, ćwiczenia, kolokwia, notatki, fiszki, prace zaliczeniowe, praca dyplomowa"
        case .praca: return "raporty, briefy, prezentacje, notatki ze spotkań, sprawy klientów"
        case .warsztaty: return "scenariusze i materiały warsztatów, szkoleń, treningów"
        case .aplikacje: return "kod, repozytoria, wydania aplikacji (.apk/.ipa)"
        case .projekty: return "projekty: modele 3D, druk 3D, rendery, makiety, portfolio"
        case .tworczosc: return "twoja twórczość: muzyka, grafika, ilustracje, fonty, okładki"
        case .zabawy: return "rozrywka: memy, quizy, karaoke, filmy"
        case .biblioteka: return "cudze treści do czytania i słuchania: e-booki, atlasy, podręczniki, muzyka"
        case .fotografia: return "zdjęcia i filmy z aparatu (wg roku), zrzuty i nagrania ekranu"
        case .dokumenty: return "ważne dokumenty: finanse, umowy, podróże, zdrowie, sprawy osobiste, hasła"
        case .stare: return "propozycje do usunięcia (instalatory, pliki tymczasowe) — aplikacja niczego nie usuwa"
        case .archiwum: return "zakończone sprawy"
        case .przejrzenia: return "puste foldery i archiwa .zip do ręcznego przejrzenia"
        }
    }

    public var etykieta: String {
        switch self {
        case .inbox: return "Do posortowania"
        case .studia: return "Studia"
        case .praca: return "Praca"
        case .warsztaty: return "Warsztaty"
        case .aplikacje: return "Kod i aplikacje"
        case .projekty: return "Projekty"
        case .tworczosc: return "Twórczość"
        case .zabawy: return "Rozrywka"
        case .biblioteka: return "Biblioteka"
        case .fotografia: return "Zdjęcia"
        case .dokumenty: return "Ważne dokumenty"
        case .stare: return "Do usunięcia"
        case .archiwum: return "Archiwum"
        case .przejrzenia: return "Do przejrzenia"
        }
    }

    /// Role, których nie da się wyłączyć.
    public var wymagana: Bool { self == .inbox || self == .przejrzenia }
}

/// Reguła wyuczona z poprawek w podglądzie („podobne pliki też tutaj”).
public struct LearnedRule: Codable, Equatable, Identifiable {
    public var id: String
    public var slowa: [String]
    public var roz: [String]
    public var cel: String
    public var przyklad: String
    public init(id: String, slowa: [String], roz: [String], cel: String, przyklad: String) {
        self.id = id; self.slowa = slowa; self.roz = roz; self.cel = cel; self.przyklad = przyklad
    }
}

public struct Profile: Codable, Equatable {
    /// rola (rawValue) → nazwa folderu. Brak klucza = rola wyłączona.
    public var nazwy: [String: String]
    /// Styl nazw podfolderów: true = „Klucze_i_hasla” (jak na komputerze), false = „Klucze i hasła”.
    public var podkreslenia: Bool
    /// Dodatkowe słowa kluczowe dla ról (np. nazwy własnych aplikacji).
    public var slowa: [String: [String]]
    public var nauczone: [LearnedRule]
    /// Kierowanie plików do istniejących folderów użytkownika (na podstawie ich nazw i zawartości).
    public var uczZFolderow: Bool
    /// Czy plan może przenosić całe foldery pierwszego poziomu do struktury. Wyłączone = Twoje foldery zostają tam, gdzie są
    /// (porządkowane są luźne pliki i foldery-zbieracze typu Pobrane).
    public var przenosFoldery: Bool

    public init(nazwy: [String: String], podkreslenia: Bool = false, slowa: [String: [String]] = [:],
                nauczone: [LearnedRule] = [], uczZFolderow: Bool = true, przenosFoldery: Bool = false) {
        self.nazwy = nazwy; self.podkreslenia = podkreslenia; self.slowa = slowa
        self.nauczone = nauczone; self.uczZFolderow = uczZFolderow; self.przenosFoldery = przenosFoldery
        if self.nazwy[Rola.inbox.rawValue] == nil { self.nazwy[Rola.inbox.rawValue] = "00_INBOX" }
        self.nazwy[Rola.przejrzenia.rawValue] = "_DO_PRZEJRZENIA"
    }

    public func folder(_ r: Rola) -> String? {
        nazwy[r.rawValue].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
    }
    public func wlaczona(_ r: Rola) -> Bool { folder(r) != nil }

    /// Foldery główne w kolejności ról.
    public var struktura: [String] { Rola.allCases.compactMap { folder($0) } }

    public func rola(folderu name: String) -> Rola? {
        Rola.allCases.first { folder($0).map(Util.nameKey) == Util.nameKey(name) }
    }

    /// Nazwa podfolderu w stylu profilu.
    public func sub(_ s: String) -> String { podkreslenia ? Util.asciiUnderscore(s) : s }

    // MARK: Gotowe profile

    /// Jak w Porządku na komputerze (struktura 00–99 z wielkimi literami).
    public static let komputer = Profile(nazwy: [
        "inbox": "00_INBOX", "studia": "10_STUDIA", "warsztaty": "20_WARSZTATY", "aplikacje": "30_APLIKACJE",
        "projekty": "40_PROJEKTY", "tworczosc": "50_TWORCZOSC", "zabawy": "60_ZABAWY", "biblioteka": "70_BIBLIOTEKA",
        "fotografia": "80_FOTOGRAFIA", "dokumenty": "90_WAZNE_DOKUMENTY", "stare": "98_STARE_DO_USUNIECIA",
        "archiwum": "99_ARCHIWUM",
    ], podkreslenia: true, slowa: [
        "aplikacje": ["kronika", "flashquest", "improvizator", "roznicowka", "sylwusko", "porzadek", "aplikacj*"],
        "warsztaty": ["scenariusz*", "konspekt*", "asertywn*", "mediacj*", "integracj*", "ice breaker*", "rozgrzewk*", "prowadzenie grupy"],
        "projekty": ["filament*"],
        "zabawy": ["dialog*", "scen", "movie clip*"],
    ], przenosFoldery: true)

    static let numery: [Rola: String] = [.inbox: "00", .studia: "10", .praca: "20", .warsztaty: "25", .projekty: "30",
                                         .aplikacje: "35", .tworczosc: "40", .fotografia: "50", .dokumenty: "60",
                                         .biblioteka: "70", .zabawy: "80", .stare: "98", .archiwum: "99"]

    /// Profil z kreatora: wybrane role, nazwy z numerami („10 Studia”) lub bez („Studia”).
    public static func z(role: Set<Rola>, numery: Bool) -> Profile {
        var n: [String: String] = [:]
        for r in Rola.allCases where r.wymagana || role.contains(r) || [.fotografia, .dokumenty, .biblioteka, .stare, .archiwum].contains(r) {
            guard r != .przejrzenia else { continue }
            n[r.rawValue] = numery ? "\(Self.numery[r] ?? "50") \(r.etykieta)" : r.etykieta
        }
        return Profile(nazwy: n)
    }

    public static let studentBezNumerow = Profile.z(role: [.studia, .praca, .projekty, .tworczosc, .zabawy], numery: false)
}

/// Uczenie się z poprawek: z nazwy pliku i nowego celu robi regułę na przyszłość.
public enum Learn {
    public static func rule(fileName: String, cel: String) -> LearnedRule? {
        // Przy uczeniu ogólne słowa („Nagranie”) są w porządku — reguła i tak wymaga tego samego rozszerzenia.
        let skip: Set<String> = ["img", "dsc", "pxl", "kopia", "copy", "final", "the", "and", "dla", "oraz", "nowy", "nowe", "new"]
        let toks = Util.tokens(Util.stem(fileName)).filter { $0.count >= 3 && !$0.allSatisfy(\.isNumber) && !skip.contains($0) }
        guard let t = toks.first else { return nil }
        let ext = Util.ext(fileName)
        return LearnedRule(id: Util.newId(), slowa: [Util.stemPattern(t)], roz: ext.isEmpty ? [] : [ext],
                           cel: cel, przyklad: fileName)
    }
}
