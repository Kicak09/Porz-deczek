import SwiftUI
import UIKit
import PorzadekCore

/// Miejsce do porządkowania: folder wybrany w Plikach (zakładka bezpieczeństwa) albo piaskownica.
struct Location: Codable, Identifiable, Equatable, Hashable {
    var id: String          // rootKey — stały klucz historii
    var name: String
    var bookmark: Data?     // nil = piaskownica
    var isSandbox: Bool { bookmark == nil }
}

struct Incoming: Identifiable {
    let id = UUID()
    var url: URL
    var ownCopy: Bool
    var cel: String
    var roots: [String]
    var zrodlo: String
}

struct Banner: Identifiable {
    let id = UUID()
    var title: String
    var text: String
}

enum Paths {
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var sandbox: URL { documents.appendingPathComponent("Piaskownica", isDirectory: true) }
    static var exports: URL { documents.appendingPathComponent("Eksport", isDirectory: true) }
    static var data: URL {
        let u = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Porzadek", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}

/// Licznik zadania w tle (iOS może je przerwać — wtedy kończymy je porządnie; dziennik i tak chroni stan).
final class BGTask: @unchecked Sendable {
    var id = UIBackgroundTaskIdentifier.invalid
    @MainActor func begin() {
        id = UIApplication.shared.beginBackgroundTask(withName: "porzadek") { [self] in MainActor.assumeIsolated { self.end() } }
    }
    @MainActor func end() {
        if id != .invalid { UIApplication.shared.endBackgroundTask(id); id = .invalid }
    }
}

enum Access {
    /// Wywoływane, gdy zakładka folderu się zestarzała i została odnowiona (zapisuje ją Store).
    nonisolated(unsafe) static var onRefresh: (@MainActor (String, Data) -> Void)?

    /// Daje dostęp do folderu na czas `body`. Zakładka z Plików wymaga start/stopAccessing.
    static func with<T>(_ loc: Location, _ body: (URL) throws -> T) throws -> T {
        guard let bm = loc.bookmark else {
            try FileManager.default.createDirectory(at: Paths.sandbox, withIntermediateDirectories: true)
            return try body(Paths.sandbox)
        }
        var stale = false
        let url: URL
        do { url = try URL(resolvingBookmarkData: bm, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) }
        catch { throw PError("nie mogę otworzyć folderu „\(loc.name)” — wybierz go ponownie (Foldery → Dodaj folder)") }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            let id = loc.id
            Task { @MainActor in Access.onRefresh?(id, fresh) }
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            throw PError("folder „\(loc.name)” jest niedostępny — wybierz go ponownie")
        }
        return try body(url)
    }
}

@MainActor
final class Store: ObservableObject {
    @Published var locations: [Location] = []
    @Published var currentId: String = "piaskownica"
    @Published var scan: Scan?
    @Published var plan: Plan?
    @Published var planSource = ""
    @Published var overrides: [String: Override] = [:]
    @Published var autoProtected: Set<String> = []
    @Published var compiled: Compiled?
    @Published var busy: String? {
        didSet { if busy == nil, let u = pendingURL { pendingURL = nil; DispatchQueue.main.async { self.receive(u) } } }
    }
    /// Plik udostępniony w trakcie innej pracy — przyjmiemy go, gdy praca się skończy.
    private var pendingURL: URL?
    /// Folder, dla którego policzono bieżący podgląd (wykonanie idzie DOKŁADNIE tam).
    private var compiledLoc: Location?
    @Published var progress: Double?
    @Published var banner: Banner?
    @Published var lastResult: OpSummary?
    @Published var history: [OpSummary] = []
    @Published var unfinished: [String] = []
    @Published var profile: Profile { didSet { saveProfile() } }
    @Published var needsOnboarding: Bool
    @Published var showPreview = false
    @Published var incoming: Incoming?
    @Published var protectTop: Bool {
        didSet { UserDefaults.standard.set(protectTop, forKey: "protectTop"); if plan != nil { recompile(resetProtection: true) } }
    }

    static weak var shared: Store?
    @Published var tab = 0
    private var planRaw: [String: Any]?
    private var compileToken = UUID()
    let hist = History(dataDir: Paths.data)
    static let sandboxLocation = Location(id: "piaskownica", name: "Piaskownica (próbna)", bookmark: nil)

    init() {
        if let d = UserDefaults.standard.data(forKey: "profile"), let p = try? JSONDecoder().decode(Profile.self, from: d) {
            profile = p; needsOnboarding = false
        } else { profile = .studentBezNumerow; needsOnboarding = true }
        protectTop = UserDefaults.standard.object(forKey: "protectTop") as? Bool ?? true
        if let d = UserDefaults.standard.data(forKey: "locations"),
           let l = try? JSONDecoder().decode([Location].self, from: d) { locations = l }
        if !locations.contains(where: { $0.isSandbox }) { locations.insert(Self.sandboxLocation, at: 0) }
        Access.onRefresh = { [weak self] id, data in
            guard let self, let i = self.locations.firstIndex(where: { $0.id == id }) else { return }
            self.locations[i].bookmark = data; self.saveLocations()
        }
        currentId = UserDefaults.standard.string(forKey: "current") ?? "piaskownica"
        if !locations.contains(where: { $0.id == currentId }) { currentId = "piaskownica" }
        try? FileManager.default.createDirectory(at: Paths.sandbox, withIntermediateDirectories: true)
        if (try? FileManager.default.contentsOfDirectory(atPath: Paths.sandbox.path))?.isEmpty ?? true {
            try? Sandbox.create(at: Paths.sandbox)
        }
        refreshHistory()
        Store.shared = self
        if UserDefaults.standard.bool(forKey: "quickRunPending") {
            UserDefaults.standard.set(false, forKey: "quickRunPending")
            DispatchQueue.main.async { self.quickRun() }
        }
    }

    func saveProfile() {
        if let d = try? JSONEncoder().encode(profile) { UserDefaults.standard.set(d, forKey: "profile") }
    }

    func finishOnboarding(_ p: Profile) {
        profile = p; needsOnboarding = false; clearScan()
    }

    /// Foldery, do których można skierować plik: role + Twoje foldery pierwszego poziomu.
    var targetRoots: [String] {
        guard let s = scan else { return profile.struktura }
        var out = Rola.allCases.compactMap { AutoPlanner.folders(for: s, profile: profile)[$0] }
        for r in Util.allowedRoots(s) where !out.contains(r) && !s.struktura.contains(r) { out.append(r) }
        return out
    }

    func learn(fileName: String, cel: String) {
        guard let r = Learn.rule(fileName: fileName, cel: cel) else { return }
        profile.nauczone.removeAll { $0.slowa == r.slowa && $0.roz == r.roz }
        profile.nauczone.append(r)
    }

    var current: Location { locations.first { $0.id == currentId } ?? Self.sandboxLocation }

    // MARK: Foldery

    func saveLocations() {
        if let d = try? JSONEncoder().encode(locations) { UserDefaults.standard.set(d, forKey: "locations") }
        UserDefaults.standard.set(currentId, forKey: "current")
    }

    func select(_ loc: Location) {
        guard loc.id != currentId, busy == nil else { return }
        currentId = loc.id; saveLocations(); clearScan()
    }

    func addFolder(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let bm = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            let key = "f-" + Util.hash(url.standardizedFileURL.path)
            var name = url.lastPathComponent
            if name.isEmpty || name == "/" { name = "Folder" }
            if let i = locations.firstIndex(where: { $0.id == key }) { locations[i].bookmark = bm; locations[i].name = name }
            else { locations.append(Location(id: key, name: name, bookmark: bm)) }
            currentId = key; saveLocations(); clearScan()
        } catch {
            banner = Banner(title: "Nie udało się dodać folderu", text: describe(error))
        }
    }

    func removeLocation(_ loc: Location) {
        guard !loc.isSandbox else { return }
        locations.removeAll { $0.id == loc.id }
        if currentId == loc.id { currentId = "piaskownica"; clearScan() }
        saveLocations()
    }

    func clearScan() {
        scan = nil; plan = nil; planRaw = nil; compiled = nil; compiledLoc = nil; overrides = [:]; autoProtected = []; planSource = ""
    }

    // MARK: Skan

    func runScan(thenPlan: Bool = false) {
        guard busy == nil else { return }
        let loc = current
        let struktura = profile.struktura
        busy = "Skanuję „\(loc.name)”…"
        Task.detached(priority: .userInitiated) {
            do {
                let s = try Access.with(loc) { url in Scanner(root: url, rootName: loc.name, struktura: struktura).scan() }
                await MainActor.run {
                    self.busy = nil
                    guard loc.id == self.currentId else { return }   // w międzyczasie wybrano inny folder
                    self.clearScan(); self.scan = s
                    if thenPlan { self.autoPlan(showPreview: true) }
                }
            } catch {
                await self.fail("Skan nie powiódł się", error)
            }
        }
    }

    func exportScan() -> URL? {
        guard let s = scan else { return nil }
        do {
            try FileManager.default.createDirectory(at: Paths.exports, withIntermediateDirectories: true)
            let u = Paths.exports.appendingPathComponent("skan_\(s.skan_id).json")
            try FS.writeAtomic(try Scanner.exportJSON(s), to: u)
            return u
        } catch { banner = Banner(title: "Eksport nie powiódł się", text: describe(error)); return nil }
    }

    func copyPrompt(withScan: Bool) {
        guard let s = scan else { return }
        var t = Prompt.build(profile, scan: s)
        if withScan, let d = try? Scanner.exportJSON(s) {
            t += "\n\nSKAN:\n```json\n" + String(decoding: d, as: UTF8.self) + "\n```\n"
        }
        UIPasteboard.general.string = t
        banner = Banner(title: "Skopiowano", text: withScan
            ? "Prompt i skan są w schowku. Wklej je do Claude lub innego AI, a odpowiedź (plan JSON) wklej tutaj."
            : "Prompt jest w schowku. Do AI dołącz jeszcze plik skanu (Udostępnij skan).")
    }

    // MARK: Plan

    func autoPlan(showPreview: Bool = false) {
        guard let s = scan else { return }
        plan = AutoPlanner.plan(for: s, profile: profile); planRaw = nil; planSource = "automatyczny"
        overrides = [:]; recompile(resetProtection: true, thenPreview: showPreview)
    }

    /// „Szybki porządek”: skan → plan automatyczny → podgląd do zatwierdzenia.
    func quickRun() {
        guard busy == nil, !needsOnboarding else { return }
        tab = 0; runScan(thenPlan: true)
    }

    func loadPlan(text: String, source: String) {
        guard scan != nil else { return }
        do {
            let (p, raw) = try Validator.parse(text)
            plan = p; planRaw = raw; planSource = source
            overrides = [:]; recompile(resetProtection: true)
        } catch {
            banner = Banner(title: "To nie jest poprawny plan", text: describe(error))
        }
    }

    func loadPlanFile(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let d = try Data(contentsOf: url)
            loadPlan(text: String(decoding: d, as: UTF8.self), source: url.lastPathComponent)
        } catch { banner = Banner(title: "Nie mogę odczytać pliku", text: describe(error)) }
    }

    func setOverride(_ id: String, _ ov: Override?) {
        autoProtected.remove(id)
        if let ov { overrides[id] = ov } else { overrides.removeValue(forKey: id) }
        recompile(resetProtection: false)
    }

    func recompile(resetProtection: Bool, thenPreview: Bool = false) {
        guard let s = scan, let p = plan else { return }
        let loc = current, raw = planRaw
        var startOvs = overrides
        if resetProtection { for id in autoProtected { startOvs.removeValue(forKey: id) }; autoProtected = [] }
        let baseOvs = startOvs
        let protect = protectTop && resetProtection
        let token = UUID(); compileToken = token
        busy = "Przygotowuję podgląd…"
        Task.detached(priority: .userInitiated) {
            do {
                let (c, prot, finalOvs) = try Access.with(loc) { url -> (Compiled, Set<String>, [String: Override]) in
                    var ovs = baseOvs
                    let fs = FS(root: url)
                    var c = Compiler.compile(scan: s, plan: p, raw: raw, fs: fs, overrides: ovs)
                    var prot = Set<String>()
                    if protect {
                        for op in c.ops where op.kind == .folder && !op.src.contains("/")
                            && op.decyzja == "PRZENIES_W_CALOSCI" && ovs[op.id] == nil {
                            ovs[op.id] = Override(zostaw: true); prot.insert(op.id)
                        }
                        if !prot.isEmpty { c = Compiler.compile(scan: s, plan: p, raw: raw, fs: fs, overrides: ovs) }
                    }
                    return (c, prot, ovs)
                }
                await MainActor.run {
                    self.busy = nil
                    // Wynik nieaktualny (inny folder, nowy skan albo nowsze przeliczenie) — odrzucamy.
                    guard loc.id == self.currentId, self.compileToken == token, self.scan?.skan_id == s.skan_id else { return }
                    self.overrides = finalOvs
                    if protect { self.autoProtected = prot }
                    self.compiled = c; self.compiledLoc = loc
                    if thenPreview { self.showPreview = true }
                }
            } catch { await self.fail("Podgląd nie powiódł się", error) }
        }
    }

    // MARK: Wykonanie

    func execute() {
        guard busy == nil, let c = compiled, c.bledy.isEmpty, let loc = compiledLoc, loc.id == currentId else { return }
        compiled = nil   // ten sam plan nie może pójść drugi raz
        let opis = "plan \(planSource) — \(c.wykonywalne.count) przeniesień"
        busy = "Porządkuję…"; progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        let hist = self.hist
        let bg = BGTask(); bg.begin()
        Task.detached(priority: .userInitiated) {
            do {
                let s = try Access.with(loc) { url in
                    try Executor.execute(c, expectedHash: c.hash, fs: FS(root: url), history: hist,
                                         rootKey: loc.id, rootName: loc.name, opis: opis) { i, n in
                        let v = n == 0 ? 1 : Double(i) / Double(n)
                        Task { @MainActor in if self.busy != nil { self.progress = v } }
                    }
                }
                await MainActor.run {
                    self.lastResult = s; self.clearScan(); self.refreshHistory()
                    self.busy = nil; self.progress = nil
                    UIApplication.shared.isIdleTimerDisabled = false
                    bg.end()
                }
            } catch {
                await MainActor.run {
                    UIApplication.shared.isIdleTimerDisabled = false
                    bg.end()
                    self.progress = nil
                }
                await self.fail("Wykonanie przerwane", error)
            }
        }
    }

    // MARK: Historia / cofanie

    func refreshHistory() {
        history = hist.list()
        unfinished = hist.unfinished()
    }

    func undoPreview(_ id: String) -> [UndoStep] { Undo.preview(id, history: hist) }

    func location(forKey key: String) -> Location? { locations.first { $0.id == key } }

    func journalRootKey(_ id: String) -> String? { hist.entries(id).first?.rootKey }

    func undo(_ id: String, rootKey: String, before: Bool) {
        guard let loc = location(forKey: rootKey) else {
            banner = Banner(title: "Brak dostępu do folderu",
                            text: "Ta operacja dotyczyła folderu, którego nie ma już na liście. Dodaj go ponownie (Foldery → Dodaj folder) i spróbuj jeszcze raz.")
            return
        }
        guard busy == nil else { return }
        let hist = self.hist
        busy = before ? "Przywracam stan sprzed operacji…" : "Cofam operację…"
        Task.detached(priority: .userInitiated) {
            do {
                let r = try Access.with(loc) { url -> (przywrocono: Int, uwagi: [String]) in
                    let fs = FS(root: url)
                    if before { return try Undo.restoreBefore(id, fs: fs, history: hist, rootKey: loc.id) }
                    return try Undo.undo(id, fs: fs, history: hist)
                }
                await MainActor.run {
                    self.busy = nil; self.refreshHistory()
                    if loc.id == self.currentId { self.clearScan() }
                    let notes = r.uwagi.isEmpty ? "" : "\n\nUwagi:\n" + r.uwagi.prefix(30).joined(separator: "\n")
                    self.banner = Banner(title: "Przywrócono", text: "Przywrócono elementów: \(r.przywrocono).\(notes)")
                }
            } catch { await self.fail("Cofanie nie powiodło się", error) }
        }
    }

    func refillSandbox() {
        do { try Sandbox.create(at: Paths.sandbox)
            banner = Banner(title: "Piaskownica gotowa", text: "Uzupełniono brakujące przykładowe pliki. Nic nie zostało usunięte.")
            if current.isSandbox { clearScan() }
        } catch { banner = Banner(title: "Błąd", text: describe(error)) }
    }

    // MARK: Przyjmowanie plików („Udostępnij → Porządek”)

    func receive(_ url: URL) {
        guard url.isFileURL else { return }
        if busy != nil { pendingURL = url; return }
        let loc = current, prof = profile
        let ownInbox = url.standardizedFileURL.path.hasPrefix(Paths.documents.appendingPathComponent("Inbox").standardizedFileURL.path)
        busy = "Szukam miejsca dla „\(url.lastPathComponent)”…"
        Task.detached(priority: .userInitiated) {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            do {
                let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
                let mod = (attrs?[.modificationDate] as? Date) ?? Date()
                let (cel, roots) = try Access.with(loc) { root -> (String, [String]) in
                    let s = Scanner(root: root, rootName: loc.name, struktura: prof.struktura).scan()
                    let rules = try AutoPlanner.rules(for: s, profile: prof).map { try CompiledRule($0) }
                    let info = FileInfo(nazwa: url.lastPathComponent, roz: Util.ext(url.lastPathComponent), mod: Util.day(mod),
                                        zrodlaIds: [], zrodloNazwa: "")
                    let inbox = AutoPlanner.folders(for: s, profile: prof)[.inbox] ?? "00_INBOX"
                    let d = Decide.decide(info, rules, inbox)
                    var roots = Rola.allCases.compactMap { AutoPlanner.folders(for: s, profile: prof)[$0] }
                    for r in Util.allowedRoots(s) where !roots.contains(r) && !s.struktura.contains(r) { roots.append(r) }
                    return (d.cel ?? inbox, roots)
                }
                await MainActor.run {
                    self.busy = nil
                    self.incoming = Incoming(url: url, ownCopy: ownInbox, cel: cel, roots: roots, zrodlo: "")
                }
            } catch { await self.fail("Nie mogę przyjąć pliku", error) }
        }
    }

    func saveIncoming(_ inc: Incoming, cel: String, name: String? = nil) {
        let loc = current
        incoming = nil
        Task.detached(priority: .userInitiated) {
            let ok = inc.url.startAccessingSecurityScopedResource()
            defer { if ok { inc.url.stopAccessingSecurityScopedResource() } }
            do {
                let dst = try Access.with(loc) { root in
                    try FS(root: root).importFile(from: inc.url, to: Util.join(cel, name ?? inc.url.lastPathComponent), move: inc.ownCopy)
                }
                await MainActor.run {
                    if loc.id == self.currentId { self.clearScan() }
                    self.banner = Banner(title: "Zapisano", text: "„\(Util.base(dst))” jest teraz w: \(loc.name) / \(Util.parent(dst))")
                }
            } catch { await self.fail("Nie udało się zapisać", error) }
        }
    }

    private func fail(_ title: String, _ e: Error) async {
        await MainActor.run { self.busy = nil; self.progress = nil; self.banner = Banner(title: title, text: describe(e)) }
    }
}
