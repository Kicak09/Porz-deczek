import AppIntents
import Foundation

/// Akcja w Skrótach: „Szybki porządek” — otwiera aplikację, skanuje ostatni folder i pokazuje plan do zatwierdzenia.
/// Można ją podpiąć pod automatyzację (np. w każdą niedzielę o 20:00). Nic nie jest przenoszone bez zatwierdzenia.
struct SzybkiPorzadekIntent: AppIntent {
    static var title: LocalizedStringResource = "Szybki porządek"
    static var description = IntentDescription("Skanuje ostatnio wybrany folder i pokazuje plan porządku do zatwierdzenia.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        if let s = Store.shared { s.quickRun() } else { UserDefaults.standard.set(true, forKey: "quickRunPending") }
        return .result()
    }
}

struct PorzadekShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SzybkiPorzadekIntent(),
                    phrases: ["Uporządkuj pliki w \(.applicationName)", "Szybki porządek w \(.applicationName)"])
    }
}
