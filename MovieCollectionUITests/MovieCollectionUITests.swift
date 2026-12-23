//
//  MovieCollectionUITests.swift
//  MovieCollectionUITests
//
//  Created by Kylee Brown on 10/6/26.
//
//  Purpose: End-to-end flows through the real app. Each test launches with
//  "-UITesting", which gives the app a fresh in-memory shelf and settings
//  and turns off TMDB, so real saved data is never touched.
//

import XCTest

final class MovieCollectionUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Launches as the sample user with the 30-title sample shelf, skipping onboarding.
    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "brownk1.MovieCollection")
        app.launchArguments = ["-UITesting", "-SampleShelf"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Your shelf"].waitForExistence(timeout: 10), "The shelf should load")
        return app
    }

    // MARK: - Guest, then sign in

    @MainActor
    func testTryWithOwnMoviesThenSignIn() throws {
        let app = XCUIApplication(bundleIdentifier: "brownk1.MovieCollection")
        app.launchArguments = ["-UITesting"]
        app.launch()

        // A first launch opens to an empty shelf: no sample data, no sign-in.
        XCTAssertTrue(app.staticTexts["Your shelf is empty"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["0 titles · 0 not watched yet"].exists)

        // Add their own movie as a guest.
        app.buttons["Add your first movie"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Type it in'")).firstMatch.tap()
        let titleField = app.textFields["addTitle.title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 3))
        titleField.tap()
        titleField.typeText("shrek")
        let suggestion = app.buttons["addTitle.suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 3))
        suggestion.tap()
        app.buttons["Add to shelf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Title: Shrek"].waitForExistence(timeout: 3))

        // Profile needs a profile, so it shows the sign-in page.
        app.buttons["Profile"].tap()
        let continueButton = app.buttons["Continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 3))
        XCTAssertFalse(continueButton.isEnabled, "A name is required")
        let name = app.textFields["signIn.name"]
        name.tap()
        name.typeText("Sam Rivera")
        continueButton.tap()

        // Pick a service, then sign in.
        XCTAssertTrue(app.staticTexts["Your streaming services"].waitForExistence(timeout: 3))
        app.switches["Hulu"].tap()
        app.buttons["Sign in"].tap()

        // Signed in: Profile shows them, and the movie they added is still there.
        XCTAssertTrue(app.staticTexts["Sam Rivera"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Hulu"].exists)
        app.buttons["Shelf"].tap()
        XCTAssertTrue(app.staticTexts["1 title · 1 not watched yet"].waitForExistence(timeout: 3))
    }

    // MARK: - Tabs

    @MainActor
    func testEachTabShowsItsScreen() throws {
        let app = launchApp()
        let screens = [
            ("Tonight", "Tonight"),
            ("Add", "Add films"),
            ("Lists", "Your lists"),
            ("Profile", "Ella Lauren"),
            ("Shelf", "Your shelf"),
        ]
        for (tab, heading) in screens {
            app.buttons[tab].tap()
            XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 3), "\(tab) should show \(heading)")
        }
        XCTAssertTrue(app.staticTexts["30 titles · 19 not watched yet"].exists)
    }

    // MARK: - Add, review, and see it in Profile › Your reviews

    @MainActor
    func testAddMovieReviewItAndSeeItOnReviews() throws {
        let app = launchApp()

        // Add > Type it in
        app.buttons["Add"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Type it in'")).firstMatch.tap()

        // Type part of a title and pick the catalog suggestion.
        let titleField = app.textFields["addTitle.title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 3))
        titleField.tap()
        titleField.typeText("shrek")
        let suggestion = app.buttons["addTitle.suggestion"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 3))
        suggestion.tap()
        XCTAssertEqual(app.textFields["addTitle.title"].value as? String, "Shrek")

        // Save; the new title's detail screen opens.
        app.buttons["Add to shelf"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Title: Shrek"].waitForExistence(timeout: 3))
        // The format shows at the top as a tag.
        XCTAssertTrue(app.descendants(matching: .any)["Format: DVD"].exists)

        // Scroll the people card clear of the tab bar before tapping it.
        app.scrollViews.firstMatch.swipeUp()

        // Check off Watched right on the detail screen, no Edit needed.
        let watched = app.descendants(matching: .any)["detail.watched"]
        XCTAssertTrue(watched.waitForExistence(timeout: 3))
        XCTAssertEqual(watched.value as? String, "No")
        watched.tap()
        // It's saved right away; then a sheet asks when. Pick a year.
        let precision = app.segmentedControls["watchDate.precision"]
        XCTAssertTrue(precision.waitForExistence(timeout: 3))
        precision.buttons["Year"].tap()
        app.buttons["watchDate.save"].tap()
        XCTAssertTrue(precision.waitForNonExistence(timeout: 3))
        XCTAssertEqual(watched.value as? String, "Yes")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log another watch'")).firstMatch.exists)

        // Rate it 4.5 stars inline, next to the check.
        let rating = app.descendants(matching: .any)["detail.rating"]
        XCTAssertTrue(rating.waitForExistence(timeout: 3))
        // The left half of the fifth star picks 4.5.
        rating.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        XCTAssertEqual(rating.value as? String, "4.5 out of 5 stars")

        // Add a written note in the review-only sheet.
        app.buttons["Add a note"].tap()
        XCTAssertTrue(app.navigationBars["Review"].waitForExistence(timeout: 3), "Opens the note sheet, not Edit")
        XCTAssertFalse(app.staticTexts["FORMAT"].exists, "The note sheet doesn't show the movie's details")
        let reviewText = app.descendants(matching: .any)["reviewNote.text"]
        XCTAssertTrue(reviewText.waitForExistence(timeout: 3))
        reviewText.tap()
        reviewText.typeText("Better out than in.")
        app.buttons["Save"].tap()

        // The note now shows on the detail screen.
        XCTAssertTrue(app.buttons["Edit note"].waitForExistence(timeout: 3))

        // It shows in Profile › Your reviews, and the shelf count updated.
        app.buttons["Profile"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your reviews'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Shrek"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Better out than in."].exists)

        app.buttons["Shelf"].tap()
        XCTAssertTrue(app.staticTexts["31 titles · 19 not watched yet"].waitForExistence(timeout: 3))
    }

    // MARK: - Add tab features

    @MainActor
    func testTappingAPosterOpensItsDetails() throws {
        let app = launchApp()
        let poster = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch
        XCTAssertTrue(poster.waitForExistence(timeout: 5))
        poster.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Title: Apollo 13"].waitForExistence(timeout: 3))
        // Genres and runtime moved here from the old card back.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2h 20m'")).firstMatch.exists)
    }

    @MainActor
    func testLoanOutAndMarkReturned() throws {
        let app = launchApp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.tap()

        app.buttons["Loan out"].tap()
        XCTAssertTrue(app.navigationBars["Loan out"].waitForExistence(timeout: 3))
        let borrower = app.textFields["location.loanedTo"]
        XCTAssertTrue(borrower.waitForExistence(timeout: 3))
        borrower.typeText("Sam")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.buttons["Mark returned"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sam'")).firstMatch.exists)
        app.buttons["Mark returned"].tap()
        XCTAssertTrue(app.buttons["Loan out"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testEditOpensFullScreenForm() throws {
        let app = launchApp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Remove from shelf"].exists || app.collectionViews.firstMatch.exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Title: Apollo 13"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testAddToListAndSeeItOnLists() throws {
        let app = launchApp()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.tap()
        app.buttons["Add to list"].tap()
        app.buttons["Want to watch"].tap()

        app.buttons["Lists"].tap()
        let wantToWatch = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Want to watch'")).firstMatch
        XCTAssertTrue(wantToWatch.waitForExistence(timeout: 3))
        XCTAssertTrue(wantToWatch.label.contains("1 movies"))
        wantToWatch.tap()
        XCTAssertTrue(app.staticTexts["Apollo 13 (1995)"].waitForExistence(timeout: 3))

        // Back returns to the Lists tab.
        app.buttons["Back"].tap()
        XCTAssertTrue(wantToWatch.waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Apollo 13 (1995)"].exists)
    }

    @MainActor
    func testBrowseByActorOpensTheirMovie() throws {
        let app = launchApp()
        app.buttons["shelf.browse"].tap()
        XCTAssertTrue(app.navigationBars["Browse"].waitForExistence(timeout: 3))

        app.buttons["Actor"].tap()
        // Actors are A to Z, so scroll down to the T's.
        let hanks = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tom Hanks'")).firstMatch
        for _ in 0..<12 where !hanks.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(hanks.waitForExistence(timeout: 3))
        hanks.tap()

        XCTAssertTrue(app.navigationBars["Tom Hanks"].waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Title: Apollo 13"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testTagScreenAddsTitles() throws {
        let app = launchApp()
        // Make a tag in Profile › Settings › Tags, then open it.
        app.buttons["Profile"].tap()
        app.buttons["Settings"].tap()
        let tagsRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tags'")).firstMatch
        XCTAssertTrue(tagsRow.waitForExistence(timeout: 3))
        tagsRow.tap()
        let newName = app.textFields["tags.newName"]
        XCTAssertTrue(newName.waitForExistence(timeout: 3))
        newName.tap()
        newName.typeText("Space\n")
        let spaceTag = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tag: Space'")).firstMatch
        XCTAssertTrue(spaceTag.waitForExistence(timeout: 3))
        spaceTag.tap()

        app.buttons["tag.pickTitles"].tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Titles tagged'")).firstMatch
            .waitForExistence(timeout: 3))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Apollo 13'")).firstMatch.waitForExistence(timeout: 3))
    }

    @MainActor
    func testImportSampleSpreadsheet() throws {
        let app = launchApp()
        app.buttons["Add"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Import a spreadsheet'")).firstMatch.tap()

        app.buttons["Try the sample spreadsheet"].tap()
        XCTAssertTrue(app.staticTexts["8 TITLES FOUND"].waitForExistence(timeout: 3))
        // Toy Story is already on the shelf, so only 7 are checked.
        app.buttons["Add 7 titles"].tap()
        XCTAssertTrue(app.staticTexts["Added 7 titles"].waitForExistence(timeout: 3))

        app.buttons["See your shelf"].tap()
        // 4 of the 7 have a watched date (Shrek, Spirited Away, Coco, Corner Gas).
        XCTAssertTrue(app.staticTexts["37 titles · 22 not watched yet"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testScanBarcodeAddThenScanNext() throws {
        let app = launchApp()
        app.buttons["Add"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Scan barcodes'")).firstMatch.tap()

        // The sample barcode is The Prestige on Blu-ray; the pop-up shows it.
        app.buttons["Try a sample"].tap()
        let add = app.buttons["scanResult.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["scanResult.title"].label == "The Prestige")
        add.tap()

        // The pop-up closes and the scanner is ready for the next case.
        XCTAssertTrue(app.staticTexts["Added The Prestige"].waitForExistence(timeout: 3))
        XCTAssertFalse(add.exists)

        // Scanning it again says it's already on the shelf.
        app.buttons["Try a sample"].tap()
        let scanNext = app.buttons["scanResult.scanNext"]
        XCTAssertTrue(scanNext.waitForExistence(timeout: 5))
        scanNext.tap()
        XCTAssertFalse(scanNext.waitForExistence(timeout: 1))
    }

    // MARK: - Profile

    @MainActor
    func testEditStreamingServices() throws {
        let app = launchApp()
        app.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["Netflix"].waitForExistence(timeout: 3))

        // Add Hulu and remove Netflix.
        app.buttons["Edit streaming services"].tap()
        let hulu = app.switches["Hulu"]
        XCTAssertTrue(hulu.waitForExistence(timeout: 3))
        hulu.tap()
        app.switches["Netflix"].tap()
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["Hulu"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Netflix"].exists)
        XCTAssertTrue(app.staticTexts["Amazon Prime"].exists)
    }

    // MARK: - Tonight

    @MainActor
    func testTonightPickAndPickAnother() throws {
        let app = launchApp()
        app.buttons["Tonight"].tap()

        app.buttons["Pick one for me"].tap()
        XCTAssertTrue(app.staticTexts["Tonight's pick"].waitForExistence(timeout: 3))

        // This used to crash; it should swap in another pick.
        let pickAnother = app.buttons["Pick another"]
        XCTAssertTrue(pickAnother.waitForExistence(timeout: 3))
        pickAnother.tap()
        XCTAssertTrue(app.staticTexts["Tonight's pick"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.state, .runningForeground)

        // Back goes to Tonight, not to the previous pick.
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Pick one for me"].waitForExistence(timeout: 3))
    }
}
