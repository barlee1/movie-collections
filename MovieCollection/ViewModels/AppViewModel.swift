//
//  AppViewModel.swift
//  MovieCollection
//
//  Purpose: App-wide state shared by every screen: the movie catalog, the
//  shelf, and the user's profile. Loads the catalog at launch, searches TMDB
//  for movies beyond it, and is the one path screens use to change saved
//  data, so every screen sees changes immediately.
//  Used in: MovieCollectionApp (injected into the environment), screen ViewModels.
//

import CoreData
import Foundation
import Observation
import SwiftData

@Observable
final class AppViewModel {

    enum LoadState: Equatable {
        case loading
        case ready
        case failed(String)
    }

    /// The bundled movies: always available, even offline.
    private(set) var catalog: [Movie] = []
    private(set) var loadState: LoadState = .loading
    /// Every title on the shelf, sorted by title. This is what the Shelf,
    /// Tonight, Browse, the export, and the profile stats use.
    private(set) var titles: [OwnedTitle] = []
    /// Every title, sorted by title: the shelf plus titles the user has
    /// watched, reviewed, or rated without owning (`isOnShelf == false`).
    private(set) var everyTitle: [OwnedTitle] = []
    /// The user's tags, A to Z.
    private(set) var tags: [Tag] = []
    /// Places a disc can be, in the user's order. Shelf and Loaned out are always here.
    private(set) var locations: [StorageLocation] = []
    /// The people the user watches with, in the user's order. At most `FamilyMember.limit`.
    private(set) var familyMembers: [FamilyMember] = []
    /// The user's lists, in their order. Starts with "Want to watch". (Watched
    /// and Reviewed are automatic; see `watchedTitles` and `reviewedTitles`.)
    private(set) var lists: [MovieList] = []
    /// Things the user tracks across every title, in their order.
    private(set) var customFields: [CustomField] = []
    /// Set when saving fails; ContentView shows it in an alert.
    var errorMessage: String?
    /// Goes up every time the shelf reloads after a change, so Social knows
    /// to republish what the user shares.
    private(set) var shelfRevision = 0

    let store: CollectionStore

    /// The user's saved profile, or nil until onboarding is finished.
    private(set) var profile: UserProfile?

    /// Movies from TMDB this session (search summaries, replaced by full
    /// details once fetched), by ID, so routes and repeat lookups don't
    /// need the network again.
    private(set) var fetchedMovies: [CatalogKey: Movie] = [:]

    /// Where-to-buy results this session, by "movieID-region", so revisiting
    /// a detail screen doesn't need the network again.
    @ObservationIgnored private var purchaseOptionsCache: [String: PurchaseOptions] = [:]

    @ObservationIgnored private let catalogService: MovieCatalogService
    @ObservationIgnored let remoteCatalog: (any RemoteMovieCatalog)?
    @ObservationIgnored private let settings: UserDefaults
    /// Due-back notifications for loaned discs, kept in sync with the shelf.
    @ObservationIgnored let loanReminders: any LoanReminderScheduling
    /// Turns case barcodes into product names. Nil turns barcode lookups off (UI tests).
    @ObservationIgnored let barcodeLookup: (any BarcodeLookingUp)?
    /// How the Shelf is ordered, remembered between launches.
    var shelfSortOrder: ShelfSortOrder {
        didSet { settings.set(shelfSortOrder.rawValue, forKey: Self.shelfSortKey) }
    }
    static let shelfSortKey = "shelfSortOrder"
    /// A number or date custom field the Shelf is sorted by instead, if picked (by `CustomField.id`).
    var shelfSortFieldID: UUID? {
        didSet { settings.set(shelfSortFieldID?.uuidString, forKey: Self.shelfSortFieldKey) }
    }
    static let shelfSortFieldKey = "shelfSortFieldID"
    /// The old "Suggest film ratings from ages" setting, removed in round 4;
    /// cleared on launch so it doesn't linger.
    static let legacyAgeSuggestionsKey = "suggestsRatingsFromAges"
    /// Whether the user's own profile is listed with their family members.
    var includesYouInFamily: Bool {
        didSet { settings.set(includesYouInFamily, forKey: Self.includesYouKey) }
    }
    static let includesYouKey = "includesYouInFamily"
    /// Whether Streaming titles show the "Own it instead" card.
    var showsOwnItSuggestions: Bool {
        didSet { settings.set(showsOwnItSuggestions, forKey: Self.ownItKey) }
    }
    static let ownItKey = "showsOwnItSuggestions"
    /// Set once the starter lists were made, so deleting them doesn't bring them back.
    static let starterListsKey = "addedStarterLists"
    /// Set once the old "Watched" list was turned into watches (round 4).
    static let movedWatchedListKey = "movedWatchedList"

    /// Listens for changes from the user's other devices (see `watchForICloudChanges`).
    @ObservationIgnored private var iCloudChangesTask: Task<Void, Never>?
    /// When changes last came in from iCloud this session, for Settings › Data.
    private(set) var lastICloudSync: Date?
    /// Whether the shelf syncs with the user's private iCloud database.
    var syncsWithICloud: Bool { store.syncsWithICloud }

    /// Adds the sample shelf once the catalog loads. For previews and UI tests.
    @ObservationIgnored var loadsSampleShelfOnStart = false

    static let profileKey = "userProfile"
    /// Where subscriptions were saved before profiles existed. Read once to
    /// prefill onboarding for anyone upgrading from an early build.
    static let legacySubscriptionsKey = "ellaSubscriptions"

    /// - Parameters:
    ///   - remoteCatalog: Live movie search (TMDB). Nil uses only the bundled catalog.
    ///   - settings: Where the profile and small preferences are saved.
    init(
        store: CollectionStore,
        catalogService: MovieCatalogService = MovieCatalogService(),
        remoteCatalog: (any RemoteMovieCatalog)? = nil,
        settings: UserDefaults = .standard,
        loanReminders: any LoanReminderScheduling = NoLoanReminders(),
        barcodeLookup: (any BarcodeLookingUp)? = nil
    ) {
        self.loanReminders = loanReminders
        self.barcodeLookup = barcodeLookup
        self.store = store
        self.catalogService = catalogService
        self.remoteCatalog = remoteCatalog
        self.settings = settings
        shelfSortOrder = settings.string(forKey: Self.shelfSortKey).flatMap(ShelfSortOrder.init(rawValue:)) ?? .aToZ
        shelfSortFieldID = settings.string(forKey: Self.shelfSortFieldKey).flatMap(UUID.init(uuidString:))
        settings.removeObject(forKey: Self.legacyAgeSuggestionsKey)
        includesYouInFamily = settings.object(forKey: Self.includesYouKey) as? Bool ?? true
        showsOwnItSuggestions = settings.object(forKey: Self.ownItKey) as? Bool ?? true
        if let data = settings.data(forKey: Self.profileKey) {
            profile = try? JSONDecoder().decode(UserProfile.self, from: data)
        }
    }

    // MARK: - Profile

    /// True until the user signs in. Guests can use the shelf, Add, Tonight,
    /// and Reviews; Profile and Friends show the sign-in page instead.
    var isGuest: Bool { profile?.isGuest ?? true }

    /// The streaming services the user pays for, in the app's usual service order.
    var subscriptions: [StreamingService] { profile?.subscriptions ?? [] }

    /// Services to preselect in profile setup: ones saved by an early build if
    /// there are any, otherwise whatever is chosen now.
    var suggestedSubscriptions: [StreamingService] {
        let legacy = (settings.stringArray(forKey: Self.legacySubscriptionsKey) ?? []).compactMap(StreamingService.init(rawValue:))
        return legacy.isEmpty ? subscriptions : legacy
    }

    /// Replaces the whole profile. Used for the guest, the sample user, and tests.
    func setProfile(_ newProfile: UserProfile) {
        saveProfile(newProfile)
    }

    /// Signs the guest in with their own profile. Everything they added before
    /// signing in stays; the sample titles stay too unless they ask to remove them.
    func finishSetup(with newProfile: UserProfile, keepingSampleShelf: Bool) {
        var ownProfile = newProfile
        ownProfile.isGuest = false
        saveProfile(ownProfile)
        if !keepingSampleShelf { removeSampleShelf() }
    }

    /// Replaces the user's name and photo. Subscriptions are kept as they are.
    func updateProfile(_ edited: UserProfile) {
        guard var updated = profile, !edited.name.trimmed.isEmpty else { return }
        updated.name = edited.name
        updated.photoData = edited.photoData
        updated.photoAssetName = edited.photoAssetName
        saveProfile(updated)
    }

    /// Replaces the user's subscriptions and saves them, in the app's usual service order.
    func setSubscriptions(_ services: Set<StreamingService>) {
        guard var updated = profile else { return }
        updated.subscriptions = StreamingService.allCases.filter(services.contains)
        saveProfile(updated)
    }

    private func saveProfile(_ newProfile: UserProfile) {
        var cleaned = newProfile
        cleaned.name = newProfile.name.trimmed
        cleaned.subscriptions = StreamingService.allCases.filter(newProfile.subscriptions.contains)
        profile = cleaned
        do {
            settings.set(try JSONEncoder().encode(cleaned), forKey: Self.profileKey)
        } catch {
            errorMessage = "Couldn't save your profile: \(error.localizedDescription)"
        }
    }

    // MARK: - Sample shelf

    /// Whether all 30 sample titles are already on the shelf.
    var isSampleShelfLoaded: Bool { ShelfSeeder.isSampleShelfLoaded(in: titles) }

    /// Adds the sample titles that aren't on the shelf yet. Returns how many were added.
    @discardableResult
    func loadSampleShelf() -> Int {
        var added = 0
        _ = perform("load the sample shelf") {
            added = try ShelfSeeder.addSampleShelf(to: store, catalog: catalog)
        }
        return added
    }

    /// Whether any sample title is still on the shelf.
    var hasSampleTitles: Bool { ShelfSeeder.hasSampleTitles(in: titles) }

    /// Removes the sample titles, keeping anything the user added. Returns how many were removed.
    @discardableResult
    func removeSampleShelf() -> Int {
        var removed = 0
        _ = perform("remove the sample shelf") {
            removed = try ShelfSeeder.removeSampleShelf(from: store)
        }
        return removed
    }

    // MARK: - Deleting everything

    /// Removes every title, review, and family member, signs out to a fresh guest, and resets
    /// preferences, like a first launch. Returns false if the shelf couldn't be cleared.
    @discardableResult
    func deleteAllData() -> Bool {
        let cleared = perform("delete your data") {
            try store.deleteAllData()
        }
        guard cleared else { return false }
        settings.removeObject(forKey: Self.legacySubscriptionsKey)
        // A fresh start gets the starter lists again.
        _ = perform("add the starter lists") { try store.addStarterLists() }
        shelfSortOrder = .aToZ
        shelfSortFieldID = nil
        includesYouInFamily = true
        showsOwnItSuggestions = true
        saveProfile(.guest)
        return true
    }

    // MARK: - Launch

    /// Loads the catalog and the saved shelf. Safe to call more than once.
    /// On the very first launch the user becomes a guest with an empty
    /// shelf, so they can try the app with their own movies before signing in.
    func start() async {
        guard loadState != .ready else { return }
        loadState = .loading
        do {
            catalog = try await catalogService.loadMovies()
            if profile == nil {
                saveProfile(.guest)
            }
            if loadsSampleShelfOnStart {
                try ShelfSeeder.addSampleShelf(to: store, catalog: catalog)
            }
            // Version 1 shelves: last-watched dates become watch history, DVDs go on the Shelf.
            try store.upgradeLegacyData()
            if !settings.bool(forKey: Self.starterListsKey) {
                try store.addStarterLists()
                settings.set(true, forKey: Self.starterListsKey)
            }
            if !settings.bool(forKey: Self.movedWatchedListKey) {
                try store.moveWatchedListToWatches()
                settings.set(true, forKey: Self.movedWatchedListKey)
            }
            // Another device's starter lists or tags may have synced in.
            try store.mergeDuplicates()
            try reloadShelf()
            loadState = .ready
            if store.syncsWithICloud { watchForICloudChanges() }
        } catch {
            loadState = .failed(error.localizedDescription)
        }
    }

    /// Changes synced in from the user's other devices: tidy up duplicates and
    /// refresh every screen. Changes come in bursts, so wait a moment first.
    private func watchForICloudChanges() {
        guard iCloudChangesTask == nil else { return }
        iCloudChangesTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSPersistentStoreRemoteChange) {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                _ = try? self.store.mergeDuplicates()
                try? self.reloadShelf()
                self.lastICloudSync = .now
            }
        }
    }

    private func reloadShelf() throws {
        everyTitle = try store.allTitles()
        titles = everyTitle.filter(\.isOnShelf)
        // Loans, returns, deleted titles, and deleting everything all land here.
        let loans = LoanReminder.reminders(for: titles)
        let reminders = loanReminders
        Task { await reminders.sync(loans) }
        tags = try store.allTags()
        locations = try store.allLocations()
        familyMembers = try store.allFamilyMembers()
        lists = try store.allLists()
        customFields = try store.allCustomFields()
        shelfRevision += 1
    }

    // MARK: - Derived shelf values

    /// Titles watched at least once.
    var watchedCount: Int { titles.filter(\.isWatched).count }

    var movieCount: Int { titles.filter { $0.kind == .movie }.count }
    var tvShowCount: Int { titles.filter { $0.kind == .tvShow }.count }

    /// Reviewed titles, on the shelf or not, newest review first.
    var reviewedTitles: [OwnedTitle] {
        everyTitle
            .filter(\.isReviewed)
            .sorted { ($0.review?.date ?? .distantPast) > ($1.review?.date ?? .distantPast) }
    }

    /// Looks up a title (on the shelf or not) by ID. Returns nil once it has been removed.
    func title(with id: PersistentIdentifier) -> OwnedTitle? {
        everyTitle.first { $0.persistentModelID == id }
    }

    /// Titles the user has watched, on the shelf or not, most recently
    /// watched first (unknown dates after known ones). The automatic
    /// "Watched" list.
    var watchedTitles: [OwnedTitle] {
        everyTitle.filter(\.isWatched).sorted { first, second in
            let firstWatch = first.sortedWatches.first
            let secondWatch = second.sortedWatches.first
            switch (firstWatch, secondWatch) {
            case let (a?, b?): return WatchEvent.newestFirst(a, b)
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return (first.lastWatched ?? .distantPast) > (second.lastWatched ?? .distantPast)
            }
        }
    }

    /// The user's title for a movie, on the shelf or only in their history.
    func existingTitle(for movie: Movie) -> OwnedTitle? {
        everyTitle.first { $0.matches(movie.key) }
    }

    /// Whether a catalog movie or show is already on the shelf.
    func isOnShelf(catalogID: Int, kind: TitleKind = .movie) -> Bool {
        titles.contains { $0.matches(CatalogKey(kind: kind, id: catalogID)) }
    }

    /// Bundled catalog movies whose title contains the search text. Instant and offline.
    func catalogMatches(for query: String, limit: Int = 5) -> [Movie] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        return Array(catalog.filter { $0.title.localizedStandardContains(trimmed) }.prefix(limit))
    }

    // MARK: - Online catalog (TMDB)

    /// Whether live TMDB search is set up (a key is in Secrets.plist).
    var hasOnlineCatalog: Bool { remoteCatalog != nil }

    /// A movie or show from the bundled catalog or one fetched from TMDB this
    /// session. The bundled catalog only has movies.
    func movie(withID id: Int, kind: TitleKind = .movie) -> Movie? {
        movie(for: CatalogKey(kind: kind, id: id))
    }

    func movie(for key: CatalogKey) -> Movie? {
        fetchedMovies[key] ?? (key.kind == .movie ? catalog.first { $0.id == key.id } : nil)
    }

    /// Bundled matches first, then TMDB movies and TV shows that aren't
    /// already listed. Network problems are ignored, so search still works offline.
    func searchMovies(_ query: String, year: Int? = nil, limit: Int = 8) async -> [Movie] {
        let local = catalogMatches(for: query, limit: limit)
        guard let remoteCatalog, query.trimmed.count >= 2 else { return local }
        let remote = (try? await remoteCatalog.searchAll(query.trimmed, year: year)) ?? []
        // Remember results so a route can open the add form with one by key.
        for movie in remote where fetchedMovies[movie.key] == nil {
            fetchedMovies[movie.key] = movie
        }
        let localKeys = Set(local.map(\.key))
        return Array((local + remote.filter { !localKeys.contains($0.key) }).prefix(limit))
    }

    /// The movie with every detail filled in. Bundled and already-fetched
    /// movies return right away; TMDB search results are fetched once.
    /// Falls back to the movie as given if TMDB can't be reached.
    func fullDetails(for movie: Movie) async -> Movie {
        guard movie.isSummary else { return movie }
        if let fetched = fetchedMovies[movie.key], !fetched.isSummary { return fetched }
        guard let remoteCatalog, let details = try? await remoteCatalog.details(for: movie.key) else { return movie }
        fetchedMovies[details.key] = details
        return details
    }

    /// Keeps a movie for this session, so a route can open the add form with it by key.
    func remember(_ movie: Movie) {
        if fetchedMovies[movie.key] == nil || fetchedMovies[movie.key]?.isSummary == true {
            fetchedMovies[movie.key] = movie
        }
    }

    /// TMDB's poster path for a movie or show: "" if TMDB has none, nil if it can't be reached.
    func posterPath(forCatalogID id: Int, kind: TitleKind = .movie) async -> String? {
        let key = CatalogKey(kind: kind, id: id)
        guard let remoteCatalog, let details = try? await remoteCatalog.details(for: key) else { return nil }
        fetchedMovies[key] = details
        return details.posterPath ?? ""
    }

    /// Where a movie can be bought in the user's country, from TMDB. Nil for
    /// titles without a TMDB ID, TV shows, or when TMDB can't be reached.
    func purchaseOptions(for title: OwnedTitle, region: String = OwnItLinks.region) async -> PurchaseOptions? {
        guard let remoteCatalog, title.kind == .movie, let movieID = title.catalogID else { return nil }
        let key = "\(movieID)-\(region)"
        if let cached = purchaseOptionsCache[key] { return cached }
        guard let options = try? await remoteCatalog.purchaseOptions(movieID: movieID, region: region) else { return nil }
        purchaseOptionsCache[key] = options
        return options
    }

    /// Finds one movie by title (and year, if known) on TMDB, with full details.
    /// Used for imported rows the bundled catalog doesn't have.
    func lookUpMovie(title: String, year: Int?) async -> Movie? {
        guard let remoteCatalog,
            let results = try? await remoteCatalog.searchMovies(title, year: year),
            let match = TitleMatcher.findMovie(title: title, year: year, in: results)
        else { return nil }
        let details = await fullDetails(for: match)
        return details.isSummary ? nil : details
    }

    // MARK: - Changing saved data

    /// Adds a title to the shelf. Returns false (and sets `errorMessage`) on failure.
    @discardableResult
    func add(_ title: OwnedTitle) -> Bool {
        perform("add \(title.title)") { try store.add(title) }
    }

    /// Removes a title and its review from the shelf.
    @discardableResult
    func remove(_ title: OwnedTitle) -> Bool {
        perform("remove \(title.title)") { try store.delete(title) }
    }

    /// Saves edits made directly to a title's properties.
    @discardableResult
    func saveChanges(to title: OwnedTitle) -> Bool {
        perform("save \(title.title)") { try store.save() }
    }

    /// Creates or updates the user's review of a title.
    @discardableResult
    func saveReview(for title: OwnedTitle, rating: Double, text: String, date: Date = .now) -> Bool {
        perform("save your review") { try store.saveReview(for: title, rating: rating, text: text, date: date) }
    }

    /// Removes the user's review of a title.
    @discardableResult
    func deleteReview(for title: OwnedTitle) -> Bool {
        perform("delete your review") { try store.deleteReview(for: title) }
    }

    /// Runs a store change, then refreshes the shelf so every screen updates.
    func perform(_ action: String, _ work: () throws -> Void) -> Bool {
        do {
            try work()
            try reloadShelf()
            return true
        } catch {
            errorMessage = "Couldn't \(action): \(error.localizedDescription)"
            return false
        }
    }
}

// MARK: - Display formatting

extension Date {
    /// Dates as shown across the app: month abbreviation, day, year, e.g. "Nov 9, 2026".
    var displayText: String { formatted(.dateTime.month(.abbreviated).day().year()) }
}

extension Double {
    /// Star ratings without a trailing ".0", e.g. "4" or "3.5".
    var starText: String { formatted(.number.precision(.fractionLength(0...1))) }
}

extension Set {
    /// Adds the element if it's missing, removes it if it's present.
    mutating func toggle(_ element: Element) {
        if contains(element) { remove(element) } else { insert(element) }
    }
}
