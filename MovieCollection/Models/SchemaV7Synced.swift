//
//  SchemaV7Synced.swift
//  MovieCollection
//
//  Purpose: Version 7 again, field for field, but without the
//  `originalName:` rename markers. iCloud refuses to upgrade a synced store
//  when the destination models carry rename markers, so the main upgrade
//  path (7 to 8 to 9) starts here. Version 7 stores have the same layout
//  either way (markers don't change a store's fingerprint), so SwiftData
//  recognizes them as this version. Stores from version 6 and older first
//  finish their renames through `LegacyMigrationPlan`, which ends at
//  SchemaV7. Frozen; never change these.
//  Used in: RewindClubMigrationPlan.
//

import Foundation
import SwiftData

nonisolated enum SchemaV7Synced: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            OwnedTitle.self, Review.self, WatchEvent.self, StorageLocation.self, Tag.self,
            FamilyMember.self, FamilyRating.self, MovieList.self, ListEntry.self,
            CustomField.self, CustomFieldValue.self,
        ]
    }

    @Model
    final class OwnedTitle {
        var catalogID: Int?
        var title: String = ""
        var kind: TitleKind = TitleKind.movie
        var genres: [String] = []
        var overview: String = ""
        var year: Int?
        var runtime: Int?
        var director: String = ""
        var cast: [String] = []
        var filmRating: FilmRating?
        var imdbID: String?
        var format: MediaFormat = MediaFormat.dvd
        var service: StreamingService?
        var dateAdded: Date = Date.now
        var notes: String = ""
        var legacyLastWatched: Date?
        @Relationship(deleteRule: .cascade, inverse: \Review.ownedTitle)
        var review: Review?
        @Relationship(deleteRule: .cascade, inverse: \WatchEvent.ownedTitle)
        var storedWatches: [WatchEvent]? = []
        var storageLocation: StorageLocation?
        var loanedTo: String?
        var loanedOn: Date?
        var locationBeforeLoanID: UUID?
        var loanDueOn: Date?
        var storedTags: [Tag]? = []
        @Relationship(deleteRule: .cascade, inverse: \FamilyRating.ownedTitle)
        var storedFamilyRatings: [FamilyRating]? = []
        var posterPath: String?
        @Attribute(.externalStorage) var customPoster: Data?
        @Relationship(deleteRule: .nullify, inverse: \ListEntry.ownedTitle)
        var storedListEntries: [ListEntry]? = []
        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.ownedTitle)
        var storedCustomValues: [CustomFieldValue]? = []

        init(title: String, format: MediaFormat) {
            self.title = title
            self.format = format
        }
    }

    @Model
    final class Review {
        var rating: Double = 5.0
        var text: String = ""
        var date: Date = Date.now
        var ownedTitle: OwnedTitle?

        init(rating: Double, text: String, date: Date) {
            self.rating = rating
            self.text = text
            self.date = date
        }
    }

    @Model
    final class WatchEvent {
        var date: Date = Date.now
        var note: String = ""
        var ownedTitle: OwnedTitle?
        var storedViewers: [FamilyMember]? = []
        var includesYou: Bool = true

        init(date: Date, note: String) {
            self.date = date
            self.note = note
        }
    }

    @Model
    final class StorageLocation {
        var id: UUID = UUID()
        var name: String = ""
        var sortOrder: Int = 0
        var role: BuiltInLocation?
        @Relationship(deleteRule: .nullify, inverse: \OwnedTitle.storageLocation)
        var storedTitles: [OwnedTitle]? = []

        init(name: String, sortOrder: Int, role: BuiltInLocation?) {
            self.name = name
            self.sortOrder = sortOrder
            self.role = role
        }
    }

    @Model
    final class Tag {
        var id: UUID = UUID()
        var name: String = ""
        var colorIndex: Int = 0
        @Relationship(deleteRule: .nullify, inverse: \OwnedTitle.storedTags)
        var storedTitles: [OwnedTitle]? = []

        init(name: String, colorIndex: Int) {
            self.name = name
            self.colorIndex = colorIndex
        }
    }

    @Model
    final class FamilyMember {
        var id: UUID = UUID()
        var name: String = ""
        var age: Int?
        var colorIndex: Int = 0
        var sortOrder: Int = 0
        @Relationship(deleteRule: .cascade, inverse: \FamilyRating.member)
        var storedRatings: [FamilyRating]? = []
        @Relationship(deleteRule: .nullify, inverse: \WatchEvent.storedViewers)
        var storedWatches: [WatchEvent]? = []

        init(name: String, age: Int?, colorIndex: Int, sortOrder: Int) {
            self.name = name
            self.age = age
            self.colorIndex = colorIndex
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class FamilyRating {
        var rating: Double?
        var markedSeen: Bool = true
        var member: FamilyMember?
        var ownedTitle: OwnedTitle?

        init(rating: Double?, markedSeen: Bool) {
            self.rating = rating
            self.markedSeen = markedSeen
        }
    }

    @Model
    final class MovieList {
        var id: UUID = UUID()
        var name: String = ""
        var emoji: String?
        var colorIndex: Int = 0
        var sortOrder: Int = 0
        var dateCreated: Date = Date.now
        @Relationship(deleteRule: .cascade, inverse: \ListEntry.list)
        var storedEntries: [ListEntry]? = []

        init(name: String, colorIndex: Int, sortOrder: Int) {
            self.name = name
            self.colorIndex = colorIndex
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class ListEntry {
        var id: UUID = UUID()
        var sortOrder: Int = 0
        var note: String = ""
        var dateAdded: Date = Date.now
        var list: MovieList?
        var ownedTitle: OwnedTitle?
        var catalogID: Int?
        var title: String = ""
        var year: Int?
        var posterPath: String?

        init(title: String, sortOrder: Int) {
            self.title = title
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class CustomField {
        var id: UUID = UUID()
        var name: String = ""
        var kind: CustomFieldKind = CustomFieldKind.text
        var options: [String] = []
        var sortOrder: Int = 0
        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.field)
        var storedValues: [CustomFieldValue]? = []

        init(name: String, kind: CustomFieldKind, sortOrder: Int) {
            self.name = name
            self.kind = kind
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class CustomFieldValue {
        var field: CustomField?
        var ownedTitle: OwnedTitle?
        var text: String?
        var number: Double?
        var flag: Bool?
        var date: Date?

        init() {}
    }
}
