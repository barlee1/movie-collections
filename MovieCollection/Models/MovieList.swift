//
//  MovieList.swift
//  MovieCollection
//
//  Purpose: The user's own lists ("Want to watch", "Watched", "Show Babe
//  these movies"), holding shelf titles or any other movie. An entry either
//  links to a shelf title or keeps a catalog snapshot (TMDB ID, title, year,
//  poster) for a movie that isn't on the shelf.
//  Used in: Lists tab, the detail screen's Add to list, Add search results.
//  Part of SchemaV6 (see SchemaVersions.swift); the app uses the typealiases.
//

import Foundation
import SwiftData

extension SchemaV6 {
    @Model
    final class MovieList {
        var id: UUID
        var name: String
        /// An emoji shown with the name, like "🍿". Optional.
        var emoji: String?
        /// Index into the tag palette, for the list's color.
        var colorIndex: Int
        /// Position in the Lists tab.
        var sortOrder: Int
        var dateCreated: Date

        @Relationship(deleteRule: .cascade, inverse: \ListEntry.list)
        var entries: [ListEntry] = []

        init(name: String, emoji: String? = nil, colorIndex: Int, sortOrder: Int, dateCreated: Date = .now) {
            self.id = UUID()
            self.name = name
            self.emoji = emoji
            self.colorIndex = colorIndex
            self.sortOrder = sortOrder
            self.dateCreated = dateCreated
        }
    }

    @Model
    final class ListEntry {
        var id: UUID
        /// Position in the list, for the user's own order.
        var sortOrder: Int
        /// A note about this movie on this list, like "Babe will love the ending".
        var note: String
        var dateAdded: Date
        var list: MovieList?

        /// The shelf title, if this movie is on the shelf.
        var ownedTitle: OwnedTitle?
        /// A snapshot of the movie, kept so the entry still shows if it isn't
        /// (or is no longer) on the shelf.
        var catalogID: Int?
        var title: String
        var year: Int?
        var posterPath: String?

        init(
            title: String, year: Int?, catalogID: Int?, posterPath: String?, sortOrder: Int, note: String = "",
            dateAdded: Date = .now
        ) {
            self.id = UUID()
            self.title = title
            self.year = year
            self.catalogID = catalogID
            self.posterPath = posterPath
            self.sortOrder = sortOrder
            self.note = note
            self.dateAdded = dateAdded
        }
    }
}

extension SchemaV6.MovieList {
    /// Entries in the user's order.
    var sortedEntries: [ListEntry] { entries.sorted { $0.sortOrder < $1.sortOrder } }

    /// The name as shown everywhere. Emoji aren't shown anymore; `emoji` is
    /// only kept so older saved lists still load.
    var displayName: String { name }

    /// The lists everyone starts with.
    static let starters = ["Want to watch", "Watched"]
}

extension SchemaV6.ListEntry {
    /// The title shown for this entry: the shelf title's if linked, else the snapshot.
    var displayTitle: String { ownedTitle?.title ?? title }
    var displayYear: Int? { ownedTitle?.year ?? year }
    /// e.g. "Inception (2010)"
    var titleWithYear: String { displayYear.map { "\(displayTitle) (\($0))" } ?? displayTitle }
    var isOnShelf: Bool { ownedTitle != nil }
}
