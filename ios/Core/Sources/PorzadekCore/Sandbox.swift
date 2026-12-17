import Foundation

/// Piaskownica: przykładowe (puste) pliki do bezpiecznego wypróbowania całej pętli.
public enum Sandbox {
    public static func create(at root: URL) throws {
        let fm = FileManager.default
        func touch(_ rel: String, _ date: String, bytes: Int = 16) throws {
            let u = root.appendingPathComponent(rel)
            try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: u.path) {
                try Data(repeating: 0x20, count: bytes).write(to: u)
            }
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
            if let d = f.date(from: date) { try fm.setAttributes([.modificationDate: d], ofItemAtPath: u.path) }
        }
        try touch("faktura_2024_03.pdf", "2024-03-12 10:00")
        try touch("Wykład 3 - statystyka.pdf", "2025-03-20 09:00")
        try touch("scenariusz_warsztatu_asertywnosc.docx", "2025-05-02 18:00")
        try touch("IMG_1234.HEIC", "2025-07-14 12:00")
        try touch("IMG_1234.MOV", "2025-07-14 12:00")
        try touch("IMG_1234.AAE", "2025-07-14 12:05")
        try touch("Zrzut ekranu 2025-01-10.png", "2025-01-10 21:00")
        try touch("uchwyt_na_sluchawki.stl", "2025-01-20 20:00")
        try touch("proba_wokalu.wav", "2024-03-01 18:00")
        try touch("proba_wokalu.wav.asd", "2024-03-01 18:01")
        try touch("HASLA-KLUCZA.txt", "2026-01-05 12:00")
        try touch("stary_instalator.exe", "2022-09-01 12:00")
        try touch("Bracia_Karamazow.epub", "2023-02-02 12:00")
        try touch("notatka bez kategorii.txt", "2025-06-06 12:00")
        try touch("Pobrane/paczka_scen_dialogowych.zip", "2025-04-04 12:00")
        try touch("Pobrane/umowa_najmu.pdf", "2025-04-01 12:00")
        try touch("Pobrane/Wakacje_Chorwacja/IMG_2001.HEIC", "2024-08-10 10:00")
        for i in 2...12 { try touch(String(format: "Pobrane/Wakacje_Chorwacja/IMG_20%02d.HEIC", i), "2024-08-10 1\(i % 10):00") }
        try touch("projekt-main/README.md", "2025-02-01 12:00")
        try touch("projekt-main/LICENSE", "2025-02-01 12:00")
        try touch("projekt-main/src/app.py", "2025-02-01 12:00")
        try touch("GarageBand/Moja piosenka.band/projectData", "2025-03-03 12:00")
        try touch("Nie ruszać/_NIE_RUSZAJ.txt", "2025-01-01 12:00")
        try touch("Nie ruszać/ważne.pdf", "2025-01-01 12:00")
    }
}
