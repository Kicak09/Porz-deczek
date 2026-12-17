import Foundation

/// Plan bez AI. Kolejność reguł (pierwsza pasująca wygrywa):
/// 1) wyuczone z poprawek, 2) Twoje foldery (nazwy i przykładowe pliki), 3) słowa kluczowe, 4) rozszerzenia, 5) folder „do posortowania”.
/// Foldery pierwszego poziomu przenosi tylko w całości i tylko gdy kategoria jest jasna.
public enum AutoPlanner {
    public struct Category {
        public var rola: Rola
        public var sub: String?          // podfolder (styl z profilu); może zawierać {rok}
        public var subK: String?         // podfolder w profilu „jak na komputerze”, gdy inny
        public var slowa: [String] = []
        public var roz: [String] = []
        public var regex: String? = nil
        public var nazwa: String
        public var faza: Int = 2
        func cel(_ p: Profile, _ root: String) -> String {
            let s = p.podkreslenia ? (subK ?? sub.map(Util.asciiUnderscore)) : sub
            return s.map { Util.join(root, $0) } ?? root
        }
    }

    static let foto = [".jpg", ".jpeg", ".heic", ".heif", ".dng", ".raf", ".cr2", ".cr3", ".nef", ".arw", ".orf", ".rw2",
                       ".mov", ".mp4", ".m4v", ".avi", ".3gp"]

    /// Słowa kluczowe (całe wyrazy, „*” = początek wyrazu). Kolejność ma znaczenie.
    public static let keywordCats: [Category] = [
        Category(rola: .dokumenty, sub: "Klucze i hasła", slowa: ["haslo", "hasla", "password*", "keystore", "recovery key*",
            "kody zapasowe", "backup codes", "seed phrase", "ssh key*", "klucz api", "api key*", "klucz prywatny", "private key*", "2fa"],
                 nazwa: "Klucze i hasła", faza: 0),
        Category(rola: .fotografia, sub: "Zrzuty ekranu/{rok}", slowa: ["zrzut ekranu", "screenshot*", "screen shot*",
            "nagranie ekranu", "screen recording*"], nazwa: "Zrzuty ekranu", faza: 0),
        Category(rola: .biblioteka, sub: "Książki", slowa: ["atlas", "podrecznik*", "textbook*", "handbook"], nazwa: "Książki"),
        Category(rola: .studia, sub: nil, slowa: ["rachunek prawdopodobienstwa", "rachunek rozniczkowy", "rachunek calkowy",
            "rachunek kosztow", "rachunkowosc*"], nazwa: "Studia (przedmioty mylone z dokumentami)", faza: 0),
        Category(rola: .studia, sub: nil, slowa: [
            "kazus*", "kolokw*", "egzamin*", "exam", "exams", "midterm*", "wyklad*", "lecture*", "cwiczenia", "cw",
            "laborator*", "lab", "sprawozdani*", "seminar*", "sylabus", "syllabus", "zaliczen*", "referat*", "esej*", "essay*",
            "assignment*", "homework", "skrypt*", "zjazd*", "praca mgr", "praca magisterska", "praca licencjacka",
            "magistersk*", "licencjack*", "thesis", "bibliografi*", "plan zajec", "kodeks*", "orzeczeni*", "dziennik ustaw",
            "pismo procesowe", "vocabulary", "slowka", "fiszki", "flashcards", "notatki", "studia", "uczelni*", "semestr*",
            "statysty*", "spss", "anova", "regresj*", "psycholog*", "anatomi*", "fizjologi*", "biochemi*", "histologi*",
            "farmakologi*", "patofizjologi*", "mikroekonomi*", "makroekonomi*", "matematyk*", "algorytm*", "bazy danych",
            "sieci komputerowe", "zadanie", "zadania"],
                 regex: nil, nazwa: "Studia"),
        Category(rola: .studia, sub: nil, regex: "(?i)(^|[^a-z0-9])(w|wyk|cw|lab|lec)[ _-]?[0-9]{1,2}([^0-9]|$)", nazwa: "Studia (numer zajęć)"),
        Category(rola: .dokumenty, sub: "Finanse", subK: "Dokumenty", slowa: ["faktur*", "invoice*", "rachunek", "rachunki",
            "paragon*", "pit", "zus", "przelew*", "wyciag*", "statement", "mandat*", "podatk*", "tax"], nazwa: "Finanse", faza: 1),
        Category(rola: .dokumenty, sub: "Zdrowie", subK: "Dokumenty", slowa: ["recepta", "recepty", "e recepta", "skierowani*", "wyniki badan",
            "badania krwi", "zwolnienie lekarskie"], nazwa: "Zdrowie", faza: 1),
        Category(rola: .dokumenty, sub: "Podróże", subK: "Dokumenty", slowa: ["bilet*", "ticket*", "boarding pass*", "booking*",
            "rezerwacj*", "reservation*", "ehic", "ubezpieczeni*", "insurance", "polis*", "itinerary"], nazwa: "Podróże", faza: 1),
        Category(rola: .dokumenty, sub: "Osobiste", subK: "Dokumenty", slowa: ["legitymacj*", "dowod osobisty", "paszport*",
            "passport*", "cv", "resume", "zaswiadczeni*", "dyplom*", "diploma", "transcript of records", "learning agreement"],
                 nazwa: "Sprawy osobiste", faza: 1),
        Category(rola: .dokumenty, sub: "Umowy", subK: "Dokumenty", slowa: ["umow*", "contract*", "aneks*", "kontrakt*",
            "agreement*", "regulamin*", "rental", "lease"], nazwa: "Umowy", faza: 1),
        Category(rola: .dokumenty, sub: "Osobiste", subK: "Dokumenty", slowa: ["potwierdzeni*", "confirmation", "certyfikat*",
            "certificate*"], nazwa: "Potwierdzenia i certyfikaty"),
        Category(rola: .praca, sub: nil, slowa: ["raport*", "report*", "brief*", "kampani*", "spotkani*", "meeting*", "budzet*",
            "budget*", "klient*", "client*", "oferta", "oferty", "offer", "kpi", "okr"], nazwa: "Praca"),
        Category(rola: .warsztaty, sub: nil, slowa: ["warsztat*", "szkoleni*", "workshop*", "trening umiejetnosci"], nazwa: "Warsztaty"),
        Category(rola: .aplikacje, sub: nil, slowa: ["repozytori*", "source code"], nazwa: "Kod"),
        Category(rola: .zabawy, sub: nil, slowa: ["mem", "memy", "meme*", "karaoke", "quiz*", "zabaw*"], nazwa: "Rozrywka"),
        Category(rola: .tworczosc, sub: "Grafika", slowa: ["moodboard*", "mockup*", "ilustracj*", "illustration*", "plakat*",
            "poster*", "logo*", "okladk*", "cover art", "szkic*", "sketch*", "paleta", "palette"], nazwa: "Grafika"),
        Category(rola: .tworczosc, sub: "Muzyka", slowa: ["demo", "mix", "mixdown", "master*", "beat*", "bit", "stems",
            "sample pack*", "lyrics", "tekst piosenki"], nazwa: "Muzyka (twórczość)"),
        Category(rola: .tworczosc, sub: "Fonty", slowa: ["font*"], nazwa: "Fonty"),
        Category(rola: .projekty, sub: "Druk 3D", subK: "Druk_3D", slowa: ["druk 3d", "3d print*", "stl"], nazwa: "Druk 3D"),
        Category(rola: .projekty, sub: nil, slowa: ["render*", "portfolio", "makiet*", "model*"], nazwa: "Projekty"),
    ]

    public static let extCats: [Category] = [
        Category(rola: .dokumenty, sub: "Klucze i hasła", roz: [".keystore", ".jks", ".pem", ".p12", ".mobileprovision", ".kdbx", ".asc", ".gpg"], nazwa: "Klucze"),
        Category(rola: .aplikacje, sub: "Wydania", roz: [".apk", ".ipa", ".aab", ".xapk"], nazwa: "Wydania aplikacji"),
        Category(rola: .projekty, sub: "Druk 3D", subK: "Druk_3D", roz: [".stl", ".3mf", ".gcode", ".bgcode", ".scad"], nazwa: "Druk 3D"),
        Category(rola: .projekty, sub: "Modele 3D", subK: "Modele_3D", roz: [".obj", ".fbx", ".blend", ".shapr", ".skp", ".dwg", ".dxf",
            ".step", ".stp", ".f3d", ".usdz"], nazwa: "Modele 3D"),
        Category(rola: .tworczosc, sub: "Grafika", roz: [".procreate", ".psd", ".ai", ".sketch", ".fig", ".afdesign", ".afphoto",
            ".swatches", ".brushset", ".xd"], nazwa: "Grafika"),
        Category(rola: .tworczosc, sub: "Muzyka", roz: [".wav", ".als", ".band", ".aif", ".aiff", ".flac", ".logicx", ".mid", ".midi",
            ".flp", ".ptx"], nazwa: "Muzyka (twórczość)"),
        Category(rola: .tworczosc, sub: "Fonty", roz: [".ttf", ".otf", ".woff", ".woff2"], nazwa: "Fonty"),
        Category(rola: .studia, sub: "Fiszki", roz: [".apkg", ".colpkg"], nazwa: "Fiszki"),
        Category(rola: .studia, sub: nil, roz: [".bib", ".tex"], nazwa: "Studia (LaTeX)"),
        Category(rola: .biblioteka, sub: "E-booki", roz: [".epub", ".mobi", ".azw3", ".djvu", ".fb2"], nazwa: "E-booki"),
        Category(rola: .biblioteka, sub: "Audiobooki", roz: [".m4b"], nazwa: "Audiobooki"),
        Category(rola: .biblioteka, sub: "Muzyka", roz: [".mp3"], nazwa: "Muzyka"),
        Category(rola: .zabawy, sub: "Filmy", roz: [".mkv"], nazwa: "Filmy"),
        Category(rola: .fotografia, sub: "{rok}", roz: foto, nazwa: "Zdjęcia i filmy"),
        Category(rola: .fotografia, sub: "{rok}", roz: [".png", ".webp", ".gif"],
                 regex: "(?i)^(img|dsc|dscn|pxl|photo|zdjecie|vid)[_ -]?[0-9]", nazwa: "Zdjęcia (PNG z aparatu)"),
        Category(rola: .inbox, sub: "Nagrania głosowe", subK: "Nagrania_glosowe", roz: [".m4a", ".aac", ".caf", ".amr"], nazwa: "Nagrania głosowe"),
        Category(rola: .stare, sub: "Pliki tymczasowe", roz: [".tmp", ".part", ".crdownload", ".download", ".partial"], nazwa: "Pliki tymczasowe"),
        Category(rola: .stare, sub: "Instalatory", roz: [".exe", ".msi", ".dmg", ".pkg"], nazwa: "Instalatory"),
        Category(rola: .przejrzenia, sub: "Archiwa", roz: [".zip", ".rar", ".7z", ".tar", ".gz"], nazwa: "Archiwa"),
    ]

    /// Foldery-zbieracze — rozpakowywane, nigdy nie są celem.
    static let messyNames: Set<String> = ["pobrane", "downloads", "nowy folder", "new folder", "bez nazwy", "bez tytulu",
                                          "untitled folder", "rozne", "inne", "misc", "inbox", "do posortowania",
                                          "temp", "tmp", "smietnik", "wszystko", "rzeczy", "dokumenty", "documents"]

    /// Własny folder użytkownika o takiej nazwie przejmuje rolę (np. „Uczelnia” zamiast nowego „Studia”).
    static let roleSynonyms: [Rola: [String]] = [
        .studia: ["studia", "uczelnia", "studies", "university", "uni", "szkola", "school", "nauka", "college"],
        .praca: ["praca", "work", "job", "firma"],
        .fotografia: ["zdjecia", "photos", "foto", "fotografia", "fotki"],
        .biblioteka: ["ksiazki", "books", "ebooki", "e-booki", "biblioteka", "lektury"],
        .projekty: ["projekty", "projects"],
        .zabawy: ["rozrywka", "memy", "fun"],
        .tworczosc: ["tworczosc", "grafika", "design", "muzyka wlasna"],
        .dokumenty: ["wazne", "wazne dokumenty", "papiery", "urzedowe", "sprawy urzedowe"],
        .archiwum: ["archiwum", "archive", "stare"],
    ]

    /// Słowa „pojęć” dla typowych folderów życiowych (dopasowanie po nazwie folderu użytkownika).
    static let conceptWords: [(nazwy: [String], slowa: [String])] = [
        (["mieszkanie", "dom", "home", "mieszkanie i dom", "najem"], ["czynsz*", "prad", "pradu", "gaz", "gazu", "najem", "najmu",
            "wynajem*", "administracj*", "wspolnot*", "rachunek za"]),
        (["auto", "samochod", "car"], ["oc", "ac", "przeglad*", "mechanik*", "paliwo", "rejestracj*", "tankowani*"]),
        (["zdrowie", "health", "lekarz", "medyczne"], ["recepta", "recepty", "skierowani*", "wyniki badan", "badani*", "lekarz*", "przychodni*"]),
        (["podroze", "travel", "wyjazdy"], ["bilet*", "boarding pass*", "booking*", "rezerwacj*", "hotel*", "itinerary"]),
        (["finanse", "bank", "finances", "pieniadze"], ["faktur*", "invoice*", "pit", "przelew*", "wyciag*", "statement", "podatk*"]),
        (["praca", "work", "job", "firma"], ["raport*", "brief*", "kampani*", "spotkani*", "meeting*", "klient*", "budzet*", "oferta"]),
    ]

    /// Rodzaje dokumentów — nie świadczą o temacie folderu.
    static let docTypeWords: Set<String> = ["umowa", "umowy", "faktura", "faktury", "rachunek", "rachunki", "protokol",
        "aneks", "potwierdzenie", "zaswiadczenie", "agreement", "contract", "invoice", "raport", "report", "notatka",
        "prezentacja", "wniosek", "pismo", "formularz", "signed", "podpisany", "podpisana"]

    // MARK: -

    static func usable(_ c: FolderCard) -> Bool {
        c.ochrona != "KLODKA" && c.ochrona != "WYSOKA" && !c.sygnaly.contains("APLIKACJA") && c.klodki_w_srodku == 0
    }

    static func topName(_ path: String) -> String { String(path.split(separator: "/").first ?? "") }

    /// Faktyczne foldery ról: nazwy z profilu albo istniejący folder użytkownika o pasującej nazwie.
    public static func folders(for scan: Scan, profile: Profile) -> [Rola: String] {
        var out: [Rola: String] = [:]
        for r in Rola.allCases { if let f = profile.folder(r) { out[r] = f } }
        guard profile.uczZFolderow else { return out }
        for c in scan.foldery where c.gl == 1 && usable(c) {
            let n = Util.fold(c.sciezka)
            if messyNames.contains(n) { continue }
            for (r, syn) in roleSynonyms where profile.wlaczona(r) && syn.contains(n) {
                if r == .dokumenty || r == .inbox { continue }
                out[r] = c.sciezka
            }
        }
        return out
    }

    /// Reguły „Twoje foldery”: wyrazy z nazw folderów i przykładowych plików → najgłębszy folder, w którym występują.
    public static func ownFolderRules(_ scan: Scan) -> (tokens: [Rule], concepts: [Rule]) {
        let byPath = Dictionary(scan.foldery.map { ($0.sciezka, $0) }, uniquingKeysWith: { a, _ in a })
        func eligible(_ c: FolderCard) -> Bool {
            let parts = c.sciezka.split(separator: "/").map(String.init)
            if messyNames.contains(Util.fold(parts[0])) { return false }
            var p = ""
            for part in parts { p = Util.join(p, part); if let a = byPath[p], !usable(a) { return false } }
            return true
        }
        var owners: [String: Set<String>] = [:]
        for c in scan.foldery where eligible(c) {
            var toks = Set(Util.significantTokens(Util.base(c.sciezka)))
            // Z przykładowych plików bierzemy wyrazy tematyczne, nie rodzaje dokumentów („umowa najmu” → „najmu”, nie „umowa”).
            for ex in c.przyklady {
                toks.formUnion(Util.significantTokens(Util.stem(Util.base(ex))).filter { !docTypeWords.contains($0) })
            }
            for t in toks { owners[t, default: []].insert(c.sciezka) }
        }
        var assigned: [String: [String]] = [:]
        for (t, paths) in owners.sorted(by: { $0.key < $1.key }) {
            let deepest = paths.max { $0.count < $1.count }!
            // wszystkie na jednej ścieżce przodek→potomek, inaczej wyraz jest niejednoznaczny
            guard paths.allSatisfy({ Util.within(deepest, $0) }) else { continue }
            assigned[deepest, default: []].append(Util.stemPattern(t))
        }
        var rules: [Rule] = []
        var n = 1
        for (path, words) in assigned.sorted(by: { ($0.key.split(separator: "/").count, $0.key) > ($1.key.split(separator: "/").count, $1.key) }) {
            rules.append(Rule(id: String(format: "T%02d", n), nazwa: "Twój folder: \(path)",
                              gdy: Condition(slowa: words.sorted()), cel: path)); n += 1
        }
        // Pojęcia dla folderów pierwszego poziomu (np. „Mieszkanie” ← czynsz, prąd).
        var concepts: [Rule] = []
        for c in scan.foldery where c.gl == 1 && usable(c) {
            let name = Util.fold(c.sciezka)
            if messyNames.contains(name) { continue }
            if let k = conceptWords.first(where: { $0.nazwy.contains(name) }) {
                concepts.append(Rule(id: String(format: "T%02d", n), nazwa: "Twój folder: \(c.sciezka)",
                                     gdy: Condition(slowa: k.slowa), cel: c.sciezka)); n += 1
            }
        }
        return (tokens: rules, concepts: concepts)
    }

    public static func rules(for scan: Scan, profile: Profile) -> [Rule] {
        let roles = folders(for: scan, profile: profile)
        // Klucz → nazwa dokładnie taka jak na dysku / w profilu (wielkość liter, NFC/NFD).
        var canon: [String: String] = [:]
        for r in roles.values { canon[Util.nameKey(r)] = r }
        for r in Util.allowedRoots(scan) { canon[Util.nameKey(r)] = r }
        var out: [Rule] = []
        // 1) wyuczone (folder główny przepisany na nazwę z dysku, np. „Mieszkanie” → „mieszkanie”)
        for (i, l) in profile.nauczone.enumerated() {
            let top = topName(l.cel)
            guard let real = canon[Util.nameKey(top)] else { continue }
            let cel = real + l.cel.dropFirst(top.count)
            out.append(Rule(id: String(format: "N%02d", i + 1), nazwa: "Nauczone: \(l.przyklad)",
                            gdy: Condition(rozszerzenia: l.roz.isEmpty ? nil : l.roz, slowa: l.slowa), cel: cel))
        }
        let own: (tokens: [Rule], concepts: [Rule]) = profile.uczZFolderow ? ownFolderRules(scan) : ([], [])
        var n = 1
        var extrasDone = Set<Rola>()
        func kw(_ c: Category) -> Rule? {
            guard let root = roles[c.rola] else { return nil }
            defer { n += 1 }
            return Rule(id: String(format: "A%02d", n), nazwa: c.nazwa,
                        gdy: Condition(slowa: c.slowa.isEmpty ? nil : c.slowa, regex: c.regex), cel: c.cel(profile, root))
        }
        // 2) hasła i zrzuty, 3) pojęcia Twoich folderów (Mieszkanie ← czynsz), 4) mocne dokumenty, 5) Twoje foldery
        out += keywordCats.filter { $0.faza == 0 }.compactMap(kw)
        out += own.concepts
        out += keywordCats.filter { $0.faza == 1 }.compactMap(kw)
        out += own.tokens
        // 6) pozostałe słowa kluczowe (+ dodatkowe słowa z profilu tuż przed kategorią swojej roli)
        for c in keywordCats where c.faza == 2 {
            guard let root = roles[c.rola] else { continue }
            if !extrasDone.contains(c.rola), let extra = profile.slowa[c.rola.rawValue], !extra.isEmpty {
                out.append(Rule(id: String(format: "A%02d", n), nazwa: "\(c.rola.etykieta) (Twoje słowa)",
                                gdy: Condition(slowa: extra), cel: root)); n += 1
                extrasDone.insert(c.rola)
            }
            if let r = kw(c) { out.append(r) }
        }
        for (k, extra) in profile.slowa.sorted(by: { $0.key < $1.key }) {
            guard let r = Rola(rawValue: k), !extrasDone.contains(r), let root = roles[r], !extra.isEmpty else { continue }
            out.append(Rule(id: String(format: "A%02d", n), nazwa: "\(r.etykieta) (Twoje słowa)", gdy: Condition(slowa: extra), cel: root)); n += 1
        }
        // 4) rozszerzenia
        for c in extCats {
            guard let root = roles[c.rola] else { continue }
            out.append(Rule(id: String(format: "A%02d", n), nazwa: c.nazwa,
                            gdy: Condition(rozszerzenia: c.roz, regex: c.regex), cel: c.cel(profile, root))); n += 1
        }
        return out
    }

    static func category(forFolder c: FolderCard, profile: Profile, roles: [Rola: String]) -> String? {
        let name = Util.base(c.sciezka)
        let year = String((c.daty?.do ?? Util.day(Date())).prefix(4))
        if c.sygnaly.contains("KOD") { return roles[.aplikacje] }
        if c.sygnaly.contains("SESJA_ZDJEC") || c.sygnaly.contains("RAW_JPG") { return roles[.fotografia].map { Util.join($0, year) } }
        if c.sygnaly.contains("PROJEKT"), c.rozszerzenia.keys.contains(where: { [".als", ".band", ".logicx", ".flp"].contains($0) }) {
            return roles[.tworczosc].map { Util.join($0, profile.sub("Muzyka")) }
        }
        for k in keywordCats where k.regex == nil && k.slowa.contains(where: { Util.matchesKeyword(name, $0) }) {
            guard let root = roles[k.rola] else { return nil }
            return k.cel(profile, root).replacingOccurrences(of: "/{rok}", with: "/\(year)")
        }
        for (r, extra) in profile.slowa where extra.contains(where: { Util.matchesKeyword(name, $0) }) {
            if let r = Rola(rawValue: r), let root = roles[r] { return root }
        }
        // Dominujące rozszerzenie (≥ 80% i co najmniej 3 pliki).
        let total = c.rozszerzenia.values.reduce(0, +)
        guard c.pliki_lacznie >= 3, total > 0 else { return nil }
        for k in extCats where k.regex == nil {
            let cnt = c.rozszerzenia.filter { k.roz.contains($0.key) }.values.reduce(0, +)
            if Double(cnt) / Double(total) >= 0.8 {
                if [.stare, .przejrzenia, .inbox].contains(k.rola) { return nil }
                guard let root = roles[k.rola] else { return nil }
                if k.rola == .fotografia { return Util.join(root, year) }
                return k.cel(profile, root)
            }
        }
        return nil
    }

    public static func plan(for scan: Scan, profile: Profile = .komputer) -> Plan {
        var p = Plan(skan_id: scan.skan_id, opis: "Automatyczna propozycja Porządku (bez AI)")
        let roles = folders(for: scan, profile: profile)
        p.reguly = rules(for: scan, profile: profile)
        p.domyslnie_dla_luznych = roles[.inbox] ?? "00_INBOX"
        let byPath = Dictionary(scan.foldery.map { ($0.sciezka, $0) }, uniquingKeysWith: { a, _ in a })
        let roleFolders = Set(roles.values.map(Util.nameKey))
        for c in scan.foldery where c.gl == 1 {
            if c.ochrona == "KLODKA" || c.sygnaly.contains("APLIKACJA") || c.klodki_w_srodku > 0 { continue }
            if roleFolders.contains(Util.nameKey(c.sciezka)) { continue }   // folder użytkownika pełniący rolę zostaje
            let name = Util.base(c.sciezka)
            if messyNames.contains(Util.fold(name)) && c.ochrona != "WYSOKA" {
                p.foldery.append(FolderDecision(id: c.id, sciezka: c.sciezka, decyzja: "ROZPAKUJ",
                                                uzasadnienie: "Folder-zbieracz — rozdzielam zawartość"))
                for sub in c.podfoldery {
                    guard let s = byPath[Util.join(c.sciezka, sub)], s.ochrona != "KLODKA", s.klodki_w_srodku == 0,
                          let cat = category(forFolder: s, profile: profile, roles: roles) else { continue }
                    p.foldery.append(FolderDecision(id: s.id, sciezka: s.sciezka, decyzja: "PRZENIES_W_CALOSCI",
                                                    cel: Util.join(cat, sub), uzasadnienie: "Całość pasuje do kategorii"))
                }
                continue
            }
            if profile.przenosFoldery, let cat = category(forFolder: c, profile: profile, roles: roles) {
                p.foldery.append(FolderDecision(id: c.id, sciezka: c.sciezka, decyzja: "PRZENIES_W_CALOSCI",
                                                cel: Util.join(cat, name), uzasadnienie: "Całość pasuje do kategorii"))
            }
        }
        // Plan automatyczny nigdy nie może zablokować całości błędem: reguły i decyzje,
        // których cel nie przeszedłby walidacji (np. nietypowa nazwa folderu), są pomijane.
        let roots = Set(Util.allowedRoots(scan))
        func ok(_ cel: String) -> Bool {
            Util.relProblem(cel.replacingOccurrences(of: "{rok}", with: "2000")) == nil
                && RuleText.templateProblem(cel) == nil   // folder „Muzyka {stare}” nie może być celem reguły
                && roots.contains(cel.split(separator: "/").first.map(String.init) ?? "")
        }
        // Reguła nie może celować do folderu, który ten sam plan przenosi w całości.
        let moved = p.foldery.filter { $0.decyzja == "PRZENIES_W_CALOSCI" }.compactMap(\.sciezka)
        p.reguly = p.reguly.filter { r in ok(r.cel) && !moved.contains { Util.within(r.cel, $0) } }
        p.foldery = p.foldery.filter { $0.cel.map(ok) ?? true }
        if let d = p.domyslnie_dla_luznych, d != "ZOSTAW", !ok(d) { p.domyslnie_dla_luznych = "ZOSTAW" }
        return p
    }
}
