import Foundation

/// Formaty plików zgodne z Porządkiem na komputer (skan.json / plan.json),
/// dzięki czemu ten sam prompt dla AI i te same plany działają na obu.

public struct Root: Codable, Equatable {
    public var id: String
    public var sciezka: String
    public var rola: String = "balagan"
    public var chmura: String? = nil
    public var prywatny: Bool = false
}

public struct DateRange: Codable, Equatable {
    public var od: String
    public var `do`: String
}

public struct FolderCard: Codable, Equatable {
    public var id: String
    public var k: String
    public var sciezka: String
    public var gl: Int
    public var pliki_bezp: Int
    public var pliki_lacznie: Int
    public var mb_lacznie: Double
    public var podfoldery: [String]
    public var rozszerzenia: [String: Int]
    public var daty: DateRange?
    public var przyklady: [String]
    public var tylko_online: Int = 0
    public var sygnaly: [String]
    public var ochrona: String
    public var zwiniety: Bool
    public var klodki_w_srodku: Int
    public var prywatny: Bool = false
}

public struct LooseFile: Codable, Equatable {
    public var id: String
    public var k: String
    public var nazwa: String
    public var roz: String
    public var b: Int64
    public var mod: String
    public var online: Bool = false
    public var prywatny: Bool = false
}

public struct Skipped: Codable, Equatable {
    public var sciezka: String
    public var powod: String
}

public struct ScanStats: Codable, Equatable {
    public var folderow: Int
    public var plikow: Int
    public var kart_folderow: Int
    public var luznych: Int
    public var pominiete_wizytowki_glebokie: Int
    public var czas_s: Double
}

public struct Scan: Codable, Equatable {
    public var format: String = "porzadek.skan"
    public var wersja: Int = 1
    public var skan_id: String
    public var utworzono: String
    public var system: String
    public var cel_bazowy: String
    public var struktura: [String]
    public var korzenie: [Root]
    public var foldery: [FolderCard]
    public var luzne_pliki: [LooseFile]
    public var luzne_agregaty: [String] = []
    public var pominiete: [Skipped]
    public var statystyki: ScanStats
}

public struct Condition: Codable, Equatable {
    public var zrodla: [String]?
    public var rozszerzenia: [String]?
    public var slowa: [String]?
    public var regex: String?
    public var mod_od: String?
    public var mod_do: String?
    public init(zrodla: [String]? = nil, rozszerzenia: [String]? = nil, slowa: [String]? = nil,
                regex: String? = nil, mod_od: String? = nil, mod_do: String? = nil) {
        self.zrodla = zrodla; self.rozszerzenia = rozszerzenia; self.slowa = slowa
        self.regex = regex; self.mod_od = mod_od; self.mod_do = mod_do
    }
}

public struct Rule: Codable, Equatable {
    public var id: String
    public var nazwa: String?
    public var gdy: Condition
    public var cel: String
    public init(id: String, nazwa: String? = nil, gdy: Condition, cel: String) {
        self.id = id; self.nazwa = nazwa; self.gdy = gdy; self.cel = cel
    }
}

public struct FolderDecision: Codable, Equatable {
    public var id: String
    public var sciezka: String?
    public var decyzja: String
    public var cel: String?
    public var uzasadnienie: String?
    public init(id: String, sciezka: String? = nil, decyzja: String, cel: String? = nil, uzasadnienie: String? = nil) {
        self.id = id; self.sciezka = sciezka; self.decyzja = decyzja; self.cel = cel; self.uzasadnienie = uzasadnienie
    }
}

public struct FileException: Codable, Equatable {
    public var id: String
    public var decyzja: String
    public var cel: String?
    public var uzasadnienie: String?
    public init(id: String, decyzja: String, cel: String? = nil, uzasadnienie: String? = nil) {
        self.id = id; self.decyzja = decyzja; self.cel = cel; self.uzasadnienie = uzasadnienie
    }
}

public struct Plan: Codable, Equatable {
    public var format: String = "porzadek.plan"
    public var wersja: Int = 1
    public var skan_id: String
    public var opis: String?
    public var foldery: [FolderDecision] = []
    public var reguly: [Rule] = []
    public var domyslnie_dla_luznych: String? = "ZOSTAW"
    public var wyjatki_plikow: [FileException] = []
    public init(skan_id: String, opis: String? = nil) { self.skan_id = skan_id; self.opis = opis }
}

// MARK: - Operacje (wynik kompilacji planu: dokładnie to, co pokazuje podgląd i co zostanie wykonane)

public enum OpKind: String, Codable { case folder, file }

public enum OpStatus: String, Codable {
    case ok = "OK"
    case zostaw = "ZOSTAW"
    case rozpakuj = "ROZPAKUJ"
    case blad = "BLAD"
    case zablokowane = "ZABLOKOWANE"
    case nieaktualne = "NIEAKTUALNE"
}

public struct Op: Codable, Equatable, Identifiable {
    public var id: String              // rid: F0001, P0001, R:F0003:nazwa
    public var kind: OpKind
    public var src: String             // ścieżka względna wobec korzenia
    public var dst: String?            // ścieżka względna wobec korzenia (pełna, z nazwą)
    public var decyzja: String         // PRZENIES_W_CALOSCI / ROZPAKUJ / ZOSTAW / PRZENIES
    public var status: OpStatus
    public var powod: String
    public var zrodlo: String          // skąd decyzja: plan, reguła R3, wyjątek, domyślnie, razem z …, ręcznie
    public var bajty: Int64
    public var mod: Double             // mtime (sekundy) do sprawdzenia aktualności
    public var towarzyszy: String?
    public var odblokowywalne: Bool = false
    public var nowaNazwa: String? = nil  // nazwa nadana ręcznie (zmiana nazwy)

    public var wykonywalna: Bool { status == .ok && dst != nil && dst != src }
}

public struct Override: Codable, Equatable {
    public var zostaw: Bool = false
    public var cel: String? = nil      // folder docelowy (plik) albo pełna ścieżka (folder)
    public var odblokuj: Bool = false
    public var nazwa: String? = nil     // nowa nazwa pliku/folderu; działa też z „zostaw” (zmiana w miejscu)
    public init(zostaw: Bool = false, cel: String? = nil, odblokuj: Bool = false, nazwa: String? = nil) {
        self.zostaw = zostaw; self.cel = cel; self.odblokuj = odblokuj; self.nazwa = nazwa
    }
}

public struct Compiled: Equatable {
    public var bledy: [String]
    public var ostrzezenia: [String]
    public var ops: [Op]
    public var hash: String
    public var wykonywalne: [Op] { ops.filter { $0.wykonywalna } }
}
