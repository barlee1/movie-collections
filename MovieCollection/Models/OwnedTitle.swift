//
//  OwnedTitle.swift
//  MovieCollection
//
//  Purpose: A movie or TV show on the shelf, saved on device with SwiftData.
//  Catalog details are copied in when added, so every field stays editable
//  and hand-entered titles work the same way as catalog ones. Holds the
//  title's watch history, where a disc physically is, and its tags.
//  Used in: CollectionStore, shelf, detail, edit sheet, Tonight, profile.
//  Part of SchemaV9 (see SchemaVersions.swift); the app uses the OwnedTitle typealias.
//

import Foundation
import SwiftData

extension SchemaV9 {
    @Model
    final class OwnedTitle {
        /// The catalog Movie this came from, or nil if entered by hand.
        var catalogID: Int?
        var title: String = ""
        var kind: TitleKind = TitleKind.movie
        var genres: [String] = []
        var overview: String = ""
        var year: Int?
        /// Runtime in minutes (per episode for TV shows).
        var runtime: Int?
        /// Director for movies, creators for TV shows.
        var director: String = ""
        var cast: [String] = []
        var filmRating: FilmRating?
        var imdbID: String?

        var format: MediaFormat = MediaFormat.dvd
        /// Which kind of disc or tape a physical copy is ("DVD", "Blu-ray", "VHS", or
        /// "Other"), saved as text. Added in version 8; older physical copies are DVDs.
        /// Use `physicalMedia`.
        var physicalMediaName: String = "DVD"
        /// Where a Digital or Streaming title lives. Always nil for DVDs.
        var service: StreamingService?
        var dateAdded: Date = Date.now
        /// The user's own notes about this title, like "Signed copy" or "Watch with Dad". Added in version 7.
        var notes: String = ""

        /// A single watched date waiting to become a watch event: version 1's
        /// `lastWatched`, or the date passed to `init`. CollectionStore turns it
        /// into the first `WatchEvent` when the title is saved, then clears it.
        var legacyLastWatched: Date?

        /// The user's review. Deleting the title deletes its review too.
        @Relationship(deleteRule: .cascade, inverse: \Review.ownedTitle)
        var review: Review?

        /// Every time it's been watched. Deleting the title deletes its watches.
        @Relationship(deleteRule: .cascade, inverse: \WatchEvent.ownedTitle)
        var storedWatches: [WatchEvent]? = []
        /// `storedWatches`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var watches: [WatchEvent] {
            get { storedWatches ?? [] }
            set { storedWatches = newValue }
        }

        /// Where a DVD physically is, e.g. Shelf or Loaned out. Nil for digital and streaming.
        var storageLocation: StorageLocation?
        /// Who borrowed it, while it's Loaned out.
        var loanedTo: String?
        var loanedOn: Date?
        /// Where it goes back to when it's returned.
        var locationBeforeLoanID: UUID?
        /// When the borrower said they'd bring it back, if a date was set.
        /// A notification reminds the user that morning (see LoanReminders).
        var loanDueOn: Date?

        var storedTags: [Tag]? = []
        /// `storedTags`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var tags: [Tag] {
            get { storedTags ?? [] }
            set { storedTags = newValue }
        }

        /// Family members' ratings and "seen" marks. Deleting the title deletes these.
        @Relationship(deleteRule: .cascade, inverse: \FamilyRating.ownedTitle)
        var storedFamilyRatings: [FamilyRating]? = []
        /// `storedFamilyRatings`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var familyRatings: [FamilyRating] {
            get { storedFamilyRatings ?? [] }
            set { storedFamilyRatings = newValue }
        }

        /// TMDB's poster path, e.g. "/qJ2tW6WMUDux911r6m7haRef0WH.jpg". Empty
        /// once TMDB was asked and has no poster, so it isn't asked again.
        var posterPath: String?
        /// The user's own poster (a shrunk JPEG). Always shown instead of TMDB's.
        @Attribute(.externalStorage) var customPoster: Data?

        /// Lists this title is on. Deleting the title keeps the entries as plain movies.
        @Relationship(deleteRule: .nullify, inverse: \ListEntry.ownedTitle)
        var storedListEntries: [ListEntry]? = []
        /// `storedListEntries`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var listEntries: [ListEntry] {
            get { storedListEntries ?? [] }
            set { storedListEntries = newValue }
        }

        // MARK: Round 4 (version 9)

        /// False for titles the user has watched, rated, or listed but doesn't
        /// own or stream: they keep their history but aren't on the Shelf.
        var isOnShelf: Bool = true
        /// How many seasons a TV show has, from TMDB (refreshed when it's opened).
        var seasonCount: Int?
        /// The seasons this title's own copy covers (its first copy, kept in the
        /// fields above), e.g. [1, 2, 3]. Empty for movies and whole-show copies.
        var ownedSeasons: [Int] = []
        /// An optional name for the first copy, like "Director's Cut" or "Steelbook".
        var edition: String = ""

        /// Copies beyond the first, like a digital copy of a DVD you own. The
        /// first copy's details stay in this title's own fields (format,
        /// service, location, loan, custom values), so older data needs no
        /// changes; see `TitleCopy`.
        @Relationship(deleteRule: .cascade, inverse: \TitleCopy.ownedTitle)
        var storedCopies: [TitleCopy]? = []
        /// `storedCopies`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var extraCopies: [TitleCopy] {
            get { storedCopies ?? [] }
            set { storedCopies = newValue }
        }

        /// Values for the user's custom fields. Deleting the title deletes these.
        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.ownedTitle)
        var storedCustomValues: [CustomFieldValue]? = []
        /// `storedCustomValues`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var customValues: [CustomFieldValue] {
            get { storedCustomValues ?? [] }
            set { storedCustomValues = newValue }
        }

        init(
            catalogID: Int? = nil,
            title: String,
            kind: TitleKind = .movie,
            genres: [String] = [],
            overview: String = "",
            year: Int? = nil,
            runtime: Int? = nil,
            director: String = "",
            cast: [String] = [],
            filmRating: FilmRating? = nil,
            imdbID: String? = nil,
            posterPath: String? = nil,
            format: MediaFormat,
            service: StreamingService? = nil,
            lastWatched: Date? = nil,
            dateAdded: Date = .now
        ) {
            self.catalogID = catalogID
            self.title = title
            self.kind = kind
            self.genres = genres
            self.overview = overview
            self.year = year
            self.runtime = runtime
            self.director = director
            self.cast = cast
            self.filmRating = filmRating
            self.imdbID = imdbID
            self.posterPath = posterPath
            self.format = format
            // DVDs never have a service, whatever was passed in.
            self.service = format.needsService ? service : nil
            // Becomes the first watch event once saved (see CollectionStore.add).
            self.legacyLastWatched = lastWatched
            self.dateAdded = dateAdded
        }

        /// Creates a shelf entry by copying a catalog movie's details.
        convenience init(
            movie: Movie,
            format: MediaFormat,
            service: StreamingService? = nil,
            lastWatched: Date? = nil,
            dateAdded: Date = .now
        ) {
            self.init(
                catalogID: movie.id,
                title: movie.title,
                kind: movie.kind,
                genres: movie.genres,
                overview: movie.overview,
                year: movie.year,
                runtime: movie.runtime,
                director: movie.director,
                cast: movie.cast,
                filmRating: movie.filmRating,
                imdbID: movie.imdbID,
                posterPath: movie.posterPath,
                format: format,
                service: service,
                lastWatched: lastWatched,
                dateAdded: dateAdded
            )
            if movie.kind == .tvShow, !movie.seasons.isEmpty {
                seasonCount = movie.trackedSeasons.count
            }
        }

        // MARK: - Derived values

        var isReviewed: Bool { review != nil }
        var moods: [Mood] { Mood.moods(forGenres: genres) }
        var posterLetter: String { TitleDisplay.posterLetter(for: title) }
        var imdbURL: URL? { TitleDisplay.imdbURL(imdbID: imdbID, title: title) }
        var trailerURL: URL? { TitleDisplay.trailerURL(title: title, year: year) }

        // MARK: Watch history

        /// The user's own watches (not ones only family members were at).
        var yourWatches: [WatchEvent] { watches.filter(\.includesYou) }

        /// The user's watches, newest first. Watches with an unknown date come last.
        var sortedWatches: [WatchEvent] { yourWatches.sorted(by: WatchEvent.newestFirst) }

        /// When the user last watched it, counting only watches with a known
        /// date. Nil if they've never watched it, or only know that they did.
        var lastWatched: Date? { yourWatches.filter(\.isDateKnown).map(\.date).max() ?? legacyLastWatched }

        /// The user's newest watch with a known date, for showing it the way it
        /// was entered ("2019", "Mar 2019", or "Mar 4, 2019").
        var lastDatedWatch: WatchEvent? { sortedWatches.first(where: \.isDateKnown) }

        var watchCount: Int { max(yourWatches.count, legacyLastWatched == nil ? 0 : 1) }
        var isWatched: Bool { watchCount > 0 }

        // MARK: Format and location
        // `physicalMedia`, `formatName`, `locationLabel`, `formatSystemImage`,
        // `isLoanedOut`, and `isLoanOverdue` come from `CopyDetails` and describe
        // this title's first copy. `allCopies` and `copySummary` cover every copy.

        // MARK: Tags

        /// Tags in A to Z order.
        var sortedTags: [Tag] { tags.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    }
}

extension SchemaV9.OwnedTitle {
    /// Which TMDB movie or show this is, if it's matched to one.
    var catalogKey: CatalogKey? { catalogID.map { CatalogKey(kind: kind, id: $0) } }

    /// Whether this is the user's title for that TMDB movie or show.
    func matches(_ key: CatalogKey) -> Bool { catalogKey == key }
}

// MARK: - TV seasons

extension SchemaV9.OwnedTitle {
    var isShow: Bool { kind == .tvShow }

    /// The show's seasons, 1 through `seasonCount`, plus any the user owns or
    /// watched that TMDB didn't list (say, typed in before it knew). Empty for
    /// movies and for shows with no season information.
    var seasonNumbers: [Int] {
        guard isShow else { return [] }
        let known = seasonCount.map { $0 > 0 ? Array(1...$0) : [] } ?? []
        let extra = Set(ownedSeasons + yourWatches.compactMap(\.season)).subtracting(known)
        return known + extra.sorted()
    }

    /// How many times the user has watched each season.
    var seasonWatchCounts: [Int: Int] {
        yourWatches.reduce(into: [:]) { counts, watch in
            if let season = watch.season { counts[season, default: 0] += 1 }
        }
    }

    /// A watch with no season means the whole show (older watches, or the
    /// detail screen's Watched check).
    var hasWatchedWholeShow: Bool {
        yourWatches.contains { $0.season == nil } || legacyLastWatched != nil
    }

    /// Seasons watched out of the total, for shows with seasons. A watch of
    /// the whole show counts every season.
    var seasonProgress: (watched: Int, total: Int)? {
        let seasons = seasonNumbers
        guard !seasons.isEmpty else { return nil }
        if hasWatchedWholeShow { return (seasons.count, seasons.count) }
        let counts = seasonWatchCounts
        return (seasons.filter { counts[$0] != nil }.count, seasons.count)
    }

    /// A show with some seasons watched but not all.
    var isWatchingShow: Bool {
        guard let progress = seasonProgress else { return false }
        return progress.watched > 0 && progress.watched < progress.total
    }

    /// Watched all the way through: any watch for a movie, every season (or
    /// the whole show) for a show.
    var isFullyWatched: Bool { isWatched && !isWatchingShow }

    /// The first season not watched yet, for "Pick up where you left off".
    var nextSeason: Int? {
        guard isWatchingShow else { return nil }
        let counts = seasonWatchCounts
        return seasonNumbers.first { counts[$0] == nil }
    }

    /// The seasons owned across every copy, like "Season 3", "Seasons 1–5",
    /// "Seasons 1–3, 5", or "Complete series". Nil when none are recorded.
    var ownedSeasonsLabel: String? {
        Self.seasonsLabel(allCopies.flatMap(\.ownedSeasons), allSeasons: seasonNumbers)
    }

    /// See `ownedSeasonsLabel`.
    nonisolated static func seasonsLabel(_ seasons: [Int], allSeasons: [Int]) -> String? {
        let picked = Array(Set(seasons)).sorted()
        guard !picked.isEmpty else { return nil }
        if allSeasons.count > 1, Set(allSeasons).isSubset(of: picked) { return "Complete series" }
        if picked.count == 1 { return "Season \(picked[0])" }
        // Runs of consecutive numbers become ranges: 1, 2, 3, 5 → "1–3, 5".
        var runs: [(Int, Int)] = []
        for number in picked {
            if let last = runs.last, last.1 + 1 == number {
                runs[runs.count - 1].1 = number
            } else {
                runs.append((number, number))
            }
        }
        let text = runs.map { $0.0 == $0.1 ? "\($0.0)" : "\($0.0)–\($0.1)" }.joined(separator: ", ")
        return "Seasons \(text)"
    }
}
