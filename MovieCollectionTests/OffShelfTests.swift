//
//  OffShelfTests.swift
//  MovieCollectionTests
//
//  Round 4, R3: watching and reviewing titles that aren't on the shelf, the
//  automatic Watched and Reviewed lists, and watch dates that are unknown,
//  a year, a month, or a day.
//

import Foundation
import SwiftData
import Testing
@testable import MovieCollection

@Suite("Titles off the shelf")
@MainActor
struct OffShelfTests {

    /// A bundled movie that isn't on the sample shelf.
    private func unownedMovie(in appModel: AppViewModel) throws -> Movie {
        try #require(appModel.catalog.first { !appModel.isOnShelf(catalogID: $0.id) && appModel.existingTitle(for: $0) == nil })
    }

    @Test("Marking an unowned movie watched makes one title in Watched, not on the Shelf or in Tonight")
    func markWatched() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let shelfCount = appModel.titles.count
        let movie = try unownedMovie(in: appModel)

        let watch = try #require(appModel.markWatched(movie))
        #expect(watch.datePrecision == .unknown)
        let title = try #require(appModel.existingTitle(for: movie))
        #expect(!title.isOnShelf)
        #expect(appModel.titles.count == shelfCount, "Not on the Shelf")
        #expect(appModel.everyTitle.contains { $0 === title })
        #expect(appModel.watchedTitles.contains { $0 === title })
        #expect(!TonightViewModel(appModel: appModel).matches.contains { $0 === title }, "Not in Tonight")

        // Marking it again finds the same title.
        appModel.markWatched(movie)
        #expect(appModel.everyTitle.filter { $0.catalogID == movie.id }.count == 1)
        #expect(title.watchCount == 2)
    }

    @Test("Reviewing an unowned movie puts it in Reviewed")
    func reviewOffShelf() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let movie = try unownedMovie(in: appModel)
        let title = try #require(appModel.review(movie, rating: 4))
        #expect(!title.isOnShelf)
        #expect(appModel.reviewedTitles.first === title)
    }

    @Test("Adding a watched movie to the shelf keeps one title with its watches and review")
    func addingAbsorbsHistory() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let movie = try unownedMovie(in: appModel)
        appModel.markWatched(movie)
        appModel.review(movie, rating: 4.5, text: "Loved it")

        // Added the usual way (the add form, scanner, or import).
        let owned = OwnedTitle(movie: movie, format: .dvd)
        #expect(appModel.add(owned))
        let matching = appModel.everyTitle.filter { $0.catalogID == movie.id }
        #expect(matching.count == 1, "No duplicate record")
        #expect(matching.first === owned && owned.isOnShelf)
        #expect(owned.watchCount == 1)
        #expect(owned.review?.text == "Loved it")
        #expect(appModel.titles.contains { $0 === owned })
    }

    @Test("Add to shelf from the detail screen keeps the history")
    func addToShelf() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let movie = try unownedMovie(in: appModel)
        appModel.markWatched(movie)
        let title = try #require(appModel.existingTitle(for: movie))

        let detail = TitleDetailViewModel(titleID: title.persistentModelID, fromTonight: false, appModel: appModel)
        #expect(!detail.isOnShelf)
        detail.addToShelf(as: .streaming)
        #expect(title.isOnShelf && title.format == .streaming)
        #expect(title.watchCount == 1)
        #expect(appModel.titles.contains { $0 === title })
    }

    @Test("Removing a reviewed title can keep it in history, or delete it")
    func removeKeepingHistory() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.saveReview(for: apollo, rating: 5, text: "")
        appModel.logWatch(of: apollo, precision: .unknown)
        #expect(appModel.hasHistory(apollo))

        let edit = EditTitleViewModel(title: apollo, appModel: appModel)
        #expect(edit.hasHistory)
        #expect(edit.removeFromShelf(keepingHistory: true))
        #expect(!apollo.isOnShelf)
        #expect(!appModel.titles.contains { $0 === apollo })
        #expect(appModel.reviewedTitles.contains { $0 === apollo }, "Still in Reviewed")
        #expect(appModel.watchedTitles.contains { $0 === apollo }, "Still in Watched")
        #expect(apollo.storageLocation == nil && apollo.extraCopies.isEmpty)

        // From history, delete removes it for good.
        let again = EditTitleViewModel(title: apollo, appModel: appModel)
        #expect(!again.isOnShelf)
        #expect(again.removeFromShelf())
        #expect(!appModel.everyTitle.contains { $0.title == "Apollo 13" })
    }

    @Test("The old Watched list becomes watches with unknown dates, once")
    func movesOldWatchedList() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let up = try #require(appModel.titles.first { $0.title == "Up" && !$0.isWatched })
        let movie = try unownedMovie(in: appModel)
        let old = try #require(appModel.addList(named: "Watched", emoji: nil, colorIndex: 0))
        appModel.add(up, to: old)
        appModel.add(movie, to: old)

        var moved = 0
        appModel.perform("move") { moved = try appModel.store.moveWatchedListToWatches() }
        #expect(moved == 2)
        #expect(!appModel.lists.contains { $0.name == "Watched" }, "The stored list is gone")
        #expect(up.isWatched && up.sortedWatches.first?.datePrecision == .unknown)
        let offShelf = try #require(appModel.existingTitle(for: movie))
        #expect(!offShelf.isOnShelf && offShelf.isWatched)

        // A second device doing the same doesn't add more watches.
        let second = try #require(appModel.addList(named: "Watched", emoji: nil, colorIndex: 0))
        appModel.add(up, to: second)
        appModel.perform("move again") { moved = try appModel.store.moveWatchedListToWatches() }
        #expect(moved == 0)
        #expect(up.watchCount == 1)
    }
}

@Suite("Watch dates")
@MainActor
struct WatchDateTests {

    @Test(
        "Each precision shows the way it was entered",
        arguments: [
            (WatchDatePrecision.unknown, "Date unknown"),
            (.year, "2019"),
            (.month, "Mar 2019"),
            (.day, "Mar 4, 2019"),
        ])
    func text(precision: WatchDatePrecision, expected: String) {
        let date = precision.normalized(Calendar.current.date(from: DateComponents(year: 2019, month: 3, day: 4, hour: 20))!)
        #expect(precision.text(for: date) == expected)
    }

    @Test("A year or month is saved as its first day")
    func normalized() {
        let calendar = Calendar.current
        let date = calendar.date(from: DateComponents(year: 2019, month: 3, day: 4, hour: 20))!
        #expect(WatchDatePrecision.year.normalized(date) == calendar.date(from: DateComponents(year: 2019, month: 1, day: 1)))
        #expect(WatchDatePrecision.month.normalized(date) == calendar.date(from: DateComponents(year: 2019, month: 3, day: 1)))
        #expect(WatchDatePrecision.unknown.normalized(date) == date)
    }

    @Test("Unknown dates sort last and don't count as last watched")
    func ordering() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.logWatch(of: apollo, precision: .unknown)
        #expect(apollo.isWatched && apollo.lastWatched == nil)
        appModel.logWatch(of: apollo, on: .calendarDate(2018, 6, 1), precision: .year)
        #expect(apollo.sortedWatches.map(\.datePrecision) == [.year, .unknown])
        #expect(apollo.lastWatched == Calendar.current.date(from: DateComponents(year: 2018, month: 1, day: 1)))
        #expect(TitleDetailViewModel.watchedLabel(for: apollo) == "Last watched 2018 · 2 times")
    }

    @Test("The Last watched sort puts never-watched first and unknown dates last")
    func shelfSort() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let never = OwnedTitle(title: "Never", format: .dvd)
        let dated = OwnedTitle(title: "Dated", format: .dvd)
        let unknown = OwnedTitle(title: "Unknown", format: .dvd)
        for title in [never, dated, unknown] { appModel.add(title) }
        appModel.logWatch(of: dated, on: .calendarDate(2020, 1, 1))
        appModel.logWatch(of: unknown, precision: .unknown)
        let sorted = ShelfViewModel.sorted(appModel.titles, by: .lastWatched).map(\.title)
        #expect(sorted == ["Never", "Dated", "Unknown"])
    }

    @Test("The export writes partial dates, and the import reads them back")
    func spreadsheetRoundTrip() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let year = OwnedTitle(title: "Year Film", format: .dvd)
        let month = OwnedTitle(title: "Month Film", format: .dvd)
        let unknown = OwnedTitle(title: "Unknown Film", format: .dvd)
        for title in [year, month, unknown] { appModel.add(title) }
        appModel.logWatch(of: year, on: .calendarDate(2019, 6, 1), precision: .year)
        appModel.logWatch(of: month, on: .calendarDate(2019, 3, 14), precision: .month)
        appModel.logWatch(of: unknown, precision: .unknown)

        let csv = CollectionExporter.csv(for: appModel.titles)
        #expect(csv.contains("Year Film,,Movie,DVD,,Shelf,,2019,1,"))
        #expect(csv.contains("Month Film,,Movie,DVD,,Shelf,,2019-03,1,"))
        #expect(csv.contains("Unknown Film,,Movie,DVD,,Shelf,,yes,1,"))

        let fresh = try await TestSupport.makeAppModel(seeded: false)
        let importer = SpreadsheetImportViewModel(appModel: fresh)
        importer.load(csv: csv)
        importer.importSelected()
        func precision(_ name: String) -> WatchDatePrecision? {
            fresh.titles.first { $0.title == name }?.sortedWatches.first?.datePrecision
        }
        #expect(precision("Year Film") == .year)
        #expect(precision("Month Film") == .month)
        #expect(precision("Unknown Film") == .unknown)
        #expect(fresh.titles.first { $0.title == "Month Film" }?.lastDatedWatch?.dateText == "Mar 2019")
    }

    @Test("Version 8 watches stay full dates")
    func oldWatchesAreDays() {
        let watch = WatchEvent(date: .now)
        #expect(watch.datePrecision == .day)
    }
}
