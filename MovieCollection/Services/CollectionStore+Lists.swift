//
//  CollectionStore+Lists.swift
//  MovieCollection
//
//  Purpose: Reading and writing the user's lists and custom fields, and
//  posters. List entries link to shelf titles when the movie is on the shelf,
//  and keep a snapshot otherwise, so a deleted title's entries stay on its lists.
//  Used in: AppViewModel+Lists, AppViewModel+CustomFields, importers.
//

import Foundation
import SwiftData

extension CollectionStore {

    // MARK: - Lists

    /// Every list, in the user's order.
    func allLists() throws -> [MovieList] {
        try context.fetch(FetchDescriptor<MovieList>()).sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Round 4: the old "Watched" list becomes real watches with unknown dates,
    /// since Watched is now an automatic list. Movies on it that aren't on
    /// the shelf become titles in the user's history. Titles already watched
    /// get no extra watch, so running this on two devices is harmless.
    /// Returns how many titles were marked watched.
    @discardableResult
    func moveWatchedListToWatches() throws -> Int {
        let oldLists = try allLists().filter { $0.name.trimmed.lowercased() == "watched" }
        guard !oldLists.isEmpty else { return 0 }
        var titles = try allTitles()
        var marked = 0
        for list in oldLists {
            for entry in list.sortedEntries {
                let title: OwnedTitle
                if let owned = entry.ownedTitle {
                    title = owned
                } else if let catalogID = entry.catalogID,
                    let existing = titles.first(where: { $0.catalogID == catalogID && $0.kind == entry.kind })
                {
                    title = existing
                } else {
                    title = OwnedTitle(
                        catalogID: entry.catalogID, title: entry.title, kind: entry.kind, year: entry.year,
                        posterPath: entry.posterPath, format: .digital)
                    title.isOnShelf = false
                    context.insert(title)
                    titles.append(title)
                }
                guard !title.isWatched else { continue }
                // The date it was listed only orders it; the watch date is unknown.
                try logWatch(of: title, on: entry.dateAdded, precision: .unknown)
                marked += 1
            }
            context.delete(list)
        }
        try context.save()
        return marked
    }

    /// Adds "Want to watch", for a brand-new shelf or an upgraded one.
    func addStarterLists() throws {
        let existing = Set(try allLists().map { $0.name.lowercased() })
        var order = (try allLists().map(\.sortOrder).max() ?? -1) + 1
        for (index, starter) in MovieList.starters.enumerated() where !existing.contains(starter.lowercased()) {
            context.insert(MovieList(name: starter, colorIndex: index * 3, sortOrder: order))
            order += 1
        }
        try context.save()
    }

    func addList(named name: String, emoji: String?, colorIndex: Int) throws -> MovieList {
        let next = (try allLists().map(\.sortOrder).max() ?? -1) + 1
        let list = MovieList(name: name.trimmed, emoji: emoji, colorIndex: colorIndex, sortOrder: next)
        context.insert(list)
        try context.save()
        return list
    }

    func updateList(_ list: MovieList, name: String, emoji: String?, colorIndex: Int) throws {
        list.name = name.trimmed
        list.emoji = emoji
        list.colorIndex = colorIndex
        try context.save()
    }

    func reorderLists(_ lists: [MovieList]) throws {
        for (index, list) in lists.enumerated() { list.sortOrder = index }
        try context.save()
    }

    func deleteList(_ list: MovieList) throws {
        context.delete(list)
        try context.save()
    }

    /// Adds a shelf title to a list. Does nothing if it's already there.
    @discardableResult
    func add(_ title: OwnedTitle, to list: MovieList) throws -> ListEntry? {
        if list.entries.contains(where: { $0.isFor(title) }) {
            return nil
        }
        let entry = ListEntry(
            title: title.title, year: title.year, catalogID: title.catalogID, posterPath: title.posterPath,
            sortOrder: nextEntryOrder(in: list))
        entry.kind = title.kind
        context.insert(entry)
        entry.list = list
        entry.ownedTitle = title
        try context.save()
        return entry
    }

    /// Adds a movie that isn't on the shelf (or links it, if it is). Does nothing if it's already there.
    @discardableResult
    func add(_ movie: Movie, to list: MovieList) throws -> ListEntry? {
        if list.entries.contains(where: { $0.catalogKey == movie.key }) { return nil }
        let entry = ListEntry(
            title: movie.title, year: movie.year, catalogID: movie.id, posterPath: movie.posterPath,
            sortOrder: nextEntryOrder(in: list))
        entry.kind = movie.kind
        context.insert(entry)
        entry.list = list
        entry.ownedTitle = try allTitles().first { $0.matches(movie.key) }
        try context.save()
        return entry
    }

    func updateNote(_ note: String, on entry: ListEntry) throws {
        entry.note = note.trimmed
        try context.save()
    }

    func reorderEntries(_ entries: [ListEntry]) throws {
        for (index, entry) in entries.enumerated() { entry.sortOrder = index }
        try context.save()
    }

    func removeEntry(_ entry: ListEntry) throws {
        context.delete(entry)
        try context.save()
    }

    private func nextEntryOrder(in list: MovieList) -> Int {
        (list.entries.map(\.sortOrder).max() ?? -1) + 1
    }

    /// Links list entries for movies the user just added to the shelf ("Got it").
    func linkListEntries(to title: OwnedTitle) throws {
        guard let key = title.catalogKey else { return }
        let entries = try context.fetch(FetchDescriptor<ListEntry>())
        for entry in entries where entry.ownedTitle == nil && entry.catalogKey == key {
            entry.ownedTitle = title
        }
    }

    /// Before a title is deleted, refreshes its entries' snapshots so they
    /// still show the movie on its lists.
    func snapshotListEntries(of title: OwnedTitle) {
        for entry in title.listEntries {
            entry.title = title.title
            entry.year = title.year
            entry.catalogID = title.catalogID
            entry.posterPath = title.posterPath
        }
    }

    // MARK: - Custom fields

    /// Every custom field, in the user's order.
    func allCustomFields() throws -> [CustomField] {
        try context.fetch(FetchDescriptor<CustomField>()).sorted { $0.sortOrder < $1.sortOrder }
    }

    /// The field with this name, ignoring capitals, if there is one.
    func customField(named name: String) throws -> CustomField? {
        let key = name.trimmed.lowercased()
        return try allCustomFields().first { $0.name.lowercased() == key }
    }

    func addCustomField(named name: String, kind: CustomFieldKind, options: [String]) throws -> CustomField {
        let next = (try allCustomFields().map(\.sortOrder).max() ?? -1) + 1
        let field = CustomField(name: name.trimmed, kind: kind, options: Self.cleanedOptions(options), sortOrder: next)
        context.insert(field)
        try context.save()
        return field
    }

    /// Renames a field, and changes its type and options. Values that can't be
    /// kept in the new type (like text that isn't one of the choices) are removed.
    func updateCustomField(_ field: CustomField, name: String, kind: CustomFieldKind, options: [String]) throws {
        let cleaned = Self.cleanedOptions(options)
        if kind != field.kind || (kind == .choice && cleaned != field.options) {
            for value in field.values {
                if !Self.convert(value, from: field.kind, to: kind, options: cleaned) { context.delete(value) }
            }
        }
        field.name = name.trimmed
        field.kind = kind
        field.options = cleaned
        try context.save()
    }

    func reorderCustomFields(_ fields: [CustomField]) throws {
        for (index, field) in fields.enumerated() { field.sortOrder = index }
        try context.save()
    }

    func deleteCustomField(_ field: CustomField) throws {
        context.delete(field)
        try context.save()
    }

    /// Sets one title's value for a field. An empty value removes it.
    func setCustomValue(_ value: CustomValueDraft, for field: CustomField, on title: OwnedTitle) throws {
        let existing = title.customValue(for: field)
        guard !value.isEmpty(for: field.kind) else {
            if let existing { context.delete(existing) }
            try context.save()
            return
        }
        let record = existing ?? CustomFieldValue()
        if existing == nil {
            context.insert(record)
            record.field = field
            record.ownedTitle = title
        }
        record.text = value.text?.trimmed
        record.number = value.number
        record.flag = value.flag
        record.date = value.date
        try context.save()
    }

    private static func cleanedOptions(_ options: [String]) -> [String] {
        var seen: Set<String> = []
        return options.map(\.trimmed).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Converts a value to a new field type in place. Returns false if it can't be kept.
    private static func convert(_ value: CustomFieldValue, from old: CustomFieldKind, to new: CustomFieldKind, options: [String])
        -> Bool
    {
        let text: String? =
            switch old {
            case .text, .choice: value.text
            case .number: value.number.map { $0.formatted(.number.grouping(.never)) }
            case .yesNo: value.flag.map { $0 ? "Yes" : "No" }
            case .date: value.date.map { $0.displayText }
            }
        value.text = nil
        value.number = nil
        value.flag = nil
        value.date = nil
        guard let text, !text.trimmed.isEmpty else { return false }
        switch new {
        case .text:
            value.text = text
        case .choice:
            guard let match = options.first(where: { $0.caseInsensitiveCompare(text.trimmed) == .orderedSame }) else { return false }
            value.text = match
        case .number:
            guard let number = Double(text.trimmed) else { return false }
            value.number = number
        case .yesNo:
            guard let flag = CustomValueDraft.parseYesNo(text) else { return false }
            value.flag = flag
        case .date:
            return false
        }
        return true
    }

    // MARK: - Posters

    func setCustomPoster(_ data: Data?, on title: OwnedTitle) throws {
        title.customPoster = data
        try context.save()
    }

    func setPosterPath(_ path: String?, on title: OwnedTitle) throws {
        title.posterPath = path
        for entry in title.listEntries { entry.posterPath = path }
        try context.save()
    }
}

/// A value being entered for a custom field, before it's saved.
nonisolated struct CustomValueDraft: Equatable, Sendable {
    var text: String?
    var number: Double?
    var flag: Bool?
    var date: Date?

    init(text: String? = nil, number: Double? = nil, flag: Bool? = nil, date: Date? = nil) {
        self.text = text
        self.number = number
        self.flag = flag
        self.date = date
    }

    /// Whether this draft has nothing to save for a field of this kind.
    func isEmpty(for kind: CustomFieldKind) -> Bool {
        switch kind {
        case .text, .choice: (text?.trimmed ?? "").isEmpty
        case .number: number == nil
        case .yesNo: flag == nil
        case .date: date == nil
        }
    }

    /// Reads a spreadsheet cell for a field of this kind. Nil if it doesn't fit.
    static func parse(_ cell: String, as kind: CustomFieldKind, options: [String]) -> CustomValueDraft? {
        let text = cell.trimmed
        guard !text.isEmpty else { return nil }
        switch kind {
        case .text:
            return CustomValueDraft(text: text)
        case .choice:
            guard let match = options.first(where: { $0.caseInsensitiveCompare(text) == .orderedSame }) else { return nil }
            return CustomValueDraft(text: match)
        case .number:
            let digits = text.filter { $0.isNumber || $0 == "." || $0 == "-" }
            return Double(digits).map { CustomValueDraft(number: $0) }
        case .yesNo:
            return parseYesNo(text).map { CustomValueDraft(flag: $0) }
        case .date:
            let formats = ["yyyy-MM-dd", "M/d/yyyy", "M/d/yy", "MMM d, yyyy"]
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            for format in formats {
                formatter.dateFormat = format
                if let date = formatter.date(from: text) { return CustomValueDraft(date: date) }
            }
            return nil
        }
    }

    static func parseYesNo(_ text: String) -> Bool? {
        switch text.trimmed.lowercased() {
        case "yes", "y", "true", "1", "x", "✓": true
        case "no", "n", "false", "0": false
        default: nil
        }
    }
}
