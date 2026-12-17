import Foundation

/// Heurystyki: sygnały, ochrona, foldery aplikacji, pliki towarzyszące, kategorie.
public enum Heur {
    public static let lockNames: Set<String> = ["_nie_ruszaj.txt", "_nie_ruszaj", ".nieruszaj", "_do_not_touch.txt"]

    /// Folder-paczka traktowany jak jeden plik.
    public static let packageExt: Set<String> = [
        ".pages", ".numbers", ".key", ".band", ".logicx", ".imovielibrary", ".theater", ".photoslibrary",
        ".app", ".bundle", ".rtfd", ".fcpbundle", ".garageband", ".playground", ".swiftpm", ".xcodeproj",
        ".xcworkspace", ".scriptable", ".shortcut", ".lrlibrary", ".lrdata", ".nb", ".goodnotes",
    ]

    /// Foldery aplikacji widoczne w „Na moim iPhonie” — należą do innych aplikacji, nie ruszamy.
    public static let appFolders: Set<String> = [
        "garageband", "garageband dla ios", "garageband for ios", "vlc", "pages", "numbers", "keynote",
        "imovie", "clips", "skróty", "skroty", "shortcuts", "goodnotes", "goodnotes 5", "goodnotes 6",
        "notability", "documents", "infuse", "pdf expert", "procreate", "lumafusion", "ferrite",
        "scriptable", "a-shell", "pythonista", "working copy", "kindle", "books", "książki", "ksiazki",
        "readdle", "dropbox", "google drive", "microsoft word", "word", "excel", "powerpoint",
        "onenote", "adobe acrobat", "acrobat", "telegram", "whatsapp", "signal", "spark", "outlook",
        "porządek", "porzadek", "anki", "ankimobile", "nplayer", "vlc media player", "musicbox",
        "shapr3d", "nomad sculpt", "codea", "textastic", "obsidian", "logseq", "zotero", "marginnote",
        "playgrounds", "swift playgrounds", "cubasis", "beatmaker", "koala", "auxy", "ableton note",
        "freeform", "audioshare", "files", "pliki",
    ]

    public static let rawExt: Set<String> = [".raf", ".cr2", ".cr3", ".nef", ".arw", ".dng", ".orf", ".rw2"]
    public static let imageExt: Set<String> = [".jpg", ".jpeg", ".heic", ".heif", ".png", ".webp", ".gif", ".tif", ".tiff"]
    public static let videoExt: Set<String> = [".mov", ".mp4", ".m4v", ".avi", ".mkv"]
    public static let projectExt: Set<String> = [
        ".als", ".band", ".logicx", ".flp", ".ptx", ".prproj", ".aep", ".psd", ".afphoto", ".afdesign",
        ".procreate", ".blend", ".scad", ".f3d", ".fcpbundle", ".imovieproj", ".sketch", ".fig", ".kra", ".xcf",
    ]
    public static let codeMarkers: Set<String> = [
        ".git", "package.json", "package.swift", "pubspec.yaml", "build.gradle", "settings.gradle",
        "cargo.toml", "pyproject.toml", "requirements.txt", "setup.py", "go.mod", "gemfile",
        "composer.json", "makefile", "cmakelists.txt", ".gitattributes", ".github", ".gitignore",
    ]
    public static let codeExt: Set<String> = [
        ".py", ".js", ".ts", ".tsx", ".jsx", ".swift", ".kt", ".java", ".c", ".cpp", ".h", ".cs",
        ".go", ".rs", ".rb", ".php", ".dart", ".html", ".css", ".vue", ".sh", ".lua", ".gd",
    ]
    static let repoNameRE = try! NSRegularExpression(pattern: "(-|_)(main|master|develop|v?\\d+(\\.\\d+){1,3})$", options: [.caseInsensitive])
    static let seqRE = try! NSRegularExpression(pattern: "^(img|dsc|dscf|dsc_|_dsc|pxl|mvimg|vid|gopr|p\\d{3})[_-]?\\d{2,}", options: [.caseInsensitive])

    /// Pliki towarzyszące: jadą tam, gdzie plik główny.
    public static let sidecarAppended: Set<String> = [".asd", ".xmp", ".aae", ".srt", ".vtt", ".lrv", ".thm", ".cue", ".lrc", ".sub", ".idx", ".pkf", ".reapeaks"]
    public static let sidecarSameStem: Set<String> = [".xmp", ".aae", ".srt", ".vtt", ".lrv", ".thm", ".cue", ".lrc", ".sub", ".idx"]
    public static let livePhotoMain: Set<String> = [".heic", ".heif", ".jpg", ".jpeg"]

    /// Zwraca nazwę pliku głównego dla pliku towarzyszącego (spośród `names` w tym samym folderze).
    public static func mainFor(_ name: String, among names: [String]) -> String? {
        let keys = Dictionary(names.map { (Util.nameKey($0), $0) }, uniquingKeysWith: { a, _ in a })
        let e = Util.ext(name)
        // „utwor.wav.asd” → „utwor.wav”
        if sidecarAppended.contains(e) {
            let main = Util.stem(name)
            if !Util.ext(main).isEmpty, let m = keys[Util.nameKey(main)], m != name { return m }
        }
        let st = Util.nameKey(Util.stem(name))
        func sameStem(_ exts: Set<String>) -> String? {
            names.first { n in
                n != name && Util.nameKey(Util.stem(n)) == st && exts.contains(Util.ext(n))
            }
        }
        // „IMG_1234.AAE” / „film.srt” → plik o tym samym rdzeniu (nie inny plik towarzyszący)
        if sidecarSameStem.contains(e) {
            let mains = names.filter { n in
                n != name && Util.nameKey(Util.stem(n)) == st && !sidecarSameStem.contains(Util.ext(n))
                    && !sidecarAppended.contains(Util.ext(n))
            }
            if let m = mains.first(where: { livePhotoMain.contains(Util.ext($0)) }) ?? mains.first { return m }
        }
        // Zdjęcie na żywo: „IMG_1234.MOV” towarzyszy „IMG_1234.HEIC”
        if e == ".mov", let m = sameStem(livePhotoMain) { return m }
        return nil
    }

    public static func isAppFolder(_ name: String) -> Bool {
        appFolders.contains(Util.nameKey(name))
    }

    /// Sygnały z bezpośredniej zawartości folderu.
    public static func preSignals(names: [String], dirNames: [String]) -> Set<String> {
        var s = Set<String>()
        let lower = Set((names + dirNames).map { Util.nameKey($0) })
        if !lower.isDisjoint(with: lockNames) { s.insert("KLODKA") }
        if !lower.isDisjoint(with: codeMarkers) { s.insert("KOD") }
        let exts = names.map { Util.ext($0) }
        if lower.contains(where: { $0.hasPrefix("readme") }) && (exts.contains(where: { codeExt.contains($0) })
            || dirNames.contains(where: { ["src", "lib", "app", "docs", "scripts"].contains(Util.nameKey($0)) })) {
            s.insert("KOD")
        }
        if exts.contains(where: { projectExt.contains($0) }) { s.insert("PROJEKT") }
        if dirNames.contains(where: { packageExt.contains(Util.ext($0)) && projectExt.contains(Util.ext($0)) }) { s.insert("PROJEKT") }
        let raw = exts.filter { rawExt.contains($0) }.count
        let img = exts.filter { imageExt.contains($0) }.count
        if raw > 0 && img > 0 { s.insert("RAW_JPG") }
        return s
    }

    public static func postSignals(_ sig: Set<String>, folderName: String, total: Int, mtMin: Double?, mtMax: Double?,
                                   exts: [String: Int], sample: [String]) -> Set<String> {
        var s = sig
        let r = NSRange(folderName.startIndex..., in: folderName)
        if repoNameRE.firstMatch(in: folderName, range: r) != nil, exts.keys.contains(where: { codeExt.contains($0) }) {
            s.insert("KOD")
        }
        if total >= 1, let mx = mtMax, mx < Date().timeIntervalSince1970 - 3 * 365.25 * 86400 { s.insert("STARE") }
        if total >= 10, let a = mtMin, let b = mtMax, b - a <= 3 * 86400 { s.insert("JEDNORODNE_DATY") }
        let sum = exts.values.reduce(0, +)
        if total >= 10, let top = exts.values.max(), Double(top) / Double(max(1, sum)) >= 0.8 { s.insert("JEDNORODNE_ROZSZ") }
        if sample.count >= 5 {
            let seq = sample.filter { n in seqRE.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)) != nil }.count
            if Double(seq) / Double(sample.count) >= 0.6 { s.insert("NAZWY_SEKWENCYJNE") }
        }
        let imgs = exts.filter { imageExt.contains($0.key) || videoExt.contains($0.key) || rawExt.contains($0.key) }.values.reduce(0, +)
        if total >= 10, Double(imgs) / Double(max(1, sum)) >= 0.8,
           s.contains("NAZWY_SEKWENCYJNE") || s.contains("JEDNORODNE_DATY") { s.insert("SESJA_ZDJEC") }
        return s
    }

    public static func protection(_ s: Set<String>) -> String {
        if s.contains("KLODKA") || s.contains("APLIKACJA") { return "KLODKA" }
        if !s.isDisjoint(with: ["RAW_JPG", "PROJEKT", "KOD", "SESJA_ZDJEC"]) { return "WYSOKA" }
        if !s.isDisjoint(with: ["JEDNORODNE_DATY", "JEDNORODNE_ROZSZ", "NAZWY_SEKWENCYJNE"]) { return "SREDNIA" }
        return "BRAK"
    }

    public static func collapses(_ level: String) -> Bool { level == "WYSOKA" || level == "KLODKA" }
}
