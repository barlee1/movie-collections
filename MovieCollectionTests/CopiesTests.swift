//
//  CopiesTests.swift
//  MovieCollectionTests
//
//  Round 4, R3.5: more than one copy of a title (a DVD and its digital copy),
//  and catching duplicates before a second record is made.
//

import Foundation
import SwiftData
import Testing
@testable import MovieCollection

@Suite("Copies and duplicates")
@MainActor
struct CopiesTests {

    private func apollo(in appModel: AppViewModel) throws -> OwnedTitle {
        try #require(appModel.titles.first { $0.title == "Apollo 13" })
    }

    @Test("Duplicates are found by TMDB title, or by name for hand-typed titles")
    func finder() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let movie = Movie(
            id: 1399, imdbID: nil, title: "Same Number", genres: [], overview: "", year: 2001, runtime: nil,
            director: "", cast: [], filmRating: nil)
        var show = movie
        show.kind = .tvShow
        appModel.add(OwnedTitle(movie: movie, format: .dvd))
        appModel.add(OwnedTitle(title: "Home Movies", year: 1999, format: .dvd))

        #expect(appModel.duplicate(of: movie)?.certainty == .sameCatalogTitle)
        #expect(appModel.duplicate(of: show) == nil, "A show with the same number isn't the movie")
        let named = try #require(appModel.duplicate(key: nil, title: "home movies", year: 1999, kind: .movie))
        #expect(named.certainty == .sameName)
        #expect(DuplicateFinder.heading(for: named) == "Looks like you already have Home Movies")
        #expect(appModel.duplicate(key: nil, title: "Home Movies", year: 2005, kind: .movie) == nil, "Different year")
    }

    @Test("Another copy stays one title, with a combined label")
    func addCopy() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try apollo(in: appModel)
        let count = appModel.titles.count
        apollo.format = .dvd
        apollo.physicalMedia = .dvd

        let copy = try #require(appModel.addCopy(CopyDraft(format: .digital, service: .appleTV), to: apollo))
        #expect(appModel.titles.count == count)
        #expect(apollo.copyCount == 2)
        #expect(apollo.copySummary == "DVD + Digital")
        #expect(copy.storageLocation == nil, "Digital copies have no place")

        appModel.addCopy(CopyDraft(format: .dvd, edition: "Anniversary"), to: apollo)
        #expect(apollo.copySummary == "2 × DVD + Digital")
        #expect(apollo.extraCopies.last?.storageLocation?.role == .shelf, "A new disc goes on the Shelf")

        appModel.addCopy(CopyDraft(format: .dvd, physicalMedia: .uhd4K), to: apollo)
        #expect(apollo.bestCopy.physicalMedia == .uhd4K)
        #expect(apollo.copySummary.hasPrefix("4K"))
    }

    @Test("Filters match when any copy matches")
    func anyCopyFilters() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try apollo(in: appModel)
        apollo.format = .dvd
        appModel.addCopy(CopyDraft(format: .digital, service: .appleTV), to: apollo)

        let shelf = ShelfViewModel(appModel: appModel)
        shelf.filters.formats = [.digital]
        #expect(shelf.visibleTitles.contains { $0 === apollo })
        shelf.filters.formats = [.dvd]
        #expect(shelf.visibleTitles.contains { $0 === apollo })

        let tonight = TonightViewModel(appModel: appModel)
        tonight.format = .digital
        #expect(tonight.matches.contains { $0 === apollo } || apollo.isWatched)
    }

    @Test("Loaning one copy leaves the other on the shelf, with its own reminder")
    func loanOneCopy() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try apollo(in: appModel)
        apollo.format = .dvd
        let shelf = try #require(appModel.location(.shelf))
        appModel.move(apollo, to: shelf)
        let second = try #require(appModel.addCopy(CopyDraft(format: .dvd, physicalMedia: .bluRay), to: apollo))
        let loaned = try #require(appModel.location(.loanedOut))
        let due = Calendar.current.date(byAdding: .day, value: 7, to: .now)
        #expect(appModel.move(second, to: loaned, loanedTo: "Sam", dueBack: due))

        #expect(second.isLoanedOut && !apollo.isLoanedOut)
        #expect(apollo.hasLoanedCopy)
        #expect(appModel.loanedOutTitles.contains { $0 === apollo })
        let reminders = LoanReminder.reminders(for: appModel.titles)
        #expect(reminders.contains { $0.title == "Ask Sam for Apollo 13 (Blu-ray) back" })

        #expect(appModel.markReturned(second))
        #expect(second.storageLocation?.role == .shelf)
        #expect(loaned.discCount == 0)
    }

    @Test("Removing the first copy moves another into its place; the last one asks")
    func removeCopies() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try apollo(in: appModel)
        apollo.format = .dvd
        apollo.physicalMedia = .dvd
        appModel.addCopy(CopyDraft(format: .digital, service: .appleTV), to: apollo)
        appModel.addCopy(CopyDraft(format: .dvd, physicalMedia: .bluRay, edition: "Criterion"), to: apollo)

        // The first copy (DVD) goes; the best extra (Blu-ray) takes its place.
        #expect(appModel.deleteCopy(apollo, of: apollo))
        #expect(apollo.physicalMedia == .bluRay && apollo.edition == "Criterion")
        #expect(apollo.copySummary == "Blu-ray + Digital")

        let detail = TitleDetailViewModel(titleID: apollo.persistentModelID, fromTonight: false, appModel: appModel)
        let digital = try #require(apollo.extraCopies.first)
        detail.removeCopy(digital)
        #expect(apollo.copyCount == 1)

        // The last copy asks, then can keep the title in history.
        appModel.logWatch(of: apollo, precision: .unknown)
        detail.removeCopy(apollo)
        #expect(detail.isConfirmingLastCopyRemoval)
        detail.removeLastCopy(keepingHistory: true)
        #expect(!apollo.isOnShelf && apollo.isWatched)
    }

    @Test("The add form offers another copy instead of a second title")
    func addFormCopy() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let count = appModel.titles.count
        let form = AddTitleViewModel(appModel: appModel)
        form.title = "megamind"
        form.pick(try #require(form.suggestions.first { $0.title == "Megamind" }))
        let match = try #require(form.existingMatch)
        form.format = .digital
        form.service = .appleTV
        let id = try #require(form.addAsCopy(to: match.title))
        #expect(id == match.title.persistentModelID)
        #expect(appModel.titles.count == count)
        #expect(match.title.hasCopy(in: .digital))
    }

    @Test("Import: a different format becomes a copy, the same format is skipped, two rows make two copies")
    func importCopies() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let existing = OwnedTitle(title: "Home Movies", year: 1999, format: .dvd)
        appModel.add(existing)
        let csv = """
            Title,Year,Format,Service,Edition
            Home Movies,1999,DVD,,
            Home Movies,1999,Digital,Apple TV,
            New Film,2020,DVD,,
            New Film,2020,Blu-ray,,Steelbook
            """
        let importer = SpreadsheetImportViewModel(appModel: appModel)
        importer.load(csv: csv)
        let sameRow = try #require(importer.rows.first { $0.title == "Home Movies" && $0.format == .dvd })
        let digitalRow = try #require(importer.rows.first { $0.title == "Home Movies" && $0.format == .digital })
        #expect(!importer.selectedIDs.contains(sameRow.id), "Same format: skipped")
        #expect(importer.selectedIDs.contains(digitalRow.id), "Different format: another copy")
        #expect(importer.shelfNote(for: digitalRow)?.contains("adds another copy") == true)

        importer.importSelected()
        #expect(appModel.titles.filter { $0.title == "Home Movies" }.count == 1)
        #expect(existing.copySummary == "DVD + Digital")
        let newFilm = try #require(appModel.titles.first { $0.title == "New Film" })
        #expect(appModel.titles.filter { $0.title == "New Film" }.count == 1)
        #expect(newFilm.copySummary == "Blu-ray + DVD")
        #expect(newFilm.extraCopies.first?.edition == "Steelbook")
    }

    @Test("Export writes one row per copy, and importing it gives the same copies")
    func exportRoundTrip() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let title = OwnedTitle(title: "Round Trip", year: 2010, format: .dvd)
        appModel.add(title)
        appModel.addCopy(CopyDraft(format: .digital, service: .appleTV), to: title)
        appModel.addCopy(CopyDraft(format: .dvd, physicalMedia: .bluRay, edition: "Steelbook"), to: title)

        let csv = CollectionExporter.csv(for: appModel.titles)
        #expect(csv.split(separator: "\n").filter { $0.hasPrefix("Round Trip,") }.count == 3)

        let fresh = try await TestSupport.makeAppModel(seeded: false)
        let importer = SpreadsheetImportViewModel(appModel: fresh)
        importer.load(csv: csv)
        importer.importSelected()
        let imported = try #require(fresh.titles.first { $0.title == "Round Trip" })
        #expect(fresh.titles.filter { $0.title == "Round Trip" }.count == 1)
        #expect(imported.copySummary == title.copySummary)
        #expect(imported.allCopies.contains { $0.edition == "Steelbook" })
    }

    @Test("A show's seasons can be split across copies")
    func seasonsPerCopy() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let show = OwnedTitle(title: "Split Show", kind: .tvShow, year: 2015, format: .dvd)
        show.seasonCount = 5
        show.ownedSeasons = [1, 2, 3]
        appModel.add(show)
        appModel.addCopy(CopyDraft(format: .digital, service: .appleTV, ownedSeasons: [4, 5]), to: show)
        #expect(show.ownedSeasonsLabel == "Complete series")
        #expect(show.ownedSeasonsSummary == "Complete series (1–3 DVD, 4–5 Digital)")
    }
}
