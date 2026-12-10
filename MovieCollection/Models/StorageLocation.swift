//
//  StorageLocation.swift
//  MovieCollection
//
//  Purpose: A place a physical copy can be, like "Shelf", "Loaned out", or a
//  custom one such as "Living room cabinet". Shelf and Loaned out are built
//  in: they can be renamed but not deleted, since the app relies on them.
//  Used in: OwnedTitle, CollectionStore, the edit and add forms, Settings › Locations.
//  Part of SchemaV8 (see SchemaVersions.swift); the app uses the StorageLocation typealias.
//

import Foundation
import SwiftData

/// The two locations every shelf has.
nonisolated enum BuiltInLocation: String, Codable, CaseIterable, Sendable {
    case shelf
    case loanedOut

    var defaultName: String {
        switch self {
        case .shelf: "Shelf"
        case .loanedOut: "Loaned out"
        }
    }
}

extension SchemaV8 {
    @Model
    final class StorageLocation {
        /// Stable across renames, so a loaned disc remembers where to go back to.
        var id: UUID = UUID()
        var name: String = ""
        /// Position in pickers and Settings › Locations, lowest first.
        var sortOrder: Int = 0
        /// Set for Shelf and Loaned out; nil for locations the user made.
        var role: BuiltInLocation?

        @Relationship(deleteRule: .nullify, originalName: "titles", inverse: \OwnedTitle.storageLocation)
        var storedTitles: [OwnedTitle]? = []
        /// `storedTitles`, never nil. (iCloud sync needs the stored relationship to be optional.)
        var titles: [OwnedTitle] {
            get { storedTitles ?? [] }
            set { storedTitles = newValue }
        }

        init(name: String, sortOrder: Int, role: BuiltInLocation? = nil) {
            self.id = UUID()
            self.name = name
            self.sortOrder = sortOrder
            self.role = role
        }

        var isBuiltIn: Bool { role != nil }
    }
}
