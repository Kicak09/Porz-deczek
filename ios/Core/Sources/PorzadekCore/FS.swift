import Foundation

/// Jedyne miejsce, które zmienia pliki. Nic tu nie usuwa plików użytkownika:
/// przenoszenie odmawia, gdy cel istnieje (brak nadpisywania), a usunąć można
/// wyłącznie PUSTY folder (używane tylko przy cofaniu, dla folderów utworzonych przez aplikację).
public struct FS {
    public let root: URL
    let fm = FileManager.default

    public init(root: URL) { self.root = root.standardizedFileURL }

    public func url(_ rel: String) -> URL {
        rel.isEmpty ? root : root.appendingPathComponent(rel)
    }

    public func exists(_ rel: String) -> Bool {
        fm.fileExists(atPath: url(rel).path)
    }

    public func isDir(_ rel: String) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: url(rel).path, isDirectory: &d) && d.boolValue
    }

    public struct Entry {
        public var name: String
        public var isDir: Bool
        public var isPackage: Bool
        public var isLink: Bool
        public var size: Int64
        public var mtime: Double
    }

    /// Zawartość folderu (bez ukrytych), tylko metadane — nigdy nie otwiera plików.
    public func list(_ rel: String) -> [Entry] {
        let base = url(rel)
        guard let names = try? fm.contentsOfDirectory(atPath: base.path) else { return [] }
        var out: [Entry] = []
        for n in names.sorted() where !n.hasPrefix(".") {
            if let e = entry(Util.join(rel, n)) { out.append(e) }
        }
        return out
    }

    public func entry(_ rel: String) -> Entry? {
        let u = url(rel)
        guard let a = try? fm.attributesOfItem(atPath: u.path) else { return nil }
        let type = a[.type] as? FileAttributeType
        let isLink = type == .typeSymbolicLink
        let isDir = type == .typeDirectory
        let size = (a[.size] as? NSNumber)?.int64Value ?? 0
        let mtime = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let name = Util.base(rel)
        var pkg = isDir && Heur.packageExt.contains(Util.ext(name))
        #if canImport(Darwin)
        if isDir, !pkg, let v = try? u.resourceValues(forKeys: [.isPackageKey]), v.isPackage == true { pkg = true }
        #endif
        return Entry(name: name, isDir: isDir, isPackage: pkg, isLink: isLink, size: size, mtime: mtime)
    }

    public func isEmptyDir(_ rel: String) -> Bool {
        guard isDir(rel), let names = try? fm.contentsOfDirectory(atPath: url(rel).path) else { return false }
        return names.isEmpty
    }

    /// Tworzy brakujące foldery; zwraca listę UTWORZONYCH (od najpłytszego).
    @discardableResult
    public func mkdirs(_ rel: String, created onCreate: ((String) -> Void)? = nil) throws -> [String] {
        var created: [String] = []
        var cur = ""
        for part in rel.split(separator: "/") {
            cur = Util.join(cur, String(part))
            if exists(cur) {
                if !isDir(cur) { throw PError("„\(cur)” istnieje i nie jest folderem") }
                continue
            }
            try fm.createDirectory(at: url(cur), withIntermediateDirectories: false)
            created.append(cur); onCreate?(cur)   // od razu do dziennika — także gdy następny poziom się nie uda
        }
        return created
    }

    /// Przeniesienie bez nadpisywania. Rzuca błąd, jeśli cel istnieje.
    public func move(_ src: String, _ dst: String) throws {
        if exists(dst) { throw PError("cel „\(dst)” już istnieje — nie nadpisuję") }
        let s = url(src), d = url(dst)
        #if canImport(Darwin)
        var coordErr: NSError?
        var moveErr: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: s, options: .forMoving, writingItemAt: d, options: .forMerging,
            error: &coordErr) { s2, d2 in
            do {
                try fm.moveItem(at: s2, to: d2)
            } catch { moveErr = error }
        }
        if let e = coordErr { throw e }
        if let e = moveErr { throw e }
        #else
        try fm.moveItem(at: s, to: d)
        #endif
    }

    /// Przyjęcie pliku z zewnątrz („Udostępnij → Porządek”). Nigdy nie nadpisuje (zajęta nazwa → „(1)”).
    /// `move` tylko dla własnej kopii aplikacji (Documents/Inbox); pliki z innych miejsc są kopiowane, oryginał zostaje.
    public func importFile(from src: URL, to rel: String, move: Bool) throws -> String {
        let dst = freePath(rel)
        _ = try mkdirs(Util.parent(dst))
        if move { try fm.moveItem(at: src, to: url(dst)) } else { try fm.copyItem(at: src, to: url(dst)) }
        return dst
    }

    /// Usuwa folder WYŁĄCZNIE gdy jest pusty (cofanie: foldery utworzone przez aplikację).
    public func removeEmptyDir(_ rel: String) -> Bool {
        guard isEmptyDir(rel) else { return false }
        do { try fm.removeItem(at: url(rel)); return true } catch { return false }
    }

    /// Wolna ścieżka obok `rel`: „x.pdf” → „x (1).pdf”, z uwzględnieniem zarezerwowanych kluczy.
    public func freePath(_ rel: String, reserved: Set<String> = [], label: String? = nil) -> String {
        let dir = Util.parent(rel), name = Util.base(rel)
        func taken(_ r: String) -> Bool { exists(r) || reserved.contains(Util.nameKey(r)) }
        if !taken(rel) && label == nil { return rel }
        var n = 1
        while true {
            let cand = Util.join(dir, Util.variant(name, n, label: label))
            if !taken(cand) { return cand }
            n += 1
        }
    }

    /// Zapis własnego pliku aplikacji (dane, dziennik) — nigdy pliku użytkownika.
    public static func writeAtomic(_ data: Data, to u: URL) throws {
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: u, options: .atomic)
    }
}

public struct PError: Error, LocalizedError, CustomStringConvertible {
    public let msg: String
    public init(_ m: String) { msg = m }
    public var errorDescription: String? { msg }
    public var description: String { msg }
}

public func describe(_ e: Error) -> String {
    if let p = e as? PError { return p.msg }
    let ns = e as NSError
    switch (ns.domain, ns.code) {
    case (NSCocoaErrorDomain, NSFileWriteFileExistsError): return "cel już istnieje"
    case (NSCocoaErrorDomain, NSFileNoSuchFileError), (NSCocoaErrorDomain, NSFileReadNoSuchFileError):
        return "plik nie istnieje (może został przeniesiony)"
    case (NSCocoaErrorDomain, NSFileWriteNoPermissionError), (NSCocoaErrorDomain, NSFileReadNoPermissionError):
        return "brak uprawnień do tego miejsca"
    case (NSCocoaErrorDomain, NSFileWriteOutOfSpaceError): return "brak miejsca"
    default: return ns.localizedDescription
    }
}
