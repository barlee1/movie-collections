//
//  TVShowTests.swift
//  MovieCollectionTests
//
//  Round 4, R2: TV shows from TMDB, matching on kind plus ID, season
//  progress, owned seasons, and seasons from barcodes and spreadsheets.
//

import Foundation
import SwiftData
import Testing
@testable import MovieCollection

/// A TMDB stand-in with one show (ID 1399, the same number as a movie below).
nonisolated private struct FakeTVCatalog: RemoteMovieCatalog {
    static let movie = Movie(
        id: 1399, imdbID: nil, title: "Same Number Movie", genres: ["Drama"], overview: "", year: 2001, runtime: 100,
        director: "Someone", cast: [], filmRating: .pg)
    static let show = Movie(
        id: 1399, imdbID: "tt0944947", title: "Castle Show", genres: ["Drama"], overview: "", year: 2011, runtime: 55,
        director: "Two Creators", cast: [], filmRating: .tvMA, kind: .tvShow,
        seasons: (0...3).map { SeasonInfo(number: $0, name: $0 == 0 ? "Specials" : "Season \($0)", airYear: 2010 + $0, episodeCount: 10, posterPath: nil) })
    var seasonCount = 3

    func searchMovies(_ query: String, year: Int?) async throws -> [Movie] { [Self.movie] }
    func movieDetails(id: Int) async throws -> Movie { Self.movie }
    func searchAll(_ query: String, year: Int?) async throws -> [Movie] {
        var summary = Self.show
        summary.isSummary = true
        summary.seasons = []
        return [Self.movie, summary]
    }
    func tvDetails(id: Int) async throws -> Movie {
        var show = Self.show
        show.seasons = (0...seasonCount).map {
            SeasonInfo(number: $0, name: "Season \($0)", airYear: nil, episodeCount: nil, posterPath: nil)
        }
        return show
    }
}

@Suite("TV shows")
@MainActor
struct TVShowTests {

    @Test("Search and show details parse from TMDB, without people or specials")
    func parsing() throws {
        let search = """
            {"results": [
              {"id": 1, "media_type": "movie", "title": "A Film", "release_date": "2010-07-16", "genre_ids": [18]},
              {"id": 1399, "media_type": "tv", "name": "A Show", "first_air_date": "2011-04-17", "genre_ids": [10765]},
              {"id": 99, "media_type": "person", "name": "Someone"}
            ]}
            """
        let results = try TMDBClient.parseMultiSearch(Data(search.utf8))
        #expect(results.map(\.kind) == [.movie, .tvShow])
        #expect(results[1].title == "A Show" && results[1].year == 2011)
        #expect(results[1].genres == ["Sci-Fi & Fantasy"])
        #expect(results[1].kindTag == "TV" && results[0].kindTag == nil)

        let details = """
            {"id": 1399, "name": "A Show", "first_air_date": "2011-04-17", "episode_run_time": [0, 58],
             "overview": "Houses.", "genres": [{"name": "Drama"}], "created_by": [{"name": "Ann"}, {"name": "Bo"}],
             "seasons": [
               {"season_number": 0, "name": "Specials", "episode_count": 4},
               {"season_number": 1, "name": "Season 1", "air_date": "2011-04-17", "episode_count": 10},
               {"season_number": 2, "name": "Season 2", "air_date": "2012-04-01", "episode_count": 10}
             ],
             "aggregate_credits": {"cast": [{"name": "Second", "order": 1}, {"name": "First", "order": 0}]},
             "content_ratings": {"results": [{"iso_3166_1": "GB", "rating": "15"}, {"iso_3166_1": "US", "rating": "TV-MA"}]},
             "external_ids": {"imdb_id": "tt0944947"}}
            """
        let show = try TMDBClient.parseTVDetails(Data(details.utf8))
        #expect(show.kind == .tvShow && show.key == .tvShow(1399))
        #expect(show.director == "Ann, Bo")
        #expect(show.runtime == 58)
        #expect(show.cast == ["First", "Second"])
        #expect(show.filmRating == .tvMA)
        #expect(show.imdbID == "tt0944947")
        #expect(show.seasons.count == 3)
        #expect(show.trackedSeasons.map(\.number) == [1, 2], "Specials are hidden")
        #expect(OwnedTitle(movie: show, format: .dvd).seasonCount == 2)
    }

    @Test("A movie and a show with the same TMDB number are different titles")
    func sameNumberDifferentKind() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: FakeTVCatalog())
        let results = await appModel.searchMovies("castle")
        #expect(Set(results.map(\.key)).count == results.count)
        #expect(appModel.movie(for: .tvShow(1399))?.title == "Castle Show")
        #expect(appModel.movie(for: .movie(1399))?.title == "Same Number Movie")

        #expect(appModel.add(OwnedTitle(movie: FakeTVCatalog.movie, format: .dvd)))
        #expect(appModel.isOnShelf(catalogID: 1399))
        #expect(!appModel.isOnShelf(catalogID: 1399, kind: .tvShow))
        #expect(appModel.existingTitle(for: FakeTVCatalog.show) == nil)

        // Lists keep them apart too.
        let list = try #require(appModel.addList(named: "Mixed", emoji: nil, colorIndex: 0))
        appModel.add(FakeTVCatalog.movie, to: list)
        appModel.add(FakeTVCatalog.show, to: list)
        #expect(list.entries.count == 2)
        let showEntry = try #require(list.entries.first { $0.kind == .tvShow })
        #expect(showEntry.ownedTitle == nil, "Not linked to the movie")

        // Adding the show links its own entry, not the movie's.
        let show = OwnedTitle(movie: FakeTVCatalog.show, format: .dvd)
        #expect(appModel.add(show))
        #expect(showEntry.ownedTitle === show)
        #expect(list.entries.first { $0.kind == .movie }?.ownedTitle?.kind == .movie)
    }

    @Test("Season progress: not watched, watching, watched, and a new season")
    func progress() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let show = OwnedTitle(movie: FakeTVCatalog.show, format: .dvd)
        appModel.add(show)
        #expect(show.seasonNumbers == [1, 2, 3])
        #expect(show.seasonProgress?.watched == 0 && !show.isWatched)

        appModel.logSeasonWatch(of: show, season: 1)
        #expect(show.isWatched && show.isWatchingShow && !show.isFullyWatched)
        #expect(show.nextSeason == 2)
        #expect(TitleDetailViewModel.watchedLabel(for: show) == "Watching · 1 of 3 seasons")
        #expect(ShelfViewModel.meta(for: show).contains("Up to S2"))

        appModel.logSeasonWatch(of: show, season: 1)
        appModel.logSeasonWatch(of: show, season: 2)
        appModel.logSeasonWatch(of: show, season: 3)
        #expect(show.seasonWatchCounts[1] == 2, "Rewatches count")
        #expect(show.isFullyWatched && show.nextSeason == nil)

        // A new season turns it back into Watching.
        show.seasonCount = 4
        #expect(show.isWatchingShow && show.nextSeason == 4)

        // Removing a season's watches.
        appModel.clearWatches(of: show, season: 1)
        #expect(show.seasonWatchCounts[1] == nil)
    }

    @Test("A watch with no season counts as the whole show")
    func wholeShow() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let show = OwnedTitle(movie: FakeTVCatalog.show, format: .dvd)
        appModel.add(show)
        let detail = TitleDetailViewModel(titleID: show.persistentModelID, fromTonight: false, appModel: appModel)
        detail.setWatched(true)
        #expect(show.isFullyWatched)
        #expect(detail.seasonChips.allSatisfy { $0.isWatched })
        #expect(detail.seasonProgress?.watched == 3)
    }

    @Test("Opening a show checks TMDB for new seasons")
    func refreshesSeasons() async throws {
        var catalog = FakeTVCatalog()
        catalog.seasonCount = 5
        let appModel = try await TestSupport.makeAppModel(seeded: false, remoteCatalog: catalog)
        let show = OwnedTitle(movie: FakeTVCatalog.show, format: .dvd)
        appModel.add(show)
        let detail = TitleDetailViewModel(titleID: show.persistentModelID, fromTonight: false, appModel: appModel)
        await detail.refreshSeasons()
        #expect(show.seasonCount == 5)
        #expect(detail.seasonChips.map(\.number) == [1, 2, 3, 4, 5])
    }

    @Test(
        "Owned seasons read like people write them",
        arguments: [
            ([3], "Season 3"),
            ([1, 2, 3, 4, 5], "Seasons 1–5"),
            ([1, 2, 3, 5], "Seasons 1–3, 5"),
            ([1, 2, 3, 4, 5, 6, 7], "Complete series"),
        ])
    func ownedLabel(seasons: [Int], expected: String) {
        #expect(OwnedTitle.seasonsLabel(seasons, allSeasons: Array(1...7)) == expected)
    }

    @Test("Saving owned seasons from the add form and Edit")
    func ownedSeasons() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let add = AddTitleViewModel(appModel: appModel)
        add.pick(FakeTVCatalog.show)
        #expect(add.kind == .tvShow && add.asksForSeasons)
        #expect(add.seasonNumbers == [1, 2, 3])
        add.ownedSeasons = [2, 1]
        let id = try #require(add.save())
        let show = try #require(appModel.title(with: id))
        #expect(show.kind == .tvShow && show.catalogID == 1399)
        #expect(show.ownedSeasons == [1, 2] && show.seasonCount == 3)

        let edit = EditTitleViewModel(title: show, appModel: appModel)
        edit.ownedSeasons = [1, 2, 3]
        #expect(edit.save())
        #expect(show.ownedSeasonsLabel == "Complete series")

        // Streaming only means nothing is owned by the season.
        let again = EditTitleViewModel(title: show, appModel: appModel)
        again.format = .streaming
        again.service = .netflix
        #expect(again.save())
        #expect(show.ownedSeasons.isEmpty)
    }

    @Test(
        "Box set names give the show and its seasons",
        arguments: [
            ("Breaking Bad: Season 3 (DVD)", "Breaking Bad", [3], false),
            ("Friends Seasons 1-5 [Blu-ray]", "Friends", [1, 2, 3, 4, 5], false),
            ("Friends: The Complete Second Season", "Friends", [2], false),
            ("Lost: The Complete Series (Blu-ray)", "Lost", [], true),
            ("Gilmore Girls - Seasons 1 & 2", "Gilmore Girls", [1, 2], false),
        ])
    func barcodeSeasons(productName: String, cleaned: String, seasons: [Int], complete: Bool) throws {
        #expect(BarcodeTitle.clean(productName) == cleaned)
        let hint = try #require(BarcodeTitle.seasons(fromProductName: productName))
        #expect(hint.seasons == seasons)
        #expect(hint.isCompleteSeries == complete)
    }

    @Test("Movie names don't look like seasons")
    func barcodeMovies() {
        #expect(BarcodeTitle.seasons(fromProductName: "Inception (Blu-ray + DVD)") == nil)
        #expect(BarcodeTitle.seasons(fromProductName: "Season of the Witch (DVD)") == nil)
    }

    @Test("The export writes owned and watched seasons, and the import reads them back")
    func spreadsheetRoundTrip() async throws {
        let appModel = try await TestSupport.makeAppModel(seeded: false)
        let show = OwnedTitle(title: "Hand Show", kind: .tvShow, year: 2015, format: .dvd)
        show.ownedSeasons = [1, 2, 3, 5]
        appModel.add(show)
        appModel.logSeasonWatch(of: show, season: 1)
        appModel.logSeasonWatch(of: show, season: 2)

        let csv = CollectionExporter.csv(for: appModel.titles)
        #expect(csv.contains("\"1-3, 5\",1-2"))

        let fresh = try await TestSupport.makeAppModel(seeded: false)
        let importer = SpreadsheetImportViewModel(appModel: fresh)
        importer.load(csv: csv)
        importer.importSelected()
        let imported = try #require(fresh.titles.first { $0.title == "Hand Show" })
        #expect(imported.kind == .tvShow)
        #expect(imported.ownedSeasons == [1, 2, 3, 5])
        #expect(imported.seasonWatchCounts == [1: 1, 2: 1])
        #expect(!imported.hasWatchedWholeShow, "No extra whole-show watch")
    }

    @Test("Season numbers in a cell: ranges, lists, and words")
    func parseSeasonCell() {
        #expect(ImportParsing.seasons("1-3, 5") == [1, 2, 3, 5])
        #expect(ImportParsing.seasons("Seasons 1–4") == [1, 2, 3, 4])
        #expect(ImportParsing.seasons("") == [])
        #expect(ImportParsing.seasonsText([5, 1, 2, 3]) == "1-3, 5")
    }
}
