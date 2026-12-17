import XCTest

/// Przeklikanie całej aplikacji na piaskownicy. Uruchamiane etapami (CI między etapami zapisuje drzewo plików).
final class UITests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false; app.launch() }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func reach(_ e: XCUIElement, _ what: String, timeout: Double = 20) {
        // Listy ładują wiersze leniwie: przewijamy, aż element się pojawi i będzie ponad pływającym paskiem zakładek.
        _ = e.waitForExistence(timeout: min(timeout, 6))
        let h = app.windows.firstMatch.frame.height
        var n = 0
        while !(e.exists && e.isHittable && e.frame.maxY <= h * 0.72) && n < 12 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)))
            usleep(500_000); n += 1
            if !e.exists { _ = e.waitForExistence(timeout: 2) }
        }
        XCTAssertTrue(e.exists, "nie znaleziono: \(what)")
        XCTAssertTrue(e.isHittable, "niedostępne: \(what)")
    }

    func tap(_ e: XCUIElement, _ what: String) { reach(e, what); e.tap() }

    func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    func waitIdle() {
        let busy = app.activityIndicators.firstMatch
        let end = Date().addingTimeInterval(60)
        while busy.exists && Date() < end { usleep(300_000) }
    }

    func test1_Start() {
        // Kreator przy pierwszym uruchomieniu.
        XCTAssertTrue(app.navigationBars["Witaj w Porządku"].waitForExistence(timeout: 20), "brak kreatora")
        shot("0-kreator")
        // Arkusz kreatora przewijamy zwykłym gestem (opcje stylu są na dole).
        let styl = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Jak na komputerze'")).firstMatch
        var n = 0
        while !(styl.exists && styl.isHittable) && n < 6 { app.swipeUp(); usleep(600_000); n += 1 }
        XCTAssertTrue(styl.exists, "nie znaleziono: styl „Jak na komputerze”")
        shot("0-kreator-styl")
        styl.tap()
        app.navigationBars.buttons["Dalej"].tap()
        XCTAssertTrue(app.navigationBars["Twoje foldery"].waitForExistence(timeout: 10))
        shot("0-kreator-foldery")
        app.navigationBars.buttons["Gotowe"].tap()
        XCTAssertTrue(app.staticTexts["Piaskownica (próbna)"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Szybki porządek"].exists)
        shot("1-start")
    }

    func test2_Porzadkuj() {
        tap(app.buttons["Skanuj folder"], "Skanuj folder")
        waitIdle()
        XCTAssertTrue(app.staticTexts["plików"].waitForExistence(timeout: 30), "brak podsumowania skanu")
        shot("2-skan")
        tap(app.buttons["Plan automatyczny"], "Plan automatyczny")
        waitIdle()
        let run = button("Wykonaj (")
        reach(run, "Wykonaj")
        XCTAssertTrue(run.isEnabled, "przycisk Wykonaj nieaktywny")
        shot("3-plan")
        tap(app.staticTexts["Podgląd zmian"], "Podgląd zmian")
        XCTAssertTrue(app.navigationBars["Podgląd"].waitForExistence(timeout: 10))
        shot("4-podglad")
        // Zmiana nazwy pliku w podglądzie: „faktura_2024_03.pdf” → „Faktura marzec 2024.pdf”.
        tap(app.staticTexts["faktura_2024_03.pdf"], "wiersz faktury")
        let pole = app.textFields["Nazwa"]
        XCTAssertTrue(pole.waitForExistence(timeout: 10), "brak pola nazwy")
        pole.tap()
        if let v = pole.value as? String, !v.isEmpty {
            pole.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: v.count + 2))
        }
        pole.typeText("Faktura marzec 2024")
        shot("4a-zmiana-nazwy")
        app.buttons["Zmień nazwę"].tap()
        waitIdle()
        XCTAssertTrue(app.staticTexts["nowa nazwa: „Faktura marzec 2024.pdf”"].waitForExistence(timeout: 20), "podgląd nie pokazuje nowej nazwy")
        shot("4b-podglad-nowa-nazwa")
        app.swipeUp(); shot("5-podglad-dalej")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(button("Wykonaj ("), "Wykonaj")
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Przenieś ' AND label ENDSWITH 'elementów'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "brak potwierdzenia")
        shot("6-potwierdzenie")
        confirm.tap()
        waitIdle()
        XCTAssertTrue(app.staticTexts["Przeniesiono"].waitForExistence(timeout: 60), "brak wyniku operacji")
        XCTAssertFalse(app.alerts.firstMatch.exists, "pojawił się komunikat błędu: \(app.alerts.firstMatch.label)")
        shot("7-wynik")
    }

    func test3_Cofnij() {
        tap(app.tabBars.buttons["Historia"], "zakładka Historia")
        tap(app.staticTexts["Piaskownica (próbna)"].firstMatch, "wpis historii")
        shot("8-operacja")
        tap(app.buttons["Cofnij tę operację"], "Cofnij tę operację")
        let c = app.buttons["Cofnij"]
        XCTAssertTrue(c.waitForExistence(timeout: 10)); c.tap()
        waitIdle()
        let alert = app.alerts["Przywrócono"]
        XCTAssertTrue(alert.waitForExistence(timeout: 60), "brak potwierdzenia cofnięcia")
        shot("9-cofnieto")
        alert.buttons["OK"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["cofnięta"].waitForExistence(timeout: 10), "historia nie oznacza cofnięcia")
        shot("10-historia")
    }
}
