import json
P={}
def p(n,o,f): P[n]={"opis":o,"pliki":[{"s":s,"d":d,"e":e} for s,d,e in f]}
p("11_Ewa_pielegniarstwo","21 l., pielęgniarstwo, praktyki",[
 ("Praktyki - dziennik praktyk.docx","2025-11-03","STUDIA"),("Farmakologia W5.pdf","2025-11-05","STUDIA"),("Procedury pielęgniarskie notatki.pdf","2025-10-30","STUDIA"),
 ("Grafik praktyk listopad.pdf","2025-10-28","STUDIA"),("Książeczka sanepidowska skan.pdf","2025-09-01","DOK"),("Szczepienie WZW potwierdzenie.pdf","2025-09-10","DOK"),
 ("IMG_2231.HEIC","2025-10-12","FOTO"),("Zrzut ekranu 2025-11-02 o 07.12.00.png","2025-11-02","ZRZUT"),("Umowa najmu pokoju.pdf","2025-09-25","DOK"),
 ("Studia/Anatomia/układ krążenia.pdf","2025-03-01","ZOSTAW"),("Anatomia układ nerwowy.pdf","2025-11-15","STUDIA|WLASNY:Studia")])
p("12_Tomek_ekonomia","23 l., ekonomia + praca w kawiarni",[
 ("Makroekonomia kolokwium 2 odpowiedzi.pdf","2025-11-20","STUDIA"),("Ekonometria lab 4.xlsx","2025-11-12","STUDIA"),("Rachunkowość finansowa W7.pdf","2025-11-08","STUDIA"),
 ("Grafik zmian kawiarnia grudzien.pdf","2025-11-28","PRACA|INBOX"),("Umowa zlecenie kawiarnia.pdf","2025-06-01","DOK"),("PIT-11 2024 kawiarnia.pdf","2025-02-15","DOK"),
 ("Wyciąg bankowy pazdziernik.pdf","2025-11-02","DOK"),("Bilet Flixbus Wroclaw.pdf","2025-10-10","DOK"),("Hasła do kont.txt","2025-01-01","HASLA"),
 ("IMG_9912.JPG","2025-08-08","FOTO"),("mem ekonomia.jpg","2025-11-01","ZABAWY"),("Kawiarnia/Receptury/latte.pdf","2025-05-01","ZOSTAW"),("Receptura cappuccino.pdf","2025-11-10","WLASNY:Kawiarnia")])
p("13_Lena_fotografka","24 l., fotografia ślubna (hobby/zlecenia), iPad",[
 ("Sesja Ania i Marek/DSC_0001.JPG","2025-06-14","ZOSTAW"),("Sesja Ania i Marek/DSC_0002.JPG","2025-06-14","ZOSTAW"),("Sesja Ania i Marek/DSC_0003.JPG","2025-06-14","ZOSTAW"),
 ("Sesja Ania i Marek/DSC_0004.JPG","2025-06-14","ZOSTAW"),("Sesja Ania i Marek/DSC_0005.JPG","2025-06-14","ZOSTAW"),("Sesja Ania i Marek/DSC_0006.JPG","2025-06-14","ZOSTAW"),
 ("DSC_0412.NEF","2025-11-02","FOTO"),("DSC_0412.JPG","2025-11-02","FOTO"),("Presety Lightroom.zip","2025-03-01","TWORCZ|INBOX"),("Umowa fotograf slub Kowalscy.pdf","2025-05-01","DOK"),
 ("Faktura sesja Kowalscy.pdf","2025-07-01","DOK"),("Portfolio slubne 2025.pdf","2025-09-01","PROJ|TWORCZ"),("Cennik 2026.pdf","2025-11-20","PRACA|INBOX"),("Logo Lena Foto.png","2025-02-01","TWORCZ")])
p("14_Igor_liceum_matura","19 l., pierwszy rok po maturze, dużo pobranych rzeczy",[
 ("Pobrane/matura_matematyka_2024_odpowiedzi.pdf","2024-05-10","STUDIA|INBOX"),("Pobrane/Minecraft_mod.zip","2024-07-01","ZABAWY|INBOX"),("Pobrane/Steam_setup.exe","2024-08-01","STARE"),
 ("Pobrane/Wiedźmin - Ostatnie życzenie.epub","2024-09-01","BIBL"),("Pobrane/rekrutacja potwierdzenie.pdf","2025-07-15","DOK"),("Pobrane/IMG_0101.HEIC","2025-08-01","FOTO"),
 ("Plan zajęć 2025.pdf","2025-10-01","STUDIA"),("Informatyka - wstęp W1.pdf","2025-10-02","STUDIA"),("playlista.mp3","2025-01-01","BIBL"),("meme.png","2025-10-10","ZABAWY")])
json.dump(P,open("holdout.json","w"),ensure_ascii=False,indent=1)
