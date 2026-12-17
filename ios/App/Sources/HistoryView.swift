import SwiftUI
import PorzadekCore

struct HistoryView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if !store.unfinished.isEmpty {
                Section {
                    ForEach(store.unfinished, id: \.self) { id in
                        NavigationLink { UndoDetail(id: id, summary: nil) } label: {
                            Label("Przerwana operacja \(id)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                        }
                    }
                } header: { Text("Przerwane") } footer: {
                    Text("Aplikacja została zamknięta w trakcie porządkowania. Dziennik pozwala bezpiecznie cofnąć to, co zdążyło się przenieść.")
                }
            }
            Section {
                if store.history.isEmpty { Text("Brak operacji.").foregroundStyle(.secondary) }
                ForEach(store.history) { s in
                    NavigationLink { UndoDetail(id: s.id, summary: s) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(s.rootName).font(.headline)
                                if s.cofnieto { Text("cofnięta").font(.caption).padding(.horizontal, 6)
                                    .background(.gray.opacity(0.3), in: Capsule()) }
                            }
                            Text(s.utworzono.replacingOccurrences(of: "T", with: " ").prefix(16)).font(.caption).foregroundStyle(.secondary)
                            Text("przeniesiono \(s.przeniesiono)" + (s.pominieto > 0 ? " · pominięto \(s.pominieto)" : ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Historia")
        .onAppear { store.refreshHistory() }
        .refreshable { store.refreshHistory() }
    }
}

struct UndoDetail: View {
    @EnvironmentObject var store: Store
    let id: String
    let summary: OpSummary?
    @State private var ask: Bool? = nil
    @State private var confirm = false
    @State private var before = false

    var body: some View {
        let steps = store.undoPreview(id)
        let key = summary?.rootKey ?? store.journalRootKey(id) ?? ""
        List {
            if let s = summary {
                Section {
                    LabeledContent("Folder", value: s.rootName)
                    LabeledContent("Opis", value: s.opis)
                    LabeledContent("Przeniesiono", value: "\(s.przeniesiono)")
                    ForEach(s.bledy.prefix(20), id: \.self) { Text($0).font(.caption).foregroundStyle(.orange) }
                }
            }
            if summary?.cofnieto != true {
                Section {
                    Button { before = false; confirm = true } label: { Label("Cofnij tę operację", systemImage: "arrow.uturn.backward") }
                    Button { before = true; confirm = true } label: { Label("Przywróć stan sprzed tej operacji", systemImage: "clock.arrow.circlepath") }
                } footer: {
                    Text("„Przywróć stan sprzed” cofa tę operację i wszystkie późniejsze w tym folderze. Jeśli miejsce jest zajęte, plik wraca jako „nazwa (przywrócony)” — nic nie jest nadpisywane.")
                }
            }
            Section("Cofnięcie przeniesie z powrotem (\(steps.count))") {
                ForEach(Array(steps.prefix(500).enumerated()), id: \.offset) { _, st in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(st.from).font(.caption)
                        Text("→ " + st.to).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Operacja")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(before ? "Przywrócić stan sprzed tej operacji?" : "Cofnąć tę operację?", isPresented: $confirm, titleVisibility: .visible) {
            Button(before ? "Przywróć" : "Cofnij") { store.undo(id, rootKey: key, before: before) }
            Button("Anuluj", role: .cancel) {}
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Form {
            Section {
                Toggle("Chroń foldery najwyższego poziomu", isOn: $store.protectTop)
            } footer: {
                Text("W „Na moim iPhonie/iPadzie” foldery najwyższego poziomu to często foldery innych aplikacji. Gdy włączone, nie są przenoszone w całości (pliki z nich nadal mogą być porządkowane, jeśli plan je rozpakowuje).")
            }
            Section("Struktura docelowa") {
                ForEach(Util.structureDefault, id: \.self) { f in
                    VStack(alignment: .leading) {
                        Text(f).font(.subheadline.monospaced())
                        if let o = Util.opisy[f] { Text(o).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            Section {
                Button("Uzupełnij piaskownicę przykładowymi plikami") { store.refillSandbox() }
            } footer: {
                Text("Piaskownica leży w Plikach: Na moim iPhonie → Porządek → Piaskownica.")
            }
            Section("Zasady bezpieczeństwa") {
                Label("Nigdy nie usuwa plików", systemImage: "trash.slash")
                Label("Nigdy nie nadpisuje — zajęta nazwa dostaje „(1)”", systemImage: "doc.on.doc")
                Label("Skan czyta tylko nazwy, rozmiary i daty", systemImage: "eye")
                Label("Kłódka: plik _NIE_RUSZAJ.txt w folderze", systemImage: "lock")
                Label("Każdą operację można cofnąć", systemImage: "arrow.uturn.backward")
            }
            Section {
                LabeledContent("Wersja", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
            }
        }
        .navigationTitle("Ustawienia")
    }
}
