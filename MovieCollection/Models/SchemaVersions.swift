//
//  SchemaVersions.swift
//  MovieCollection
//
//  Purpose: Versions of the saved shelf data, so app updates can upgrade a
//  tester's existing shelf instead of losing it. Each version keeps its own
//  copies of the model classes; the rest of the app uses the typealiases
//  below, which always point at the newest version.
//  Used in: CollectionStore.makeContainer.
//
//  Adding a version later:
//  1. Freeze the current models: copy them into a SchemaV9.swift frozen copy
//     (like SchemaV1.swift through SchemaV8.swift), stored properties only.
//  2. Make the changes in a new SchemaV10 and point the typealiases at it.
//  3. Add SchemaV10 to `RewindClubMigrationPlan.schemas` and a stage to `stages`.
//  Keep every new property defaulted or optional, and every relationship
//  optional, or iCloud sync (CloudKit) will refuse to open the store.
//  Never rename a stored property, and never add `originalName:`. iCloud
//  refuses to upgrade a synced store into models that carry rename markers
//  ("CloudKit integration forbids renaming"). The old renames live only in
//  SchemaV2 through SchemaV7 and `LegacyMigrationPlan`; SchemaV7Synced is the
//  same version 7 without markers, where the main plan starts. A store saved
//  with markers keeps using them when it upgrades, so the renamed fields come
//  through empty; `Version7Rescue` copies those across around the upgrade.
//  New enum fields must be saved as their raw text with a typed wrapper
//  (like `physicalMediaName`): rows from before the upgrade have nothing
//  stored, and reading a missing enum value crashes.
//

import Foundation
import SwiftData

/// The newest saved-data models. Update these when a new schema version is added.
typealias OwnedTitle = SchemaV9.OwnedTitle
typealias TitleCopy = SchemaV9.TitleCopy
typealias Review = SchemaV9.Review
typealias WatchEvent = SchemaV9.WatchEvent
typealias StorageLocation = SchemaV9.StorageLocation
typealias Tag = SchemaV9.Tag
typealias FamilyMember = SchemaV9.FamilyMember
typealias FamilyRating = SchemaV9.FamilyRating
typealias MovieList = SchemaV9.MovieList
typealias ListEntry = SchemaV9.ListEntry
typealias CustomField = SchemaV9.CustomField
typealias CustomFieldValue = SchemaV9.CustomFieldValue

/// Version 9 (round 4) adds TV seasons (`OwnedTitle.seasonCount`,
/// `ownedSeasons`, `WatchEvent.season`), titles off the shelf
/// (`OwnedTitle.isOnShelf`), extra copies (`TitleCopy`, `OwnedTitle.edition`,
/// `CustomFieldValue.copy`, `StorageLocation.storedCopies`), partial watch
/// dates (`WatchEvent.datePrecision`), the kind of a list entry's TMDB ID
/// (`ListEntry.kind`), and family photos (`FamilyMember.photo`). All are
/// additions with defaults; nothing existing is renamed or moved.
/// Version 8 added `OwnedTitle.physicalMediaName` (DVD, Blu-ray, VHS, or Other).
/// Version 7 added `OwnedTitle.notes` and gives every property a default
/// value, which iCloud sync (CloudKit) requires.
/// Version 6 added `WatchEvent.includesYou`, so family members can have watches
/// the user wasn't at. Version 5 added posters (`OwnedTitle.posterPath` and
/// `customPoster`), the user's lists (`MovieList`, `ListEntry`), and custom
/// fields (`CustomField`, `CustomFieldValue`).
/// The models live in OwnedTitle.swift, Review.swift, WatchEvent.swift,
/// TitleCopy.swift, StorageLocation.swift, Tag.swift, FamilyMember.swift, MovieList.swift,
/// and CustomField.swift.
nonisolated enum SchemaV9: VersionedSchema {
    static let versionIdentifier = Schema.Version(9, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            OwnedTitle.self, TitleCopy.self, Review.self, WatchEvent.self, StorageLocation.self, Tag.self,
            FamilyMember.self, FamilyRating.self, MovieList.self, ListEntry.self,
            CustomField.self, CustomFieldValue.self,
        ]
    }
}

/// How to upgrade saved data from version 7 on, oldest first. None of these
/// models carry `originalName:` rename markers, because iCloud refuses to
/// upgrade a synced store into models that have them. Stores from version 6
/// and older go through `LegacyMigrationPlan` first (see
/// `CollectionStore.makeContainer`).
nonisolated enum RewindClubMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV7Synced.self, SchemaV8.self, SchemaV9.self]
    }

    static var stages: [MigrationStage] {
        [
            // Version 7 to 8 adds one String with a default, so every older disc is a DVD.
            .lightweight(fromVersion: SchemaV7Synced.self, toVersion: SchemaV8.self),
            // Version 8 to 9 adds one table and fields with defaults; existing titles
            // stay on the shelf with their one copy, and old watches keep full dates.
            .lightweight(fromVersion: SchemaV8.self, toVersion: SchemaV9.self),
        ]
    }
}

/// How stores from before iCloud sync (versions 1 to 6) reach version 7.
/// These steps finish the old renames (like `lastWatched` to
/// `legacyLastWatched`), which need the `originalName:` markers in
/// SchemaV2 through SchemaV7. It always runs with iCloud off; these stores
/// were never synced. `RewindClubMigrationPlan` takes over from version 7.
nonisolated enum LegacyMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self]
    }

    /// Version 1 to 2 only adds tables and optional fields, and renames
    /// `lastWatched` to `legacyLastWatched`, so SwiftData can do it on its own.
    /// Turning that old date into a watch event and putting DVDs on the Shelf
    /// happens in `CollectionStore.upgradeLegacyData()` at launch.
    /// Version 2 to 3 only adds the family tables and empty relationships.
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            // Version 3 to 4 only adds one optional date.
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            // Version 4 to 5 adds optional poster fields and new tables only.
            // The starter lists are made at launch (`CollectionStore.addStarterLists`).
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            // Version 5 to 6 adds one Bool with a default, so every older watch stays the user's.
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            // Version 6 to 7 adds one String with a default; the other defaults don't change the data.
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
        ]
    }
}
