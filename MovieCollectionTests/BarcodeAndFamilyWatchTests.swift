//
//  BarcodeAndFamilyWatchTests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for barcode scanning (cleaning product names, guessing
//  the disc type, reading UPCitemdb replies, the scan / Add / Cancel flow), and data
//  version 6, where a family member's own watches don't count as the user's.
//

import Foundation
import SwiftData
import Testing

@testable import MovieCollection

@Suite("Barcodes")
@MainActor
struct BarcodeTests {

    @Test("Product names are cleaned to the movie title")
    func cleaning() {
        #expect(BarcodeTitle.clean("Inception (Blu-ray + DVD) [Widescreen]") == "Inception")
        #expect(BarcodeTitle.clean("The Prestige - Blu-ray") == "The Prestige")
        #expect(BarcodeTitle.clean("Toy Story 4K Ultra HD Steelbook") == "Toy Story")
        #expect(BarcodeTitle.clean("Spider-Man: Into the Spider-Verse") == "Spider-Man: Into the Spider-Verse")
    }

    @Test("Only retail barcodes are looked up")
    func retailCodes() {
        #expect(BarcodeTitle.retailCode("883929106991") == "883929106991")
        #expect(BarcodeTitle.retailCode("5051892007889") == "5051892007889")
        #expect(BarcodeTitle.retailCode("12345678") == "12345678")
        #expect(BarcodeTitle.retailCode("12345") == nil)
        #expect(BarcodeTitle.retailCode("https://example.com") == nil)
    }

    @Test("UPCitemdb replies are read for product names")
    func parsing() throws {
        let json = #"{"code":"OK","items":[{"title":"Inception (Blu-ray)"},{"title":" "},{"brand":"x"}]}"#
        #expect(try UPCItemDBClient.parse(Data(json.utf8)) == ["Inception (Blu-ray)"])
        #expect(try UPCItemDBClient.parse(Data(#"{"code":"OK","items":[]}"#.utf8)).isEmpty)
    }

    @Test(
        "The disc type is guessed from the product name",
        arguments: [
            ("Inception (Blu-ray + DVD) [Widescreen]", PhysicalMedia.bluRay),
            ("Dune: Part Two (4K Ultra HD + Blu-ray)", .uhd4K),
            ("Toy Story UHD Steelbook", .uhd4K),
            ("The Lion King [VHS]", .vhs),
            ("Up (Widescreen)", .dvd),
        ])
    func discGuess(productName: String, expected: PhysicalMedia) {
        #expect(BarcodeTitle.physicalMedia(fromProductName: productName) == expected)
    }

    private func scanner(
        products: [String: [String]] = FakeBarcodeLookup.sample.products
    ) async throws -> (BarcodeScanViewModel, AppViewModel) {
        let appModel = AppViewModel(
            store: CollectionStore(container: try CollectionStore.makeContainer(inMemory: true)),
            settings: try TestSupport.freshDefaults(),
            barcodeLookup: FakeBarcodeLookup(products: products)
        )
        appModel.loadsSampleShelfOnStart = false
        await appModel.start()
        return (BarcodeScanViewModel(appModel: appModel), appModel)
    }

    @Test("A scanned barcode finds the movie and pauses the scanner")
    func scanFindsMovie() async throws {
        let (scan, _) = try await scanner()

        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        #expect(scan.match?.selected.title == "The Prestige")
        #expect(scan.physicalMedia == .bluRay)
        #expect(scan.isPaused)

        scan.cancel()
        await scan.lookUp(barcode: "000000000000")
        if case .notFound = scan.state {} else { Issue.record("Unknown barcodes say so") }
    }

    @Test("Add saves the title with the picked disc type, then the scanner resumes")
    func addThenResume() async throws {
        let (scan, appModel) = try await scanner()
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        scan.physicalMedia = .uhd4K

        #expect(await scan.confirmAdd())
        let added = try #require(appModel.titles.first { $0.title == "The Prestige" })
        #expect(added.format == .dvd)
        #expect(added.physicalMedia == .uhd4K)
        #expect(scan.state == .scanning)
        #expect(scan.physicalMedia == .dvd)
        #expect(scan.addedThisSession == 1)
        #expect(scan.lastAdded?.title == "The Prestige")

        // Scanning it again says it's already on the shelf, and Add does nothing.
        scan.clearCooldowns()
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        #expect(scan.selectedIsOnShelf)
        #expect(await scan.confirmAdd() == false)
        #expect(appModel.titles.filter { $0.title == "The Prestige" }.count == 1)
    }

    @Test("Undo takes back the last title added")
    func undo() async throws {
        let (scan, appModel) = try await scanner()
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        await scan.confirmAdd()

        scan.undoLastAdd()
        #expect(!appModel.titles.contains { $0.title == "The Prestige" })
        #expect(scan.addedThisSession == 0)
        #expect(scan.lastAdded == nil)
    }

    @Test("Cancel resumes without adding, and the same barcode waits out the cool-down")
    func cancelAndCooldown() async throws {
        let other = "5051892007889"
        let (scan, appModel) = try await scanner(
            products: FakeBarcodeLookup.sample.products.merging([other: ["Inception (DVD)"]]) { $1 })
        let before = appModel.titles.count
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        scan.cancel()
        #expect(scan.state == .scanning)
        #expect(appModel.titles.count == before)

        // The case still in front of the camera is ignored for a moment…
        scan.barcodeSeen(FakeBarcodeLookup.sampleBarcode)
        #expect(scan.state == .scanning)

        // …but a different case is read straight away.
        scan.barcodeSeen(other)
        #expect(scan.isPaused)
    }

    @Test("Barcodes are ignored while a result is showing")
    func ignoredWhilePaused() async throws {
        let (scan, _) = try await scanner()
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        let showing = scan.state
        scan.barcodeSeen("5051892007889")
        #expect(scan.state == showing)
    }

    @Test("Choosing another match replaces the pick")
    func pickAnother() async throws {
        let (scan, appModel) = try await scanner()
        await scan.lookUp(barcode: FakeBarcodeLookup.sampleBarcode)
        let other = try #require(appModel.catalog.first { $0.title == "Inception" })
        scan.select(other)
        #expect(scan.match?.selected.title == "Inception")
    }
}

@Suite("Family members' own watches")
@MainActor
struct FamilyWatchTests {

    @Test("A family member's own watch doesn't count as yours")
    func memberWatchIsTheirs() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let title = try #require(appModel.titles.first { $0.watchCount == 0 })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 9, colorIndex: 0))

        appModel.logWatch(of: title, viewers: [sam], includesYou: false)
        #expect(title.watches.count == 1)
        #expect(title.watchCount == 0)
        #expect(title.lastWatched == nil)

        appModel.logWatch(of: title)
        #expect(title.watchCount == 1)

        // Clearing your history keeps Sam's watch.
        appModel.clearWatches(of: title)
        #expect(title.watchCount == 0)
        #expect(title.watches.count == 1)

        // Unchecking Sam removes the watch that was only theirs.
        appModel.setSeen(false, by: sam, title: title)
        #expect(title.watches.isEmpty)
    }

    @Test("Log another watch for a family member from the detail screen")
    func detailLogsForMember() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let title = try #require(appModel.titles.first { $0.watchCount == 0 })
        let sam = try #require(appModel.addFamilyMember(named: "Sam", age: 9, colorIndex: 0))
        let detail = TitleDetailViewModel(titleID: title.persistentModelID, fromTonight: false, appModel: appModel)

        detail.startLoggingWatch(for: sam)
        #expect(detail.loggingFor?.id == sam.id)
        detail.saveWatch(date: .now, note: "", viewers: [])
        #expect(title.watches.count == 1)
        #expect(title.watches.first?.includesYou == false)
        #expect(title.watches.first?.viewers.map(\.id) == [sam.id])
        #expect(title.watchCount == 0)
    }

    @Test("Rating a movie with no review starts one")
    func ratingStartsReview() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let title = try #require(appModel.titles.first { $0.review == nil })
        let detail = TitleDetailViewModel(titleID: title.persistentModelID, fromTonight: false, appModel: appModel)

        detail.setRating(4.5)
        #expect(title.review?.rating == 4.5)
        #expect(title.review?.text == "")
    }
}
