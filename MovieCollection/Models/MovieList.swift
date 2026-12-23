//
//  MovieList.swift
//  MovieCollection
//
//  Purpose: The user's own lists ("Want to watch", "Watched", "Show Babe
//  these movies"), holding shelf titles or any other movie. An entry either
//  links to a shelf title or keeps a catalog snapshot (TMDB ID, title, year,
//  poster) for a movie that isn't on the shelf.
//  Used in: Lists tab, the detail screen's Add to list, Add search results.
//  Part of SchemaV9 (see SchemaVersions.swift); the app uses the typealiases.
//

import Foundation
import SwiftData

extension SchemaV9 {
    @Model
    final class MovieList {
        var id: UUID = UUID()
        var name: String = ""
        /// An emoji shown with the name, like "🍿". Optional.
        var emoji: String?
        /// Index into the tag palette, for the list's color.
        var colorIndex: Int = 0
        /// Position in the Lists tab.
        var sortOrder: Int = 0
        var dateCreated: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \ListEntry.list)
        var storedEntries: [ListEntry]? = []
        /// `storedEntries`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var entries: [ListEntry] {
            get { storedEntries ?? [] }
            set { storedEntries = newValue }
        }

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
        var id: UUID = UUID()
        /// Position in the list, for the user's own order.
        var sortOrder: Int = 0
        /// A note about this movie on this list, like "Babe will love the ending".
        var note: String = ""
        var dateAdded: Date = Date.now
        var list: MovieList?

        /// The shelf title, if this movie is on the shelf.
        var ownedTitle: OwnedTitle?
        /// A snapshot of the movie, kept so the entry still shows if it isn't
        /// (or is no longer) on the shelf.
        var catalogID: Int?
        /// Whether `catalogID` is a TMDB movie or TV show ID (they overlap), as
        /// a `TitleKind` raw value. Use `kind`. Saved as text because entries
        /// from before version 9 have no stored value to read as an enum.
        var kindName: String = TitleKind.movie.rawValue
        var title: String = ""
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

extension SchemaV9.MovieList {
    /// Entries in the user's order.
    var sortedEntries: [ListEntry] { entries.sorted { $0.sortOrder < $1.sortOrder } }

    /// The name as shown everywhere. Emoji aren't shown anymore; `emoji` is
    /// only kept so older saved lists still load.
    var displayName: String { name }

    /// The lists everyone starts with.
    /// Lists a new shelf starts with. "Watched" was one until round 4; it's
    /// now automatic (see SmartList), and old copies become real watches
    /// (`CollectionStore.moveWatchedListToWatches`).
    static let starters = ["Want to watch"]
}

extension SchemaV9.ListEntry {
    /// Whether `catalogID` is a TMDB movie or TV show ID.
    var kind: TitleKind {
        get { TitleKind(rawValue: kindName) ?? .movie }
        set { kindName = newValue.rawValue }
    }

    /// Which TMDB movie or show this is, if it's matched to one.
    var catalogKey: CatalogKey? { catalogID.map { CatalogKey(kind: kind, id: $0) } }

    /// Whether this entry is for the same movie or show as a title.
    func isFor(_ title: OwnedTitle) -> Bool {
        ownedTitle === title || (catalogKey != nil && catalogKey == title.catalogKey)
    }

    /// The title shown for this entry: the shelf title's if linked, else the snapshot.
    var displayTitle: String { ownedTitle?.title ?? title }
    var displayYear: Int? { ownedTitle?.year ?? year }
    /// e.g. "Inception (2010)"
    var titleWithYear: String { displayYear.map { "\(displayTitle) (\($0))" } ?? displayTitle }
    /// Linked to a title the user owns (not just one in their history).
    var isOnShelf: Bool { ownedTitle?.isOnShelf == true }
}
