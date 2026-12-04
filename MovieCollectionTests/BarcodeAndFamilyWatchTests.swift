//
//  BarcodeAndFamilyWatchTests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for the pre-TestFlight round: barcode scanning (cleaning
//  product names, reading UPCitemdb replies, matching the catalog), and data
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

    @Test("A scanned barcode finds the movie in the catalog")
    func scanFindsMovie() async throws {
        let appModel = AppViewModel(
            store: CollectionStore(container: try CollectionStore.makeContainer(inMemory: true)),
            settings: try TestSupport.freshDefaults(),
            barcodeLookup: FakeBarcodeLookup(products: ["883929106991": ["The Prestige (Blu-ray) [Widescreen]"]])
        )
        appModel.loadsSampleShelfOnStart = false
        await appModel.start()
        let scan = CoverScanViewModel(appModel: appModel)

        await scan.lookUp(barcode: "883929106991")
        #expect(scan.matches.first?.title == "The Prestige")

        await scan.lookUp(barcode: "000000000000")
        if case .notFound = scan.barcodeStatus {} else { Issue.record("Unknown barcodes say so") }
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
