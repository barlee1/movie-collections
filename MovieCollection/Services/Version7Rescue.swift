//
//  Version7Rescue.swift
//  MovieCollection
//
//  Purpose: Carries the data that SwiftData can't move on its own when a
//  version 7 store upgrades to the marker-free models (see SchemaV7Synced).
//  A store saved by SchemaV7 remembers that model's `originalName:` markers,
//  and the upgrade matches fields by those old names, so three things come
//  through empty: a title's pre-watch-log date (`legacyLastWatched`), which
//  titles have which tags, and who was at each watch. Everything else hangs
//  off one-sided links, which keep their data.
//  This reads those three things with the exact version 7 models before the
//  upgrade, then puts them back afterward.
//  Used in: CollectionStore.makeContainer.
//

import CoreData
import Foundation
import SwiftData

nonisolated struct Version7Rescue {
    /// A title, found by its name and the moment it was added. Titles have no
    /// ID of their own, and `dateAdded` is set to the instant each was made.
    struct TitleKey: Hashable {
        var title: String
        var dateAdded: Date
    }

    /// A watch, found by its title, date, and note.
    struct WatchKey: Hashable {
        var title: TitleKey
        var date: Date
        var note: String
    }

    var lastWatched: [TitleKey: Date] = [:]
    var tagTitles: [UUID: [TitleKey]] = [:]
    var watchViewers: [WatchKey: [UUID]] = [:]

    var isEmpty: Bool { lastWatched.isEmpty && tagTitles.isEmpty && watchViewers.isEmpty }

    /// The store's saved-data version (like 7 for "7.0.0"), or nil when the
    /// file doesn't exist or has no version on it.
    static func storeVersion(at url: URL) -> Int? {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)),
            let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url),
            let identifiers = metadata["NSStoreModelVersionIdentifiers"] as? [String],
            let first = identifiers.first,
            let major = first.split(separator: ".").first.flatMap({ Int($0) })
        else { return nil }
        return major
    }

    /// Reads the at-risk data from a version 7 store, with iCloud off.
    static func read(from url: URL) throws -> Version7Rescue {
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV7.self),
            migrationPlan: LegacyMigrationPlan.self,
            configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        var rescue = Version7Rescue()

        func key(_ title: SchemaV7.OwnedTitle) -> TitleKey {
            TitleKey(title: title.title, dateAdded: title.dateAdded)
        }

        for title in try context.fetch(FetchDescriptor<SchemaV7.OwnedTitle>()) {
            if let date = title.legacyLastWatched {
                rescue.lastWatched[key(title)] = date
            }
        }
        for tag in try context.fetch(FetchDescriptor<SchemaV7.Tag>()) {
            let titles = (tag.storedTitles ?? []).map(key)
            if !titles.isEmpty {
                rescue.tagTitles[tag.id] = titles
            }
        }
        for watch in try context.fetch(FetchDescriptor<SchemaV7.WatchEvent>()) {
            guard let title = watch.ownedTitle else { continue }
            let viewers = (watch.storedViewers ?? []).map(\.id)
            if !viewers.isEmpty {
                rescue.watchViewers[WatchKey(title: key(title), date: watch.date, note: watch.note)] = viewers
            }
        }
        return rescue
    }

    /// Puts the rescued data back into the upgraded store and saves. Only
    /// fills in what the upgrade left empty, so running it twice is harmless.
    @MainActor
    func restore(into context: ModelContext) throws {
        guard !isEmpty else { return }
        let titles = try context.fetch(FetchDescriptor<OwnedTitle>())
        let titlesByKey = Dictionary(
            titles.map { (TitleKey(title: $0.title, dateAdded: $0.dateAdded), $0) },
            uniquingKeysWith: { first, _ in first })

        for (key, date) in lastWatched {
            if let title = titlesByKey[key], title.legacyLastWatched == nil {
                title.legacyLastWatched = date
            }
        }

        let tags = try context.fetch(FetchDescriptor<Tag>())
        for tag in tags {
            guard let keys = tagTitles[tag.id] else { continue }
            let missing = keys.compactMap { titlesByKey[$0] }.filter { title in
                !tag.titles.contains { $0.persistentModelID == title.persistentModelID }
            }
            tag.titles.append(contentsOf: missing)
        }

        let members = try context.fetch(FetchDescriptor<FamilyMember>())
        let membersByID = Dictionary(members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (key, title) in titlesByKey {
            for watch in title.watches where watch.viewers.isEmpty {
                let watchKey = WatchKey(title: key, date: watch.date, note: watch.note)
                guard let ids = watchViewers[watchKey] else { continue }
                watch.viewers = ids.compactMap { membersByID[$0] }
            }
        }
        try context.save()
    }
}
