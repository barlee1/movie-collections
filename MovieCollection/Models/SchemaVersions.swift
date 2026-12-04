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
//  1. Freeze the current models: copy them into a SchemaV6.swift frozen copy
//     (like SchemaV1.swift through SchemaV5.swift), stored properties only.
//  2. Make the changes in a new SchemaV7 and point the typealiases at it.
//  3. Add SchemaV7 to `RewindClubMigrationPlan.schemas` and a stage to `stages`.
//

import Foundation
import SwiftData

/// The newest saved-data models. Update these when a new schema version is added.
typealias OwnedTitle = SchemaV6.OwnedTitle
typealias Review = SchemaV6.Review
typealias WatchEvent = SchemaV6.WatchEvent
typealias StorageLocation = SchemaV6.StorageLocation
typealias Tag = SchemaV6.Tag
typealias FamilyMember = SchemaV6.FamilyMember
typealias FamilyRating = SchemaV6.FamilyRating
typealias MovieList = SchemaV6.MovieList
typealias ListEntry = SchemaV6.ListEntry
typealias CustomField = SchemaV6.CustomField
typealias CustomFieldValue = SchemaV6.CustomFieldValue

/// Version 6 adds `WatchEvent.includesYou`, so family members can have watches
/// the user wasn't at. Version 5 added posters (`OwnedTitle.posterPath` and
/// `customPoster`), the user's lists (`MovieList`, `ListEntry`), and custom
/// fields (`CustomField`, `CustomFieldValue`).
/// The models live in OwnedTitle.swift, Review.swift, WatchEvent.swift,
/// StorageLocation.swift, Tag.swift, FamilyMember.swift, MovieList.swift,
/// and CustomField.swift.
nonisolated enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            OwnedTitle.self, Review.self, WatchEvent.self, StorageLocation.self, Tag.self,
            FamilyMember.self, FamilyRating.self, MovieList.self, ListEntry.self,
            CustomField.self, CustomFieldValue.self,
        ]
    }
}

/// How to upgrade saved data between schema versions, oldest first.
nonisolated enum RewindClubMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self]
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
        ]
    }
}
