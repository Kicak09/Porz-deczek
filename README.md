# Porządek — bezpieczne porządkowanie plików

Lokalna aplikacja (Python 3.10+, wyłącznie biblioteka standardowa) do porządkowania dysku w 4 krokach:

1. **Skan (tylko odczyt)**: zapisuje zwięzły `skan.json` z „wizytówkami” folderów. Czyta wyłącznie metadane, więc nie pobiera plików „tylko online” z OneDrive, iCloud ani Google Drive.
2. **Analiza AI**: wysyłasz `skan.json` do czatu z AI razem z promptem z przycisku **„Kopiuj prompt dla AI”**. AI zwraca `plan.json`.
3. **Podgląd i korekta**: wczytujesz plan i oglądasz tabelę „stara ścieżka → nowa ścieżka”. Możesz zmienić decyzję lub cel dowolnej pozycji.
4. **Wykonanie i cofanie**: pliki są przenoszone bezpiecznie, a dziennik `historia/undo_….json` pozwala cofnąć operację jednym kliknięciem.

Działa w 100% lokalnie. Interfejs otwiera się w przeglądarce pod `127.0.0.1` i jest chroniony losowym tokenem.

## Uruchomienie

| System | Jak |
|---|---|
| Windows (zalecane) | Z zakładki **Releases** pobierz `Porzadek-Instalator-X.Y.Z.exe` i uruchom. Instalator nie wymaga uprawnień administratora, nie wymaga Pythona i tworzy skróty na Pulpicie oraz w menu Start (z deinstalatorem). Wersja przenośna: `Porzadek-Windows-przenosny-X.Y.Z.zip` (najpierw wypakuj, potem `Porzadek.exe`). |
| Windows z Pythonem | Dwuklik `Uruchom_Porzadek.bat` |
| macOS | Dwuklik `Uruchom_Porzadek.command` (za pierwszym razem: prawy klik → Otwórz) |
| Dowolny system | `python uruchom.py` (opcje: `--port 8765`, `--bez-przegladarki`, `--dane ŚCIEŻKA`) |

Dane aplikacji (skany, plany, historia, piaskownica) trafiają do `dane/` obok programu. W wersji .exe trafiają do `%LOCALAPPDATA%\Porzadek` (Windows) lub `~/Library/Application Support/Porzadek` (macOS).

**Zacznij od przycisku „Piaskownica”.** Tworzy on atrapy plików (bałagan, sesję RAW/JPG, folder z `_NIE_RUSZAJ.txt`, projekt kodu) i przykładowy plan, więc całą pętlę Skan → Plan → Wykonaj → Cofnij przećwiczysz bez dotykania prawdziwych plików.


## Struktura docelowa (domyślna, do zmiany w Ustawieniach)

| Folder | Co tam trafia |
|---|---|
| `00_INBOX` | rzeczy jeszcze nieprzydzielone |
| `10_STUDIA` | studia |
| `20_WARSZTATY` | warsztaty psychologiczne |
| `30_APLIKACJE` | moje aplikacje i kod (repozytoria zawsze w całości) |
| `40_PROJEKTY` | druk 3D, elektronika, majsterkowanie |
| `50_TWORCZOSC` | muzyka, nagrania, teksty, grafika |
| `60_ZABAWY` | paczki filmów dialogowych, gry, rozrywka |
| `70_BIBLIOTEKA` | e-booki, artykuły, audiobooki, muzyka |
| `80_FOTOGRAFIA` | sesje RAW/JPG, zdjęcia z telefonu |
| `90_WAZNE_DOKUMENTY` | klucze, hasła, umowy, faktury, dokumenty |
| `98_STARE_DO_USUNIECIA` | **propozycje** do usunięcia — aplikacja nic nie kasuje, decydujesz sam po przejrzeniu |
| `99_ARCHIWUM` | stare, ale warte zachowania |
| `_DO_PRZEJRZENIA` | niejasne przypadki |

Foldery, w których nic nie zmieniło się od 3 lat, dostają w skanie sygnał `STARE` (podpowiedź dla AI).
Jeśli plan kieruje do `98_STARE_DO_USUNIECIA` folder z kodem lub wysoką ochroną, podgląd pokazuje ostrzeżenie.
Konfiguracja ze starą strukturą (≤1.0.3), jeśli nie była zmieniana, przechodzi na nową automatycznie.

## Gwarancje bezpieczeństwa

- **Nic nie jest usuwane.** Kod nie zawiera `os.remove`, `shutil.rmtree` ani `shutil.move` dla plików użytkownika. Pilnuje tego test `TestStraznik`. Jedyny wyjątek przy cofaniu: `rmdir` **pustych** folderów, które aplikacja sama utworzyła.
- **Nic nie jest nadpisywane.** Każde przeniesienie to atomowe `rename` bez nadpisania (`renamex_np(RENAME_EXCL)` na macOS, `renameat2(NOREPLACE)` na Linuksie, `MoveFileExW` bez `REPLACE_EXISTING` na Windows). Przy kolizji nazwy dostaje sufiks `nazwa (1).ext`. Foldery nigdy nie są scalane.
- **Inny dysk**: kopia do pliku tymczasowego, weryfikacja liczby plików i bajtów, potem zmiana nazwy na docelową. Oryginał trafia do `_DO_PRZEJRZENIA/_ORYGINALY_PO_KOPII/<operacja>/` na **tym samym** dysku, a usunąć go możesz tylko Ty.
- **Puste foldery po ROZPAKUJ** są przenoszone do `_DO_PRZEJRZENIA/_PUSTE_FOLDERY/`.
- **Chmura**: przeniesienie pliku „tylko online” poza jego dysk chmurowy wymusiłoby pobranie, dlatego jest domyślnie zablokowane. Odblokujesz je ręcznie dla wybranej pozycji albo w Ustawieniach.
- **Kłódka** `_NIE_RUSZAJ.txt`: folder zostaje na miejscu. Odblokowanie wymaga wpisania słowa `ODBLOKUJ` w UI i nie da się go zapisać w pliku planu.
- **Wysoka ochrona** (RAW/JPG, pliki projektów, repozytoria kodu — także pobrane jako ZIP z GitHuba bez `.git`, rozpoznawane po `.gitattributes`, `.github/`, `README`+`LICENSE`+kod, nazwach typu `projekt-main` / `narzedzie-0.0.9`): `ROZPAKUJ` jest zablokowane.
- **Rzeczy, które muszą być razem, zostają razem**: pliki towarzyszące (`.asd`, `.xmp`, `.srt`/`.vtt`, `.aae`, `.lrv`, `.cue`…) zawsze jadą tam, gdzie ich plik główny (`utwor.wav` + `utwor.wav.asd`, `film.mp4` + `film.srt`).
- **Foldery systemowe i programów** (Windows, Program Files, ProgramData, AppData, Games…) są pomijane i nigdy nieprzenoszone; folderów specjalnych profilu (Pulpit, Dokumenty, Pobrane) nie można przenieść w całości.
- **Plan od AI** jest ściśle walidowany: tylko ID ze skanu, tylko ścieżki względne wewnątrz katalogu bazowego, bez `..`, bez liter dysków, bez nazw zastrzeżonych w Windows. Przy literówkach aplikacja podpowiada „czy chodziło o…”.
- **Podgląd = wykonanie.** Wykonawca wykonuje dokładnie listę z podglądu, a zgodność pilnuje hash. Przed każdym krokiem źródło jest sprawdzane ponownie; jeśli się zmieniło, krok jest pomijany jako NIEAKTUALNY.
- **Odporność na przerwanie.** Dziennik jest zapisywany z wyprzedzeniem (`fsync` po każdym kroku). Po awarii aplikacja przy starcie odtwarza stan i pozwala cofnąć operację.
- **Zablokowane pliki** (otwarte w innym programie) są ponawiane 3 razy, a potem pomijane z opisem błędu.
- **Windows**: długie ścieżki (`\\?\`), polskie znaki, JSON w UTF-8 (także z BOM).

## Cofanie

W zakładce **Historia i cofanie**:
- **Cofnij tę operację**: odwraca przeniesienia w odwrotnej kolejności. Najpierw pokazuje podgląd przeszkód.
- **Przywróć stan sprzed tej operacji**: cofa wskazaną operację i wszystkie późniejsze, od najnowszej.
- Jeśli oryginalne miejsce jest zajęte, plik wraca jako `nazwa (przywrócony).ext`. Nic nie jest nadpisywane.

## Formaty plików

- `skan.json` (`format: porzadek.skan`): `korzenie[]`, `foldery[]` (wizytówki: `id`, `sciezka`, `pliki_lacznie`, `rozszerzenia`, `daty`, `przyklady`, `sygnaly`, `ochrona`, `tylko_online`), `luzne_pliki[]`. Foldery oznaczone jako prywatne nie zawierają nazw plików.
- `plan.json` (`format: porzadek.plan`): `foldery[]` z decyzjami `ZOSTAW` / `PRZENIES_W_CALOSCI` / `ROZPAKUJ`, `reguly[]` dla luźnych plików (rozszerzenia, słowa, regex, daty → cel ze zmiennymi `{rok}`, `{miesiac}`, `{roz}`, `{zrodlo}`), `domyslnie_dla_luznych`, `wyjatki_plikow[]`. Pełny schemat zawiera prompt z przycisku „Kopiuj prompt dla AI”.
- `undo_RRRR-MM-DD_HH-MM-SS.json` (`format: porzadek.undo`): `kroki[]` (`MKDIR`, `PRZENIESIENIE`, `PUSTY_FOLDER`; `metoda`: `RENAME` lub `KOPIA_MIEDZYDYSKOWA`; odcisk pliku; statusy), `cofniecia[]`.

## Architektura

```
porzadek/
  fsutil.py      jedyne miejsce dotykające FS: rename bez nadpisania, długie ścieżki, chmura
  scanner.py     skan tylko do odczytu, wizytówki folderów
  heuristics.py  sygnały ochrony (kłódka, RAW/JPG, projekty, jednorodność)
  schemas.py     walidacja plan.json
  rules.py       silnik reguł
  planner.py     plan → jedna lista operacji (Dry Run), kolizje, blokady
  executor.py    wykonawca
  journal.py     dziennik write-ahead + odtwarzanie po awarii
  undo.py        cofanie i „przywróć stan sprzed”
  sandbox.py     piaskownica
  server.py      http.server na 127.0.0.1 (token, kontrola Host/Origin, CSP)
  web/           interfejs (czysty HTML/CSS/JS, ciemny motyw)
tests/           python -m unittest discover -s tests -v
```

Po ręcznym uruchomieniu (Actions → „Testy i budowanie” → Run workflow) albo po dodaniu tagu `v*` GitHub Actions uruchamia testy na Windows, macOS i Linuksie (Python 3.10 i 3.13), buduje program dla Windows, sprawdza, że `Porzadek.exe` naprawdę startuje, tworzy instalator (Inno Setup) i publikuje go w Releases w wersji z `porzadek/config.py`.
