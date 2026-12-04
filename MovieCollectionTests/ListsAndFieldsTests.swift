//
//  ListsAndFieldsTests.swift
//  MovieCollectionTests
//
//  Purpose: Tests for data version 5: the user's lists (starters, shelf and
//  catalog entries, links and snapshots, Tonight's list filter), custom
//  fields (values, type changes, the Shelf filter, spreadsheet round-trip),
//  and posters (TMDB lookups and the user's own).
//

import Foundation
import Testing

@testable import MovieCollection

@Suite("Lists")
@MainActor
struct ListTests {

    @Test("Everyone starts with Want to watch and Watched")
    func starters() async throws {
        let appModel = try await TestSupport.makeAppModel()
        #expect(appModel.lists.map(\.name) == ["Want to watch", "Watched"])
        #expect(appModel.lists.allSatisfy { $0.entries.isEmpty })
    }

    @Test("Shelf titles and other movies go on lists once each, in order")
    func adding() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let list = try #require(appModel.lists.first)
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let notOwned = TestSupport.movie(id: 999_001, title: "Arrival", year: 2016)

        #expect(appModel.add(apollo, to: list))
        #expect(appModel.add(notOwned, to: list))
        appModel.add(apollo, to: list)
        appModel.add(notOwned, to: list)
        #expect(list.entries.count == 2, "No duplicates")
        #expect(list.sortedEntries.map(\.displayTitle) == ["Apollo 13", "Arrival"])
        #expect(list.sortedEntries[0].isOnShelf)
        #expect(!list.sortedEntries[1].isOnShelf)
        #expect(appModel.lists(containing: apollo).map(\.id) == [list.id])

        appModel.reorderEntries(list.sortedEntries.reversed())
        #expect(list.sortedEntries.map(\.displayTitle) == ["Arrival", "Apollo 13"])
    }

    @Test("Deleting a shelf title keeps it on its lists as a plain movie")
    func snapshotOnDelete() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let list = try #require(appModel.lists.first)
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.add(apollo, to: list)

        #expect(appModel.remove(apollo))
        let entry = try #require(list.entries.first)
        #expect(!entry.isOnShelf)
        #expect(entry.titleWithYear == "Apollo 13 (1995)")
        #expect(entry.catalogID == 568)
    }

    @Test("Adding a listed movie to the shelf links it (Got it)")
    func linksOnAdd() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let list = try #require(appModel.lists.first)
        let movie = TestSupport.movie(id: 999_002, title: "Paddington 2", year: 2017)
        appModel.add(movie, to: list)
        #expect(list.entries.first?.isOnShelf == false)

        appModel.add(OwnedTitle(movie: movie, format: .digital, service: .appleTV))
        #expect(list.entries.first?.isOnShelf == true)
    }

    @Test("Making, renaming, and deleting lists")
    func manageLists() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let babe = try #require(appModel.addList(named: "  Show Babe these movies ", emoji: "❤️", colorIndex: 2))
        #expect(babe.name == "Show Babe these movies")
        #expect(babe.displayName == "Show Babe these movies", "Emoji aren't shown anymore")
        #expect(appModel.lists.last === babe)
        #expect(appModel.addList(named: "   ", emoji: nil, colorIndex: 0) == nil, "Lists need a name")

        appModel.updateList(babe, name: "Movies for Babe", emoji: nil, colorIndex: 1)
        #expect(babe.displayName == "Movies for Babe")

        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.add(apollo, to: babe)
        #expect(appModel.deleteList(babe))
        #expect(appModel.lists.count == 2)
        #expect(appModel.titles.contains { $0 === apollo }, "Deleting a list leaves the shelf alone")
    }

    @Test("Tonight's On a list filter keeps only titles on the picked lists")
    func tonightFilter() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let list = try #require(appModel.lists.first)
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.add(apollo, to: list)

        let tonight = TonightViewModel(appModel: appModel)
        tonight.seen = .anything
        #expect(tonight.listOptions.map(\.id) == [list.id])
        tonight.listIDs = [list.id]
        #expect(tonight.matches.map(\.title) == ["Apollo 13"])
    }
}

@Suite("Custom fields")
@MainActor
struct CustomFieldTests {

    @Test("Each kind of value saves and shows the right way")
    func values() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let region = try #require(appModel.addCustomField(named: "Region", kind: .choice, options: ["A", "B", "Free", "a"]))
        let steelbook = try #require(appModel.addCustomField(named: "Steelbook", kind: .yesNo))
        let price = try #require(appModel.addCustomField(named: "Price paid", kind: .number))
        let theaters = try #require(appModel.addCustomField(named: "Watched in theaters", kind: .date))
        #expect(region.options == ["A", "B", "Free"], "Duplicate choices are dropped, ignoring capitals")

        appModel.setCustomValue(CustomValueDraft(text: "A"), for: region, on: apollo)
        appModel.setCustomValue(CustomValueDraft(flag: true), for: steelbook, on: apollo)
        appModel.setCustomValue(CustomValueDraft(number: 19.99), for: price, on: apollo)
        appModel.setCustomValue(CustomValueDraft(date: Date.calendarDate(1995, 6, 30)), for: theaters, on: apollo)

        let rows = appModel.customFieldRows(for: apollo)
        #expect(rows.map(\.name) == ["Region", "Steelbook", "Price paid", "Watched in theaters"])
        #expect(rows.map(\.value) == ["A", "Yes", "19.99", "Jun 30, 1995"])

        // An empty value removes it.
        appModel.setCustomValue(CustomValueDraft(), for: price, on: apollo)
        #expect(apollo.customValue(for: price) == nil)
    }

    @Test("Changing a field's type keeps the values that still fit")
    func typeChange() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let region = try #require(appModel.addCustomField(named: "Region", kind: .text))
        appModel.setCustomValue(CustomValueDraft(text: "b"), for: region, on: apollo)
        appModel.setCustomValue(CustomValueDraft(text: "Europe"), for: region, on: up)

        #expect(appModel.updateCustomField(region, name: "Region", kind: .choice, options: ["A", "B"]))
        #expect(apollo.customValue(for: region)?.displayText == "B", "Matches a choice, ignoring capitals")
        #expect(up.customValue(for: region) == nil, "Doesn't match a choice, so it's cleared")
    }

    @Test("Deleting a field removes its values, and deleting a title removes its values")
    func deleting() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let steelbook = try #require(appModel.addCustomField(named: "Steelbook", kind: .yesNo))
        appModel.setCustomValue(CustomValueDraft(flag: true), for: steelbook, on: apollo)
        #expect(appModel.deleteCustomField(steelbook))
        #expect(apollo.customValues.isEmpty)
    }

    @Test("The Shelf filters by Yes/No and Choice fields")
    func shelfFilter() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let steelbook = try #require(appModel.addCustomField(named: "Steelbook", kind: .yesNo))
        appModel.setCustomValue(CustomValueDraft(flag: true), for: steelbook, on: apollo)

        let shelf = ShelfViewModel(appModel: appModel)
        #expect(shelf.customFieldOptions.map(\.values) == [["Yes", "No"]])
        shelf.filters.customValues[steelbook.id] = ["Yes"]
        #expect(shelf.visibleTitles.map(\.title) == ["Apollo 13"])
        #expect(shelf.filters.activeCount == 1)
    }

    @Test("The Shelf sorts by a number field, highest first, empty values last, and remembers it")
    func shelfSort() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let up = try #require(appModel.titles.first { $0.title == "Up" })
        let price = try #require(appModel.addCustomField(named: "Price paid", kind: .number))
        _ = appModel.addCustomField(named: "Region", kind: .text)
        appModel.setCustomValue(CustomValueDraft(number: 5), for: price, on: apollo)
        appModel.setCustomValue(CustomValueDraft(number: 20), for: price, on: up)

        let shelf = ShelfViewModel(appModel: appModel)
        #expect(shelf.sortableFields.map(\.name) == ["Price paid"], "Only number and date fields sort")
        shelf.sort = .field(price.id)
        #expect(shelf.visibleTitles.prefix(2).map(\.title) == ["Up", "Apollo 13"])
        #expect(shelf.sortSummary == "Sorted by price paid")
        #expect(appModel.shelfSortFieldID == price.id)

        shelf.sort = .standard(.recentlyAdded)
        #expect(appModel.shelfSortFieldID == nil)
        #expect(shelf.sortField == nil)

        // Deleting the field falls back to the standard order.
        shelf.sort = .field(price.id)
        appModel.deleteCustomField(price)
        #expect(shelf.sort == .standard(.recentlyAdded))
    }

    @Test("Spreadsheet cells are read as the field's type", arguments: [
        ("yes", CustomFieldKind.yesNo, CustomValueDraft(flag: true)),
        ("N", .yesNo, CustomValueDraft(flag: false)),
        ("$12.50", .number, CustomValueDraft(number: 12.5)),
        ("free", .choice, CustomValueDraft(text: "Free")),
        ("2024-09-25", .date, CustomValueDraft(date: Date(timeIntervalSince1970: 0))),
    ])
    func parsing(cell: String, kind: CustomFieldKind, expected: CustomValueDraft) throws {
        let parsed = try #require(CustomValueDraft.parse(cell, as: kind, options: ["A", "Free"]))
        if kind == .date {
            #expect(parsed.date.map { Calendar.current.component(.year, from: $0) } == 2024)
        } else {
            #expect(parsed == expected)
        }
        #expect(CustomValueDraft.parse("maybe", as: .yesNo, options: []) == nil)
        #expect(CustomValueDraft.parse("Z", as: .choice, options: ["A"]) == nil)
    }

    @Test("Custom fields are columns in the export, and an import fills them back in")
    func roundTrip() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let region = try #require(appModel.addCustomField(named: "Region", kind: .choice, options: ["A", "B"]))
        appModel.setCustomValue(CustomValueDraft(text: "A"), for: region, on: apollo)

        let csv = CollectionExporter.csv(for: appModel.titles, customFields: appModel.customFields)
        let header = try #require(csv.split(separator: "\n").first)
        #expect(header.hasSuffix(",Region"))
        #expect(csv.contains("Apollo 13,1995,"))

        let parsed = SpreadsheetImporter.parse(
            csv: "Title,Year,Format,Region\nShrek,2001,DVD,b\n", catalog: appModel.catalog, shelf: [])
        let row = try #require(parsed.titles.first)
        #expect(row.otherCells == ["Region": "b"])

        let importer = SpreadsheetImportViewModel(appModel: appModel)
        importer.load(csv: "Title,Year,Format,Region\nShrek,2001,DVD,b\n")
        importer.importSelected()
        let shrek = try #require(appModel.titles.first { $0.title == "Shrek" })
        #expect(shrek.customValue(for: region)?.displayText == "B")
    }
}

@Suite("Posters")
@MainActor
struct PosterTests {

    @Test("TMDB poster paths become image links at the right size")
    func urls() {
        #expect(PosterImage.url(path: "/abc.jpg", width: .grid)?.absoluteString == "https://image.tmdb.org/t/p/w342/abc.jpg")
        #expect(PosterImage.url(path: "/abc.jpg", width: .detail)?.absoluteString == "https://image.tmdb.org/t/p/w780/abc.jpg")
        #expect(PosterImage.url(path: "", width: .grid) == nil, "Empty means TMDB has none")
        #expect(PosterImage.url(path: nil, width: .grid) == nil)
    }

    @Test("Missing posters are filled in from TMDB, and titles without one aren't asked again")
    func fillsMissing() async throws {
        var apollo = TestSupport.movie(id: 568, title: "Apollo 13", year: 1995)
        apollo.posterPath = "/apollo.jpg"
        var up = TestSupport.movie(id: 14160, title: "Up", year: 2009)
        up.posterPath = nil
        let remote = FakeRemoteCatalog(details: [568: apollo, 14160: up])
        let appModel = try await TestSupport.makeAppModel(remoteCatalog: remote)

        await appModel.fillMissingPosters(limit: 100)
        let apolloTitle = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        let upTitle = try #require(appModel.titles.first { $0.title == "Up" })
        #expect(apolloTitle.posterPath == "/apollo.jpg")
        #expect(upTitle.posterPath == "", "Asked, and TMDB has none")
        #expect(PosterSource.of(apolloTitle) == .url(URL(string: "https://image.tmdb.org/t/p/w342/apollo.jpg")!))

        let calls = remote.detailsCount
        await appModel.fillMissingPosters(limit: 100)
        #expect(remote.detailsCount - calls == appModel.titles.filter { $0.posterPath == nil && $0.catalogID != nil }.count,
            "Only titles still unknown are looked up again")
    }

    @Test("The user's own poster wins over TMDB's, and can be removed")
    func customPoster() async throws {
        let appModel = try await TestSupport.makeAppModel()
        let apollo = try #require(appModel.titles.first { $0.title == "Apollo 13" })
        appModel.setCustomPoster(Data([1, 2, 3]), on: apollo)
        #expect(PosterSource.of(apollo) == .data(Data([1, 2, 3])))
        appModel.setCustomPoster(nil, on: apollo)
        #expect(PosterSource.of(apollo) == .none)
    }
}
