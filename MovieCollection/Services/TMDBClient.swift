//
//  TMDBClient.swift
//  MovieCollection
//
//  Purpose: Live movie and TV search and details from The Movie Database (TMDB) API,
//  so the add form, cover scanner, and spreadsheet import can find any movie,
//  not just the 200 bundled ones. Also where a movie can be bought, for the
//  detail screen's "Own it instead" card. The key lives in Secrets.plist (not in git);
//  without it the app quietly uses only the bundled catalog.
//  Used in: AppViewModel.
//
//  Required credit (shown on Profile › About):
//  "This product uses the TMDB API but is not endorsed or certified by TMDB."
//  Where-to-buy data comes from JustWatch through TMDB, which must be credited
//  wherever it's shown (see AppInfo.justWatchCredit).
//

import Foundation

/// A source of movies beyond the bundled catalog. TMDBClient in the app, a fake in tests.
nonisolated protocol RemoteMovieCatalog: Sendable {
    /// Movies whose title matches the search. Results are summaries
    /// (`isSummary == true`): no director, cast, runtime, or film rating yet.
    func searchMovies(_ query: String, year: Int?) async throws -> [Movie]
    /// One movie with every detail filled in.
    func movieDetails(id: Int) async throws -> Movie
    /// Stores that sell the movie in a country (an ISO code like "US").
    /// Nil if the source doesn't know.
    func purchaseOptions(movieID: Int, region: String) async throws -> PurchaseOptions?
    /// Movies and TV shows whose title matches, as summaries, best match first.
    func searchAll(_ query: String, year: Int?) async throws -> [Movie]
    /// One TV show with every detail filled in, including its seasons.
    func tvDetails(id: Int) async throws -> Movie
    /// One page (from 1) of a Discover feed of movies or shows, as summaries.
    func browse(_ feed: DiscoverFeed, kind: TitleKind, page: Int) async throws -> [Movie]
}

/// The feeds Discover can show.
nonisolated enum DiscoverFeed: Hashable, Sendable {
    case trending
    case popular
    case topRated
    case newReleases
    /// Popular titles in one TMDB genre (the genre IDs differ for movies and shows).
    case genre(Int)
}

extension RemoteMovieCatalog {
    /// Catalogs without where-to-buy data (like test fakes) don't know.
    func purchaseOptions(movieID: Int, region: String) async throws -> PurchaseOptions? { nil }
    /// Catalogs without TV (like older test fakes) search movies only.
    func searchAll(_ query: String, year: Int?) async throws -> [Movie] { try await searchMovies(query, year: year) }
    func tvDetails(id: Int) async throws -> Movie { throw URLError(.unsupportedURL) }
    /// Catalogs without feeds (like test fakes) have none; Discover falls back
    /// to the bundled catalog.
    func browse(_ feed: DiscoverFeed, kind: TitleKind, page: Int) async throws -> [Movie] {
        throw URLError(.unsupportedURL)
    }

    /// Full details for a movie or a show.
    func details(for key: CatalogKey) async throws -> Movie {
        switch key.kind {
        case .movie: try await movieDetails(id: key.id)
        case .tvShow: try await tvDetails(id: key.id)
        }
    }
}

nonisolated struct TMDBClient: RemoteMovieCatalog {

    enum Credential: Sendable, Equatable {
        /// The long "API Read Access Token", sent as a bearer token.
        case readAccessToken(String)
        /// The short v3 "API Key", sent as a query parameter.
        case apiKey(String)
    }

    enum TMDBError: LocalizedError {
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .badResponse(let status): "The movie database didn't respond (error \(status))."
            }
        }
    }

    let credential: Credential
    private let session: URLSession
    private static let baseURL = URL(string: "https://api.themoviedb.org/3/")!

    init(credential: Credential, session: URLSession = .shared) {
        self.credential = credential
        self.session = session
    }

    /// A client using the key in Secrets.plist, or nil if there isn't one.
    /// Secrets.plist holds `TMDBReadAccessToken` (preferred) or `TMDBAPIKey`.
    /// Without a token there, the `TMDB_READ_ACCESS_TOKEN` environment variable
    /// (set in a personal Xcode scheme) works too. Placeholder values like
    /// "YOUR_TMDB_READ_ACCESS_TOKEN" count as no key.
    static func fromBundle(_ bundle: Bundle = .main, environment: [String: String] = ProcessInfo.processInfo.environment)
        -> TMDBClient?
    {
        var plist: [String: Any] = [:]
        if let url = bundle.url(forResource: "Secrets", withExtension: "plist"),
            let data = try? Data(contentsOf: url),
            let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        {
            plist = values
        }
        if let token = realValue(plist["TMDBReadAccessToken"] as? String) ?? realValue(environment["TMDB_READ_ACCESS_TOKEN"]) {
            return TMDBClient(credential: .readAccessToken(token))
        }
        if let key = realValue(plist["TMDBAPIKey"] as? String) ?? realValue(environment["TMDB_API_KEY"]) {
            return TMDBClient(credential: .apiKey(key))
        }
        return nil
    }

    /// The trimmed value, or nil when it's empty or still a "YOUR_…" placeholder.
    static func realValue(_ value: String?) -> String? {
        guard let value = value?.trimmed, !value.isEmpty, !value.hasPrefix("YOUR_") else { return nil }
        return value
    }

    // MARK: - Requests

    func searchMovies(_ query: String, year: Int?) async throws -> [Movie] {
        var items = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "language", value: "en-US"),
        ]
        if let year { items.append(URLQueryItem(name: "year", value: String(year))) }
        let data = try await get("search/movie", items)
        return try Self.parseSearch(data)
    }

    func movieDetails(id: Int) async throws -> Movie {
        let data = try await get(
            "movie/\(id)",
            [
                URLQueryItem(name: "append_to_response", value: "credits,release_dates"),
                URLQueryItem(name: "language", value: "en-US"),
            ])
        return try Self.parseDetails(data)
    }

    /// Movies and shows in one search. People in the results are dropped.
    func searchAll(_ query: String, year: Int?) async throws -> [Movie] {
        let data = try await get(
            "search/multi",
            [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "include_adult", value: "false"),
                URLQueryItem(name: "language", value: "en-US"),
            ])
        let results = try Self.parseMultiSearch(data)
        // /search/multi has no year filter; a matching year goes first.
        guard let year else { return results }
        return results.filter { $0.year == year } + results.filter { $0.year != year }
    }

    func tvDetails(id: Int) async throws -> Movie {
        let data = try await get(
            "tv/\(id)",
            [
                URLQueryItem(name: "append_to_response", value: "aggregate_credits,content_ratings,external_ids"),
                URLQueryItem(name: "language", value: "en-US"),
            ])
        return try Self.parseTVDetails(data)
    }

    func browse(_ feed: DiscoverFeed, kind: TitleKind, page: Int) async throws -> [Movie] {
        let type = kind == .tvShow ? "tv" : "movie"
        var items = [URLQueryItem(name: "language", value: "en-US"), URLQueryItem(name: "page", value: String(page))]
        let path: String
        switch feed {
        case .trending: path = "trending/\(type)/week"
        case .popular: path = "\(type)/popular"
        case .topRated: path = "\(type)/top_rated"
        case .newReleases: path = kind == .tvShow ? "tv/on_the_air" : "movie/now_playing"
        case .genre(let id):
            path = "discover/\(type)"
            items += [
                URLQueryItem(name: "with_genres", value: String(id)),
                URLQueryItem(name: "sort_by", value: "popularity.desc"),
                URLQueryItem(name: "include_adult", value: "false"),
            ]
        }
        return try Self.parseBrowse(try await get(path, items), kind: kind)
    }

    func purchaseOptions(movieID: Int, region: String) async throws -> PurchaseOptions? {
        let data = try await get("movie/\(movieID)/watch/providers", [])
        return try Self.parsePurchaseOptions(data, region: region)
    }

    /// Builds the request for a TMDB path. Separate from `get` so tests can check it.
    func request(_ path: String, _ queryItems: [URLQueryItem]) -> URLRequest {
        var components = URLComponents(url: Self.baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        var items = queryItems
        if case .apiKey(let key) = credential {
            items.append(URLQueryItem(name: "api_key", value: key))
        }
        components?.queryItems = items
        var request = URLRequest(url: components?.url ?? Self.baseURL)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if case .readAccessToken(let token) = credential {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 15
        return request
    }

    private func get(_ path: String, _ queryItems: [URLQueryItem]) async throws -> Data {
        let (data, response) = try await session.data(for: request(path, queryItems))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw TMDBError.badResponse(status) }
        return data
    }

    // MARK: - Parsing

    private struct SearchResponse: Decodable {
        struct Result: Decodable {
            let id: Int
            let title: String
            let overview: String?
            let releaseDate: String?
            let genreIds: [Int]?
            let posterPath: String?
        }
        let results: [Result]
    }

    private struct DetailsResponse: Decodable {
        struct Genre: Decodable { let name: String }
        struct Credits: Decodable {
            struct Cast: Decodable { let name: String; let order: Int? }
            struct Crew: Decodable { let name: String; let job: String? }
            let cast: [Cast]
            let crew: [Crew]
        }
        struct ReleaseDates: Decodable {
            struct Country: Decodable {
                struct Release: Decodable { let certification: String?; let type: Int? }
                let iso31661: String
                let releaseDates: [Release]
            }
            let results: [Country]
        }
        let id: Int
        let imdbId: String?
        let title: String
        let overview: String?
        let releaseDate: String?
        let runtime: Int?
        let genres: [Genre]?
        let credits: Credits?
        let releaseDates: ReleaseDates?
        let posterPath: String?
    }

    private struct MultiSearchResponse: Decodable {
        struct Result: Decodable {
            let id: Int
            let mediaType: String?
            let title: String?
            let name: String?
            let overview: String?
            let releaseDate: String?
            let firstAirDate: String?
            let genreIds: [Int]?
            let posterPath: String?
        }
        let results: [Result]
    }

    private struct TVDetailsResponse: Decodable {
        struct Genre: Decodable { let name: String }
        struct Creator: Decodable { let name: String }
        struct Season: Decodable {
            let seasonNumber: Int
            let name: String?
            let airDate: String?
            let episodeCount: Int?
            let posterPath: String?
        }
        struct Credits: Decodable {
            struct Cast: Decodable { let name: String; let order: Int? }
            let cast: [Cast]
        }
        struct ContentRatings: Decodable {
            struct Rating: Decodable { let iso31661: String; let rating: String? }
            let results: [Rating]
        }
        struct ExternalIDs: Decodable { let imdbId: String? }
        let id: Int
        let name: String
        let overview: String?
        let firstAirDate: String?
        let episodeRunTime: [Int]?
        let genres: [Genre]?
        let createdBy: [Creator]?
        let seasons: [Season]?
        let aggregateCredits: Credits?
        let contentRatings: ContentRatings?
        let externalIds: ExternalIDs?
        let posterPath: String?
    }

    private struct ProvidersResponse: Decodable {
        struct Country: Decodable {
            struct Provider: Decodable {
                let providerId: Int
                let providerName: String
                let displayPriority: Int?
            }
            let link: String?
            let buy: [Provider]?
        }
        let results: [String: Country]
    }

    /// TMDB's JSON uses snake_case keys like `release_date`.
    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    /// How many cast members to keep, matching the bundled catalog.
    static let castLimit = 5

    static func parseSearch(_ data: Data) throws -> [Movie] {
        try decoder.decode(SearchResponse.self, from: data).results.map { result in
            Movie(
                id: result.id,
                imdbID: nil,
                title: result.title,
                genres: (result.genreIds ?? []).compactMap { genreNames[$0] },
                overview: result.overview ?? "",
                year: year(from: result.releaseDate),
                runtime: nil,
                director: "",
                cast: [],
                filmRating: nil,
                isSummary: true,
                posterPath: result.posterPath
            )
        }
    }

    static func parseDetails(_ data: Data) throws -> Movie {
        let details = try decoder.decode(DetailsResponse.self, from: data)
        let credits = details.credits
        let directors = (credits?.crew ?? []).filter { $0.job == "Director" }.map(\.name)
        let cast = (credits?.cast ?? [])
            .sorted { ($0.order ?? .max) < ($1.order ?? .max) }
            .prefix(castLimit)
            .map(\.name)
        return Movie(
            id: details.id,
            imdbID: details.imdbId.flatMap { $0.isEmpty ? nil : $0 },
            title: details.title,
            genres: (details.genres ?? []).map(\.name),
            overview: details.overview ?? "",
            year: year(from: details.releaseDate),
            runtime: details.runtime.flatMap { $0 > 0 ? $0 : nil },
            director: directors.joined(separator: ", "),
            cast: Array(cast),
            filmRating: usCertification(details.releaseDates),
            posterPath: details.posterPath
        )
    }

    /// Movie and TV results from /search/multi, as summaries. People are dropped.
    static func parseMultiSearch(_ data: Data) throws -> [Movie] {
        try decoder.decode(MultiSearchResponse.self, from: data).results.compactMap { result in
            let kind: TitleKind
            switch result.mediaType {
            case "movie": kind = .movie
            case "tv": kind = .tvShow
            default: return nil
            }
            guard let title = (kind == .movie ? result.title : result.name) ?? result.title ?? result.name else { return nil }
            let names = kind == .movie ? genreNames : tvGenreNames
            return Movie(
                id: result.id,
                imdbID: nil,
                title: title,
                genres: (result.genreIds ?? []).compactMap { names[$0] },
                overview: result.overview ?? "",
                year: year(from: kind == .movie ? result.releaseDate : result.firstAirDate),
                runtime: nil,
                director: "",
                cast: [],
                filmRating: nil,
                isSummary: true,
                posterPath: result.posterPath,
                kind: kind
            )
        }
    }

    /// A page of a movie or TV feed (trending, popular, a genre). The results
    /// don't say their kind, so it's given.
    static func parseBrowse(_ data: Data, kind: TitleKind) throws -> [Movie] {
        try decoder.decode(MultiSearchResponse.self, from: data).results.compactMap { result in
            guard let title = (kind == .movie ? result.title : result.name) ?? result.title ?? result.name else { return nil }
            let names = kind == .movie ? genreNames : tvGenreNames
            return Movie(
                id: result.id, imdbID: nil, title: title,
                genres: (result.genreIds ?? []).compactMap { names[$0] },
                overview: result.overview ?? "",
                year: year(from: kind == .movie ? result.releaseDate : result.firstAirDate),
                runtime: nil, director: "", cast: [], filmRating: nil, isSummary: true,
                posterPath: result.posterPath, kind: kind)
        }
    }

    /// A show's details: creators stand in for the director, the first air
    /// year for the year, and the usual episode length for the runtime.
    static func parseTVDetails(_ data: Data) throws -> Movie {
        let details = try decoder.decode(TVDetailsResponse.self, from: data)
        let cast = (details.aggregateCredits?.cast ?? [])
            .sorted { ($0.order ?? .max) < ($1.order ?? .max) }
            .prefix(castLimit)
            .map(\.name)
        let rating = details.contentRatings?.results.first { $0.iso31661 == "US" }?.rating
        let seasons = (details.seasons ?? []).map { season in
            SeasonInfo(
                number: season.seasonNumber,
                name: season.name ?? "Season \(season.seasonNumber)",
                airYear: year(from: season.airDate),
                episodeCount: season.episodeCount,
                posterPath: season.posterPath)
        }
        return Movie(
            id: details.id,
            imdbID: details.externalIds?.imdbId.flatMap { $0.isEmpty ? nil : $0 },
            title: details.name,
            genres: (details.genres ?? []).map(\.name),
            overview: details.overview ?? "",
            year: year(from: details.firstAirDate),
            runtime: details.episodeRunTime?.first { $0 > 0 },
            director: (details.createdBy ?? []).map(\.name).joined(separator: ", "),
            cast: Array(cast),
            filmRating: rating.flatMap { FilmRating(rawValue: $0.trimmed.uppercased()) },
            posterPath: details.posterPath,
            kind: .tvShow,
            seasons: seasons
        )
    }

    /// Where the movie is sold in one country. A country with no listing at
    /// all means it isn't sold or streamed there, so it can't be bought.
    static func parsePurchaseOptions(_ data: Data, region: String) throws -> PurchaseOptions {
        let country = try decoder.decode(ProvidersResponse.self, from: data).results[region.uppercased()]
        let stores = (country?.buy ?? [])
            .sorted { ($0.displayPriority ?? .max) < ($1.displayPriority ?? .max) }
            .map { PurchaseOptions.Store(id: $0.providerId, name: $0.providerName) }
        return PurchaseOptions(stores: stores, region: region.uppercased(), watchPageURL: country?.link.flatMap(URL.init(string:)))
    }

    /// The US rating, preferring the theatrical release (type 3) over others.
    private static func usCertification(_ releaseDates: DetailsResponse.ReleaseDates?) -> FilmRating? {
        guard let us = releaseDates?.results.first(where: { $0.iso31661 == "US" }) else { return nil }
        let rated = us.releaseDates.filter { !($0.certification ?? "").trimmed.isEmpty }
        let best = rated.first { $0.type == 3 } ?? rated.first
        return best?.certification.flatMap { FilmRating(rawValue: $0.trimmed.uppercased()) }
    }

    /// The year from a "yyyy-MM-dd" date.
    private static func year(from date: String?) -> Int? {
        date.flatMap { Int($0.prefix(4)) }
    }

    /// TMDB's TV genre IDs, which differ from the movie ones in places.
    static let tvGenreNames: [Int: String] = [
        10759: "Action & Adventure", 16: "Animation", 35: "Comedy", 80: "Crime", 99: "Documentary",
        18: "Drama", 10751: "Family", 10762: "Kids", 9648: "Mystery", 10763: "News", 10764: "Reality",
        10765: "Sci-Fi & Fantasy", 10766: "Soap", 10767: "Talk", 10768: "War & Politics", 37: "Western",
    ]

    /// TMDB's movie genre IDs, used to name genres in search results.
    static let genreNames: [Int: String] = [
        28: "Action", 12: "Adventure", 16: "Animation", 35: "Comedy", 80: "Crime",
        99: "Documentary", 18: "Drama", 10751: "Family", 14: "Fantasy", 36: "History",
        27: "Horror", 10402: "Music", 9648: "Mystery", 10749: "Romance",
        878: "Science Fiction", 10770: "TV Movie", 53: "Thriller", 10752: "War", 37: "Western",
    ]
}
