//
//  CollectionStore.swift
//  MovieCollection
//
//  Purpose: The one place that reads and writes the user's shelf and reviews
//  in SwiftData, so ViewModels never touch the model context directly.
//  Used in: AppViewModel, ShelfSeeder, and the screen ViewModels.
//

import Foundation
import SwiftData

final class CollectionStore {
    /// Held so the container (and its store) lives as long as this object.
    let container: ModelContainer
    let context: ModelContext
    /// True when the shelf is kept in the user's private iCloud database
    /// (see `makeAppContainer`), so it syncs across their devices.
    let syncsWithICloud: Bool

    init(container: ModelContainer, syncsWithICloud: Bool = false) {
        self.container = container
        self.context = container.mainContext
        self.syncsWithICloud = syncsWithICloud
    }

    /// The app's real store: synced with the user's private iCloud database
    /// when `iCloudContainer` is set, otherwise (or if iCloud can't be set up,
    /// say in a build signed by another team) only on this device.
    static func makeAppContainer(iCloudContainer: String?) throws -> (container: ModelContainer, syncs: Bool) {
        if let iCloudContainer {
            do {
                return (try makeContainer(cloudKitDatabase: .private(iCloudContainer)), true)
            } catch {
                print("iCloud sync is off; using the on-device store: \(error)")
            }
        }
        return (try makeContainer(), false)
    }

    /// The versioned container every part of the app uses, so saved shelves
    /// upgrade through `RewindClubMigrationPlan` when the models change. A
    /// store from version 6 or older (before iCloud sync) is first brought to
    /// version 7 through `LegacyMigrationPlan`, and any version 7 store has its
    /// renamed data carried across by `Version7Rescue`.
    /// - Parameters:
    ///   - inMemory: True for previews and tests, which need a throwaway store.
    ///   - url: A specific store file, for migration tests. Nil uses the app's usual store.
    ///   - cloudKitDatabase: `.none` keeps the store on the device (previews, tests, and
    ///     the fallback). The app passes its private iCloud database to sync.
    static func makeContainer(
        inMemory: Bool = false, url: URL? = nil, cloudKitDatabase: ModelConfiguration.CloudKitDatabase = .none
    ) throws -> ModelContainer {
        let configuration =
            if let url {
                ModelConfiguration(url: url, cloudKitDatabase: cloudKitDatabase)
            } else {
                ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: cloudKitDatabase)
            }
        guard !inMemory else { return try openNewest(configuration) }

        // Stores from version 7 and older need two extra steps (see
        // SchemaV7Synced and Version7Rescue). Both run with iCloud off.
        let storeURL = configuration.url
        var rescue: Version7Rescue?
        if let version = Version7Rescue.storeVersion(at: storeURL), version <= 7 {
            if version < 7 {
                // Finish the pre-iCloud renames.
                _ = try ModelContainer(
                    for: Schema(versionedSchema: SchemaV7.self),
                    migrationPlan: LegacyMigrationPlan.self,
                    configurations: ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
                )
            }
            rescue = try Version7Rescue.read(from: storeURL)
        }
        let container = try openNewest(configuration)
        try rescue?.restore(into: container.mainContext)
        return container
    }

    private static func openNewest(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(versionedSchema: SchemaV9.self),
            migrationPlan: RewindClubMigrationPlan.self,
            configurations: configuration
        )
    }

    // MARK: - Reading

    /// Every title, sorted by title: the ones on the shelf and the ones only
    /// in the user's history (`isOnShelf == false`).
    func allTitles() throws -> [OwnedTitle] {
        let descriptor = FetchDescriptor<OwnedTitle>(sortBy: [SortDescriptor(\.title)])
        return try context.fetch(descriptor)
    }

    /// Every review, newest first.
    func allReviews() throws -> [Review] {
        let descriptor = FetchDescriptor<Review>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        return try context.fetch(descriptor)
    }

    /// Looks up a shelf title by its persistent ID (used by navigation routes).
    func title(with id: PersistentIdentifier) -> OwnedTitle? {
        context.model(for: id) as? OwnedTitle
    }

    /// Whether a catalog movie (or show) is already on the shelf.
    func contains(catalogID: Int, kind: TitleKind = .movie) throws -> Bool {
        let descriptor = FetchDescriptor<OwnedTitle>(predicate: #Predicate { $0.catalogID == catalogID && $0.isOnShelf })
        return try context.fetch(descriptor).contains { $0.kind == kind }
    }

    // MARK: - Writing

    /// Adds a title to the shelf and saves. A watched date given to the
    /// title becomes its first watch, and a new DVD goes on the Shelf.
    func add(_ title: OwnedTitle) throws {
        context.insert(title)
        try settleLegacyFields(of: title)
        // Watched or reviewed before it was owned: that history comes along.
        try absorbOffShelfHistory(into: title)
        // A movie already on a list (like "Want to buy") links to its new shelf copy.
        try linkListEntries(to: title)
        try context.save()
    }

    // MARK: - Titles off the shelf

    /// The off-shelf title for a movie, if the user has watched, reviewed,
    /// or rated it without owning it.
    func offShelfTitle(catalogID: Int, kind: TitleKind) throws -> OwnedTitle? {
        let descriptor = FetchDescriptor<OwnedTitle>(
            predicate: #Predicate { $0.catalogID == catalogID && !$0.isOnShelf })
        return try context.fetch(descriptor).first { $0.kind == kind }
    }

    /// Adds a movie the user doesn't own, so they can log watches and review
    /// it. It isn't on the Shelf or in Tonight. Doesn't save.
    func insertOffShelf(_ movie: Movie) -> OwnedTitle {
        let title = OwnedTitle(movie: movie, format: .digital)
        title.isOnShelf = false
        context.insert(title)
        return title
    }

    /// Takes a title off the shelf but keeps its watches, review, family
    /// ratings, tags, and list places. Every copy and loan goes.
    func moveOffShelf(_ title: OwnedTitle) throws {
        for copy in title.extraCopies { context.delete(copy) }
        title.extraCopies = []
        for value in title.customValues { context.delete(value) }
        title.customValues = []
        title.isOnShelf = false
        title.format = .digital
        title.service = nil
        title.physicalMediaName = PhysicalMedia.dvd.rawValue
        title.edition = ""
        title.ownedSeasons = []
        try settleLocation(of: title)
        try context.save()
    }

    /// Puts an off-shelf title on the shelf, keeping its history.
    func moveOnShelf(_ title: OwnedTitle, format: MediaFormat, service: StreamingService?) throws {
        title.isOnShelf = true
        title.dateAdded = .now
        title.format = format
        title.service = format.needsService ? service : nil
        try settleLocation(of: title)
        try context.save()
    }

    /// When a movie that was only in the user's history is added to the
    /// shelf as a new title, the new title takes over the old one's watches,
    /// review, family ratings, tags, and list places, and the old one goes,
    /// so there's still one record per movie. Doesn't save.
    func absorbOffShelfHistory(into title: OwnedTitle) throws {
        guard title.isOnShelf, let catalogID = title.catalogID,
            let old = try offShelfTitle(catalogID: catalogID, kind: title.kind), old !== title
        else { return }
        title.watches.append(contentsOf: old.watches)
        old.watches = []
        if title.review == nil, let review = old.review {
            old.review = nil
            title.review = review
        }
        title.familyRatings.append(contentsOf: old.familyRatings)
        old.familyRatings = []
        let tagIDs = Set(title.tags.map(\.id))
        title.tags.append(contentsOf: old.tags.filter { !tagIDs.contains($0.id) })
        old.tags = []
        title.listEntries.append(contentsOf: old.listEntries)
        old.listEntries = []
        if title.notes.isEmpty { title.notes = old.notes }
        if title.customPoster == nil { title.customPoster = old.customPoster }
        context.delete(old)
    }

    /// Removes a title (and its review) from the shelf and saves. It stays on
    /// any lists as a plain movie.
    func delete(_ title: OwnedTitle) throws {
        snapshotListEntries(of: title)
        context.delete(title)
        try context.save()
    }

    /// Updates how the user has a title. Clears the service for DVDs, and
    /// gives a disc a place (or clears it for digital and streaming).
    func updateFormat(of title: OwnedTitle, format: MediaFormat, service: StreamingService?) throws {
        title.format = format
        title.service = format.needsService ? service : nil
        try settleLocation(of: title)
        try context.save()
    }

    /// Creates or replaces the user's review of a title.
    @discardableResult
    func saveReview(for title: OwnedTitle, rating: Double, text: String, date: Date = .now) throws -> Review {
        if let review = title.review {
            review.rating = Review.normalized(rating)
            review.text = text
            review.date = date
            try context.save()
            return review
        }
        let review = Review(rating: rating, text: text, date: date)
        context.insert(review)
        title.review = review
        try context.save()
        return review
    }

    /// Removes the user's review of a title.
    func deleteReview(for title: OwnedTitle) throws {
        guard let review = title.review else { return }
        title.review = nil
        context.delete(review)
        try context.save()
    }

    /// Saves any edits made directly to a title's properties.
    func save() throws {
        try context.save()
    }
}
