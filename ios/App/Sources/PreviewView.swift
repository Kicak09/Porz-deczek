import SwiftUI
import PorzadekCore

struct PreviewView: View {
    @EnvironmentObject var store: Store
    @State private var editing: Op?
    @State private var filter = ""

    var body: some View {
        let allOps = store.compiled?.ops ?? []
        let planErrors = store.compiled?.bledy ?? []
        let planWarnings = store.compiled?.ostrzezenia ?? []
        let q = Util.fold(filter)
        let ops = q.isEmpty ? allOps : allOps.filter { Util.fold($0.src + " " + ($0.dst ?? "")).contains(q) }
        let move = ops.filter { $0.wykonywalna }
        let blocked = ops.filter { $0.status == .zablokowane }
        let errs = ops.filter { $0.status == .blad || $0.status == .nieaktualne }
        let unpack = ops.filter { $0.status == .rozpakuj }
        let stay = ops.filter { !$0.wykonywalna && ($0.status == .zostaw || ($0.status == .ok)) }

        List {
            if !planErrors.isEmpty {
                Section("Błędy planu — popraw plan i wczytaj ponownie") {
                    ForEach(planErrors, id: \.self) { Text($0).font(.footnote).foregroundStyle(.red) }
                }
            }
            if !planWarnings.isEmpty {
                Section("Ostrzeżenia") {
                    ForEach(planWarnings, id: \.self) { Text($0).font(.footnote).foregroundStyle(.yellow) }
                }
            }
            if !store.autoProtected.isEmpty {
                Section {
                    Text("Nie przenoszę \(store.autoProtected.count) całych folderów z najwyższego poziomu — mogą należeć do innych aplikacji. Stuknij folder, żeby to zmienić, albo wyłącz ochronę w Ustawieniach.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            group("Zostanie przeniesione", move, color: .accentColor)
            group("Zablokowane (bezpieczeństwo)", blocked, color: .orange)
            group("Błędy / nieaktualne", errs, color: .red)
            group("Rozpakowywane foldery", unpack, color: .blue)
            group("Zostaje na miejscu", stay, color: .secondary, limit: 300)
        }
        .searchable(text: $filter, prompt: "Szukaj nazwy")
        .navigationTitle("Podgląd")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { op in OpEditSheet(op: op) }
    }

    @ViewBuilder
    func group(_ title: String, _ ops: [Op], color: Color, limit: Int = 5000) -> some View {
        if !ops.isEmpty {
            Section {
                ForEach(ops.prefix(limit)) { op in
                    Button { editing = op } label: { OpRow(op: op, color: color, protected: store.autoProtected.contains(op.id)) }
                }
                if ops.count > limit { Text("… i \(ops.count - limit) więcej (użyj wyszukiwania)").font(.caption).foregroundStyle(.secondary) }
            } header: { Text("\(title) (\(ops.count))") }
        }
    }
}

struct OpRow: View {
    let op: Op
    let color: Color
    var protected = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: op.kind == .folder ? "folder.fill" : "doc").foregroundStyle(color)
                Text(op.src).font(.subheadline).foregroundStyle(.primary).lineLimit(2)
            }
            if let d = op.dst, op.wykonywalna {
                let dir = Util.parent(d)
                if dir != Util.parent(op.src) || op.nowaNazwa == nil {
                    Text("→ " + (dir.isEmpty ? "główny folder" : dir.replacingOccurrences(of: "/", with: " / ")))
                        .font(.caption).foregroundStyle(color).lineLimit(2)
                }
                if Util.base(d) != Util.base(op.src) {
                    Text(op.nowaNazwa != nil ? "nowa nazwa: „\(Util.base(d))”" : "jako „\(Util.base(d))” (nazwa zajęta)")
                        .font(.caption2).foregroundStyle(op.nowaNazwa != nil ? color : .secondary)
                }
            }
            let info = [protected ? "chroniony folder najwyższego poziomu" : op.powod, op.zrodlo, op.towarzyszy.map { "razem z \($0)" } ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · ")
            if !info.isEmpty { Text(info).font(.caption2).foregroundStyle(.secondary).lineLimit(3) }
        }
        .padding(.vertical, 2)
    }
}

struct OpEditSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let op: Op
    @State private var top = ""
    @State private var sub = ""
    @State private var remember = true
    @State private var newStem = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Element") {
                    Text(op.src)
                    if let d = op.dst, op.wykonywalna { LabeledContent("Cel", value: d) }
                    if !op.powod.isEmpty { Text(op.powod).font(.footnote).foregroundStyle(.secondary) }
                    LabeledContent("Decyzja", value: op.zrodlo)
                }
                Section {
                    Button { store.setOverride(op.id, Override(zostaw: true, nazwa: store.overrides[op.id]?.nazwa)); dismiss() } label: {
                        Label("Zostaw na miejscu", systemImage: "hand.raised")
                    }
                    if op.odblokowywalne {
                        Button(role: .destructive) {
                            var ov = store.overrides[op.id] ?? Override(); ov.odblokuj = true; ov.zostaw = false
                            store.setOverride(op.id, ov); dismiss()
                        } label: { Label("Odblokuj mimo ostrzeżenia", systemImage: "lock.open") }
                    }
                    if store.overrides[op.id] != nil {
                        Button { store.setOverride(op.id, nil); dismiss() } label: {
                            Label(store.autoProtected.contains(op.id) ? "Przenieś zgodnie z planem" : "Przywróć decyzję z planu",
                                  systemImage: "arrow.uturn.backward")
                        }
                    }
                }
                if op.status != .rozpakuj {
                    Section {
                        HStack(spacing: 4) {
                            TextField("Nazwa", text: $newStem)
                                .textInputAutocapitalization(.sentences).autocorrectionDisabled()
                                .submitLabel(.done).onSubmit(rename)
                            if !ext.isEmpty { Text("." + ext).foregroundStyle(.secondary) }
                        }
                        Button("Zmień nazwę", action: rename).disabled(renameError != nil || cleanStem == stem(of: currentName))
                        if store.overrides[op.id]?.nazwa != nil {
                            Button("Przywróć oryginalną nazwę") {
                                var ov = store.overrides[op.id] ?? Override(); ov.nazwa = nil
                                store.setOverride(op.id, ov == Override() ? nil : ov); dismiss()
                            }
                        }
                    } header: { Text("Zmień nazwę") } footer: {
                        Text(renameError ?? (op.kind == .file
                            ? "Rozszerzenie zostaje. Zajęta nazwa dostanie „(1)” — nic nie zostanie nadpisane. Cofniesz to w Historii."
                            : "Nic nie zostanie nadpisane. Cofniesz to w Historii."))
                    }
                }
                Section {
                    TargetPicker(roots: store.targetRoots, top: $top, sub: $sub)
                    if op.kind == .file {
                        Toggle("Zapamiętaj: podobne pliki też tutaj", isOn: $remember)
                    }
                    Button("Przenieś tutaj") {
                        var path = TargetPicker.path(top, sub)
                        if op.kind == .file && remember { store.learn(fileName: Util.base(op.src), cel: path) }
                        if op.kind == .folder { path = Util.join(path, Util.base(op.src)) }
                        store.setOverride(op.id, Override(cel: path, nazwa: store.overrides[op.id]?.nazwa)); dismiss()
                    }
                    .disabled(top.isEmpty)
                } header: { Text("Przenieś gdzie indziej") } footer: {
                    Text(op.kind == .folder ? "Folder zostanie przeniesiony w całości, z nazwą." : "Plik trafi do wybranego folderu (nazwa bez zmian).")
                }
            }
            .onAppear { newStem = stem(of: currentName) }
            .navigationTitle(op.kind == .folder ? "Folder" : "Plik")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
        }
    }

    /// Nazwa, jaką element ma teraz w planie (po ewentualnej wcześniejszej zmianie).
    var currentName: String { store.overrides[op.id]?.nazwa ?? Util.base(op.src) }
    var ext: String { op.kind == .file ? (Util.base(op.src) as NSString).pathExtension : "" }
    func stem(of n: String) -> String { ext.isEmpty ? n : (n as NSString).deletingPathExtension }
    var cleanStem: String { Util.cleanName(newStem) }
    var fullNewName: String { ext.isEmpty ? cleanStem : cleanStem + "." + ext }
    var renameError: String? {
        if cleanStem.isEmpty { return "Wpisz nazwę." }
        return Util.nameProblem(fullNewName).map { "Ta nazwa nie zadziała: \($0)." }
    }
    func rename() {
        guard renameError == nil else { return }
        var ov = store.overrides[op.id] ?? Override()
        ov.nazwa = fullNewName == Util.base(op.src) ? nil : fullNewName
        store.setOverride(op.id, ov == Override() ? nil : ov); dismiss()
    }
}
