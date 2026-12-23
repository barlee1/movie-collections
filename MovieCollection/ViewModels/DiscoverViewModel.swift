//
//  DiscoverViewModel.swift
//  MovieCollection
//
//  Purpose: The Discover tab's endless feed of movies and shows from TMDB:
//  trending, popular, top rated, new, or one genre, for movies, shows, or
//  both. Pages load as the user scrolls, one request at a time, with
//  duplicates dropped; an error stops paging until Retry. Without a TMDB key
//  it pages through the bundled catalog, so it's never empty. Each card's
//  quick actions (watched, review, list, shelf) go through AppViewModel.
//  Used in: DiscoverView, MoviePreviewView.
//

import Foundation
import Observation

@Observable
final class DiscoverViewModel {
    /// Which feed the chips at the top pick.
    enum Section: String, CaseIterable, Identifiable {
        case trending, popular, topRated, newReleases
        var id: String { rawValue }
        var label: String {
            switch self {
            case .trending: "Trending"
            case .popular: "Popular"
            case .topRated: "Top rated"
            case .newReleases: "New"
            }
        }
        var feed: DiscoverFeed {
            switch self {
            case .trending: .trending
            case .popular: .popular
            case .topRated: .topRated
            case .newReleases: .newReleases
            }
        }
    }

    enum Kinds: String, CaseIterable, Identifiable {
        case both, movies, shows
        var id: String { rawValue }
        var label: String {
            switch self {
            case .both: "Both"
            case .movies: "Movies"
            case .shows: "Shows"
            }
        }
        var titleKinds: [TitleKind] {
            switch self {
            case .both: [.movie, .tvShow]
            case .movies: [.movie]
            case .shows: [.tvShow]
            }
        }
    }

    /// A genre chip, with TMDB's ID for movies and for shows (they differ,
    /// and some genres only exist for one).
    struct Genre: Identifiable, Hashable {
        let name: String
        let movieID: Int?
        let showID: Int?
        var id: String { name }

        func tmdbID(for kind: TitleKind) -> Int? { kind == .tvShow ? showID : movieID }

        static let all: [Genre] = [
            Genre(name: "Action", movieID: 28, showID: 10759),
            Genre(name: "Comedy", movieID: 35, showID: 35),
            Genre(name: "Drama", movieID: 18, showID: 18),
            Genre(name: "Animation", movieID: 16, showID: 16),
            Genre(name: "Family", movieID: 10751, showID: 10751),
            Genre(name: "Sci-Fi", movieID: 878, showID: 10765),
            Genre(name: "Crime", movieID: 80, showID: 80),
            Genre(name: "Mystery", movieID: 9648, showID: 9648),
            Genre(name: "Documentary", movieID: 99, showID: 99),
            Genre(name: "Horror", movieID: 27, showID: nil),
            Genre(name: "Romance", movieID: 10749, showID: nil),
        ]

        /// Names the bundled catalog uses for the genre, for offline paging.
        var catalogNames: [String] {
            switch name {
            case "Sci-Fi": ["Science Fiction", "Sci-Fi"]
            default: [name]
            }
        }
    }

    let appModel: AppViewModel

    var section: Section = .trending { didSet { if section != oldValue { restart() } } }
    var kinds: Kinds = .both { didSet { if kinds != oldValue { restart() } } }
    /// Picking a genre shows popular titles in it instead of the section's feed.
    var genre: Genre? { didSet { if genre != oldValue { restart() } } }
    var query = ""

    private(set) var items: [Movie] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var hasMore = true
    private var nextPage = 1
    private var seen: Set<CatalogKey> = []
    /// Bumped on every restart, so a page that comes back late for an old feed is dropped.
    private var generation = 0

    /// Search results while the search field has text.
    private(set) var searchResults: [Movie] = []
    private(set) var isSearching = false

    /// Titles per page from the bundled catalog (TMDB's pages are 20).
    static let catalogPageSize = 20

    init(appModel: AppViewModel) {
        self.appModel = appModel
    }

    /// What the feed shows: search results while searching, else the feed.
    var visibleItems: [Movie] { query.trimmed.count >= 2 ? searchResults : items }

    var usesBundledCatalog: Bool { appModel.remoteCatalog == nil }

    // MARK: - Paging

    /// Starts the feed over (a chip changed, or Retry after an error).
    func restart() {
        generation += 1
        items = []
        seen = []
        nextPage = 1
        hasMore = true
        errorMessage = nil
        isLoading = false
        Task { await loadNextPage() }
    }

    /// Loads the next page, unless one is loading, the feed ended, or the
    /// last one failed (Retry clears that).
    func loadNextPage() async {
        guard !isLoading, hasMore, errorMessage == nil else { return }
        isLoading = true
        let generation = generation
        let page = nextPage
        do {
            let movies = try await fetch(page: page)
            guard generation == self.generation else { return }
            isLoading = false
            nextPage = page + 1
            let fresh = movies.filter { seen.insert($0.key).inserted }
            for movie in fresh { appModel.remember(movie) }
            items += fresh
            if movies.isEmpty { hasMore = false }
        } catch {
            guard generation == self.generation else { return }
            isLoading = false
            errorMessage = "Couldn't load more: \(error.localizedDescription)"
        }
    }

    /// Called as each card appears; loads more near the end of the list.
    func loadMoreIfNeeded(after movie: Movie) {
        guard query.trimmed.count < 2,
            let index = items.firstIndex(where: { $0.key == movie.key }),
            index >= items.count - 5
        else { return }
        Task { await loadNextPage() }
    }

    func retry() {
        errorMessage = nil
        Task { await loadNextPage() }
    }

    private func fetch(page: Int) async throws -> [Movie] {
        guard let remote = appModel.remoteCatalog else { return bundledPage(page) }
        var pages: [[Movie]] = []
        for kind in kinds.titleKinds {
            let feed: DiscoverFeed
            if let genre {
                // A genre that doesn't exist for shows (or movies) gives nothing for that kind.
                guard let id = genre.tmdbID(for: kind) else { continue }
                feed = .genre(id)
            } else {
                feed = section.feed
            }
            pages.append(try await remote.browse(feed, kind: kind, page: page))
        }
        return Self.interleave(pages)
    }

    /// One of each kind in turn, so "Both" mixes movies and shows.
    static func interleave(_ pages: [[Movie]]) -> [Movie] {
        var result: [Movie] = []
        let longest = pages.map(\.count).max() ?? 0
        for index in 0..<longest {
            for page in pages where index < page.count { result.append(page[index]) }
        }
        return result
    }

    /// A page of the bundled catalog (movies only), for when there's no TMDB key.
    private func bundledPage(_ page: Int) -> [Movie] {
        guard kinds != .shows else { return [] }
        var movies = appModel.catalog
        if let genre {
            movies = movies.filter { movie in movie.genres.contains { genre.catalogNames.contains($0) } }
        } else if section == .topRated || section == .newReleases {
            movies.sort { ($0.year ?? 0) > ($1.year ?? 0) }
        }
        let start = (page - 1) * Self.catalogPageSize
        guard start < movies.count else { return [] }
        return Array(movies[start..<min(start + Self.catalogPageSize, movies.count)])
    }

    // MARK: - Search

    func search() async {
        let text = query.trimmed
        guard text.count >= 2 else {
            searchResults = []
            return
        }
        isSearching = true
        let results = await appModel.searchMovies(text, limit: 30)
        guard query.trimmed == text else { return }
        isSearching = false
        searchResults = results.filter { kinds.titleKinds.contains($0.kind) }
    }

    // MARK: - Card state and quick actions

    /// What the user already has for a card: shown as checkmarks.
    struct CardState: Equatable {
        var isOnShelf = false
        var isWatched = false
        var isReviewed = false
        var isOnList = false
    }

    func state(for movie: Movie) -> CardState {
        let title = appModel.existingTitle(for: movie)
        let onList = appModel.lists.contains { list in list.entries.contains { $0.catalogKey == movie.key } }
        return CardState(
            isOnShelf: title?.isOnShelf == true,
            isWatched: title?.isWatched == true,
            isReviewed: title?.isReviewed == true,
            isOnList: onList)
    }

    /// The last quick Watched, so it can be undone from the banner.
    private(set) var lastWatched: (movie: Movie, watch: WatchEvent)?

    /// Marks a movie watched (date unknown), on the shelf or as a history-only title.
    @discardableResult
    func markWatched(_ movie: Movie) -> WatchEvent? {
        guard let watch = appModel.markWatched(movie) else { return nil }
        lastWatched = (movie, watch)
        return watch
    }

    /// Takes back the last quick Watched. A history-only title with nothing
    /// else on it goes too.
    func undoWatched() {
        guard let (movie, watch) = lastWatched else { return }
        lastWatched = nil
        appModel.deleteWatch(watch)
        if let title = appModel.existingTitle(for: movie), !title.isOnShelf, !appModel.hasHistory(title),
            title.listEntries.isEmpty
        {
            appModel.removeFromShelf(title, keepingHistory: false)
        }
    }

    func clearUndo() { lastWatched = nil }

    /// The user's title for a movie, created as history-only if needed (for a
    /// review, or a show's season grid).
    func historyTitle(for movie: Movie) -> OwnedTitle? {
        appModel.historyTitle(for: movie)
    }

    /// Puts a movie on the shelf with every detail, or returns the title it
    /// duplicates so the caller can offer "Add another copy".
    func addToShelf(_ movie: Movie, copy: CopyDraft) async -> AddResult {
        if let match = appModel.duplicate(of: movie) { return .duplicate(match) }
        let full = await appModel.fullDetails(for: movie)
        appModel.remember(full)
        let title = OwnedTitle(movie: full, format: copy.format, service: copy.service)
        title.physicalMedia = copy.physicalMedia
        title.ownedSeasons = copy.ownedSeasons
        guard appModel.add(title) else { return .failed }
        if copy.format.isPhysical, let location = copy.location, location !== title.storageLocation {
            appModel.move(title, to: location)
        }
        return .added(title)
    }

    enum AddResult {
        case added(OwnedTitle)
        case duplicate(DuplicateFinder.Match)
        case failed
    }
}
