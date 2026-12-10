//
//  SchemaV6.swift
//  MovieCollection
//
//  Purpose: The saved-data models exactly as they were in version 6 (family
//  members' own watches, before movie notes and iCloud sync). Frozen so SwiftData can read an older
//  store and upgrade it; never change these. The app itself uses the newest
//  version through the typealiases in SchemaVersions.swift.
//  Used in: RewindClubMigrationPlan.
//

import Foundation
import SwiftData

nonisolated enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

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
        var title: String
        var kind: TitleKind
        var genres: [String]
        var overview: String
        var year: Int?
        var runtime: Int?
        var director: String
        var cast: [String]
        var filmRating: FilmRating?
        var imdbID: String?
        var format: MediaFormat
        var service: StreamingService?
        var dateAdded: Date

        @Attribute(originalName: "lastWatched")
        var legacyLastWatched: Date?

        @Relationship(deleteRule: .cascade, inverse: \Review.ownedTitle)
        var review: Review?

        @Relationship(deleteRule: .cascade, inverse: \WatchEvent.ownedTitle)
        var watches: [WatchEvent] = []

        var storageLocation: StorageLocation?
        var loanedTo: String?
        var loanedOn: Date?
        var locationBeforeLoanID: UUID?
        var loanDueOn: Date?

        var tags: [Tag] = []

        @Relationship(deleteRule: .cascade, inverse: \FamilyRating.ownedTitle)
        var familyRatings: [FamilyRating] = []

        var posterPath: String?
        @Attribute(.externalStorage) var customPoster: Data?

        @Relationship(deleteRule: .nullify, inverse: \ListEntry.ownedTitle)
        var listEntries: [ListEntry] = []

        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.ownedTitle)
        var customValues: [CustomFieldValue] = []

        init(title: String, format: MediaFormat) {
            self.title = title
            self.kind = .movie
            self.genres = []
            self.overview = ""
            self.director = ""
            self.cast = []
            self.format = format
            self.dateAdded = .now
        }
    }

    @Model
    final class Review {
        var rating: Double
        var text: String
        var date: Date
        var ownedTitle: OwnedTitle?

        init(rating: Double, text: String, date: Date) {
            self.rating = rating
            self.text = text
            self.date = date
        }
    }

    @Model
    final class WatchEvent {
        var date: Date
        var note: String
        var ownedTitle: OwnedTitle?
        var viewers: [FamilyMember] = []

        var includesYou: Bool = true

        init(date: Date, note: String) {
            self.date = date
            self.note = note
        }
    }

    @Model
    final class StorageLocation {
        var id: UUID
        var name: String
        var sortOrder: Int
        var role: BuiltInLocation?

        @Relationship(deleteRule: .nullify, inverse: \OwnedTitle.storageLocation)
        var titles: [OwnedTitle] = []

        init(name: String, sortOrder: Int, role: BuiltInLocation?) {
            self.id = UUID()
            self.name = name
            self.sortOrder = sortOrder
            self.role = role
        }
    }

    @Model
    final class Tag {
        var id: UUID
        var name: String
        var colorIndex: Int

        @Relationship(deleteRule: .nullify, inverse: \OwnedTitle.tags)
        var titles: [OwnedTitle] = []

        init(name: String, colorIndex: Int) {
            self.id = UUID()
            self.name = name
            self.colorIndex = colorIndex
        }
    }

    @Model
    final class FamilyMember {
        var id: UUID
        var name: String
        var age: Int?
        var colorIndex: Int
        var sortOrder: Int

        @Relationship(deleteRule: .cascade, inverse: \FamilyRating.member)
        var ratings: [FamilyRating] = []

        @Relationship(deleteRule: .nullify, inverse: \WatchEvent.viewers)
        var watches: [WatchEvent] = []

        init(name: String, age: Int?, colorIndex: Int, sortOrder: Int) {
            self.id = UUID()
            self.name = name
            self.age = age
            self.colorIndex = colorIndex
            self.sortOrder = sortOrder
        }
    }

    @Model
    final class FamilyRating {
        var rating: Double?
        var markedSeen: Bool
        var member: FamilyMember?
        var ownedTitle: OwnedTitle?

        init(rating: Double?, markedSeen: Bool) {
            self.rating = rating
            self.markedSeen = markedSeen
        }
    }

    @Model
    final class MovieList {
        var id: UUID
        var name: String
        var emoji: String?
        var colorIndex: Int
        var sortOrder: Int
        var dateCreated: Date

        @Relationship(deleteRule: .cascade, inverse: \ListEntry.list)
        var entries: [ListEntry] = []

        init(name: String, colorIndex: Int, sortOrder: Int) {
            self.id = UUID()
            self.name = name
            self.colorIndex = colorIndex
            self.sortOrder = sortOrder
            self.dateCreated = .now
        }
    }

    @Model
    final class ListEntry {
        var id: UUID
        var sortOrder: Int
        var note: String
        var dateAdded: Date
        var list: MovieList?
        var ownedTitle: OwnedTitle?
        var catalogID: Int?
        var title: String
        var year: Int?
        var posterPath: String?

        init(title: String, sortOrder: Int) {
            self.id = UUID()
            self.title = title
            self.sortOrder = sortOrder
            self.note = ""
            self.dateAdded = .now
        }
    }

    @Model
    final class CustomField {
        var id: UUID
        var name: String
        var kind: CustomFieldKind
        var options: [String]
        var sortOrder: Int

        @Relationship(deleteRule: .cascade, inverse: \CustomFieldValue.field)
        var values: [CustomFieldValue] = []

        init(name: String, kind: CustomFieldKind, sortOrder: Int) {
            self.id = UUID()
            self.name = name
            self.kind = kind
            self.options = []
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
