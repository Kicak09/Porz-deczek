# Symulacja: 14 person (studenci i młodzi dorośli)

Sprawdza plan automatyczny na realistycznych zestawach plików (prawdziwy skaner, planer i kompilator z `../Core`).

```
python3 persony.py && python3 holdout.py
swift run Sym persony.json wynik.json && python3 ocena2.py wynik.json
swift run Sym holdout.json wynik_h.json && python3 ocena2.py wynik_h.json holdout.json
```

- `persony.py`: 10 person (168 plików), na których strojone były reguły.
- `holdout.py`: 4 osoby dopisane później, bez strojenia pod nie (uczciwa miara).
- `ocena2.py`: „trafnie”, „w INBOX”, „błędnie” oraz czy foldery użytkownika zostały nietknięte. Dopuszczalne alternatywy są wypisane jawnie w słowniku `ALT`.
