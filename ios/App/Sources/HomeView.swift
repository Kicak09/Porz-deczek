import SwiftUI
import UniformTypeIdentifiers
import PorzadekCore

struct HomeView: View {
    @EnvironmentObject var store: Store
    @State private var pickFolder = false
    @State private var pickPlan = false
    @State private var pasteSheet = false
    @State private var confirmRun = false
    @State private var exportURL: URL?

    var body: some View {
        List {
            Section {
                NavigationLink { LocationsView() } label: {
                    HStack {
                        Image(systemName: store.current.isSandbox ? "testtube.2" : "folder.fill")
                            .foregroundStyle(store.current.isSandbox ? Color.orange : Color.accentColor)
                        VStack(alignment: .leading) {
                            Text(store.current.name).font(.headline)
                            Text(store.current.isSandbox ? "bezpieczne przykładowe pliki" : "folder z aplikacji Pliki")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text("Co porządkujemy") } footer: {
                if store.current.isSandbox {
                    Text("Zacznij od piaskownicy: zobaczysz cały proces na przykładowych plikach. Potem dodaj prawdziwy folder (np. „Na moim iPhonie” albo „Pobrane”).")
                }
            }

            Section {
                Button { store.quickRun() } label: {
                    Label("Szybki porządek", systemImage: "bolt.fill").font(.headline)
                }
            } footer: {
                Text("Skan + plan automatyczny + podgląd — Ty tylko zatwierdzasz. Dostępne też w Skrótach (np. automatycznie w każdą niedzielę).")
            }

            if store.unfinished.count > 0 {
                Section {
                    NavigationLink { HistoryView() } label: {
                        Label("Przerwana operacja — sprawdź w Historii", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                    }
                }
            }

            Section("1. Skan (tylko odczyt)") {
                Button { store.runScan() } label: {
                    Label(store.scan == nil ? "Skanuj folder" : "Skanuj ponownie", systemImage: "magnifyingglass")
                }
                if let s = store.scan { ScanSummary(scan: s) }
            }

            if store.scan != nil {
                Section {
                    Button { store.autoPlan() } label: { Label("Plan automatyczny", systemImage: "wand.and.stars") }
                    Button { pasteSheet = true } label: { Label("Wklej plan od AI", systemImage: "doc.on.clipboard") }
                    Button { pickPlan = true } label: { Label("Wczytaj plik planu (.json)", systemImage: "doc.badge.arrow.up") }
                    Menu {
                        Button { store.copyPrompt(withScan: true) } label: { Label("Kopiuj prompt + skan", systemImage: "doc.on.doc") }
                        Button { store.copyPrompt(withScan: false) } label: { Label("Kopiuj sam prompt", systemImage: "text.quote") }
                        Button { exportURL = store.exportScan() } label: { Label("Przygotuj plik skanu", systemImage: "square.and.arrow.up") }
                    } label: { Label("Poproś AI o plan…", systemImage: "sparkles") }
                    if let u = exportURL {
                        ShareLink(item: u) { Label("Udostępnij \(u.lastPathComponent)", systemImage: "square.and.arrow.up") }
                    }
                } header: { Text("2. Plan") } footer: {
                    Text("Plan automatyczny działa bez internetu. Plan od AI: skopiuj prompt i skan, wklej do Claude, a jego odpowiedź wklej tutaj. Skan zawiera tylko nazwy i rozmiary plików, nigdy ich zawartość.")
                }
            }

            if let c = store.compiled {
                Section {
                    if !store.planSource.isEmpty {
                        LabeledContent("Plan", value: store.planSource)
                    }
                    if !c.bledy.isEmpty {
                        Label("Plan ma błędy: \(c.bledy.count)", systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                    }
                    NavigationLink { PreviewView() } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Podgląd zmian").font(.headline)
                            Text(previewLine(c)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button { confirmRun = true } label: {
                        Label("Wykonaj (\(c.wykonywalne.count))", systemImage: "play.fill").font(.headline)
                    }
                    .disabled(!c.bledy.isEmpty || c.wykonywalne.isEmpty)
                } header: { Text("3. Podgląd i wykonanie") } footer: {
                    Text("Aplikacja tylko przenosi — niczego nie usuwa i niczego nie nadpisuje. Każdą operację można cofnąć w Historii.")
                }
            }

            if let r = store.lastResult {
                Section("Ostatnia operacja") {
                    LabeledContent("Przeniesiono", value: "\(r.przeniesiono)")
                    if r.pominieto > 0 { LabeledContent("Pominięto", value: "\(r.pominieto)") }
                    ForEach(r.bledy.prefix(5), id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
                    NavigationLink("Cofnij w Historii") { HistoryView() }
                }
            }
        }
        .navigationTitle("Porządek")
        .navigationDestination(isPresented: $store.showPreview) { PreviewView() }
        .sheet(isPresented: $pasteSheet) { PastePlanSheet() }
        .fileImporter(isPresented: $pickPlan, allowedContentTypes: [.json, .plainText, .text]) { r in
            if case .success(let u) = r { store.loadPlan(fileURL: u) }
        }
        .confirmationDialog("Wykonać plan?", isPresented: $confirmRun, titleVisibility: .visible) {
            Button("Przenieś \(store.compiled?.wykonywalne.count ?? 0) elementów") { store.execute() }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Pliki zostaną przeniesione dokładnie tak, jak w podglądzie. Nic nie zostanie usunięte. Operację można cofnąć.")
        }
        .onChange(of: store.scan?.skan_id) { _ in exportURL = nil }
    }

    func previewLine(_ c: Compiled) -> String {
        let ex = c.wykonywalne.count
        let bl = c.ops.filter { $0.status == .zablokowane }.count
        let er = c.ops.filter { $0.status == .blad }.count
        var t = "do przeniesienia: \(ex)"
        if bl > 0 { t += " · zablokowane: \(bl)" }
        if er > 0 { t += " · błędy: \(er)" }
        if !c.ostrzezenia.isEmpty { t += " · ostrzeżenia: \(c.ostrzezenia.count)" }
        return t
    }
}

extension Store {
    func loadPlan(fileURL: URL) { loadPlanFile(fileURL) }
}

struct ScanSummary: View {
    let scan: Scan
    var body: some View {
        let st = scan.statystyki
        let prot = scan.foldery.filter { $0.ochrona == "KLODKA" || $0.ochrona == "WYSOKA" }.count
        let apps = scan.foldery.filter { $0.sygnaly.contains("APLIKACJA") }.count
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 18) {
                Stat(v: st.plikow, l: "plików")
                Stat(v: st.folderow, l: "folderów")
                Stat(v: st.luznych, l: "luźnych")
            }
            if prot + apps > 0 {
                Text("Chronione: \(prot) folderów (projekty, kod, sesje zdjęć, kłódki) · foldery aplikacji: \(apps)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !scan.pominiete.isEmpty {
                Text("Pominięto: \(scan.pominiete.count) (foldery docelowe, ukryte, za głęboko)")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct Stat: View {
    let v: Int; let l: String
    var body: some View {
        VStack(alignment: .leading) {
            Text("\(v)").font(.title3.bold()).monospacedDigit()
            Text(l).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PastePlanSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var text = ""
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextEditor(text: $text)
                    .font(.system(.footnote, design: .monospaced))
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .padding(8)
                if text.isEmpty {
                    Text("Wklej całą odpowiedź AI — aplikacja sama wyciągnie z niej JSON.")
                        .font(.footnote).foregroundStyle(.secondary).padding()
                }
            }
            .navigationTitle("Plan od AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Ze schowka") { text = UIPasteboard.general.string ?? "" }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Wczytaj") { store.loadPlan(text: text, source: "od AI"); dismiss() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct LocationsView: View {
    @EnvironmentObject var store: Store
    @State private var pick = false
    var body: some View {
        List {
            Section {
                ForEach(store.locations) { loc in
                    Button { store.select(loc) } label: {
                        HStack {
                            Image(systemName: loc.isSandbox ? "testtube.2" : "folder")
                            Text(loc.name).foregroundStyle(.primary)
                            Spacer()
                            if loc.id == store.currentId { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                    .swipeActions {
                        if !loc.isSandbox {
                            Button(role: .destructive) { store.removeLocation(loc) } label: { Label("Zapomnij", systemImage: "minus.circle") }
                        }
                    }
                }
            } footer: {
                Text("„Zapomnij” usuwa folder tylko z tej listy — pliki zostają nietknięte.")
            }
            Section {
                Button { pick = true } label: { Label("Dodaj folder…", systemImage: "folder.badge.plus") }
            } footer: {
                Text("W oknie Plików wybierz np. „Na moim iPhonie”/„Na moim iPadzie” albo konkretny folder (Pobrane) i stuknij „Otwórz”. Aplikacja zapamięta dostęp do tego folderu.")
            }
        }
        .navigationTitle("Foldery")
        .fileImporter(isPresented: $pick, allowedContentTypes: [.folder]) { r in
            switch r {
            case .success(let u): store.addFolder(u)
            case .failure(let e): store.banner = Banner(title: "Nie wybrano folderu", text: e.localizedDescription)
            }
        }
    }
}
