# Porządek Mobile (iPhone / iPad)

Porządkuje pliki z aplikacji **Pliki** („Na moim iPhonie/iPadzie” albo dowolny wybrany folder). Działa jak Porządek na komputerze:

1. **Skan** (tylko odczyt: nazwy, rozmiary, daty — nigdy zawartość plików),
2. **Plan**: automatyczny (offline) albo od AI (kopiujesz prompt i skan, a odpowiedź wklejasz),
3. **Podgląd**: każdy element można zostawić, przenieść gdzie indziej albo odblokować,
4. **Wykonanie** z dziennikiem, a w **Historii** można cofnąć zmiany lub przywrócić stan sprzed operacji.

Zasady: aplikacja nigdy nie usuwa plików i nigdy nie nadpisuje (zajęta nazwa dostaje „(1)”). Plik `_NIE_RUSZAJ.txt` blokuje folder. Foldery innych aplikacji, projekty, repozytoria i sesje zdjęć są chronione. Puste foldery trafiają do `_DO_PRZEJRZENIA/_PUSTE_FOLDERY`.

## Instalacja (Sideloadly)

1. Pobierz `PorzadekMobile-<wersja>.ipa` z [Releases](https://github.com/Kicak09/Porz-deczek/releases) (tag `mobile-v…`).
2. W Sideloadly podłącz iPhone/iPada kablem, przeciągnij plik .ipa, wpisz Apple ID i kliknij Start.
3. Na urządzeniu włącz Ustawienia → Ogólne → VPN i urządzenia → zaufaj swojemu Apple ID. Na iOS 16+ włącz też Ustawienia → Prywatność → Tryb dewelopera.
4. Przy darmowym Apple ID aplikacja działa 7 dni. Sideloadly może ją odświeżać automatycznie.

## Budowanie

- Rdzeń `Core/` (Swift Package, bez UI): `cd ios/Core && swift test` działa też na Linuksie.
- Aplikację buduje CI (`.github/workflows/ios.yml`) na macOS: XcodeGen → xcodebuild bez podpisu → `.ipa`.
