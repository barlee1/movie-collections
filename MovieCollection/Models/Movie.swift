//
//  Movie.swift
//  MovieCollection
//
//  Purpose: A read-only film or TV show from the bundled catalog
//  (movies_200.csv) or the TMDB API. Saved copies on the shelf are OwnedTitle; a Movie is what the
//  add form can autofill from.
//  Used in: MovieCatalogService, ShelfSeeder, the "Type it in" form.
//

import Foundation

nonisolated struct Movie: Identifiable, Hashable, Sendable {
    /// The Movie Database (TMDB) ID from the dataset.
    let id: Int
    let imdbID: String?
    let title: String
    let genres: [String]
    let overview: String
    let year: Int?
    /// Runtime in minutes.
    let runtime: Int?
    let director: String
    /// Top-billed cast, in billing order.
    let cast: [String]
    let filmRating: FilmRating?
    /// True for TMDB search results, which don't include director, cast,
    /// runtime, or film rating until their details are fetched.
    var isSummary = false
    /// TMDB's poster path, e.g. "/abc.jpg". Nil for the bundled catalog,
    /// which is filled in from TMDB once a key is set.
    var posterPath: String? = nil
    /// A movie or a TV show. TMDB numbers them separately, so the same `id`
    /// can be both; use `key` to tell them apart. For a show, `director`
    /// holds its creators and `year` the year it first aired.
    var kind: TitleKind = .movie
    /// A show's seasons from TMDB, in order. Empty for movies and summaries.
    var seasons: [SeasonInfo] = []

    /// Which TMDB title this is: kind plus ID.
    var key: CatalogKey { CatalogKey(kind: kind, id: id) }

    /// The seasons that count for tracking: specials (season 0) are left
    /// out unless the show has nothing else.
    var trackedSeasons: [SeasonInfo] { SeasonInfo.tracked(seasons) }

    /// "TV" for shows, so search results that mix both can tell them apart.
    var kindTag: String? { kind == .tvShow ? "TV" : nil }

    /// A search result's second line: "TV · 2008", "2010 · PG-13 · Christopher Nolan".
    var resultDetail: String {
        [kindTag, year.map(String.init), filmRating?.label, director]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var moods: [Mood] { Mood.moods(forGenres: genres) }
    var posterLetter: String { TitleDisplay.posterLetter(for: title) }
    var imdbURL: URL? { TitleDisplay.imdbURL(imdbID: imdbID, title: title) }
    var trailerURL: URL? { TitleDisplay.trailerURL(title: title, year: year) }
}

// MARK: - Catalog keys and seasons

/// A TMDB title: movie 1399 and TV show 1399 are different titles, so the
/// kind always travels with the ID.
nonisolated struct CatalogKey: Hashable, Codable, Sendable {
    var kind: TitleKind
    var id: Int

    static func movie(_ id: Int) -> CatalogKey { CatalogKey(kind: .movie, id: id) }
    static func tvShow(_ id: Int) -> CatalogKey { CatalogKey(kind: .tvShow, id: id) }
}

/// One season of a TV show, from TMDB.
nonisolated struct SeasonInfo: Hashable, Codable, Sendable, Identifiable {
    /// 1, 2, 3…; 0 is TMDB's "Specials".
    var number: Int
    var name: String
    var airYear: Int?
    var episodeCount: Int?
    var posterPath: String?

    var id: Int { number }

    /// Specials are left out unless they're all the show has.
    static func tracked(_ seasons: [SeasonInfo]) -> [SeasonInfo] {
        let regular = seasons.filter { $0.number > 0 }
        return (regular.isEmpty ? seasons : regular).sorted { $0.number < $1.number }
    }
}

// MARK: - Shared display helpers

/// Small formatting helpers shared by Movie and OwnedTitle.
nonisolated enum TitleDisplay {
    /// Leading words skipped when choosing the placeholder letter,
    /// so "The Matrix" shows "M" rather than "T".
    private static let articles = ["the ", "a ", "an "]

    /// The title without a leading "The", "A", or "An", for A–Z sorting,
    /// so "The Matrix" sorts under M.
    static func sortKey(for title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        if let article = articles.first(where: { trimmed.lowercased().hasPrefix($0) }),
            trimmed.count > article.count
        {
            return String(trimmed.dropFirst(article.count))
        }
        return trimmed
    }

    /// The single letter shown on a title's placeholder poster.
    static func posterLetter(for title: String) -> String {
        guard let first = sortKey(for: title).first(where: { $0.isLetter || $0.isNumber }) else { return "?" }
        return String(first).uppercased()
    }

    /// Runtime as "1h 39m", "45m", or "2h".
    static func runtimeText(minutes: Int) -> String {
        let hours = minutes / 60
        let remainder = minutes % 60
        switch (hours, remainder) {
        case (0, _): return "\(remainder)m"
        case (_, 0): return "\(hours)h"
        default: return "\(hours)h \(remainder)m"
        }
    }

    /// A direct IMDb page when the ID is known, otherwise an IMDb title search.
    static func imdbURL(imdbID: String?, title: String) -> URL? {
        if let imdbID, !imdbID.isEmpty {
            return URL(string: "https://www.imdb.com/title/\(imdbID)/")
        }
        var components = URLComponents(string: "https://www.imdb.com/find/")
        components?.queryItems = [URLQueryItem(name: "q", value: title)]
        return components?.url
    }

    /// A YouTube search for the official trailer, e.g. "Up 2009 official trailer".
    /// Works for any title, including hand-entered ones, and opens in the
    /// YouTube app when it's installed (YouTube links are universal links).
    static func trailerURL(title: String, year: Int?) -> URL? {
        let query = [title, year.map(String.init), "official trailer"].compactMap { $0 }.joined(separator: " ")
        var components = URLComponents(string: "https://www.youtube.com/results")
        components?.queryItems = [URLQueryItem(name: "search_query", value: query)]
        return components?.url
    }
}
