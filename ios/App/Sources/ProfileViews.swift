import SwiftUI
import PorzadekCore

/// Kreator przy pierwszym uruchomieniu: czym się zajmujesz + styl nazw → struktura folderów.
struct OnboardingView: View {
    @EnvironmentObject var store: Store
    @State private var role: Set<Rola> = [.studia, .praca, .projekty, .tworczosc, .zabawy]
    @State private var styl = 0          // 0 bez numerów, 1 z numerami, 2 jak na komputerze
    @State private var step = 0
    @State private var draft: Profile = .studentBezNumerow

    static let wybieralne: [Rola] = [.studia, .praca, .projekty, .tworczosc, .aplikacje, .warsztaty, .zabawy]

    var body: some View {
        NavigationStack {
            Form {
                if step == 0 {
                    Section {
                        ForEach(Self.wybieralne) { r in
                            Toggle(isOn: Binding(get: { role.contains(r) }, set: { on in if on { role.insert(r) } else { role.remove(r) } })) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.etykieta)
                                    Text(r.opis).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: { Text("Czym się zajmujesz?") } footer: {
                        Text("Zdjęcia, ważne dokumenty, biblioteka i folder „Do posortowania” są zawsze.")
                    }
                    Section {
                        Picker("Nazwy folderów", selection: $styl) {
                            Text("Studia, Praca…").tag(0)
                            Text("10 Studia, 20 Praca…").tag(1)
                            Text("Jak na komputerze").tag(2)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: { Text("Styl nazw") } footer: {
                        Text("Numery ustawiają foldery w stałej kolejności. „Jak na komputerze” = ta sama struktura co Porządek na Windows/macOS (00_INBOX … 99_ARCHIWUM).")
                    }
                } else {
                    ProfileEditor(profile: $draft)
                }
            }
            .navigationTitle(step == 0 ? "Witaj w Porządku" : "Twoje foldery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if step == 1 {
                    ToolbarItem(placement: .cancellationAction) { Button("Wstecz") { step = 0 } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Gotowe") { store.finishOnboarding(draft) }.disabled(ProfileEditor.problem(draft) != nil)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Dalej") {
                            draft = styl == 2 ? .komputer : Profile.z(role: role, numery: styl == 1)
                            step = 1
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled()
    }
}

/// Edycja nazw folderów głównych i ustawień uczenia.
struct ProfileEditor: View {
    @Binding var profile: Profile

    static func problem(_ p: Profile) -> String? {
        var seen = Set<String>()
        for f in p.struktura {
            if let x = Util.relProblem(f) { return "„\(f)”: \(x)" }
            if f.contains("/") { return "„\(f)”: nazwa nie może zawierać „/”" }
            if !seen.insert(Util.nameKey(f)).inserted { return "nazwa „\(f)” powtarza się" }
        }
        return nil
    }

    var body: some View {
        Section {
            ForEach(Rola.allCases.filter { $0 != .przejrzenia }) { r in
                HStack {
                    Toggle("", isOn: Binding(get: { profile.wlaczona(r) }, set: { on in
                        profile.nazwy[r.rawValue] = on ? r.etykieta : nil
                    }))
                    .labelsHidden()
                    .disabled(r.wymagana)
                    VStack(alignment: .leading, spacing: 2) {
                        TextField(r.etykieta, text: Binding(get: { profile.nazwy[r.rawValue] ?? "" },
                                                           set: { profile.nazwy[r.rawValue] = $0 }))
                            .disabled(!profile.wlaczona(r))
                            .autocorrectionDisabled()
                        Text(r.opis).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }
            if let p = Self.problem(profile) { Text(p).font(.footnote).foregroundStyle(.red) }
        } header: { Text("Foldery główne") } footer: {
            Text("Zmiana nazwy nie zmienia istniejących folderów — nowe pliki trafią do folderu o nowej nazwie.")
        }
        Section {
            Toggle("Kieruj pliki do moich istniejących folderów", isOn: $profile.uczZFolderow)
            Toggle("Przenoś też całe foldery do struktury", isOn: $profile.przenosFoldery)
        } footer: {
            Text("Pierwsze: jeśli masz np. „Psychologia/Semestr 1” z wykładami W1, W2, to „Wprowadzenie W6” trafi tam, a folder „Uczelnia” zastąpi „Studia”. Drugie wyłączone = Twoje foldery zostają tam, gdzie są; porządkowane są luźne pliki i foldery typu Pobrane.")
        }
    }
}

struct ProfileSettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: Profile = .studentBezNumerow
    var body: some View {
        Form { ProfileEditor(profile: $draft) }
            .navigationTitle("Struktura folderów")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { draft = store.profile }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") { store.profile = draft; store.clearScan(); dismiss() }
                        .disabled(ProfileEditor.problem(draft) != nil || draft == store.profile)
                }
            }
    }
}

struct LearnedRulesView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if store.profile.nauczone.isEmpty {
                Text("Brak. Gdy w podglądzie przeniesiesz plik gdzie indziej z włączonym „Zapamiętaj”, aplikacja zapamięta to dla podobnych plików.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(store.profile.nauczone) { r in
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.przyklad).font(.subheadline)
                    Text("→ " + r.cel).font(.caption).foregroundStyle(Color.accentColor)
                    Text("pasuje: " + r.slowa.joined(separator: ", ") + (r.roz.isEmpty ? "" : " · " + r.roz.joined(separator: ", ")))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .onDelete { store.profile.nauczone.remove(atOffsets: $0) }
        }
        .navigationTitle("Nauczone reguły")
        .toolbar { EditButton() }
    }
}

/// Wybór folderu docelowego: folder główny (rola albo Twój folder) + opcjonalny podfolder.
struct TargetPicker: View {
    @EnvironmentObject var store: Store
    let roots: [String]
    @Binding var top: String
    @Binding var sub: String
    var body: some View {
        Picker("Folder główny", selection: $top) {
            Text("—").tag("")
            ForEach(roots, id: \.self) { Text($0).tag($0) }
        }
        TextField("podfolder (opcjonalnie), np. Semestr 3/Anatomia", text: $sub)
            .autocorrectionDisabled().textInputAutocapitalization(.never)
        if !top.isEmpty {
            Text(store.profile.rola(folderu: top)?.opis ?? "Twój folder").font(.caption).foregroundStyle(.secondary)
        }
    }

    static func path(_ top: String, _ sub: String) -> String {
        let s = sub.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return s.isEmpty ? top : Util.join(top, s)
    }
}

/// Plik przyjęty przez „Udostępnij → Porządek” / „Otwórz w…”.
struct IncomingSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let inc: Incoming
    @State private var top = ""
    @State private var sub = ""
    @State private var remember = true
    @State private var stem = ""

    var ext: String { inc.url.pathExtension }
    var newName: String { let s = Util.cleanName(stem); return ext.isEmpty ? s : s + "." + ext }
    var nameError: String? {
        Util.cleanName(stem).isEmpty ? "Wpisz nazwę." : Util.nameProblem(newName).map { "Ta nazwa nie zadziała: \($0)." }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 4) {
                        Image(systemName: "doc").foregroundStyle(.secondary)
                        TextField("Nazwa", text: $stem).autocorrectionDisabled()
                        if !ext.isEmpty { Text("." + ext).foregroundStyle(.secondary) }
                    }
                    LabeledContent("Do folderu", value: store.current.name)
                } header: { Text("Plik") } footer: { if let e = nameError { Text(e) } }
                Section {
                    TargetPicker(roots: inc.roots, top: $top, sub: $sub)
                    if TargetPicker.path(top, sub) != inc.cel {
                        Toggle("Zapamiętaj dla podobnych plików", isOn: $remember)
                    }
                } header: { Text("Gdzie zapisać") } footer: {
                    Text(inc.ownCopy ? "Nic nie zostanie nadpisane — zajęta nazwa dostanie „(1)”."
                                     : "Zapisana zostanie kopia — oryginał zostaje na swoim miejscu. Nic nie zostanie nadpisane.")
                }
            }
            .navigationTitle("Zapisz z Porządkiem")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                stem = inc.url.deletingPathExtension().lastPathComponent
                let parts = inc.cel.split(separator: "/").map(String.init)
                top = parts.first ?? ""; sub = parts.dropFirst().joined(separator: "/")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { store.incoming = nil; dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Zapisz") {
                        let path = TargetPicker.path(top, sub)
                        if remember && path != inc.cel { store.learn(fileName: inc.url.lastPathComponent, cel: path) }
                        store.saveIncoming(inc, cel: path, name: newName); dismiss()
                    }
                    .disabled(top.isEmpty || nameError != nil)
                }
            }
        }
    }
}
