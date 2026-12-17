import Foundation

public enum Prompt {
    public static func build(_ struktura: [String]) -> String { build(.komputer) }

    /// Prompt dla AI według profilu. `scan` (opcjonalnie) dodaje listę istniejących folderów użytkownika jako dozwolonych celów.
    public static func build(_ profile: Profile, scan: Scan? = nil) -> String {
        let roles = scan.map { AutoPlanner.folders(for: $0, profile: profile) }
        let lines = Rola.allCases.compactMap { r -> String? in
            guard let f = roles?[r] ?? profile.folder(r) else { return nil }
            return "- \(f) — \(r.opis)"
        }.joined(separator: "\n")
        let who = Rola.allCases.filter { profile.wlaczona($0) && ![.inbox, .przejrzenia, .stare, .archiwum].contains($0) }
            .map { $0.etykieta.lowercased() }.joined(separator: ", ")
        let own = scan.map { s in
            Util.allowedRoots(s).filter { !s.struktura.contains($0) }.map { "- \($0)" }.joined(separator: "\n")
        } ?? ""
        let ownBlock = own.isEmpty ? "" : """

MOJE WŁASNE FOLDERY (też mogą być celem — wolę je od tworzenia nowych, gdy pasują tematycznie):
\(own)
"""
        return """
Jesteś asystentem porządkującym pliki. W załączniku jest plik skan.json z aplikacji „Porządek” (iPhone/iPad, aplikacja Pliki).
Zawiera WIZYTÓWKI folderów (nie pełną listę plików) i listę luźnych plików z głównego folderu.
Twoje zadanie: zwróć WYŁĄCZNIE poprawny JSON plan.json (bez komentarzy i tekstu wokół).

MOJE OBSZARY: \(who).
Lubię porządek w folderach o czytelnych nazwach. Jeśli mam już folder na dany temat — kieruj tam pliki, nie twórz drugiego.

STRUKTURA DOCELOWA (pierwszy człon każdego „cel” MUSI być jednym z nich albo jednym z moich folderów poniżej):
\(lines)\(ownBlock)

ZASADY BEZPIECZEŃSTWA:
1. Foldery z "ochrona": "KLODKA" lub sygnałem "APLIKACJA" (foldery innych aplikacji, np. GarageBand, VLC) → zawsze "ZOSTAW".
2. Foldery z "ochrona": "WYSOKA" (sesje zdjęć, projekty, kod) → nigdy "ROZPAKUJ"; najwyżej "PRZENIES_W_CALOSCI".
3. W razie wątpliwości "ZOSTAW". "ROZPAKUJ" tylko dla oczywistego bałaganu (np. Pobrane).
4. Nie dawaj decyzji podfolderom folderu przenoszonego w całości lub zostawianego.
5. Aplikacja NIC nie usuwa. Rzeczy stare i zbędne możesz ZAPROPONOWAĆ do usunięcia celem "\(profile.folder(.stare) ?? "Do usunięcia")/...".
   Nigdy nie kieruj tam kluczy, haseł, dokumentów, zdjęć, projektów ani kodu.
6. Używaj WYŁĄCZNIE identyfikatorów ze skanu (F0001, P0001, K1). Nie wymyślaj ID.
7. Pliki towarzyszące (.aae, .xmp, .srt, .asd, zdjęcia na żywo .HEIC+.MOV) aplikacja przenosi sama razem z plikiem głównym.
8. Ścieżki "cel" są WZGLĘDNE, z ukośnikiem "/", bez "..". Nazwy istniejących folderów przepisuj DOKŁADNIE, łącznie ze spacjami na końcu.

SCHEMAT plan.json:
{
  "format": "porzadek.plan",
  "wersja": 1,
  "skan_id": "<skopiuj skan_id ze skanu>",
  "opis": "<krótki opis>",
  "foldery": [
    {"id": "F0012", "sciezka": "<dokładnie jak w skanie>", "decyzja": "PRZENIES_W_CALOSCI",
     "cel": "\(profile.folder(.fotografia) ?? "Zdjęcia")/2024/Nazwa_sesji", "uzasadnienie": "krótko dlaczego"},
    {"id": "F0003", "sciezka": "...", "decyzja": "ROZPAKUJ"},
    {"id": "F0007", "sciezka": "...", "decyzja": "ZOSTAW"}
  ],
  "reguly": [
    {"id": "R1", "nazwa": "Faktury", "gdy": {"rozszerzenia": [".pdf"], "slowa": ["faktur*"]},
     "cel": "\(profile.folder(.dokumenty) ?? "Ważne dokumenty")/Faktury/{rok}"}
  ],
  "domyslnie_dla_luznych": "\(profile.folder(.inbox) ?? "00_INBOX")",
  "wyjatki_plikow": [
    {"id": "P0017", "decyzja": "PRZENIES", "cel": "\(profile.folder(.dokumenty) ?? "Ważne dokumenty")/Umowy"},
    {"id": "P0021", "decyzja": "ZOSTAW"}
  ]
}

ZNACZENIE PÓL:
- foldery[].decyzja: "ZOSTAW" | "PRZENIES_W_CALOSCI" | "ROZPAKUJ". Dla PRZENIES_W_CALOSCI "cel" to PEŁNA nowa ścieżka (z nazwą, min. 2 poziomy).
- reguly: dla luźnych plików (z "luzne_pliki" i plików leżących bezpośrednio w folderach ROZPAKUJ). Wygrywa PIERWSZA pasująca.
  "zrodla": ID (K…/F…); "slowa": CAŁE wyrazy z nazwy (bez wielkości liter i polskich znaków; „*” na końcu = początek wyrazu,
  np. "wyklad*" pasuje do „Wykład5”, a "pit" pasuje do „PIT-37”, ale nie do „Spitzer”); "regex" (opcjonalny, (?i) = bez wielkości liter);
  "mod_od"/"mod_do": RRRR-MM-DD. "cel" reguły to FOLDER. Zmienne: {rok}, {miesiac}, {roz}, {zrodlo}.
- domyslnie_dla_luznych: cel dla plików bez reguły albo "ZOSTAW".
- wyjatki_plikow: decyzje dla pojedynczych plików ("PRZENIES" z "cel" albo "ZOSTAW").

Nie używaj innych pól. Zwróć tylko JSON.
"""
    }
}
