# Persony: pliki (ścieżka, data, oczekiwana kategoria). Kategorie:
# STUDIA DOK HASLA FOTO ZRZUT BIBL TWORCZ PROJ ZABAWY STARE INBOX(ok w inbox) WLASNY:<folder> (powinno trafić do własnego folderu) ZOSTAW
import json
P = {}
def p(name, opis, files): P[name] = {"opis": opis, "pliki": [{"s": s, "d": d, "e": e} for s, d, e in files]}

p("01_Ola_psychologia", "20 l., psychologia I rok, iPad + GoodNotes, robi zrzuty slajdów", [
 ("Wyklad 5 - psychologia poznawcza.pdf","2025-11-04","STUDIA"),("Psychologia rozwoju - notatki.pdf","2025-10-20","STUDIA"),
 ("Biologiczne podstawy zachowania W3.pdf","2025-10-15","STUDIA"),("Skan 12 lis 2025.pdf","2025-11-12","INBOX"),
 ("Zrzut ekranu 2025-11-03 o 10.14.22.png","2025-11-03","ZRZUT"),("Zrzut ekranu 2025-11-03 o 10.15.01.png","2025-11-03","ZRZUT"),
 ("IMG_4410.HEIC","2025-09-28","FOTO"),("IMG_4411.HEIC","2025-09-28","FOTO"),("IMG_4411.MOV","2025-09-28","FOTO"),
 ("Legitymacja studencka skan.pdf","2025-10-01","DOK"),("Plan zajęć sem zimowy.pdf","2025-10-01","STUDIA"),
 ("Kolokwium logika - odpowiedzi.docx","2025-11-20","STUDIA"),("Esej - Freud vs Jung.docx","2025-11-18","STUDIA"),
 ("Rachunek prawdopodobieństwa zadania.pdf","2025-11-02","STUDIA"),("Memorandum samorzadu.pdf","2025-10-10","STUDIA"),
 ("Psychologia/Semestr 1/Wprowadzenie W1.pdf","2025-10-02","ZOSTAW"),("Psychologia/Semestr 1/Wprowadzenie W2.pdf","2025-10-09","ZOSTAW"),
 ("Psychologia/Semestr 1/Statystyka cw1.pdf","2025-10-05","ZOSTAW"),
 ("Statystyka cw4.pdf","2025-11-06","WLASNY:Psychologia"),("Wprowadzenie W6.pdf","2025-11-13","WLASNY:Psychologia"),
 ("Bilet PKP Kraków-Warszawa.pdf","2025-11-21","DOK"),("przepis na bananowy chlebek.pdf","2025-10-30","INBOX"),
])
p("02_Kuba_informatyka", "22 l., informatyka, kod w zipach, memy, iPhone + MacBook", [
 ("lab3.zip","2025-11-05","STUDIA"),("projekt-zespolowy-main/README.md","2025-11-01","APLIK"),("projekt-zespolowy-main/package.json","2025-11-01","APLIK"),
 ("projekt-zespolowy-main/src/index.js","2025-11-01","APLIK"),("Algorytmy_W04.pdf","2025-10-28","STUDIA"),("Sieci komputerowe - lab 2 sprawozdanie.pdf","2025-10-21","STUDIA"),
 ("Bazy danych projekt.docx","2025-11-12","STUDIA"),("mem_debugging.jpg","2025-11-03","ZABAWY"),("meme-recursion.png","2025-10-19","ZABAWY"),
 ("CV_Jakub_Nowak_EN.pdf","2025-09-15","DOK"),("Screenshot 2025-11-02 at 21.11.05.png","2025-11-02","ZRZUT"),
 ("ssh_key_backup.txt","2025-06-01","HASLA"),("2FA backup codes github.txt","2025-03-01","HASLA"),("Clean Code.epub","2024-12-01","BIBL"),
 ("Spitzer - analiza.pdf","2025-11-09","STUDIA"),("Capital One statement.pdf","2025-10-01","DOK"),("Docker.dmg","2024-02-01","STARE"),
 ("Uczelnia/Matematyka dyskretna/zadania 1.pdf","2025-10-03","ZOSTAW"),("Matematyka dyskretna zadania 5.pdf","2025-11-07","WLASNY:Uczelnia"),
])
p("03_Zuza_marketing", "24 l., pracuje w marketingu, faktury B2B, podróże", [
 ("Faktura_FV_2025_10_03.pdf","2025-10-31","DOK"),("Faktura_FV_2025_11_04.pdf","2025-11-30","DOK"),("Umowa B2B Agencja X.pdf","2025-02-01","DOK"),
 ("PIT-37_2024.pdf","2025-04-10","DOK"),("Potwierdzenie przelewu czynsz listopad.pdf","2025-11-05","DOK"),("Boarding pass WAW-BCN.pdf","2025-07-01","DOK"),
 ("Invoice_Canva_Pro.pdf","2025-08-01","DOK"),("Ubezpieczenie podróżne polisa.pdf","2025-06-28","DOK"),
 ("Kampania Q4 - brief.docx","2025-10-02","PRACA"),("Raport social media wrzesien.xlsx","2025-10-05","PRACA"),("Prezentacja dla klienta.key","2025-10-15","PRACA"),
 ("IMG_8812.JPG","2025-07-03","FOTO"),("IMG_8813.JPG","2025-07-03","FOTO"),("Nagranie 3.m4a","2025-10-20","INBOX"),
 ("Mieszkanie/umowa najmu.pdf","2024-09-01","ZOSTAW"),("Mieszkanie/protokol zdawczo-odbiorczy.pdf","2024-09-01","ZOSTAW"),
 ("Rachunek za prad pazdziernik.pdf","2025-11-03","WLASNY:Mieszkanie"),("Praca/Agencja X/logo.png","2025-03-01","ZOSTAW"),
 ("Brief kampania wiosenna.docx","2025-11-25","WLASNY:Praca"),
])
p("04_Michal_prawo", "21 l., prawo, dużo PDF-ów aktów i orzeczeń", [
 ("Kodeks cywilny 2025.pdf","2025-01-10","STUDIA"),("Kazusy prawo karne cw 6.docx","2025-11-10","STUDIA"),("Orzeczenie SN III CZP 12-24.pdf","2025-11-02","STUDIA"),
 ("Prawo rzymskie - skrypt.pdf","2025-10-01","STUDIA"),("Egzamin konstytucyjne pytania.docx","2025-06-01","STUDIA"),("Wyklad prawo administracyjne 7.pdf","2025-11-19","STUDIA"),
 ("Pismo procesowe wzor.docx","2025-10-22","STUDIA"),("Dziennik Ustaw 2024 poz 1061.pdf","2025-10-30","STUDIA"),
 ("Zaświadczenie o niekaralności.pdf","2025-03-03","DOK"),("Recepta.pdf","2025-11-01","DOK"),("Zrzut ekranu 2025-11-11.png","2025-11-11","ZRZUT"),
 ("IMG_0042.HEIC","2025-08-15","FOTO"),("Dialogi z filmu - quiz.docx","2025-11-14","ZABAWY"),("Klucze do mieszkania - kto ma.txt","2025-09-01","INBOX"),
 ("Prawo/Rok 2/Prawo cywilne W1.pdf","2025-10-01","ZOSTAW"),("Prawo cywilne W8.pdf","2025-11-26","WLASNY:Prawo"),
])
p("05_Natalia_architektura", "19 l., architektura, iPad Procreate/Shapr3D, zdjęcia makiet", [
 ("Szkic elewacji.procreate","2025-11-01","TWORCZ"),("Makieta kawiarni.shapr","2025-10-25","PROJ"),("Render salon v3.png","2025-11-09","PROJ"),
 ("Render salon v4 FINAL.png","2025-11-10","PROJ"),("Portfolio 2025.pdf","2025-09-01","PROJ"),("Historia architektury W2.pdf","2025-10-08","STUDIA"),
 ("Rysunek odręczny - zadanie 4.pdf","2025-11-04","STUDIA"),("IMG_1001.HEIC","2025-11-02","FOTO"),("IMG_1002.HEIC","2025-11-02","FOTO"),
 ("IMG_1003.HEIC","2025-11-02","FOTO"),("Makieta/IMG_2001.HEIC","2025-10-20","ZOSTAW"),("Makieta/IMG_2002.HEIC","2025-10-20","ZOSTAW"),
 ("Makieta/IMG_2003.HEIC","2025-10-20","ZOSTAW"),("Makieta/IMG_2004.HEIC","2025-10-20","ZOSTAW"),("model_krzesla.obj","2025-10-30","PROJ"),
 ("Paleta kolorów.swatches","2025-09-12","TWORCZ"),("Zrzut ekranu 2025-10-01 o 08.00.00.png","2025-10-01","ZRZUT"),
])
p("06_Bartek_medycyna", "23 l., medycyna, Anki, nagrania wykładów, atlasy", [
 ("Anatomia Netter atlas.pdf","2023-10-01","BIBL"),("Fizjologia seminarium 3.pptx","2025-11-03","STUDIA"),("Biochemia - cykl Krebsa notatki.pdf","2025-10-27","STUDIA"),
 ("Farmakologia.apkg","2025-11-15","STUDIA"),("Nagranie 12.m4a","2025-11-04","STUDIA"),("Nagranie 13.m4a","2025-11-06","STUDIA"),("Wykład histologia 9.m4a","2025-11-08","STUDIA"),
 ("Wyniki badań krwi.pdf","2025-09-20","DOK"),("Skierowanie.pdf","2025-09-18","DOK"),("Harmonogram dyżurów.xlsx","2025-11-01","STUDIA"),
 ("Patofizjologia - Kastl - kazusy.pdf","2025-11-10","STUDIA"),("IMG_5501.HEIC","2025-08-02","FOTO"),("Trening siłowy plan.pdf","2025-01-05","INBOX"),
 ("Medycyna/Anatomia/kości.pdf","2024-11-01","ZOSTAW"),("Anatomia - stawy.pdf","2025-11-20","WLASNY:Medycyna"),
])
p("07_Wiktoria_grafik", "25 l., freelancerka graficzka, foldery klientów", [
 ("Klienci/Kowalski Piekarnia/logo v2.ai","2025-09-01","ZOSTAW"),("Klienci/Kowalski Piekarnia/wizytowki.pdf","2025-09-03","ZOSTAW"),
 ("Klienci/Studio Yoga Om/plakat.psd","2025-10-01","ZOSTAW"),("logo_kowalski_v3_final.ai","2025-11-03","WLASNY:Klienci"),
 ("Plakat Yoga Om poprawki.psd","2025-11-12","WLASNY:Klienci"),("Faktura 11-2025 Kowalski.pdf","2025-11-30","DOK"),
 ("Moodboard jesień.png","2025-10-05","TWORCZ"),("Font Montserrat.zip","2025-01-01","TWORCZ"),("Mockup kubka.psd","2025-08-01","TWORCZ"),
 ("Ilustracja kot.procreate","2025-10-20","TWORCZ"),("Umowa o dzieło wzór.docx","2025-02-01","DOK"),("IMG_3300.HEIC","2025-10-10","FOTO"),
 ("Adobe Creative Cloud Installer.dmg","2024-01-01","STARE"),("haslo do wifi kawiarnia.txt","2025-06-01","HASLA"),
])
p("08_Pawel_erasmus", "20 l., Erasmus w Hiszpanii, nazwy po angielsku", [
 ("Learning Agreement signed.pdf","2025-09-01","DOK"),("Lecture 3 - Microeconomics.pdf","2025-10-10","STUDIA"),("Lecture 4 - Microeconomics.pdf","2025-10-17","STUDIA"),
 ("Assignment 2 - Marketing.docx","2025-11-02","STUDIA"),("Midterm exam schedule.pdf","2025-10-01","STUDIA"),("EHIC insurance card.pdf","2025-08-20","DOK"),
 ("Ryanair booking confirmation.pdf","2025-08-25","DOK"),("Rental contract Valencia.pdf","2025-08-28","DOK"),("Transcript of Records.pdf","2025-07-01","DOK"),
 ("IMG_7001.JPG","2025-09-20","FOTO"),("IMG_7002.JPG","2025-09-20","FOTO"),("Screen Recording 2025-10-03.mov","2025-10-03","ZRZUT"),
 ("Spanish A2 vocabulary.pdf","2025-09-15","STUDIA"),("Tapas recipes.pdf","2025-10-01","INBOX"),("Erasmus/Grant/Grant agreement.pdf","2025-06-01","ZOSTAW"),
 ("Erasmus grant payment confirmation.pdf","2025-09-30","WLASNY:Erasmus"),
])
p("09_Kasia_muzyka", "22 l., produkcja muzyczna, GarageBand i nagrania głosowe", [
 ("Bit 14 stems/kick.wav","2025-10-01","ZOSTAW"),("Bit 14 stems/snare.wav","2025-10-01","ZOSTAW"),("Bit 14 stems/bass.wav","2025-10-01","ZOSTAW"),
 ("Bit 14 stems/vocal.wav","2025-10-01","ZOSTAW"),("Tekst - nocne miasto.txt","2025-10-12","TWORCZ"),("Nowe nagranie 41.m4a","2025-11-02","TWORCZ"),
 ("Nowe nagranie 42.m4a","2025-11-03","TWORCZ"),("demo_mix_v2.mp3","2025-11-05","TWORCZ"),("Harmonia - ćwiczenia.pdf","2025-10-20","STUDIA"),
 ("Kontrakt koncert klub Pod Minogą.pdf","2025-11-01","DOK"),("Okładka singla.png","2025-11-08","TWORCZ"),("IMG_9001.HEIC","2025-11-09","FOTO"),
 ("Karaoke playlista.txt","2025-07-07","ZABAWY"),("sample pack lofi.zip","2025-06-01","TWORCZ"),
])
p("10_Adam_praca_zaoczne", "26 l., pracuje i studiuje zaocznie, pisze magisterkę", [
 ("Praca_mgr_v7_FINAL2.docx","2025-11-28","STUDIA"),("Praca_mgr_v6.docx","2025-11-10","STUDIA"),("Bibliografia magisterka.bib","2025-11-20","STUDIA"),
 ("Raport Q3.xlsx","2025-10-05","PRACA"),("Notatka ze spotkania z zarządem.docx","2025-10-15","PRACA"),("Prezentacja budżet 2026.pptx","2025-11-18","PRACA"),
 ("Umowa o pracę aneks.pdf","2025-07-01","DOK"),("PIT-11 2024.pdf","2025-02-20","DOK"),("Mandat.pdf","2025-05-05","DOK"),
 ("Zjazd 4 - zarządzanie projektami.pdf","2025-11-15","STUDIA"),("IMG_6000.HEIC","2025-10-11","FOTO"),("Zrzut ekranu 2025-11-19 o 13.00.00.png","2025-11-19","ZRZUT"),
 ("Office installer.pkg","2023-01-01","STARE"),("Kurs Excel certyfikat.pdf","2025-04-01","DOK"),("Praca/Raporty/Raport Q2.xlsx","2025-07-05","ZOSTAW"),
 ("Raport Q4 szkic.xlsx","2025-11-30","WLASNY:Praca"),
])
json.dump(P, open("persony.json","w"), ensure_ascii=False, indent=1)
print(sum(len(v["pliki"]) for v in P.values()), "plików")
