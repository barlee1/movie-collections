//
//  OnlineCatalogTests.swift
//  MovieCollectionTests
//
//  Purpose: The TMDB catalog: reading TMDB's JSON, building requests, merging
//  online results with the bundled catalog, falling back when offline, and
//  filling in the add form and spreadsheet import. Uses a fake TMDB, so no
//  network or key is needed. Also checks the versioned SwiftData store.
//

import Foundation
import SwiftData
import Testing

@testable import MovieCollection

@Suite("TMDB parsing and requests")
struct TMDBClientTests {

    @Test("Search results become summaries with years and genre names")
    func parsesSearch() throws {
        let json = """
            {"page":1,"results":[
              {"id":550,"title":"Fight Club","overview":"An insomniac...","release_date":"1999-10-15","genre_ids":[18,53]},
              {"id":9999,"title":"No Date","release_date":"","genre_ids":[123456]}
            ]}
            """
        let movies = try TMDBClient.parseSearch(Data(json.utf8))
        #expect(movies.count == 2)
        let fightClub = try #require(movies.first)
        #expect(fightClub.id == 550)
        #expect(fightClub.year == 1999)
        #expect(fightClub.genres == ["Drama", "Thriller"])
        #expect(fightClub.isSummary)
        #expect(fightClub.director.isEmpty)
        #expect(movies[1].year == nil)
        #expect(movies[1].genres.isEmpty, "Unknown genre IDs are skipped")
    }

    @Test("Details include director, top cast in billing order, and the US rating")
    func parsesDetails() throws {
        let json = """
            {"id":550,"imdb_id":"tt0137523","title":"Fight Club","overview":"An insomniac...",
             "release_date":"1999-10-15","runtime":139,"genres":[{"id":18,"name":"Drama"}],
             "credits":{
               "cast":[{"name":"Helena Bonham Carter","order":2},{"name":"Brad Pitt","order":1},
                       {"name":"Edward Norton","order":0},{"name":"Meat Loaf","order":3},
                       {"name":"Jared Leto","order":4},{"name":"Zach Grenier","order":5}],
               "crew":[{"name":"David Fincher","job":"Director"},{"name":"Jim Uhls","job":"Screenplay"}]},
             "release_dates":{"results":[
               {"iso_3166_1":"GB","release_dates":[{"certification":"18","type":3}]},
               {"iso_3166_1":"US","release_dates":[{"certification":"","type":1},{"certification":"R","type":3}]}]}}
            """
        let movie = try TMDBClient.parseDetails(Data(json.utf8))
        #expect(!movie.isSummary)
        #expect(movie.imdbID == "tt0137523")
        #expect(movie.year == 1999)
        #expect(movie.runtime == 139)
        #expect(movie.director == "David Fincher")
        #expect(movie.cast == ["Edward Norton", "Brad Pitt", "Helena Bonham Carter", "Meat Loaf", "Jared Leto"])
        #expect(movie.filmRating == .r)
        #expect(movie.genres == ["Drama"])
    }

    @Test("Missing credits and ratings leave those fields empty")
    func parsesSparseDetails() throws {
        let json = #"{"id":1,"title":"Tiny","runtime":0,"imdb_id":""}"#
        let movie = try TMDBClient.parseDetails(Data(json.utf8))
        #expect(movie.director.isEmpty)
        #expect(movie.cast.isEmpty)
        #expect(movie.filmRating == nil)
        #expect(movie.runtime == nil, "A zero runtime means unknown")
        #expect(movie.imdbID == nil)
    }

    @Test("A read access token goes in the header")
    func bearerRequest() throws {
        let client = TMDBClient(credential: .readAccessToken("abc.def"))
        let request = client.request("search/movie", [URLQueryItem(name: "query", value: "Up")])
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc.def")
        let url = try #require(request.url?.absoluteString)
        #expect(url.hasPrefix("https://api.themoviedb.org/3/search/movie?"))
        #expect(url.contains("query=Up"))
        #expect(!url.contains("api_key"))
    }

    @Test("An API key goes in the query instead")
    func apiKeyRequest() throws {
        let client = TMDBClient(credential: .apiKey("12345"))
        let request = client.request("movie/550", [])
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.url?.absoluteString.contains("api_key=12345") == true)
    }
}

@Suite("Online catalog in the app")
@MainActor
struct OnlineCatalogTests {

    @Test("Without TMDB, search uses only the bundled catalog")
    func offlineByDefault() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        #expect(!appModel.hasOnlineCatalog)
        let results = await appModel.searchMovies("Shrek")
        #expect(results.first?.title == "Shrek")
        #expect(results.allSatisfy { !$0.isSummary })
    }

    @Test("Bundled matches come first, and TMDB duplicates are dropped")
    func mergesResults() async throws {
        let shrekID = 808  // Shrek's TMDB ID in the bundled catalog
        let remote = FakeRemoteCatalog(searchResults: [
            TestSupport.summary(id: shrekID, title: "Shrek"),
            TestSupport.summary(id: 10192, title: "Shrek Forever After", year: 2010),
        ])
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: remote)
        let results = await appModel.searchMovies("Shrek")
        #expect(results.filter { $0.id == shrekID }.count == 1)
        #expect(results.first { $0.id == shrekID }?.isSummary == false, "The bundled copy wins")
        #expect(results.last?.title == "Shrek Forever After")
        #expect(appModel.movie(withID: 10192)?.title == "Shrek Forever After", "Results can be opened by ID")
    }

    @Test("Offline TMDB falls back to bundled results")
    func offlineFallback() async throws {
        let remote = FakeRemoteCatalog()
        remote.isOffline = true
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: remote)
        let results = await appModel.searchMovies("Shrek")
        #expect(results.first?.title == "Shrek")

        let summary = TestSupport.summary(id: 42, title: "Unreachable")
        #expect(await appModel.fullDetails(for: summary) == summary, "Keeps the summary when details can't load")
    }

    @Test("Details are fetched once, then reused")
    func cachesDetails() async throws {
        let full = TestSupport.movie(id: 42, title: "Remote Movie", director: "Ava Director")
        let remote = FakeRemoteCatalog(details: [42: full])
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: remote)
        let summary = TestSupport.summary(id: 42, title: "Remote Movie")

        #expect(await appModel.fullDetails(for: summary).director == "Ava Director")
        #expect(await appModel.fullDetails(for: summary).director == "Ava Director")
        #expect(remote.detailsCount == 1)
        #expect(appModel.movie(withID: 42)?.director == "Ava Director")
    }

    @Test("Picking a TMDB suggestion fills in the details it was missing")
    func addFormFetchesDetails() async throws {
        let summary = TestSupport.summary(id: 4242, title: "Arrival Zzz", year: 2016)
        let full = TestSupport.movie(
            id: 4242, title: "Arrival Zzz", year: 2016, runtime: 116,
            director: "Denis Villeneuve", cast: ["Amy Adams"], filmRating: .pg13
        )
        let remote = FakeRemoteCatalog(searchResults: [summary], details: [4242: full])
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: remote)
        let form = AddTitleViewModel(appModel: appModel)

        form.title = "Arrival Zzz"
        await form.searchOnline()
        let suggestion = try #require(form.suggestions.first { $0.id == 4242 })
        await form.choose(suggestion)

        #expect(form.director == "Denis Villeneuve")
        #expect(form.runtimeText == "116")
        #expect(form.filmRating == .pg13)
        #expect(!form.isLoadingDetails)

        let id = try #require(form.save())
        #expect(appModel.title(with: id)?.catalogID == 4242)
    }

    @Test("Spreadsheet rows missing from the bundled catalog are looked up online")
    func importLooksUpOnline() async throws {
        let full = TestSupport.movie(id: 777, title: "Obscure Gem", year: 1987, director: "Rita Indie", filmRating: .r)
        let remote = FakeRemoteCatalog(
            searchResults: [TestSupport.summary(id: 777, title: "Obscure Gem", year: 1987)],
            details: [777: full]
        )
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: remote)
        let importer = SpreadsheetImportViewModel(appModel: appModel)
        importer.load(csv: "Title,Year\nObscure Gem,1987\nShrek,2001\n")
        await importer.matchRowsOnline()

        let gem = try #require(importer.rows.first { $0.title == "Obscure Gem" })
        #expect(gem.catalogMatch?.director == "Rita Indie")
        #expect(gem.filmRating == .r)
        #expect(remote.searchCount >= 1)

        importer.importSelected()
        #expect(appModel.titles.first { $0.title == "Obscure Gem" }?.director == "Rita Indie")
    }
}

@Suite("Saved data versions")
@MainActor
struct SchemaTests {

    @Test("The store uses the newest schema version, with every older one in the migration plan")
    func versionedStore() throws {
        #expect(SchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(SchemaV9.versionIdentifier == Schema.Version(9, 0, 0))
        #expect(RewindClubMigrationPlan.schemas.count == 3)
        #expect(LegacyMigrationPlan.schemas.count == 7)
        let container = try CollectionStore.makeContainer(inMemory: true)
        let entityNames = Set(container.schema.entities.map(\.name))
        #expect(entityNames == [
            "OwnedTitle", "TitleCopy", "Review", "WatchEvent", "StorageLocation", "Tag", "FamilyMember", "FamilyRating",
            "MovieList", "ListEntry", "CustomField", "CustomFieldValue",
        ])
    }

    @Test("A version 1 store opens as the newest version with titles, reviews, and watch dates kept")
    func migratesFromVersion1() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "shelf.store")
        let watched = Date.calendarDate(2025, 6, 1)

        // Write a shelf the way the first release did.
        do {
            let old = try ModelContainer(
                for: Schema(versionedSchema: SchemaV1.self),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            let title = SchemaV1.OwnedTitle(title: "Old Favorite", format: .dvd)
            title.lastWatched = watched
            let review = SchemaV1.Review(rating: 4, text: "Still great", date: .now)
            title.review = review
            context.insert(title)
            try context.save()
        }

        // Open it with today's app, which upgrades it step by step.
        let store = CollectionStore(container: try CollectionStore.makeContainer(url: url))
        try store.upgradeLegacyData()
        let title = try #require(try store.allTitles().first)
        #expect(title.title == "Old Favorite")
        #expect(title.review?.text == "Still great")
        #expect(title.watchCount == 1, "The old watched date became the first watch")
        #expect(title.lastWatched == watched)
        #expect(title.storageLocation?.role == .shelf, "DVDs land on the Shelf")
    }

    @Test("A version 6 store opens as version 7, keeping family-only watches and starting with empty notes")
    func migratesFromVersion6() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "shelf.store")

        do {
            let old = try ModelContainer(
                for: Schema(versionedSchema: SchemaV6.self),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            let title = SchemaV6.OwnedTitle(title: "Version Six", format: .dvd)
            context.insert(title)
            let watch = SchemaV6.WatchEvent(date: .now, note: "")
            watch.includesYou = false
            context.insert(watch)
            watch.ownedTitle = title
            try context.save()
        }

        let store = CollectionStore(container: try CollectionStore.makeContainer(url: url))
        let title = try #require(try store.allTitles().first)
        #expect(title.title == "Version Six")
        #expect(title.notes == "")
        #expect(title.watches.count == 1)
        #expect(title.watchCount == 0, "The family-only watch still isn't the user's")
    }

    @Test("A version 7 store opens as the newest version, with every disc a DVD and renamed links kept")
    func migratesFromVersion7() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "shelf.store")

        do {
            let old = try ModelContainer(
                for: Schema(versionedSchema: SchemaV7.self),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            let title = SchemaV7.OwnedTitle(title: "Version Seven", format: .dvd)
            title.notes = "Kept"
            title.legacyLastWatched = .calendarDate(2020, 1, 1)
            context.insert(title)
            let watch = SchemaV7.WatchEvent(date: .calendarDate(2024, 5, 4), note: "")
            watch.ownedTitle = title
            context.insert(watch)
            let tag = SchemaV7.Tag(name: "Favorites", colorIndex: 0)
            tag.storedTitles = [title]
            context.insert(tag)
            let member = SchemaV7.FamilyMember(name: "Ella", age: 9, colorIndex: 1, sortOrder: 0)
            context.insert(member)
            watch.storedViewers = [member]
            try context.save()
        }

        let store = CollectionStore(container: try CollectionStore.makeContainer(url: url))
        let title = try #require(try store.allTitles().first)
        #expect(title.notes == "Kept")
        // Renamed fields (marked with `originalName`) must come through every version.
        #expect(title.legacyLastWatched == .calendarDate(2020, 1, 1))
        #expect(title.watches.count == 1)
        #expect(title.tags.map(\.name) == ["Favorites"])
        #expect(title.watches.first?.viewers.map(\.name) == ["Ella"])
        #expect(title.physicalMedia == .dvd)
        #expect(title.formatName == "DVD")
    }

    @Test("A version 8 store opens as version 9: on the shelf, full watch dates, one copy each")
    func migratesFromVersion8() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "shelf.store")
        let watchDate = Date(timeIntervalSince1970: 1_700_000_000)

        do {
            let old = try ModelContainer(
                for: Schema(versionedSchema: SchemaV8.self),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let context = ModelContext(old)
            let title = SchemaV8.OwnedTitle(title: "Version Eight", format: .dvd)
            title.physicalMediaName = "Blu-ray"
            title.loanedTo = "Sam"
            context.insert(title)
            let watch = SchemaV8.WatchEvent(date: watchDate, note: "")
            context.insert(watch)
            watch.ownedTitle = title
            let member = SchemaV8.FamilyMember(name: "Sam", age: 9, colorIndex: 0, sortOrder: 0)
            context.insert(member)
            let list = SchemaV8.MovieList(name: "Want to watch", colorIndex: 0, sortOrder: 0)
            context.insert(list)
            let entry = SchemaV8.ListEntry(title: "Not owned", sortOrder: 0)
            entry.catalogID = 603
            context.insert(entry)
            entry.list = list
            try context.save()
        }

        let container = try CollectionStore.makeContainer(url: url)
        let store = CollectionStore(container: container)
        let title = try #require(try store.allTitles().first)
        #expect(title.isOnShelf)
        #expect(title.extraCopies.isEmpty)
        #expect(title.copyCount == 1)
        #expect(title.physicalMedia == .bluRay)
        #expect(title.loanedTo == "Sam")
        #expect(title.ownedSeasons.isEmpty && title.seasonCount == nil && title.edition.isEmpty)
        let watch = try #require(title.watches.first)
        #expect(watch.datePrecision == .day)
        #expect(watch.date == watchDate)
        #expect(watch.season == nil)

        let context = ModelContext(container)
        let entry = try #require(try context.fetch(FetchDescriptor<ListEntry>()).first)
        #expect(entry.kind == .movie)
        #expect(entry.catalogID == 603)
        let member = try #require(try context.fetch(FetchDescriptor<FamilyMember>()).first)
        #expect(member.photo == nil)
    }

    @Test("Every model can be made with no values, as iCloud sync needs")
    func defaultsForSync() throws {
        let context = ModelContext(try CollectionStore.makeContainer(inMemory: true))
        let title = OwnedTitle(title: "", format: .dvd)
        context.insert(title)
        context.insert(CustomFieldValue())
        let copy = TitleCopy(format: .digital)
        context.insert(copy)
        copy.ownedTitle = title
        #expect(copy.edition.isEmpty && copy.ownedSeasons.isEmpty)
        #expect(title.notes.isEmpty)
        #expect(title.genres.isEmpty && title.cast.isEmpty)
        try context.save()
    }

    @Test("Titles and reviews save and load through the versioned store")
    func roundTrip() throws {
        let store = CollectionStore(container: try CollectionStore.makeContainer(inMemory: true))
        let title = OwnedTitle(title: "Versioned", format: .dvd)
        try store.add(title)
        try store.saveReview(for: title, rating: 4, text: "Still here")
        #expect(try store.allTitles().first?.review?.text == "Still here")
    }
}
