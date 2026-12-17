"""Gotowa instrukcja dla zewnętrznego AI (przycisk „Kopiuj prompt dla AI”)."""
from __future__ import annotations

PROMPT = """Jesteś asystentem porządkującym pliki. W załączniku jest plik skan.json z aplikacji „Porządek”.
Zawiera WIZYTÓWKI folderów (nie pełną listę plików) i listę luźnych plików ze stref bałaganu.
Twoje zadanie: zwróć WYŁĄCZNIE poprawny JSON plan.json (bez komentarzy i tekstu wokół).

KIM JESTEM: studiuję, prowadzę warsztaty psychologiczne, tworzę aplikacje, robię projekty (np. druk 3D),
działam twórczo, gromadzę literaturę, fotografuję, mam też rzeczy „dla zabawy” (np. paczki filmów dialogowych).

STRUKTURA DOCELOWA (pierwszy człon każdego „cel” MUSI być jednym z nich):
{struktura}

Podfoldery twórz z głową, np. 30_APLIKACJE/<nazwa_aplikacji>, 40_PROJEKTY/Druk_3D/<projekt>,
20_WARSZTATY/<temat_warsztatu>, 60_ZABAWY/Filmy_dialogowe, 90_WAZNE_DOKUMENTY/Klucze_i_hasla.

ZASADY BEZPIECZEŃSTWA:
1. Foldery z "ochrona": "KLODKA" → zawsze "ZOSTAW".
2. Foldery z "ochrona": "WYSOKA" (sesje RAW/JPG, projekty, kod) → nigdy "ROZPAKUJ"; najwyżej "PRZENIES_W_CALOSCI".
3. W razie wątpliwości wybierz "PRZENIES_W_CALOSCI" (folder przenoszony jako nietknięta paczka)
   albo "ZOSTAW". "ROZPAKUJ" tylko dla oczywistego bałaganu (mieszanina niepowiązanych plików).
4. Nie dawaj decyzji podfolderom folderu przenoszonego w całości lub zostawianego.
   Podfoldery folderu "ROZPAKUJ" mogą (i powinny) mieć własne decyzje; bez decyzji zostają na miejscu.
5. Aplikacja NIC nie usuwa. Rzeczy stare i nieużywane (stare instalatory, duplikaty, nieudane pobrania,
   foldery z sygnałem "STARE", jeśli wyglądają na zbędne) możesz ZAPROPONOWAĆ do usunięcia celem
   "98_STARE_DO_USUNIECIA/..." — użytkownik przejrzy je i sam zdecyduje. NIGDY nie kieruj tam kluczy,
   haseł, dokumentów, zdjęć, projektów ani kodu. Gdy rzecz jest stara, ale wartościowa → "99_ARCHIWUM/...";
   gdy nie wiesz → "_DO_PRZEJRZENIA/...".
   Klucze, hasła, pliki .jks/.keystore/.pem, umowy, faktury, dokumenty → "90_WAZNE_DOKUMENTY/...".
6. Używaj WYŁĄCZNIE identyfikatorów ze skanu (F0001, P0001, K1). Nie wymyślaj ID.
7. Rzeczy, które muszą istnieć razem, zostają razem: foldery z sygnałem "KOD" (repozytoria, także
   pobrane jako ZIP z GitHuba), projekty i programy przenoś tylko w całości. Pliki towarzyszące
   (.asd, .xmp, .srt, .aae, .cue…) aplikacja sama przenosi razem z ich plikiem głównym.
8. Ścieżki "cel" są WZGLĘDNE wobec katalogu bazowego, z ukośnikiem "/", bez "..", bez liter dysków,
   bez znaków <>:"|?*.

SCHEMAT plan.json:
{{
  "format": "porzadek.plan",
  "wersja": 1,
  "skan_id": "<skopiuj skan_id ze skanu>",
  "opis": "<krótki opis planu>",
  "foldery": [
    {{"id": "F0012", "sciezka": "<dokładnie jak w skanie>", "decyzja": "PRZENIES_W_CALOSCI",
      "cel": "80_FOTOGRAFIA/2023/2023-05_Nazwa_sesji", "uzasadnienie": "krótko dlaczego"}},
    {{"id": "F0003", "sciezka": "...", "decyzja": "ROZPAKUJ", "uzasadnienie": "..."}},
    {{"id": "F0007", "sciezka": "...", "decyzja": "ZOSTAW"}}
  ],
  "reguly": [
    {{"id": "R1", "nazwa": "Faktury",
      "gdy": {{"zrodla": ["K1"], "rozszerzenia": [".pdf"], "slowa": ["faktura", "rachunek"],
              "regex": null, "mod_od": "2024-01-01", "mod_do": null}},
      "cel": "90_WAZNE_DOKUMENTY/Faktury/{{rok}}"}}
  ],
  "domyslnie_dla_luznych": "00_INBOX/{{zrodlo}}",
  "wyjatki_plikow": [
    {{"id": "P0017", "decyzja": "PRZENIES", "cel": "90_WAZNE_DOKUMENTY/Umowy", "uzasadnienie": "..."}},
    {{"id": "P0021", "decyzja": "ZOSTAW"}}
  ]
}}

ZNACZENIE PÓL:
- foldery[].decyzja: "ZOSTAW" | "PRZENIES_W_CALOSCI" | "ROZPAKUJ".
  Dla PRZENIES_W_CALOSCI "cel" to PEŁNA NOWA ŚCIEŻKA folderu (łącznie z jego nazwą, min. 2 poziomy).
- reguly: dotyczą luźnych plików (z "luzne_pliki" oraz plików leżących bezpośrednio w folderach ROZPAKUJ).
  Sprawdzane po kolei — wygrywa PIERWSZA pasująca. Wszystkie podane warunki muszą być spełnione.
  "zrodla": ID korzeni (K…) lub folderów (F…); "slowa": fragmenty nazwy (bez wielkości liter i polskich znaków);
  "regex": opcjonalny (rozróżnia wielkość liter; dodaj (?i) by ignorować), maks. 200 znaków;
  "mod_od"/"mod_do": daty RRRR-MM-DD. "cel" reguły to FOLDER docelowy (nazwa pliku zostaje).
  Zmienne w celu: {{rok}}, {{miesiac}}, {{roz}}, {{zrodlo}} (rok/miesiąc z daty modyfikacji, zrodlo = nazwa folderu źródłowego).
- domyslnie_dla_luznych: cel dla plików bez pasującej reguły albo "ZOSTAW".
- wyjatki_plikow: decyzje dla pojedynczych plików (mają pierwszeństwo przed regułami);
  "decyzja": "PRZENIES" (wymaga "cel" = folder) lub "ZOSTAW".

Nie używaj żadnych innych pól. Zwróć tylko JSON.
"""


def build(struktura: list[str]) -> str:
    from .config import OPISY_STRUKTURY
    lines = [f"- {s}" + (f" — {OPISY_STRUKTURY[s]}" if s in OPISY_STRUKTURY else "") for s in struktura]
    return PROMPT.format(struktura="\n".join(lines))
