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
//  1. Freeze the current models: copy them into a SchemaV5.swift frozen copy
//     (like SchemaV1.swift through SchemaV4.swift), stored properties only.
//  2. Make the changes in a new SchemaV6 and point the typealiases at it.
//  3. Add SchemaV6 to `RewindClubMigrationPlan.schemas` and a stage to `stages`.
//

import Foundation
import SwiftData

/// The newest saved-data models. Update these when a new schema version is added.
typealias OwnedTitle = SchemaV5.OwnedTitle
typealias Review = SchemaV5.Review
typealias WatchEvent = SchemaV5.WatchEvent
typealias StorageLocation = SchemaV5.StorageLocation
typealias Tag = SchemaV5.Tag
typealias FamilyMember = SchemaV5.FamilyMember
typealias FamilyRating = SchemaV5.FamilyRating
typealias MovieList = SchemaV5.MovieList
typealias ListEntry = SchemaV5.ListEntry
typealias CustomField = SchemaV5.CustomField
typealias CustomFieldValue = SchemaV5.CustomFieldValue

/// Version 5 adds posters (`OwnedTitle.posterPath` and `customPoster`), the
/// user's lists (`MovieList`, `ListEntry`), and custom fields (`CustomField`,
/// `CustomFieldValue`). Version 4 added return dates for loaned discs.
/// The models live in OwnedTitle.swift, Review.swift, WatchEvent.swift,
/// StorageLocation.swift, Tag.swift, FamilyMember.swift, MovieList.swift,
/// and CustomField.swift.
nonisolated enum SchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)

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
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self]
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
        ]
    }
}
