import XCTest

final class LoginFlowUITests: XCTestCase {
    private func launchAndSignIn() throws -> XCUIApplication {
        let environment = ProcessInfo.processInfo.environment
        func value(_ key: String) -> String? {
            for name in [key, "TEST_RUNNER_" + key] {
                if let raw = environment[name], !raw.isEmpty, !raw.contains("${") {
                    return raw
                }
            }
            return nil
        }
        guard let user = value("LADEPILOT_TEST_USER"),
              let password = value("LADEPILOT_TEST_PASS") else {
            throw XCTSkip("LADEPILOT_TEST_USER/LADEPILOT_TEST_PASS not set")
        }

        let app = XCUIApplication()
        app.launchArguments.append("-uiTestDisableLocation")
        app.launch()

        if !app.tabBars.buttons["Karte"].waitForExistence(timeout: 5) {
            let email = app.textFields["login.email"]
            XCTAssertTrue(email.waitForExistence(timeout: 10))
            email.tap()
            email.typeText(user)

            let passwordField = app.secureTextFields["login.password"]
            passwordField.tap()
            passwordField.typeText(password)

            app.buttons["login.submit"].tap()
        }

        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 3) {
            notNow.tap()
        }

        XCTAssertTrue(app.tabBars.buttons["Karte"].waitForExistence(timeout: 20))
        return app
    }

    func testLoginShowsMapAndSessions() throws {
        let app = try launchAndSignIn()

        app.tabBars.buttons["Karte"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "map.marker").firstMatch.waitForExistence(timeout: 25))

        app.tabBars.buttons["Ladevorgänge"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Ladevorgänge"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 20))
    }

    func testPaymentsListShowsPayments() throws {
        let app = try launchAndSignIn()

        app.tabBars.buttons["Rechnungen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Rechnungen"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 20))
    }

    func testPaymentsSelectionShowsShareAction() throws {
        let app = try launchAndSignIn()

        app.tabBars.buttons["Rechnungen"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Rechnungen"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 20))

        let select = app.buttons["payments.select"]
        XCTAssertTrue(select.waitForExistence(timeout: 10))
        select.tap()

        app.cells.element(boundBy: 0).tap()
        app.cells.element(boundBy: 1).tap()

        let share = app.buttons["payments.share"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        XCTAssertTrue(share.isEnabled)
        XCTAssertTrue(share.label.contains("2"))

        app.buttons["Abbrechen"].firstMatch.tap()
    }

    func testAccountInformationShowsProfileAndCards() throws {
        let app = try launchAndSignIn()

        let menu = app.buttons["account.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()

        let info = app.buttons["Kontoinformationen"]
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        info.tap()

        XCTAssertTrue(app.navigationBars["Kontoinformationen"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] 'konto'")
        ).firstMatch.waitForExistence(timeout: 10))

        app.swipeUp()
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] 'zahlungsmittel'")
        ).firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS '••••'")
        ).firstMatch.waitForExistence(timeout: 10))

        app.swipeUp()
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS[c] 'aktivität'")
        ).firstMatch.waitForExistence(timeout: 10))

        app.buttons["Fertig"].firstMatch.tap()
    }


    func testSettingsShowsDefaultZoom() throws {
        let app = try launchAndSignIn()

        let menu = app.buttons["account.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()

        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()

        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Standard-Zoom"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS 'Umkreis um den aktuellen Standort'")
        ).firstMatch.exists)

        app.swipeUp()
        XCTAssertTrue(app.buttons["settings.shareLog"].waitForExistence(timeout: 5))

        app.buttons["Fertig"].firstMatch.tap()
    }

    func testDeviceSheetShowsChargingPointName() throws {
        let app = try launchAndSignIn()

        app.tabBars.buttons["Karte"].firstMatch.tap()
        let markers = app.buttons.matching(identifier: "map.marker")
        XCTAssertTrue(markers.firstMatch.waitForExistence(timeout: 25))

        var opened = false
        let count = min(markers.count, 25)
        for index in 0..<count {
            let marker = markers.element(boundBy: index)
            guard marker.isHittable else { continue }
            marker.tap()
            opened = true
            break
        }
        XCTAssertTrue(opened)

        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH 'Ladepunkt-ID'")
        ).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.containing(
            NSPredicate(format: "label BEGINSWITH 'Stecker'")
        ).firstMatch.waitForExistence(timeout: 10))

        app.buttons["Schließen"].firstMatch.tap()
    }

    func testChargeScreenOpensForScannedDeviceWithoutPaying() throws {
        let app = try launchAndSignIn()

        app.tabBars.buttons["Karte"].firstMatch.tap()
        let scan = app.buttons["map.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 10))
        scan.tap()

        let field = app.textFields["scanner.manualID"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("ATGU11-2")
        app.buttons["scanner.submit"].tap()

        let start = app.buttons["charge.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 25))
        XCTAssertFalse(start.isEnabled)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'ATGU11-2'")).firstMatch.exists)

        app.buttons["Schließen"].firstMatch.tap()
    }
}
