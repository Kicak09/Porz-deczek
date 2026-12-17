import Foundation

public enum Prompt {
    public static func build(_ struktura: [String]) -> String {
        let lines = struktura.map { s in "- \(s)" + (Util.opisy[s].map { " — \($0)" } ?? "") }.joined(separator: "\n")
        return """
Jesteś asystentem porządkującym pliki. W załączniku jest plik skan.json z aplikacji „Porządek” (iPhone/iPad, aplikacja Pliki).
Zawiera WIZYTÓWKI folderów (nie pełną listę plików) i listę luźnych plików z głównego folderu.
Twoje zadanie: zwróć WYŁĄCZNIE poprawny JSON plan.json (bez komentarzy i tekstu wokół).

KIM JESTEM: studiuję, prowadzę warsztaty psychologiczne, tworzę aplikacje, robię projekty (np. druk 3D),
działam twórczo, gromadzę literaturę, fotografuję, mam też rzeczy „dla zabawy” (np. paczki filmów dialogowych).

STRUKTURA DOCELOWA (pierwszy człon każdego „cel” MUSI być jednym z nich):
\(lines)

ZASADY BEZPIECZEŃSTWA:
1. Foldery z "ochrona": "KLODKA" lub sygnałem "APLIKACJA" (foldery innych aplikacji, np. GarageBand, VLC) → zawsze "ZOSTAW".
2. Foldery z "ochrona": "WYSOKA" (sesje zdjęć, projekty, kod) → nigdy "ROZPAKUJ"; najwyżej "PRZENIES_W_CALOSCI".
3. W razie wątpliwości "ZOSTAW". "ROZPAKUJ" tylko dla oczywistego bałaganu (np. Pobrane).
4. Nie dawaj decyzji podfolderom folderu przenoszonego w całości lub zostawianego.
5. Aplikacja NIC nie usuwa. Rzeczy stare i zbędne możesz ZAPROPONOWAĆ do usunięcia celem "98_STARE_DO_USUNIECIA/...".
   Nigdy nie kieruj tam kluczy, haseł, dokumentów, zdjęć, projektów ani kodu.
6. Używaj WYŁĄCZNIE identyfikatorów ze skanu (F0001, P0001, K1). Nie wymyślaj ID.
7. Pliki towarzyszące (.aae, .xmp, .srt, .asd, zdjęcia na żywo .HEIC+.MOV) aplikacja przenosi sama razem z plikiem głównym.
8. Ścieżki "cel" są WZGLĘDNE, z ukośnikiem "/", bez "..", bez znaków <>:"|?*.

SCHEMAT plan.json:
{
  "format": "porzadek.plan",
  "wersja": 1,
  "skan_id": "<skopiuj skan_id ze skanu>",
  "opis": "<krótki opis>",
  "foldery": [
    {"id": "F0012", "sciezka": "<dokładnie jak w skanie>", "decyzja": "PRZENIES_W_CALOSCI",
     "cel": "80_FOTOGRAFIA/2024/Nazwa_sesji", "uzasadnienie": "krótko dlaczego"},
    {"id": "F0003", "sciezka": "...", "decyzja": "ROZPAKUJ"},
    {"id": "F0007", "sciezka": "...", "decyzja": "ZOSTAW"}
  ],
  "reguly": [
    {"id": "R1", "nazwa": "Faktury", "gdy": {"rozszerzenia": [".pdf"], "slowa": ["faktura"]},
     "cel": "90_WAZNE_DOKUMENTY/Faktury/{rok}"}
  ],
  "domyslnie_dla_luznych": "00_INBOX",
  "wyjatki_plikow": [
    {"id": "P0017", "decyzja": "PRZENIES", "cel": "90_WAZNE_DOKUMENTY/Umowy"},
    {"id": "P0021", "decyzja": "ZOSTAW"}
  ]
}

ZNACZENIE PÓL:
- foldery[].decyzja: "ZOSTAW" | "PRZENIES_W_CALOSCI" | "ROZPAKUJ". Dla PRZENIES_W_CALOSCI "cel" to PEŁNA nowa ścieżka (z nazwą, min. 2 poziomy).
- reguly: dla luźnych plików (z "luzne_pliki" i plików leżących bezpośrednio w folderach ROZPAKUJ). Wygrywa PIERWSZA pasująca.
  "zrodla": ID (K…/F…); "slowa": fragmenty nazwy (bez wielkości liter i polskich znaków); "regex" (opcjonalny, (?i) = bez wielkości liter);
  "mod_od"/"mod_do": RRRR-MM-DD. "cel" reguły to FOLDER. Zmienne: {rok}, {miesiac}, {roz}, {zrodlo}.
- domyslnie_dla_luznych: cel dla plików bez reguły albo "ZOSTAW".
- wyjatki_plikow: decyzje dla pojedynczych plików ("PRZENIES" z "cel" albo "ZOSTAW").

Nie używaj innych pól. Zwróć tylko JSON.
"""
    }
}
